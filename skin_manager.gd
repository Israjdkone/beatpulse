class_name SkinManager
extends Node

signal skin_cambiada
signal config_cambiada

static var instancia: SkinManager = null

const RUTA_CONFIG = "user://config.cfg"
const MODOS_FPS_VALIDOS = ["vsync", "unlimited", "30", "60", "90", "120", "144", "165", "240", "360"]
const DIR_SKINS = "user://skins"
const RESOLUCIONES_PREDEFINIDAS = [
	Vector2i(800, 600),
	Vector2i(960, 540),
	Vector2i(1024, 768),
	Vector2i(1280, 720),
	Vector2i(1280, 800),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160)
]

# --- Configuración gráfica y de usuario ---
var skin_activa: String = "Default"
var opacidad_fondo: float = 0.72
var tamano_cursor: float = 1.0
var estela_cursor: bool = true
var rotar_cursor: bool = true
var expandir_cursor: bool = true
var mostrar_fps: bool = true
var modo_fps: String = "vsync"
var mostrar_borde_campo: bool = true
var mostrar_videos: bool = true
var permitir_skip_intro: bool = true
var pantalla_completa: bool = false
var resolucion_ventana: Vector2i = Vector2i(1280, 720)
var volumen_musica: float = 0.85
var volumen_efectos: float = 0.85
var offset_global_ms: float = 0.0
var offsets_mapa: Dictionary = {}
var tecla_juego_1: int = KEY_Z
var tecla_juego_2: int = KEY_X

# --- Datos de la skin cargada ---
var es_skin_personalizada: bool = false
var skin_cursor_rotar: bool = true
var skin_cursor_expandir: bool = true
var skin_cursor_centrado: bool = true
var hitcircle_prefix: String = "default"
var hitcircle_overlap: int = -2

var colores_combo: Array[Color] = [
	Color(0.20, 0.65, 1.00),
	Color(1.00, 0.35, 0.55),
	Color(0.30, 0.85, 0.45),
	Color(0.95, 0.65, 0.15)
]
var color_borde_slider: Color = Color(1.0, 1.0, 1.0, 0.85)
var tiene_track_override: bool = false
var color_track_slider: Color = Color(0.15, 0.15, 0.2, 0.95)
var color_menu_glow: Color = Color(0.28, 0.65, 0.9)
var color_song_select_active_text: Color = Color(0.92, 0.96, 1.0)
var color_song_select_inactive_text: Color = Color(0.72, 0.79, 0.9)

# Cada entrada en texturas es {"tex": ImageTexture, "hd": bool} o null
var texturas: Dictionary = {}
var digitos_combo: Array = [] # Array de 10 entradas {"tex": ImageTexture, "hd": bool} o null
var hitsound_normal: AudioStream = null
var failsound: AudioStream = null

func _enter_tree():
	instancia = self

func _ready():
	DirAccess.make_dir_recursive_absolute(DIR_SKINS)
	cargar_config()
	cargar_skin(skin_activa)

