extends Node2D

const EntradaMgr = preload("res://entrada_juego.gd")

signal nota_resuelta(puntos: int, texto: String, pos: Vector2)
signal slider_tick(pos: Vector2)

static var tex_interior: ImageTexture
static var tex_borde: ImageTexture
static var tex_aro: ImageTexture

var tiempo_objetivo: float = 2.0
var tiempo_aparicion: float = 1.0
var radio: float = 36.0
var numero_combo: int = 1
var color_combo: Color = Color(0.2, 0.6, 1.0)

var es_slider: bool = false
var puntos_slider: PackedVector2Array = PackedVector2Array()
var duracion_slider: float = 0.0
var repeticiones: int = 1
var tiempos_ticks_slider: PackedFloat32Array = PackedFloat32Array()

var es_spinner: bool = false
var duracion_spinner: float = 1.0
var progreso_spinner: float = 0.0
var angulo_anterior: float = 0.0
var tiene_angulo_previo: bool = false

var tiempo_actual: float = 0.0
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

## Ventanas de juicio de osu!stable (osu!standard, OD 5).
const VENTANA_300: float = 0.080
const VENTANA_100: float = 0.140
const VENTANA_50: float = 0.200
## Tolerancia extra solo para el lado tardio: en osu!stable puedes pulsar
## hasta 50 ms despues de la ventana de 50 y aun cuenta como 50.
const GRACIA_TARDIA: float = 0.050
## Tiempo que el slider sigue vivo tras su final para poder cerrar la cola.
const MARGEN_COLA: float = 0.10

var dedo_activo: int = -1
var pos_dedo: Vector2 = Vector2.ZERO
var jugador: int = 0

var alpha_entrada: float = 0.0
var alpha_cabeza: float = 1.0
var escala_cabeza: float = 1.0
var offset_y_cabeza: float = 0.0
var grupo_slider: CanvasGroup
var cuerpo_slider: Node2D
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
var _tex_sliderfollowcircle: Texture2D
var _tex_reversearrow: Texture2D
var _digitos_tex: Array = []
var _digitos_ok: bool = false
var _overlap_digitos: float = 0.0
var _skin_personalizada: bool = false
var _largo_slider: float = 0.0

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
		for i in range(1, puntos_slider.size()):
			_largo_slider += puntos_slider[i - 1].distance_to(puntos_slider[i])
	if es_slider and puntos_slider.size() >= 2:
		var sm = SkinManager.instancia
		col_slider_borde = Color(1.0, 1.0, 1.0, 1.0)
		col_slider_relleno = Color(color_combo.r * 0.36, color_combo.g * 0.36, color_combo.b * 0.36, 1.0)
		if sm != null and sm.es_skin_personalizada:
			col_slider_borde = Color(sm.color_borde_slider.r, sm.color_borde_slider.g, sm.color_borde_slider.b, 1.0)
			if sm.tiene_track_override:
				col_slider_relleno = Color(sm.color_track_slider.r, sm.color_track_slider.g, sm.color_track_slider.b, 1.0)
				
		grupo_slider = CanvasGroup.new()
		grupo_slider.fit_margin = radio + 14.0
		grupo_slider.clear_margin = radio + 14.0
		grupo_slider.show_behind_parent = true
		grupo_slider.self_modulate = Color(1.0, 1.0, 1.0, 0.0)
		add_child(grupo_slider)
		
		cuerpo_slider = Node2D.new()
		cuerpo_slider.draw.connect(_on_dibujar_cuerpo_slider)
		grupo_slider.add_child(cuerpo_slider)
		_dibujar_cuerpo_una_vez()

func _dibujar_trazo_slider(rad: float, col: Color):
	for i in range(puntos_slider.size()):
		cuerpo_slider.draw_circle(puntos_slider[i], rad, col)
		if i > 0:
			var p0 = puntos_slider[i - 1]
			var p1 = puntos_slider[i]
			var diff = p1 - p0
			var len_seg = diff.length()
			if len_seg > 0.001:
				var n = Vector2(-diff.y, diff.x) / len_seg * rad
				cuerpo_slider.draw_colored_polygon(PackedVector2Array([p0 + n, p1 + n, p1 - n, p0 - n]), col)

