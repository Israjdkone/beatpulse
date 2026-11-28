extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var barra: TextureProgressBar = game.get("barra_vida")
	var skin_manager = game.get("skin_manager")
	skin_manager.cargar_skin("Default")
	game.call("aplicar_configuracion_visual")
	if barra == null or not is_equal_approx(float(barra.value), 100.0):
		push_error("La barra de vida debe iniciar llena")
		quit(1)
		return
	if barra.position.x != 5.0 or barra.position.y != 16.0:
		push_error("La barra de vida debe respetar la posición superior izquierda de osu!")
		quit(1)
		return

	var textura_fondo = ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	var textura_relleno = ImageTexture.create_from_image(Image.create(1000, 200, false, Image.FORMAT_RGBA8))
	var textura_marcador = ImageTexture.create_from_image(Image.create(4, 12, false, Image.FORMAT_RGBA8))
	skin_manager.texturas["scorebar-bg"] = {"tex": textura_fondo, "hd": false}
	skin_manager.texturas["scorebar-colour"] = {"tex": textura_relleno, "hd": true}
	skin_manager.texturas["scorebar-marker"] = {"tex": textura_marcador, "hd": false}
	game.call("aplicar_configuracion_visual")
	if game.get("fondo_barra_vida").texture != textura_fondo:
		push_error("La barra no aplicó la textura de fondo de la skin")
		quit(1)
		return
	if barra.texture_progress == null or barra.texture_progress.get_size() != barra.size:
		push_error("La barra no ajustó la textura de relleno de la skin al tamaño compacto")
		quit(1)
		return
	if barra.size.x > 420.0 or barra.size.y > 20.0:
		push_error("La barra de skin excedió el tamaño compacto esperado: %s" % barra.size)
		quit(1)
		return
	if game.get("marcador_barra_vida").texture != textura_marcador:
		push_error("La barra no aplicó el marcador de la skin")
		quit(1)
		return
	if barra.position.x != 12.0 or barra.position.y != 12.0:
		push_error("La skin con scorebar-marker no respetó su sangría")
		quit(1)
		return
	game.set("vida_hud_mostrada", 15.0)
	game.call("_actualizar_barra_vida")
	if barra.modulate.r < 0.99 or barra.modulate.g >= barra.modulate.r or game.get("marcador_barra_vida").modulate.a != 0.0:
		push_error("La zona crítica de la barra no activó el tinte y ocultado del marcador")
		quit(1)
		return

	skin_manager.cargar_skin("Default")
	game.call("aplicar_configuracion_visual")
	game.set("vida_hud_mostrada", 100.0)
	game.call("_actualizar_barra_vida")
	if barra.texture_progress == null or game.get("fondo_barra_vida").texture == null:
		push_error("La barra no restauró el relleno de respaldo")
		quit(1)
		return

	game.call("_cambiar_vida", -25.0)
	if not is_equal_approx(float(barra.value), 100.0) or not is_equal_approx(float(game.get("vida_actual")), 75.0):
		push_error("El cambio de vida no conservó la animación visual")
		quit(1)
		return
	game.call("_animar_barra_vida", 0.1)
	if not float(barra.value) < 100.0 or not float(barra.value) > 75.0:
		push_error("La barra no bajó suavemente hacia el nuevo valor")
		quit(1)
		return
	game.call("_animar_barra_vida", 1.0)
	if not is_equal_approx(float(barra.value), 75.0):
		push_error("La barra no alcanzó el valor actualizado")
		quit(1)
		return

	game.set("hp_drain_rate", 10.0)
	game.call("_actualizar_vida_por_resultado", "MISS")
	if not is_equal_approx(float(barra.value), 75.0):
		push_error("La penalización por fallo se aplicó visualmente de golpe")
		quit(1)
		return
	game.call("_animar_barra_vida", 0.05)
	if not float(barra.value) < 75.0 or not float(barra.value) > 66.0:
		push_error("La penalización por fallo no se animó")
		quit(1)
		return
	game.call("_animar_barra_vida", 1.0)
	if not is_equal_approx(float(barra.value), 66.0):
		push_error("La barra no reflejó la penalización completa")
		quit(1)
		return

	var periodos: Array[Vector2] = [Vector2(12.0, 18.0)]
	game.set("periodos_descanso", periodos)
	if not game.call("_esta_en_break", 15.0) or game.call("_esta_en_break", 18.0):
		push_error("Los descansos del mapa no se reconocieron correctamente")
		quit(1)
		return

	game.call("_on_spinner_limpiado")
	game.call("_animar_barra_vida", 0.03)
	if not float(barra.value) > 66.0 or not float(barra.value) < 71.0:
		push_error("La recuperación del spinner se mostró de golpe")
		quit(1)
		return
	game.call("_animar_barra_vida", 1.0)
	if not is_equal_approx(float(barra.value), 71.0):
		push_error("Completar el spinner no recuperó vida")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Barra de vida, drenaje y recuperación: OK")
	quit(0)