func cargar_config():
	var cfg = ConfigFile.new()
	if cfg.load(RUTA_CONFIG) == OK:
		skin_activa = str(cfg.get_value("general", "skin_activa", "Default"))
		opacidad_fondo = clamp(float(cfg.get_value("graficos", "opacidad_fondo", 0.72)), 0.0, 1.0)
		tamano_cursor = clamp(float(cfg.get_value("graficos", "tamano_cursor", 1.0)), 0.4, 2.5)
		estela_cursor = bool(cfg.get_value("graficos", "estela_cursor", true))
		rotar_cursor = bool(cfg.get_value("graficos", "rotar_cursor", true))
		expandir_cursor = bool(cfg.get_value("graficos", "expandir_cursor", true))
		mostrar_fps = bool(cfg.get_value("graficos", "mostrar_fps", true))
		var modo_fps_guardado = str(cfg.get_value("graficos", "modo_fps", "vsync"))
		if MODOS_FPS_VALIDOS.has(modo_fps_guardado):
			modo_fps = modo_fps_guardado
		else:
			push_warning("Modo de FPS guardado no válido (%s); se usará VSync." % modo_fps_guardado)
			modo_fps = "vsync"
		mostrar_borde_campo = bool(cfg.get_value("graficos", "mostrar_borde_campo", true))
		mostrar_videos = bool(cfg.get_value("graficos", "mostrar_videos", true))
		permitir_skip_intro = bool(cfg.get_value("general", "permitir_skip_intro", true))
		pantalla_completa = bool(cfg.get_value("graficos", "pantalla_completa", false))
		var resolucion_guardada: Variant = cfg.get_value(
			"graficos",
			"resolucion_ventana",
			Vector2i(1280, 720)
		)
		if resolucion_guardada is Vector2i and resolucion_guardada.x > 0 and resolucion_guardada.y > 0:
			resolucion_ventana = resolucion_guardada
		volumen_musica = clamp(float(cfg.get_value("audio", "volumen_musica", 0.85)), 0.0, 1.0)
		volumen_efectos = clamp(float(cfg.get_value("audio", "volumen_efectos", 0.85)), 0.0, 1.0)
		offset_global_ms = clampf(float(cfg.get_value("audio", "offset_global_ms", 0.0)), -500.0, 500.0)
		var offsets_guardados = cfg.get_value("audio", "offsets_mapa", {})
		if offsets_guardados is Dictionary:
			offsets_mapa.clear()
			for identificador in offsets_guardados:
				var valor_offset = offsets_guardados[identificador]
				if typeof(valor_offset) in [TYPE_INT, TYPE_FLOAT]:
					offsets_mapa[str(identificador)] = clampf(float(valor_offset), -50.0, 50.0)
		tecla_juego_1 = int(cfg.get_value("controles", "tecla_juego_1", KEY_Z))
		tecla_juego_2 = int(cfg.get_value("controles", "tecla_juego_2", KEY_X))
		if tecla_juego_1 == KEY_NONE or tecla_juego_1 == KEY_ESCAPE:
			tecla_juego_1 = KEY_Z
		if tecla_juego_2 == KEY_NONE or tecla_juego_2 == KEY_ESCAPE or tecla_juego_2 == tecla_juego_1:
			tecla_juego_2 = KEY_X if tecla_juego_1 != KEY_X else KEY_Z
	aplicar_modo_pantalla()
	aplicar_modo_fps()

func guardar_config():
	var cfg = ConfigFile.new()
	cfg.set_value("general", "skin_activa", skin_activa)
	cfg.set_value("graficos", "opacidad_fondo", opacidad_fondo)
	cfg.set_value("graficos", "tamano_cursor", tamano_cursor)
	cfg.set_value("graficos", "estela_cursor", estela_cursor)
	cfg.set_value("graficos", "rotar_cursor", rotar_cursor)
	cfg.set_value("graficos", "expandir_cursor", expandir_cursor)
	cfg.set_value("graficos", "mostrar_fps", mostrar_fps)
	cfg.set_value("graficos", "modo_fps", modo_fps)
	cfg.set_value("graficos", "mostrar_borde_campo", mostrar_borde_campo)
	cfg.set_value("graficos", "mostrar_videos", mostrar_videos)
	cfg.set_value("graficos", "pantalla_completa", pantalla_completa)
	cfg.set_value("graficos", "resolucion_ventana", resolucion_ventana)
	cfg.set_value("general", "permitir_skip_intro", permitir_skip_intro)
	cfg.set_value("audio", "volumen_musica", volumen_musica)
	cfg.set_value("audio", "volumen_efectos", volumen_efectos)
	cfg.set_value("audio", "offset_global_ms", offset_global_ms)
	cfg.set_value("audio", "offsets_mapa", offsets_mapa)
	cfg.set_value("controles", "tecla_juego_1", tecla_juego_1)
	cfg.set_value("controles", "tecla_juego_2", tecla_juego_2)
	cfg.save(RUTA_CONFIG)
	aplicar_modo_pantalla()
	aplicar_modo_fps()
	config_cambiada.emit()

