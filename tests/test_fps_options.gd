extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var fps_max_previo = Engine.max_fps
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var selector: OptionButton = game.get("selector_fps")
	var skin_manager = game.get("skin_manager")
	if selector == null or selector.item_count != 10:
		push_error("No se mostraron todas las opciones de FPS")
		quit(1)
		return
	var modos_disponibles: Array[String] = []
	for indice in range(selector.item_count):
		modos_disponibles.append(selector.get_item_metadata(indice))
	for modo_requerido in ["vsync", "unlimited", "60", "120", "144", "240"]:
		if not modos_disponibles.has(modo_requerido):
			push_error("Falta la opción de FPS: %s" % modo_requerido)
			quit(1)
			return
	var modo_seleccionado: String = selector.get_item_metadata(selector.selected)
	if modo_seleccionado != skin_manager.modo_fps:
		push_error("La opción visible no coincide con el modo de FPS guardado")
		quit(1)
		return

	skin_manager.modo_fps = "120"
	skin_manager.call("aplicar_modo_fps")
	if Engine.max_fps != 120:
		push_error("El límite seleccionado de 120 FPS no se aplicó")
		quit(1)
		return

	skin_manager.modo_fps = "unlimited"
	skin_manager.call("aplicar_modo_fps")
	if Engine.max_fps != 0:
		push_error("El modo ilimitado no quitó el límite de FPS")
		quit(1)
		return

	game.queue_free()
	await process_frame
	Engine.max_fps = fps_max_previo
	print("Opciones de FPS y aplicación del límite: OK")
	quit(0)
