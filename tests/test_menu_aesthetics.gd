extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _recopilar_botones(nodo: Node, salida: Array[String]):
	if nodo is Button:
		salida.append(nodo.text)
	for hijo in nodo.get_children():
		_recopilar_botones(hijo, salida)

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var viewport_size: Vector2 = game.get_viewport_rect().size
	var menu: Control = game.get("panel_menu_principal")
	if not menu.visible or menu.size.x < viewport_size.x * 0.95 or menu.size.y < viewport_size.y * 0.95:
		push_error("El menú principal no ocupa correctamente el área visible")
		quit(1)
		return
	var botones_menu: Array[String] = []
	_recopilar_botones(menu, botones_menu)
	for accion in ["Jugar solo", "Multijugador", "Descargar mapas", "Ranking y estadísticas", "Perfiles", "Opciones"]:
		var encontrada = false
		for texto in botones_menu:
			if accion in texto:
				encontrada = true
				break
		if not encontrada:
			push_error("Falta la acción de menú: %s" % accion)
			quit(1)
			return

	game.call("mostrar_opciones")
	await process_frame
	var panel_opciones: Control = game.get("panel_opciones")
	var panel_completo: Control = panel_opciones.find_child("PanelOpcionesCompleto", true, false)
	if (
		not panel_opciones.visible
		or panel_completo == null
		or panel_completo.size.x < viewport_size.x * 0.9
		or panel_completo.size.y < viewport_size.y * 0.9
	):
		push_error("La configuración sigue apareciendo como un recuadro flotante")
		quit(1)
		return
	var botones_opciones: Array[String] = []
	_recopilar_botones(panel_opciones, botones_opciones)
	for seccion in ["Controles", "Skin", "Cursor", "Jugabilidad", "Gráficos", "Audio"]:
		if not botones_opciones.has(seccion):
			push_error("Falta la navegación de configuración: %s" % seccion)
			quit(1)
			return

	game.queue_free()
	await process_frame
	print("Menú principal y configuración de pantalla completa: OK")
	quit(0)
