extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var fps_max_previo = Engine.max_fps
	var vsync_previo := DisplayServer.VSYNC_ENABLED
	if DisplayServer.get_name() != "headless":
		vsync_previo = DisplayServer.window_get_vsync_mode()
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var selector: OptionButton = game.get("selector_fps")
	var selector_vsync: OptionButton = game.get("selector_vsync")
	var skin_manager = game.get("skin_manager")
	if selector == null or selector.item_count != 9:
		push_error("No se mostraron todas las opciones de FPS")
		quit(1)
		return
	if selector_vsync == null or selector_vsync.item_count != 3:
		push_error("VSync, Mailbox y Desactivado deben tener un control independiente del límite de FPS")
		quit(1)
		return
	var modos_vsync: Array = []
	for indice in range(selector_vsync.item_count):
		modos_vsync.append(selector_vsync.get_item_metadata(indice))
	for modo_requerido in ["enabled", "mailbox", "disabled"]:
		if not modos_vsync.has(modo_requerido):
			push_error("Falta el modo de presentación: %s" % modo_requerido)
			quit(1)
			return
	if selector_vsync.get_item_metadata(selector_vsync.selected) != skin_manager.modo_vsync:
		push_error("La opción visible no coincide con el modo de presentación guardado")
		quit(1)
		return
	var modos_disponibles: Array[String] = []
	for indice in range(selector.item_count):
		modos_disponibles.append(selector.get_item_metadata(indice))
	for modo_requerido in ["unlimited", "60", "120", "144", "240", "360"]:
		if not modos_disponibles.has(modo_requerido):
			push_error("Falta la opción de FPS: %s" % modo_requerido)
			quit(1)
			return
	if modos_disponibles.has("vsync"):
		push_error("VSync no debe aparecer como límite de FPS")
		quit(1)
		return
	var modo_seleccionado: String = selector.get_item_metadata(selector.selected)
	if modo_seleccionado != skin_manager.modo_fps:
		push_error("La opción visible no coincide con el modo de FPS guardado")
		quit(1)
		return

	skin_manager.modo_fps = "360"
	skin_manager.modo_vsync = "disabled"
	skin_manager.call("aplicar_modo_fps")
	if Engine.max_fps != 360:
		push_error("El límite seleccionado de 360 FPS no se aplicó")
		quit(1)
		return
	if DisplayServer.get_name() != "headless":
		if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
			push_error("El modo Desactivado debe solicitar VSync apagado")
			quit(1)
			return

	skin_manager.modo_vsync = "enabled"
	skin_manager.call("aplicar_modo_fps")
	if Engine.max_fps != 360:
		push_error("Cambiar VSync no debe modificar el límite de FPS seleccionado")
		quit(1)
		return
	if DisplayServer.get_name() != "headless":
		if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_ENABLED:
			push_error("VSync debe seguir la frecuencia de actualización de la pantalla")
			quit(1)
			return
	skin_manager.modo_vsync = "mailbox"
	skin_manager.call("aplicar_modo_fps")
	if Engine.max_fps != 360:
		push_error("Mailbox no debe modificar el límite de FPS seleccionado")
		quit(1)
		return
	if DisplayServer.get_name() != "headless":
		if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_MAILBOX:
			push_error("El modo Mailbox no se aplicó")
			quit(1)
			return

	skin_manager.modo_fps = "60"
	skin_manager.modo_vsync = "disabled"
	skin_manager.call("aplicar_modo_fps")
	if Engine.max_fps != 60:
		push_error("El límite de 60 FPS debe ser independiente de VSync")
		quit(1)
		return

	skin_manager.modo_fps = "unlimited"
	skin_manager.modo_vsync = "mailbox"
	skin_manager.call("aplicar_modo_fps")
	if Engine.max_fps != 0:
		push_error("El modo ilimitado no quitó el límite de FPS")
		quit(1)
		return

	game.queue_free()
	await process_frame
	Engine.max_fps = fps_max_previo
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(vsync_previo)
	print("Opciones de FPS y aplicación del límite: OK")
	quit(0)
