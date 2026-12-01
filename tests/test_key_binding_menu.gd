extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var skin_manager = game.get("skin_manager")
	skin_manager.tecla_juego_1 = KEY_A
	skin_manager.tecla_juego_2 = KEY_D
	game.call("configurar_jugadores_locales")
	if game.get("entrada").call("teclas_de_jugador", 0) != [KEY_A, KEY_D]:
		push_error("Las teclas configuradas no se aplicaron al jugador")
		quit(1)
		return
	var entrada = game.get("entrada")
	var pulsacion = InputEventKey.new()
	pulsacion.keycode = KEY_Q
	pulsacion.physical_keycode = KEY_A
	pulsacion.pressed = true
	entrada.call("_input", pulsacion)
	game.call("_actualizar_indicadores_entrada")
	if not entrada.call("tecla_presionada", KEY_A) or game.get("lbl_hud_tecla_1").modulate != Color(0.35, 1.0, 0.65):
		push_error("El indicador no reconoció la posición física de la tecla configurada")
		quit(1)
		return
	pulsacion.pressed = false
	entrada.call("_input", pulsacion)
	for boton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var clic = InputEventMouseButton.new()
		clic.button_index = boton
		clic.pressed = true
		entrada.call("_input", clic)
		game.set("_proxima_actualizacion_hud_entrada_usec", 0)
		game.call("_actualizar_indicadores_entrada")
		var indicador = game.get("lbl_hud_mouse_izq") if boton == MOUSE_BUTTON_LEFT else game.get("lbl_hud_mouse_der")
		if indicador.modulate != Color(0.35, 1.0, 0.65):
			push_error("El indicador no se iluminó para el botón del mouse %d" % boton)
			quit(1)
			return
		clic.pressed = false
		entrada.call("_input", clic)

	game.get("panel_opciones").visible = true
	game.call("_iniciar_captura_tecla", 0)
	var tecla_duplicada = InputEventKey.new()
	tecla_duplicada.keycode = KEY_D
	tecla_duplicada.pressed = true
	game.call("_input", tecla_duplicada)
	if game.get("indice_tecla_captura") != 0:
		push_error("Se aceptó una tecla ya asignada")
		quit(1)
		return

	var cancelar = InputEventKey.new()
	cancelar.keycode = KEY_ESCAPE
	cancelar.pressed = true
	game.call("_input", cancelar)
	if game.get("indice_tecla_captura") != -1:
		push_error("Escape no canceló la captura de tecla")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Menú de teclas: OK")
	quit(0)
