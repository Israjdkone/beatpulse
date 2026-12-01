extends Node2D

const EntradaMgr = preload("res://entrada_juego.gd")
const SHADER_MASCARA_SLIDER = preload("res://shaders/slider_mask.gdshader")

signal nota_resuelta(puntos: int, texto: String, pos: Vector2, combo_antes: int, es_slider: bool)
signal slider_tick(pos: Vector2, nota: Node2D, es_cabeza: bool, es_bono: bool)
signal spinner_bonus(puntos: int)
signal slider_bonus(puntos: int)
signal slider_combo_break(es_cabeza: bool, es_cola: bool)
signal spinner_iniciado(nota: Node2D)
signal spinner_limpiado
signal desfase_golpe(milisegundos: float)

const VELOCIDAD_MAX_SPINNER_RPM: float = 477.0
const META_EVENTO_GOLPE_CONSUMIDO: StringName = &"beatpulse_hit_input_consumed"

static var tex_interior: ImageTexture
static var tex_borde: ImageTexture
static var tex_aro: ImageTexture

var tiempo_objetivo: float = 2.0
var tiempo_aparicion: float = 1.0
var radio: float = 36.0
var numero_combo: int = 1
var color_combo: Color = Color(0.2, 0.6, 1.0)
var combo_set_id: int = -1
var combo_set_object_index: int = 0
var combo_set_size: int = 1
var es_ultimo_objeto_combo: bool = false
var mod_hidden: bool = false
var mod_relax: bool = false
var mod_spinner_automatico: bool = false

var es_slider: bool = false
var puntos_slider: PackedVector2Array = PackedVector2Array()
var puntos_slider_visual: PackedVector2Array = PackedVector2Array()
var duracion_slider: float = 0.0
var velocidad_slider_osu: float = 0.0
var repeticiones: int = 1
var tiempos_ticks_slider: PackedFloat32Array = PackedFloat32Array()
var repeticiones_esperadas: int = 0
var repeticiones_tocadas: int = 0
var cola_bonificada: bool = false
var combo_antes_slider: int = -1

var es_spinner: bool = false
var duracion_spinner: float = 1.0
var overall_difficulty: float = 5.0
var rotaciones_spinner_requeridas: float = 5.0
var progreso_spinner: float = 0.0
var puntuacion_bonus_extra_spinner: int = 0
var combo_antes_spinner: int = -1
var spinner_activado: bool = false
var spinner_completado: bool = false
var velocidad_spinner_rpm: float = 0.0
var angulo_anterior: float = 0.0
var tiene_angulo_previo: bool = false
var giros_spinner_bonificados: int = 0

var tiempo_actual: float = 0.0
## Callable opcional sin argumentos que devuelve el tiempo actual del mapa, en segundos.
var proveedor_tiempo_entrada: Callable = Callable()
var registrar_entrada_replay: Callable = Callable()
var velocidad_mapa: float = 1.0
var cabeza_resuelta: bool = false
var cabeza_acertada: bool = false
var siguiendo_slider: bool = false
var tiempo_seguido: float = 0.0
var tramo_anterior: int = 0
## Ticks de combo del cuerpo ya otorgados (no incluye la cabeza).
var ticks_otorgados: int = 0
## Ticks de combo del cuerpo que ya deberian haberse otorgado a esta altura.
var ticks_esperados: int = 0
## Numero total de ticks del cuerpo del slider (uno por beat, como osu!stable).
var total_ticks_slider: int = 1
## Ticks del cuerpo que el jugador llego a tocar (para el juicio de la cola).
var ticks_tocados: int = 0
var cola_tocada: bool = false
var finalizado: bool = false

## Tiempo que el slider sigue vivo tras su final para poder cerrar la cola.
const MARGEN_COLA: float = 0.10

func ventana_300() -> float:
	return float(maxi(0, floori(80.0 - 6.0 * overall_difficulty))) / 1000.0

func ventana_100() -> float:
	return float(maxi(0, floori(140.0 - 8.0 * overall_difficulty))) / 1000.0

func ventana_50() -> float:
	return float(maxi(0, floori(200.0 - 10.0 * overall_difficulty))) / 1000.0

func _tiempo_para_juicio_entrada() -> float:
	if proveedor_tiempo_entrada.is_valid():
		var tiempo_proporcionado: Variant = proveedor_tiempo_entrada.call()
		if typeof(tiempo_proporcionado) == TYPE_FLOAT or typeof(tiempo_proporcionado) == TYPE_INT:
			return float(tiempo_proporcionado)
	return tiempo_actual

static func error_en_ventana(error_segundos: float, ventana_segundos: float) -> bool:
	var error_ms = roundi(absf(error_segundos) * 1000.0)
	var ventana_ms = roundi(ventana_segundos * 1000.0)
	return error_ms < ventana_ms

static func calcular_rotaciones_spinner(duracion: float, od: float) -> float:
	var dificultad = clampf(od, 0.0, 10.0)
	var rpm_requeridas = (
		lerpf(90.0, 150.0, dificultad / 5.0)
		if dificultad <= 5.0
		else lerpf(150.0, 225.0, (dificultad - 5.0) / 5.0)
	)
	var giros_requeridos = maxf(0.0, duracion) * rpm_requeridas / 60.0 + 0.5
	return floorf(giros_requeridos * 2.0 + 0.0001) / 2.0

var dedo_activo: int = -1
var pos_dedo: Vector2 = Vector2.ZERO
var jugador: int = 0

var alpha_entrada: float = 0.0
var alpha_cabeza: float = 1.0
var escala_cabeza: float = 1.0
var offset_y_cabeza: float = 0.0
var opacidad_hidden: float = 1.0
var trazo_slider: Sprite2D
var _viewport_mascara_slider: SubViewport
var _material_mascara_slider: ShaderMaterial
var col_slider_borde: Color = Color.WHITE
var col_slider_relleno: Color = Color.BLACK

