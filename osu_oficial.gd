extends Control

signal mapa_descargado(ruta_osz: String)
signal descarga_automatica_terminada(exito: bool, ruta_osz: String, mensaje: String)

const HEADERS = [
	"User-Agent: Beatpulse/1.0",
	"Accept: application/json"
]
const HEADERS_DESCARGA = [
	"User-Agent: Beatpulse/1.0",
	"Accept: application/octet-stream, */*"
]
const HEADERS_IMAGEN = [
	"User-Agent: Beatpulse/1.0",
	"Accept: image/jpeg, image/png, image/webp, */*"
]

const URL_BUSCAR_BASE = "https://osu.direct/api/v2/search?mode=0&amount=40"
const URL_BUSCAR_ALTERNATIVA = "https://api.nerinyan.moe/search?m=0&ps=40"
const ESTADOS_BUSQUEDA_ALTERNATIVA = ["ranked", "all", "loved", "qualified", "pending", "graveyard"]
const MIRRORS_DESCARGA = [
	{"nombre": "osu.direct", "url": "https://osu.direct/api/d/%d"},
	{"nombre": "catboy.best", "url": "https://catboy.best/d/%d"},
	{"nombre": "nerinyan.moe", "url": "https://api.nerinyan.moe/d/%d"},
	{"nombre": "beatconnect.io", "url": "https://beatconnect.io/b/%d"}
]

const ESTADOS_BUSQUEDA = [
	{"label": "Ranked", "param": "1"},
	{"label": "Todos", "param": ""},
	{"label": "Loved", "param": "4"},
	{"label": "Qualified", "param": "3"},
	{"label": "Pending", "param": "0"},
	{"label": "Graveyard", "param": "-2"}
]

const RANGOS_ESTRELLAS = [
	{"label": "Cualquiera", "min": -1.0, "max": 999.0},
	{"label": "Fácil (< 3★)", "min": 0.0, "max": 3.0},
	{"label": "Normal (3 - 4.5★)", "min": 3.0, "max": 4.5},
	{"label": "Difícil (4.5 - 6★)", "min": 4.5, "max": 6.0},
	{"label": "Experto (6★+)", "min": 6.0, "max": 999.0}
]

var ruta_descarga_actual: String = ""
var nombre_descarga_actual: String = ""
var set_id_descarga_actual: int = 0
var indice_mirror_actual: int = 0
var indice_mirror_busqueda: int = 0
var descargando: bool = false

var http_buscar: HTTPRequest
var http_descargar: HTTPRequest

# Descarga automatica de un mapa que falta (multijugador)
var _auto_http: HTTPRequest = null
var _auto_set_id: int = 0
var _auto_ruta: String = ""
var _auto_mirror: int = 0
var _auto_busqueda_alternativa: bool = false
var _auto_artista: String = ""
var _auto_nombre_mapa: String = ""
var _auto_titulo: String = ""
var _auto_activo: bool = false
var _auto_hash_esperado: String = ""
var _auto_ruta_temporal: String = ""
var _auto_candidatos: Array[int] = []
var _auto_ids_intentados: Array[int] = []
var _auto_busqueda_realizada: bool = false
var _auto_hash_distinto: bool = false

var trabajadores_img: Array = [] # Array de {"http": HTTPRequest, "ocupado": bool, "url": String, "rect": TextureRect}
var cola_portadas: Array = [] # Array de {"url": String, "rect": TextureRect}
var cache_portadas: Dictionary = {} # url -> ImageTexture
var resultados_crudos: Array = []

var lbl_estado: Label
var caja_busqueda: LineEdit
var btn_buscar: Button
var opt_estado: OptionButton
var opt_estrellas: OptionButton
var lista_resultados: VBoxContainer

