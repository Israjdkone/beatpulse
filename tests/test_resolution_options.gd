extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var selector: OptionButton = game.get("selector_resolucion")
	var skin_manager = game.get("skin_manager")
	if selector == null or selector.item_count == 0:
		push_error("No se mostraron las resoluciones disponibles")
		quit(1)
		return

	var resolucion_actual: Vector2i = skin_manager.resolucion_ventana
	var encontro_actual = false
	var area_previa = 0
	for indice in range(selector.item_count):
		var resolucion: Variant = selector.get_item_metadata(indice)
		if not resolucion is Vector2i or resolucion.x <= 0 or resolucion.y <= 0:
			push_error("La lista contiene una resolución inválida")
			quit(1)
			return
		var area = resolucion.x * resolucion.y
		if area < area_previa:
			push_error("Las resoluciones no están ordenadas de menor a mayor")
			quit(1)
			return
		area_previa = area
		if resolucion == resolucion_actual:
			encontro_actual = true
	if not encontro_actual:
		push_error("La resolución guardada no aparece seleccionable")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Opciones de resolución y selección actual: OK")
	quit(0)