func _on_dibujar_cuerpo_slider():
	if puntos_slider.size() < 2:
		return
	_dibujar_trazo_slider(radio, col_slider_borde)
	_dibujar_trazo_slider(radio * 0.86, col_slider_relleno.darkened(0.22))
	_dibujar_trazo_slider(radio * 0.56, col_slider_relleno.lightened(0.10))

func _dibujar_cuerpo_una_vez():
	if cuerpo_slider == null:
		return
	cuerpo_slider.queue_redraw()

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
		dibujar_aro_suave(Vector2.ZERO, radio_max * clamp(progreso_spinner, 0.0, 1.0), Color(1.0, 0.85, 0.2, 0.85))
		var r_sp = radio * 0.45 * (128.0 / 118.0)
		var rect_sp = Rect2(-Vector2(r_sp, r_sp), Vector2(r_sp * 2.0, r_sp * 2.0))
		draw_texture_rect(tex_interior, rect_sp, false, Color(1, 1, 1, 0.8))
		draw_texture_rect(tex_borde, rect_sp, false, Color(1, 1, 1, 0.9))
		draw_string(ThemeDB.fallback_font, Vector2(-24, radio_max + 24), "GIRA!", HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color.WHITE)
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
			
		if tramo < repeticiones - 1:
			var n = puntos_slider.size()
			if tramo % 2 == 0:
				dibujar_flecha_retorno(puntos_slider[n - 1], (puntos_slider[n - 2] - puntos_slider[n - 1]).normalized())
			else:
				dibujar_flecha_retorno(puntos_slider[0], (puntos_slider[1] - puntos_slider[0]).normalized())
				
		if tiempo_actual >= tiempo_objetivo and duracion_slider > 0.0:
			var pos_bola = obtener_posicion_slider_progreso(prog_total)
			if _tex_sliderb != null:
				var r_b = radio * (128.0 / 118.0) * 0.92
				draw_texture_rect(_tex_sliderb, Rect2(pos_bola - Vector2(r_b, r_b), Vector2(r_b * 2.0, r_b * 2.0)), false, Color(1, 1, 1, alpha_entrada))
			else:
				dibujar_circulo_suave(pos_bola, radio * 0.92, Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.95))
			if siguiendo_slider:
				if _tex_sliderfollowcircle != null:
					var r_fc = radio * 2.0
					draw_texture_rect(_tex_sliderfollowcircle, Rect2(pos_bola - Vector2(r_fc, r_fc), Vector2(r_fc * 2.0, r_fc * 2.0)), false, Color(1, 1, 1, 0.9))
				else:
					dibujar_aro_suave(pos_bola, radio * 1.85, Color(1.0, 0.9, 0.4, 0.75))

	var a_final = alpha_entrada * alpha_cabeza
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
		
		if not cabeza_resuelta:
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
		draw_texture_rect(_tex_reversearrow, Rect2(-tam_ra * 0.5, -tam_ra * 0.5, tam_ra, tam_ra), false, Color(1, 1, 1, alpha_entrada))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var perp = Vector2(-dir.y, dir.x)
	var tam = radio * 0.45
	var punta = centro + dir * (tam * 0.6)
	var ala1 = centro - dir * (tam * 0.5) + perp * tam
	var ala2 = centro - dir * (tam * 0.5) - perp * tam
	draw_polyline(PackedVector2Array([ala1, punta, ala2]), Color(1, 1, 1, alpha_entrada), 3.5, true)

func obtener_posicion_en_slider(t: float) -> Vector2:
	if puntos_slider.size() < 2:
		return Vector2.ZERO
	var objetivo = _largo_slider * clamp(t, 0.0, 1.0)
	var acumulado = 0.0
	for i in range(1, puntos_slider.size()):
		var seg = puntos_slider[i - 1].distance_to(puntos_slider[i])
		if acumulado + seg >= objetivo:
			var f = (objetivo - acumulado) / max(seg, 0.001)
			return puntos_slider[i - 1].lerp(puntos_slider[i], f)
		acumulado += seg
	return puntos_slider[puntos_slider.size() - 1]