func _init():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	visibility_changed.connect(_on_visibilidad_cambiada)
	
	var usar_hilos = not OS.has_feature("web")
	
	http_buscar = HTTPRequest.new()
	http_buscar.use_threads = usar_hilos
	http_buscar.timeout = 15.0
	http_buscar.request_completed.connect(_on_busqueda_lista)
	add_child(http_buscar)
	
	http_descargar = HTTPRequest.new()
	http_descargar.use_threads = usar_hilos
	http_descargar.timeout = 45.0
	http_descargar.request_completed.connect(_on_descarga_completada)
	add_child(http_descargar)
	
	for i in range(4):
		var h_img = HTTPRequest.new()
		h_img.use_threads = usar_hilos
		h_img.timeout = 12.0
		var trab = {"http": h_img, "ocupado": false, "url": "", "rect": null}
		h_img.request_completed.connect(_on_portada_descargada.bind(trab))
		add_child(h_img)
		trabajadores_img.append(trab)
		
	construir_ventana()

func _on_visibilidad_cambiada():
	if visible:
		if caja_busqueda != null:
			caja_busqueda.grab_focus()
		if resultados_crudos.is_empty():
			buscar_mapas()

func _input(event):
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		visible = false
		get_viewport().set_input_as_handled()

func _crear_estilo_fila() -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.13, 0.19, 0.92)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.12)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	return sb

func construir_ventana():
	var fondo_oscuro = ColorRect.new()
	fondo_oscuro.color = Color(0.0, 0.0, 0.0, 0.72)
	fondo_oscuro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fondo_oscuro)
	
	var centro = CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centro)
	
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(780, 540)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.14, 0.96)
	sb.border_color = Color(0.35, 0.78, 1.0, 0.7)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(4)
	panel.add_theme_stylebox_override("panel", sb)
	centro.add_child(panel)
	
	var margen = MarginContainer.new()
	margen.add_theme_constant_override("margin_left", 20)
	margen.add_theme_constant_override("margin_right", 20)
	margen.add_theme_constant_override("margin_top", 16)
	margen.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margen)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margen.add_child(vbox)
	
	var barra_sup = HBoxContainer.new()
	vbox.add_child(barra_sup)
	
	var titulo = Label.new()
	titulo.text = "Descargar mapas de osu! (osu.direct)"
	titulo.add_theme_font_size_override("font_size", 18)
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	barra_sup.add_child(titulo)
	
	var btn_cerrar = Button.new()
	btn_cerrar.text = "Cerrar (Esc)"
	btn_cerrar.pressed.connect(func(): visible = false)
	barra_sup.add_child(btn_cerrar)
	
	var barra_busq = HBoxContainer.new()
	barra_busq.add_theme_constant_override("separation", 8)
	vbox.add_child(barra_busq)
	
	caja_busqueda = LineEdit.new()
	caja_busqueda.placeholder_text = "Buscar canción, anime, artista o mapper (vacío = recientes)..."
	caja_busqueda.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caja_busqueda.text_submitted.connect(func(_t): buscar_mapas())
	barra_busq.add_child(caja_busqueda)
	
	btn_buscar = Button.new()
	btn_buscar.text = "Buscar"
	btn_buscar.custom_minimum_size = Vector2(96, 0)
	btn_buscar.pressed.connect(buscar_mapas)
	barra_busq.add_child(btn_buscar)
	
	var barra_filtros = HBoxContainer.new()
	barra_filtros.add_theme_constant_override("separation", 12)
	vbox.add_child(barra_filtros)
	
	var lbl_est = Label.new()
	lbl_est.text = "Estado:"
	lbl_est.modulate = Color(0.8, 0.85, 0.95)
	barra_filtros.add_child(lbl_est)
	
	opt_estado = OptionButton.new()
	for e in ESTADOS_BUSQUEDA:
		opt_estado.add_item(e["label"])
	opt_estado.select(0) # Ranked por defecto
	opt_estado.item_selected.connect(func(_i): buscar_mapas())
	barra_filtros.add_child(opt_estado)
	
	var lbl_sr = Label.new()
	lbl_sr.text = "Dificultad:"
	lbl_sr.modulate = Color(0.8, 0.85, 0.95)
	barra_filtros.add_child(lbl_sr)
	
	opt_estrellas = OptionButton.new()
	for r in RANGOS_ESTRELLAS:
		opt_estrellas.add_item(r["label"])
	opt_estrellas.select(0)
	opt_estrellas.item_selected.connect(func(_i): _renderizar_resultados())
	barra_filtros.add_child(opt_estrellas)
	
	lbl_estado = Label.new()
	lbl_estado.text = "Escribe algo o usa los filtros para buscar mapas."
	lbl_estado.modulate = Color(0.8, 0.9, 1.0)
	vbox.add_child(lbl_estado)
	
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	
	lista_resultados = VBoxContainer.new()
	lista_resultados.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lista_resultados.add_theme_constant_override("separation", 8)
	scroll.add_child(lista_resultados)

