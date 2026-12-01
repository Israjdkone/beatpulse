extends SceneTree

const GameScript = preload("res://juego.gd")
const SkinManagerScript = preload("res://skin_manager.gd")

func _initialize():
	call_deferred("_ejecutar")

func _posicion_slider_referencia(puntos: PackedVector2Array, progreso: float) -> Vector2:
	var largo_total = 0.0
	for i in range(1, puntos.size()):
		largo_total += puntos[i - 1].distance_to(puntos[i])
	var objetivo = largo_total * clampf(progreso, 0.0, 1.0)
	var acumulado = 0.0
	for i in range(1, puntos.size()):
		var largo_segmento = puntos[i - 1].distance_to(puntos[i])
		if acumulado + largo_segmento >= objetivo:
			var t = (objetivo - acumulado) / maxf(largo_segmento, 0.001)
			return puntos[i - 1].lerp(puntos[i], t)
		acumulado += largo_segmento
	return puntos[puntos.size() - 1]

func _distancia_al_trazo(punto: Vector2, puntos: PackedVector2Array) -> float:
	var distancia_minima = INF
	for i in range(1, puntos.size()):
		var tramo = puntos[i] - puntos[i - 1]
		var largo_cuadrado = tramo.length_squared()
		var progreso = 0.0
		if largo_cuadrado > 0.0001:
			progreso = clampf((punto - puntos[i - 1]).dot(tramo) / largo_cuadrado, 0.0, 1.0)
		var proyeccion = puntos[i - 1] + tramo * progreso
		distancia_minima = minf(distancia_minima, punto.distance_to(proyeccion))
	return distancia_minima

func _catmull_reference(puntos: Array) -> PackedVector2Array:
	var resultado = PackedVector2Array()
	for i in range(puntos.size() - 1):
		var v1: Vector2 = puntos[i - 1] if i > 0 else puntos[i]
		var v2: Vector2 = puntos[i]
		var v3: Vector2 = puntos[i + 1]
		var v4: Vector2 = puntos[i + 2] if i < puntos.size() - 2 else v3 + v3 - v2
		for paso in range(51):
			if i > 0 and paso == 0:
				continue
			var t = float(paso) / 50.0
			var t2 = t * t
			var t3 = t2 * t
			resultado.append(0.5 * (
				2.0 * v2
				+ (-v1 + v3) * t
				+ (2.0 * v1 - 5.0 * v2 + 4.0 * v3 - v4) * t2
				+ (-v1 + 3.0 * v2 - 3.0 * v3 + v4) * t3
			))
	return resultado

