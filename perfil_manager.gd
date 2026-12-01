class_name PerfilManager
extends Node

## Gestiona los perfiles locales: nombre, foto de perfil y estadisticas propias.
## Los perfiles se guardan en user://perfiles.json y las fotos en user://perfiles/.

signal perfil_cambiado(id: String)
signal perfiles_actualizados

const RUTA_PERFILES = "user://perfiles.json"
const DIR_FOTOS = "user://perfiles"
const MAX_PERFILES = 16
const TAM_FOTO = 256
const MAX_BYTES_FOTO_RED = 262144
const MAX_LADO_FOTO_RED = 512
const FIRMA_PNG = [137, 80, 78, 71, 13, 10, 26, 10]
const VERSION_PUNTUACION: int = 3
const EXT_FOTO = ["png", "jpg", "jpeg", "webp", "bmp"]

var perfiles: Array = []
var id_activo: String = ""

var _cache_fotos_red: Dictionary = {}
var _foto_cache_ruta := ""
var _foto_cache_tamano := 0
var _foto_cache_modificacion := 0
var _foto_cache_base64 := ""

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DIR_FOTOS)
	cargar()

# ---------------------------------------------------------------- persistencia

func cargar() -> void:
	perfiles.clear()
	id_activo = ""
	if not FileAccess.file_exists(RUTA_PERFILES):
		_crear_perfil_inicial()
		return
	var txt := FileAccess.get_file_as_string(RUTA_PERFILES)
	if txt.strip_edges() == "":
		_crear_perfil_inicial()
		return
	var json = JSON.parse_string(txt)
	if typeof(json) != TYPE_DICTIONARY:
		_crear_perfil_inicial()
		return
	var reiniciar_estadisticas = int(json.get("score_version", 0)) < VERSION_PUNTUACION
	var lista = json.get("perfiles", [])
	if typeof(lista) == TYPE_ARRAY:
		for p in lista:
			if typeof(p) != TYPE_DICTIONARY:
				continue
			var perfil := _normalizar(p, reiniciar_estadisticas)
			if perfil["id"] != "":
				perfiles.append(perfil)
	id_activo = str(json.get("activo", ""))
	if perfiles.is_empty():
		_crear_perfil_inicial()
	elif obtener_perfil(id_activo) == null:
		id_activo = str(perfiles[0]["id"])
	if reiniciar_estadisticas:
		guardar()
	perfiles_actualizados.emit()

func guardar() -> void:
	var f := FileAccess.open(RUTA_PERFILES, FileAccess.WRITE)
	if f == null:
		push_error("No se pudieron guardar los perfiles locales: %s" % error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify({
		"score_version": VERSION_PUNTUACION,
		"activo": id_activo,
		"perfiles": perfiles
	}, "\t"))
	f.close()

func _crear_perfil_inicial() -> void:
	var p := _nuevo_perfil("Jugador")
	perfiles.append(p)
	id_activo = str(p["id"])
	guardar()
	perfiles_actualizados.emit()

func _normalizar(p: Dictionary, reiniciar_estadisticas: bool = false) -> Dictionary:
	var id := str(p.get("id", ""))
	if id == "":
		id = _generar_id()
	var e: Dictionary = p.get("estadisticas", {})
	return {
		"id": id,
		"nombre": str(p.get("nombre", "Jugador")).strip_edges(),
		"foto": str(p.get("foto", "")),
		"creado": str(p.get("creado", Time.get_datetime_string_from_system(false, true))),
		"estadisticas": {
			"partidas_jugadas": 0 if reiniciar_estadisticas else int(e.get("partidas_jugadas", 0)),
			"tiempo_total_seg": 0.0 if reiniciar_estadisticas else float(e.get("tiempo_total_seg", 0.0)),
			"score_total": 0 if reiniciar_estadisticas else int(e.get("score_total", 0)),
			"mejor_combo_global": 0 if reiniciar_estadisticas else int(e.get("mejor_combo_global", 0)),
			"total_300": 0 if reiniciar_estadisticas else int(e.get("total_300", 0)),
			"total_100": 0 if reiniciar_estadisticas else int(e.get("total_100", 0)),
			"total_50": 0 if reiniciar_estadisticas else int(e.get("total_50", 0)),
			"total_miss": 0 if reiniciar_estadisticas else int(e.get("total_miss", 0))
		}
	}

func _nuevo_perfil(nombre: String) -> Dictionary:
	return {
		"id": _generar_id(),
		"nombre": nombre.strip_edges() if nombre.strip_edges() != "" else "Jugador",
		"foto": "",
		"creado": Time.get_datetime_string_from_system(false, true),
		"estadisticas": {
			"partidas_jugadas": 0,
			"tiempo_total_seg": 0.0,
			"score_total": 0,
			"mejor_combo_global": 0,
			"total_300": 0,
			"total_100": 0,
			"total_50": 0,
			"total_miss": 0
		}
	}

func _generar_id() -> String:
	return "%d_%d" % [Time.get_unix_time_from_system(), randi() % 100000]