func _process(_delta: float):
	if not visible or not descargando:
		return
	var mirror_nombre = MIRRORS_DESCARGA[indice_mirror_actual]["nombre"]
	var descargados = http_descargar.get_downloaded_bytes()
	var total = http_descargar.get_body_size()
	if total > 0:
		var pct = int(clamp(float(descargados) / float(total) * 100.0, 0.0, 100.0))
		var mb_cur = float(descargados) / 1048576.0
		var mb_tot = float(total) / 1048576.0
		lbl_estado.text = "Descargando %s (%s)... %d%% (%.1f / %.1f MB)" % [nombre_descarga_actual, mirror_nombre, pct, mb_cur, mb_tot]
	elif descargados > 0:
		var mb_cur = float(descargados) / 1048576.0
		lbl_estado.text = "Descargando %s (%s)... %.1f MB" % [nombre_descarga_actual, mirror_nombre, mb_cur]

func buscar_mapas():
	http_buscar.cancel_request()
	indice_mirror_busqueda = 0
	lbl_estado.text = "Buscando en osu.direct..."
	_solicitar_busqueda()

func _solicitar_busqueda():
	var q = caja_busqueda.text.strip_edges()
	var idx_est = opt_estado.selected if opt_estado != null else 0
	var url: String
	if indice_mirror_busqueda == 0:
		url = URL_BUSCAR_BASE
		var param_est = ESTADOS_BUSQUEDA[idx_est]["param"]
		if q != "":
			url += "&q=" + q.uri_encode()
		if param_est != "":
			url += "&status=" + param_est
	else:
		url = URL_BUSCAR_ALTERNATIVA
		if q != "":
			url += "&q=" + q.uri_encode()
		var estado_alt = ESTADOS_BUSQUEDA_ALTERNATIVA[idx_est]
		if estado_alt != "all":
			url += "&s=" + estado_alt.uri_encode()
	var err = http_buscar.request(url, HEADERS)
	if err != OK:
		_continuar_busqueda_alternativa(err, 0)