static func asegurar_texturas_suaves():
	if tex_interior != null:
		return
	var tam = 256
	var centro = Vector2(tam * 0.5, tam * 0.5)
	var r_max = 118.0
	var r_borde_in = 107.0
	
	var img_in = Image.create(tam, tam, false, Image.FORMAT_RGBA8)
	var img_bd = Image.create(tam, tam, false, Image.FORMAT_RGBA8)
	var img_ar = Image.create(tam, tam, false, Image.FORMAT_RGBA8)
	
	for y in range(tam):
		for x in range(tam):
			var d = Vector2(x + 0.5, y + 0.5).distance_to(centro)
			
			# Textura interior con degradado suave y borde anti-aliased
			var a_in = clamp((r_borde_in + 2.0 - d) / 2.5, 0.0, 1.0)
			var sombra = lerp(1.10, 0.84, clamp(d / r_borde_in, 0.0, 1.0))
			img_in.set_pixel(x, y, Color(sombra, sombra, sombra, a_in))
			
			# Textura de borde blanco suave
			var a_bd_out = clamp((r_max + 1.5 - d) / 2.5, 0.0, 1.0)
			var a_bd_in = clamp((d - (r_borde_in - 1.5)) / 2.5, 0.0, 1.0)
			img_bd.set_pixel(x, y, Color(1.0, 1.0, 1.0, a_bd_out * a_bd_in))
			
			# Textura de aro exterior fino suave
			var a_ar_out = clamp((r_max + 1.5 - d) / 2.5, 0.0, 1.0)
			var a_ar_in = clamp((d - (r_max - 5.5)) / 2.5, 0.0, 1.0)
			img_ar.set_pixel(x, y, Color(1.0, 1.0, 1.0, a_ar_out * a_ar_in))
			
	tex_interior = ImageTexture.create_from_image(img_in)
	tex_borde = ImageTexture.create_from_image(img_bd)
	tex_aro = ImageTexture.create_from_image(img_ar)

var _tex_hitcircle: Texture2D
var _tex_hitcircleoverlay: Texture2D
var _tex_approachcircle: Texture2D
var _tex_sliderb: Texture2D
var _frames_sliderb: Array[Texture2D] = []
var _slider_ball_tint: bool = false
var _tex_sliderscorepoint: Texture2D
var _tex_sliderfollowcircle: Texture2D
var _tex_reversearrow: Texture2D
var _digitos_tex: Array = []
var _digitos_ok: bool = false
var _overlap_digitos: float = 0.0
var _skin_personalizada: bool = false
var _largo_slider: float = 0.0
var _opacidad_slider_aplicada: float = -1.0
var _distancias_acumuladas_slider: PackedFloat64Array = PackedFloat64Array()

func _tex_de(datos) -> Texture2D:
	if datos == null:
		return null
	return datos["tex"]

func _cachear_texturas_skin():
	var sm = SkinManager.instancia
	if sm == null:
		return
	_skin_personalizada = sm.es_skin_personalizada
	_tex_hitcircle = _tex_de(sm.obtener_textura("hitcircle"))
	_tex_hitcircleoverlay = _tex_de(sm.obtener_textura("hitcircleoverlay"))
	_tex_approachcircle = _tex_de(sm.obtener_textura("approachcircle"))
	_tex_sliderb = _tex_de(sm.obtener_textura("sliderb"))
	_frames_sliderb = sm.frames_sliderb.duplicate()
	_slider_ball_tint = sm.skin_slider_ball_tint
	_tex_sliderscorepoint = _tex_de(sm.obtener_textura("sliderscorepoint"))
	_tex_sliderfollowcircle = _tex_de(sm.obtener_textura("sliderfollowcircle"))
	_tex_reversearrow = _tex_de(sm.obtener_textura("reversearrow"))
	if sm.es_skin_personalizada:
		_overlap_digitos = float(sm.hitcircle_overlap)
		var texto = str(numero_combo)
		var todos_ok = true
		for i in range(texto.length()):
			var dt = sm.obtener_digito(texto[i].to_int())
			if dt == null:
				todos_ok = false
				break
			_digitos_tex.append(dt)
		_digitos_ok = todos_ok and not _digitos_tex.is_empty()

func _ready():
	asegurar_texturas_suaves()
	_cachear_texturas_skin()
	if es_slider and puntos_slider.size() >= 2:
		total_ticks_slider = tiempos_ticks_slider.size()
		_precalcular_distancias_slider()
	if es_slider and puntos_slider.size() >= 2:
		var sm = SkinManager.instancia
		col_slider_borde = Color(1.0, 1.0, 1.0, 1.0)
		col_slider_relleno = Color.WHITE
		if sm != null and sm.es_skin_personalizada:
			col_slider_borde = sm.color_borde_slider
			if sm.tiene_track_override:
				col_slider_relleno = sm.color_track_slider
				
		trazo_slider = _crear_trazo_slider()
		trazo_slider.show_behind_parent = true
		trazo_slider.visible = false
		add_child(trazo_slider)

func _precalcular_distancias_slider():
	_distancias_acumuladas_slider.clear()
	_distancias_acumuladas_slider.append(0.0)
	_largo_slider = 0.0
	for i in range(1, puntos_slider.size()):
		_largo_slider += puntos_slider[i - 1].distance_to(puntos_slider[i])
		_distancias_acumuladas_slider.append(_largo_slider)