# ---------------------------------------------------------------- consultas

func obtener_perfil(id: String) -> Dictionary:
	for p in perfiles:
		if str(p["id"]) == id:
			return p
	return {}

func perfil_activo() -> Dictionary:
	var p := obtener_perfil(id_activo)
	if p.is_empty() and not perfiles.is_empty():
		p = perfiles[0]
		id_activo = str(p["id"])
	return p

func nombre_activo() -> String:
	var p := perfil_activo()
	return str(p.get("nombre", "Jugador")) if not p.is_empty() else "Jugador"

func foto_activa() -> String:
	var p := perfil_activo()
	return str(p.get("foto", "")) if not p.is_empty() else ""

func ruta_foto(perfil: Dictionary) -> String:
	var foto := str(perfil.get("foto", ""))
	if foto == "":
		return ""
	if foto.begins_with("user://") or foto.begins_with("res://"):
		return foto
	return DIR_FOTOS.path_join(foto)

func textura_foto(perfil: Dictionary) -> Texture2D:
	var ruta := ruta_foto(perfil)
	if ruta == "" or not FileAccess.file_exists(ruta):
		return null
	var img := _cargar_imagen(ruta)
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)

## Foto del perfil activo como PNG base64 (para enviarla por la red).
## Devuelve "" si el perfil no tiene foto.
func foto_activa_base64(tam: int = 128) -> String:
	var p := perfil_activo()
	if p.is_empty():
		return ""
	return foto_base64(p, tam)


func foto_base64(perfil: Dictionary, tam: int = 128) -> String:
	var ruta := ruta_foto(perfil)
	if ruta == "" or not FileAccess.file_exists(ruta):
		return ""
	var modificacion := FileAccess.get_modified_time(ruta)
	if ruta == _foto_cache_ruta and tam == _foto_cache_tamano and modificacion == _foto_cache_modificacion:
		return _foto_cache_base64
	var img := _cargar_imagen(ruta)
	if img == null or img.is_empty():
		return ""
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != tam or img.get_height() != tam:
		img.resize(tam, tam, Image.INTERPOLATE_BILINEAR)
	var png := img.save_png_to_buffer()
	if png.is_empty():
		return ""
	_foto_cache_ruta = ruta
	_foto_cache_tamano = tam
	_foto_cache_modificacion = modificacion
	_foto_cache_base64 = Marshalls.raw_to_base64(png)
	return _foto_cache_base64


## Convierte un PNG base64 recibido por la red en textura (cacheado por clave).
func textura_desde_base64(b64: String) -> Texture2D:
	if b64.is_empty() or b64.length() > ((MAX_BYTES_FOTO_RED + 2) / 3) * 4:
		return null
	if _cache_fotos_red.has(b64):
		return _cache_fotos_red[b64]
	var bytes := Marshalls.base64_to_raw(b64)
	if bytes.size() < 24 or bytes.size() > MAX_BYTES_FOTO_RED:
		return null
	for i in FIRMA_PNG.size():
		if bytes[i] != FIRMA_PNG[i]:
			return null
	if bytes.slice(12, 16).get_string_from_ascii() != "IHDR":
		return null
	var ancho := (int(bytes[16]) << 24) | (int(bytes[17]) << 16) | (int(bytes[18]) << 8) | int(bytes[19])
	var alto := (int(bytes[20]) << 24) | (int(bytes[21]) << 16) | (int(bytes[22]) << 8) | int(bytes[23])
	if ancho <= 0 or alto <= 0 or ancho > MAX_LADO_FOTO_RED or alto > MAX_LADO_FOTO_RED:
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK:
		return null
	var tex := ImageTexture.create_from_image(img)
	if _cache_fotos_red.size() > 32:
		_cache_fotos_red.clear()
	_cache_fotos_red[b64] = tex
	return tex


# ---------------------------------------------------------------- mutaciones

func crear_perfil(nombre: String) -> Dictionary:
	if perfiles.size() >= MAX_PERFILES:
		return {}
	var p := _nuevo_perfil(nombre)
	perfiles.append(p)
	guardar()
	perfiles_actualizados.emit()
	return p

func renombrar(id: String, nombre: String) -> bool:
	var p := obtener_perfil(id)
	if p.is_empty():
		return false
	var limpio := nombre.strip_edges()
	if limpio == "":
		return false
	p["nombre"] = limpio
	guardar()
	perfiles_actualizados.emit()
	if id == id_activo:
		perfil_cambiado.emit(id_activo)
	return true

func eliminar_perfil(id: String) -> bool:
	if perfiles.size() <= 1:
		return false
	for i in range(perfiles.size()):
		if str(perfiles[i]["id"]) == id:
			_borrar_foto(str(perfiles[i].get("foto", "")))
			perfiles.remove_at(i)
			if id_activo == id:
				id_activo = str(perfiles[0]["id"])
			guardar()
			perfiles_actualizados.emit()
			perfil_cambiado.emit(id_activo)
			return true
	return false