func _on_busqueda_lista(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_continuar_busqueda_alternativa(result, code)
		return
	var json = JSON.parse_string(body.get_string_from_utf8())
	var lista: Array = []
	if typeof(json) == TYPE_ARRAY:
		lista = json
	elif typeof(json) == TYPE_DICTIONARY:
		if json.has("beatmapsets") and typeof(json["beatmapsets"]) == TYPE_ARRAY:
			lista = json["beatmapsets"]
		elif json.has("data") and typeof(json["data"]) == TYPE_ARRAY:
			lista = json["data"]
	if lista.is_empty() and indice_mirror_busqueda == 0:
		indice_mirror_busqueda = 1
		lbl_estado.text = "osu.direct no devolvió resultados; probando NeriNyan..."
		_solicitar_busqueda()
		return
	resultados_crudos = lista
	_renderizar_resultados()
	if indice_mirror_busqueda == 1 and not lista.is_empty():
		lbl_estado.text += " (NeriNyan)"

func _continuar_busqueda_alternativa(result: int, code: int):
	if indice_mirror_busqueda == 0:
		indice_mirror_busqueda = 1
		lbl_estado.text = "osu.direct no respondió; probando NeriNyan..."
		_solicitar_busqueda()
	else:
		lbl_estado.text = "Falló osu.direct y NeriNyan (HTTP %d, res %d). Revisa conexión, DNS o certificados." % [code, result]

static func _estado_video(resultado: Dictionary) -> int:
	var video: Variant = resultado.get("video")
	if typeof(video) == TYPE_BOOL:
		return 1 if video else 0
	if typeof(video) in [TYPE_INT, TYPE_FLOAT] and video in [0, 1]:
		return int(video)
	return -1

func _renderizar_resultados():
	cola_portadas.clear()
	for h in lista_resultados.get_children():
		h.queue_free()
		
	if resultados_crudos.is_empty():
		lbl_estado.text = "Sin resultados."
		return
		
	var rango = RANGOS_ESTRELLAS[opt_estrellas.selected if opt_estrellas != null else 0]
	var r_min: float = rango["min"]
	var r_max: float = rango["max"]
	var filtrar_sr = r_min >= 0.0
	
	var mostrados = 0
	for s in resultados_crudos:
		if typeof(s) != TYPE_DICTIONARY:
			continue
		var set_id = int(s.get("id", 0))
		if set_id <= 0:
			continue
		var titulo = str(s.get("title", "Sin título"))
		var artista = str(s.get("artist", ""))
		var creador = str(s.get("creator", ""))
		var estado_mapa = str(s.get("status", ""))
		
		var difs_osu = 0
		var sr_min = 999.0
		var sr_max = 0.0
		var cumple_rango = not filtrar_sr
		var beatmaps = s.get("beatmaps", [])
		if typeof(beatmaps) == TYPE_ARRAY:
			for bm in beatmaps:
				if typeof(bm) == TYPE_DICTIONARY and str(bm.get("mode", "osu")) == "osu":
					difs_osu += 1
					var sr = float(bm.get("difficulty_rating", 0.0))
					sr_min = min(sr_min, sr)
					sr_max = max(sr_max, sr)
					if filtrar_sr and sr >= r_min and sr < r_max:
						cumple_rango = true
						
		if typeof(beatmaps) == TYPE_ARRAY and not beatmaps.is_empty() and difs_osu == 0:
			continue
		if not cumple_rango:
			continue
			
		mostrados += 1
		var tarjeta = PanelContainer.new()
		tarjeta.add_theme_stylebox_override("panel", _crear_estilo_fila())
		lista_resultados.add_child(tarjeta)
		
		var fila = HBoxContainer.new()
		fila.add_theme_constant_override("separation", 12)
		tarjeta.add_child(fila)
		
		var marco_img = ColorRect.new()
		marco_img.custom_minimum_size = Vector2(108, 56)
		marco_img.color = Color(0.05, 0.06, 0.09, 1.0)
		fila.add_child(marco_img)
		
		var img_portada = TextureRect.new()
		img_portada.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		img_portada.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img_portada.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		marco_img.add_child(img_portada)
		
		var url_portada = ""
		var covers = s.get("covers", null)
		if typeof(covers) == TYPE_DICTIONARY:
			url_portada = str(covers.get("card", covers.get("list", "")))
		if url_portada == "":
			url_portada = "https://assets.ppy.sh/beatmaps/%d/covers/card.jpg" % set_id
		_encolar_portada(url_portada, img_portada)
		
		var col_info = VBoxContainer.new()
		col_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		col_info.add_theme_constant_override("separation", 2)
		fila.add_child(col_info)
		
		var lbl_titulo = Label.new()
		lbl_titulo.text = "%s - %s" % [titulo, artista]
		lbl_titulo.clip_text = true
		col_info.add_child(lbl_titulo)
		
		var txt_sr = ""
		if difs_osu > 0:
			var suf_dif = "dif" if difs_osu == 1 else "difs"
			if abs(sr_max - sr_min) < 0.05:
				txt_sr = "★ %.2f  ·  %d %s" % [sr_min, difs_osu, suf_dif]
			else:
				txt_sr = "★ %.2f - %.2f  ·  %d %s" % [sr_min, sr_max, difs_osu, suf_dif]
		var lbl_meta = Label.new()
		lbl_meta.text = "por %s  |  %s  |  [%s]" % [creador, txt_sr, estado_mapa]
		lbl_meta.modulate = Color(0.68, 0.78, 0.92)
		lbl_meta.add_theme_font_size_override("font_size", 13)
		lbl_meta.clip_text = true
		col_info.add_child(lbl_meta)

		var indicador_video := Label.new()
		indicador_video.name = "IndicadorVideo"
		match _estado_video(s):
			1:
				indicador_video.text = "Con vídeo"
				indicador_video.modulate = Color(0.55, 0.9, 0.72)
			0:
				indicador_video.text = "Sin vídeo"
				indicador_video.modulate = Color(0.75, 0.78, 0.84)
			_:
				indicador_video.text = "Vídeo desconocido"
				indicador_video.modulate = Color(0.9, 0.8, 0.6)
		indicador_video.tooltip_text = "Información del catálogo; el contenido puede variar según el espejo de descarga."
		indicador_video.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fila.add_child(indicador_video)
		
		var btn_dl = Button.new()
		btn_dl.text = "Descargar"
		btn_dl.custom_minimum_size = Vector2(104, 40)
		btn_dl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn_dl.pressed.connect(descargar_mapa.bind(set_id, titulo))
		fila.add_child(btn_dl)
		
	if mostrados == 0:
		lbl_estado.text = "Ningún resultado coincide con los filtros actuales."
	else:
		lbl_estado.text = "%d mapas encontrados" % mostrados
		_procesar_cola_portadas()

func _encolar_portada(url: String, rect: TextureRect):
	if url == "":
		return
	if cache_portadas.has(url):
		rect.texture = cache_portadas[url]
		return
	cola_portadas.append({"url": url, "rect": rect})

func _procesar_cola_portadas():
	for trab in trabajadores_img:
		if trab["ocupado"]:
			continue
		while not cola_portadas.is_empty():
			var item = cola_portadas.pop_front()
			var rect: TextureRect = item["rect"]
			if not is_instance_valid(rect):
				continue
			var url: String = item["url"]
			if cache_portadas.has(url):
				rect.texture = cache_portadas[url]
				continue
			trab["ocupado"] = true
			trab["url"] = url
			trab["rect"] = rect
			var err = trab["http"].request(url, HEADERS_IMAGEN)
			if err != OK:
				trab["ocupado"] = false
			else:
				break

func _on_portada_descargada(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, trab: Dictionary):
	var url: String = trab["url"]
	var rect = trab["rect"]
	trab["ocupado"] = false
	trab["rect"] = null
	
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and not body.is_empty():
		var img = Image.new()
		var err = img.load_jpg_from_buffer(body)
		if err != OK:
			err = img.load_png_from_buffer(body)
		if err != OK:
			err = img.load_webp_from_buffer(body)
		if err == OK:
			var tex = ImageTexture.create_from_image(img)
			if cache_portadas.size() > 200:
				cache_portadas.clear()
			cache_portadas[url] = tex
			if is_instance_valid(rect):
				rect.texture = tex
				
	_procesar_cola_portadas()

func descargar_mapa(set_id: int, titulo: String):
	var directorio_mapas := BeatpulseStorage.directorio_mapas_importacion()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directorio_mapas))
	http_descargar.cancel_request()
	var limpio = titulo.validate_filename()
	if limpio == "":
		limpio = str(set_id)
	ruta_descarga_actual = "%s/%d %s.osz" % [directorio_mapas, set_id, limpio]
	nombre_descarga_actual = titulo
	set_id_descarga_actual = set_id
	indice_mirror_actual = 0
	_intentar_descarga_mirror()

