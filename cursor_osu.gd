class_name CursorOsu
extends CanvasLayer

const EntradaMgr = preload("res://entrada_juego.gd")

var lienzo: Node2D
var pos_cursor: Vector2 = Vector2.ZERO
var angulo_cursor: float = 0.0
var escala_clic: float = 1.0
var estela_puntos: PackedVector2Array = PackedVector2Array()
var estela_edades: PackedFloat32Array = PackedFloat32Array()
var _puntos_estela_dibujo: PackedVector2Array = PackedVector2Array()
var _colores_estela_dibujo: PackedColorArray = PackedColorArray()
var pausado: bool = false
var ultimo_spawn_estela: Vector2 = Vector2.ZERO
var etiqueta_diagnostico: Label
var _ventanas: Dictionary = {}

const VIDA_ESTELA = 0.22
const DISTANCIA_ESTELA = 3.5
const MAX_PUNTOS_ESTELA = 48

func _ready():
	layer = 100
	lienzo = Node2D.new()
	lienzo.draw.connect(_on_dibujar)
	add_child(lienzo)
	if OS.has_feature("mobile") and OS.is_debug_build():
		etiqueta_diagnostico = Label.new()
		etiqueta_diagnostico.position = Vector2(12.0, 12.0)
		etiqueta_diagnostico.size = Vector2(1400.0, 160.0)
		etiqueta_diagnostico.add_theme_color_override("font_color", Color(1.0, 0.9, 0.25))
		etiqueta_diagnostico.add_theme_font_size_override("font_size", 18)
		etiqueta_diagnostico.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(etiqueta_diagnostico)
	if not OS.has_feature("mobile"):
		get_tree().node_added.connect(_registrar_ventana)
		_registrar_ventanas_existentes(get_parent())
	_revisar_cursor()

func _exit_tree():
	if get_tree().node_added.is_connected(_registrar_ventana):
		get_tree().node_added.disconnect(_registrar_ventana)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _registrar_ventanas_existentes(nodo: Node) -> void:
	_registrar_ventana(nodo)
	for hijo in nodo.get_children():
		_registrar_ventanas_existentes(hijo)

func _registrar_ventana(nodo: Node) -> void:
	if not nodo is Window or not get_parent().is_ancestor_of(nodo):
		return
	var ventana := nodo as Window
	if _ventanas.has(ventana.get_instance_id()):
		return
	_ventanas[ventana.get_instance_id()] = ventana
	ventana.visibility_changed.connect(_revisar_cursor)
	ventana.tree_exiting.connect(_quitar_ventana.bind(ventana.get_instance_id()))
	_revisar_cursor()

func _quitar_ventana(id: int) -> void:
	_ventanas.erase(id)
	_revisar_cursor()

func _revisar_cursor() -> void:
	var ventana_abierta := false
	for ventana in _ventanas.values():
		if is_instance_valid(ventana) and ventana.visible:
			ventana_abierta = true
			break
	if pausado or ventana_abierta:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		lienzo.visible = false
	else:
		_ocultar_mouse_nativo()
		lienzo.visible = true

func _ocultar_mouse_nativo():
	# En móvil no hay mouse real: ocultarlo no hace nada y en algunos
	# dispositivos provoca que el puntero del sistema quede visible.
	if OS.has_feature("mobile"):
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

## El mouse nativo se oculta siempre que el cursor propio esté activo.
## Se reaplica cada frame porque el sistema puede restaurarlo al cambiar
## de ventana, al abrir/cerrar diálogos o al perder el foco.
func _mantener_mouse_oculto():
	if pausado or not lienzo.visible:
		return
	if OS.has_feature("mobile"):
		return
	if Input.get_mouse_mode() != Input.MOUSE_MODE_HIDDEN:
		Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

func establecer_pausado(valor: bool):
	pausado = valor
	_revisar_cursor()

## Fuerza el estado correcto del puntero del sistema. Se llama al cerrar
## cualquier diálogo para que el cursor nativo no se quede visible.
func reafirmar_estado():
	_revisar_cursor()

