extends SceneTree

func _initialize():
	call_deferred("_run")

func _run():
	if ProjectSettings.get_setting("application/config/quit_on_go_back", true):
		push_error("El botón Atrás del sistema no debe cerrar la aplicación")
		quit(1)
		return

	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.call("mostrar_multijugador")
	game.call("_notification", Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	if not game.get("panel_menu_principal").visible:
		push_error("Atrás debe volver al menú principal desde el lobby")
		quit(1)
		return
	game.queue_free()
	await process_frame
	print("Botón Atrás y navegación interna: OK")
	quit(0)