func _crear_trazo_slider() -> Sprite2D:
	var puntos_trazo = puntos_slider_visual if puntos_slider_visual.size() >= 2 else puntos_slider
	var limites = Rect2(puntos_trazo[0], Vector2.ZERO)
	for punto in puntos_trazo:
		limites = limites.expand(punto)
	var margen = radio + 2.0
	limites = limites.grow(margen)
	var tamano = Vector2i(
		maxi(1, ceili(limites.size.x)),
		maxi(1, ceili(limites.size.y))
	)

	_viewport_mascara_slider = _crear_viewport_slider(tamano)

	var contenedor_trazo = Node2D.new()
	_viewport_mascara_slider.add_child(contenedor_trazo)
	var ancho_borde = maxf(radio * 0.128, 1.0)
	var linea_exterior = _crear_linea_mascara_slider(
		puntos_trazo, -limites.position, radio, Color(1.0, 0.0, 0.0, 1.0)
	)
	var linea_interior = _crear_linea_mascara_slider(
		puntos_trazo,
		-limites.position,
		maxf(radio - ancho_borde, 0.5),
		Color(0.0, 1.0, 0.0, 1.0)
	)
	contenedor_trazo.add_child(linea_exterior)
	contenedor_trazo.add_child(linea_interior)
	for extremo in [puntos_trazo[0], puntos_trazo[-1]]:
		contenedor_trazo.add_child(
			_crear_circulo_mascara_slider(
				extremo - limites.position, radio, Color(1.0, 0.0, 0.0, 1.0)
			)
		)
		contenedor_trazo.add_child(
			_crear_circulo_mascara_slider(
				extremo - limites.position,
				maxf(radio - ancho_borde, 0.5),
				Color(0.0, 1.0, 0.0, 1.0)
			)
		)

	var sprite = Sprite2D.new()
	sprite.centered = false
	sprite.position = limites.position
	sprite.texture = _viewport_mascara_slider.get_texture()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var material = ShaderMaterial.new()
	material.shader = SHADER_MASCARA_SLIDER
	material.set_shader_parameter("slider_border_color", col_slider_borde)
	material.set_shader_parameter("slider_track_color", col_slider_relleno)
	material.set_shader_parameter("track_alpha", 0.18)
	material.set_shader_parameter("global_alpha", 0.0)
	_material_mascara_slider = material
	sprite.material = material
	return sprite

func _crear_viewport_slider(tamano: Vector2i) -> SubViewport:
	var viewport = SubViewport.new()
	viewport.size = tamano
	viewport.transparent_bg = true
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.disable_3d = true
	add_child(viewport)
	return viewport

func _crear_linea_mascara_slider(
	puntos: PackedVector2Array, desplazamiento: Vector2, radio_linea: float, color_mascara: Color
) -> Line2D:
	var linea = Line2D.new()
	linea.points = puntos
	linea.position = desplazamiento
	linea.width = radio_linea * 2.0
	linea.antialiased = true
	linea.joint_mode = Line2D.LINE_JOINT_ROUND
	linea.begin_cap_mode = Line2D.LINE_CAP_NONE
	linea.end_cap_mode = Line2D.LINE_CAP_NONE
	linea.default_color = color_mascara
	linea.material = _crear_material_mascara_slider()
	return linea

func _crear_circulo_mascara_slider(
	centro: Vector2, radio_circulo: float, color_mascara: Color
) -> Polygon2D:
	var circulo = Polygon2D.new()
	var puntos_circulo = PackedVector2Array()
	const SEGMENTOS_CIRCULO = 64
	for i in range(SEGMENTOS_CIRCULO):
		var angulo = TAU * float(i) / float(SEGMENTOS_CIRCULO)
		puntos_circulo.append(Vector2(cos(angulo), sin(angulo)) * radio_circulo)
	circulo.position = centro
	circulo.polygon = puntos_circulo
	circulo.color = color_mascara
	circulo.antialiased = true
	circulo.material = _crear_material_mascara_slider()
	return circulo

func _crear_material_mascara_slider() -> CanvasItemMaterial:
	var material = CanvasItemMaterial.new()
	material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return material

func dibujar_circulo_suave(centro: Vector2, rad: float, col_in: Color, col_bd: Color):
	var r_tex = rad * (128.0 / 118.0)
	var rect = Rect2(centro - Vector2(r_tex, r_tex), Vector2(r_tex * 2.0, r_tex * 2.0))
	if col_in.a > 0.01:
		draw_texture_rect(_tex_hitcircle if _tex_hitcircle != null else tex_interior, rect, false, col_in)
	if col_bd.a > 0.01:
		draw_texture_rect(_tex_hitcircleoverlay if _tex_hitcircleoverlay != null else tex_borde, rect, false, col_bd)

func dibujar_aro_suave(centro: Vector2, rad: float, col: Color, usar_skin_approach: bool = false):
	var r_tex = rad * (128.0 / 118.0)
	var rect = Rect2(centro - Vector2(r_tex, r_tex), Vector2(r_tex * 2.0, r_tex * 2.0))
	if col.a > 0.01:
		var ac = _tex_approachcircle if usar_skin_approach else null
		draw_texture_rect(ac if ac != null else tex_aro, rect, false, col)

func dibujar_numero_combo(centro: Vector2, r_actual: float, a_final: float):
	var texto = str(numero_combo)
	if _digitos_ok:
		var escala_num = (r_actual / 59.0) * 0.9
		var overlap = _overlap_digitos * escala_num
		var ancho_total = 0.0
		var anchos = []
		var altos = []
		for dt in _digitos_tex:
			var tex: Texture2D = dt["tex"]
			var m_hd = 0.5 if dt["hd"] else 1.0
			var w = tex.get_size().x * m_hd * escala_num
			var h = tex.get_size().y * m_hd * escala_num
			anchos.append(w)
			altos.append(h)
			ancho_total += w
		ancho_total -= overlap * max(0, _digitos_tex.size() - 1)
		var x_cur = centro.x - ancho_total * 0.5
		for i in range(_digitos_tex.size()):
			var tex: Texture2D = _digitos_tex[i]["tex"]
			var w = anchos[i]
			var h = altos[i]
			var rect = Rect2(Vector2(x_cur, centro.y - h * 0.5), Vector2(w, h))
			draw_texture_rect(tex, rect, false, Color(1, 1, 1, a_final))
			x_cur += w - overlap
		return
			
	var fuente = ThemeDB.fallback_font
	var tam_texto = int(r_actual * 0.85)
	var ancho_texto = fuente.get_string_size(texto, HORIZONTAL_ALIGNMENT_CENTER, -1, tam_texto).x
	draw_string(fuente, centro + Vector2(-ancho_texto / 2.0, tam_texto * 0.35), texto, HORIZONTAL_ALIGNMENT_CENTER, -1, tam_texto, Color(1, 1, 1, a_final))

