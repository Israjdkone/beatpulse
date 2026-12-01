class_name VideoManager
extends Node

const DIR_CACHE = "user://cache_video"
const EXT_VIDEO = ["mp4", "avi", "flv", "mkv", "webm", "mov", "m4v", "wmv", "mpg", "mpeg", "ogv", "3gp"]

var reproductor: VideoStreamPlayer
var reproductor_nativo: VideoStreamPlayer
var _proceso: int = -1
var _ruta_salida: String = ""
var _ruta_salida_temporal: String = ""
var _ruta_entrada_temporal: String = ""
var _directorio_temporal: String = ""
var _en_progreso: bool = false
var _cancelado: bool = false

signal conversion_terminada(ruta_ogv: String, exito: bool)


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DIR_CACHE)

func _exit_tree() -> void:
	cancelar()


static func es_video(nombre: String) -> bool:
	return EXT_VIDEO.has(nombre.get_extension().to_lower())


static func ffmpeg_disponible() -> bool:
	if OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios"):
		return false
	return not OS.get_environment("PATH").is_empty() and _buscar_ffmpeg() != ""


## El reproductor de Godot solo decodifica Ogg Theora sin una extensión adicional.
static func video_nativo_disponible() -> bool:
	return true

static func extension_nativa(nombre: String) -> bool:
	return nombre.get_extension().to_lower() == "ogv"

static func extension_android(nombre: String) -> bool:
	return es_video(nombre) and not extension_nativa(nombre)


static func _buscar_ffmpeg() -> String:
	for ruta in ["/usr/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/opt/homebrew/bin/ffmpeg", "C:/ffmpeg/bin/ffmpeg.exe"]:
		if FileAccess.file_exists(ruta):
			return ruta
	return ""


func crear_reproductor_nativo() -> VideoStreamPlayer:
	if reproductor_nativo != null:
		return reproductor_nativo
	reproductor_nativo = VideoStreamPlayer.new()
	reproductor_nativo.expand = true
	reproductor_nativo.loop = false
	reproductor_nativo.volume_db = -80.0
	reproductor_nativo.z_index = -8
	reproductor_nativo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reproductor_nativo.visible = false
	return reproductor_nativo


