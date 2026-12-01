extends SceneTree

const JuegoScene = preload("res://juego.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = JuegoScene.instantiate()
	root.add_child(game)
	await process_frame
	var ruta := "user://profile_picker_test_%d.png" % Time.get_ticks_usec()
	var ruta_absoluta := ProjectSettings.globalize_path(ruta)
	var imagen := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	imagen.fill(Color.AQUA)
	if imagen.save_png(ruta_absoluta) != OK:
		push_error("No se pudo crear la imagen temporal para la prueba")
		game.queue_free()
		quit(1)
		return

	game.set("_perfil_para_foto", "perfil-inexistente-para-prueba")
	game.set("_tipo_importacion_android", "image")
	game.call(
		"_on_selector_archivos_android_completado",
		"image",
		JSON.stringify([ruta_absoluta])
	)
	if game.get("_perfil_para_foto") != "":
		push_error("La respuesta del selector de imágenes no se procesó")
		DirAccess.remove_absolute(ruta_absoluta)
		game.queue_free()
		quit(1)
		return
	if FileAccess.file_exists(ruta_absoluta):
		push_error("No se limpió el archivo temporal importado")
		DirAccess.remove_absolute(ruta_absoluta)
		game.queue_free()
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Respuesta del selector Android de foto de perfil: OK")
	quit(0)
