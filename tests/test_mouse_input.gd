extends SceneTree

const EntradaScript = preload("res://entrada_juego.gd")
const NotaScript = preload("res://nota.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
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
			nota.nota_resuelta.connect(func(puntos: int, _texto: String, _pos: Vector2):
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

	entrada.configurar_jugadores([{"id": 0, "teclas": [KEY_A, KEY_D], "zona": Rect2()}])
	var tecla = InputEventKey.new()
	tecla.keycode = KEY_A
	tecla.pressed = true
	entrada._input(tecla)
	if not entrada.presionando(0) or not entrada.hay_presion() or not entrada.tecla_presionada(KEY_A):
		push_error("No se registró la tecla reasignada")
		quit(1)
		return

	tecla.pressed = false
	entrada._input(tecla)
	if entrada.hay_presion():
		push_error("La pulsación de tecla siguió activa después de soltarla")
		quit(1)
		return

	print("Mouse izquierdo/derecho, ambas mitades y transformación de canvas: OK")
	quit(0)