func _intentar_descarga_mirror():
	if indice_mirror_actual >= MIRRORS_DESCARGA.size():
		descargando = false
		http_descargar.download_file = ""
		if FileAccess.file_exists(ruta_descarga_actual):
			DirAccess.remove_absolute(ruta_descarga_actual)
		lbl_estado.text = "No se pudo descargar este mapa en ningún espejo disponible."
		return
		
	var mirror = MIRRORS_DESCARGA[indice_mirror_actual]
	if FileAccess.file_exists(ruta_descarga_actual):
		DirAccess.remove_absolute(ruta_descarga_actual)
	http_descargar.download_file = ruta_descarga_actual
	descargando = true
	lbl_estado.text = "Conectando con %s para %s..." % [mirror["nombre"], nombre_descarga_actual]
	var err = http_descargar.request(mirror["url"] % set_id_descarga_actual, HEADERS_DESCARGA)
	if err != OK:
		indice_mirror_actual += 1
		_intentar_descarga_mirror()

func _on_descarga_completada(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray):
	http_descargar.download_file = ""
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and FileAccess.file_exists(ruta_descarga_actual):
		var zip = ZIPReader.new()
		if zip.open(ruta_descarga_actual) == OK:
			var es_valido = not zip.get_files().is_empty()
			zip.close()
			if es_valido:
				descargando = false
				lbl_estado.text = "¡Descargado (%s) y añadido a tu lista!" % MIRRORS_DESCARGA[indice_mirror_actual]["nombre"]
				mapa_descargado.emit(ruta_descarga_actual)
				return
				
	if FileAccess.file_exists(ruta_descarga_actual):
		DirAccess.remove_absolute(ruta_descarga_actual)
	indice_mirror_actual += 1
	if indice_mirror_actual < MIRRORS_DESCARGA.size():
		var sig_nombre = MIRRORS_DESCARGA[indice_mirror_actual]["nombre"]
		lbl_estado.text = "Espejo anterior falló (HTTP %d). Probando %s..." % [code, sig_nombre]
		_intentar_descarga_mirror()
	else:
		descargando = false
		lbl_estado.text = "Error al descargar en todos los espejos (último HTTP %d, res %d)" % [code, result]