func activar(id: String) -> bool:
	if obtener_perfil(id).is_empty():
		return false
	id_activo = id
	guardar()
	perfil_cambiado.emit(id_activo)
	return true

## Importa una imagen, la recorta a cuadrado y la escala a TAM_FOTO.
func establecer_foto(id: String, ruta_origen: String) -> bool:
	var p := obtener_perfil(id)
	if p.is_empty():
		return false
	var img := _cargar_imagen(ruta_origen)
	if img == null or img.is_empty():
		return false
	img.convert(Image.FORMAT_RGBA8)
	var lado := mini(img.get_width(), img.get_height())
	if lado <= 0:
		return false
	var x := (img.get_width() - lado) / 2
	var y := (img.get_height() - lado) / 2
	img = img.get_region(Rect2i(x, y, lado, lado))
	img.resize(TAM_FOTO, TAM_FOTO, Image.INTERPOLATE_LANCZOS)
	_borrar_foto(str(p.get("foto", "")))
	var nombre_archivo := "%s.png" % id
	var destino := DIR_FOTOS.path_join(nombre_archivo)
	if img.save_png(destino) != OK:
		return false
	_foto_cache_ruta = ""
	_foto_cache_base64 = ""
	p["foto"] = nombre_archivo
	guardar()
	perfiles_actualizados.emit()
	if id == id_activo:
		perfil_cambiado.emit(id_activo)
	return true

## Carga una imagen desde disco. Image.load() falla con rutas que no son
## res:// ni user://, así que se leen los bytes y se decodifican a mano.
func _cargar_imagen(ruta: String) -> Image:
	if ruta == "":
		return null
	var img := Image.new()
	if ruta.begins_with("res://") or ruta.begins_with("user://"):
		if img.load(ruta) == OK and not img.is_empty():
			return img
	if not FileAccess.file_exists(ruta):
		return null
	var bytes := FileAccess.get_file_as_bytes(ruta)
	if bytes.is_empty():
		return null
	var ext := ruta.get_extension().to_lower()
	var img2 := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if ext == "png":
		err = img2.load_png_from_buffer(bytes)
	elif ext == "jpg" or ext == "jpeg":
		err = img2.load_jpg_from_buffer(bytes)
	elif ext == "webp":
		err = img2.load_webp_from_buffer(bytes)
	elif ext == "bmp":
		err = img2.load_bmp_from_buffer(bytes)
	else:
		err = img2.load_png_from_buffer(bytes)
		if err != OK:
			err = img2.load_jpg_from_buffer(bytes)
		if err != OK:
			err = img2.load_webp_from_buffer(bytes)
	if err != OK or img2.is_empty():
		return null
	return img2
func quitar_foto(id: String) -> bool:
	var p := obtener_perfil(id)
	if p.is_empty():
		return false
	_borrar_foto(str(p.get("foto", "")))
	p["foto"] = ""
	guardar()
	perfiles_actualizados.emit()
	if id == id_activo:
		perfil_cambiado.emit(id_activo)
	return true

func _borrar_foto(nombre: String) -> void:
	if nombre == "":
		return
	var ruta := DIR_FOTOS.path_join(nombre)
	if FileAccess.file_exists(ruta):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta))

# ---------------------------------------------------------------- estadisticas

func sumar_estadisticas(id: String, score: int, max_combo: int, c300: int, c100: int, c50: int, cmiss: int, duracion_seg: float) -> void:
	var p := obtener_perfil(id)
	if p.is_empty():
		return
	var est: Dictionary = p["estadisticas"]
	est["partidas_jugadas"] = int(est.get("partidas_jugadas", 0)) + 1
	est["tiempo_total_seg"] = float(est.get("tiempo_total_seg", 0.0)) + maxf(0.0, duracion_seg)
	est["score_total"] = int(est.get("score_total", 0)) + maxi(0, score)
	est["mejor_combo_global"] = maxi(int(est.get("mejor_combo_global", 0)), max_combo)
	est["total_300"] = int(est.get("total_300", 0)) + c300
	est["total_100"] = int(est.get("total_100", 0)) + c100
	est["total_50"] = int(est.get("total_50", 0)) + c50
	est["total_miss"] = int(est.get("total_miss", 0)) + cmiss
	guardar()

# ---------------------------------------------------------------- utilidades

## Iniciales para el avatar por defecto (maximo 2 letras).
static func iniciales(nombre: String) -> String:
	var partes := nombre.strip_edges().split(" ", false)
	if partes.is_empty():
		return "?"
	if partes.size() == 1:
		return partes[0].substr(0, 2).to_upper()
	return (partes[0].substr(0, 1) + partes[1].substr(0, 1)).to_upper()

## Color estable derivado del nombre, para el avatar por defecto.
static func color_para(nombre: String) -> Color:
	var h := 0
	for i in range(nombre.length()):
		h = (h * 31 + nombre.unicode_at(i)) % 360
	return Color.from_hsv(float(h) / 360.0, 0.55, 0.85)
