#!/usr/bin/env python3
import argparse
import asyncio
import base64
import json
import logging
import math
import re
import secrets
import sqlite3
import time
from pathlib import Path
from typing import Optional, Union
from urllib.parse import urlsplit

from websockets.asyncio.server import ServerConnection, serve
from websockets.exceptions import ConnectionClosed

MAX_PLAYERS = 8
MAX_ROOMS = 128
MAX_PACKET_BYTES = (1 << 20) + 8
MAX_WS_MESSAGE_BYTES = 2 * MAX_PACKET_BYTES
MAX_ROOM_NAME = 48
MAX_PLAYER_NAME = 24
MAX_LEADERBOARD_ENTRIES = 10
MAX_SCORE = (1 << 63) - 1
MAP_KEY_PATTERN = re.compile(r"^[0-9a-f]{64}$")


class RoomRelay:
    def __init__(self, leaderboard_path: Optional[Union[str, Path]] = None) -> None:
        self.rooms: dict[str, dict] = {}
        self.roles: dict[ServerConnection, dict] = {}
        self.lobby_clients: set[ServerConnection] = set()
        if leaderboard_path is None:
            leaderboard_path = Path(__file__).with_name("leaderboard.sqlite3")
        if str(leaderboard_path) != ":memory:":
            Path(leaderboard_path).parent.mkdir(parents=True, exist_ok=True)
        self._database = sqlite3.connect(str(leaderboard_path))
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
                PRIMARY KEY (map_key, player_id)
            )
            """
        )
        self._database.execute(
            """
            CREATE INDEX IF NOT EXISTS leaderboard_map_order
            ON leaderboard(map_key, score DESC, accuracy DESC, max_combo DESC)
            """
        )
        self._database.commit()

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
                elif operation == "leaderboard_submit":
                    await self._submit_leaderboard_score(websocket, command)
                else:
                    await self._send_control(websocket, "lobby_error", reason="Operación desconocida")
        except ConnectionClosed:
            pass
        finally:
            self.lobby_clients.discard(websocket)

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

    async def _submit_leaderboard_score(self, websocket: ServerConnection, command: dict) -> None:
        map_key = self._clean_map_key(command.get("map_key"))
        player_id = self._clean_player_id(command.get("player_id"))
        name = self._clean_name(command.get("name"), "Jugador", MAX_PLAYER_NAME)
        score = command.get("score")
        accuracy = command.get("accuracy")
        max_combo = command.get("max_combo")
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
        ):
            await self._send_control(
                websocket,
                "leaderboard_error",
                map_key=str(command.get("map_key", ""))[:64],
                reason="Datos de puntuación inválidos",
            )
            return

        accuracy_value = float(accuracy)
        best_score = (score, accuracy_value, max_combo)
        existing = self._database.execute(
            """
            SELECT score, accuracy, max_combo
            FROM leaderboard
            WHERE map_key = ? AND player_id = ?
            """,
            (map_key, player_id),
        ).fetchone()
        if existing is None:
            self._database.execute(
                """
                INSERT INTO leaderboard (
                    map_key, player_id, player_name, score, accuracy, max_combo, updated_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (map_key, player_id, name, score, accuracy_value, max_combo, int(time.time())),
            )
        elif best_score > existing:
            self._database.execute(
                """
                UPDATE leaderboard
                SET player_name = ?, score = ?, accuracy = ?, max_combo = ?, updated_at = ?
                WHERE map_key = ? AND player_id = ?
                """,
                (
                    name,
                    score,
                    accuracy_value,
                    max_combo,
                    int(time.time()),
                    map_key,
                    player_id,
                ),
            )
        else:
            self._database.execute(
                """
                UPDATE leaderboard
                SET player_name = ?
                WHERE map_key = ? AND player_id = ?
                """,
                (name, map_key, player_id),
            )
        self._database.commit()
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
            SELECT player_id, player_name, score, accuracy, max_combo, updated_at
            FROM leaderboard
            WHERE map_key = ?
            ORDER BY score DESC, accuracy DESC, max_combo DESC, updated_at ASC, player_id ASC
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
