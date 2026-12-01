extends SceneTree

const FollowPoints = preload("res://follow_points.gd")

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var guias := FollowPoints.new()
	var notas := [
		{"pos": Vector2(40, 100), "tiempo": 1.0, "es_spinner": false, "es_slider": false, "combo_set_id": 0},
		{"pos": Vector2(180, 100), "tiempo": 2.0, "es_spinner": false, "es_slider": true, "combo_set_id": 0,
			"duracion": 0.5, "repeticiones": 1, "puntos": PackedVector2Array([Vector2.ZERO, Vector2(40, 0)])},
		{"pos": Vector2(300, 100), "tiempo": 3.0, "es_spinner": false, "es_slider": false, "combo_set_id": 0},
		{"pos": Vector2(400, 100), "tiempo": 4.0, "es_spinner": false, "es_slider": false, "combo_set_id": 1},
		{"pos": Vector2(450, 100), "tiempo": 5.0, "es_spinner": true, "es_slider": false, "combo_set_id": 1}
	]
	guias.configurar(notas, 1.0, 10.0, 1.0, null)
	if guias.segmentos.size() != 2 or guias.segmentos[1]["origen"] != Vector2(220, 100):
		push_error("Las guías deben respetar combos, spinners y el final del slider")
		quit(1)
		return
	notas[1]["repeticiones"] = 2
	guias.configurar(notas, 1.0, 10.0, 1.0, null)
	if guias.segmentos[1]["origen"] != Vector2(180, 100):
		push_error("Un slider de ida y vuelta debe conectar desde su cabeza")
		quit(1)
		return
	if DisplayServer.get_name() != "headless":
		var viewport := SubViewport.new()
		viewport.size = Vector2i(500, 200)
		viewport.transparent_bg = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		viewport.add_child(guias)
		await process_frame
		guias.actualizar(0.5)
		await process_frame
		await RenderingServer.frame_post_draw
		var imagen := viewport.get_texture().get_image()
		if imagen.get_pixel(56, 100).a < 0.5:
			push_error("Las guías deben dibujarse entre notas visibles")
			quit(1)
			return
		var skin := SkinManager.new()
		var rojo := Image.create(12, 8, false, Image.FORMAT_RGBA8)
		rojo.fill(Color.RED)
		var verde := Image.create(12, 8, false, Image.FORMAT_RGBA8)
		verde.fill(Color.GREEN)
		skin.frames_followpoint.append({"tex": ImageTexture.create_from_image(rojo), "hd": false})
		skin.frames_followpoint.append({"tex": ImageTexture.create_from_image(verde), "hd": false})
		skin.skin_animation_framerate = 4.0
		guias.configurar(notas, 1.0, 10.0, 1.0, skin)
		guias.actualizar(0.3)
		await process_frame
		await RenderingServer.frame_post_draw
		imagen = viewport.get_texture().get_image()
		if imagen.get_pixel(56, 100).g < 0.6 or imagen.get_pixel(56, 100).r > 0.1:
			push_error("Las guías deben usar el fotograma animado de la skin")
			quit(1)
			return
		skin.free()
		guias.actualizar(4.0)
		await process_frame
		await RenderingServer.frame_post_draw
		imagen = viewport.get_texture().get_image()
		if imagen.get_pixel(56, 100).a > 0.01:
			push_error("Las guías antiguas deben desaparecer")
			quit(1)
			return
		viewport.queue_free()
	else:
		guias.free()
	await process_frame
	print("Guías entre notas y extremos de sliders: OK")
	quit(0)
