extends SceneTree

func _initialize() -> void:
	call_deferred("_ejecutar")

func _ejecutar() -> void:
	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	var archivo := "user://test_mods.osz"
	var zip := ZIPPacker.new()
	if zip.open(archivo) != OK:
		push_error("No se pudo crear el mapa de prueba de mods")
		quit(1)
		return
	zip.start_file("map.osu")
	zip.write_file("""osu file format v14
[Difficulty]
CircleSize:4
ApproachRate:5
OverallDifficulty:5
HPDrainRate:5
SliderMultiplier:1.4
SliderTickRate:1
[TimingPoints]
0,500,4,2,1,100,1,0
[HitObjects]
100,64,1000,1,0,0:0:0:0:
100,64,2000,2,0,L|200:128,1,120
""".to_utf8_buffer())
	zip.close_file()
	zip.close()
	juego.botones_mods["HR"].button_pressed = true
	if not juego.cargar_mapa_desde_osz(archivo, "map.osu"):
		push_error("No se pudo cargar el mapa con Hard Rock")
		quit(1)
		return
	var posicion_esperada: Vector2 = juego.margen_campo + Vector2(100, 320) * juego.escala_campo
	var slider_final: Vector2 = juego.notas_pendientes[1]["puntos"][1]
	if (
		not is_equal_approx(juego.overall_difficulty, 7.0)
		or not is_equal_approx(juego.tiempo_preempt, 0.9)
		or not juego.notas_pendientes[0]["pos"].is_equal_approx(posicion_esperada)
		or slider_final.y >= 0.0
	):
		push_error("Hard Rock debe aumentar la dificultad y reflejar círculos y sliders")
		quit(1)
		return
	juego.botones_mods["EZ"].button_pressed = true
	if juego.mods_activos.has("HR") or juego.botones_mods["HR"].button_pressed:
		push_error("Easy y Hard Rock deben excluirse")
		quit(1)
		return
	if not juego.cargar_mapa_desde_osz(archivo, "map.osu") or not is_equal_approx(juego.overall_difficulty, 2.5):
		push_error("Easy debe reducir la dificultad")
		quit(1)
		return
	juego.botones_mods["DT"].button_pressed = true
	juego.botones_mods["HT"].button_pressed = true
	if juego.mods_activos.has("DT") or not is_equal_approx(juego._velocidad_mapa(), 0.75):
		push_error("Half Time debe excluir Double Time y usar velocidad 0.75")
		quit(1)
		return
	juego.botones_mods["NF"].button_pressed = true
	juego.jugando = true
	juego.vida_actual = 2.0
	juego._cambiar_vida(-10.0)
	if juego.vida_actual <= 0.0 or juego.derrota_pendiente:
		push_error("No Fail no debe permitir la derrota por falta de vida")
		quit(1)
		return
	juego.botones_mods["SD"].button_pressed = true
	if juego.mods_activos.has("NF"):
		push_error("Sudden Death y No Fail deben excluirse")
		quit(1)
		return
	juego._on_slider_combo_break(false, false)
	if not juego.derrota_pendiente or juego.vida_actual > 0.0:
		push_error("Sudden Death debe acabar la partida al romper un slider")
		quit(1)
		return
	juego.jugando = false
	juego.derrota_pendiente = false
	if not juego._aplicar_mods_sala(["HR", "DT", "HD"]) or juego._lista_mods_activos() != ["HR", "DT", "HD"]:
		push_error("Los mods deben sincronizarse desde el anfitrión")
		quit(1)
		return
	if juego._aplicar_mods_sala(["DT", "HT"]) or juego._lista_mods_activos() != ["HR", "DT", "HD"]:
		push_error("Los mods incompatibles de sala deben rechazarse sin alterar el estado")
		quit(1)
		return
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_8_BITS
	audio.mix_rate = 44100
	var muestras := PackedByteArray()
	muestras.resize(44100 * 3)
	audio.data = muestras
	var reproductor: AudioStreamPlayer = juego.get_node("AudioStreamPlayer")
	reproductor.stream = audio
	reproductor.pitch_scale = juego._velocidad_mapa()
	juego.musica_iniciada = true
	reproductor.play()
	await create_timer(0.5).timeout
	var tiempo_audio: float = juego._tiempo_juego_para_entrada()
	if tiempo_audio < 0.45 or tiempo_audio > 1.2:
		push_error("El reloj de Double Time no avanzó a la velocidad del audio: %f (posición %f, latencia %f)" % [tiempo_audio, reproductor.get_playback_position(), AudioServer.get_output_latency()])
		quit(1)
		return
	reproductor.stop()
	juego.set_process(false)
	juego.musica_iniciada = false
	for pareja in [["NC", "DT"], ["NC", "HT"], ["PF", "SD"], ["PF", "NF"], ["RX", "AP"], ["AP", "SO"]]:
		juego._aplicar_mods_sala([])
		juego.botones_mods[pareja[0]].button_pressed = true
		juego.botones_mods[pareja[1]].button_pressed = true
		if juego.mods_activos.has(pareja[0]) or juego._aplicar_mods_sala(pareja):
			push_error("La combinación %s debe ser incompatible" % str(pareja))
			quit(1)
			return
	if not juego._aplicar_mods_sala(["NC", "PF", "FL", "SO"]) or not is_equal_approx(juego._velocidad_mapa(), 1.5):
		push_error("Los mods nuevos compatibles deben sincronizarse y aplicar la velocidad de NC")
		quit(1)
		return
	if not is_equal_approx(juego._multiplicador_mods(), 1.12 * 1.12 * 0.9):
		push_error("NC, FL, PF y SO deben aplicar sus multiplicadores")
		quit(1)
		return
	juego.cargar_mapa_desde_osz(archivo, "map.osu")
	juego.musica_iniciada = true
	juego._actualizar_nightcore(0.0)
	if juego.ultimo_pulso_nightcore != Vector2i(0, 0) or juego.reproductores_nightcore["kick"].stream == null:
		push_error("Nightcore debe reproducir el primer pulso del mapa")
		quit(1)
		return
	juego._actualizar_nightcore(0.25)
	if juego.ultimo_pulso_nightcore != Vector2i(0, 1) or juego.reproductores_nightcore["hat"].stream == null:
		push_error("Nightcore debe reproducir el hi-hat entre los pulsos")
		quit(1)
		return
	juego._actualizar_nightcore(0.5)
	if juego.ultimo_pulso_nightcore != Vector2i(0, 2) or juego.reproductores_nightcore["clap"].stream == null:
		push_error("Nightcore debe seguir los tiempos del mapa")
		quit(1)
		return
	var sonido_skin := AudioStreamWAV.new()
	sonido_skin.data = PackedByteArray([128, 128, 128, 128])
	juego.skin_manager.sonidos_nightcore["hat"] = sonido_skin
	juego.tiempos_nightcore.append({"inicio": 1.0, "duracion": 0.25, "compas": 4})
	juego._actualizar_nightcore(1.125)
	if juego.ultimo_pulso_nightcore != Vector2i(1, 1) or juego.reproductores_nightcore["hat"].stream != sonido_skin:
		push_error("Nightcore debe respetar los cambios de BPM y los sonidos de la skin")
		quit(1)
		return
	juego.jugando = true
	juego.vida_actual = 100.0
	juego._pausar_juego()
	if not juego.pausa_activa or juego.reproductores_nightcore["hat"].playing:
		push_error("La pausa debe detener la batería de Nightcore")
		quit(1)
		return
	juego.reanudar_juego()
	juego._actualizar_nightcore(1.25)
	if juego.ultimo_pulso_nightcore != Vector2i(1, 2):
		push_error("Nightcore debe reanudarse en el pulso correcto")
		quit(1)
		return
	juego.musica_iniciada = false
	juego.jugando = true
	juego.entrada._mouse_pos = Vector2(220, 180)
	juego.combo_actual = 0
	juego._actualizar_flashlight()
	var material := juego.capa_flashlight.material as ShaderMaterial
	var radio_inicial: float = material.get_shader_parameter("radio")
	juego.combo_actual = 100
	juego._actualizar_flashlight()
	var radio_cien: float = material.get_shader_parameter("radio")
	juego.combo_actual = 200
	juego._actualizar_flashlight()
	var radio_doscientos: float = material.get_shader_parameter("radio")
	if not juego.capa_flashlight.visible or not (radio_inicial > radio_cien and radio_cien > radio_doscientos):
		push_error("Flashlight debe reducir la visión en 100 y 200 combo")
		quit(1)
		return
	juego.jugando = false
	juego.limpiar_partida()
	juego._aplicar_mods_sala(["RX"])
	juego.jugando = true
	juego.vida_actual = 1.0
	juego._cambiar_vida(-50.0)
	if juego.vida_actual <= 0.0 or not juego._es_partida_practica():
		push_error("Relax debe impedir la derrota y excluir la partida del ranking")
		quit(1)
		return
	var estadisticas_antes: Dictionary = juego.ranking_manager.obtener_estadisticas().duplicate(true)
	juego._mostrar_resultados(false)
	if juego.ranking_manager.obtener_estadisticas() != estadisticas_antes or not juego.lbl_res_subtitulo.text.contains("SIN RANKING"):
		push_error("Relax no debe registrar puntuaciones ni estadísticas de clasificación")
		quit(1)
		return
	var nota = load("res://nota.tscn").instantiate()
	nota.position = Vector2(200, 200)
	nota.tiempo_objetivo = 2.0
	nota.mod_relax = true
	root.add_child(nota)
	juego.entrada._mouse_pos = Vector2(400, 400)
	nota.intentar_golpe_relax(2.0)
	if nota.cabeza_resuelta:
		push_error("Relax no debe golpear si el cursor está fuera")
		quit(1)
		return
	juego.entrada._mouse_pos = Vector2(200, 200)
	nota.intentar_golpe_relax(2.0)
	if not nota.cabeza_acertada:
		push_error("Relax debe golpear automáticamente al pasar por el círculo")
		quit(1)
		return
	nota.queue_free()
	var slider_relax = load("res://nota.tscn").instantiate()
	slider_relax.position = Vector2(200, 200)
	slider_relax.tiempo_objetivo = 2.0
	slider_relax.es_slider = true
	slider_relax.mod_relax = true
	slider_relax.duracion_slider = 1.0
	slider_relax.puntos_slider = PackedVector2Array([Vector2.ZERO, Vector2(100, 0)])
	slider_relax.tiempos_ticks_slider = PackedFloat32Array([0.5])
	root.add_child(slider_relax)
	slider_relax.intentar_golpe_relax(2.0)
	juego.entrada._mouse_pos = Vector2(250, 200)
	slider_relax.actualizar(2.5)
	if not slider_relax.siguiendo_slider or slider_relax.ticks_tocados != 1:
		push_error("Relax debe seguir el slider sin pulsar si el cursor está encima")
		quit(1)
		return
	juego.entrada._mouse_pos = Vector2(500, 500)
	slider_relax.actualizar(2.6)
	if slider_relax.siguiendo_slider:
		push_error("Relax no debe seguir el slider con el cursor alejado")
		quit(1)
		return
	slider_relax.queue_free()
	var spinner = load("res://nota.tscn").instantiate()
	spinner.es_spinner = true
	spinner.mod_spinner_automatico = true
	spinner.tiempo_objetivo = 2.0
	spinner.duracion_spinner = 2.0
	spinner.rotaciones_spinner_requeridas = 5.0
	root.add_child(spinner)
	spinner.actualizar(2.0)
	spinner.actualizar(4.1)
	if not spinner.spinner_completado or absf(spinner.progreso_spinner - 2.0 * 286.48 / 60.0) > 0.001:
		push_error("Spun Out debe completar el spinner y contar todos sus giros")
		quit(1)
		return
	spinner.queue_free()
	for velocidad in [0.75, 1.0, 1.5]:
		var spinner_corto = load("res://nota.tscn").instantiate()
		spinner_corto.es_spinner = true
		spinner_corto.mod_spinner_automatico = true
		spinner_corto.tiempo_objetivo = 2.0
		spinner_corto.duracion_spinner = 0.05
		spinner_corto.velocidad_mapa = velocidad
		spinner_corto.rotaciones_spinner_requeridas = spinner_corto.calcular_rotaciones_spinner(0.05 / velocidad, 10.0)
		root.add_child(spinner_corto)
		spinner_corto.actualizar(2.0)
		spinner_corto.actualizar(2.06)
		if not spinner_corto.spinner_completado or absf(spinner_corto.progreso_spinner - 0.05 / velocidad * 286.48 / 60.0) > 0.001:
			push_error("Spun Out debe completar spinners cortos sin inventar giros ni bonus")
			quit(1)
			return
		spinner_corto.queue_free()
	juego.jugando = false
	juego.limpiar_partida()
	juego._aplicar_mods_sala(["AP"])
	juego.escala_campo = 1.0
	juego.margen_campo = Vector2.ZERO
	juego.tiempo_preempt = 1.0
	juego.notas_pendientes = [{
		"tiempo": 1.0, "pos": Vector2(220, 280), "combo": 1, "color": Color.WHITE,
		"es_slider": false, "puntos": PackedVector2Array(), "duracion": 0.0,
		"repeticiones": 1, "es_spinner": false, "dur_spinner": 0.0
	}]
	juego._actualizar_notas(0.9)
	juego._actualizar_posicion_autopilot(0.9)
	if not juego.entrada.cursor_automatico_activo or not juego.entrada.posicion(0).is_equal_approx(Vector2(220, 280)) or juego.conteo_300 != 0:
		push_error("Autopilot debe colocar el cursor en el siguiente objeto")
		quit(1)
		return
	juego.entrada.configurar_jugadores([{"id": 0, "teclas": [KEY_Z, KEY_X], "zona": Rect2()}])
	juego.procesando_fotograma_replay = true
	juego.tiempo_fotograma_replay = 1.0
	var tecla := InputEventKey.new()
	tecla.keycode = KEY_Z
	tecla.pressed = true
	juego.contenedor_notas.get_child(0)._input(tecla)
	if juego.conteo_300 != 1:
		push_error("Autopilot debe requerir una pulsación del jugador")
		quit(1)
		return
	var circulo_ap = load("res://nota.tscn").instantiate()
	circulo_ap.position = Vector2(400, 300)
	circulo_ap.tiempo_objetivo = 1.5
	circulo_ap.proveedor_tiempo_entrada = Callable(juego, "_tiempo_juego_para_entrada")
	juego.contenedor_notas.add_child(circulo_ap)
	juego._actualizar_posicion_autopilot(1.01)
	juego._actualizar_posicion_autopilot(1.10)
	var posicion_intermedia: Vector2 = juego.entrada.posicion(0)
	if posicion_intermedia.distance_to(Vector2(220, 280)) < 1.0 or posicion_intermedia.distance_to(circulo_ap.position) < 1.0:
		push_error("Autopilot debe desplazarse suavemente entre objetos")
		quit(1)
		return
	juego._actualizar_posicion_autopilot(1.3)
	juego.tiempo_fotograma_replay = 1.5
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.position = Vector2(10, 10)
	clic.pressed = true
	circulo_ap._input(clic)
	if not circulo_ap.cabeza_acertada:
		push_error("Autopilot debe usar su cursor al pulsar con el mouse")
		quit(1)
		return
	var slider_ap = load("res://nota.tscn").instantiate()
	slider_ap.position = Vector2(100, 100)
	slider_ap.tiempo_objetivo = 2.0
	slider_ap.es_slider = true
	slider_ap.cabeza_resuelta = true
	slider_ap.duracion_slider = 1.0
	slider_ap.puntos_slider = PackedVector2Array([Vector2.ZERO, Vector2(100, 0)])
	juego.contenedor_notas.add_child(slider_ap)
	juego._actualizar_posicion_autopilot(2.5)
	if not juego.entrada.posicion(0).is_equal_approx(Vector2(150, 100)):
		push_error("Autopilot debe seguir la trayectoria de los sliders")
		quit(1)
		return
	slider_ap.finalizado = true
	var spinner_ap = load("res://nota.tscn").instantiate()
	spinner_ap.position = Vector2(256, 192)
	spinner_ap.tiempo_objetivo = 3.0
	spinner_ap.es_spinner = true
	spinner_ap.duracion_spinner = 1.0
	juego.contenedor_notas.add_child(spinner_ap)
	juego._actualizar_posicion_autopilot(3.0)
	var inicio_spinner: Vector2 = juego.entrada.posicion(0)
	juego._actualizar_posicion_autopilot(3.05)
	if inicio_spinner.distance_to(juego.entrada.posicion(0)) < 10.0:
		push_error("Autopilot debe mover el cursor durante el spinner")
		quit(1)
		return
	juego.jugando = true
	juego.vida_actual = 100.0
	juego._pausar_juego()
	if juego.entrada.cursor_automatico_activo:
		push_error("Autopilot debe desactivar el cursor automático al pausar")
		quit(1)
		return
	juego.reanudar_juego()
	juego._actualizar_posicion_autopilot(3.05)
	if not juego.entrada.cursor_automatico_activo:
		push_error("Autopilot debe recuperar el cursor automático al reanudar")
		quit(1)
		return
	juego.procesando_fotograma_replay = false
	juego.limpiar_partida()
	juego._aplicar_mods_sala(["PF"])
	juego.biblioteca_mapas = [{
		"ruta": archivo, "titulo": "Prueba", "artista": "Test", "creador": "Test",
		"dificultades": [{"archivo": "map.osu", "version": "Normal", "notas": 2, "cs": 4.0, "ar": 5.0}]
	}]
	juego.indice_mapa_sel = 0
	juego.indice_dif_sel = 0
	juego._on_jugar_presionado()
	juego._on_nota_resuelta(100, "100", Vector2.ZERO, -1, false)
	if not juego.derrota_pendiente or juego.jugando:
		push_error("Perfect debe interrumpir la partida ante un juicio inferior a 300")
		quit(1)
		return
	await process_frame
	if not juego.jugando or juego.derrota_pendiente or juego.conteo_100 != 0:
		push_error("Perfect debe reintentar la partida desde el inicio")
		quit(1)
		return
	juego._on_slider_combo_break(false, true)
	if not juego.derrota_pendiente:
		push_error("Perfect también debe reintentar al soltar la cola del slider")
		quit(1)
		return
	await process_frame
	juego.jugando = false
	juego.limpiar_partida()
	juego.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(archivo))
	print("Mods: dificultad, geometría, exclusiones, velocidad, vida y sala: OK")
	quit(0)