func _process(delta: float):
	_actualizar_diagnostico()
	if pausado or not lienzo.visible:
		return
	_mantener_mouse_oculto()
		
	var sm = SkinManager.instancia
	var pos_actual = _posicion_entrada()
	pos_cursor = pos_actual
	
	var presionado = _esta_presionando()
	var puede_expandir = sm == null or (sm.expandir_cursor and (not sm.es_skin_personalizada or sm.skin_cursor_expandir))
	var objetivo_escala = 1.28 if (presionado and puede_expandir) else 1.0
	escala_clic = lerp(escala_clic, objetivo_escala, clamp(delta * 22.0, 0.0, 1.0))
	
	var puede_rotar = sm == null or (sm.rotar_cursor and (not sm.es_skin_personalizada or sm.skin_cursor_rotar))
	if puede_rotar:
		angulo_cursor = fmod(angulo_cursor + delta * 1.4, TAU)
	else:
		angulo_cursor = 0.0
		
	var usar_estela = sm == null or sm.estela_cursor
	if usar_estela:
		if ultimo_spawn_estela.distance_to(pos_actual) >= DISTANCIA_ESTELA:
			_agregar_punto_estela(pos_actual)
		for i in range(estela_edades.size() - 1, -1, -1):
			estela_edades[i] += delta
			if estela_edades[i] >= VIDA_ESTELA:
				estela_edades.remove_at(i)
				estela_puntos.remove_at(i)
	else:
		estela_edades.clear()
		estela_puntos.clear()
		ultimo_spawn_estela = pos_actual
		
	lienzo.queue_redraw()


func _actualizar_diagnostico() -> void:
	if etiqueta_diagnostico == null:
		return
	var entrada := EntradaMgr.instancia
	if entrada == null:
		etiqueta_diagnostico.text = "Touch: sin entrada"
		return
	var pos_pantalla := entrada.posicion_ultimo_puntero()
	var pos_canvas := get_viewport().get_canvas_transform().affine_inverse() * pos_pantalla
	var distancia_mas_cercana := INF
	var nota_cercana: Node2D
	var juego := get_parent()
	var contenedor = juego.get("contenedor_notas") if juego != null else null
	if contenedor is Node:
		for nodo in contenedor.get_children():
			if not nodo is Node2D or nodo.get("cabeza_resuelta"):
				continue
			var distancia := (nodo as Node2D).global_position.distance_to(pos_canvas)
			if distancia < distancia_mas_cercana:
				distancia_mas_cercana = distancia
				nota_cercana = nodo
	var linea_nota := "sin notas activas"
	if nota_cercana != null:
		linea_nota = "nota %d dist=%.1f" % [
			int(nota_cercana.get("numero_combo")),
			distancia_mas_cercana
		]
	var transform := get_viewport().get_canvas_transform()
	etiqueta_diagnostico.text = (
		"%s\ncursor=%s canvas=%s %s\nviewport=%s window=%s screen=%s scale=%s origin=%s"
		% [
			entrada.diagnostico_ultimo_toque,
			pos_pantalla,
			pos_canvas,
			linea_nota,
			get_viewport().get_visible_rect().size,
			DisplayServer.window_get_size(),
			DisplayServer.screen_get_size(),
			transform.get_scale(),
			transform.origin
		]
	)

func _agregar_punto_estela(posicion: Vector2) -> void:
	estela_puntos.append(posicion)
	estela_edades.append(0.0)
	if estela_puntos.size() > MAX_PUNTOS_ESTELA:
		estela_puntos.remove_at(0)
		estela_edades.remove_at(0)
	ultimo_spawn_estela = posicion

func _notification(que: int):
	if que == NOTIFICATION_APPLICATION_FOCUS_IN or que == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		if not pausado and lienzo.visible:
			_ocultar_mouse_nativo()

func _posicion_entrada() -> Vector2:
	var e = EntradaMgr.instancia
	if e != null:
		var p = e.posicion_ultimo_puntero()
		if p.x > -90000.0:
			return p
	return get_viewport().get_mouse_position()

func _esta_presionando() -> bool:
	var e = EntradaMgr.instancia
	if e != null:
		return e.hay_presion()
	var sm = SkinManager.instancia
	var tecla_1 = sm.tecla_juego_1 if sm != null else KEY_Z
	var tecla_2 = sm.tecla_juego_2 if sm != null else KEY_X
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(tecla_1) or Input.is_key_pressed(tecla_2)