func aplicar_modo_fps():
	if not MODOS_FPS_VALIDOS.has(modo_fps):
		push_error("Modo de FPS no válido: %s" % modo_fps)
		return

	var modo_vsync = DisplayServer.VSYNC_ENABLED
	if modo_fps == "unlimited" or not ["vsync", "unlimited"].has(modo_fps):
		modo_vsync = DisplayServer.VSYNC_DISABLED

	if not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(modo_vsync)

	Engine.max_fps = 0 if modo_fps in ["vsync", "unlimited"] else int(modo_fps)

func establecer_modo_fps(nuevo_modo: String) -> bool:
	if not MODOS_FPS_VALIDOS.has(nuevo_modo):
		push_error("No se puede establecer un modo de FPS no válido: %s" % nuevo_modo)
		return false
	modo_fps = nuevo_modo
	guardar_config()
	return true

func obtener_offset_mapa(identificador: String) -> float:
	return clampf(float(offsets_mapa.get(identificador, 0.0)), -50.0, 50.0)

func establecer_offset_mapa(identificador: String, offset_ms: float) -> void:
	if identificador.is_empty():
		return
	var offset_limitado = clampf(offset_ms, -50.0, 50.0)
	if is_zero_approx(offset_limitado):
		offsets_mapa.erase(identificador)
	else:
		offsets_mapa[identificador] = offset_limitado
	guardar_config()

func aplicar_modo_pantalla():
	if OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("ios"):
		return
	if DisplayServer.get_name() == "headless":
		return
	var resoluciones = obtener_resoluciones_ventana()
	if not resoluciones.has(resolucion_ventana) and not resoluciones.is_empty():
		resolucion_ventana = resoluciones.back()
	var modo_actual = DisplayServer.window_get_mode()
	if pantalla_completa:
		if modo_actual != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	var cambio_modo = modo_actual != DisplayServer.WINDOW_MODE_WINDOWED
	if cambio_modo:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var tamano_pantalla = DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	var tamano_objetivo = resolucion_ventana
	if tamano_pantalla.x > 0 and tamano_pantalla.y > 0:
		tamano_objetivo.x = mini(tamano_objetivo.x, tamano_pantalla.x)
		tamano_objetivo.y = mini(tamano_objetivo.y, tamano_pantalla.y)
	var cambio_tamano = DisplayServer.window_get_size() != tamano_objetivo
	if cambio_tamano:
		DisplayServer.window_set_size(tamano_objetivo)
	if cambio_modo or cambio_tamano:
		var pantalla_actual = DisplayServer.window_get_current_screen()
		var origen_pantalla = DisplayServer.screen_get_position(pantalla_actual)
		var tamano_pantalla_actual = DisplayServer.screen_get_size(pantalla_actual)
		var posicion = origen_pantalla + Vector2i(
			(tamano_pantalla_actual.x - tamano_objetivo.x) / 2,
			(tamano_pantalla_actual.y - tamano_objetivo.y) / 2
		)
		DisplayServer.window_set_position(posicion)

func obtener_resoluciones_ventana() -> Array[Vector2i]:
	var resoluciones: Array[Vector2i] = []
	var tamano_pantalla = DisplayServer.screen_get_size()
	var tamano_pantalla_valido = tamano_pantalla.x > 0 and tamano_pantalla.y > 0
	for resolucion in RESOLUCIONES_PREDEFINIDAS:
		if (
			not tamano_pantalla_valido
			or (resolucion.x <= tamano_pantalla.x and resolucion.y <= tamano_pantalla.y)
		):
			resoluciones.append(resolucion)
	if tamano_pantalla_valido and not resoluciones.has(tamano_pantalla):
		resoluciones.append(tamano_pantalla)
	if (
		resolucion_ventana.x > 0
		and resolucion_ventana.y > 0
		and (not tamano_pantalla_valido
			or (resolucion_ventana.x <= tamano_pantalla.x and resolucion_ventana.y <= tamano_pantalla.y))
		and not resoluciones.has(resolucion_ventana)
	):
		resoluciones.append(resolucion_ventana)
	resoluciones.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var area_a = a.x * a.y
		var area_b = b.x * b.y
		return area_a < area_b or (area_a == area_b and a.x < b.x)
	)
	return resoluciones