func obtener_posicion_slider_progreso(progreso: float) -> Vector2:
	var repeticiones_validas = maxi(repeticiones, 1)
	var ciclo = clampf(progreso, 0.0, 1.0) * float(repeticiones_validas)
	var tramo = mini(int(floor(ciclo)), repeticiones_validas - 1)
	var t_local = ciclo - float(tramo)
	if tramo % 2 == 1:
		t_local = 1.0 - t_local
	return obtener_posicion_en_slider(t_local)

func esta_presionando() -> bool:
	if dedo_activo != -1:
		return true
	var sm = SkinManager.instancia
	var tecla_1 = sm.tecla_juego_1 if sm != null else KEY_Z
	var tecla_2 = sm.tecla_juego_2 if sm != null else KEY_X
	var e = EntradaMgr.instancia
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
	if dedo_activo != -1:
		return pos_dedo
	var e = EntradaMgr.instancia
	if e == null:
		return get_global_mouse_position()
	return _posicion_evento_en_canvas(e.posicion(jugador))

func _posicion_evento_en_canvas(posicion_evento: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * posicion_evento

func actualizar(t_musica: float):
	var dt = max(0.0, t_musica - tiempo_actual)
	tiempo_actual = t_musica
	var progreso = 1.0 - ((tiempo_objetivo - tiempo_actual) / max(tiempo_aparicion, 0.01))
	alpha_entrada = clamp(progreso / 0.35, 0.0, 1.0)
	if grupo_slider != null:
		grupo_slider.self_modulate.a = alpha_entrada * 0.72
	queue_redraw()
	
	if finalizado:
		return
	
	if es_spinner:
		if tiempo_actual >= tiempo_objetivo and tiempo_actual <= tiempo_objetivo + duracion_spinner:
			if esta_presionando():
				var vec = obtener_puntero_global() - global_position
				var ang = vec.angle()
				if tiene_angulo_previo:
					var diff = abs(wrapf(ang - angulo_anterior, -PI, PI))
					progreso_spinner += diff / (TAU * 2.5)
				angulo_anterior = ang
				tiene_angulo_previo = true
			else:
				tiene_angulo_previo = false
		elif tiempo_actual > tiempo_objetivo + duracion_spinner:
			if progreso_spinner >= 0.85:
				emit_signal("nota_resuelta", 300, "300", global_position)
			elif progreso_spinner >= 0.45:
				emit_signal("nota_resuelta", 100, "100", global_position)
			else:
				emit_signal("nota_resuelta", 0, "MISS", global_position)
			desvanecer_y_borrar()
		return

	if not cabeza_resuelta and tiempo_actual > tiempo_objetivo + VENTANA_50 + GRACIA_TARDIA:
		cabeza_resuelta = true
		cabeza_acertada = false
		if not es_slider:
			emit_signal("nota_resuelta", 0, "MISS", global_position)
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
			var cerca_bola = obtener_puntero_global().distance_to(pos_bola_global) <= radio * 2.2
			
			if cabeza_acertada and esta_presionando() and cerca_bola:
				siguiendo_slider = true
				tiempo_seguido += dt
			else:
				siguiendo_slider = false
			
			var puntero_global = obtener_puntero_global()
			var presionando = esta_presionando()
			while ticks_esperados < tiempos_ticks_slider.size() and prog_total >= tiempos_ticks_slider[ticks_esperados]:
				var progreso_tick = tiempos_ticks_slider[ticks_esperados]
				var pos_tick = global_position + obtener_posicion_slider_progreso(progreso_tick)
				if cabeza_acertada and presionando and puntero_global.distance_to(pos_tick) <= radio * 2.2:
					ticks_otorgados += 1
					ticks_tocados += 1
					emit_signal("slider_tick", pos_tick)
				ticks_esperados += 1

			var pos_cola = global_position + obtener_posicion_slider_progreso(1.0)
			if tiempo_actual >= fin_slider - 0.05 and presionando and puntero_global.distance_to(pos_cola) <= radio * 2.2:
				cola_tocada = true
		elif tiempo_actual > fin_slider and tiempo_actual <= fin_slider + MARGEN_COLA:
			var pos_cola = global_position + obtener_posicion_slider_progreso(1.0)
			if esta_presionando() and obtener_puntero_global().distance_to(pos_cola) <= radio * 2.2:
				cola_tocada = true
		elif tiempo_actual > fin_slider + MARGEN_COLA:
			var pos_final = global_position + obtener_posicion_slider_progreso(1.0)
			var total_ticks = maxi(total_ticks_slider, 1)
			var ratio = 1.0 if total_ticks_slider == 0 and cola_tocada else clampf(float(ticks_tocados) / float(total_ticks), 0.0, 1.0)
			var valor_cola = 0
			var texto_cola = "MISS"
			if cabeza_acertada and cola_tocada:
				if ratio >= 0.9:
					valor_cola = 300
					texto_cola = "300"
				elif ratio >= 0.5:
					valor_cola = 100
					texto_cola = "100"
				elif ratio > 0.0:
					valor_cola = 50
					texto_cola = "50"
			# Los ticks del cuerpo ya sumaron 30 puntos cada uno al marcador.
			# La cola solo aporta lo que falta para llegar al valor del juicio,
			# asi un slider perfecto vale 300 en total y no 300 + ticks.
			var ya_suministrado = 30 * ticks_otorgados
			var aporte_cola = maxi(0, valor_cola - ya_suministrado)
			emit_signal("nota_resuelta", aporte_cola, texto_cola, pos_final)
			desvanecer_y_borrar()

func _input(event):
	var e = EntradaMgr.instancia
	if e == null or e.bloqueada:
		return
	
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		var presionado = event.pressed
		var idx = event.index if event is InputEventScreenTouch else -1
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
			elif e.jugador_de_punto(event.position) != jugador:
				return
		var pos_ev = _posicion_evento_en_canvas(event.position)
		if es_spinner and tiempo_actual >= tiempo_objetivo:
			dedo_activo = idx
			pos_dedo = pos_ev
		elif es_slider and cabeza_resuelta and pos_ev.distance_to(global_position) <= radio * 2.5:
			dedo_activo = idx
			pos_dedo = pos_ev
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		var idx2 = event.index if event is InputEventScreenDrag else -1
		if idx2 == dedo_activo:
			pos_dedo = _posicion_evento_en_canvas(event.position)

	if cabeza_resuelta or es_spinner:
		return
	
	var toco = false
	var pos_toque = Vector2.ZERO
	var indice_dedo = -1
	
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if e.jugador_de_punto(event.position) != jugador:
			return
		toco = true
		pos_toque = _posicion_evento_en_canvas(event.position)
		indice_dedo = -1
	elif event is InputEventScreenTouch and event.pressed:
		if e.jugador_de_punto(event.position) != jugador:
			return
		toco = true
		pos_toque = _posicion_evento_en_canvas(event.position)
		indice_dedo = event.index
	elif event is InputEventKey and event.pressed and not event.echo:
		if e.jugador_de_tecla(event.keycode) == jugador:
			toco = true
			pos_toque = _posicion_evento_en_canvas(e.posicion(jugador))
			
	if toco and pos_toque.distance_to(global_position) <= radio * 1.2:
		# Juicio asimetrico como osu!stable: pulsar ANTES de la ventana de 50
		# no cuenta como golpe (la nota sigue viva y puedes volver a intentarlo),
		# pero pulsar TARDE hasta 50 ms extra si cuenta como 50.
		var desfase = tiempo_actual - tiempo_objetivo
		if desfase < -VENTANA_50:
			return
		if desfase > VENTANA_50 + GRACIA_TARDIA:
			return
		var diferencia = absf(desfase)
		# Epsilon para que los bordes exactos de ventana (p.ej. 80 ms) no caigan
		# en el juicio inferior por error de coma flotante.
		var eps = 0.0005
		cabeza_resuelta = true
		cabeza_acertada = true
		if indice_dedo != -1:
			dedo_activo = indice_dedo
			pos_dedo = pos_toque
		get_viewport().set_input_as_handled()
		if es_slider:
			siguiendo_slider = true
			# La cabeza del slider vale 30 puntos fijos (como osu!stable) y NO
			# cuenta como tick del cuerpo: si sueltas aqui, la cola es MISS.
			emit_signal("slider_tick", global_position)
		else:
			if diferencia <= VENTANA_300 + eps:
				emit_signal("nota_resuelta", 300, "300", global_position)
			elif diferencia <= VENTANA_100 + eps:
				emit_signal("nota_resuelta", 100, "100", global_position)
			else:
				emit_signal("nota_resuelta", 50, "50", global_position)
		animar_cabeza_acierto()