# --- PEGA LA PARTE 2 DE nota.gd DEBAJO DE ESTA LÍNEA ---
func _draw():
	if es_spinner:
		if tiempo_actual < tiempo_objetivo - 0.15:
			return
		var prog_sp = clamp((tiempo_actual - tiempo_objetivo) / max(duracion_spinner, 0.05), 0.0, 1.0)
		var radio_max = radio * 4.2
		dibujar_aro_suave(Vector2.ZERO, radio_max, Color(1, 1, 1, 0.35))
		dibujar_aro_suave(Vector2.ZERO, lerp(radio_max, radio * 0.5, prog_sp), Color(0.3, 0.9, 1.0, 0.9))
		var rotaciones_requeridas = maxf(rotaciones_spinner_requeridas, 0.001)
		var color_progreso = Color(0.35, 1.0, 0.55, 0.9) if spinner_completado else Color(1.0, 0.85, 0.2, 0.85)
		dibujar_aro_suave(Vector2.ZERO, radio_max * clamp(progreso_spinner / rotaciones_requeridas, 0.0, 1.0), color_progreso)
		var r_sp = radio * 0.45 * (128.0 / 118.0)
		var rect_sp = Rect2(-Vector2(r_sp, r_sp), Vector2(r_sp * 2.0, r_sp * 2.0))
		draw_texture_rect(tex_interior, rect_sp, false, Color(1, 1, 1, 0.8))
		draw_texture_rect(tex_borde, rect_sp, false, Color(1, 1, 1, 0.9))
		var fuente_spinner = ThemeDB.fallback_font
		var texto_estado = "¡COMPLETADO!" if spinner_completado else "GIRA"
		var color_estado = Color(0.45, 1.0, 0.62) if spinner_completado else Color.WHITE
		var ancho_estado = fuente_spinner.get_string_size(texto_estado, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		draw_string(fuente_spinner, Vector2(-ancho_estado * 0.5, radio_max + 24), texto_estado, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color_estado)
		var texto_rpm = "%d RPM" % int(round(velocidad_spinner_rpm))
		var ancho_rpm = fuente_spinner.get_string_size(texto_rpm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		draw_string(fuente_spinner, Vector2(-ancho_rpm * 0.5, radio_max + 45), texto_rpm, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.78, 0.88, 1.0))
		var texto_bonus = _texto_indicador_bono_spinner()
		if not texto_bonus.is_empty():
			var ancho_bonus = fuente_spinner.get_string_size(texto_bonus, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			draw_string(
				fuente_spinner,
				Vector2(-ancho_bonus * 0.5, radio_max + 72),
				texto_bonus,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				20,
				Color(1.0, 0.82, 0.28)
			)
		return

	if es_slider and puntos_slider.size() >= 2:
		var prog_total = 0.0
		if tiempo_actual > tiempo_objetivo and duracion_slider > 0.0:
			prog_total = clamp((tiempo_actual - tiempo_objetivo) / duracion_slider, 0.0, 1.0)
			
		# duracion_slider ya incluye las repeticiones, asi que prog_total recorre
		# el slider entero de 0 a 1. Multiplicar otra vez por repeticiones hacia
		# que el slider terminara antes de tiempo y la cola puntuara mal.
		var ciclo = prog_total * float(repeticiones)
		var tramo = mini(int(floor(ciclo)), repeticiones - 1)
		var alpha_tick := _calcular_opacidad_trazo(tiempo_actual)
		for progreso_tick in tiempos_ticks_slider:
			if int(floor(progreso_tick * repeticiones)) != tramo or progreso_tick < prog_total:
				continue
			var posicion_tick := obtener_posicion_slider_progreso(progreso_tick)
			var radio_tick := radio * 0.16
			if _tex_sliderscorepoint != null:
				draw_texture_rect(
					_tex_sliderscorepoint,
					Rect2(posicion_tick - Vector2.ONE * radio_tick, Vector2.ONE * radio_tick * 2.0),
					false, Color(1.0, 1.0, 1.0, alpha_tick)
				)
			else:
				draw_circle(posicion_tick, radio_tick, Color(1.0, 1.0, 1.0, alpha_tick))

		if tramo < repeticiones - 1:
			var n = puntos_slider.size()
			if tramo % 2 == 0:
				dibujar_flecha_retorno(puntos_slider[n - 1], (puntos_slider[n - 2] - puntos_slider[n - 1]).normalized())
			else:
				dibujar_flecha_retorno(puntos_slider[0], (puntos_slider[1] - puntos_slider[0]).normalized())
				
		if tiempo_actual >= tiempo_objetivo and duracion_slider > 0.0:
			var pos_bola = obtener_posicion_slider_progreso(prog_total)
			var alpha_slider := alpha_entrada
			if _tex_sliderb != null:
				var tex_bola := _tex_sliderb
				if _frames_sliderb.size() > 1:
					var intervalo := maxf(1.0 / 60.0, 0.15 / maxf(velocidad_slider_osu, 0.0001) / 60.0)
					var indice := int(floor((tiempo_actual - tiempo_objetivo) / intervalo)) % _frames_sliderb.size()
					tex_bola = _frames_sliderb[indice]
				var r_b = radio * (128.0 / 118.0) * 0.92
				var color_bola := color_combo if _slider_ball_tint else Color.WHITE
				color_bola.a = alpha_slider
				draw_texture_rect(tex_bola, Rect2(pos_bola - Vector2(r_b, r_b), Vector2(r_b * 2.0, r_b * 2.0)), false, color_bola)
			else:
				dibujar_circulo_suave(
					pos_bola,
					radio * 0.92,
					Color(1, 1, 1, 0.35 * alpha_slider),
					Color(1, 1, 1, 0.95 * alpha_slider)
				)
			if siguiendo_slider:
				if _tex_sliderfollowcircle != null:
					var r_fc = radio * 2.0
					draw_texture_rect(
						_tex_sliderfollowcircle,
						Rect2(pos_bola - Vector2(r_fc, r_fc), Vector2(r_fc * 2.0, r_fc * 2.0)),
						false,
						Color(1, 1, 1, 0.9 * alpha_slider)
					)
				else:
					dibujar_aro_suave(
						pos_bola, radio * 1.85, Color(1.0, 0.9, 0.4, 0.75 * alpha_slider)
					)

	var a_final = alpha_entrada * alpha_cabeza * opacidad_hidden
	if a_final > 0.01:
		var centro = Vector2(0.0, offset_y_cabeza)
		var r_actual = radio * escala_cabeza
		var alpha_hc = 1.0 if _tex_hitcircle != null else 0.92
		dibujar_circulo_suave(
			centro,
			r_actual,
			Color(color_combo.r, color_combo.g, color_combo.b, alpha_hc * a_final),
			Color(1.0, 1.0, 1.0, a_final)
		)
		
		dibujar_numero_combo(centro, r_actual, a_final)
		
		if not cabeza_resuelta and not mod_hidden:
			var progreso = clamp(1.0 - ((tiempo_objetivo - tiempo_actual) / tiempo_aparicion), 0.0, 1.2)
			var radio_aro = lerp(radio * 3.0, radio, min(progreso, 1.0))
			dibujar_aro_suave(centro, radio_aro, Color(color_combo.r, color_combo.g, color_combo.b, 0.92 * a_final) if _skin_personalizada else Color(1.0, 0.88, 0.35, 0.92 * a_final), true)

func animar_cabeza_acierto():
	var tw = create_tween().set_parallel(true)
	tw.tween_property(self, "escala_cabeza", 1.45, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "alpha_cabeza", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if not es_slider:
		finalizado = true
		tw.chain().tween_callback(queue_free)

func animar_cabeza_fallo():
	var tw = create_tween().set_parallel(true)
	tw.tween_property(self, "alpha_cabeza", 0.0, 0.16)
	tw.tween_property(self, "offset_y_cabeza", 14.0, 0.16)
	if not es_slider:
		finalizado = true
		tw.chain().tween_callback(queue_free)

func desvanecer_y_borrar():
	finalizado = true
	var tw = create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.16)
	tw.tween_callback(queue_free)

func dibujar_flecha_retorno(centro: Vector2, dir: Vector2):
	if _tex_reversearrow != null:
		var tam_ra = radio * 1.15
		draw_set_transform(centro, dir.angle(), Vector2.ONE)
		draw_texture_rect(
			_tex_reversearrow,
			Rect2(-tam_ra * 0.5, -tam_ra * 0.5, tam_ra, tam_ra),
			false,
			Color(1, 1, 1, _calcular_alpha_entrada(tiempo_actual, false))
		)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var perp = Vector2(-dir.y, dir.x)
	var tam = radio * 0.45
	var punta = centro + dir * (tam * 0.6)
	var ala1 = centro - dir * (tam * 0.5) + perp * tam
	var ala2 = centro - dir * (tam * 0.5) - perp * tam
	draw_polyline(PackedVector2Array([ala1, punta, ala2]), Color(1, 1, 1, _calcular_alpha_entrada(tiempo_actual, false)), 3.5, true)

func obtener_posicion_en_slider(t: float) -> Vector2:
	if puntos_slider.size() < 2:
		return Vector2.ZERO
	if _distancias_acumuladas_slider.size() != puntos_slider.size():
		_precalcular_distancias_slider()
	var objetivo = _largo_slider * clamp(t, 0.0, 1.0)
	var inferior = 1
	var superior = puntos_slider.size() - 1
	while inferior < superior:
		var medio = (inferior + superior) / 2
		if _distancias_acumuladas_slider[medio] < objetivo:
			inferior = medio + 1
		else:
			superior = medio
	var distancia_segmento = _distancias_acumuladas_slider[inferior] - _distancias_acumuladas_slider[inferior - 1]
	var progreso_segmento = (
		objetivo - _distancias_acumuladas_slider[inferior - 1]
	) / maxf(distancia_segmento, 0.001)
	return puntos_slider[inferior - 1].lerp(puntos_slider[inferior], progreso_segmento)

func obtener_posicion_slider_progreso(progreso: float) -> Vector2:
	var repeticiones_validas = maxi(repeticiones, 1)
	var ciclo = clampf(progreso, 0.0, 1.0) * float(repeticiones_validas)
	var tramo = mini(int(floor(ciclo)), repeticiones_validas - 1)
	var t_local = ciclo - float(tramo)
	if tramo % 2 == 1:
		t_local = 1.0 - t_local
	return obtener_posicion_en_slider(t_local)

func esta_presionando() -> bool:
	if mod_relax:
		return true
	if dedo_activo != -1:
		return true
	var e = EntradaMgr.instancia
	if e != null and e.reproduciendo_replay:
		return e.presionando(jugador)
	var sm = SkinManager.instancia
	var tecla_1 = sm.tecla_juego_1 if sm != null else KEY_Z
	var tecla_2 = sm.tecla_juego_2 if sm != null else KEY_X
	if e == null:
		return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(tecla_1) or Input.is_key_pressed(tecla_2)
	return e.presionando(jugador) or (
		jugador == 0 and (
			Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
			or Input.is_key_pressed(tecla_1)
			or Input.is_key_pressed(tecla_2)
		)
	)

func obtener_puntero_global() -> Vector2:
	var e = EntradaMgr.instancia
	if e != null and e.usar_dedo_primario_como_cursor:
		var posicion_cursor = e.posicion_dedo_cursor()
		if posicion_cursor.x > -90000.0:
			return _posicion_evento_en_canvas(posicion_cursor)
	if dedo_activo != -1:
		return pos_dedo
	if e == null:
		return get_global_mouse_position()
	return _posicion_evento_en_canvas(e.posicion(jugador))

func _posicion_evento_en_canvas(posicion_evento: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * posicion_evento

func actualizar(t_musica: float):
	var tiempo_anterior := tiempo_actual
	var dt = max(0.0, t_musica - tiempo_anterior)
	tiempo_actual = t_musica
	opacidad_hidden = _calcular_opacidad_hidden(tiempo_actual)
	alpha_entrada = _calcular_alpha_entrada(tiempo_actual, mod_hidden)
	if trazo_slider != null:
		var opacidad_slider := _calcular_opacidad_trazo(tiempo_actual)
		var mostrar_trazo = opacidad_slider > 0.01
		if trazo_slider.visible != mostrar_trazo:
			trazo_slider.visible = mostrar_trazo
		if not is_equal_approx(_opacidad_slider_aplicada, opacidad_slider):
			_material_mascara_slider.set_shader_parameter("global_alpha", opacidad_slider)
			_opacidad_slider_aplicada = opacidad_slider
	queue_redraw()
	
	if finalizado:
		return
	
	if es_spinner:
		if tiempo_actual >= tiempo_objetivo and not spinner_activado:
			spinner_activado = true
			spinner_iniciado.emit(self)
		if mod_spinner_automatico:
			var transcurrido := maxf(0.0, minf(tiempo_actual, tiempo_objetivo + duracion_spinner) - maxf(tiempo_anterior, tiempo_objetivo))
			if transcurrido > 0.0:
				velocidad_spinner_rpm = 286.48
				_sumar_giros_spinner(transcurrido / maxf(velocidad_mapa, 0.01) * 286.48 / 60.0)
			if tiempo_actual >= tiempo_objetivo + duracion_spinner and not spinner_completado:
				spinner_completado = true
				spinner_limpiado.emit()
		if tiempo_actual >= tiempo_objetivo and tiempo_actual <= tiempo_objetivo + duracion_spinner:
			if not mod_spinner_automatico and esta_presionando():
				var vec = obtener_puntero_global() - global_position
				_registrar_angulo_spinner(vec.angle(), dt / maxf(velocidad_mapa, 0.01))
			elif not mod_spinner_automatico:
				tiene_angulo_previo = false
				velocidad_spinner_rpm = lerpf(velocidad_spinner_rpm, 0.0, clampf(dt * 10.0, 0.0, 1.0))
		elif tiempo_actual > tiempo_objetivo + duracion_spinner:
			if spinner_completado or rotaciones_spinner_requeridas <= 0.0 or progreso_spinner >= rotaciones_spinner_requeridas:
				emit_signal("nota_resuelta", 300, "300", global_position, combo_antes_spinner, false)
			elif progreso_spinner >= maxf(0.0, rotaciones_spinner_requeridas - 1.0):
				emit_signal("nota_resuelta", 100, "100", global_position, combo_antes_spinner, false)
			elif progreso_spinner >= rotaciones_spinner_requeridas * 0.25:
				emit_signal("nota_resuelta", 50, "50", global_position, combo_antes_spinner, false)
			else:
				emit_signal("nota_resuelta", 0, "MISS", global_position, combo_antes_spinner, false)
			desvanecer_y_borrar()
		return

	if (
		not cabeza_resuelta
		and tiempo_actual > tiempo_objetivo
		and not error_en_ventana(tiempo_actual - tiempo_objetivo, ventana_50())
	):
		cabeza_resuelta = true
		cabeza_acertada = false
		if not es_slider:
			emit_signal("nota_resuelta", 0, "MISS", global_position, -1, false)
		else:
			slider_combo_break.emit(true, false)
		animar_cabeza_fallo()
		return

	if es_slider:
		var fin_slider = tiempo_objetivo + duracion_slider
		if tiempo_actual >= tiempo_objetivo and tiempo_actual <= fin_slider:
			# duracion_slider ya incluye las repeticiones: prog_total va de 0 a 1
			# sobre el recorrido completo (ida y vuelta incluidos).
			var prog_total = clamp((tiempo_actual - tiempo_objetivo) / max(duracion_slider, 0.05), 0.0, 1.0)
			var ciclo = prog_total * float(repeticiones)
			var tramo = mini(int(floor(ciclo)), repeticiones - 1)
			var t_local = ciclo - float(tramo)
			if tramo % 2 == 1:
				t_local = 1.0 - t_local
				
			var pos_bola_global = global_position + obtener_posicion_en_slider(t_local)
			var puntero_global = obtener_puntero_global()
			var presionando = esta_presionando()
			var cerca_bola = puntero_global.distance_to(pos_bola_global) <= radio * 2.2
			
			if presionando and cerca_bola:
				siguiendo_slider = true
				tiempo_seguido += dt
			else:
				siguiendo_slider = false
			
			while ticks_esperados < tiempos_ticks_slider.size() and prog_total >= tiempos_ticks_slider[ticks_esperados]:
				var progreso_tick = tiempos_ticks_slider[ticks_esperados]
				var pos_tick = global_position + obtener_posicion_slider_progreso(progreso_tick)
				if presionando and puntero_global.distance_to(pos_tick) <= radio * 2.2:
					ticks_otorgados += 1
					ticks_tocados += 1
					slider_tick.emit(pos_tick, self, false, false)
					slider_bonus.emit(10)
				else:
					slider_combo_break.emit(false, false)
				ticks_esperados += 1

			while repeticiones_esperadas < maxi(repeticiones - 1, 0):
				var progreso_repeticion = float(repeticiones_esperadas + 1) / float(repeticiones)
				if prog_total < progreso_repeticion:
					break
				var pos_repeticion = global_position + obtener_posicion_slider_progreso(progreso_repeticion)
				if presionando and puntero_global.distance_to(pos_repeticion) <= radio * 2.2:
					repeticiones_tocadas += 1
					slider_tick.emit(pos_repeticion, self, false, true)
					slider_bonus.emit(30)
				else:
					slider_combo_break.emit(false, false)
				repeticiones_esperadas += 1

			var pos_cola = global_position + obtener_posicion_slider_progreso(1.0)
			if tiempo_actual >= fin_slider - 0.05 and presionando and puntero_global.distance_to(pos_cola) <= radio * 2.2:
				cola_tocada = true
		elif tiempo_actual > fin_slider and tiempo_actual <= fin_slider + MARGEN_COLA:
			var pos_cola = global_position + obtener_posicion_slider_progreso(1.0)
			if esta_presionando() and obtener_puntero_global().distance_to(pos_cola) <= radio * 2.2:
				cola_tocada = true
			if cola_tocada and not cola_bonificada:
				cola_bonificada = true
				slider_tick.emit(pos_cola, self, false, true)
				slider_bonus.emit(30)
		elif tiempo_actual > fin_slider + MARGEN_COLA:
			var pos_final = global_position + obtener_posicion_slider_progreso(1.0)
			var total_partes = 2 + total_ticks_slider + maxi(repeticiones - 1, 0)
			var partes_tocadas = int(cabeza_acertada) + ticks_tocados + repeticiones_tocadas + int(cola_tocada)
			var ratio = clampf(float(partes_tocadas) / float(total_partes), 0.0, 1.0)
			var valor_cola = 0
			var texto_cola = "MISS"
			if is_equal_approx(ratio, 1.0):
				valor_cola = 300
				texto_cola = "300"
			elif ratio >= 0.5:
				valor_cola = 100
				texto_cola = "100"
			elif ratio > 0.0:
				valor_cola = 50
				texto_cola = "50"
			if cola_tocada and not cola_bonificada:
				cola_bonificada = true
				slider_tick.emit(pos_final, self, false, true)
				slider_bonus.emit(30)
			elif not cola_tocada:
				slider_combo_break.emit(false, true)
			emit_signal("nota_resuelta", valor_cola, texto_cola, pos_final, combo_antes_slider, true)
			desvanecer_y_borrar()

func _calcular_opacidad_hidden(tiempo: float) -> float:
	if not mod_hidden:
		return 1.0
	var preempt := maxf(tiempo_aparicion, 0.01)
	var inicio_fade := tiempo_objetivo - preempt + preempt * 0.4
	return clampf(1.0 - (tiempo - inicio_fade) / (preempt * 0.3), 0.0, 1.0)

func _calcular_alpha_entrada(tiempo: float, hidden: bool) -> float:
	var preempt := maxf(tiempo_aparicion, 0.01)
	var duracion := preempt * (0.4 if hidden else 2.0 / 3.0)
	return clampf((tiempo - (tiempo_objetivo - preempt)) / duracion, 0.0, 1.0)

func _calcular_opacidad_trazo(tiempo: float) -> float:
	var entrada := _calcular_alpha_entrada(tiempo, false)
	if not mod_hidden:
		return entrada
	var preempt := maxf(tiempo_aparicion, 0.01)
	var inicio_fade := tiempo_objetivo - preempt / 3.0
	var fin := tiempo_objetivo + maxf(duracion_slider, 0.0)
	var restante := clampf((fin - tiempo) / maxf(fin - inicio_fade, 0.01), 0.0, 1.0)
	return entrada * restante * restante

func _bloqueada_por_nota_anterior(tiempo: float) -> bool:
	var contenedor := get_parent()
	if contenedor == null:
		return false
	for otra in contenedor.get_children():
		if otra == self or otra.get_script() != get_script():
			continue
		if otra.jugador != jugador or otra.es_spinner or otra.cabeza_resuelta or otra.finalizado:
			continue
		if otra.tiempo_objetivo > tiempo_objetivo:
			continue
		if otra.tiempo_objetivo == tiempo_objetivo and otra.get_index() > get_index():
			continue
		var error_anterior: float = tiempo - otra.tiempo_objetivo
		if error_anterior <= 0.0 or error_en_ventana(error_anterior, otra.ventana_50()):
			return true
	return false

func _input(event):
	if event is InputEventMouseMotion:
		return
	if registrar_entrada_replay.is_valid():
		registrar_entrada_replay.call(event)
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenDrag:
		if event.index == dedo_activo:
			pos_dedo = _posicion_evento_en_canvas(event.position)
		return
	var e = EntradaMgr.instancia
	if e == null:
		return
	if e.reproduciendo_replay and not event.has_meta(EntradaMgr.META_EVENTO_REPLAY):
		return
	if event.has_meta(META_EVENTO_GOLPE_CONSUMIDO):
		return
	e.registrar_evento_visual(event)
	if e.bloqueada:
		return
	if mod_relax:
		return

	var posicion_pantalla_toque := Vector2.ZERO
	var indice_dedo_toque := -1
	var touch_secundario_como_click := false
	if event is InputEventScreenTouch:
		posicion_pantalla_toque = event.position
		indice_dedo_toque = event.index
		if event.pressed:
			if not e.puntero_activo(event.index):
				return
			touch_secundario_como_click = (
				e.usar_dedo_primario_como_cursor
				and not e.es_dedo_cursor(event.index)
			)
			if touch_secundario_como_click:
				if e.indice_dedo_cursor() == -1:
					return
				posicion_pantalla_toque = e.posicion_dedo_cursor()
	elif event is InputEventMouseButton:
		posicion_pantalla_toque = e.posicion(jugador) if e.cursor_automatico_activo else event.position
	
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		var presionado = event.pressed
		var idx = event.index if event is InputEventScreenTouch else -1
		var indice_dedo_activo: int = (
			e.indice_dedo_cursor()
			if touch_secundario_como_click
			else idx
		)
		if not presionado:
			if idx == dedo_activo:
				dedo_activo = -1
			return
		if dedo_activo != -1:
			return
		# El raton no tiene indice de puntero (-1) y puede no estar registrado
		# todavia en EntradaJuego segun el orden de _input; no lo filtramos aqui.
		if idx != -1:
			if e.puntero_activo(idx):
				if e.jugador_de_puntero(idx) != jugador:
					return
			elif e.jugador_de_punto(posicion_pantalla_toque) != jugador:
				return
		var pos_ev = _posicion_evento_en_canvas(posicion_pantalla_toque)
		if es_spinner and tiempo_actual >= tiempo_objetivo:
			dedo_activo = indice_dedo_activo
			pos_dedo = pos_ev
		elif es_slider and cabeza_resuelta and pos_ev.distance_to(global_position) <= radio * 2.5:
			dedo_activo = indice_dedo_activo
			pos_dedo = pos_ev
	if cabeza_resuelta or es_spinner:
		return
	
	var toco = false
	var pos_toque = Vector2.ZERO
	var indice_dedo = -1
	
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if e.jugador_de_punto(event.position) != jugador:
			return
		toco = true
		pos_toque = _posicion_evento_en_canvas(posicion_pantalla_toque)
		indice_dedo = -1
	elif event is InputEventScreenTouch and event.pressed:
		if e.jugador_de_puntero(event.index) != jugador:
			return
		toco = true
		pos_toque = _posicion_evento_en_canvas(posicion_pantalla_toque)
		indice_dedo = (
			e.indice_dedo_cursor()
			if touch_secundario_como_click
			else event.index
		)
	elif event is InputEventKey and event.pressed and not event.echo:
		var jugador_tecla := e.jugador_de_evento_tecla(event)
		if jugador_tecla == jugador:
			toco = true
			pos_toque = _posicion_evento_en_canvas(e.posicion(jugador))
			
	if toco and pos_toque.distance_to(global_position) <= radio:
		# osu!stable redondea el error al milisegundo y trunca las ventanas por OD.
		var tiempo_entrada := _tiempo_para_juicio_entrada()
		var desfase = tiempo_entrada - tiempo_objetivo
		if not error_en_ventana(desfase, ventana_50()):
			return
		if _bloqueada_por_nota_anterior(tiempo_entrada):
			return
		event.set_meta(META_EVENTO_GOLPE_CONSUMIDO, true)
		get_viewport().set_input_as_handled()
		_resolver_golpe(desfase, pos_toque, indice_dedo)

func intentar_golpe_relax(tiempo: float) -> void:
	if not mod_relax or cabeza_resuelta or es_spinner or finalizado:
		return
	var desfase := tiempo - tiempo_objetivo
	var pos_toque := obtener_puntero_global()
	if desfase < -0.012 or not error_en_ventana(desfase, ventana_50()):
		return
	if pos_toque.distance_to(global_position) > radio or _bloqueada_por_nota_anterior(tiempo):
		return
	_resolver_golpe(desfase, pos_toque, -1)

func _resolver_golpe(desfase: float, pos_toque: Vector2, indice_dedo: int) -> void:
	var diferencia_ms := roundi(absf(desfase) * 1000.0)
	cabeza_resuelta = true
	cabeza_acertada = true
	desfase_golpe.emit(desfase * 1000.0)
	if indice_dedo != -1:
		dedo_activo = indice_dedo
		pos_dedo = pos_toque
	if es_slider:
		siguiendo_slider = true
		combo_antes_slider = -1
		slider_tick.emit(global_position, self, true, false)
	else:
		if diferencia_ms < roundi(ventana_300() * 1000.0):
			emit_signal("nota_resuelta", 300, "300", global_position, -1, false)
		elif diferencia_ms < roundi(ventana_100() * 1000.0):
			emit_signal("nota_resuelta", 100, "100", global_position, -1, false)
		else:
			emit_signal("nota_resuelta", 50, "50", global_position, -1, false)
	animar_cabeza_acierto()

func _registrar_angulo_spinner(angulo: float, delta_tiempo: float) -> void:
	if tiene_angulo_previo:
		var diferencia = absf(wrapf(angulo - angulo_anterior, -PI, PI))
		var dt_seguro = maxf(delta_tiempo, 0.0001)
		var giro_maximo = TAU * VELOCIDAD_MAX_SPINNER_RPM / 60.0 * dt_seguro
		var giro_aceptado = minf(diferencia, giro_maximo)
		var velocidad_actual_rpm = giro_aceptado / dt_seguro * 60.0 / TAU
		velocidad_spinner_rpm = lerpf(velocidad_spinner_rpm, velocidad_actual_rpm, clampf(dt_seguro * 12.0, 0.0, 1.0))
		_sumar_giros_spinner(giro_aceptado / TAU)
	angulo_anterior = angulo
	tiene_angulo_previo = true

func _sumar_giros_spinner(giros: float) -> void:
	progreso_spinner += giros
	var giros_completos := int(floor(progreso_spinner + 0.000001))
	while giros_spinner_bonificados < giros_completos:
		giros_spinner_bonificados += 1
		var giros_para_bono := int(ceil(rotaciones_spinner_requeridas)) + 2
		var bono := 1000 if giros_spinner_bonificados >= giros_para_bono else 100
		if bono >= 1000:
			puntuacion_bonus_extra_spinner += bono
		spinner_bonus.emit(bono)
	if not spinner_completado and (rotaciones_spinner_requeridas <= 0.0 or progreso_spinner >= rotaciones_spinner_requeridas):
		spinner_completado = true
		spinner_limpiado.emit()

func _texto_indicador_bono_spinner() -> String:
	return "+%d" % puntuacion_bonus_extra_spinner if puntuacion_bonus_extra_spinner > 0 else ""
