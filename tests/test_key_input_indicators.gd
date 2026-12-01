extends SceneTree

const NotaScript = preload("res://nota.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set("jugando", true)
	game.get("skin_manager").tecla_juego_1 = KEY_A
	game.get("skin_manager").tecla_juego_2 = KEY_D
	game.call("configurar_jugadores_locales")
	var entrada = game.get("entrada")

	var tecla_a = InputEventKey.new()
	tecla_a.keycode = KEY_Q
	tecla_a.physical_keycode = KEY_A
	tecla_a.pressed = true
	Input.parse_input_event(tecla_a)
	await process_frame
	game.set("_proxima_actualizacion_hud_entrada_usec", 0)
	game.call("_actualizar_indicadores_entrada")
	if game.get("lbl_hud_tecla_1").text != "A\n1":
		push_error("La pulsación de la tecla física no actualizó su contador")
		quit(1)
		return
	if game.get("lbl_hud_tecla_1").modulate != Color(0.35, 1.0, 0.65):
		push_error("El indicador no se iluminó al pulsar la tecla")
		quit(1)
		return
	tecla_a.pressed = false
	Input.parse_input_event(tecla_a)
	await process_frame
	game.set("_proxima_actualizacion_hud_entrada_usec", 0)
	game.call("_actualizar_indicadores_entrada")
	if game.get("lbl_hud_tecla_1").modulate != Color(0.35, 1.0, 0.65):
		push_error("El indicador no conservó el destello al soltar la tecla")
		quit(1)
		return

	var tecla_d = InputEventKey.new()
	tecla_d.keycode = KEY_D
	tecla_d.physical_keycode = KEY_D
	tecla_d.pressed = true
	Input.parse_input_event(tecla_d)
	await process_frame
	game.set("_proxima_actualizacion_hud_entrada_usec", 0)
	game.call("_actualizar_indicadores_entrada")
	if game.get("lbl_hud_tecla_2").text != "D\n1":
		push_error("La segunda tecla no mostró el número de pulsaciones")
		quit(1)
		return
	tecla_d.pressed = false
	Input.parse_input_event(tecla_d)
	await process_frame

	var nota = NotaScript.new()
	nota.position = Vector2(320.0, 280.0)
	nota.radio = 40.0
	nota.tiempo_objetivo = 1.0
	nota.tiempo_actual = 1.0
	root.add_child(nota)
	var clic = InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.pressed = true
	clic.position = nota.global_position
	Input.parse_input_event(clic)
	nota._input(clic)
	await process_frame
	game.set("_proxima_actualizacion_hud_entrada_usec", 0)
	game.call("_actualizar_indicadores_entrada")
	if not nota.cabeza_acertada or game.get("lbl_hud_mouse_izq").text != "M1\n1":
		push_error("El indicador M1 no registró el clic que golpeó un círculo (acierto=%s, indicador=%s)" % [
			nota.cabeza_acertada,
			game.get("lbl_hud_mouse_izq").text
		])
		quit(1)
		return
	if game.get("lbl_hud_mouse_izq").modulate != Color(0.35, 1.0, 0.65):
		push_error("El indicador M1 no se iluminó al golpear el círculo")
		quit(1)
		return

	clic.pressed = false
	Input.parse_input_event(clic)
	await process_frame
	game.set("_proxima_actualizacion_hud_entrada_usec", 0)
	game.call("_actualizar_indicadores_entrada")
	var clic_derecho = InputEventMouseButton.new()
	clic_derecho.button_index = MOUSE_BUTTON_RIGHT
	clic_derecho.pressed = true
	clic_derecho.position = Vector2(900.0, 600.0)
	entrada.call("configurar_jugadores", [{
		"id": 0,
		"teclas": [KEY_A, KEY_D],
		"zona": Rect2(100.0, 100.0, 200.0, 200.0)
	}])
	Input.parse_input_event(clic_derecho)
	await process_frame
	game.set("_proxima_actualizacion_hud_entrada_usec", 0)
	game.call("_actualizar_indicadores_entrada")
	if game.get("lbl_hud_mouse_der").text != "M2\n1":
		push_error("El indicador M2 no contó la pulsación fuera de la zona de juego")
		quit(1)
		return
	clic_derecho.pressed = false
	Input.parse_input_event(clic_derecho)
	await process_frame

	entrada.call("establecer_bloqueada", true)
	game.set("pausa_activa", true)
	clic_derecho.pressed = true
	Input.parse_input_event(clic_derecho)
	await process_frame
	game.set("_proxima_actualizacion_hud_entrada_usec", 0)
	game.call("_process", 0.016)
	if game.get("lbl_hud_mouse_der").text != "M2\n2":
		push_error("El indicador de mouse no contó la pulsación mientras estaba pausado")
		quit(1)
		return
	var tecla_a_en_pausa = InputEventKey.new()
	tecla_a_en_pausa.keycode = KEY_A
	tecla_a_en_pausa.physical_keycode = KEY_A
	tecla_a_en_pausa.pressed = true
	Input.parse_input_event(tecla_a_en_pausa)
	await process_frame
	game.set("_proxima_actualizacion_hud_entrada_usec", 0)
	game.call("_process", 0.016)
	if game.get("lbl_hud_tecla_1").text != "A\n2":
		push_error("El indicador de tecla no contó la pulsación durante la pausa")
		quit(1)
		return
	if entrada.call("tecla_presionada", KEY_A):
		push_error("La pulsación visual durante la pausa también pasó al input de juego")
		quit(1)
		return

	nota.queue_free()
	game.queue_free()
	await process_frame
	print("Indicadores de teclas, mouse y conteo de pulsaciones: OK")
	quit(0)