# ---------------------------------------------------------------- descarga automatica

## Busca el beatmapset en osu.direct por artista/titulo y lo descarga.
## Emite descarga_automatica_terminada(exito, ruta_osz, mensaje).
func descargar_automatico(
	artista: String, titulo: String, _version: String = "",
	set_id: int = 0, hash_esperado: String = ""
) -> void:
	if _auto_activo:
		cancelar_descarga_automatica()
	_auto_activo = true
	_auto_artista = artista
	_auto_nombre_mapa = titulo
	_auto_titulo = "%s - %s" % [artista, titulo]
	_auto_set_id = 0
	_auto_ruta = ""
	_auto_mirror = 0
	_auto_busqueda_alternativa = false
	_auto_busqueda_realizada = false
	_auto_hash_distinto = false
	_auto_hash_esperado = hash_esperado.to_lower()
	_auto_candidatos.clear()
	_auto_ids_intentados.clear()
	_auto_ruta_temporal = ""
	if _auto_http == null:
		_auto_http = HTTPRequest.new()
		_auto_http.use_threads = not OS.has_feature("web")
		_auto_http.timeout = 20.0
		add_child(_auto_http)
	if set_id > 0:
		_auto_set_id = set_id
		_auto_ids_intentados.append(set_id)
		_intentar_auto_descarga()
	else:
		_solicitar_busqueda_automatica(artista, titulo)

func _solicitar_busqueda_automatica(artista: String, titulo: String):
	_auto_busqueda_realizada = true
	_auto_http.download_file = ""
	_auto_http.timeout = 15.0
	if _auto_http.request_completed.is_connected(_on_auto_descarga):
		_auto_http.request_completed.disconnect(_on_auto_descarga)
	if not _auto_http.request_completed.is_connected(_on_auto_busqueda):
		_auto_http.request_completed.connect(_on_auto_busqueda)
	var q := ("%s %s" % [artista, titulo]).strip_edges()
	if q == "":
		q = titulo
	var url := "https://osu.direct/api/v2/search?mode=0&amount=10&q=" + q.uri_encode()
	if _auto_busqueda_alternativa:
		url = "https://api.nerinyan.moe/search?m=0&s=all&ps=10&q=" + q.uri_encode()
	var err := _auto_http.request(url, HEADERS)
	if err != OK:
		if not _intentar_busqueda_automatica_alternativa(artista, titulo):
			_terminar_auto(false, "No se pudo iniciar la búsqueda (error %d)" % err)

