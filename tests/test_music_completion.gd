extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set("notas_pendientes", [])
	game.get("skin_manager").offset_global_ms = 0.0
	game.set("offset_mapa_actual_ms", 0.0)

	var stream = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 11025
	var samples = PackedByteArray()
	samples.resize(11025 * 2 * 90)
	stream.data = samples
	var reproductor: AudioStreamPlayer = game.get_node("AudioStreamPlayer")
	reproductor.stream = stream

	game.set("video_activo", false)
	game.set("tiempo_fin_ultima_nota", 85.0)
	game.call("_configurar_finalizacion_mapa")
	game.set("notas_pendientes", [{"tiempo": 85.0}])
	game.set("indice_nota_pendiente", 0)
	if game.call("_debe_finalizar_mapa", 90.0, true, true):
		push_error("La partida terminó mientras todavía había notas pendientes")
		quit(1)
		return
	game.set("indice_nota_pendiente", 1)
	if not game.call("_debe_finalizar_mapa", 90.0, true, true):
		push_error("La partida no terminó después de procesar todas las notas")
		quit(1)
		return
	game.set("notas_pendientes", [])
	game.set("indice_nota_pendiente", 0)
	if not game.get("esperar_fin_medios_natural") or not is_equal_approx(float(game.get("tiempo_fin_mapa")), 90.0):
		push_error("No se dejó terminar el audio cuando quedaban 5 segundos")
		quit(1)
		return
	game.set("tiempo_jugado_seg", 85.0)
	if game.call("_debe_finalizar_mapa", 85.0, false):
		push_error("La partida terminó inmediatamente después de la última nota")
		quit(1)
		return
	if game.call("_debe_finalizar_mapa", 90.0, false):
		push_error("La partida mostró resultados antes de que terminara el audio")
		quit(1)
		return
	if game.call("_debe_finalizar_mapa", 89.8, true, true):
		push_error("La partida terminó antes de alcanzar la duración del audio")
		quit(1)
		return
	if game.call("_debe_finalizar_mapa", 90.0, true, false):
		push_error("La partida terminó antes de que acabara el video")
		quit(1)
		return
	if not game.call("_debe_finalizar_mapa", 90.0, true, true):
		push_error("La partida no terminó al concluir el audio cercano al final del mapa")
		quit(1)
		return

	var audio_largo = PackedByteArray()
	audio_largo.resize(11025 * 2 * 180)
	stream.data = audio_largo
	game.set("tiempo_fin_ultima_nota", 90.0)
	game.call("_configurar_finalizacion_mapa")
	if (
		game.get("esperar_fin_medios_natural")
		or not game.get("continuar_media_en_resultados")
		or not is_equal_approx(float(game.get("tiempo_fin_mapa")), 92.5)
	):
		push_error("No se acortó la espera cuando el audio tenía un outro largo")
		quit(1)
		return

	game.set("tiempo_fin_ultima_nota", 120.0)
	game.call("_configurar_finalizacion_mapa")
	if not is_equal_approx(float(game.get("tiempo_fin_mapa")), 122.5):
		push_error("La espera no se ajustó al último objeto de una canción de 3 minutos")
		quit(1)
		return
	game.set("tiempo_jugado_seg", 122.0)
	if game.call("_debe_finalizar_mapa", 122.0, false):
		push_error("La partida terminó antes de completar los últimos objetos")
		quit(1)
		return
	if not game.call("_debe_finalizar_mapa", 122.5, false):
		push_error("La partida no terminó después de completarse la última nota")
		quit(1)
		return

	var nota_activa = Node2D.new()
	game.get("contenedor_notas").add_child(nota_activa)
	if game.call("_debe_finalizar_mapa", 123.0, false):
		push_error("La partida terminó mientras todavía había una nota activa")
		quit(1)
		return
	nota_activa.queue_free()
	await process_frame

	game.set("jugando", true)
	game.set("musica_iniciada", true)
	game.set("tiempo_fin_ultima_nota", 120.0)
	game.set("tiempo_fin_mapa", 122.5)
	game.set("esperar_fin_medios_natural", false)
	game.set("continuar_media_en_resultados", true)
	game.set("tiempo_jugado_seg", 120.0)
	reproductor.stop()
	game.call("_process", 0.25)
	if game.get("tiempo_jugado_seg") < 120.24:
		push_error("El reloj del mapa se congeló al acabar el audio antes que el mapa")
		quit(1)
		return

	stream.mix_rate = 44100
	var samples_cortos = PackedByteArray()
	samples_cortos.resize(44100 * 2 * 4)
	stream.data = samples_cortos
	reproductor.play(0.0)
	game.set("video_activo", true)
	game.call("_detener_partida_para_resultados", true)
	if not reproductor.playing or not game.get("video_activo"):
		push_error("La música o el video se detuvieron al mostrar resultados con un outro largo")
		quit(1)
		return

	game.set("video_activo", false)
	game.set("partida_terminada", true)
	game.set("partida_perdida", false)
	game.set("tiempo_jugado_seg", 3.2)
	game.set("tiempo_preview_seg", 0.6)
	game.get("panel_resultados").visible = true
	reproductor.play(3.0)
	await process_frame
	game.call("volver_al_menu")
	await process_frame
	var posicion_preview = reproductor.get_playback_position()
	if not reproductor.playing or posicion_preview < 0.4 or posicion_preview > 1.2:
		push_error("Al volver al selector se reprodujo el outro en vez de la vista previa")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Finalización conserva medios y reinicia la vista previa: OK")
	quit(0)
