extends SceneTree

func _initialize() -> void:
	call_deferred("_ejecutar")

func _ejecutar() -> void:
	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	juego.jugando = true
	juego.tiempo_preempt = 1.0
	juego.escala_campo = 1.0
	juego.margen_campo = Vector2.ZERO
	juego.notas_pendientes = [{
		"tiempo": 1.0, "pos": Vector2(220, 280), "combo": 1, "color": Color.WHITE,
		"es_slider": false, "puntos": PackedVector2Array(), "duracion": 0.0,
		"repeticiones": 1, "es_spinner": false, "dur_spinner": 0.0,
	}]
	juego.indice_nota_pendiente = 0
	juego.entrada.reproduciendo_replay = true
	juego.replay_actual = {"frames": [[0, 220, 280, 0], [1000, 220, 280, 4], [1020, 220, 280, 0]]}
	juego._procesar_replay_hasta(1.0)
	if juego.conteo_300 != 1 or juego.conteo_miss != 0:
		push_error("La replay debe juzgar la pulsación usando su propio tiempo y cursor.")
		quit(1)
		return
	juego._procesar_replay_hasta(1.1)
	if juego.entrada.botones_replay != 0:
		push_error("La replay debe liberar las teclas al reproducir su fotograma.")
		quit(1)
		return
	juego.jugando = false
	juego.queue_free()
	await process_frame

	juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	juego.jugando = true
	juego.tiempo_preempt = 1.0
	juego.escala_campo = 1.0
	juego.margen_campo = Vector2.ZERO
	juego._aplicar_mods_sala(["RX"])
	juego.notas_pendientes = [{
		"tiempo": 1.0, "pos": Vector2(100, 100), "combo": 1, "color": Color.WHITE,
		"es_slider": true, "puntos": PackedVector2Array([Vector2.ZERO, Vector2(100, 0)]),
		"duracion": 1.0, "repeticiones": 1, "ticks": 1,
		"tiempos_ticks": PackedFloat32Array([0.5]), "es_spinner": false, "dur_spinner": 0.0,
	}]
	juego.entrada.reproduciendo_replay = true
	juego.replay_actual = {"frames": [[0, 100, 100, 0], [1000, 100, 100, 0],
		[1500, 150, 100, 0], [1950, 200, 100, 0], [2050, 200, 100, 0]]}
	juego._procesar_replay_hasta(2.2)
	if juego.conteo_300 != 1 or juego.conteo_miss != 0:
		push_error("Una replay Relax debe acertar y seguir el slider sin pulsaciones grabadas.")
		quit(1)
		return
	juego.jugando = false
	juego.queue_free()
	await process_frame

	juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	juego.jugando = true
	juego.tiempo_preempt = 1.0
	juego.escala_campo = 1.0
	juego.margen_campo = Vector2.ZERO
	juego.notas_pendientes = [
		{
			"tiempo": 1.0, "pos": Vector2(100, 100), "combo": 1, "color": Color.WHITE,
			"es_slider": true, "puntos": PackedVector2Array([Vector2.ZERO, Vector2(100, 0)]),
			"duracion": 1.0, "repeticiones": 1, "ticks": 1,
			"tiempos_ticks": PackedFloat32Array([0.5]), "es_spinner": false, "dur_spinner": 0.0,
		},
		{
			"tiempo": 3.0, "pos": Vector2(256, 192), "combo": 2, "color": Color.WHITE,
			"es_slider": false, "puntos": PackedVector2Array(), "duracion": 0.0,
			"repeticiones": 1, "es_spinner": true, "dur_spinner": 2.0,
		},
	]
	var frames: Array = [[0, 100, 100, 0], [1000, 100, 100, 4], [1500, 150, 100, 4],
		[1950, 200, 100, 4], [2050, 200, 100, 0]]
	for i in range(25):
		var angulo := float(i) * PI / 2.0
		frames.append([3000 + i * 80, 256.0 + 100.0 * cos(angulo), 192.0 + 100.0 * sin(angulo), 4])
	frames.append([5100, 356, 192, 0])
	juego.entrada.reproduciendo_replay = true
	juego.replay_actual = {"frames": frames}
	juego._procesar_replay_hasta(5.2)
	if juego.conteo_300 != 2 or juego.conteo_miss != 0:
		push_error("La replay debe reproducir el slider sostenido y el spinner: 300=%d 100=%d 50=%d miss=%d" % [
			juego.conteo_300, juego.conteo_100, juego.conteo_50, juego.conteo_miss
		])
		quit(1)
		return
	juego.jugando = false
	juego.queue_free()
	await process_frame

	var ruta := "user://replay_gameplay.osz"
	var mapa_osu := """osu file format v14
[General]
AudioLeadIn:0
[Metadata]
Title:Replay test
Artist:Test
Creator:Test
Version:Normal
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
"""
	var zip := ZIPPacker.new()
	if zip.open(ruta) != OK:
		push_error("No se pudo preparar el mapa de replay.")
		quit(1)
		return
	zip.start_file("map.osu")
	zip.write_file(mapa_osu.to_utf8_buffer())
	zip.close_file()
	zip.close()
	juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	juego.biblioteca_mapas = [{
		"ruta": ruta, "titulo": "Replay test", "artista": "Test", "creador": "Test",
		"dificultades": [{"archivo": "map.osu", "version": "Normal", "notas": 1, "cs": 4.0, "ar": 5.0}]
	}]
	juego.indice_mapa_sel = 0
	juego.indice_dif_sel = 0
	juego._aplicar_mods_sala(["HD"])
	var antes: Dictionary = juego.ranking_manager.obtener_estadisticas().duplicate(true)
	var datos := {
		"map_md5": mapa_osu.md5_text(), "mods": [],
		"frames": [[-1500, 100, 64, 0], [1000, 100, 64, 4], [1020, 100, 64, 0]]
	}
	juego._iniciar_replay(datos)
	if juego.replay_actual.is_empty() or not juego.entrada.reproduciendo_replay or juego.grabacion_replay != null:
		push_error("No se inició el modo replay para el mapa exacto.")
		quit(1)
		return
	juego._procesar_replay_hasta(1.1)
	if juego.conteo_300 != 1:
		push_error("La replay no acertó la nota del mapa.")
		quit(1)
		return
	juego.terminar_partida()
	if juego.ranking_manager.obtener_estadisticas() != antes:
		push_error("Ver una replay no debe modificar las estadísticas locales.")
		quit(1)
		return
	juego.limpiar_partida()
	if juego.entrada.reproduciendo_replay or juego._lista_mods_activos() != ["HD"]:
		push_error("Salir de la replay debe recuperar los controles y mods anteriores.")
		quit(1)
		return
	juego._on_jugar_presionado()
	var grabacion_inicial = juego.grabacion_replay
	juego.botones_grabacion_replay = 4
	juego._pausar_juego()
	if not juego.pausa_activa or int(grabacion_inicial.fotogramas.back()[3]) != 0:
		push_error("Pausar debe registrar que se dejaron de presionar los botones.")
		quit(1)
		return
	juego._reintentar_desde_pausa()
	if juego.grabacion_replay == null or juego.grabacion_replay == grabacion_inicial:
		push_error("Reintentar debe comenzar una grabación nueva.")
		quit(1)
		return
	juego.jugando = false
	juego.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta))
	print("Replay: entradas, mapa exacto, estadísticas y restauración: OK")
	quit(0)
