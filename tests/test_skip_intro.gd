extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)

	var ruta_mapa := "user://test_skip_intro_%d.osz" % Time.get_ticks_usec()
	var packer = ZIPPacker.new()
	if packer.open(ruta_mapa) != OK:
		push_error("No se pudo crear el beatmap temporal para la prueba")
		quit(1)
		return
	packer.start_file("map.osu")
	packer.write_file("""osu file format v14
[General]
AudioLeadIn: 10000
[Difficulty]
CircleSize:4
ApproachRate:5
SliderMultiplier:1.4
SliderTickRate:1
[TimingPoints]
0,500,4,2,0,100,1,0
[HitObjects]
256,192,8000,1,0,0:0:0:0:
""".to_utf8_buffer())
	packer.close_file()
	packer.close()
	game.call("cargar_mapa_desde_osz", ruta_mapa, "map.osu")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
	if not is_equal_approx(game.get("tiempo_primer_objeto"), 8.0) or not is_equal_approx(game.get("lead_in_mapa"), 10.0):
		push_error("No se detectó el primer objeto o AudioLeadIn del beatmap")
		quit(1)
		return
	game.call("limpiar_partida")

	var skin = game.get("skin_manager")
	skin.offset_global_ms = 0.0
	game.set("offset_mapa_actual_ms", 0.0)
	var audio = AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = 44100
	var samples = PackedByteArray()
	samples.resize(44100 * 2 * 10)
	audio.data = samples
	game.get_node("AudioStreamPlayer").stream = audio
	game.set("jugando", true)
	game.set("tiempo_primer_objeto", 8.0)
	var btn_skip = game.get("btn_saltar_intro")
	if not btn_skip.flat or btn_skip.focus_mode != Control.FOCUS_NONE:
		push_error("El botón de skip conserva el fondo o el marco de foco")
		quit(1)
		return

	if not game.call("_puede_saltar_intro"):
		push_error("No se habilitó el skip para una intro larga")
		quit(1)
		return
	if not is_equal_approx(game.call("_tiempo_audio_salto_intro"), 7.0):
		push_error("El skip no deja un segundo antes del primer objeto")
		quit(1)
		return

	skin.offset_global_ms = 500.0
	game.set("offset_mapa_actual_ms", 25.0)
	if not is_equal_approx(game.call("_tiempo_audio_salto_intro"), 6.525):
		push_error("El destino del skip no compensó los offsets")
		quit(1)
		return

	skin.permitir_skip_intro = false
	if game.call("_puede_saltar_intro"):
		push_error("Se permitió el skip aunque la configuración lo deshabilitó")
		quit(1)
		return
	skin.permitir_skip_intro = true
	skin.offset_global_ms = 0.0
	game.set("offset_mapa_actual_ms", 0.0)
	game.set("tiempo_primer_objeto", 1.0)
	if game.call("_puede_saltar_intro"):
		push_error("Se permitió el skip cuando no queda más de un segundo")
		quit(1)
		return

	game.set("tiempo_primer_objeto", 8.0)
	game.set("musica_iniciada", true)
	game.get_node("AudioStreamPlayer").play(0.0)
	if not game.call("_puede_saltar_intro"):
		push_error("El skip desapareció al comenzar la música, antes del límite")
		quit(1)
		return
	game.get_node("AudioStreamPlayer").seek(7.5)
	await process_frame
	if game.call("_puede_saltar_intro"):
		push_error("El skip siguió disponible al pasar su ventana segura")
		quit(1)
		return

	game.get_node("AudioStreamPlayer").stop()
	game.set("musica_iniciada", false)
	game.set("tiempo_primer_objeto", 8.0)
	game.call("_saltar_intro")
	if not game.get("musica_iniciada") or game.get("btn_saltar_intro").visible:
		push_error("El skip no inició la canción o no ocultó el botón")
		quit(1)
		return
	await process_frame
	var playback_position = game.get_node("AudioStreamPlayer").get_playback_position()
	if absf(playback_position - 7.0) > 0.25:
		push_error("El audio no se posicionó en el destino de skip")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Skip de intro, configuración y offsets: OK")
	quit(0)
