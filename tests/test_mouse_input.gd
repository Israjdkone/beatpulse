extends SceneTree

const EntradaScript = preload("res://entrada_juego.gd")
const NotaScript = preload("res://nota.gd")
const CursorScript = preload("res://cursor_osu.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var cursor = CursorScript.new()
	for i in range(CursorScript.MAX_PUNTOS_ESTELA + 20):
		cursor._agregar_punto_estela(Vector2(i * 4.0, 0.0))
	if (
		cursor.estela_puntos.size() != CursorScript.MAX_PUNTOS_ESTELA
		or cursor.estela_puntos[0] != Vector2(80.0, 0.0)
	):
		push_error("La estela del cursor no limita las muestras mas antiguas")
		quit(1)
		return
	cursor.free()

	root.canvas_transform = Transform2D(0.0, Vector2(1.2, 1.2), 0.0, Vector2(24, 12))
	var entrada = EntradaScript.new()
	root.add_child(entrada)
	entrada.configurar_jugadores([{"id": 0, "teclas": [KEY_Z, KEY_X], "zona": Rect2()}])

	for x in [150.0, 700.0]:
		for boton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			var nota = NotaScript.new()
			nota.position = Vector2(x, 300)
			nota.radio = 48.0
			nota.tiempo_objetivo = 1.0
			nota.tiempo_actual = 1.0
			root.add_child(nota)
			var posicion_evento = root.canvas_transform * nota.global_position
			var puntuaciones: Array[int] = []
			nota.nota_resuelta.connect(func(puntos: int, _texto: String, _pos: Vector2, _combo_antes: int, _es_slider: bool):
				puntuaciones.append(puntos)
			)

			var presionar = InputEventMouseButton.new()
			presionar.button_index = boton
			presionar.pressed = true
			presionar.position = posicion_evento
			entrada._input(presionar)
			nota._input(presionar)

			if not entrada.presionando(0) or not nota.cabeza_acertada or puntuaciones != [300]:
				push_error("Fallo al registrar boton %d en x=%.0f" % [boton, x])
				quit(1)
				return

			var soltar = InputEventMouseButton.new()
			soltar.button_index = boton
			soltar.pressed = false
			soltar.position = posicion_evento
			entrada._input(soltar)
			if entrada.presionando(0):
				push_error("El boton %d quedo presionado tras soltarlo" % boton)
				quit(1)
				return

			nota.queue_free()
			await process_frame

	for caso_temprano in [[0.88, [50]], [0.80, []]]:
		var puntuacion_esperada: Array = caso_temprano[1]
		var debe_resolver = not puntuacion_esperada.is_empty()
		var nota_temprana = NotaScript.new()
		nota_temprana.position = Vector2(150, 300)
		nota_temprana.radio = 48.0
		nota_temprana.tiempo_objetivo = 1.0
		nota_temprana.tiempo_actual = caso_temprano[0]
		root.add_child(nota_temprana)
		var posicion_temprana = root.canvas_transform * nota_temprana.global_position
		var puntuaciones_tempranas: Array[int] = []
		nota_temprana.nota_resuelta.connect(func(puntos: int, _texto: String, _pos: Vector2, _combo_antes: int, _es_slider: bool):
			puntuaciones_tempranas.append(puntos)
		)
		var toque_temprano = InputEventMouseButton.new()
		toque_temprano.button_index = MOUSE_BUTTON_LEFT
		toque_temprano.pressed = true
		toque_temprano.position = posicion_temprana
		entrada._input(toque_temprano)
		nota_temprana._input(toque_temprano)
		if puntuaciones_tempranas != puntuacion_esperada or nota_temprana.cabeza_resuelta != debe_resolver:
			push_error("La pulsación temprana no respetó la ventana de 50 de osu!")
			quit(1)
			return
		var soltar_temprano = InputEventMouseButton.new()
		soltar_temprano.button_index = MOUSE_BUTTON_LEFT
		soltar_temprano.pressed = false
		soltar_temprano.position = posicion_temprana
		entrada._input(soltar_temprano)
		nota_temprana.queue_free()
		await process_frame

	entrada.configurar_jugadores([{"id": 0, "teclas": [KEY_A, KEY_D], "zona": Rect2()}])
	var tecla = InputEventKey.new()
	tecla.keycode = KEY_Q
	tecla.physical_keycode = KEY_A
	tecla.pressed = true
	entrada._input(tecla)
	if not entrada.presionando(0) or not entrada.hay_presion() or not entrada.tecla_presionada(KEY_A):
		push_error("No se registró la tecla física reasignada")
		quit(1)
		return
	if entrada.jugador_de_evento_tecla(tecla) != 0:
		push_error("No se asignó la tecla física al jugador")
		quit(1)
		return

	var nota_tecla = NotaScript.new()
	nota_tecla.position = Vector2(220, 320)
	nota_tecla.radio = 48.0
	nota_tecla.tiempo_objetivo = 1.0
	nota_tecla.tiempo_actual = 1.0
	root.add_child(nota_tecla)
	var movimiento = InputEventMouseMotion.new()
	movimiento.position = root.canvas_transform * nota_tecla.global_position
	entrada._input(movimiento)
	var puntuacion_tecla: Array[int] = []
	nota_tecla.nota_resuelta.connect(func(puntos: int, _texto: String, _pos: Vector2, _combo_antes: int, _es_slider: bool):
		puntuacion_tecla.append(puntos)
	)
	nota_tecla._input(tecla)
	if not nota_tecla.cabeza_acertada or puntuacion_tecla != [300]:
		push_error("La nota no reconoció la tecla física reasignada")
		quit(1)
		return
	nota_tecla.queue_free()

	tecla.pressed = false
	entrada._input(tecla)
	if entrada.hay_presion():
		push_error("La pulsación de tecla siguió activa después de soltarla")
		quit(1)
		return
	await process_frame

	print("Mouse izquierdo/derecho, ambas mitades y transformación de canvas: OK")
	quit(0)