## Extrae el video del .osz a user://cache_video/<clave>.<ext> y devuelve la ruta.
func extraer_video(ruta_osz: String, nombre_video: String) -> String:
	var ext = nombre_video.get_extension().to_lower()
	var destino = "%s/%s.%s" % [DIR_CACHE, clave_cache(ruta_osz, nombre_video), ext]
	if FileAccess.file_exists(destino):
		return destino
	var zip = ZIPReader.new()
	if zip.open(ruta_osz) != OK:
		return ""
	var bytes = zip.read_file(nombre_video)
	zip.close()
	if bytes.is_empty():
		return ""
	var f = FileAccess.open(destino, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(bytes)
	f.close()
	return destino


func cargar_video_nativo(ruta_osz: String, nombre_video: String) -> VideoStream:
	var ruta = extraer_video(ruta_osz, nombre_video)
	if ruta == "":
		return null
	var ext = ruta.get_extension().to_lower()
	if ext == "ogv":
		var th = VideoStreamTheora.new()
		th.file = ruta
		return th
	return null


func crear_reproductor() -> VideoStreamPlayer:
	if reproductor != null:
		return reproductor
	reproductor = VideoStreamPlayer.new()
	reproductor.expand = true
	reproductor.loop = false
	reproductor.volume_db = -80.0
	reproductor.z_index = -8
	reproductor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reproductor.visible = false
	return reproductor


func clave_cache(ruta_osz: String, nombre_video: String) -> String:
	var clave = "%s|%s" % [ruta_osz, nombre_video]
	return clave.md5_text()


func ruta_cache(ruta_osz: String, nombre_video: String) -> String:
	return "%s/%s.ogv" % [DIR_CACHE, clave_cache(ruta_osz, nombre_video)]


func tiene_cache(ruta_osz: String, nombre_video: String) -> bool:
	return FileAccess.file_exists(ruta_cache(ruta_osz, nombre_video))


func cargar_video(ruta_osz: String, nombre_video: String) -> VideoStreamTheora:
	var ruta = ruta_cache(ruta_osz, nombre_video)
	if not FileAccess.file_exists(ruta):
		return null
	var st = VideoStreamTheora.new()
	st.file = ruta
	return st


func convertir(ruta_osz: String, nombre_video: String) -> void:
	if _en_progreso:
		push_error("Ya hay una conversión de video en curso.")
		conversion_terminada.emit("", false)
		return
	var ffmpeg = _buscar_ffmpeg()
	if ffmpeg == "":
		conversion_terminada.emit("", false)
		return
	
	var salida = ruta_cache(ruta_osz, nombre_video)
	if FileAccess.file_exists(salida):
		conversion_terminada.emit(salida, true)
		return
	
	var tmp_dir = "%s/tmp_%s_%d_%d" % [DIR_CACHE, clave_cache(ruta_osz, nombre_video), OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var entrada = ProjectSettings.globalize_path("%s/%s" % [tmp_dir, nombre_video.get_file()])
	_directorio_temporal = tmp_dir
	_ruta_entrada_temporal = entrada
	
	var zip = ZIPReader.new()
	if zip.open(ruta_osz) != OK:
		_limpiar_tmp()
		conversion_terminada.emit("", false)
		return
	var bytes = zip.read_file(nombre_video)
	zip.close()
	if bytes.is_empty():
		_limpiar_tmp()
		conversion_terminada.emit("", false)
		return
	var f = FileAccess.open(entrada, FileAccess.WRITE)
	if f == null:
		_limpiar_tmp()
		conversion_terminada.emit("", false)
		return
	f.store_buffer(bytes)
	f.close()
	
	_ruta_salida = salida
	_ruta_salida_temporal = "%s/salida.ogv" % tmp_dir
	var salida_abs = ProjectSettings.globalize_path(_ruta_salida_temporal)
	_cancelado = false
	_en_progreso = true
	_proceso = OS.create_process(ffmpeg, [
		"-y", "-v", "error",
		"-i", entrada,
		"-c:v", "libtheora", "-speed_level", "3", "-q:v", "7",
		"-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2",
		"-an",
		salida_abs
	])
	if _proceso <= 0:
		_en_progreso = false
		_limpiar_tmp()
		conversion_terminada.emit("", false)


func _process(_delta: float) -> void:
	if not _en_progreso or _proceso <= 0:
		return
	if OS.is_process_running(_proceso):
		return
	var codigo = OS.get_process_exit_code(_proceso)
	_proceso = -1
	_en_progreso = false
	var exito = codigo == 0 and FileAccess.file_exists(_ruta_salida_temporal)
	if exito:
		var error := DirAccess.rename_absolute(
			ProjectSettings.globalize_path(_ruta_salida_temporal),
			ProjectSettings.globalize_path(_ruta_salida)
		)
		exito = error == OK
		if not exito:
			push_error("No se pudo guardar la caché del video (error %d)." % error)
	_limpiar_tmp()
	conversion_terminada.emit(_ruta_salida if exito else "", exito)


func _limpiar_tmp() -> void:
	if not _ruta_entrada_temporal.is_empty() and FileAccess.file_exists(_ruta_entrada_temporal):
		if DirAccess.remove_absolute(_ruta_entrada_temporal) != OK:
			push_warning("No se pudo borrar el video temporal de entrada.")
	if not _ruta_salida_temporal.is_empty() and FileAccess.file_exists(_ruta_salida_temporal):
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(_ruta_salida_temporal)) != OK:
			push_warning("No se pudo borrar la conversión temporal de video.")
	if not _directorio_temporal.is_empty():
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(_directorio_temporal)) != OK:
			push_warning("No se pudo borrar el directorio temporal de video.")
	_ruta_entrada_temporal = ""
	_ruta_salida_temporal = ""
	_directorio_temporal = ""


func esta_convirtiendo() -> bool:
	return _en_progreso


func cancelar() -> void:
	_cancelado = true
	if _proceso > 0 and OS.is_process_running(_proceso):
		var error := OS.kill(_proceso)
		if error != OK:
			push_error("No se pudo detener la conversión de video (error %d)." % error)
			return
	_proceso = -1
	_en_progreso = false
	_limpiar_tmp()
