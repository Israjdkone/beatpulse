extends SceneTree

func _initialize():
	call_deferred("_run")


func _run():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	game.call("mostrar_selector_canciones")
	await process_frame
	var scroll_canciones: ScrollContainer = game.get("panel_selector").find_child(
		"SelectorCancionesScroll",
		true,
		false
	)
	var canciones_desplazables := await _verificar_arrastre_tactil(scroll_canciones)
	if not canciones_desplazables:
		push_error("El selector de canciones debe desplazarse con gestos táctiles")
		quit(1)
		return

	game.call("mostrar_opciones")
	await process_frame
	var scroll_opciones: ScrollContainer = game.get("panel_opciones").find_child(
		"OpcionesScroll",
		true,
		false
	)
	var opciones_desplazables := await _verificar_arrastre_tactil(scroll_opciones)
	if not opciones_desplazables:
		push_error("El menú de opciones debe desplazarse con gestos táctiles")
		quit(1)
		return

	game.call("mostrar_multijugador")

	var scroll: ScrollContainer = game.get("panel_multijugador").find_child(
		"ContenidoSalaMJ",
		true,
		false
	)
	if scroll == null:
		push_error("No se encontró el área desplazable del menú multijugador")
		quit(1)
		return
	var contenido := scroll.get_child(0) as Control
	contenido.custom_minimum_size.y = 1400
	await process_frame
	if scroll.get_v_scroll_bar().max_value <= 0.0:
		push_error("El menú multijugador de prueba no tiene contenido desplazable")
		quit(1)
		return

	var toque := InputEventScreenTouch.new()
	toque.index = 0
	toque.pressed = true
	scroll.gui_input.emit(toque)
	var arrastre := InputEventScreenDrag.new()
	arrastre.index = 0
	arrastre.relative = Vector2(0, -100)
	scroll.gui_input.emit(arrastre)
	if scroll.scroll_vertical <= 0:
		push_error("El gesto táctil no desplazó el menú multijugador")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Desplazamiento táctil de menús: OK")
	quit(0)


func _verificar_arrastre_tactil(scroll: ScrollContainer) -> bool:
	if scroll == null:
		return false
	var contenido := scroll.get_child(0) as Control
	contenido.custom_minimum_size.y = 1400
	await process_frame
	if scroll.get_v_scroll_bar().max_value <= 0.0:
		return false

	var toque := InputEventScreenTouch.new()
	toque.index = 0
	toque.pressed = true
	scroll.gui_input.emit(toque)
	var arrastre := InputEventScreenDrag.new()
	arrastre.index = 0
	arrastre.relative = Vector2(0, -100)
	scroll.gui_input.emit(arrastre)
	var desplazado := scroll.scroll_vertical > 0
	var soltar := InputEventScreenTouch.new()
	soltar.index = 0
	soltar.pressed = false
	scroll.gui_input.emit(soltar)
	return desplazado
