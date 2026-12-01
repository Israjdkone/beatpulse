extends SceneTree

func _initialize():
	call_deferred("_run")

func _run():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var image := Image.create(4, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.6, 0.9, 1.0))
	var route := "user://background_render_test_%d.osz" % Time.get_ticks_usec()
	var skin_background := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	skin_background.fill(Color.GRAY)
	var skin_texture := ImageTexture.create_from_image(skin_background)
	game.get("fondo_menu_skin").texture = skin_texture
	game.get("fondo_menu_skin").visible = true
	game.get("fondo_selector_skin").texture = skin_texture
	game.get("fondo_selector_skin").visible = true
	var packer := ZIPPacker.new()
	if packer.open(route) != OK:
		push_error("No se pudo crear el mapa temporal con fondo")
		quit(1)
		return
	packer.start_file("map.osu")
	packer.write_file("""osu file format v14
[Events]
0,0,"assets/background.png",0,0
""".to_utf8_buffer())
	packer.close_file()
	packer.start_file("assets/background.png")
	packer.write_file(image.save_png_to_buffer())
	packer.close_file()
	packer.close()

	game.call("cargar_fondo_desde_osz", route, "map.osu")
	var background: Sprite2D = game.get("fondo_sprite")
	if game.get("fondo_selector_skin").visible or game.get("fondo_menu_skin").visible:
		push_error("El fondo de skin tapa el fondo propio del mapa en los menús")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		game.queue_free()
		quit(1)
		return
	if background.texture == null or background.texture.get_size() != Vector2(4, 2):
		push_error("No se cargó el fondo con una ruta interna del .osz")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		quit(1)
		return
	var pixel := background.texture.get_image().get_pixel(0, 0)
	if (
		absf(pixel.r - 0.2) > 1.0 / 255.0
		or absf(pixel.g - 0.6) > 1.0 / 255.0
		or absf(pixel.b - 0.9) > 1.0 / 255.0
		or pixel.a < 0.99
	):
		push_error("El fondo cargado no conservó los datos de imagen")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		quit(1)
		return

	background.texture = null
	game.set("video_activo", true)
	game.call("_actualizar_fondo_selector")
	if game.get("fondo_selector_skin").visible or game.get("fondo_menu_skin").visible:
		push_error("El fondo de skin tapa el video del mapa en los menús")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		game.queue_free()
		quit(1)
		return

	game.set("video_activo", false)
	game.call("_actualizar_fondo_selector")
	if not game.get("fondo_menu_skin").visible or not game.get("fondo_selector_skin").visible:
		push_error("Sin fondo de mapa, los menús deben recuperar el fondo de la skin")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		game.queue_free()
		quit(1)
		return

	DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
	game.queue_free()
	await process_frame
	print("Carga de imagen de fondo desde ruta interna de OSZ: OK")
	quit(0)
