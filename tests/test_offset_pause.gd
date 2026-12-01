extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var skin_manager = game.get("skin_manager")
	var textura_overlay = ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	var textura_continuar = ImageTexture.create_from_image(Image.create(200, 50, false, Image.FORMAT_RGBA8))
	var textura_reintentar = ImageTexture.create_from_image(Image.create(180, 45, false, Image.FORMAT_RGBA8))
	var textura_salir = ImageTexture.create_from_image(Image.create(160, 40, false, Image.FORMAT_RGBA8))
	skin_manager.texturas["pause-overlay"] = {"tex": textura_overlay, "hd": false}
	skin_manager.texturas["pause-continue"] = {"tex": textura_continuar, "hd": false}
	skin_manager.texturas["pause-retry"] = {"tex": textura_reintentar, "hd": false}
	skin_manager.texturas["pause-back"] = {"tex": textura_salir, "hd": false}
	game.call("aplicar_configuracion_visual")
	if game.get("fondo_pausa_skin").texture != textura_overlay or game.get("fondo_pausa_respaldo").visible:
		push_error("El menú de pausa no aplicó la textura de fondo de la skin")
		quit(1)
		return
	if game.get("fondo_pausa_skin").stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_COVERED:
		push_error("El fondo de la skin no conserva su proporción")
		quit(1)
		return
	if game.get("titulo_pausa").visible or game.get("lbl_mapa_pausa").visible:
		push_error("El diseño original de pausa quedó superpuesto a la skin")
		quit(1)
		return
	if not game.get("panel_visual_pausa").get_theme_stylebox("panel") is StyleBoxEmpty:
		push_error("El panel original quedó visible sobre la skin")
		quit(1)
		return
	var botones_pausa = [
		[game.get("btn_pausa_reanudar"), textura_continuar],
		[game.get("btn_pausa_reintentar"), textura_reintentar],
		[game.get("btn_pausa_salir"), textura_salir]
	]
	for par in botones_pausa:
		var estilo = par[0].get_theme_stylebox("normal")
		if not estilo is StyleBoxTexture or estilo.texture != par[1]:
			push_error("Un botón del menú de pausa no aplicó la textura de la skin")
			quit(1)
			return
	if game.get("btn_pausa_reanudar").custom_minimum_size != Vector2(200, 50):
		push_error("La imagen del botón de pausa se deformó")
		quit(1)
		return

	var textura_boton_ancha = ImageTexture.create_from_image(Image.create(1360, 70, false, Image.FORMAT_RGBA8))
	skin_manager.texturas["pause-continue"] = {"tex": textura_boton_ancha, "hd": false}
	skin_manager.texturas["pause-retry"] = {"tex": textura_boton_ancha, "hd": false}
	skin_manager.texturas["pause-back"] = {"tex": textura_boton_ancha, "hd": false}
	game.call("aplicar_configuracion_visual")
	var ancho_esperado = game.get_viewport_rect().size.x
	var alto_esperado = 70.0 * ancho_esperado / 1360.0
	for boton in [game.get("btn_pausa_reanudar"), game.get("btn_pausa_reintentar"), game.get("btn_pausa_salir")]:
		if (
			not is_equal_approx(boton.custom_minimum_size.x, ancho_esperado)
			or not is_equal_approx(boton.custom_minimum_size.y, alto_esperado)
			or boton.size_flags_horizontal != Control.SIZE_FILL
		):
			push_error("La franja ancha de la skin no se ajustó al ancho del menú de pausa")
			quit(1)
			return

	skin_manager.texturas.erase("pause-overlay")
	skin_manager.texturas.erase("pause-continue")
	skin_manager.texturas.erase("pause-retry")
	skin_manager.texturas.erase("pause-back")
	game.call("aplicar_configuracion_visual")
	if game.get("fondo_pausa_skin").visible or not game.get("fondo_pausa_respaldo").visible:
		push_error("El menú de pausa no restauró el fondo de respaldo")
		quit(1)
		return
	if not game.get("titulo_pausa").visible or not game.get("lbl_mapa_pausa").visible:
		push_error("El diseño de pausa original no se restauró")
		quit(1)
		return
	if game.get("btn_pausa_reanudar").text != "Reanudar (Esc)":
		push_error("El texto del botón no se restauró con el diseño original")
		quit(1)
		return

	skin_manager.offset_global_ms = 35.0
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
		"artista": "Artista de prueba",
		"creador": "Creador de prueba",
		"dificultades": [{
			"offset_id": "dificultad-prueba",
			"version": "Hard",
			"notas": 0,
			"cs": 4.0,
			"ar": 9.0
		}]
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
	if not game.get("controles_offset_mapa").visible or not game.get("lbl_offset_mapa_sel").text.contains("-15 ms"):
		push_error("El offset del mapa no se mostró en el selector antes de jugar")
		quit(1)
		return
	game.call("_ajustar_offset_mapa", 1.0)
	if not is_equal_approx(game.get("offset_mapa_actual_ms"), -14.0):
		push_error("No se pudo ajustar el offset antes de iniciar la partida")
		quit(1)
		return
	game.call("_ajustar_offset_mapa", -1.0)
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
	if game.get("lbl_hud_tecla_1").text != "A\n0" or game.get("lbl_hud_tecla_1").modulate != Color(0.35, 1.0, 0.65):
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
