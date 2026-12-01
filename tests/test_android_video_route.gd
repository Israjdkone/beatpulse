extends SceneTree

const AndroidVideoPlayerScript = preload("res://android_video_player.gd")
const VideoManagerScript = preload("res://video_manager.gd")

func _initialize():
	call_deferred("_run")

func _run():
	if not VideoManagerScript.extension_android("background.mp4"):
		push_error("La ruta Android no reconoce MP4")
		quit(1)
		return
	if not VideoManagerScript.extension_android("background.webm"):
		push_error("La ruta Android no reconoce WebM")
		quit(1)
		return
	if not VideoManagerScript.extension_android("background.3gp"):
		push_error("La ruta Android no reconoce 3GP")
		quit(1)
		return
	if not VideoManagerScript.extension_android("background.avi"):
		push_error("La ruta Android debe intentar los contenedores reconocidos por el juego")
		quit(1)
		return
	if VideoManagerScript.extension_android("background.ogv"):
		push_error("Ogg Theora no debe pasar por el decodificador MediaCodec")
		quit(1)
		return

	var player = AndroidVideoPlayerScript.new()
	root.add_child(player)
	await process_frame
	var messages: Array[String] = []
	player.video_error.connect(func(message: String): messages.append(message))
	player.paused = true
	if not player.paused:
		push_error("El reproductor no conservó el estado de pausa")
		quit(1)
		return
	if player.open_video("user://missing.mp4"):
		push_error("La ruta Android aceptó un archivo inexistente")
		quit(1)
		return
	if messages.is_empty() or not messages[0].contains("no está incluido"):
		push_error("La ausencia del plugin Android no se notificó claramente")
		quit(1)
		return

	player.queue_free()
	await process_frame
	print("Ruteo Android de video y error explícito sin plugin: OK")
	quit(0)
