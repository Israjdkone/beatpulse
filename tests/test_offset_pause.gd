extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	game.get("skin_manager").offset_global_ms = 35.0
	game.set("offset_mapa_actual_ms", -10.0)
	var tiempo_ajustado: float = game.call("_tiempo_mapa_desde_audio", 2.0)
	if not is_equal_approx(tiempo_ajustado, 2.045):
		push_error("El offset local negativo no adelantó los objetos como en osu!")
		quit(1)
		return
	game.set("offset_mapa_actual_ms", 10.0)
	tiempo_ajustado = game.call("_tiempo_mapa_desde_audio", 2.0)
	if not is_equal_approx(tiempo_ajustado, 2.025):
		push_error("El offset local positivo no retrasó los objetos como en osu!")
		quit(1)
		return

	game.set("biblioteca_mapas", [{
		"titulo": "Prueba",
		"dificultades": [{"offset_id": "dificultad-prueba", "version": "Hard"}]
	}])
	game.set("indice_mapa_sel", 0)
	game.set("indice_dif_sel", 0)
	game.get("skin_manager").offsets_mapa["dificultad-prueba"] = -15.0
	game.get("skin_manager").offsets_mapa["offset-antiguo"] = 100.0
	game.call("_actualizar_labels_offset")
	if not is_equal_approx(game.get("offset_mapa_actual_ms"), -15.0):
		push_error("No se recuperó el offset local del mapa")
		quit(1)
		return
	if not is_equal_approx(game.get("skin_manager").call("obtener_offset_mapa", "offset-antiguo"), 50.0):
		push_error("El offset local excedió el rango de osu!")
		quit(1)
		return
	tiempo_ajustado = game.call("_tiempo_mapa_desde_audio", 2.0)
	if not is_equal_approx(tiempo_ajustado, 2.05):
		push_error("No se aplicó el signo local guardado por mapa")
		quit(1)
		return

	var entrada = game.get("entrada")
	game.get("skin_manager").tecla_juego_1 = KEY_A
	game.get("skin_manager").tecla_juego_2 = KEY_D
	game.call("configurar_jugadores_locales")
	var pulsacion = InputEventKey.new()
	pulsacion.keycode = KEY_A
	pulsacion.pressed = true
	entrada._input(pulsacion)
	var clic = InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.pressed = true
	entrada._input(clic)
	game.call("_actualizar_indicadores_entrada")
	if game.get("lbl_hud_tecla_1").text != "A" or game.get("lbl_hud_tecla_1").modulate != Color(0.35, 1.0, 0.65):
		push_error("No se mostró visualmente la tecla pulsada")
		quit(1)
		return
	if game.get("lbl_hud_mouse_izq").modulate != Color(0.35, 1.0, 0.65):
		push_error("No se mostró visualmente el clic del mouse")
		quit(1)
		return

	game.set("jugando", true)
	game.call("_pausar_juego")
	if not game.get("pausa_activa") or not game.get("panel_pausa").visible or paused or not entrada.get("bloqueada") or entrada.call("hay_presion"):
		push_error("La pausa no mostró el menú o pausó toda la escena")
		quit(1)
		return

	game.call("_manejar_atras")
	if game.get("pausa_activa") or game.get("panel_pausa").visible or entrada.get("bloqueada"):
		push_error("Escape no reanudó la partida")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Offset global/local y menú de pausa: OK")
	quit(0)
