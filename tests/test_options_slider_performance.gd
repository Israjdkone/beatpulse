extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.call("mostrar_opciones")

	var slider := _buscar_slider(game.get("panel_opciones"), "Volumen de música")
	if slider == null:
		push_error("No se encontró el slider de volumen de música")
		quit(1)
		return

	var skin_manager = game.get("skin_manager")
	var cambios_config := {"cantidad": 0}
	skin_manager.config_cambiada.connect(func(): cambios_config["cantidad"] += 1)

	slider.value = 0.2
	slider.value = 0.4
	slider.value = 0.6

	var reproductor: AudioStreamPlayer = game.get_node("AudioStreamPlayer")
	var volumen_db := (
		-80.0
		if skin_manager.volumen_musica <= 0.01
		else linear_to_db(skin_manager.volumen_musica)
	)
	if (
		cambios_config["cantidad"] != 0
		or game.get("temporizador_guardado_opciones").is_stopped()
		or not is_equal_approx(reproductor.volume_db, volumen_db)
	):
		push_error("El slider guardó/aplicó toda la configuración en cada cambio")
		quit(1)
		return

	var timer: Timer = game.get("temporizador_guardado_opciones")
	timer.stop()
	game.set("guardado_opciones_pendiente", false)
	slider.emit_signal("drag_started")
	slider.value = 0.8
	if not timer.is_stopped() or cambios_config["cantidad"] != 0:
		push_error("El arrastre del slider programó guardados mientras el mouse seguía presionado")
		quit(1)
		return
	slider.emit_signal("drag_ended", false)
	if timer.is_stopped():
		push_error("El slider no programó el guardado al terminar el arrastre")
		quit(1)
		return
	timer.stop()
	game.set("guardado_opciones_pendiente", false)
	game.queue_free()
	await process_frame
	print("Los sliders actualizan el audio en vivo y difieren el guardado: OK")
	quit(0)

func _buscar_slider(padre: Node, texto: String) -> HSlider:
	for hijo in padre.get_children():
		if hijo is HBoxContainer:
			var etiqueta: Label
			var slider: HSlider
			for control in hijo.get_children():
				if control is Label and etiqueta == null:
					etiqueta = control
				elif control is HSlider:
					slider = control
			if etiqueta != null and etiqueta.text == texto:
				return slider
		var encontrado := _buscar_slider(hijo, texto)
		if encontrado != null:
			return encontrado
	return null