func _ejecutar():
	var skin_manager_anterior = SkinManager.instancia
	var skin_manager_prueba = SkinManagerScript.new()
	SkinManager.instancia = skin_manager_prueba
	var game = GameScript.new()
	var puntos_control: Array = [
		Vector2.ZERO,
		Vector2(70, 0),
		Vector2(130, 100),
		Vector2(230, 90)
	]
	var puntos_juego = game.construir_curva_slider("B", puntos_control)
	var referencia_bezier = game.evaluar_bezier(puntos_control, 1024)
	var puntos_visual = game.construir_curva_slider_visual("B", puntos_control)
	var puntos_control_complejos: Array = [
		Vector2.ZERO,
		Vector2(220, -60),
		Vector2(-40, 190),
		Vector2(210, 220),
		Vector2(-50, 20),
		Vector2(160, -80),
		Vector2(120, 240)
	]
	var referencia_bezier_compleja = game.evaluar_bezier(puntos_control_complejos, 2048)
	var puntos_visual_complejos = game.construir_curva_slider_visual(
		"B", puntos_control_complejos
	)
	var puntos_arco_control: Array = [Vector2.ZERO, Vector2(70, 80), Vector2(140, 0)]
	var referencia_arco = game.evaluar_arco_circular(
		puntos_arco_control[0], puntos_arco_control[1], puntos_arco_control[2], 1024
	)
	var puntos_arco_visual = game.construir_curva_slider_visual("P", puntos_arco_control)
	var puntos_lineales: Array = [
		Vector2.ZERO,
		Vector2(100, 0),
		Vector2(100, 100)
	]
	var puntos_lineales_visual = game.construir_curva_slider_visual("L", puntos_lineales)
	var puntos_bezier_segmentados: Array = [
		Vector2.ZERO,
		Vector2(-7, -52),
		Vector2(-7, -52),
		Vector2(18, -98),
		Vector2(18, -98),
		Vector2(14, -156),
		Vector2(14, -156),
		Vector2(-22, -208),
		Vector2(-22, -208),
		Vector2(-30, -276),
		Vector2(-30, -276),
		Vector2(-7, -328),
		Vector2(-7, -328),
		Vector2(-10, -372)
	]
	var bezier_segmentado_visual = game.construir_curva_slider_visual(
		"B", puntos_bezier_segmentados
	)
	var puntos_arco_osu: Array = [Vector2.ZERO, Vector2(64, -25), Vector2(149, -11)]
	var referencia_arco_osu = game.evaluar_arco_circular(
		puntos_arco_osu[0], puntos_arco_osu[1], puntos_arco_osu[2], 1024
	)
	var arco_osu_visual = game.construir_curva_slider_visual("P", puntos_arco_osu)
	var puntos_arco_extenso: Array = [Vector2.ZERO, Vector2(500, 1), Vector2(1000, 0)]
	var referencia_arco_extenso = game.evaluar_bezier(puntos_arco_extenso, 1024)
	var arco_extenso_juego = game.construir_curva_slider("P", puntos_arco_extenso)
	var arco_extenso_visual = game.construir_curva_slider_visual("P", puntos_arco_extenso)
	var puntos_catmull: Array = [
		Vector2.ZERO,
		Vector2(60, -100),
		Vector2(140, 80),
		Vector2(220, 0)
	]
	var catmull_referencia = _catmull_reference(puntos_catmull)
	var catmull_visual = game.construir_curva_slider_visual("C", puntos_catmull)
	var puntos_catmull_segmentados: Array = [
		Vector2.ZERO,
		Vector2(40, 20),
		Vector2(80, 40),
		Vector2(80, 40),
		Vector2(120, 0),
		Vector2(160, 0)
	]
	var catmull_segmentado_visual = game.construir_curva_slider_visual(
		"C", puntos_catmull_segmentados
	)
	game.free()
	if puntos_visual.size() < 3 or puntos_visual.size() * 5 >= referencia_bezier.size():
		push_error("El Bézier visual no mantiene una teselación compacta y suficiente")
		quit(1)
		return
	if puntos_visual[0] != puntos_juego[0] or puntos_visual[-1] != puntos_juego[-1]:
		push_error("La curva visual cambió los extremos del slider")
		quit(1)
		return
	for punto in referencia_bezier:
		if _distancia_al_trazo(punto, puntos_visual) > 0.3:
			push_error("La aproximación Bézier visual excede la tolerancia de osu!")
			quit(1)
			return
	for punto in referencia_bezier_compleja:
		if _distancia_al_trazo(punto, puntos_visual_complejos) > 0.3:
			push_error("La aproximación Bézier visual falla en curvas complejas")
			quit(1)
			return
	for punto in referencia_arco:
		if _distancia_al_trazo(punto, puntos_arco_visual) > 0.12:
			push_error("La aproximación del arco visual excede la tolerancia de osu!")
			quit(1)
			return
	for punto in referencia_arco_osu:
		if _distancia_al_trazo(punto, arco_osu_visual) > 0.12:
			push_error("La aproximación de un arco real de osu! excede la tolerancia")
			quit(1)
			return
	for punto in referencia_arco_extenso:
		if _distancia_al_trazo(punto, arco_extenso_visual) > 0.25:
			push_error("El arco casi lineal no se aproxima como Bézier")
			quit(1)
			return
		if _distancia_al_trazo(punto, arco_extenso_juego) > 0.25:
			push_error("La trayectoria jugable no coincide con el arco casi lineal")
			quit(1)
			return
	if catmull_visual.size() != catmull_referencia.size():
		push_error("La ruta Catmull no conserva las subdivisiones de referencia")
		quit(1)
		return
	for i in range(catmull_referencia.size()):
		if catmull_visual[i].distance_to(catmull_referencia[i]) > 0.001:
			push_error("La ruta Catmull difiere de la aproximación de osu!")
			quit(1)
			return
	if catmull_segmentado_visual[0] != puntos_catmull_segmentados[0]:
		push_error("La curva Catmull segmentada pierde el inicio")
		quit(1)
		return
	if catmull_segmentado_visual[-1] != puntos_catmull_segmentados[-1]:
		push_error("La curva Catmull segmentada pierde el final")
		quit(1)
		return
	for punto in puntos_juego:
		if _distancia_al_trazo(punto, puntos_visual) > 0.76:
			push_error("La curva visual se separó demasiado de la trayectoria jugable")
			quit(1)
			return
	if puntos_lineales_visual != PackedVector2Array(puntos_lineales):
		push_error("El trazado lineal visual no conserva los vértices del mapa")
		quit(1)
		return
	for i in range(1, bezier_segmentado_visual.size()):
		if bezier_segmentado_visual[i].distance_squared_to(bezier_segmentado_visual[i - 1]) <= 0.000001:
			push_error("La unión entre tramos Bézier contiene vértices repetidos")
			quit(1)
			return

	var nota = load("res://nota.tscn").instantiate()
	nota.es_slider = true
	nota.radio = 36.0
	nota.puntos_slider = puntos_juego
	nota.puntos_slider_visual = puntos_visual
	root.add_child(nota)
	await process_frame

	for progreso in [0.0, 0.13, 0.37, 0.5, 0.82, 1.0]:
		var posicion_cacheada: Vector2 = nota.call("obtener_posicion_en_slider", progreso)
		var posicion_referencia = _posicion_slider_referencia(puntos_juego, progreso)
		if posicion_cacheada.distance_to(posicion_referencia) > 0.001:
			push_error("La búsqueda optimizada alteró la posición de la bola del slider")
			quit(1)
			return

	var trazo: Sprite2D = nota.get("trazo_slider")
	var viewport_mascara: SubViewport = nota.get("_viewport_mascara_slider")
	if trazo == null or viewport_mascara == null or nota.get_child_count() != 2:
		push_error("El slider no usa una mascara de silueta cacheada")
		quit(1)
		return
	if not trazo.show_behind_parent or trazo.visible:
		push_error("El trazo no empieza oculto detrás de la cabeza")
		quit(1)
		return
	if viewport_mascara.render_target_update_mode != SubViewport.UPDATE_ONCE:
		push_error("La mascara del slider no se cachea tras el primer dibujado")
		quit(1)
		return
	if trazo.material is not ShaderMaterial:
		push_error("El borde y el relleno no comparten el shader de silueta")
		quit(1)
		return
	var material: ShaderMaterial = trazo.material
	if material.get_shader_parameter("slider_track_color") != Color.WHITE:
		push_error("El relleno predeterminado del slider debe permanecer blanco")
		quit(1)
		return
	if material.get_shader_parameter("slider_border_color") != Color.WHITE:
		push_error("El borde predeterminado del slider debe permanecer blanco")
		quit(1)
		return
	if not is_equal_approx(float(material.get_shader_parameter("track_alpha")), 0.18):
		push_error("La silueta no aplica una opacidad uniforme al relleno")
		quit(1)
		return
	if trazo.texture != viewport_mascara.get_texture():
		push_error("El trazo no muestra la mascara geometrica cacheada")
		quit(1)
		return
	var contenedor_mascara: Node2D = viewport_mascara.get_child(0)
	if contenedor_mascara.get_child_count() != 6:
		push_error("La mascara no incluye ambos trazos y las cuatro tapas redondas")
		quit(1)
		return
	var linea_exterior: Line2D = contenedor_mascara.get_child(0)
	var linea_interior: Line2D = contenedor_mascara.get_child(1)
	if linea_exterior.default_color != Color(1.0, 0.0, 0.0, 1.0):
		push_error("La silueta exterior no se almacena en su canal")
		quit(1)
		return
	if linea_interior.default_color != Color(0.0, 1.0, 0.0, 1.0):
		push_error("La silueta interior no se almacena en su canal")
		quit(1)
		return
	if (
		linea_exterior.begin_cap_mode != Line2D.LINE_CAP_NONE
		or linea_exterior.end_cap_mode != Line2D.LINE_CAP_NONE
	):
		push_error("Los extremos del trazo no delegan las tapas a los circulos suavizados")
		quit(1)
		return
	for i in range(2, 6):
		var tapa: Polygon2D = contenedor_mascara.get_child(i)
		if tapa.polygon.size() != 64 or not tapa.antialiased:
			push_error("Las tapas del slider no se generan como circulos suavizados")
			quit(1)
			return
	var material_mascara: CanvasItemMaterial = linea_exterior.material
	if material_mascara.blend_mode != CanvasItemMaterial.BLEND_MODE_ADD:
		push_error("Los cruces del slider no se componen como una union")
		quit(1)
		return
	if linea_exterior.points.size() != puntos_visual.size():
		push_error("La mascara exterior no usa la curva visual completa")
		quit(1)
		return
	if nota.puntos_slider != puntos_juego:
		push_error("La representación visual alteró la trayectoria usada por el gameplay")
		quit(1)
		return
	nota.actualizar(1.0 + 1.0 / 3.0)
	if (
		not trazo.visible
		or not is_equal_approx(float(material.get_shader_parameter("global_alpha")), 0.5)
	):
		push_error("El slider no aplica una opacidad global al trazo completo")
		quit(1)
		return
	nota.duracion_slider = 1.0
	nota.mod_hidden = true
	nota.actualizar(1.4)
	if not is_equal_approx(float(material.get_shader_parameter("global_alpha")), 0.6):
		push_error("El cuerpo del slider con Hidden debe aparecer más lentamente que la cabeza")
		quit(1)
		return
	nota.actualizar(2.0)
	var alpha_inicio: float = material.get_shader_parameter("global_alpha")
	if nota.opacidad_hidden > 0.01 or nota.alpha_entrada < 0.99 or alpha_inicio <= 0.01:
		push_error("Hidden no debe ocultar la bola ni el cuerpo al comenzar el slider")
		quit(1)
		return
	nota.cabeza_resuelta = true
	nota.actualizar(2.5)
	var alpha_medio: float = material.get_shader_parameter("global_alpha")
	if alpha_medio <= 0.01 or alpha_medio >= alpha_inicio or nota.alpha_entrada < 0.99:
		push_error("El cuerpo de Hidden debe desvanecerse durante el slider, sin ocultar la bola")
		quit(1)
		return
	nota.actualizar(3.0)
	if trazo.visible or float(material.get_shader_parameter("global_alpha")) > 0.01:
		push_error("El cuerpo de Hidden debe desaparecer al terminar el slider")
		quit(1)
		return
	if DisplayServer.get_name() != "headless":
		var viewport_bola := SubViewport.new()
		viewport_bola.size = Vector2i(300, 200)
		viewport_bola.transparent_bg = true
		viewport_bola.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport_bola)
		var slider_hidden = load("res://nota.tscn").instantiate()
		slider_hidden.es_slider = true
		slider_hidden.mod_hidden = true
		slider_hidden.duracion_slider = 1.0
		slider_hidden.puntos_slider = PackedVector2Array([Vector2.ZERO, Vector2(120, 0)])
		slider_hidden.position = Vector2(80, 100)
		slider_hidden.cabeza_resuelta = true
		viewport_bola.add_child(slider_hidden)
		await process_frame
		slider_hidden.actualizar(2.5)
		slider_hidden.trazo_slider.visible = false
		await process_frame
		await RenderingServer.frame_post_draw
		var imagen_bola := viewport_bola.get_texture().get_image()
		if imagen_bola.get_pixel(140, 100).a < 0.1:
			push_error("La bola del slider debe ser visible durante Hidden")
			quit(1)
			return
		var imagen_skin := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		imagen_skin.fill(Color.WHITE)
		slider_hidden._tex_sliderb = ImageTexture.create_from_image(imagen_skin)
		slider_hidden.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		imagen_bola = viewport_bola.get_texture().get_image()
		if imagen_bola.get_pixel(140, 100).a < 0.9:
			push_error("La bola de una skin debe permanecer visible durante Hidden")
			quit(1)
			return
		viewport_bola.queue_free()
		await process_frame

	var nota_cruce = load("res://nota.tscn").instantiate()
	nota_cruce.es_slider = true
	nota_cruce.radio = 36.0
	nota_cruce.puntos_slider = PackedVector2Array([
		Vector2(-80, -80),
		Vector2(80, 80),
		Vector2(-80, 80),
		Vector2(80, -80)
	])
	nota_cruce.puntos_slider_visual = nota_cruce.puntos_slider
	root.add_child(nota_cruce)
	await process_frame
	var viewport_cruce: SubViewport = nota_cruce.get("_viewport_mascara_slider")
	var contenedor_cruce: Node2D = viewport_cruce.get_child(0)
	if contenedor_cruce.get_child_count() != 6 or not viewport_cruce.transparent_bg:
		push_error("La trayectoria cruzada no crea una mascara transparente unificada")
		quit(1)
		return

	skin_manager_prueba.es_skin_personalizada = true
	skin_manager_prueba.tiene_track_override = true
	skin_manager_prueba.color_borde_slider = Color(0.7, 0.2, 0.9, 0.8)
	skin_manager_prueba.color_track_slider = Color(0.2, 0.8, 0.3, 0.7)
	var imagen_sliderb = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	imagen_sliderb.fill(Color.WHITE)
	skin_manager_prueba.texturas["sliderb"] = {
		"tex": ImageTexture.create_from_image(imagen_sliderb),
		"hd": false
	}
	var imagen_tick := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	imagen_tick.fill(Color.MAGENTA)
	skin_manager_prueba.texturas["sliderscorepoint"] = {
		"tex": ImageTexture.create_from_image(imagen_tick),
		"hd": false
	}
	var nota_skin = load("res://nota.tscn").instantiate()
	nota_skin.es_slider = true
	nota_skin.radio = 36.0
	nota_skin.puntos_slider = puntos_juego
	nota_skin.puntos_slider_visual = puntos_visual
	root.add_child(nota_skin)
	await process_frame
	var material_skin: ShaderMaterial = nota_skin.trazo_slider.material
	var viewports := 0
	for hijo in nota_skin.get_children():
		if hijo is SubViewport:
			viewports += 1
	if (
		viewports != 1
		or material_skin.get_shader_parameter("slider_border_color") != skin_manager_prueba.color_borde_slider
		or material_skin.get_shader_parameter("slider_track_color") != skin_manager_prueba.color_track_slider
		or nota_skin._tex_sliderb != skin_manager_prueba.texturas["sliderb"]["tex"]
		or nota_skin._tex_sliderscorepoint != skin_manager_prueba.texturas["sliderscorepoint"]["tex"]
	):
		push_error("El slider debe usar sliderb solo para la bola y sliderscorepoint para ticks")
		quit(1)
		return

	var nombre_skin := "test-slider-animado-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var carpeta_skin := ProjectSettings.globalize_path("user://skins").path_join(nombre_skin)
	DirAccess.make_dir_recursive_absolute(carpeta_skin)
	var frame_rojo := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	frame_rojo.fill(Color.RED)
	var frame_verde := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	frame_verde.fill(Color.GREEN)
	if (
		frame_rojo.save_png(carpeta_skin.path_join("sliderb0.png")) != OK
		or frame_verde.save_png(carpeta_skin.path_join("sliderb1.png")) != OK
		or frame_rojo.save_png(carpeta_skin.path_join("followpoint-0.png")) != OK
		or frame_verde.save_png(carpeta_skin.path_join("followpoint-1.png")) != OK
		or imagen_tick.save_png(carpeta_skin.path_join("sliderscorepoint.png")) != OK
	):
		push_error("No se pudieron crear las texturas de prueba")
		quit(1)
		return
	var archivo_ini := FileAccess.open(carpeta_skin.path_join("skin.ini"), FileAccess.WRITE)
	if archivo_ini == null:
		push_error("No se pudo crear skin.ini de prueba")
		quit(1)
		return
	archivo_ini.store_string("[General]\nAllowSliderBallTint: 1\n")
	archivo_ini.close()
	skin_manager_prueba.cargar_skin(nombre_skin)
	if skin_manager_prueba.frames_sliderb.size() != 2 or skin_manager_prueba.frames_followpoint.size() != 2 or not skin_manager_prueba.skin_slider_ball_tint:
		push_error("La skin debe cargar los fotogramas numerados y el tinte de la bola")
		quit(1)
		return
	if DisplayServer.get_name() != "headless":
		var viewport_tick := SubViewport.new()
		viewport_tick.size = Vector2i(320, 200)
		viewport_tick.transparent_bg = true
		viewport_tick.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport_tick)
		var animado = load("res://nota.tscn").instantiate()
		animado.position = Vector2(70, 100)
		animado.es_slider = true
		animado.radio = 20.0
		animado.color_combo = Color(0.5, 1.0, 1.0)
		animado.puntos_slider = PackedVector2Array([Vector2.ZERO, Vector2(160, 0)])
		animado.tiempo_objetivo = 0.0
		animado.tiempo_aparicion = 1.0
		animado.duracion_slider = 1.0
		animado.velocidad_slider_osu = 0.3
		animado.tiempos_ticks_slider = PackedFloat32Array([0.5])
		animado.cabeza_resuelta = true
		animado.alpha_cabeza = 0.0
		viewport_tick.add_child(animado)
		await process_frame
		animado.actualizar(0.005)
		animado.trazo_slider.visible = false
		await process_frame
		await RenderingServer.frame_post_draw
		var imagen_frame := viewport_tick.get_texture().get_image()
		var color_bola := imagen_frame.get_pixel(71, 100)
		if color_bola.r < 0.45 or color_bola.r > 0.55 or imagen_frame.get_pixel(150, 100).b < 0.9:
			push_error("La bola debe usar el tinte y el tick la imagen de la skin")
			quit(1)
			return
		animado.actualizar(0.025)
		animado.trazo_slider.visible = false
		await process_frame
		await RenderingServer.frame_post_draw
		imagen_frame = viewport_tick.get_texture().get_image()
		if imagen_frame.get_pixel(74, 100).g < 0.9:
			push_error("La bola debe avanzar al siguiente fotograma animado")
			quit(1)
			return
		viewport_tick.queue_free()
		await process_frame
	skin_manager_prueba.cargar_skin("Default")
	if not skin_manager_prueba.frames_sliderb.is_empty() or not skin_manager_prueba.frames_followpoint.is_empty() or skin_manager_prueba.skin_slider_ball_tint:
		push_error("Al cambiar de skin no deben quedar la animación ni el tinte anteriores")
		quit(1)
		return
	for archivo in ["sliderb0.png", "sliderb1.png", "followpoint-0.png", "followpoint-1.png", "sliderscorepoint.png", "skin.ini"]:
		DirAccess.remove_absolute(carpeta_skin.path_join(archivo))
	DirAccess.remove_absolute(carpeta_skin)

	nota.queue_free()
	nota_cruce.queue_free()
	nota_skin.queue_free()
	SkinManager.instancia = skin_manager_anterior
	skin_manager_prueba.free()
	await process_frame
	print("Render suave de sliders: OK")
	quit(0)