func escanear_skins() -> Array[String]:
	var lista: Array[String] = ["Default"]
	var dir = DirAccess.open(DIR_SKINS)
	if dir != null:
		var encontradas: Array[String] = []
		dir.list_dir_begin()
		var nombre = dir.get_next()
		while nombre != "":
			if dir.current_is_dir() and not nombre.begins_with("."):
				encontradas.append(nombre)
			nombre = dir.get_next()
		encontradas.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
		lista.append_array(encontradas)
	return lista

func importar_osk(ruta_osk: String) -> String:
	var ruta_global = ProjectSettings.globalize_path(ruta_osk)
	var zip = ZIPReader.new()
	if zip.open(ruta_global) != OK:
		return ""
		
	var nombre_base = ruta_global.get_file().get_basename().validate_filename()
	if nombre_base == "":
		nombre_base = "Skin_osu"
		
	var archivos = zip.get_files()
	if archivos.is_empty():
		zip.close()
		return ""
		
	# Detectar si todos los archivos vienen dentro de una única carpeta raíz
	var prefijo_comun = ""
	var archivos_validos: Array[String] = []
	for f_raw in archivos:
		var f_norm = f_raw.replace("\\", "/")
		if f_norm.ends_with("/") or f_norm.begins_with("__MACOSX/") or "/__MACOSX/" in f_norm:
			continue
		archivos_validos.append(f_norm)
		
	if archivos_validos.is_empty():
		zip.close()
		return ""
		
	var primer_sep = archivos_validos[0].find("/")
	if primer_sep > 0:
		var candidato = archivos_validos[0].substr(0, primer_sep + 1)
		var todos_iguales = true
		for f_norm in archivos_validos:
			if not f_norm.begins_with(candidato):
				todos_iguales = false
				break
		if todos_iguales:
			prefijo_comun = candidato
			
	var dir_destino = "%s/%s" % [DIR_SKINS, nombre_base]
	DirAccess.make_dir_recursive_absolute(dir_destino)
	
	for f in archivos:
		var f_norm = f.replace("\\", "/")
		if f_norm.ends_with("/") or f_norm.begins_with("__MACOSX/") or "/__MACOSX/" in f_norm:
			continue
		var rel = f_norm.substr(prefijo_comun.length()) if prefijo_comun != "" else f_norm
		if rel == "" or ".." in rel:
			continue
		var destino_archivo = dir_destino + "/" + rel
		DirAccess.make_dir_recursive_absolute(destino_archivo.get_base_dir())
		var bytes = zip.read_file(f)
		var out = FileAccess.open(destino_archivo, FileAccess.WRITE)
		if out != null:
			out.store_buffer(bytes)
			out.close()
			
	zip.close()
	return nombre_base

func _reiniciar_valores_default():
	es_skin_personalizada = false
	skin_cursor_rotar = true
	skin_cursor_expandir = true
	skin_cursor_centrado = true
	hitcircle_prefix = "default"
	hitcircle_overlap = -2
	colores_combo = [
		Color(0.20, 0.65, 1.00),
		Color(1.00, 0.35, 0.55),
		Color(0.30, 0.85, 0.45),
		Color(0.95, 0.65, 0.15)
	]
	color_borde_slider = Color(1.0, 1.0, 1.0, 0.85)
	tiene_track_override = false
	color_track_slider = Color(0.15, 0.15, 0.2, 0.95)
	color_menu_glow = Color(0.28, 0.65, 0.9)
	color_song_select_active_text = Color(0.92, 0.96, 1.0)
	color_song_select_inactive_text = Color(0.72, 0.79, 0.9)
	texturas.clear()
	digitos_combo.clear()
	digitos_combo.resize(10)
	hitsound_normal = null
	failsound = null

