extends SceneTree

const GameScript = preload("res://juego.gd")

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

func _ejecutar():
	var game = GameScript.new()
	var puntos_control: Array = [
		Vector2.ZERO,
		Vector2(70, 0),
		Vector2(130, 100),
		Vector2(230, 90)
	]
	var puntos_juego = game.construir_curva_slider("B", puntos_control)
	var puntos_visual = game.suavizar_trazo_slider(puntos_juego)
	var esquina_visual = game.suavizar_trazo_slider(PackedVector2Array([
		Vector2.ZERO,
		Vector2(100, 0),
		Vector2(100, 100)
	]))
	game.free()
	if puntos_visual.size() <= puntos_juego.size():
		push_error("El trazo visual no interpola suavemente la trayectoria")
		quit(1)
		return
	if puntos_visual[0] != puntos_juego[0] or puntos_visual[-1] != puntos_juego[-1]:
		push_error("El suavizado visual cambió los extremos del slider")
		quit(1)
		return
	var hay_punto_curvo = false
	for punto in esquina_visual:
		if punto.x < 100.0 and punto.y > 0.0:
			hay_punto_curvo = true
			break
	if not hay_punto_curvo:
		push_error("El suavizado visual no redondeó la esquina del slider")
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

	var grupo: CanvasGroup = nota.get("grupo_slider")
	if grupo == null or grupo.get_child_count() != 1:
		push_error("No se creó el grupo de render del slider")
		quit(1)
		return
	var cuerpo = grupo.get_child(0)
	if cuerpo.get_child_count() != 3:
		push_error("El slider no usa las tres capas de trazo")
		quit(1)
		return
	for trazo in cuerpo.get_children():
		if not trazo is Line2D or not trazo.antialiased:
			push_error("Una capa del slider no usa Line2D antialias")
			quit(1)
			return
		if trazo.joint_mode != Line2D.LINE_JOINT_SHARP:
			push_error("El slider no mantiene un trazo continuo entre puntos cercanos")
			quit(1)
			return
		if trazo.points.size() != puntos_visual.size():
			push_error("El trazo no está usando la curva de render más suave")
			quit(1)
			return
	if nota.puntos_slider != puntos_juego:
		push_error("El suavizado visual alteró la trayectoria usada por el gameplay")
		quit(1)
		return

	nota.queue_free()
	await process_frame
	print("Render suave de sliders: OK")
	quit(0)
