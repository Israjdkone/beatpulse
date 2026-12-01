import lzma
import struct
import unittest
import zlib

from osr_codec import MAX_FRAME_TEXT, ReplayError, decode_osr, decode_replay, encode_osr, encode_replay


def _string(value: str) -> bytes:
    data = value.encode("utf-8")
    assert len(data) < 128
    return b"\x0b" + bytes([len(data)]) + data if data else b"\x00"


def _fixture(frames: bytes, mode: int = 0, mods: int = 0) -> bytes:
    compressed = lzma.compress(frames, format=lzma.FORMAT_ALONE)
    return (
        struct.pack("<Bi", mode, 20200101)
        + _string("a" * 32) + _string("Player") + _string("")
        + struct.pack("<6HiHBI", 3, 1, 0, 0, 0, 1, 12000, 4, 0, mods)
        + _string("") + struct.pack("<qi", 0, len(compressed))
        + compressed + struct.pack("<q", 0)
    )


class OsrCodecTests(unittest.TestCase):
    def test_internal_format_roundtrip_and_validation(self):
        replay = {
            "format": 1, "map_md5": "a" * 32, "frames": [[0, 256, 192, 0]],
            "counts": [1, 0, 0, 0, 0, 0], "score": 300, "combo": 1,
            "perfect": True, "mods": [],
        }
        self.assertEqual(decode_replay(encode_replay(replay)), replay)
        replay["frames"] = [[0, 256, 192, 16]]
        with self.assertRaises(ReplayError):
            encode_replay(replay)
        compressor = zlib.compressobj(wbits=31)
        bomb = compressor.compress(b" " * (MAX_FRAME_TEXT + 1)) + compressor.flush()
        with self.assertRaises(ReplayError):
            decode_replay(bomb)

    def test_imports_independent_standard_fixture(self):
        replay = decode_osr(_fixture(
            b"-100|256|192|0,1100|128.5|20|5,50|130|21|0,-12345|0|0|7,",
            mods=8 | 64,
        ))
        self.assertEqual(replay["map_md5"], "a" * 32)
        self.assertEqual(replay["mods"], ["HD", "DT"])
        self.assertEqual(replay["frames"], [[-100, 256.0, 192.0, 0],
                                             [1000, 128.5, 20.0, 4],
                                             [1050, 130.0, 21.0, 0]])
        self.assertEqual(replay["counts"], [3, 1, 0, 0, 0, 1])

    def test_export_preserves_timing_and_inputs(self):
        original = {
            "map_md5": "b" * 32, "player": "Jugador", "mods": ["HR"],
            "counts": [2, 1, 0, 0, 0, 1], "score": 1234, "combo": 4,
            "frames": [[-100, 256, 192, 0], [1000, 128.5, 20.0, 4],
                       [1050, 130, 21, 0], [1100, 100, 50, 2]],
        }
        parsed = decode_osr(encode_osr(original))
        for key in ("map_md5", "player", "mods", "counts", "score", "combo", "frames"):
            self.assertEqual(parsed[key], original[key])

    def test_variant_mods_use_stable_bits_and_roundtrip(self):
        replay = {
            "map_md5": "b" * 32, "player": "Jugador", "mods": ["NC", "PF", "FL", "SO"],
            "counts": [1, 0, 0, 0, 0, 0], "score": 300, "combo": 1,
            "frames": [[0, 256, 192, 0]],
        }
        data = encode_osr(replay)
        reader_offset = 5 + len(_string("b" * 32)) + len(_string("Jugador")) + 1
        bits = struct.unpack_from("<6HiHBI", data, reader_offset)[-1]
        self.assertEqual(bits, 64 | 512 | 32 | 16384 | 1024 | 4096)
        self.assertEqual(set(decode_osr(data)["mods"]), set(replay["mods"]))
        for mods in (["NC", "HT"], ["PF", "NF"], ["RX", "AP"], ["AP", "SO"]):
            replay["mods"] = mods
            with self.assertRaises(ReplayError):
                encode_osr(replay)

    def test_stable_initial_frames_and_small_clock_regression(self):
        replay = decode_osr(_fixture(
            b"0|256|-500|0,9094|256|-500|0,-9079|100|100|0,"
            b"20|110|110|5,-1|111|111|5,16|120|120|0,-12345|0|0|0,"
        ))
        self.assertEqual([frame[0] for frame in replay["frames"]], [15, 35, 35, 50])

    def test_rejects_truncated_unsupported_and_oversized_data(self):
        for data in (
            _fixture(b"0|0|0|0,", mode=1),
            _fixture(b"0|0|0|0,", mods=2048),
            _fixture(b"0|0|0|0,")[:-16],
            _fixture(b"x" * (MAX_FRAME_TEXT + 1)),
            _fixture(b"0|0|0|0,-12345|0|0|0,1|0|0|0,"),
        ):
            with self.subTest(length=len(data)):
                with self.assertRaises(ReplayError):
                    decode_osr(data)


if __name__ == "__main__":
    unittest.main()