func cargar_skin(nombre_skin: String):
	_reiniciar_valores_default()
	skin_activa = nombre_skin
	
	if nombre_skin == "Default" or nombre_skin == "":
		skin_cambiada.emit()
		return
		
	var dir_skin = "%s/%s" % [DIR_SKINS, nombre_skin]
	if not DirAccess.dir_exists_absolute(dir_skin):
		skin_activa = "Default"
		skin_cambiada.emit()
		return
		
	var mapa_archivos = _indexar_archivos_skin(dir_skin)
	es_skin_personalizada = true
	
	if mapa_archivos.has("skin.ini"):
		_parsear_skin_ini(mapa_archivos["skin.ini"])
		
	var claves_tex = [
		"cursor", "cursortrail", "cursormiddle",
		"hitcircle", "hitcircleoverlay", "approachcircle",
		"sliderfollowcircle", "reversearrow",
		"spinner-circle", "spinner-approachcircle", "spinner-background",
		"scorebar-bg", "scorebar-colour", "scorebar-marker",
		"scorebar-ki", "scorebar-kidanger", "scorebar-kidanger2",
		"ranking-panel", "ranking-title", "ranking-maxcombo", "ranking-accuracy",
		"ranking-x", "ranking-xh", "ranking-s", "ranking-sh",
		"ranking-a", "ranking-b", "ranking-c", "ranking-d",
		"ranking-300", "ranking-300g", "ranking-300k", "ranking-100", "ranking-100k", "ranking-50", "ranking-miss",
		"fail-background", "menu-background", "section-pass", "section-fail", "selection-pass", "selection-fail",
		"pause-overlay", "pause-continue", "pause-retry", "pause-back",
		"hit300", "hit300g", "hit300k", "hit100", "hit100k", "hit50", "hit0"
	]
	for clave in claves_tex:
		var datos_textura = _cargar_textura_skin(mapa_archivos, clave)
		if clave in ["section-pass", "section-fail"] and datos_textura != null:
			datos_textura["tex"] = _centrar_ilustracion_evento(datos_textura["tex"])
		texturas[clave] = datos_textura
		
	var sliderb = _cargar_textura_skin(mapa_archivos, "sliderb0")
	if sliderb == null:
		sliderb = _cargar_textura_skin(mapa_archivos, "sliderb")
	texturas["sliderb"] = sliderb
	
	for d in range(10):
		var pref_norm = hitcircle_prefix.replace("\\", "/").to_lower()
		var tex_d = _cargar_textura_skin(mapa_archivos, "%s-%d" % [pref_norm, d])
		if tex_d == null and "/" in pref_norm:
			tex_d = _cargar_textura_skin(mapa_archivos, "%s-%d" % [pref_norm.get_file(), d])
		if tex_d == null and pref_norm != "default":
			tex_d = _cargar_textura_skin(mapa_archivos, "default-%d" % d)
		digitos_combo[d] = tex_d
		
	hitsound_normal = _cargar_audio_skin(mapa_archivos, "normal-hitnormal")
	failsound = _cargar_audio_skin(mapa_archivos, "failsound")
	if failsound == null:
		failsound = _cargar_audio_skin(mapa_archivos, "failsound-soft")
	skin_cambiada.emit()

func _indexar_archivos_skin(dir_skin: String) -> Dictionary:
	var mapa: Dictionary = {}
	_escanear_dir_skin(dir_skin, "", mapa)
	return mapa

