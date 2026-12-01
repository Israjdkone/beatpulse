"""Bounded conversion between osu!standard replays and replay data."""

import lzma
import json
import math
import re
import struct
import zlib
from datetime import datetime, timezone

MAX_OSR_BYTES = 4 * 1024 * 1024
MAX_REPLAY_BYTES = 4 * 1024 * 1024
MAX_FRAME_TEXT = 16 * 1024 * 1024
MAX_FRAMES = 250_000
MAX_TIME_MS = 4 * 60 * 60 * 1000
MAX_COORD = 4096.0
MOD_BITS = {
    "NF": 1, "EZ": 2, "HD": 8, "HR": 16, "SD": 32, "DT": 64,
    "RX": 128, "HT": 256, "NC": 512, "FL": 1024, "SO": 4096,
    "AP": 8192, "PF": 16384,
}
INCOMPATIBLE_MODS = (
    ("EZ", "HR"), ("NF", "SD"), ("NF", "PF"), ("SD", "PF"),
    ("DT", "HT"), ("DT", "NC"), ("HT", "NC"),
    ("RX", "AP"), ("RX", "SD"), ("RX", "PF"), ("AP", "SD"),
    ("AP", "PF"), ("AP", "SO"),
)
SUPPORTED_MOD_BITS = sum(MOD_BITS.values())
MD5_PATTERN = re.compile(r"^[0-9a-f]{32}$")


class ReplayError(ValueError):
    pass


class _Reader:
    def __init__(self, data: bytes):
        self.data = data
        self.pos = 0

    def take(self, length: int) -> bytes:
        if length < 0 or self.pos + length > len(self.data):
            raise ReplayError("El archivo .osr está truncado.")
        result = self.data[self.pos:self.pos + length]
        self.pos += length
        return result

    def number(self, fmt: str):
        return struct.unpack("<" + fmt, self.take(struct.calcsize("<" + fmt)))[0]

    def string(self) -> str:
        marker = self.number("B")
        if marker == 0:
            return ""
        if marker != 11:
            raise ReplayError("Cadena .osr inválida.")
        length = 0
        for i in range(5):
            byte = self.number("B")
            length |= (byte & 127) << (7 * i)
            if not byte & 128:
                if length > 65536:
                    raise ReplayError("Cadena .osr demasiado larga.")
                try:
                    return self.take(length).decode("utf-8")
                except UnicodeDecodeError as error:
                    raise ReplayError("Cadena .osr no es UTF-8.") from error
        raise ReplayError("Longitud de cadena .osr inválida.")


def _write_string(text: str) -> bytes:
    data = text.encode("utf-8")
    if not data:
        return b"\x00"
    if len(data) > 65536:
        raise ReplayError("Cadena .osr demasiado larga.")
    length = len(data)
    encoded = bytearray(b"\x0b")
    while length >= 128:
        encoded.append((length & 127) | 128)
        length >>= 7
    encoded.append(length)
    encoded.extend(data)
    return bytes(encoded)


def _validate_mods(mods: list[str]) -> None:
    if len(set(mods)) != len(mods) or any(mod not in MOD_BITS for mod in mods):
        raise ReplayError("La replay usa mods no compatibles.")
    if any(a in mods and b in mods for a, b in INCOMPATIBLE_MODS):
        raise ReplayError("La replay combina mods incompatibles.")


def _validate_frames(frames: list) -> None:
    if not isinstance(frames, list) or not 1 <= len(frames) <= MAX_FRAMES:
        raise ReplayError("Cantidad de fotogramas inválida.")
    previous = -MAX_TIME_MS
    for frame in frames:
        if not isinstance(frame, list) or len(frame) != 4:
            raise ReplayError("Fotograma de replay inválido.")
        time_ms, x, y, keys = frame
        if (
            type(time_ms) is not int
            or time_ms < previous
            or not -MAX_TIME_MS <= time_ms <= MAX_TIME_MS
            or type(keys) is not int
            or not 0 <= keys <= 15
            or type(x) not in (int, float)
            or type(y) not in (int, float)
            or not math.isfinite(x)
            or not math.isfinite(y)
            or abs(x) > MAX_COORD
            or abs(y) > MAX_COORD
        ):
            raise ReplayError("Fotograma de replay fuera de los límites.")
        previous = time_ms