func _intentar_busqueda_automatica_alternativa(artista: String, titulo: String) -> bool:
	if _auto_busqueda_alternativa:
		return false
	_auto_busqueda_alternativa = true
	_solicitar_busqueda_automatica(artista, titulo)
	return true


func _on_auto_busqueda(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		if not _intentar_busqueda_automatica_alternativa(_auto_artista, _auto_nombre_mapa):
			_terminar_auto(false, "Falló la búsqueda en osu.direct y NeriNyan (HTTP %d, res %d)" % [code, result])
		return
	var json = JSON.parse_string(body.get_string_from_utf8())
	var lista: Array = []
	if typeof(json) == TYPE_ARRAY:
		lista = json
	elif typeof(json) == TYPE_DICTIONARY:
		if json.has("beatmapsets") and typeof(json["beatmapsets"]) == TYPE_ARRAY:
			lista = json["beatmapsets"]
		elif json.has("data") and typeof(json["data"]) == TYPE_ARRAY:
			lista = json["data"]
	if lista.is_empty():
		if not _intentar_busqueda_automatica_alternativa(_auto_artista, _auto_nombre_mapa):
			_terminar_auto(false, "No se encontró el mapa en osu.direct ni en NeriNyan")
		return
	
	var candidatos: Array[Dictionary] = []
	for item in lista:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var sid := int(item.get("id", item.get("set_id", 0)))
		if sid <= 0 or _auto_ids_intentados.has(sid):
			continue
		var t := str(item.get("title", "")).to_lower()
		var a := str(item.get("artist", "")).to_lower()
		var punt := 0
		if t == _auto_nombre_mapa.to_lower():
			punt += 3
		elif t != "" and _auto_titulo.to_lower().contains(t):
			punt += 1
		if a != "" and _auto_titulo.to_lower().contains(a):
			punt += 2
		if punt > 0:
			candidatos.append({"id": sid, "puntos": punt})
	
	if candidatos.is_empty():
		if not _intentar_busqueda_automatica_alternativa(_auto_artista, _auto_nombre_mapa):
			_terminar_auto(false, "No se encontró el mapa en osu.direct ni en NeriNyan")
		return
	
	candidatos.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["puntos"]) > int(b["puntos"]))
	_auto_candidatos.clear()
	for candidato in candidatos:
		var id := int(candidato["id"])
		if not _auto_candidatos.has(id):
			_auto_candidatos.append(id)
		if _auto_candidatos.size() >= 4:
			break
	_intentar_siguiente_mapa_automatico()


func _intentar_siguiente_mapa_automatico() -> void:
	if not _auto_candidatos.is_empty():
		_auto_set_id = _auto_candidatos.pop_front()
		_auto_ids_intentados.append(_auto_set_id)
		_auto_mirror = 0
		_intentar_auto_descarga()
	elif not _auto_busqueda_realizada:
		_solicitar_busqueda_automatica(_auto_artista, _auto_nombre_mapa)
	elif not _auto_busqueda_alternativa:
		_intentar_busqueda_automatica_alternativa(_auto_artista, _auto_nombre_mapa)
	else:
		var mensaje := "Los mapas encontrados no coinciden con la dificultad del anfitrión." if _auto_hash_distinto else "No se pudo descargar el mapa en ningún espejo."
		_terminar_auto(false, mensaje)


func _intentar_auto_descarga() -> void:
	if _auto_mirror >= MIRRORS_DESCARGA.size():
		_intentar_siguiente_mapa_automatico()
		return
	var directorio_mapas := BeatpulseStorage.directorio_mapas_importacion()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directorio_mapas))
	if _auto_ruta_temporal.is_empty():
		_auto_ruta_temporal = "%s/.beatpulse-descarga-%d-%d.part" % [
			directorio_mapas, OS.get_process_id(), Time.get_ticks_usec()
		]
	
	if _auto_http == null:
		_auto_http = HTTPRequest.new()
		add_child(_auto_http)
	_auto_http.timeout = 90.0
	if _auto_http.request_completed.is_connected(_on_auto_busqueda):
		_auto_http.request_completed.disconnect(_on_auto_busqueda)
	if not _auto_http.request_completed.is_connected(_on_auto_descarga):
		_auto_http.request_completed.connect(_on_auto_descarga)
	_auto_http.download_file = _auto_ruta_temporal
	var url: String = MIRRORS_DESCARGA[_auto_mirror]["url"] % _auto_set_id
	var err := _auto_http.request(url, HEADERS_DESCARGA)
	if err != OK:
		_auto_mirror += 1
		_intentar_auto_descarga()