func _escanear_dir_skin(dir_actual: String, rel_actual: String, mapa: Dictionary):
	var dir = DirAccess.open(dir_actual)
	if dir == null:
		return
	dir.list_dir_begin()
	var nombre = dir.get_next()
	while nombre != "":
		if not nombre.begins_with(".") and nombre != "__MACOSX":
			var ruta_completa = dir_actual + "/" + nombre
			var rel = nombre if rel_actual == "" else (rel_actual + "/" + nombre)
			if dir.current_is_dir():
				_escanear_dir_skin(ruta_completa, rel, mapa)
			else:
				var clave_rel = rel.to_lower()
				mapa[clave_rel] = ruta_completa
				var clave_base = nombre.to_lower()
				if not mapa.has(clave_base):
					mapa[clave_base] = ruta_completa
		nombre = dir.get_next()

func _parsear_skin_ini(ruta_ini: String):
	var texto = FileAccess.get_file_as_string(ruta_ini)
	if texto == "":
		return
	texto = texto.trim_prefix("\ufeff")
	var seccion = ""
	var nuevos_combos: Array[Color] = []
	
	for linea_cruda in texto.split("\n"):
		var idx_com = linea_cruda.find("//")
		var sin_com = linea_cruda.substr(0, idx_com) if idx_com != -1 else linea_cruda
		var linea = sin_com.strip_edges()
		if linea == "":
			continue
		if linea.begins_with("[") and linea.ends_with("]"):
			seccion = linea.to_lower()
			continue
		var pos_dos_puntos = linea.find(":")
		if pos_dos_puntos == -1:
			continue
		var clave = linea.substr(0, pos_dos_puntos).strip_edges().to_lower()
		var valor = linea.substr(pos_dos_puntos + 1).strip_edges()
		
		if seccion == "[general]":
			if clave == "cursorrotate":
				skin_cursor_rotar = int(valor) != 0
			elif clave == "cursorexpand":
				skin_cursor_expandir = int(valor) != 0
			elif clave == "cursorcentre":
				skin_cursor_centrado = int(valor) != 0
		elif seccion == "[colours]":
			if clave.begins_with("combo") and clave.substr(5).is_valid_int():
				var col = _parsear_color_rgb(valor)
				if col != Color.TRANSPARENT:
					nuevos_combos.append(col)
			elif clave == "sliderborder":
				var col_b = _parsear_color_rgb(valor)
				if col_b != Color.TRANSPARENT:
					color_borde_slider = col_b
			elif clave == "slidertrackoverride":
				var col_t = _parsear_color_rgb(valor)
				if col_t != Color.TRANSPARENT:
					tiene_track_override = true
					color_track_slider = col_t
			elif clave == "menuglow":
				var color_glow = _parsear_color_rgb(valor)
				if color_glow != Color.TRANSPARENT:
					color_menu_glow = color_glow
			elif clave == "songselectactivetext":
				var color_activo = _parsear_color_rgb(valor)
				if color_activo != Color.TRANSPARENT:
					color_song_select_active_text = color_activo
			elif clave == "songselectinactivetext":
				var color_inactivo = _parsear_color_rgb(valor)
				if color_inactivo != Color.TRANSPARENT:
					color_song_select_inactive_text = color_inactivo
		elif seccion == "[fonts]":
			if clave == "hitcircleprefix" and valor != "":
				hitcircle_prefix = valor
			elif clave == "hitcircleoverlap":
				hitcircle_overlap = int(valor)
				
	if not nuevos_combos.is_empty():
		colores_combo = nuevos_combos

func _parsear_color_rgb(valor: String) -> Color:
	var p = valor.split(",")
	if p.size() < 3:
		return Color.TRANSPARENT
	var r = clamp(float(p[0].strip_edges()) / 255.0, 0.0, 1.0)
	var g = clamp(float(p[1].strip_edges()) / 255.0, 0.0, 1.0)
	var b = clamp(float(p[2].strip_edges()) / 255.0, 0.0, 1.0)
	var a = 1.0
	if p.size() >= 4:
		a = clamp(float(p[3].strip_edges()) / 255.0, 0.0, 1.0)
	return Color(r, g, b, a)

