import asyncio
import base64
import binascii
from contextlib import closing
import hashlib
import json
import shutil
import sqlite3
import struct
import tempfile
import time
import unittest
import zlib
from pathlib import Path

from websockets.asyncio.client import connect
from websockets.asyncio.server import serve

from relay import MAX_SCORE, RoomRelay
from migrate_accounts import migrate
from osr_codec import decode_osr, decode_replay, encode_replay


def _png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    checksum = binascii.crc32(chunk_type + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", checksum)


def _avatar_png(size: int = 128) -> str:
    header = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    pixels = (b"\x00" + bytes(size * 4)) * size
    png = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", header)
        + _png_chunk(b"IDAT", zlib.compress(pixels))
        + _png_chunk(b"IEND", b"")
    )
    return base64.b64encode(png).decode("ascii")


def _replay(map_key: str, score: int, combo: int, mods: list[str] | None = None) -> str:
    replay = {
        "format": 1, "map_sha256": map_key, "map_md5": "b" * 32,
        "player": "Test", "frames": [[0, 256, 192, 0]],
        "counts": [1, 0, 0, 0, 0, 0], "score": score,
        "combo": combo, "perfect": True, "mods": mods or [],
    }
    return base64.b64encode(encode_replay(replay)).decode("ascii")


class RoomRelayTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self) -> None:
        self.relay = RoomRelay(":memory:")
        self.server = await serve(self.relay.handler, "127.0.0.1", 0, max_size=8 << 20)
        self.port = self.server.sockets[0].getsockname()[1]
        self.url = f"ws://127.0.0.1:{self.port}"

    async def asyncTearDown(self) -> None:
        self.server.close()
        await self.server.wait_closed()
        self.relay.close()

    async def _json(self, websocket):
        return json.loads(await websocket.recv())

    async def _account(self, websocket, name: str, register: bool = True):
        await asyncio.sleep(1.05)
        await websocket.send(json.dumps({
            "op": "account_register" if register else "account_login",
            "username": name,
            "password": "test-password-123",
        }))
        message = await self._json(websocket)
        self.assertEqual(message["op"], "account_authenticated", message)
        return message

    async def test_replays_are_saved_per_score_and_sent_only_on_request(self) -> None:
        map_key = "a" * 64
        async with connect(f"{self.url}/lobby") as client:
            await self._json(client)
            await self._json(client)
            player_id = (await self._account(client, "Replay Player"))["account_id"]

            def submission(score: int, recorded_score: int) -> dict:
                replay = {
                    "format": 1, "map_sha256": map_key, "map_md5": "b" * 32,
                    "player": "impersonated", "frames": [[0, 256, 192, 0], [1000, 50, 60, 4]],
                    "counts": [1, 0, 0, 0, 0, 0], "score": recorded_score,
                    "combo": 1, "perfect": True, "mods": [],
                }
                return {
                    "op": "leaderboard_submit", "map_key": map_key, "score": score,
                    "accuracy": 1.0, "max_combo": 1, "mods": [],
                    "replay": base64.b64encode(encode_replay(replay)).decode("ascii"),
                }

            await client.send(json.dumps(submission(1000, 1000)))
            self.assertEqual((await self._json(client))["op"], "score_submitted")
            await client.send(json.dumps(submission(500, 500)))
            self.assertEqual((await self._json(client))["op"], "score_submitted")
            await client.send(json.dumps(submission(2000, 1000)))
            self.assertEqual((await self._json(client))["op"], "leaderboard_error")
            await client.send(json.dumps({"op": "leaderboard_get", "map_key": map_key, "player_id": player_id}))
            best = (await self._json(client))["entries"][0]
            self.assertEqual(best["score"], 1000)
            self.assertIsInstance(best["replay_id"], int)
            self.assertNotIn("replay", best)

            await client.send(json.dumps({"op": "replay_list", "map_key": map_key, "player_id": player_id}))
            history = (await self._json(client))["entries"]
            self.assertEqual([entry["score"] for entry in history], [1000])
            self.assertTrue(all("data" not in entry for entry in history))
            await client.send(json.dumps({"op": "replay_get", "replay_id": best["replay_id"]}))
            replay = decode_replay(base64.b64decode((await self._json(client))["data"]))
            self.assertEqual(replay["player"], "Replay Player")
            self.assertEqual(replay["score"], 1000)

            await client.send(json.dumps({"op": "replay_export_osr", "replay_id": best["replay_id"]}))
            osr = base64.b64decode((await self._json(client))["data"])
            self.assertEqual(decode_osr(osr)["map_md5"], "b" * 32)
            await client.send(json.dumps({
                "op": "replay_import_osr", "data": base64.b64encode(osr).decode("ascii")
            }))
            imported = decode_replay(base64.b64decode((await self._json(client))["data"]))
            self.assertEqual(imported["frames"], replay["frames"])

            failed = submission(250, 250)
            failed["op"] = "replay_save"
            await client.send(json.dumps(failed))
            self.assertEqual((await self._json(client))["op"], "replay_error")
            await client.send(json.dumps({"op": "replay_list", "map_key": map_key, "player_id": player_id}))
            entries = (await self._json(client))["entries"]
            self.assertEqual([entry["score"] for entry in entries], [1000])

            await client.send(json.dumps({
                "op": "leaderboard_submit", "map_key": map_key, "score": 3000,
                "accuracy": 1.0, "max_combo": 1, "mods": [],
            }))
            self.assertEqual((await self._json(client))["op"], "leaderboard_error")
            await client.send(json.dumps(submission(3000, 3000)))
            self.assertEqual((await self._json(client))["op"], "score_submitted")
            await client.send(json.dumps({"op": "leaderboard_get", "map_key": map_key, "player_id": player_id}))
            updated = (await self._json(client))["entries"][0]
            self.assertEqual(updated["score"], 3000)
            self.assertGreater(updated["created_at"], 0)
            self.assertNotEqual(updated["replay_id"], best["replay_id"])
            await client.send(json.dumps({"op": "replay_get", "replay_id": best["replay_id"]}))
            self.assertEqual((await self._json(client))["op"], "replay_error")
            await client.send(json.dumps({"op": "replay_list", "map_key": map_key, "player_id": player_id}))
            self.assertEqual([entry["score"] for entry in (await self._json(client))["entries"]], [3000])
            await client.send(json.dumps(submission(3000, 3000)))
            self.assertEqual((await self._json(client))["op"], "score_submitted")
            await client.send(json.dumps({"op": "leaderboard_get", "map_key": map_key, "player_id": player_id}))
            self.assertEqual((await self._json(client))["entries"][0]["replay_id"], updated["replay_id"])
            self.relay._database.execute(
                """CREATE TRIGGER fail_replay_delete BEFORE DELETE ON replays
                   BEGIN SELECT RAISE(FAIL, 'test failure'); END"""
            )
            self.relay._database.commit()
            with self.assertLogs(level="ERROR"):
                await client.send(json.dumps(submission(4000, 4000)))
                self.assertEqual((await self._json(client))["op"], "leaderboard_error")
            await client.send(json.dumps({"op": "leaderboard_get", "map_key": map_key, "player_id": player_id}))
            restored = (await self._json(client))["entries"][0]
            self.assertEqual((restored["score"], restored["replay_id"]), (3000, updated["replay_id"]))
            await client.send(json.dumps({"op": "replay_list", "map_key": map_key, "player_id": player_id}))
            self.assertEqual([entry["score"] for entry in (await self._json(client))["entries"]], [3000])

    async def test_replay_history_paginates_without_sending_data(self) -> None:
        map_key, player_id = "a" * 64, "player"
        self.relay._database.executemany(
            """INSERT INTO replays(map_key, player_id, score, accuracy, max_combo, mods, created_at, data)
               VALUES (?, ?, ?, 1, 1, '[]', 0, ?)""",
            [(map_key, player_id, score, b"test") for score in range(53)],
        )
        self.relay._database.commit()
        async with connect(f"{self.url}/lobby") as client:
            await self._json(client)
            await self._json(client)
            command = {"op": "replay_list", "map_key": map_key, "player_id": player_id}
            await client.send(json.dumps(command))
            first = await self._json(client)
            self.assertEqual(len(first["entries"]), 50)
            self.assertTrue(all("data" not in entry for entry in first["entries"]))
            command["before"] = first["next_before"]
            await client.send(json.dumps(command))
            second = await self._json(client)
            self.assertEqual([entry["score"] for entry in second["entries"]], [2, 1, 0])
            self.assertEqual(second["next_before"], 0)

    def test_existing_replay_table_is_migrated_without_losing_data(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "existing.sqlite3"
            with closing(sqlite3.connect(path)) as database:
                database.execute(
                    """CREATE TABLE replays (
                        id INTEGER PRIMARY KEY, map_key TEXT NOT NULL, player_id TEXT NOT NULL,
                        score INTEGER NOT NULL, accuracy REAL NOT NULL, max_combo INTEGER NOT NULL,
                        mods TEXT NOT NULL, created_at INTEGER NOT NULL, data BLOB NOT NULL
                    )"""
                )
                database.execute(
                    "INSERT INTO replays VALUES (1, ?, 'player', 1, 1, 1, '[]', 0, ?)",
                    ("a" * 64, b"existing"),
                )
                database.commit()
            relay = RoomRelay(path)
            try:
                self.assertEqual(
                    relay._database.execute("SELECT passed, data FROM replays").fetchone(),
                    (1, b"existing"),
                )
                self.assertEqual(relay._database.execute("PRAGMA integrity_check").fetchone()[0], "ok")
            finally:
                relay.close()

    async def test_room_discovery_join_and_packet_routing(self) -> None:
        async with (
            connect(f"{self.url}/lobby") as lobby,
            connect(f"{self.url}/sala") as host,
            connect(f"{self.url}/sala") as guest,
        ):
            self.assertEqual((await self._json(lobby))["rooms"], [])
            self.assertEqual((await self._json(lobby))["op"], "presence")
            await host.send(json.dumps({"op": "create_room", "name": "Sala de prueba", "host": "Host"}))
            created = await self._json(host)
            self.assertEqual(created["op"], "room_created")
            room_id = created["room_id"]
            self.assertIn(room_id, self.relay.rooms)
            salas = await self._json(lobby)
            self.assertEqual(salas["rooms"][0]["name"], "Sala de prueba")

            await guest.send(json.dumps({"op": "join_room", "room_id": room_id}))
            joined = await self._json(guest)
            peer_joined = await self._json(host)
            self.assertEqual(joined["op"], "room_joined")
            self.assertEqual(peer_joined, {"op": "peer_joined", "player_id": 2})
            await self._json(lobby)

            payload = b"welcome-packet"
            await host.send(json.dumps({
                "op": "send",
                "player_id": 2,
                "data": base64.b64encode(payload).decode("ascii"),
            }))
            self.assertEqual(await guest.recv(), payload)

            guest_packet = b"score-packet"
            await guest.send(guest_packet)
            self.assertEqual(await host.recv(), (2).to_bytes(4, "little") + guest_packet)

            await host.send(json.dumps({"op": "room_update", "map": "Test map", "playing": True}))
            self.assertEqual((await self._json(lobby))["rooms"], [])

            await host.send(json.dumps({"op": "close_room"}))
            disconnected = await self._json(guest)
            self.assertEqual(disconnected["op"], "host_disconnected")
            self.assertNotIn(room_id, self.relay.rooms)
            self.assertEqual((await self._json(lobby))["rooms"], [])

    async def test_room_name_is_sanitized_and_full_rooms_are_rejected(self) -> None:
        async with connect(f"{self.url}/sala") as host:
            await host.send(json.dumps({
                "op": "create_room",
                "name": "  " + "x" * 100,
                "host": " Host   One ",
            }))
            created = await self._json(host)
            room = self.relay.rooms[created["room_id"]]
            self.assertEqual(room["name"], "x" * 48)
            self.assertEqual(room["host"], "Host One")

            guests = []
            try:
                for _ in range(7):
                    guest = await connect(f"{self.url}/sala")
                    guests.append(guest)
                    await guest.send(json.dumps({"op": "join_room", "room_id": created["room_id"]}))
                    self.assertEqual((await self._json(guest))["op"], "room_joined")
                    await self._json(host)
                rejected = await connect(f"{self.url}/sala")
                try:
                    await rejected.send(json.dumps({"op": "join_room", "room_id": created["room_id"]}))
                    self.assertEqual((await self._json(rejected))["op"], "room_error")
                finally:
                    await rejected.close()
            finally:
                for guest in guests:
                    await guest.close()

    async def test_only_host_can_kick_a_room_player(self) -> None:
        async with (
            connect(f"{self.url}/sala") as host,
            connect(f"{self.url}/sala") as guest,
        ):
            await host.send(json.dumps({"op": "create_room"}))
            room_id = (await self._json(host))["room_id"]
            await guest.send(json.dumps({"op": "join_room", "room_id": room_id}))
            guest_id = (await self._json(guest))["player_id"]
            await self._json(host)
            await guest.send(json.dumps({"op": "kick_player", "player_id": 1}))
            await host.send(json.dumps({"op": "kick_player", "player_id": 1}))
            await host.send(json.dumps({"op": "kick_player", "player_id": guest_id}))
            self.assertEqual((await self._json(guest))["op"], "room_kicked")
            self.assertEqual(await self._json(host), {"op": "peer_left", "player_id": guest_id})
            self.assertEqual(list(self.relay.rooms[room_id]["players"]), [1])

    async def test_global_leaderboard_keeps_best_score_and_ranks_players(self) -> None:
        map_key = "a" * 64
        async with connect(f"{self.url}/lobby") as lobby:
            await self._json(lobby)
            await self._json(lobby)
            one = (await self._account(lobby, "Player One"))["account_id"]
            await lobby.send(json.dumps({
                "op": "leaderboard_submit",
                "map_key": map_key,
                "player_id": "player-one",
                "name": "  Player   One ",
                "score": 1000,
                "accuracy": 0.98,
                "max_combo": 50,
                "mods": ["HD", "DT"],
                "replay": _replay(map_key, 1000, 50, ["HD", "DT"]),
            }))
            self.assertEqual((await self._json(lobby))["rank"], 1)

            two = (await self._account(lobby, "Player Two"))["account_id"]
            await lobby.send(json.dumps({
                "op": "leaderboard_submit",
                "map_key": map_key,
                "player_id": "player-two",
                "name": "Player Two",
                "score": 2000,
                "accuracy": 0.90,
                "max_combo": 80,
                "replay": _replay(map_key, 2000, 80),
            }))
            self.assertEqual((await self._json(lobby))["rank"], 1)

            await self._account(lobby, "Player One", False)
            await lobby.send(json.dumps({
                "op": "leaderboard_submit",
                "map_key": map_key,
                "player_id": "player-one",
                "name": "Player One Updated",
                "score": 500,
                "accuracy": 0.50,
                "max_combo": 10,
                "mods": ["EZ"],
                "replay": _replay(map_key, 500, 10, ["EZ"]),
            }))
            self.assertEqual((await self._json(lobby))["rank"], 2)

            await lobby.send(json.dumps({
                "op": "leaderboard_get",
                "map_key": map_key,
                "player_id": one,
            }))
            result = await self._json(lobby)
            self.assertEqual(result["op"], "leaderboard")
            self.assertEqual(result["player_rank"], 2)
            self.assertEqual(result["player_score"], 1000)
            self.assertEqual([entry["player_id"] for entry in result["entries"]], [
                two,
                one,
            ])
            self.assertEqual(result["entries"][1]["name"], "Player One")
            self.assertEqual(result["entries"][1]["mods"], ["DT", "HD"])

            await lobby.send(json.dumps({
                "op": "leaderboard_submit", "map_key": map_key,
                "player_id": "player-one", "name": "Player One",
                "score": 9000, "accuracy": 1.0, "max_combo": 100,
                "mods": ["DT", "HT"],
            }))
            self.assertEqual((await self._json(lobby))["op"], "leaderboard_error")
            self.assertEqual(self.relay._leaderboard(map_key, one)["player_score"], 1000)

            for mods in (["RX"], ["AP"], ["NC", "HT"], ["PF", "NF"]):
                await lobby.send(json.dumps({
                    "op": "leaderboard_submit", "map_key": map_key,
                    "score": 9000, "accuracy": 1.0, "max_combo": 100, "mods": mods,
                }))
                self.assertEqual((await self._json(lobby))["op"], "leaderboard_error")
                self.assertEqual(self.relay._leaderboard(map_key, one)["player_score"], 1000)
            await lobby.send(json.dumps({
                "op": "leaderboard_submit", "map_key": map_key,
                "score": 1100, "accuracy": 1.0, "max_combo": 100,
                "mods": ["NC", "PF", "FL", "SO"],
                "replay": _replay(map_key, 1100, 100, ["NC", "PF", "FL", "SO"]),
            }))
            self.assertEqual((await self._json(lobby))["op"], "score_submitted")

            await lobby.send(json.dumps({
                "op": "leaderboard_submit",
                "map_key": "invalid",
                "player_id": "player-one",
                "name": "Player One",
                "score": 9000,
                "accuracy": 1.0,
                "max_combo": 100,
            }))
            invalid = await self._json(lobby)
            self.assertEqual(invalid["op"], "leaderboard_error")
            self.assertEqual(self.relay._leaderboard(map_key, one)["player_score"], 1100)

    async def test_global_leaderboard_survives_relay_restart(self) -> None:
        map_key = "b" * 64
        directory = Path(__file__).with_name(f".relay-test-{time.time_ns()}")
        directory.mkdir()
        database_path = directory / "scores.sqlite3"
        relay = RoomRelay(database_path)
        server = await serve(relay.handler, "127.0.0.1", 0)
        port = server.sockets[0].getsockname()[1]
        try:
            async with connect(f"ws://127.0.0.1:{port}/lobby") as lobby:
                await self._json(lobby)
                await self._json(lobby)
                account_id = (await self._account(lobby, "Persistent"))["account_id"]
                await lobby.send(json.dumps({
                    "op": "leaderboard_submit",
                    "map_key": map_key,
                    "player_id": "persistent-player",
                    "name": "Persistent",
                    "score": 5000,
                    "accuracy": 0.99,
                    "max_combo": 300,
                    "replay": _replay(map_key, 5000, 300),
                }))
                self.assertEqual((await self._json(lobby))["op"], "score_submitted")
        finally:
            server.close()
            await server.wait_closed()
            relay.close()

        restarted = RoomRelay(database_path)
        try:
            result = restarted._leaderboard(map_key, account_id)
            self.assertEqual(result["player_rank"], 1)
            self.assertEqual(result["player_score"], 5000)
        finally:
            restarted.close()
            shutil.rmtree(directory)

    async def test_general_leaderboard_sums_best_scores_per_difficulty(self) -> None:
        photo = _avatar_png()
        async with connect(f"{self.url}/lobby") as lobby:
            await self._json(lobby)
            await self._json(lobby)
            profile_a = (await self._account(lobby, "Player A"))["account_id"]
            for map_key, score in (("c" * 64, 1200), ("d" * 64, 2300)):
                await lobby.send(json.dumps({
                    "op": "leaderboard_submit",
                    "map_key": map_key,
                    "player_id": "profile-a",
                    "name": "Player A",
                    "photo": photo,
                    "score": score,
                    "accuracy": 0.99,
                    "max_combo": 40,
                    "replay": _replay(map_key, score, 40),
                }))
                self.assertEqual((await self._json(lobby))["op"], "score_submitted")

            await self._account(lobby, "Player B")
            await lobby.send(json.dumps({
                "op": "leaderboard_submit",
                "map_key": "c" * 64,
                "player_id": "profile-b",
                "name": "Player B",
                "score": 3000,
                "accuracy": 0.99,
                "max_combo": 40,
                "replay": _replay("c" * 64, 3000, 40),
            }))
            self.assertEqual((await self._json(lobby))["op"], "score_submitted")

            await self._account(lobby, "Player A", False)
            await lobby.send(json.dumps({
                "op": "leaderboard_submit",
                "map_key": "c" * 64,
                "player_id": "profile-a",
                "name": "Player A",
                "photo": photo,
                "score": 100,
                "accuracy": 0.5,
                "max_combo": 1,
                "replay": _replay("c" * 64, 100, 1),
            }))
            self.assertEqual((await self._json(lobby))["op"], "score_submitted")

            await lobby.send(json.dumps({
                "op": "leaderboard_general_get",
                "player_id": profile_a,
            }))
            result = await self._json(lobby)
            self.assertEqual(result["op"], "leaderboard_general")
            self.assertEqual(result["player_rank"], 1)
            self.assertEqual(result["player_score"], 3500)
            self.assertEqual(result["maps_played"], 2)
            self.assertEqual(result["entries"][0]["player_id"], profile_a)
            self.assertEqual(result["entries"][0]["score"], 3500)
            self.assertEqual(result["entries"][0]["photo"], photo)

            await lobby.send(json.dumps({
                "op": "profile_update",
                "profile_id": "profile-a",
                "name": "Current Name",
                "photo": photo,
            }))
            self.assertEqual((await self._json(lobby))["op"], "profile_updated")
            await lobby.send(json.dumps({
                "op": "profile_update",
                "profile_id": "profile-a",
                "name": "Renamed",
                "photo": "file:///home/player/avatar.png",
            }))
            self.assertEqual((await self._json(lobby))["op"], "profile_error")

            await lobby.send(json.dumps({
                "op": "leaderboard_get",
                "map_key": "c" * 64,
                "player_id": "profile-a",
            }))
            map_result = await self._json(lobby)
            self.assertEqual(map_result["entries"][1]["name"], "Player A")
            self.assertEqual(map_result["entries"][1]["photo"], photo)

            large_profile = (await self._account(lobby, "Large Player"))["account_id"]
            for map_key in ("f" * 64, "0" * 64):
                await lobby.send(json.dumps({
                    "op": "leaderboard_submit",
                    "map_key": map_key,
                    "player_id": large_profile,
                    "name": "Large",
                    "score": MAX_SCORE,
                    "accuracy": 1.0,
                    "max_combo": 1,
                    "replay": _replay(map_key, MAX_SCORE, 1),
                }))
                self.assertEqual((await self._json(lobby))["op"], "score_submitted")
            await lobby.send(json.dumps({
                "op": "leaderboard_general_get",
                "player_id": large_profile,
            }))
            large_result = await self._json(lobby)
            self.assertEqual(large_result["player_score"], MAX_SCORE)

    async def test_presence_broadcasts_validated_profiles_and_removes_disconnects(self) -> None:
        photo = _avatar_png()
        async with (
            connect(f"{self.url}/lobby") as first,
            connect(f"{self.url}/lobby") as second,
        ):
            for lobby in (first, second):
                self.assertEqual((await self._json(lobby))["op"], "rooms")
                self.assertEqual((await self._json(lobby))["op"], "presence")

            online_profile = (await self._account(first, "Online Player"))["account_id"]
            await first.send(json.dumps({
                "op": "presence_update",
                "profile_id": "online-profile",
                "name": "  Online   Player ",
                "photo": photo,
                "status": "menu",
            }))
            self.assertEqual((await self._json(first))["op"], "presence_updated")
            first_snapshot = await self._json(first)
            second_snapshot = await self._json(second)
            self.assertEqual(first_snapshot["users"][0]["name"], "Online Player")
            self.assertEqual(first_snapshot["users"][0]["photo"], photo)
            self.assertEqual(first_snapshot["users"][0]["status"], "menu")
            self.assertEqual(second_snapshot["users"], first_snapshot["users"])

            await first.send(json.dumps({
                "op": "presence_update",
                "profile_id": "online-profile",
                "name": "Online Player",
                "photo": photo,
                "status": "jugando",
            }))
            self.assertEqual((await self._json(first))["op"], "presence_updated")
            self.assertEqual((await self._json(first))["users"][0]["status"], "jugando")
            self.assertEqual((await self._json(second))["users"][0]["status"], "jugando")

            await first.send(json.dumps({
                "op": "presence_update",
                "profile_id": "online-profile",
                "name": "Online Player",
                "photo": "not-an-image",
                "status": "jugando",
            }))
            self.assertEqual((await self._json(first))["op"], "presence_error")
            self.assertEqual(self.relay.presence_by_profile[online_profile]["photo"], photo)
            await first.send(json.dumps({
                "op": "presence_update",
                "profile_id": "online-profile",
                "name": "Online Player",
                "photo": photo,
                "status": [],
            }))
            self.assertEqual((await self._json(first))["op"], "presence_error")
            self.assertEqual(self.relay.presence_by_profile[online_profile]["status"], "jugando")
            await first.close()
            self.assertEqual((await self._json(second))["users"], [])
            self.assertNotIn(online_profile, self.relay.presence_by_profile)

    async def test_avatar_validator_enforces_png_shape_and_byte_limit(self) -> None:
        valid = _avatar_png()
        self.assertEqual(RoomRelay._clean_photo(valid), valid)
        self.assertIsNone(RoomRelay._clean_photo(_avatar_png(512)))
        self.assertIsNone(RoomRelay._clean_photo(base64.b64encode(b"not png").decode("ascii")))
        corrupt_crc = bytearray(base64.b64decode(valid))
        corrupt_crc[-1] ^= 0x01
        self.assertIsNone(
            RoomRelay._clean_photo(base64.b64encode(corrupt_crc).decode("ascii"))
        )
        too_large = base64.b64encode(
            b"\x89PNG\r\n\x1a\n" + bytes(96 * 1024 + 1)
        ).decode("ascii")
        self.assertIsNone(RoomRelay._clean_photo(too_large))

    async def test_accounts_protect_identity_and_revoke_sessions(self) -> None:
        key = "a" * 64
        async with (
            connect(f"{self.url}/lobby") as first,
            connect(f"{self.url}/lobby") as second,
        ):
            for ws in (first, second):
                await self._json(ws)
                await self._json(ws)
            for command, error in (
                ({"op": "profile_update", "profile_id": "victim", "photo": ""}, "profile_error"),
                ({"op": "presence_update", "profile_id": "victim", "photo": "", "status": "menu"}, "presence_error"),
                ({"op": "leaderboard_submit", "map_key": key, "player_id": "victim", "score": 1, "accuracy": 1, "max_combo": 1}, "leaderboard_error"),
            ):
                await second.send(json.dumps(command))
                self.assertEqual((await self._json(second))["op"], error)
            owner = await self._account(first, "Original")
            salt, digest = self.relay._database.execute(
                "SELECT salt, password_hash FROM accounts WHERE account_id = ?", (owner["account_id"],)
            ).fetchone()
            self.assertEqual(len(salt), 16)
            self.assertNotEqual(digest, b"test-password-123")

            await second.send(json.dumps({
                "op": "account_register", "username": "original", "password": "test-password-123"
            }))
            self.assertEqual((await self._json(second))["op"], "account_error")
            await asyncio.sleep(1.05)
            await second.send(json.dumps({
                "op": "account_login", "username": "Original", "password": "incorrect-password"
            }))
            self.assertEqual((await self._json(second))["op"], "account_error")
            attacker = await self._account(second, "Other Player")
            await second.send(json.dumps({
                "op": "leaderboard_submit", "map_key": key,
                "player_id": owner["account_id"], "name": "Original",
                "score": 1234, "accuracy": 1, "max_combo": 1,
                "replay": _replay(key, 1234, 1)
            }))
            self.assertEqual((await self._json(second))["op"], "score_submitted")
            self.assertEqual(self.relay._leaderboard(key, owner["account_id"])["player_score"], 0)
            self.assertEqual(self.relay._leaderboard(key, attacker["account_id"])["player_score"], 1234)
            self.assertEqual(self.relay._leaderboard(key, attacker["account_id"])["entries"][0]["name"], "Other Player")

            await second.send(json.dumps({"op": "account_resume", "token": owner["token"]}))
            self.assertEqual((await self._json(second))["account_id"], owner["account_id"])
            self.assertEqual((await self._json(first))["op"], "account_expired")
            await first.send(json.dumps({"op": "profile_update", "photo": ""}))
            self.assertEqual((await self._json(first))["op"], "profile_error")
            await second.send(json.dumps({"op": "account_logout"}))
            self.assertEqual((await self._json(second))["op"], "account_logged_out")
            await first.send(json.dumps({"op": "account_resume", "token": owner["token"]}))
            self.assertEqual((await self._json(first))["op"], "account_error")

    async def test_remembered_session_survives_restart_and_logout_revokes_it(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "sessions.sqlite3"
            relay = RoomRelay(path)
            async with serve(relay.handler, "127.0.0.1", 0) as server:
                url = f"ws://127.0.0.1:{server.sockets[0].getsockname()[1]}/lobby"
                async with connect(url) as client:
                    await self._json(client)
                    await self._json(client)
                    await client.send(json.dumps({
                        "op": "account_register", "username": "Remembered",
                        "password": "test-password-123", "remember": True,
                    }))
                    account = await self._json(client)
                    self.assertTrue(account["remembered"])
                    stored = relay._database.execute(
                        "SELECT token_hash FROM remembered_sessions"
                    ).fetchone()[0]
                    self.assertEqual(stored, hashlib.sha256(account["token"].encode("ascii")).digest())
                    self.assertNotEqual(stored, account["token"].encode("ascii"))
            relay.close()

            relay = RoomRelay(path)
            async with serve(relay.handler, "127.0.0.1", 0) as server:
                url = f"ws://127.0.0.1:{server.sockets[0].getsockname()[1]}/lobby"
                async with connect(url) as client, connect(url) as other:
                    for websocket in (client, other):
                        await self._json(websocket)
                        await self._json(websocket)
                    await client.send(json.dumps({"op": "account_resume", "token": account["token"]}))
                    resumed = await self._json(client)
                    self.assertEqual(resumed["account_id"], account["account_id"])
                    self.assertTrue(resumed["remembered"])
                    await other.send(json.dumps({"op": "account_resume", "token": account["token"]}))
                    expired = await self._json(client)
                    self.assertEqual(expired["op"], "account_expired")
                    self.assertFalse(expired["token_revoked"])
                    self.assertTrue((await self._json(other))["remembered"])
                    await other.send(json.dumps({"op": "account_logout"}))
                    self.assertEqual((await self._json(other))["op"], "account_logged_out")
            relay.close()

            relay = RoomRelay(path)
            async with serve(relay.handler, "127.0.0.1", 0) as server:
                url = f"ws://127.0.0.1:{server.sockets[0].getsockname()[1]}/lobby"
                async with connect(url) as client:
                    await self._json(client)
                    await self._json(client)
                    await client.send(json.dumps({"op": "account_resume", "token": account["token"]}))
                    self.assertEqual((await self._json(client))["op"], "account_error")
            relay.close()

    async def test_new_login_revokes_the_previous_remembered_token(self) -> None:
        async with (
            connect(f"{self.url}/lobby") as first,
            connect(f"{self.url}/lobby") as second,
        ):
            for websocket in (first, second):
                await self._json(websocket)
                await self._json(websocket)
            await first.send(json.dumps({
                "op": "account_register", "username": "Previous Session",
                "password": "test-password-123", "remember": True,
            }))
            original = await self._json(first)
            self.assertTrue(original["remembered"])
            await second.send(json.dumps({
                "op": "account_login", "username": "Previous Session",
                "password": "test-password-123",
            }))
            expired = await self._json(first)
            self.assertEqual(expired["op"], "account_expired")
            self.assertTrue(expired["token_revoked"])
            current = await self._json(second)
            self.assertFalse(current["remembered"])
            await first.send(json.dumps({"op": "account_resume", "token": original["token"]}))
            self.assertEqual((await self._json(first))["op"], "account_error")
            self.assertEqual(self.relay._database.execute(
                "SELECT COUNT(*) FROM remembered_sessions"
            ).fetchone()[0], 0)

    async def test_account_rate_limit_applies_across_connections(self) -> None:
        async with connect(f"{self.url}/lobby") as owner:
            await self._json(owner)
            await self._json(owner)
            registered = await self._account(owner, "Rate Limited")
            for _ in range(6):
                async with connect(f"{self.url}/lobby") as attempt:
                    await self._json(attempt)
                    await self._json(attempt)
                    await attempt.send(json.dumps({
                        "op": "account_login", "username": "Rate Limited", "password": "wrong-password"
                    }))
                    result = await self._json(attempt)
                    self.assertEqual(result["op"], "account_error")
            self.assertIn("Demasiados intentos", result["reason"])
            token_hash = hashlib.sha256(registered["token"].encode("ascii")).digest()
            self.relay.sessions[token_hash] = (registered["account_id"], time.monotonic() - 1)
            await owner.send(json.dumps({"op": "profile_update", "photo": ""}))
            self.assertEqual((await self._json(owner))["op"], "account_expired")
            self.assertEqual((await self._json(owner))["op"], "profile_error")

    async def test_account_migration_backups_and_resets_only_scores_once(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "scores.sqlite3"
            backup = Path(directory) / "backup.sqlite3"
            relay = RoomRelay(path)
            relay._upsert_profile("legacy", "Jugador", "")
            relay._database.execute(
                "INSERT INTO leaderboard(map_key, player_id, player_name, score, accuracy, max_combo, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)",
                ("a" * 64, "legacy", "Jugador", 123, 1, 1, 1),
            )
            relay._database.commit()
            relay.close()

            self.assertEqual(migrate(path, backup), 1)
            with closing(sqlite3.connect(path)) as database, closing(sqlite3.connect(backup)) as copy:
                self.assertEqual(database.execute("SELECT COUNT(*) FROM leaderboard").fetchone()[0], 0)
                self.assertEqual(copy.execute("SELECT score FROM leaderboard").fetchone()[0], 123)
                self.assertEqual(database.execute("SELECT player_name FROM profiles").fetchone()[0], "Jugador")
                self.assertEqual(database.execute("PRAGMA integrity_check").fetchone()[0], "ok")
            with self.assertRaises(ValueError):
                migrate(path, Path(directory) / "second.sqlite3")
            with self.assertRaises(FileExistsError):
                migrate(backup, path)

    async def test_legacy_leaderboard_database_is_migrated_without_losing_scores(self) -> None:
        map_key = "e" * 64
        directory = Path(__file__).with_name(f".relay-test-{time.time_ns()}")
        directory.mkdir()
        database_path = directory / "legacy.sqlite3"
        legacy = sqlite3.connect(database_path)
        legacy.execute(
            """
            CREATE TABLE leaderboard (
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
        legacy.execute(
            "INSERT INTO leaderboard VALUES (?, ?, ?, ?, ?, ?, ?)",
            (map_key, "legacy-profile", "Legacy", 4321, 0.97, 60, 1700000000),
        )
        legacy.commit()
        legacy.close()

        migrated = RoomRelay(database_path)
        try:
            entry = migrated._leaderboard(map_key, "legacy-profile")["entries"][0]
            self.assertEqual(entry["score"], 4321)
            self.assertEqual(entry["name"], "Legacy")
            self.assertEqual(entry["photo"], "")
            self.assertEqual(
                migrated._general_leaderboard("legacy-profile")["player_score"],
                4321,
            )
        finally:
            migrated.close()
            shutil.rmtree(directory)


if __name__ == "__main__":
    unittest.main()
