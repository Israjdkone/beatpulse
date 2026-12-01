extends SceneTree

const EntradaScript = preload("res://entrada_juego.gd")
const NotaScript = preload("res://nota.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var entrada = EntradaScript.new()
	root.add_child(entrada)
	entrada.configurar_jugadores([{"id": 0, "teclas": [KEY_Z, KEY_X], "zona": Rect2()}])

	var casos: Array[Dictionary] = [
		{"error": 0.04849, "puntos": 300},
		{"error": 0.049, "puntos": 100},
		{"error": 0.09849, "puntos": 100},
		{"error": 0.099, "puntos": 50},
		{"error": 0.14849, "puntos": 50},
		{"error": 0.149, "puntos": -1}
	]
	for caso in casos:
		var nota = NotaScript.new()
		nota.position = Vector2(200.0, 200.0)
		nota.radio = 48.0
		nota.tiempo_objetivo = 1.0
		nota.tiempo_actual = 1.0 + float(caso["error"])
		nota.overall_difficulty = 5.05
		root.add_child(nota)

		var puntuaciones: Array[int] = []
		nota.nota_resuelta.connect(func(puntos: int, _texto: String, _pos: Vector2, _combo: int, _slider: bool):
			puntuaciones.append(puntos)
		)
		var presionar = InputEventMouseButton.new()
		presionar.button_index = MOUSE_BUTTON_LEFT
		presionar.pressed = true
		presionar.position = root.canvas_transform * nota.global_position
		entrada._input(presionar)
		nota._input(presionar)

		var puntuacion_esperada := int(caso["puntos"])
		var puntuacion_real := puntuaciones[0] if not puntuaciones.is_empty() else -1
		var debe_resolver := puntuacion_esperada != -1
		if puntuacion_real != puntuacion_esperada or nota.cabeza_resuelta != debe_resolver:
			push_error(
				"Con OD 5.05 y error %.5f s se esperaba %d, se obtuvo %d"
				% [float(caso["error"]), puntuacion_esperada, puntuacion_real]
			)
			quit(1)
			return

		var soltar = InputEventMouseButton.new()
		soltar.button_index = MOUSE_BUTTON_LEFT
		soltar.pressed = false
		soltar.position = presionar.position
		entrada._input(soltar)
		nota.queue_free()
		await process_frame

	for distancia in [48.0, 52.0]:
		var nota := NotaScript.new()
		nota.position = Vector2(200.0, 200.0)
		nota.radio = 48.0
		nota.tiempo_objetivo = 1.0
		nota.tiempo_actual = 1.0
		root.add_child(nota)
		var pulsacion := InputEventMouseButton.new()
		pulsacion.button_index = MOUSE_BUTTON_LEFT
		pulsacion.pressed = true
		pulsacion.position = root.canvas_transform * (nota.position + Vector2(distancia, 0))
		entrada._input(pulsacion)
		nota._input(pulsacion)
		if nota.cabeza_resuelta != (distancia <= nota.radio):
			push_error("La detección debe respetar el radio real del círculo")
			quit(1)
			return
		nota.queue_free()
		await process_frame

	entrada.queue_free()
	await process_frame
	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	juego.set_process(false)
	juego.jugando = true
	juego.hp_drain_rate = 5.0
	juego.vida_actual = 100.0
	for i in range(8):
		var nota := NotaScript.new()
		nota.position = Vector2(200, 200)
		nota.tiempo_objetivo = float(i + 1)
		nota.nota_resuelta.connect(juego._on_nota_resuelta.bind(nota))
		juego.contenedor_notas.add_child(nota)
		nota.actualizar(float(i + 1) + 0.2)
		if i == 0 and (juego.conteo_miss != 1 or juego.vida_actual >= 100.0 or juego.find_child("IndicadorMiss", false, false) == null or not juego.reproductor_miss.playing):
			push_error("Un fallo debe contar, quitar vida y mostrar y reproducir su indicador")
			quit(1)
			return
	if juego.vida_actual > 0.0 or juego.conteo_miss != 8 or not juego.derrota_pendiente:
		push_error("Ocho notas falladas con HP5 deben agotar la vida e iniciar la derrota")
		quit(1)
		return
	juego.jugando = false
	juego.queue_free()
	await process_frame
	print("Ventanas OD fraccionario, error redondeado y límites estrictos: OK")
	quit(0)