func _cargar_textura_skin(mapa: Dictionary, nombre_base: String):
	var ruta = ""
	var es_hd = false
	var extensiones := [".png", ".jpg", ".jpeg", ".bmp", ".webp"]
	for extension in extensiones:
		var clave_hd: String = (nombre_base + "@2x" + extension).to_lower()
		if mapa.has(clave_hd):
			ruta = mapa[clave_hd]
			es_hd = true
			break
	if ruta.is_empty():
		for extension in extensiones:
			var clave_sd: String = (nombre_base + extension).to_lower()
			if mapa.has(clave_sd):
				ruta = mapa[clave_sd]
				break
	if ruta.is_empty():
		return null
		
	var img = Image.new()
	var err = img.load(ruta)
	if err != OK:
		var bytes = FileAccess.get_file_as_bytes(ruta)
		if bytes.is_empty():
			return null
		err = img.load_png_from_buffer(bytes)
		if err != OK:
			err = img.load_jpg_from_buffer(bytes)
		if err != OK:
			err = img.load_webp_from_buffer(bytes)
		if err != OK:
			return null
	return {"tex": ImageTexture.create_from_image(img), "hd": es_hd}

func _centrar_ilustracion_evento(textura: Texture2D) -> Texture2D:
	# Center detached upper artwork while keeping the skin's lower banner in place.
	var imagen := textura.get_image()
	if (
		imagen == null
		or imagen.is_empty()
		or imagen.get_width() < 128
		or imagen.get_height() < 128
	):
		return textura
	var alto_region := mini(imagen.get_height(), int(float(imagen.get_height()) * 0.65))
	var minimo_x := imagen.get_width()
	var minimo_y := alto_region
	var maximo_x := -1
	var maximo_y := -1
	for y in range(alto_region):
		for x in range(imagen.get_width()):
			if imagen.get_pixel(x, y).a < 0.1:
				continue
			minimo_x = mini(minimo_x, x)
			minimo_y = mini(minimo_y, y)
			maximo_x = maxi(maximo_x, x)
			maximo_y = maxi(maximo_y, y)
	if maximo_x < minimo_x:
		return textura
	var ancho_region := maximo_x - minimo_x + 1
	var centro_region := (float(minimo_x) + float(maximo_x) + 1.0) * 0.5
	if (
		float(ancho_region) >= float(imagen.get_width()) * 0.6
		or absf(centro_region - float(imagen.get_width()) * 0.5) < float(imagen.get_width()) * 0.12
	):
		return textura

	var region_rect := Rect2i(minimo_x, minimo_y, ancho_region, maximo_y - minimo_y + 1)
	var region := imagen.get_region(region_rect)
	var destino_x := roundi((float(imagen.get_width()) - float(ancho_region)) * 0.5)
	for y in range(region_rect.position.y, region_rect.end.y):
		for x in range(region_rect.position.x, region_rect.end.x):
			imagen.set_pixel(x, y, Color.TRANSPARENT)
	imagen.blit_rect(region, region.get_used_rect(), Vector2i(destino_x, minimo_y))
	return ImageTexture.create_from_image(imagen)

func _cargar_audio_skin(mapa: Dictionary, nombre_base: String) -> AudioStream:
	for ext in [".wav", ".ogg", ".mp3"]:
		var clave = (nombre_base + ext).to_lower()
		if mapa.has(clave):
			var bytes = FileAccess.get_file_as_bytes(mapa[clave])
			if bytes.is_empty():
				continue
			if ext == ".wav":
				return AudioStreamWAV.load_from_buffer(bytes)
			elif ext == ".ogg":
				return AudioStreamOggVorbis.load_from_buffer(bytes)
			elif ext == ".mp3":
				var mp3 = AudioStreamMP3.new()
				mp3.data = bytes
				return mp3
	return null

func obtener_textura(clave: String):
	return texturas.get(clave, null)

func obtener_digito(d: int):
	if d < 0 or d > 9 or d >= digitos_combo.size():
		return null
	return digitos_combo[d]
