import asyncio
import base64
import json
import tempfile
import unittest
from pathlib import Path

from websockets.asyncio.client import connect
from websockets.asyncio.server import serve

from relay import RoomRelay


class RoomRelayTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self) -> None:
        self.relay = RoomRelay(":memory:")
        self.server = await serve(self.relay.handler, "127.0.0.1", 0, max_size=2 << 20)
        self.port = self.server.sockets[0].getsockname()[1]
        self.url = f"ws://127.0.0.1:{self.port}"

    async def asyncTearDown(self) -> None:
        self.server.close()
        await self.server.wait_closed()
        self.relay.close()

    async def _json(self, websocket):
        return json.loads(await websocket.recv())

    async def test_room_discovery_join_and_packet_routing(self) -> None:
        async with (
            connect(f"{self.url}/lobby") as lobby,
            connect(f"{self.url}/sala") as host,
            connect(f"{self.url}/sala") as guest,
        ):
            self.assertEqual((await self._json(lobby))["rooms"], [])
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

    async def test_global_leaderboard_keeps_best_score_and_ranks_players(self) -> None:
        map_key = "a" * 64
        async with connect(f"{self.url}/lobby") as lobby:
            await self._json(lobby)
            await lobby.send(json.dumps({
                "op": "leaderboard_submit",
                "map_key": map_key,
                "player_id": "player-one",
                "name": "  Player   One ",
                "score": 1000,
                "accuracy": 0.98,
                "max_combo": 50,
            }))
            self.assertEqual((await self._json(lobby))["rank"], 1)

            await lobby.send(json.dumps({
                "op": "leaderboard_submit",
                "map_key": map_key,
                "player_id": "player-two",
                "name": "Player Two",
                "score": 2000,
                "accuracy": 0.90,
                "max_combo": 80,
            }))
            self.assertEqual((await self._json(lobby))["rank"], 1)

            await lobby.send(json.dumps({
                "op": "leaderboard_submit",
                "map_key": map_key,
                "player_id": "player-one",
                "name": "Player One Updated",
                "score": 500,
                "accuracy": 0.50,
                "max_combo": 10,
            }))
            self.assertEqual((await self._json(lobby))["rank"], 2)

            await lobby.send(json.dumps({
                "op": "leaderboard_get",
                "map_key": map_key,
                "player_id": "player-one",
            }))
            result = await self._json(lobby)
            self.assertEqual(result["op"], "leaderboard")
            self.assertEqual(result["player_rank"], 2)
            self.assertEqual(result["player_score"], 1000)
            self.assertEqual([entry["player_id"] for entry in result["entries"]], [
                "player-two",
                "player-one",
            ])
            self.assertEqual(result["entries"][1]["name"], "Player One Updated")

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
            self.assertEqual(self.relay._leaderboard(map_key, "player-one")["player_score"], 1000)

    async def test_global_leaderboard_survives_relay_restart(self) -> None:
        map_key = "b" * 64
        with tempfile.TemporaryDirectory() as directory:
            database_path = Path(directory) / "scores.sqlite3"
            relay = RoomRelay(database_path)
            server = await serve(relay.handler, "127.0.0.1", 0)
            port = server.sockets[0].getsockname()[1]
            try:
                async with connect(f"ws://127.0.0.1:{port}/lobby") as lobby:
                    await self._json(lobby)
                    await lobby.send(json.dumps({
                        "op": "leaderboard_submit",
                        "map_key": map_key,
                        "player_id": "persistent-player",
                        "name": "Persistent",
                        "score": 5000,
                        "accuracy": 0.99,
                        "max_combo": 300,
                    }))
                    self.assertEqual((await self._json(lobby))["op"], "score_submitted")
            finally:
                server.close()
                await server.wait_closed()
                relay.close()

            restarted = RoomRelay(database_path)
            try:
                result = restarted._leaderboard(map_key, "persistent-player")
                self.assertEqual(result["player_rank"], 1)
                self.assertEqual(result["player_score"], 5000)
            finally:
                restarted.close()


if __name__ == "__main__":
    unittest.main()