def decode_replay(data: bytes) -> dict:
    if not isinstance(data, bytes) or not 1 <= len(data) <= MAX_REPLAY_BYTES:
        raise ReplayError("El archivo de replay es demasiado grande o está vacío.")
    try:
        decompressor = zlib.decompressobj(wbits=31)
        raw = decompressor.decompress(data, MAX_FRAME_TEXT + 1)
        if len(raw) > MAX_FRAME_TEXT or not decompressor.eof or decompressor.unused_data:
            raise ReplayError("La replay está truncada o excede el límite.")
        replay = json.loads(raw)
    except (zlib.error, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise ReplayError("La replay comprimida no es válida.") from error
    if not isinstance(replay, dict) or replay.get("format") != 1:
        raise ReplayError("Formato de replay desconocido.")
    _validate_frames(replay.get("frames"))
    md5 = replay.get("map_md5")
    if not isinstance(md5, str) or not MD5_PATTERN.fullmatch(md5):
        raise ReplayError("La huella del mapa no es válida.")
    counts = replay.get("counts")
    if (
        not isinstance(counts, list) or len(counts) != 6
        or any(type(count) is not int or not 0 <= count <= 65535 for count in counts)
        or type(replay.get("score")) is not int or not 0 <= replay["score"] <= (1 << 63) - 1
        or type(replay.get("combo")) is not int or not 0 <= replay["combo"] <= (1 << 63) - 1
        or type(replay.get("perfect")) is not bool
    ):
        raise ReplayError("Los resultados de la replay no son válidos.")
    mods = replay.get("mods")
    if not isinstance(mods, list) or any(not isinstance(mod, str) for mod in mods):
        raise ReplayError("Los mods de la replay no son válidos.")
    _validate_mods(mods)
    return replay


def encode_replay(replay: dict) -> bytes:
    raw = json.dumps(replay, ensure_ascii=True, separators=(",", ":"), allow_nan=False).encode("utf-8")
    if len(raw) > MAX_FRAME_TEXT:
        raise ReplayError("La replay excede el límite de tamaño.")
    compressor = zlib.compressobj(level=6, wbits=31)
    data = compressor.compress(raw) + compressor.flush()
    decode_replay(data)
    return data


def decode_osr(data: bytes) -> dict:
    if not isinstance(data, bytes) or len(data) > MAX_OSR_BYTES:
        raise ReplayError("El archivo .osr es demasiado grande.")
    reader = _Reader(data)
    if reader.number("B") != 0:
        raise ReplayError("Solo se admiten replays de osu!standard.")
    version = reader.number("i")
    beatmap_md5 = reader.string().lower()
    player = reader.string()
    reader.string()
    if not MD5_PATTERN.fullmatch(beatmap_md5):
        raise ReplayError("La huella del mapa no es válida.")
    counts = [reader.number("H") for _ in range(6)]
    score = reader.number("i")
    combo = reader.number("H")
    perfect = reader.number("B")
    bits = reader.number("I")
    if bits & ~SUPPORTED_MOD_BITS:
        raise ReplayError("La replay usa mods no compatibles.")
    mods = [name for name, flag in MOD_BITS.items() if bits & flag]
    if "NC" in mods and "DT" in mods:
        mods.remove("DT")
    if "PF" in mods and "SD" in mods:
        mods.remove("SD")
    _validate_mods(mods)
    reader.string()
    timestamp = reader.number("q")
    compressed_size = reader.number("i")
    compressed = reader.take(compressed_size)
    if len(reader.data) - reader.pos not in (0, 4, 8):
        raise ReplayError("La información final de la replay no es válida.")
    if score < 0 or perfect not in (0, 1):
        raise ReplayError("Los resultados de la replay no son válidos.")
    try:
        decoder = lzma.LZMADecompressor(format=lzma.FORMAT_ALONE, memlimit=64 * 1024 * 1024)
        raw = decoder.decompress(compressed, max_length=MAX_FRAME_TEXT + 1)
    except lzma.LZMAError as error:
        raise ReplayError("Los datos LZMA de la replay no son válidos.") from error
    if len(raw) > MAX_FRAME_TEXT or not decoder.eof or decoder.unused_data:
        raise ReplayError("Los datos LZMA están truncados o exceden el límite.")
    try:
        text = raw.decode("ascii")
    except UnicodeDecodeError as error:
        raise ReplayError("Los fotogramas de la replay no son válidos.") from error
    if text.count(",") > MAX_FRAMES + 2:
        raise ReplayError("La replay contiene demasiados fotogramas.")
    frames = []
    elapsed = 0
    items = text.rstrip(",").split(",")
    for index, item in enumerate(items):
        if not item:
            raise ReplayError("Fotograma .osr vacío.")
        parts = item.split("|")
        if len(parts) != 4:
            raise ReplayError("Fotograma .osr inválido.")
        try:
            delta, x, y, keys = int(parts[0]), float(parts[1]), float(parts[2]), int(parts[3])
        except ValueError as error:
            raise ReplayError("Fotograma .osr inválido.") from error
        if delta == -12345:
            if index != len(items) - 1:
                raise ReplayError("La semilla de replay no está al final.")
            continue
        if not frames and x == 256.0 and y == -500.0 and keys == 0:
            elapsed += delta
            continue
        elapsed += delta
        if abs(elapsed) > MAX_TIME_MS:
            raise ReplayError("Los tiempos de la replay exceden el límite.")
        if not 0 <= keys <= 31:
            raise ReplayError("Botones de replay inválidos.")
        normalized = ((4 if keys & 4 else 1 if keys & 1 else 0)
                      | (8 if keys & 8 else 2 if keys & 2 else 0))
        frame_time = max(elapsed, frames[-1][0]) if frames else elapsed
        frames.append([frame_time, x, y, normalized])
        if len(frames) > MAX_FRAMES:
            raise ReplayError("La replay contiene demasiados fotogramas.")
    _validate_frames(frames)
    return {
        "version": version, "map_md5": beatmap_md5, "player": player,
        "counts": counts, "score": score, "combo": combo, "perfect": bool(perfect),
        "mods": mods, "timestamp": timestamp, "frames": frames,
    }


def encode_osr(replay: dict) -> bytes:
    if not isinstance(replay, dict):
        raise ReplayError("Replay inválida.")
    frames = replay.get("frames")
    _validate_frames(frames)
    md5 = replay.get("map_md5", "")
    if not isinstance(md5, str) or not MD5_PATTERN.fullmatch(md5):
        raise ReplayError("La huella del mapa no es válida.")
    mods = replay.get("mods", [])
    if not isinstance(mods, list) or any(not isinstance(mod, str) for mod in mods):
        raise ReplayError("Mods inválidos.")
    _validate_mods(mods)
    counts = replay.get("counts")
    score = replay.get("score")
    combo = replay.get("combo")
    player = replay.get("player")
    perfect = replay.get("perfect", False)
    if (
        not isinstance(counts, list) or len(counts) != 6
        or any(type(count) is not int or not 0 <= count <= 65535 for count in counts)
        or type(score) is not int or not 0 <= score <= 2_147_483_647
        or type(combo) is not int or not 0 <= combo <= 65535
        or not isinstance(player, str) or len(player) > 128
        or type(perfect) is not bool
    ):
        raise ReplayError("Los resultados no se pueden representar en .osr.")
    previous = 0
    parts = []
    for time_ms, x, y, keys in frames:
        osu_keys = keys | (1 if keys & 4 else 0) | (2 if keys & 8 else 0)
        parts.append(f"{time_ms - previous}|{x:.3f}|{y:.3f}|{osu_keys}")
        previous = time_ms
    parts.append("-12345|0|0|0")
    raw = (",".join(parts) + ",").encode("ascii")
    if len(raw) > MAX_FRAME_TEXT:
        raise ReplayError("La replay es demasiado grande para exportar.")
    compressed = lzma.compress(raw, format=lzma.FORMAT_ALONE)
    now_ticks = int((datetime.now(timezone.utc).timestamp() + 62135596800) * 10_000_000)
    bits = sum(MOD_BITS[mod] for mod in mods)
    if "NC" in mods:
        bits |= MOD_BITS["DT"]
    if "PF" in mods:
        bits |= MOD_BITS["SD"]
    data = (
        struct.pack("<Bi", 0, 20200101)
        + _write_string(md5) + _write_string(player) + _write_string("")
        + struct.pack("<6HiHBI", *counts, score, combo, int(perfect), bits)
        + _write_string("")
        + struct.pack("<qi", now_ticks, len(compressed))
        + compressed + struct.pack("<q", 0)
    )
    if len(data) > MAX_OSR_BYTES:
        raise ReplayError("El archivo .osr exportado es demasiado grande.")
    return data