func _on_dibujar():
	if pausado:
		return
	var sm = SkinManager.instancia
	var tam_cfg = sm.tamano_cursor if sm != null else 1.0
	var escala_total = tam_cfg * escala_clic
	
	var tex_cursor = sm.obtener_textura("cursor") if sm != null else null
	var tex_trail = sm.obtener_textura("cursortrail") if sm != null else null
	var tex_middle = sm.obtener_textura("cursormiddle") if sm != null else null
	
	# 1. Estela del cursor
	if sm == null or sm.estela_cursor:
		if tex_trail != null:
			for i in range(estela_puntos.size()):
				var f = 1.0 - clamp(estela_edades[i] / VIDA_ESTELA, 0.0, 1.0)
				var tex: Texture2D = tex_trail["tex"]
				var mult_hd = 0.5 if tex_trail["hd"] else 1.0
				var sz = tex.get_size() * mult_hd * tam_cfg * (0.65 + 0.35 * f)
				var rect = Rect2(estela_puntos[i] - sz * 0.5, sz)
				lienzo.draw_texture_rect(tex, rect, false, Color(1, 1, 1, f * 0.55))
		elif estela_puntos.size() >= 2:
			_puntos_estela_dibujo.clear()
			_colores_estela_dibujo.clear()
			for i in range(estela_puntos.size()):
				var f = 1.0 - clamp(estela_edades[i] / VIDA_ESTELA, 0.0, 1.0)
				_puntos_estela_dibujo.append(estela_puntos[i])
				_colores_estela_dibujo.append(Color(0.30, 0.85, 1.0, f * 0.32))
			lienzo.draw_polyline_colors(
				_puntos_estela_dibujo, _colores_estela_dibujo, maxf(12.0 * tam_cfg, 1.0), true
			)
		elif estela_puntos.size() == 1:
			var f = 1.0 - clamp(estela_edades[0] / VIDA_ESTELA, 0.0, 1.0)
			lienzo.draw_circle(estela_puntos[0], 9.0 * tam_cfg * f, Color(0.30, 0.85, 1.0, f * 0.32))
				
	# 2. Cursor principal
	if tex_cursor != null:
		var tex_c: Texture2D = tex_cursor["tex"]
		var mult_hd = 0.5 if tex_cursor["hd"] else 1.0
		var sz = tex_c.get_size() * mult_hd * escala_total
		var centrado = sm.skin_cursor_centrado if sm != null else true
		
		lienzo.draw_set_transform(pos_cursor, angulo_cursor, Vector2.ONE)
		var offset = -sz * 0.5 if centrado else Vector2.ZERO
		lienzo.draw_texture_rect(tex_c, Rect2(offset, sz), false, Color.WHITE)
		lienzo.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		
		if tex_middle != null:
			var tex_m: Texture2D = tex_middle["tex"]
			var m_hd = 0.5 if tex_middle["hd"] else 1.0
			var sz_m = tex_m.get_size() * m_hd * escala_total
			lienzo.draw_texture_rect(tex_m, Rect2(pos_cursor - sz_m * 0.5, sz_m), false, Color.WHITE)
	else:
		# Cursor procedural estilo osu!/Beatpulse
		var r_ext = 15.0 * escala_total
		var r_int = 4.5 * escala_total
		lienzo.draw_circle(pos_cursor, r_ext + 2.5 * escala_total, Color(0.25, 0.80, 1.0, 0.22))
		lienzo.draw_arc(pos_cursor, r_ext, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.95), 2.5 * tam_cfg, true)
		lienzo.draw_arc(pos_cursor, r_ext * 0.72, angulo_cursor, angulo_cursor + PI * 1.35, 24, Color(0.30, 0.85, 1.0, 0.9), 2.0 * tam_cfg, true)
		lienzo.draw_circle(pos_cursor, r_int, Color(1.0, 0.35, 0.65, 1.0))
		lienzo.draw_circle(pos_cursor, r_int * 0.45, Color(1.0, 1.0, 1.0, 1.0))
