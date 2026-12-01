class_name ReplayBeatpulse
extends RefCounted

const MAX_FOTOGRAMAS := 250_000
const MAX_TIEMPO_MS := 14_400_000
const MAX_COORDENADA := 4096.0
const MAX_BYTES_JSON := 16 * 1024 * 1024
const MAX_BYTES_COMPRIMIDOS := 4 * 1024 * 1024

var fotogramas: Array = []
var error := ""

func registrar(tiempo_ms: int, posicion: Vector2, botones: int) -> bool:
	if not error.is_empty():
		return false
	if not fotogramas.is_empty():
		tiempo_ms = maxi(tiempo_ms, int(fotogramas.back()[0]))
	if (
		absi(tiempo_ms) > MAX_TIEMPO_MS
		or not posicion.is_finite()
		or absf(posicion.x) > MAX_COORDENADA
		or absf(posicion.y) > MAX_COORDENADA
		or botones < 0 or botones > 15
	):
		error = "La entrada de la partida no se puede guardar en la replay."
		return false
	var fotograma := [tiempo_ms, snappedf(posicion.x, 0.001), snappedf(posicion.y, 0.001), botones]
	if not fotogramas.is_empty() and fotogramas.back() == fotograma:
		return true
	if fotogramas.size() >= MAX_FOTOGRAMAS:
		error = "La partida contiene demasiados fotogramas para guardar la replay."
		return false
	fotogramas.append(fotograma)
	return true

static func validar_fotogramas(frames: Variant) -> bool:
	if not frames is Array or frames.is_empty() or frames.size() > MAX_FOTOGRAMAS:
		return false
	var anterior := -MAX_TIEMPO_MS
	for frame in frames:
		if not frame is Array or frame.size() != 4:
			return false
		if not (frame[0] is int or (frame[0] is float and is_finite(frame[0]) and frame[0] == floor(frame[0]))):
			return false
		if not (frame[3] is int or (frame[3] is float and is_finite(frame[3]) and frame[3] == floor(frame[3]))):
			return false
		if not (frame[1] is int or frame[1] is float) or not (frame[2] is int or frame[2] is float):
			return false
		var x := float(frame[1])
		var y := float(frame[2])
		if (
			frame[0] < anterior or absf(float(frame[0])) > MAX_TIEMPO_MS
			or not is_finite(x) or not is_finite(y)
			or absf(x) > MAX_COORDENADA or absf(y) > MAX_COORDENADA
			or frame[3] < 0 or frame[3] > 15
		):
			return false
		anterior = int(frame[0])
	return true

static func codificar(datos: Dictionary) -> PackedByteArray:
	if not validar_fotogramas(datos.get("frames")):
		return PackedByteArray()
	var contenido := JSON.stringify(datos).to_utf8_buffer()
	if contenido.size() > MAX_BYTES_JSON:
		return PackedByteArray()
	var comprimido := contenido.compress(FileAccess.COMPRESSION_GZIP)
	if comprimido.size() > MAX_BYTES_COMPRIMIDOS:
		return PackedByteArray()
	return comprimido

static func decodificar(comprimido: PackedByteArray) -> Dictionary:
	if comprimido.is_empty() or comprimido.size() > MAX_BYTES_COMPRIMIDOS:
		return {}
	var contenido := comprimido.decompress_dynamic(MAX_BYTES_JSON, FileAccess.COMPRESSION_GZIP)
	if contenido.is_empty():
		return {}
	var resultado = JSON.parse_string(contenido.get_string_from_utf8())
	if not resultado is Dictionary or not validar_fotogramas(resultado.get("frames")):
		return {}
	for frame in resultado["frames"]:
		frame[0] = int(frame[0])
		frame[3] = int(frame[3])
	return resultado
