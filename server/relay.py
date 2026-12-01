#!/usr/bin/env python3
import argparse
import asyncio
import base64
import binascii
import hashlib
import hmac
import json
import logging
import math
import re
import secrets
import sqlite3
import struct
import time
import zlib
from pathlib import Path
from typing import Optional, Union
from urllib.parse import urlsplit

from websockets.asyncio.server import ServerConnection, serve
from websockets.exceptions import ConnectionClosed

from osr_codec import (
    MAX_OSR_BYTES, MAX_REPLAY_BYTES, ReplayError, decode_osr, decode_replay,
    encode_osr, encode_replay, INCOMPATIBLE_MODS,
)

MAX_PLAYERS = 8
MAX_ROOMS = 128
MAX_PACKET_BYTES = (1 << 20) + 8
MAX_WS_MESSAGE_BYTES = 8 << 20
MAX_ROOM_NAME = 48
MAX_PLAYER_NAME = 24
MAX_LEADERBOARD_ENTRIES = 10
MAX_PRESENCE_ENTRIES = 32
MAX_AVATAR_BYTES = 96 * 1024
MAX_AVATAR_BASE64 = ((MAX_AVATAR_BYTES + 2) // 3) * 4
AVATAR_SIZE = 128
MAX_SCORE = (1 << 63) - 1
MAP_KEY_PATTERN = re.compile(r"^[0-9a-f]{64}$")
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
PRESENCE_STATUSES = {"menu", "sala", "jugando"}
SUPPORTED_MODS = ("EZ", "HR", "NF", "SD", "DT", "HT", "HD", "FL", "PF", "NC", "RX", "AP", "SO")
ACCOUNT_SESSION_SECONDS = 12 * 60 * 60
AUTH_ATTEMPT_INTERVAL = 1.0
MAX_AUTH_SESSIONS = 4096


class _SaturatingSum:
    def __init__(self) -> None:
        self.total = 0

    def step(self, value: Optional[int]) -> None:
        if value is not None:
            self.total = min(MAX_SCORE, self.total + int(value))

    def finalize(self) -> int:
        return self.total


class RoomRelay:
    def __init__(self, leaderboard_path: Optional[Union[str, Path]] = None) -> None:
        self.rooms: dict[str, dict] = {}
        self.roles: dict[ServerConnection, dict] = {}
        self.lobby_clients: set[ServerConnection] = set()
        self.presence_by_profile: dict[str, dict] = {}
        self.presence_sockets: dict[ServerConnection, str] = {}
        self.auth_sockets: dict[ServerConnection, tuple[str, bytes]] = {}
        self.sessions: dict[bytes, tuple[str, float]] = {}
        self.auth_attempts: dict[ServerConnection, float] = {}
        self.account_attempts: dict[str, list[float]] = {}
        self._auth_slots = asyncio.Semaphore(2)
        self._replay_slots = asyncio.Semaphore(2)
        if leaderboard_path is None:
            leaderboard_path = Path(__file__).with_name("leaderboard.sqlite3")
        if str(leaderboard_path) != ":memory:":
            Path(leaderboard_path).parent.mkdir(parents=True, exist_ok=True)
        self._database = sqlite3.connect(str(leaderboard_path))
        self._database.create_aggregate("safe_sum", 1, _SaturatingSum)
        self._database.execute(
            """
            CREATE TABLE IF NOT EXISTS leaderboard (
                map_key TEXT NOT NULL,
                player_id TEXT NOT NULL,
                player_name TEXT NOT NULL,
                score INTEGER NOT NULL,
                accuracy REAL NOT NULL,
                max_combo INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                photo TEXT NOT NULL DEFAULT '',
                mods TEXT NOT NULL DEFAULT '[]',
                PRIMARY KEY (map_key, player_id)
            )
            """
        )
        columns = {
            row[1] for row in self._database.execute("PRAGMA table_info(leaderboard)")
        }
        if "photo" not in columns:
            self._database.execute(
                "ALTER TABLE leaderboard ADD COLUMN photo TEXT NOT NULL DEFAULT ''"
            )
        if "mods" not in columns:
            self._database.execute(
                "ALTER TABLE leaderboard ADD COLUMN mods TEXT NOT NULL DEFAULT '[]'"
            )
        if "replay_id" not in columns:
            self._database.execute("ALTER TABLE leaderboard ADD COLUMN replay_id INTEGER")
        self._database.execute(
            """
            CREATE TABLE IF NOT EXISTS replays (
                id INTEGER PRIMARY KEY,
                map_key TEXT NOT NULL,
                player_id TEXT NOT NULL,
                score INTEGER NOT NULL,
                accuracy REAL NOT NULL,
                max_combo INTEGER NOT NULL,
                mods TEXT NOT NULL,
                created_at INTEGER NOT NULL,
                passed INTEGER NOT NULL DEFAULT 1,
                data BLOB NOT NULL
            )
            """
        )
        replay_columns = {
            row[1] for row in self._database.execute("PRAGMA table_info(replays)")
        }
        if "passed" not in replay_columns:
            self._database.execute("ALTER TABLE replays ADD COLUMN passed INTEGER NOT NULL DEFAULT 1")
        self._database.execute(
            "CREATE INDEX IF NOT EXISTS replay_history ON replays(map_key, player_id, id DESC)"
        )
        self._database.execute(
            """
            CREATE INDEX IF NOT EXISTS leaderboard_map_order
            ON leaderboard(map_key, score DESC, accuracy DESC, max_combo DESC)
            """
        )
        self._database.execute(
            """
            CREATE TABLE IF NOT EXISTS profiles (
                profile_id TEXT PRIMARY KEY,
                player_name TEXT NOT NULL,
                photo TEXT NOT NULL DEFAULT '',
                updated_at INTEGER NOT NULL
            )
            """
        )
        self._database.execute(
            """
            CREATE TABLE IF NOT EXISTS accounts (
                account_id TEXT PRIMARY KEY,
                username_key TEXT NOT NULL UNIQUE,
                username TEXT NOT NULL,
                salt BLOB NOT NULL,
                password_hash BLOB NOT NULL
            )
            """
        )
        self._database.execute(
            """
            CREATE TABLE IF NOT EXISTS remembered_sessions (
                token_hash BLOB PRIMARY KEY,
                account_id TEXT NOT NULL UNIQUE,
                created_at INTEGER NOT NULL
            )
            """
        )
        self._database.execute(
            """
            INSERT OR IGNORE INTO profiles(profile_id, player_name, photo, updated_at)
            SELECT l.player_id, l.player_name, l.photo, l.updated_at
            FROM leaderboard AS l
            WHERE l.updated_at = (
                SELECT MAX(previous.updated_at)
                FROM leaderboard AS previous
                WHERE previous.player_id = l.player_id
            )
            """
        )
        self._database.commit()

    async def _refresh_online_profile(
        self, profile_id: str, name: str, photo: Optional[str]
    ) -> None:
        presence = self.presence_by_profile.get(profile_id)
        if presence is None:
            return
        presence["name"] = name
        if photo is not None:
            presence["photo"] = photo
        await self._broadcast_presence()

    async def handler(self, websocket: ServerConnection) -> None:
        path = urlsplit(websocket.request.path).path
        if path == "/lobby":
            await self._handle_lobby(websocket)
        elif path == "/sala":
            await self._handle_game(websocket)
        else:
            await websocket.close(code=1008, reason="Ruta WebSocket desconocida")

    async def _handle_lobby(self, websocket: ServerConnection) -> None:
        self.lobby_clients.add(websocket)
        await self._send_rooms(websocket)
        await self._send_presence(websocket)
        try:
            async for message in websocket:
                if not isinstance(message, str):
                    continue
                try:
                    command = json.loads(message)
                except json.JSONDecodeError:
                    await self._send_control(websocket, "lobby_error", reason="Control inválido")
                    continue
                if not isinstance(command, dict):
                    await self._send_control(websocket, "lobby_error", reason="Control inválido")
                    continue
                operation = command.get("op")
                if operation == "refresh":
                    await self._send_rooms(websocket)
                elif operation == "leaderboard_get":
                    await self._send_leaderboard(websocket, command)
                elif operation == "leaderboard_general_get":
                    await self._send_general_leaderboard(websocket, command)
                elif operation == "leaderboard_submit":
                    await self._submit_leaderboard_score(websocket, command)
                elif operation == "replay_save":
                    await self._submit_leaderboard_score(websocket, command, replay_only=True)
                elif operation == "replay_get":
                    await self._get_replay(websocket, command)
                elif operation == "replay_list":
                    await self._list_replays(websocket, command)
                elif operation == "replay_import_osr":
                    await self._import_osr(websocket, command)
                elif operation == "replay_export_osr":
                    await self._export_osr(websocket, command)
                elif operation == "profile_update":
                    await self._update_profile(websocket, command)
                elif operation == "presence_update":
                    await self._update_presence(websocket, command)
                elif operation == "presence_leave":
                    await self._remove_presence(websocket)
                elif operation in ("account_register", "account_login"):
                    await self._authenticate(websocket, command, operation == "account_register")
                elif operation == "account_resume":
                    await self._resume_session(websocket, command)
                elif operation == "account_logout":
                    await self._logout(websocket)
                else:
                    await self._send_control(websocket, "lobby_error", reason="Operación desconocida")
        except ConnectionClosed:
            pass
        finally:
            self.lobby_clients.discard(websocket)
            await self._remove_presence(websocket)
            self.auth_sockets.pop(websocket, None)
            self.auth_attempts.pop(websocket, None)

    @staticmethod
    def _account_name(value: object) -> Optional[str]:
        if not isinstance(value, str):
            return None
        name = " ".join(value.split())
        if not 3 <= len(name) <= 24:
            return None
        if any(not (char.isalnum() or char in " _-") for char in name):
            return None
        return name

    async def _authenticate(
        self, websocket: ServerConnection, command: dict, register: bool
    ) -> None:
        now = time.monotonic()
        if now - self.auth_attempts.get(websocket, 0.0) < AUTH_ATTEMPT_INTERVAL:
            await self._send_control(websocket, "account_error", reason="Espera antes de intentarlo de nuevo.")
            return
        self.auth_attempts[websocket] = now
        name = self._account_name(command.get("username"))
        password = command.get("password")
        try:
            password_bytes = password.encode("utf-8") if isinstance(password, str) else b""
        except UnicodeEncodeError:
            password_bytes = b""
        if (
            name is None
            or not isinstance(password, str)
            or not 10 <= len(password) <= 128
            or not password_bytes
            or len(password_bytes) > 512
        ):
            await self._send_control(
                websocket, "account_error",
                reason="Nombre inválido o contraseña de menos de 10 caracteres.",
            )
            return
        key = name.casefold()
        attempts = [attempt for attempt in self.account_attempts.get(key, []) if now - attempt < 60.0]
        if len(attempts) >= 5:
            await self._send_control(websocket, "account_error", reason="Demasiados intentos. Espera un minuto.")
            return
        if key not in self.account_attempts and len(self.account_attempts) >= 4096:
            oldest = min(self.account_attempts, key=lambda item: self.account_attempts[item][-1])
            self.account_attempts.pop(oldest)
        self.account_attempts[key] = attempts + [now]
        row = self._database.execute(
            "SELECT account_id, username, salt, password_hash FROM accounts WHERE username_key = ?",
            (key,),
        ).fetchone()
        salt = row[2] if row is not None else secrets.token_bytes(16)
        async with self._auth_slots:
            digest = await asyncio.to_thread(
                hashlib.scrypt, password_bytes, salt=salt, n=16384, r=8, p=1, dklen=32
            )
        if register:
            if row is not None:
                await self._send_control(websocket, "account_error", reason="El nombre ya está registrado.")
                return
            account_id = secrets.token_hex(16)
            try:
                self._database.execute(
                    "INSERT INTO accounts VALUES (?, ?, ?, ?, ?)",
                    (account_id, key, name, salt, digest),
                )
                self._database.commit()
            except sqlite3.IntegrityError:
                await self._send_control(websocket, "account_error", reason="El nombre ya está registrado.")
                return
        else:
            if row is None or not hmac.compare_digest(digest, row[3]):
                await self._send_control(websocket, "account_error", reason="Nombre o contraseña incorrectos.")
                return
            account_id, name = row[0], row[1]
        self.account_attempts.pop(key, None)
        for token_hash, session in list(self.sessions.items()):
            if session[0] == account_id or session[1] <= now:
                self.sessions.pop(token_hash, None)
        self._database.execute("DELETE FROM remembered_sessions WHERE account_id = ?", (account_id,))
        if len(self.sessions) >= MAX_AUTH_SESSIONS:
            oldest = min(self.sessions, key=lambda token: self.sessions[token][1])
            self.sessions.pop(oldest)
        token = secrets.token_urlsafe(32)
        token_hash = hashlib.sha256(token.encode("ascii")).digest()
        remembered = (
            command.get("remember") is True
            and self._database.execute("SELECT COUNT(*) FROM remembered_sessions").fetchone()[0] < MAX_AUTH_SESSIONS
        )
        if remembered:
            self._database.execute(
                "INSERT INTO remembered_sessions(token_hash, account_id, created_at) VALUES (?, ?, ?)",
                (token_hash, account_id, int(time.time())),
            )
        self._database.commit()
        self.sessions[token_hash] = (
            account_id, float("inf") if remembered else now + ACCOUNT_SESSION_SECONDS
        )
        await self._bind_session(websocket, account_id, token_hash)
        await self._send_control(
            websocket, "account_authenticated", account_id=account_id, username=name,
            token=token, remembered=remembered
        )

    async def _resume_session(self, websocket: ServerConnection, command: dict) -> None:
        token = command.get("token")
        if not isinstance(token, str) or not re.fullmatch(r"[A-Za-z0-9_-]{43}", token):
            await self._send_control(websocket, "account_error", reason="Sesión inválida o vencida.")
            return
        token_hash = hashlib.sha256(token.encode("ascii")).digest()
        session = self.sessions.get(token_hash)
        remembered = self._database.execute(
            "SELECT account_id FROM remembered_sessions WHERE token_hash = ?", (token_hash,)
        ).fetchone()
        if session is None and remembered is not None:
            session = (remembered[0], float("inf"))
        if session is None or session[1] <= time.monotonic():
            await self._send_control(websocket, "account_error", reason="Sesión inválida o vencida.")
            return
        row = self._database.execute(
            "SELECT username FROM accounts WHERE account_id = ?", (session[0],)
        ).fetchone()
        if row is None:
            await self._send_control(websocket, "account_error", reason="La cuenta ya no existe.")
            return
        await self._bind_session(websocket, session[0], token_hash)
        await self._send_control(
            websocket, "account_authenticated", account_id=session[0], username=row[0],
            token=token, remembered=remembered is not None
        )

    async def _bind_session(
        self, websocket: ServerConnection, account_id: str, token_hash: bytes
    ) -> None:
        await self._remove_presence(websocket)
        old = self.auth_sockets.get(websocket)
        if old is not None and old[1] != token_hash:
            self.sessions.pop(old[1], None)
            self._database.execute("DELETE FROM remembered_sessions WHERE token_hash = ?", (old[1],))
            self._database.commit()
        for other, binding in list(self.auth_sockets.items()):
            if other is not websocket and binding[0] == account_id:
                self.auth_sockets.pop(other, None)
                await self._remove_presence(other)
                await self._send_control(
                    other, "account_expired", reason="La cuenta se abrió en otra conexión.",
                    token_revoked=binding[1] != token_hash,
                )
        self.auth_sockets[websocket] = (account_id, token_hash)

    async def _logout(self, websocket: ServerConnection) -> None:
        binding = self.auth_sockets.pop(websocket, None)
        if binding is not None:
            for token_hash, session in list(self.sessions.items()):
                if session[0] == binding[0]:
                    self.sessions.pop(token_hash, None)
            self._database.execute("DELETE FROM remembered_sessions WHERE account_id = ?", (binding[0],))
            self._database.commit()
        await self._remove_presence(websocket)
        await self._send_control(websocket, "account_logged_out")

    async def _authenticated_account(
        self, websocket: ServerConnection, error_op: str, **fields: object
    ) -> Optional[tuple[str, str]]:
        binding = self.auth_sockets.get(websocket)
        session = None if binding is None else self.sessions.get(binding[1])
        if binding is not None and session is None:
            remembered = self._database.execute(
                "SELECT account_id FROM remembered_sessions WHERE token_hash = ?", (binding[1],)
            ).fetchone()
            if remembered is not None:
                session = (remembered[0], float("inf"))
        account_id = None if session is None or session[1] <= time.monotonic() else binding[0]
        row = None if account_id is None else self._database.execute(
            "SELECT username FROM accounts WHERE account_id = ?", (account_id,)
        ).fetchone()
        if row is None:
            if binding is not None:
                self.auth_sockets.pop(websocket, None)
                await self._remove_presence(websocket)
                await self._send_control(websocket, "account_expired", reason="La sesión ha vencido.")
            await self._send_control(
                websocket, error_op, reason="Inicia sesión para usar esta función.", **fields
            )
            return None
        return account_id, row[0]

    async def _send_leaderboard(self, websocket: ServerConnection, command: dict) -> None:
        map_key = self._clean_map_key(command.get("map_key"))
        player_id = self._clean_player_id(command.get("player_id"))
        if map_key is None:
            await self._send_control(
                websocket,
                "leaderboard_error",
                map_key=str(command.get("map_key", ""))[:64],
                reason="Huella de mapa inválida",
            )
            return
        result = self._leaderboard(map_key, player_id)
        await self._send_control(
            websocket,
            "leaderboard",
            map_key=map_key,
            entries=result["entries"],
            player_rank=result["player_rank"],
            player_score=result["player_score"],
        )

    async def _send_general_leaderboard(
        self, websocket: ServerConnection, command: dict
    ) -> None:
        player_id = self._clean_player_id(command.get("player_id"))
        if player_id is None:
            await self._send_control(
                websocket,
                "leaderboard_error",
                map_key="",
                scope="general",
                reason="Identificador de perfil inválido",
            )
            return
        result = self._general_leaderboard(player_id)
        await self._send_control(
            websocket,
            "leaderboard_general",
            entries=result["entries"],
            player_rank=result["player_rank"],
            player_score=result["player_score"],
            maps_played=result["maps_played"],
        )

    async def _update_profile(self, websocket: ServerConnection, command: dict) -> None:
        account = await self._authenticated_account(websocket, "profile_error")
        if account is None:
            return
        profile_id, name = account
        photo = self._clean_photo(command.get("photo", ""))
        if profile_id is None or photo is None:
            await self._send_control(
                websocket,
                "profile_error",
                reason="Datos de perfil o foto inválidos",
            )
            return
        self._upsert_profile(profile_id, name, photo)
        await self._refresh_online_profile(profile_id, name, photo)
        await self._send_control(websocket, "profile_updated")

    async def _update_presence(self, websocket: ServerConnection, command: dict) -> None:
        account = await self._authenticated_account(websocket, "presence_error")
        if account is None:
            return
        profile_id, name = account
        photo = self._clean_photo(command.get("photo", ""))
        status = command.get("status")
        if (
            profile_id is None
            or photo is None
            or not isinstance(status, str)
            or status not in PRESENCE_STATUSES
        ):
            await self._send_control(
                websocket,
                "presence_error",
                reason="Datos de presencia inválidos",
            )
            return

        self._upsert_profile(profile_id, name, photo)

        previous_profile = self.presence_sockets.get(websocket)
        if previous_profile is not None and previous_profile != profile_id:
            self.presence_by_profile.pop(previous_profile, None)

        previous_socket = self.presence_by_profile.get(profile_id, {}).get("socket")
        if previous_socket is not None and previous_socket is not websocket:
            self.presence_sockets.pop(previous_socket, None)

        self.presence_sockets[websocket] = profile_id
        self.presence_by_profile[profile_id] = {
            "profile_id": profile_id,
            "name": name,
            "photo": photo,
            "status": status,
            "socket": websocket,
            "updated_at": int(time.time()),
        }
        await self._send_control(websocket, "presence_updated")
        await self._broadcast_presence()

    async def _remove_presence(self, websocket: ServerConnection) -> None:
        profile_id = self.presence_sockets.pop(websocket, None)
        if profile_id is None:
            return
        current = self.presence_by_profile.get(profile_id)
        if current is not None and current.get("socket") is websocket:
            self.presence_by_profile.pop(profile_id, None)
            await self._broadcast_presence()

    def _upsert_profile(
        self, profile_id: str, name: str, photo: Optional[str]
    ) -> None:
        current = self._database.execute(
            "SELECT photo FROM profiles WHERE profile_id = ?", (profile_id,)
        ).fetchone()
        stored_photo = photo
        if stored_photo is None:
            stored_photo = current[0] if current is not None else ""
        self._database.execute(
            """
            INSERT INTO profiles(profile_id, player_name, photo, updated_at)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(profile_id) DO UPDATE SET
                player_name = excluded.player_name,
                photo = excluded.photo,
                updated_at = excluded.updated_at
            """,
            (profile_id, name, stored_photo, int(time.time())),
        )
        self._database.commit()

    @staticmethod
    def _decode_replay_payload(value: object, maximum: int) -> bytes:
        if not isinstance(value, str) or len(value) > ((maximum + 2) // 3) * 4:
            raise ReplayError("El archivo de replay excede el límite.")
        try:
            data = base64.b64decode(value, validate=True)
        except (ValueError, binascii.Error) as error:
            raise ReplayError("El archivo de replay no es válido.") from error
        if not data or len(data) > maximum:
            raise ReplayError("El archivo de replay excede el límite o está vacío.")
        return data

    async def _get_replay(self, websocket: ServerConnection, command: dict) -> None:
        replay_id = command.get("replay_id")
        if type(replay_id) is not int or not 1 <= replay_id <= MAX_SCORE:
            await self._send_control(websocket, "replay_error", reason="Identificador de replay inválido.")
            return
        row = self._database.execute(
            "SELECT map_key, player_id, data FROM replays WHERE id = ?", (replay_id,)
        ).fetchone()
        if row is None:
            await self._send_control(websocket, "replay_error", reason="La replay ya no está disponible.")
            return
        await self._send_control(
            websocket, "replay_data", replay_id=replay_id, map_key=row[0],
            player_id=row[1], data=base64.b64encode(row[2]).decode("ascii"),
        )

    async def _list_replays(self, websocket: ServerConnection, command: dict) -> None:
        map_key = self._clean_map_key(command.get("map_key"))
        player_id = self._clean_player_id(command.get("player_id"))
        before = command.get("before", MAX_SCORE)
        if map_key is None or player_id is None or type(before) is not int or not 1 <= before <= MAX_SCORE:
            await self._send_control(websocket, "replay_error", reason="Consulta de replays inválida.")
            return
        rows = self._database.execute(
            """SELECT id, score, accuracy, max_combo, mods, created_at, passed
               FROM replays WHERE map_key = ? AND player_id = ? AND id < ?
               ORDER BY id DESC LIMIT 51""",
            (map_key, player_id, before),
        ).fetchall()
        more = len(rows) > 50
        rows = rows[:50]
        entries = [
            {"id": row[0], "score": row[1], "accuracy": row[2], "max_combo": row[3],
             "mods": json.loads(row[4]), "created_at": row[5], "passed": bool(row[6])}
            for row in rows
        ]
        await self._send_control(
            websocket, "replay_list", map_key=map_key, player_id=player_id,
            entries=entries, next_before=rows[-1][0] if more else 0,
        )

    async def _import_osr(self, websocket: ServerConnection, command: dict) -> None:
        try:
            source = self._decode_replay_payload(command.get("data"), MAX_OSR_BYTES)
            async with self._replay_slots:
                replay = await asyncio.to_thread(decode_osr, source)
                replay["format"] = 1
                data = await asyncio.to_thread(encode_replay, replay)
        except ReplayError as error:
            await self._send_control(websocket, "replay_error", reason=str(error))
            return
        await self._send_control(websocket, "replay_imported", data=base64.b64encode(data).decode("ascii"))

    async def _export_osr(self, websocket: ServerConnection, command: dict) -> None:
        replay_id = command.get("replay_id")
        if type(replay_id) is not int or not 1 <= replay_id <= MAX_SCORE:
            await self._send_control(websocket, "replay_error", reason="Identificador de replay inválido.")
            return
        row = self._database.execute("SELECT data FROM replays WHERE id = ?", (replay_id,)).fetchone()
        if row is None:
            await self._send_control(websocket, "replay_error", reason="La replay ya no está disponible.")
            return
        try:
            async with self._replay_slots:
                replay = await asyncio.to_thread(decode_replay, row[0])
                data = await asyncio.to_thread(encode_osr, replay)
        except ReplayError as error:
            await self._send_control(websocket, "replay_error", reason=str(error))
            return
        await self._send_control(
            websocket, "replay_exported", replay_id=replay_id,
            data=base64.b64encode(data).decode("ascii"),
        )

    @staticmethod
    def _prepare_score_replay(
        data: bytes, map_key: str, score: int, max_combo: int, mods: list, player: str
    ) -> bytes:
        replay = decode_replay(data)
        if (
            replay.get("map_sha256") != map_key
            or replay["score"] != score
            or replay["combo"] != max_combo
            or set(replay["mods"]) != set(mods)
        ):
            raise ReplayError("La replay no coincide con la puntuación enviada.")
        replay["player"] = player
        return encode_replay(replay)

    async def _submit_leaderboard_score(
        self, websocket: ServerConnection, command: dict, replay_only: bool = False
    ) -> None:
        account = await self._authenticated_account(
            websocket, "leaderboard_error", map_key=str(command.get("map_key", ""))[:64], scope="submit"
        )
        if account is None:
            return
        map_key = self._clean_map_key(command.get("map_key"))
        player_id, name = account
        photo = self._clean_photo(command.get("photo")) if "photo" in command else None
        score = command.get("score")
        accuracy = command.get("accuracy")
        max_combo = command.get("max_combo")
        mods = command.get("mods", [])
        valid_mods = (
            isinstance(mods, list)
            and len(mods) <= len(SUPPORTED_MODS)
            and all(isinstance(mod, str) and mod in SUPPORTED_MODS for mod in mods)
            and len(mods) == len(set(mods))
            and not any(a in mods and b in mods for a, b in INCOMPATIBLE_MODS)
            and not any(mod in mods for mod in ("RX", "AP"))
        )
        if (
            map_key is None
            or player_id is None
            or not isinstance(score, int)
            or isinstance(score, bool)
            or not 0 <= score <= MAX_SCORE
            or not isinstance(accuracy, (int, float))
            or isinstance(accuracy, bool)
            or not math.isfinite(float(accuracy))
            or not 0.0 <= float(accuracy) <= 1.0
            or not isinstance(max_combo, int)
            or isinstance(max_combo, bool)
            or not 0 <= max_combo <= MAX_SCORE
            or ("photo" in command and photo is None)
            or not valid_mods
        ):
            await self._send_control(
                websocket,
                "leaderboard_error",
                map_key=str(command.get("map_key", ""))[:64],
                scope="submit",
                reason="Datos de puntuación inválidos",
            )
            return

        if replay_only:
            await self._send_control(
                websocket, "replay_error",
                reason="Solo se guarda la replay de la mejor puntuación completada."
            )
            return
        try:
            replay_input = self._decode_replay_payload(command.get("replay"), MAX_REPLAY_BYTES)
            async with self._replay_slots:
                replay_data = await asyncio.to_thread(
                    self._prepare_score_replay, replay_input, map_key, score, max_combo, mods, name
                )
        except ReplayError as error:
            await self._send_control(
                websocket, "leaderboard_error", map_key=map_key,
                scope="submit", reason=str(error),
            )
            return

        self._upsert_profile(player_id, name, photo)
        await self._refresh_online_profile(player_id, name, photo)
        accuracy_value = float(accuracy)
        mods_json = json.dumps([mod for mod in SUPPORTED_MODS if mod in mods])
        existing = self._database.execute(
            """
            SELECT score, accuracy, max_combo
            FROM leaderboard
            WHERE map_key = ? AND player_id = ?
            """,
            (map_key, player_id),
        ).fetchone()
        improved = existing is None or score > existing[0]
        try:
            with self._database:
                if improved:
                    created_at = int(time.time())
                    cursor = self._database.execute(
                        """INSERT INTO replays(map_key, player_id, score, accuracy, max_combo, mods, created_at, passed, data)
                           VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)""",
                        (map_key, player_id, score, accuracy_value, max_combo, mods_json, created_at, replay_data),
                    )
                    replay_id = cursor.lastrowid
                    self._database.execute(
                        """
                        INSERT INTO leaderboard (
                            map_key, player_id, player_name, score, accuracy, max_combo, updated_at, photo, mods, replay_id
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        ON CONFLICT(map_key, player_id) DO UPDATE SET
                            player_name = excluded.player_name, score = excluded.score,
                            accuracy = excluded.accuracy, max_combo = excluded.max_combo,
                            updated_at = excluded.updated_at,
                            photo = CASE WHEN ? IS NULL THEN leaderboard.photo ELSE excluded.photo END,
                            mods = excluded.mods, replay_id = excluded.replay_id
                        """,
                        (map_key, player_id, name, score, accuracy_value, max_combo,
                         created_at, photo or "", mods_json, replay_id, photo),
                    )
                    self._database.execute(
                        "DELETE FROM replays WHERE map_key = ? AND player_id = ? AND id != ?",
                        (map_key, player_id, replay_id),
                    )
                else:
                    self._database.execute(
                        """UPDATE leaderboard SET player_name = ?,
                           photo = CASE WHEN ? IS NULL THEN photo ELSE ? END
                           WHERE map_key = ? AND player_id = ?""",
                        (name, photo, photo or "", map_key, player_id),
                    )
        except sqlite3.Error:
            logging.exception("No se pudo guardar el récord y su replay")
            await self._send_control(
                websocket, "leaderboard_error", map_key=map_key,
                scope="submit", reason="No se pudo guardar el récord y su replay.",
            )
            return
        result = self._leaderboard(map_key, player_id)
        await self._send_control(
            websocket,
            "score_submitted",
            map_key=map_key,
            rank=result["player_rank"],
            score=result["player_score"],
        )

    def _leaderboard(self, map_key: str, player_id: Optional[str]) -> dict:
        rows = self._database.execute(
            """
            SELECT l.player_id, COALESCE(p.player_name, l.player_name),
                   l.score, l.accuracy, l.max_combo, l.updated_at,
                   COALESCE(p.photo, l.photo, ''), l.mods, l.replay_id
            FROM leaderboard AS l
            LEFT JOIN profiles AS p ON p.profile_id = l.player_id
            WHERE map_key = ?
            ORDER BY l.score DESC, l.accuracy DESC, l.max_combo DESC,
                     l.updated_at ASC, l.player_id ASC
            LIMIT ?
            """,
            (map_key, MAX_LEADERBOARD_ENTRIES),
        ).fetchall()
        entries = []
        prior_metrics = None
        prior_rank = 0
        for index, row in enumerate(rows, start=1):
            metrics = (row[2], row[3], row[4])
            if metrics != prior_metrics:
                prior_rank = index
                prior_metrics = metrics
            entries.append(
                {
                    "rank": prior_rank,
                    "player_id": row[0],
                    "name": row[1],
                    "score": row[2],
                    "accuracy": row[3],
                    "max_combo": row[4],
                    "created_at": row[5],
                    "photo": row[6],
                    "mods": json.loads(row[7]),
                    "replay_id": row[8],
                }
            )

        player = None
        if player_id is not None:
            player = self._database.execute(
                """
                SELECT score, accuracy, max_combo
                FROM leaderboard
                WHERE map_key = ? AND player_id = ?
                """,
                (map_key, player_id),
            ).fetchone()
        rank = 0
        if player is not None:
            rank = self._database.execute(
                """
                SELECT COUNT(*) + 1
                FROM leaderboard
                WHERE map_key = ?
                    AND (
                        score > ?
                        OR (score = ? AND accuracy > ?)
                        OR (score = ? AND accuracy = ? AND max_combo > ?)
                    )
                """,
                (
                    map_key,
                    player[0],
                    player[0],
                    player[1],
                    player[0],
                    player[1],
                    player[2],
                ),
            ).fetchone()[0]
        return {
            "entries": entries,
            "player_rank": rank,
            "player_score": player[0] if player is not None else 0,
        }

    def _general_leaderboard(self, player_id: str) -> dict:
        rows = self._database.execute(
            """
            SELECT l.player_id,
                   COALESCE(p.player_name, MAX(l.player_name)),
                   safe_sum(l.score),
                   COUNT(*),
                   MAX(l.updated_at),
                   COALESCE(p.photo, '')
            FROM leaderboard AS l
            LEFT JOIN profiles AS p ON p.profile_id = l.player_id
            GROUP BY l.player_id
            ORDER BY safe_sum(l.score) DESC, MAX(l.updated_at) ASC, l.player_id ASC
            LIMIT ?
            """,
            (MAX_LEADERBOARD_ENTRIES,),
        ).fetchall()
        entries = []
        prior_score = None
        prior_rank = 0
        for index, row in enumerate(rows, start=1):
            if row[2] != prior_score:
                prior_rank = index
                prior_score = row[2]
            entries.append(
                {
                    "rank": prior_rank,
                    "player_id": row[0],
                    "name": row[1],
                    "score": row[2],
                    "maps_played": row[3],
                    "photo": row[5],
                }
            )
        player = self._database.execute(
            """
            SELECT safe_sum(score), COUNT(*)
            FROM leaderboard
            WHERE player_id = ?
            """,
            (player_id,),
        ).fetchone()
        player_score = player[0] or 0
        player_maps = player[1] or 0
        rank = 0
        if player_maps:
            rank = self._database.execute(
                """
                SELECT COUNT(*) + 1
                FROM (
                    SELECT player_id, safe_sum(score) AS total_score
                    FROM leaderboard
                    GROUP BY player_id
                )
                WHERE total_score > ?
                """,
                (player_score,),
            ).fetchone()[0]
        return {
            "entries": entries,
            "player_rank": rank,
            "player_score": player_score,
            "maps_played": player_maps,
        }

    @staticmethod
    def _clean_map_key(value: object) -> Optional[str]:
        if not isinstance(value, str):
            return None
        key = value.lower()
        return key if MAP_KEY_PATTERN.fullmatch(key) else None

    @staticmethod
    def _clean_player_id(value: object) -> Optional[str]:
        if not isinstance(value, str):
            return None
        player_id = value.strip()
        return player_id if player_id and len(player_id) <= 128 else None

    @staticmethod
    def _clean_photo(value: object) -> Optional[str]:
        if value == "":
            return ""
        if not isinstance(value, str) or len(value) > MAX_AVATAR_BASE64:
            return None
        try:
            image = base64.b64decode(value, validate=True)
        except (ValueError, binascii.Error):
            return None
        if (
            not image
            or len(image) > MAX_AVATAR_BYTES
            or base64.b64encode(image).decode("ascii") != value
            or not image.startswith(PNG_SIGNATURE)
        ):
            return None

        offset = len(PNG_SIGNATURE)
        compressed = bytearray()
        saw_header = False
        saw_data = False
        saw_end = False
        idat_ended = False
        chunks = 0
        while offset + 12 <= len(image):
            chunks += 1
            if chunks > 128:
                return None
            length = struct.unpack_from(">I", image, offset)[0]
            chunk_type = image[offset + 4 : offset + 8]
            if not all(
                (65 <= character <= 90) or (97 <= character <= 122)
                for character in chunk_type
            ):
                return None
            data_start = offset + 8
            data_end = data_start + length
            chunk_end = data_end + 4
            if length > MAX_AVATAR_BYTES or chunk_end > len(image):
                return None
            chunk_data = image[data_start:data_end]
            expected_crc = struct.unpack_from(">I", image, data_end)[0]
            actual_crc = binascii.crc32(chunk_type + chunk_data) & 0xFFFFFFFF
            if actual_crc != expected_crc:
                return None

            if not saw_header:
                if chunk_type != b"IHDR" or length != 13:
                    return None
                width, height, depth, color_type, compression, filtering, interlace = (
                    struct.unpack(">IIBBBBB", chunk_data)
                )
                if (
                    width != AVATAR_SIZE
                    or height != AVATAR_SIZE
                    or depth != 8
                    or color_type != 6
                    or compression != 0
                    or filtering != 0
                    or interlace != 0
                ):
                    return None
                saw_header = True
            elif chunk_type == b"IDAT":
                if saw_end or idat_ended:
                    return None
                compressed.extend(chunk_data)
                saw_data = True
            elif chunk_type == b"IEND":
                if length != 0 or not saw_data:
                    return None
                saw_end = True
                offset = chunk_end
                break
            elif chunk_type == b"IHDR":
                return None
            else:
                if saw_data:
                    idat_ended = True
                if chunk_type[0] & 0x20 == 0 and chunk_type != b"PLTE":
                    return None
            offset = chunk_end

        if not saw_header or not saw_data or not saw_end or offset != len(image):
            return None
        expected_size = AVATAR_SIZE * (AVATAR_SIZE * 4 + 1)
        try:
            inflater = zlib.decompressobj()
            pixels = inflater.decompress(bytes(compressed), expected_size + 1)
        except zlib.error:
            return None
        if (
            len(pixels) != expected_size
            or not inflater.eof
            or inflater.unused_data
            or inflater.unconsumed_tail
        ):
            return None
        return value if all(
            pixels[row * (AVATAR_SIZE * 4 + 1)] <= 4
            for row in range(AVATAR_SIZE)
        ) else None

    def close(self) -> None:
        self._database.close()

    async def _handle_game(self, websocket: ServerConnection) -> None:
        try:
            async for message in websocket:
                if isinstance(message, bytes):
                    await self._route_packet(websocket, message)
                else:
                    await self._handle_control(websocket, message)
        except ConnectionClosed:
            pass
        finally:
            await self._remove_connection(websocket)

    async def _handle_control(self, websocket: ServerConnection, message: str) -> None:
        try:
            command = json.loads(message)
        except json.JSONDecodeError:
            await self._send_control(websocket, "error", reason="Control inválido")
            return
        if not isinstance(command, dict):
            await self._send_control(websocket, "error", reason="Control inválido")
            return

        operation = command.get("op")
        if operation == "create_room":
            await self._create_room(websocket, command)
        elif operation == "join_room":
            await self._join_room(websocket, command)
        elif operation == "room_update":
            await self._update_room(websocket, command)
        elif operation == "broadcast":
            await self._broadcast_packet(websocket, command)
        elif operation == "send":
            await self._send_packet(websocket, command)
        elif operation == "kick_player":
            await self._kick_player(websocket, command)
        elif operation == "close_room":
            await self._close_room(websocket)
        elif operation == "leave_room":
            await websocket.close(code=1000, reason="Saliste de la sala")
        else:
            await self._send_control(websocket, "error", reason="Operación desconocida")

    async def _create_room(self, websocket: ServerConnection, command: dict) -> None:
        if websocket in self.roles:
            await self._send_control(websocket, "room_error", reason="Esta conexión ya está en una sala")
            return
        if len(self.rooms) >= MAX_ROOMS:
            await self._send_control(websocket, "room_error", reason="El servidor alcanzó el límite de salas")
            return

        room_id = secrets.token_urlsafe(6)
        while room_id in self.rooms:
            room_id = secrets.token_urlsafe(6)
        host_name = self._clean_name(command.get("host"), "Anfitrión", MAX_PLAYER_NAME)
        room_name = self._clean_name(command.get("name"), f"Sala de {host_name}", MAX_ROOM_NAME)
        room = {
            "id": room_id,
            "name": room_name,
            "host": host_name,
            "map": "",
            "status": "waiting",
            "players": {1: websocket},
        }
        self.rooms[room_id] = room
        self.roles[websocket] = {"role": "host", "room_id": room_id, "player_id": 1}
        await self._send_control(websocket, "room_created", room_id=room_id, player_id=1)
        await self._broadcast_rooms()

    async def _join_room(self, websocket: ServerConnection, command: dict) -> None:
        if websocket in self.roles:
            await self._send_control(websocket, "room_error", reason="Esta conexión ya está en una sala")
            return
        room = self.rooms.get(str(command.get("room_id", "")))
        if room is None:
            await self._send_control(websocket, "room_error", reason="La sala ya no está disponible")
            return
        if room["status"] != "waiting":
            await self._send_control(websocket, "room_error", reason="La partida ya comenzó")
            return
        if len(room["players"]) >= MAX_PLAYERS:
            await self._send_control(websocket, "room_error", reason="La sala está llena")
            return

        player_id = next(i for i in range(2, MAX_PLAYERS + 1) if i not in room["players"])
        room["players"][player_id] = websocket
        self.roles[websocket] = {
            "role": "player",
            "room_id": room["id"],
            "player_id": player_id,
        }
        await self._send_control(websocket, "room_joined", room_id=room["id"], player_id=player_id)
        await self._send_control(room["players"][1], "peer_joined", player_id=player_id)
        await self._broadcast_rooms()

    async def _update_room(self, websocket: ServerConnection, command: dict) -> None:
        role = self.roles.get(websocket)
        if role is None or role["role"] != "host":
            return
        room = self.rooms.get(role["room_id"])
        if room is None:
            return
        room["name"] = self._clean_name(command.get("name"), room["name"], MAX_ROOM_NAME)
        room["map"] = self._clean_name(command.get("map"), "", 80)
        room["status"] = "playing" if command.get("playing") is True else "waiting"
        await self._broadcast_rooms()

    async def _route_packet(self, websocket: ServerConnection, packet: bytes) -> None:
        if len(packet) > MAX_PACKET_BYTES:
            await websocket.close(code=1009, reason="Paquete demasiado grande")
            return
        role = self.roles.get(websocket)
        if role is None or role["role"] != "player":
            return
        room = self.rooms.get(role["room_id"])
        if room is None:
            return
        host = room["players"].get(1)
        if host is not None:
            await host.send(role["player_id"].to_bytes(4, "little") + packet)

    async def _broadcast_packet(self, websocket: ServerConnection, command: dict) -> None:
        role = self.roles.get(websocket)
        if role is None or role["role"] != "host":
            return
        packet = self._decode_packet(command.get("data"))
        room = self.rooms.get(role["room_id"])
        if packet is None or room is None:
            return
        for player_id, peer in tuple(room["players"].items()):
            if player_id != 1:
                await peer.send(packet)

    async def _send_packet(self, websocket: ServerConnection, command: dict) -> None:
        role = self.roles.get(websocket)
        if role is None or role["role"] != "host":
            return
        packet = self._decode_packet(command.get("data"))
        room = self.rooms.get(role["room_id"])
        if packet is None or room is None:
            return
        try:
            player_id = int(command.get("player_id", 0))
        except (TypeError, ValueError):
            return
        peer = room["players"].get(player_id)
        if player_id > 1 and peer is not None:
            await peer.send(packet)

    async def _kick_player(self, websocket: ServerConnection, command: dict) -> None:
        role = self.roles.get(websocket)
        player_id = command.get("player_id")
        if role is None or role["role"] != "host" or not isinstance(player_id, int) or isinstance(player_id, bool):
            return
        room = self.rooms.get(role["room_id"])
        if room is None or player_id <= 1:
            return
        peer = room["players"].pop(player_id, None)
        if peer is None:
            return
        self.roles.pop(peer, None)
        await self._send_control(peer, "room_kicked", reason="El anfitrión te expulsó de la sala.")
        await self._send_control(websocket, "peer_left", player_id=player_id)
        await self._broadcast_rooms()
        await peer.close(code=1008, reason="El anfitrión te expulsó de la sala.")

    def _decode_packet(self, encoded: object) -> bytes | None:
        if not isinstance(encoded, str):
            return None
        try:
            packet = base64.b64decode(encoded, validate=True)
        except (ValueError, base64.binascii.Error):
            return None
        if not packet or len(packet) > MAX_PACKET_BYTES:
            return None
        return packet

    async def _close_room(self, websocket: ServerConnection) -> None:
        role = self.roles.get(websocket)
        if role is None or role["role"] != "host":
            return
        room = self.rooms.pop(role["room_id"], None)
        self.roles.pop(websocket, None)
        if room is not None:
            for player_id, peer in tuple(room["players"].items()):
                self.roles.pop(peer, None)
                if player_id != 1:
                    await self._send_control(peer, "host_disconnected")
                    await peer.close(code=1001, reason="El anfitrión cerró la sala")
            await self._broadcast_rooms()

    async def _remove_connection(self, websocket: ServerConnection) -> None:
        role = self.roles.pop(websocket, None)
        if role is None:
            return
        room = self.rooms.get(role["room_id"])
        if room is None:
            return
        if role["role"] == "host":
            self.rooms.pop(role["room_id"], None)
            for player_id, peer in tuple(room["players"].items()):
                self.roles.pop(peer, None)
                if player_id != 1:
                    await self._send_control(peer, "host_disconnected")
                    await peer.close(code=1001, reason="El anfitrión se desconectó")
        else:
            room["players"].pop(role["player_id"], None)
            host = room["players"].get(1)
            if host is not None:
                await self._send_control(host, "peer_left", player_id=role["player_id"])
        await self._broadcast_rooms()

    async def _send_control(self, websocket: ServerConnection, operation: str, **fields: object) -> None:
        payload = {"op": operation, **fields}
        try:
            await websocket.send(json.dumps(payload, ensure_ascii=False))
        except ConnectionClosed:
            pass

    def _room_list(self) -> dict:
        rooms = []
        for room in self.rooms.values():
            if room["status"] != "waiting":
                continue
            rooms.append(
                {
                    "id": room["id"],
                    "name": room["name"],
                    "host": room["host"],
                    "map": room["map"],
                    "status": room["status"],
                    "players": len(room["players"]),
                    "max_players": MAX_PLAYERS,
                }
            )
        return {"op": "rooms", "rooms": rooms}

    async def _send_rooms(self, websocket: ServerConnection) -> None:
        await self._send_control(websocket, "rooms", rooms=self._room_list()["rooms"])

    def _presence_list(self) -> list[dict]:
        presences = sorted(
            self.presence_by_profile.values(),
            key=lambda item: (item["name"].casefold(), item["profile_id"]),
        )
        return [
            {
                "profile_id": item["profile_id"],
                "name": item["name"],
                "photo": item["photo"],
                "status": item["status"],
            }
            for item in presences[:MAX_PRESENCE_ENTRIES]
        ]

    async def _send_presence(self, websocket: ServerConnection) -> None:
        await self._send_control(websocket, "presence", users=self._presence_list())

    async def _broadcast_presence(self) -> None:
        payload = json.dumps(
            {"op": "presence", "users": self._presence_list()},
            ensure_ascii=False,
        )
        dead = []
        for websocket in self.lobby_clients:
            try:
                await websocket.send(payload)
            except ConnectionClosed:
                dead.append(websocket)
        for websocket in dead:
            self.lobby_clients.discard(websocket)
            await self._remove_presence(websocket)

    async def _broadcast_rooms(self) -> None:
        payload = json.dumps(self._room_list(), ensure_ascii=False)
        dead = []
        for websocket in self.lobby_clients:
            try:
                await websocket.send(payload)
            except ConnectionClosed:
                dead.append(websocket)
        for websocket in dead:
            self.lobby_clients.discard(websocket)

    @staticmethod
    def _clean_name(value: object, fallback: str, limit: int) -> str:
        if not isinstance(value, str):
            return fallback
        cleaned = " ".join(value.split()).strip()
        return cleaned[:limit] if cleaned else fallback


async def run(
    host: str,
    port: int,
    leaderboard_path: Optional[Union[str, Path]] = None,
) -> None:
    relay = RoomRelay(leaderboard_path)
    try:
        async with serve(
            relay.handler,
            host,
            port,
            max_size=MAX_WS_MESSAGE_BYTES,
            ping_interval=20,
            ping_timeout=20,
        ):
            logging.info("Beatpulse relay escuchando en ws://%s:%d", host, port)
            await asyncio.Future()
    finally:
        relay.close()


def main() -> None:
    parser = argparse.ArgumentParser(description="Relay WebSocket de salas públicas Beatpulse")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=27016)
    parser.add_argument(
        "--leaderboard-db",
        default=str(Path(__file__).with_name("leaderboard.sqlite3")),
        help="Ruta del SQLite persistente para el ranking global",
    )
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    try:
        asyncio.run(run(args.host, args.port, args.leaderboard_db))
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
