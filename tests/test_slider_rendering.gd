extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var nota = load("res://nota.tscn").instantiate()
	nota.es_slider = true
	nota.radio = 36.0
	nota.puntos_slider = PackedVector2Array([
		Vector2.ZERO,
		Vector2(100, 30),
		Vector2(180, 90)
	])
	root.add_child(nota)
	await process_frame

	var grupo: CanvasGroup = nota.get("grupo_slider")
	if grupo == null or grupo.get_child_count() != 1:
		push_error("No se creó el grupo de render del slider")
		quit(1)
		return
	var cuerpo = grupo.get_child(0)
	if cuerpo.get_child_count() != 3:
		push_error("El slider no usa las tres capas de trazo")
		quit(1)
		return
	for trazo in cuerpo.get_children():
		if not trazo is Line2D or not trazo.antialiased:
			push_error("Una capa del slider no usa Line2D antialias")
			quit(1)
			return
		if trazo.joint_mode != Line2D.LINE_JOINT_ROUND:
			push_error("El slider tiene uniones angulares")
			quit(1)
			return

	nota.queue_free()
	await process_frame
	print("Render suave de sliders: OK")
	quit(0)
