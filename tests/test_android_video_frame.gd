extends SceneTree

const AndroidVideoPlayerScript = preload("res://android_video_player.gd")

func _initialize():
	call_deferred("_run")

func _run():
	var player = AndroidVideoPlayerScript.new()
	root.add_child(player)
	await process_frame

	var errors: Array[String] = []
	player.video_error.connect(func(message: String): errors.append(message))
	var frame := PackedByteArray()
	frame.resize(16)
	frame.encode_u32(0, 2)
	frame.encode_u32(4, 1)
	frame[8] = 255
	frame[9] = 0
	frame[10] = 0
	frame[11] = 255
	frame[12] = 0
	frame[13] = 255
	frame[14] = 0
	frame[15] = 255
	player.call("_aplicar_snapshot", 1, frame)
	if player.texture == null or player.texture.get_size() != Vector2(2, 1):
		push_error("No se creó la textura desde el frame RGBA empaquetado")
		quit(1)
		return
	var pixels: Image = player.texture.get_image()
	if pixels.get_pixel(0, 0) != Color.RED or pixels.get_pixel(1, 0) != Color.GREEN:
		push_error("La textura del frame no conservó sus píxeles RGBA")
		quit(1)
		return

	var incomplete := PackedByteArray()
	incomplete.resize(12)
	incomplete.encode_u32(0, 2)
	incomplete.encode_u32(4, 1)
	player.call("_aplicar_snapshot", 2, incomplete)
	if errors.size() != 1 or not errors[0].contains("Frame Android inválido"):
		push_error("Un frame truncado no produjo un diagnóstico explícito")
		quit(1)
		return

	player.queue_free()
	await process_frame
	print("Textura Android desde snapshot atómico y diagnóstico de frame truncado: OK")
	quit(0)
