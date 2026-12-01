extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	if DisplayServer.get_name() == "headless":
		print("Prueba de FPS fullscreen omitida: no hay pantalla conectada.")
		quit(0)
		return

	var fps_max_previo := Engine.max_fps
	var vsync_previo := DisplayServer.window_get_vsync_mode()
	var modo_ventana_previo := DisplayServer.window_get_mode()
	var tamano_ventana_previo := DisplayServer.window_get_size()
	var posicion_ventana_previa := DisplayServer.window_get_position()
	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame

	var administrador = juego.get("skin_manager")
	administrador.modo_fps = "360"
	administrador.modo_vsync = "mailbox"
	administrador.pantalla_completa = true
	administrador.call("aplicar_modo_pantalla")
	administrador.call("aplicar_modo_fps")
	await create_timer(0.5).timeout

	var inicio_usec := Time.get_ticks_usec()
	var frames := 0
	while Time.get_ticks_usec() - inicio_usec < 1_500_000:
		await process_frame
		frames += 1
	var duracion_segundos := float(Time.get_ticks_usec() - inicio_usec) / 1_000_000.0
	var fps_medido := float(frames) / duracion_segundos
	var hz_monitor := DisplayServer.screen_get_refresh_rate()
	var vsync_real := DisplayServer.window_get_vsync_mode()
	var fps_max_real := Engine.max_fps
	var modo_fullscreen_real := DisplayServer.window_get_mode()

	juego.queue_free()
	await process_frame
	DisplayServer.window_set_mode(modo_ventana_previo)
	if modo_ventana_previo == DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_size(tamano_ventana_previo)
		DisplayServer.window_set_position(posicion_ventana_previa)
	DisplayServer.window_set_vsync_mode(vsync_previo)
	Engine.max_fps = fps_max_previo

	print("Backend %s, fullscreen FPS %.1f, monitor %.1f Hz, VSync=%d, max_fps=%d" % [
		DisplayServer.get_name(),
		fps_medido,
		hz_monitor,
		vsync_real,
		fps_max_real
	])
	if vsync_real != DisplayServer.VSYNC_MAILBOX:
		push_error("La ventana fullscreen no aplicó el modo Mailbox")
		quit(1)
		return
	if fps_max_real != 360 or modo_fullscreen_real != DisplayServer.WINDOW_MODE_FULLSCREEN:
		push_error("No se aplicó el modo fullscreen de 360 FPS")
		quit(1)
		return
	if hz_monitor > 0.0 and fps_medido <= hz_monitor * 1.05:
		push_error("Fullscreen sigue limitado cerca de la frecuencia del monitor")
		quit(1)
		return
	print("Mailbox permite superar la frecuencia del monitor en fullscreen: OK")
	quit(0)
