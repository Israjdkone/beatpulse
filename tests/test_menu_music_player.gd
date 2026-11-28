extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _crear_mapa(titulo: String, artista: String) -> Dictionary:
	return {
		"ruta": "",
		"titulo": titulo,
		"artista": artista,
		"creador": "Test",
		"preview_ms": 0,
		"dificultades": [{
			"archivo": "",
			"offset_id": "",
			"version": "Normal",
			"notas": 1,
			"cs": 4.0,
			"ar": 5.0
		}]
	}

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var menu: Control = game.get("panel_menu_principal")
	var contenedor_reproductor: Control = menu.find_child("ReproductorMusicaMenu", true, false)
	var etiqueta: Label = menu.find_child("CancionReproduciendose", true, false)
	var boton_anterior: Button = menu.find_child("CancionAnterior", true, false)
	var boton_play: Button = menu.find_child("ReproducirPausar", true, false)
	var boton_siguiente: Button = menu.find_child("CancionSiguiente", true, false)
	if (
		contenedor_reproductor == null
		or etiqueta == null
		or boton_anterior == null
		or boton_play == null
		or boton_siguiente == null
	):
		push_error("Falta algún control del reproductor de música del menú")
		quit(1)
		return
	var centro_x = contenedor_reproductor.get_global_rect().get_center().x
	if absf(centro_x - game.get_viewport_rect().size.x * 0.5) > 100.0:
		push_error("El reproductor de música no está centrado en la barra superior")
		quit(1)
		return

	var reproductor: AudioStreamPlayer = game.get_node("AudioStreamPlayer")
	reproductor.stop()
	reproductor.stream = null
	game.set("biblioteca_mapas", [])
	game.set("indice_mapa_sel", -1)
	game.call("_actualizar_reproductor_menu")
	if etiqueta.text != "No hay canciones cargadas" or not boton_play.disabled:
		push_error("El reproductor no refleja correctamente una biblioteca vacía")
		quit(1)
		return

	game.set("biblioteca_mapas", [
		_crear_mapa("Tema A", "Artista A"),
		_crear_mapa("Tema B", "Artista B")
	])
	game.set("indice_mapa_sel", 0)
	game.set("ruta_audio_preview", "")
	game.call("_actualizar_reproductor_menu")
	if etiqueta.text != "Artista A - Tema A":
		push_error("El reproductor no muestra artista y canción en el formato solicitado")
		quit(1)
		return

	boton_siguiente.pressed.emit()
	if game.get("indice_mapa_sel") != 1 or etiqueta.text != "Artista B - Tema B":
		push_error("El botón siguiente no cambia a la canción siguiente")
		quit(1)
		return
	boton_siguiente.pressed.emit()
	if game.get("indice_mapa_sel") != 0:
		push_error("La navegación siguiente no vuelve al inicio de la lista")
		quit(1)
		return
	boton_anterior.pressed.emit()
	if game.get("indice_mapa_sel") != 1:
		push_error("La navegación anterior no vuelve al final de la lista")
		quit(1)
		return

	var audio = AudioStreamWAV.new()
	audio.mix_rate = 8000
	audio.format = AudioStreamWAV.FORMAT_8_BITS
	audio.data.resize(800)
	reproductor.stream = audio
	reproductor.play()
	await process_frame
	game.call("_actualizar_reproductor_menu")
	boton_play.pressed.emit()
	if not game.get("preview_menu_pausado") or not reproductor.stream_paused or boton_play.text != "▶":
		push_error("Pausa incorrecta: estado=%s, stream=%s, icono=%s, deshabilitado=%s" % [
			game.get("preview_menu_pausado"),
			reproductor.stream_paused,
			boton_play.text,
			boton_play.disabled
		])
		quit(1)
		return
	boton_play.pressed.emit()
	if game.get("preview_menu_pausado") or reproductor.stream_paused or boton_play.text != "Ⅱ":
		push_error("El control no reanuda la canción ni actualiza su icono")
		quit(1)
		return

	reproductor.stop()
	game.queue_free()
	await process_frame
	print("Reproductor de música del menú: OK")
	quit(0)