func _on_auto_descarga(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	if _auto_http != null:
		_auto_http.download_file = ""
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and FileAccess.file_exists(_auto_ruta_temporal):
		var zip := ZIPReader.new()
		if zip.open(_auto_ruta_temporal) == OK:
			var valido := not zip.get_files().is_empty()
			if valido and not _auto_hash_esperado.is_empty():
				valido = false
				for archivo in zip.get_files():
					if not archivo.to_lower().ends_with(".osu"):
						continue
					var contenido := zip.read_file(archivo)
					var contexto := HashingContext.new()
					if not contenido.is_empty() and contexto.start(HashingContext.HASH_SHA256) == OK and contexto.update(contenido) == OK and contexto.finish().hex_encode() == _auto_hash_esperado:
						valido = true
						break
				if not valido:
					_auto_hash_distinto = true
			zip.close()
			if valido:
				var directorio := BeatpulseStorage.directorio_mapas_importacion()
				var nombre := _auto_titulo.validate_filename()
				if nombre.is_empty():
					nombre = str(_auto_set_id)
				var sufijo := _auto_hash_esperado.left(12) if not _auto_hash_esperado.is_empty() else str(Time.get_ticks_usec())
				_auto_ruta = "%s/%d %s [%s].osz" % [directorio, _auto_set_id, nombre, sufijo]
				var numero := 2
				while FileAccess.file_exists(_auto_ruta):
					_auto_ruta = "%s/%d %s [%s] (%d).osz" % [directorio, _auto_set_id, nombre, sufijo, numero]
					numero += 1
				var err := DirAccess.rename_absolute(
					ProjectSettings.globalize_path(_auto_ruta_temporal),
					ProjectSettings.globalize_path(_auto_ruta)
				)
				if err != OK:
					_terminar_auto(false, "No se pudo guardar el mapa descargado (error %d)." % err)
					return
				_auto_ruta_temporal = ""
				_terminar_auto(true, "Mapa descargado: %s" % _auto_titulo)
				return
	if FileAccess.file_exists(_auto_ruta_temporal):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_auto_ruta_temporal))
	_auto_mirror += 1
	_intentar_auto_descarga()


func _terminar_auto(exito: bool, mensaje: String) -> void:
	_auto_activo = false
	if _auto_http != null:
		_auto_http.download_file = ""
		if _auto_http.request_completed.is_connected(_on_auto_descarga):
			_auto_http.request_completed.disconnect(_on_auto_descarga)
		if _auto_http.request_completed.is_connected(_on_auto_busqueda):
			_auto_http.request_completed.disconnect(_on_auto_busqueda)
	if not _auto_ruta_temporal.is_empty() and FileAccess.file_exists(_auto_ruta_temporal):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_auto_ruta_temporal))
	_auto_ruta_temporal = ""
	descarga_automatica_terminada.emit(exito, _auto_ruta if exito else "", mensaje)


func cancelar_descarga_automatica() -> void:
	if _auto_http != null:
		_auto_http.cancel_request()
		_auto_http.download_file = ""
		if _auto_http.request_completed.is_connected(_on_auto_descarga):
			_auto_http.request_completed.disconnect(_on_auto_descarga)
		if _auto_http.request_completed.is_connected(_on_auto_busqueda):
			_auto_http.request_completed.disconnect(_on_auto_busqueda)
	if not _auto_ruta_temporal.is_empty() and FileAccess.file_exists(_auto_ruta_temporal):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_auto_ruta_temporal))
	_auto_ruta_temporal = ""
	_auto_activo = false
