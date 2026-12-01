extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	game.set("ranking_manager", null)
	game.set("perfil_manager", null)
	var skin_manager = game.get("skin_manager")
	var player: AudioStreamPlayer = game.get("reproductor_derrota")
	var sonido_respaldo = game.get("sonido_derrota_sintetico")
	skin_manager.failsound = null
	game.call("aplicar_configuracion_visual")
	if sonido_respaldo == null or player.stream != sonido_respaldo:
		push_error("No se creó el sonido de derrota de respaldo")
		quit(1)
		return

	var musica = AudioStreamWAV.new()
	musica.format = AudioStreamWAV.FORMAT_16_BITS
	musica.mix_rate = 44100
	var muestras_musica = PackedByteArray()
	muestras_musica.resize(44100 * 2 * 5)
	musica.data = muestras_musica
	var reproductor_musica: AudioStreamPlayer = game.get_node("AudioStreamPlayer")
	reproductor_musica.stream = musica
	reproductor_musica.play()

	var sonido_skin = AudioStreamWAV.new()
	sonido_skin.format = AudioStreamWAV.FORMAT_16_BITS
	sonido_skin.mix_rate = 44100
	var samples = PackedByteArray()
	samples.resize(44100 * 2 * 5)
	sonido_skin.data = samples
	var textura_fallo = ImageTexture.create_from_image(Image.create(16, 8, false, Image.FORMAT_RGBA8))
	var textura_seccion = ImageTexture.create_from_image(Image.create(12, 4, false, Image.FORMAT_RGBA8))
	var textura_reintentar = ImageTexture.create_from_image(Image.create(1360, 70, false, Image.FORMAT_RGBA8))
	var textura_volver = ImageTexture.create_from_image(Image.create(1360, 70, false, Image.FORMAT_RGBA8))
	skin_manager.failsound = sonido_skin
	skin_manager.texturas["fail-background"] = {"tex": textura_fallo, "hd": false}
	skin_manager.texturas["section-fail"] = {"tex": textura_seccion, "hd": false}
	skin_manager.texturas["pause-retry"] = {"tex": textura_reintentar, "hd": false}
	skin_manager.texturas["pause-back"] = {"tex": textura_volver, "hd": false}
	game.call("aplicar_configuracion_visual")
	if player.stream != sonido_skin:
		push_error("No se seleccionó el sonido de fallo de la skin activa")
		quit(1)
		return
	if (
		game.get("fondo_derrota_skin").texture != null
		or game.get("fondo_derrota_skin").visible
		or game.get("imagen_derrota_skin").texture != null
		or game.get("imagen_derrota_skin").visible
		or game.get("lbl_derrota").visible
	):
		push_error("La animación de derrota debe ocultar las imágenes PASS/FAIL")
		quit(1)
		return

	game.set("jugando", true)
	game.call("_mostrar_evento_descanso", "fail")
	var nota_transicion := Node2D.new()
	nota_transicion.position = Vector2(100.0, 100.0)
	game.get("contenedor_notas").add_child(nota_transicion)
	game.call("_cambiar_vida", -100.0)
	game.call("_pausar_juego")
	if game.get("pausa_activa") or game.get("panel_pausa").visible:
		push_error("La pausa apareció mientras la derrota estaba pendiente")
		quit(1)
		return
	await process_frame
	await process_frame
	if not game.get("partida_terminada") or not game.get("partida_perdida"):
		push_error("La partida no terminó al llegar a cero de vida")
		quit(1)
		return
	await create_timer(0.4).timeout
	if not reproductor_musica.playing or reproductor_musica.pitch_scale >= 0.98:
		push_error("La música no siguió reproduciéndose ralentizada durante la derrota")
		quit(1)
		return
	if (
		game.get("panel_derrota").visible
		or game.get("imagen_derrota_skin").visible
		or game.get("lbl_derrota").visible
		or game.get("panel_resultados").visible
	):
		push_error("La derrota mostró un evento PASS/FAIL en lugar de la transición de notas")
		quit(1)
		return
	if nota_transicion.position.y <= 100.0 or nota_transicion.modulate.a >= 1.0:
		push_error("Las notas no cayeron y se desvanecieron durante la derrota")
		quit(1)
		return
	if game.get("contenedor_evento_descanso").visible:
		push_error("El evento PASS/FAIL de una pausa siguió visible durante la derrota")
		quit(1)
		return
	if player.stream != sonido_skin:
		push_error("La derrota no mantuvo el sonido de la skin activa")
		quit(1)
		return
	if not player.playing:
		push_error("El sonido de derrota no se reprodujo")
		quit(1)
		return

	await create_timer(1.1).timeout
	if not reproductor_musica.playing or game.get("panel_resultados").visible:
		push_error("La transición dramática terminó antes de tiempo")
		quit(1)
		return
	if reproductor_musica.pitch_scale >= 0.6:
		push_error("La música no llegó a ralentizarse durante la transición")
		quit(1)
		return

	await create_timer(0.5).timeout
	if game.get("panel_derrota").visible or not game.get("panel_resultados").visible:
		push_error("La animación de derrota no terminó mostrando los resultados")
		quit(1)
		return
	if not game.get("lbl_res_titulo").text.begins_with("¡DERROTA!"):
		push_error("Los resultados no indicaron que la partida se perdió")
		quit(1)
		return
	if not game.get("fondo_resultados_skin").visible or game.get("fondo_resultados_skin").texture != textura_fallo:
		push_error("El menú final de derrota no usó el fondo de la skin activa")
		quit(1)
		return
	if not player.playing:
		push_error("El sonido de derrota se detuvo antes de que el jugador reintentara o saliera")
		quit(1)
		return
	if game.get("centro_resultados").visible or not game.get("acciones_fallo_skin").visible:
		push_error("El panel genérico se superpuso sobre el menú de derrota de la skin")
		quit(1)
		return
	if not game.get("parche_continue_fallo").visible:
		push_error("La opción Continue decorativa no se sustituyó por opciones accionables")
		quit(1)
		return
	if game.get("btn_res_ranking").visible:
		push_error("El menú de derrota no ocultó la acción ajena al flujo de fallo")
		quit(1)
		return
	var estilo_reintentar = game.get("btn_fallo_skin_reintentar").get_theme_stylebox("normal")
	var estilo_volver = game.get("btn_fallo_skin_volver").get_theme_stylebox("normal")
	if (
		not estilo_reintentar is StyleBoxTexture
		or estilo_reintentar.texture != textura_reintentar
		or not estilo_volver is StyleBoxTexture
		or estilo_volver.texture != textura_volver
	):
		push_error("Los botones del menú de derrota no usaron la skin activa")
		quit(1)
		return
	for boton in [game.get("btn_fallo_skin_reintentar"), game.get("btn_fallo_skin_volver")]:
		if boton.custom_minimum_size.y < 40.0 or boton.anchor_left != 0.0 or boton.anchor_right != 1.0:
			push_error("El botón ancho de la skin no se ajustó al ancho del menú de derrota")
			quit(1)
			return

	game.get("btn_fallo_skin_reintentar").emit_signal("pressed")
	if player.playing:
		push_error("El sonido de derrota siguió reproduciéndose al reintentar")
		quit(1)
		return
	player.play()
	game.call("volver_al_menu")
	if player.playing:
		push_error("El sonido de derrota siguió reproduciéndose al salir del nivel")
		quit(1)
		return

	skin_manager.failsound = null
	game.call("aplicar_configuracion_visual")
	if player.stream != sonido_respaldo:
		push_error("No se restauró el sonido de derrota de respaldo")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Derrota, animación y sonido de skin/respaldo: OK")
	quit(0)
