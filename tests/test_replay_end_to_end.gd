extends SceneTree

const ENDPOINT := "ws://127.0.0.1:28137/lobby"

func _initialize() -> void:
	call_deferred("_ejecutar")

func _ejecutar() -> void:
	var ruta := "user://replay_end_to_end.osz"
	var osu := """osu file format v14
[Metadata]
Title:Replay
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
		push_error("No se pudo crear el mapa de prueba.")
		quit(1)
		return
	zip.start_file("map.osu")
	zip.write_file(osu.to_utf8_buffer())
	zip.close_file()
	zip.close()
	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	if juego.red._lobby_ws != null:
		juego.red._lobby_ws.close()
		juego.red._lobby_ws = null
	juego.red.solicitar_salones_publicos(ENDPOINT)
	for _i in range(600):
		await process_frame
		if juego.red._lobby_ws != null and juego.red._lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			break
	var nombre := "Replay %d" % (Time.get_ticks_usec() % 100000000)
	if not juego.red.iniciar_sesion_cuenta(nombre, "test-password-123", true):
		push_error("No se pudo crear la cuenta de prueba.")
		quit(1)
		return
	for _i in range(1000):
		await process_frame
		if juego.red._cuenta_autenticada:
			break
	if not juego.red._cuenta_autenticada:
		push_error("La cuenta de prueba no inició sesión.")
		quit(1)
		return
	juego.biblioteca_mapas = [{
		"ruta": ruta, "titulo": "Replay", "artista": "Test", "creador": "Test",
		"dificultades": [{"archivo": "map.osu", "version": "Normal", "notas": 1, "cs": 4.0, "ar": 5.0}]
	}]
	juego.indice_mapa_sel = 0
	juego.indice_dif_sel = 0
	juego._on_jugar_presionado()
	juego.tiempo_espera = 0.1
	juego._process(0.0)
	juego._tiempo_entrada_ultimo_frame = 1.0
	juego._tiempo_entrada_ultimo_usec = Time.get_ticks_usec()
	var posicion: Vector2 = root.canvas_transform * (juego.margen_campo + Vector2(100, 64) * juego.escala_campo)
	var movimiento := InputEventMouseMotion.new()
	movimiento.position = posicion
	root.push_input(movimiento, true)
	var movimiento_grabado := false
	for frame in juego.grabacion_replay.fotogramas:
		if Vector2(float(frame[1]), float(frame[2])).distance_to(Vector2(100, 64)) < 0.1:
			movimiento_grabado = true
	if not movimiento_grabado:
		push_error("El movimiento del cursor no llegó a la grabación.")
		quit(1)
		return
	var presionar := InputEventKey.new()
	presionar.keycode = KEY_Z
	presionar.physical_keycode = KEY_Z
	presionar.pressed = true
	Input.parse_input_event(presionar)
	Input.flush_buffered_events()
	var soltar := InputEventKey.new()
	soltar.keycode = KEY_Z
	soltar.physical_keycode = KEY_Z
	soltar.pressed = false
	Input.parse_input_event(soltar)
	Input.flush_buffered_events()
	if juego.conteo_300 != 1:
		push_error("No se acertó la nota durante la grabación real: notas=%d cursor=%s posicion=%s nota=%s transform=%s tiempo=%f" % [
			juego.contenedor_notas.get_child_count(), juego.entrada.posicion(0), posicion,
			juego.contenedor_notas.get_child(0).global_position, root.canvas_transform, juego._tiempo_juego_para_entrada()
		])
		quit(1)
		return
	var registrada := false
	for frame in juego.grabacion_replay.fotogramas:
		if int(frame[3]) & 4:
			registrada = true
	if not registrada:
		push_error("La pulsación consumida por la nota no llegó a la grabación.")
		quit(1)
		return
	var confirmado := [false]
	juego.red.ranking_global_actualizado.connect(func(_clave: String, _puesto: int, _score: int):
		confirmado[0] = true
	)
	juego.terminar_partida()
	for _i in range(1200):
		await process_frame
		if confirmado[0]:
			break
	if not confirmado[0]:
		push_error("El servidor no confirmó el score y su replay: %s" % juego.lbl_res_envio_global.text)
		quit(1)
		return
	juego.volver_al_menu()
	var clave: String = juego._clave_global_dificultad_actual()
	juego._abrir_historial_replays(clave, juego.red.cuenta_id, nombre)
	for _i in range(1000):
		await process_frame
		if juego.lista_replays.get_child_count() > 0:
			break
	if juego.lista_replays.get_child_count() != 1:
		push_error("La replay enviada no aparece en el historial.")
		quit(1)
		return
	var fila: Node = juego.lista_replays.get_child(0)
	(fila.get_child(2) as Button).pressed.emit()
	for _i in range(1000):
		await process_frame
		if not juego.replay_exportacion.is_empty():
			break
	if juego.replay_exportacion.is_empty():
		push_error("No se pudo exportar la replay: %s" % juego.lbl_estado_replays.text)
		quit(1)
		return
	var ruta_osr := "user://replay_end_to_end.osr"
	juego._guardar_replay_osr(ruta_osr)
	if not FileAccess.file_exists(ruta_osr):
		push_error("La exportación .osr no creó el archivo.")
		quit(1)
		return
	(fila.get_child(1) as Button).pressed.emit()
	for _i in range(1000):
		await process_frame
		if not juego.replay_actual.is_empty():
			break
	if juego.replay_actual.is_empty():
		push_error("No se inició la replay al solicitarla: %s" % juego.lbl_estado_replays.text)
		quit(1)
		return
	juego._procesar_replay_hasta(1.1)
	if juego.conteo_300 != 1:
		push_error("La replay descargada no reprodujo el golpe guardado.")
		quit(1)
		return
	juego.volver_al_menu()
	juego.red.solicitar_ranking_global(clave, juego.red.cuenta_id, ENDPOINT)
	var btn_replay: Button
	for _i in range(1000):
		await process_frame
		btn_replay = juego.avatares_ranking_mapa.find_child("ReplayPuesto1", true, false) as Button
		if btn_replay != null and not btn_replay.disabled:
			break
	if btn_replay == null or btn_replay.disabled or not btn_replay.text.contains(":"):
		push_error("El ranking debe mostrar la fecha y permitir abrir la replay del récord.")
		quit(1)
		return
	btn_replay.pressed.emit()
	for _i in range(1000):
		await process_frame
		if not juego.replay_actual.is_empty():
			break
	if juego.replay_actual.is_empty():
		push_error("La fecha del ranking no abrió la replay del récord.")
		quit(1)
		return
	juego.volver_al_menu()
	juego._importar_replay_osr(ruta_osr)
	for _i in range(1000):
		await process_frame
		if not juego.replay_actual.is_empty():
			break
	if juego.replay_actual.is_empty():
		push_error("No se pudo importar la replay .osr: %s" % juego.lbl_estado_replays.text)
		quit(1)
		return
	juego._procesar_replay_hasta(1.1)
	if juego.conteo_300 != 1:
		push_error("La replay .osr importada no reprodujo el golpe.")
		quit(1)
		return
	juego.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_osr))
	print("Replay integral: grabar, subir, listar, reproducir e importar/exportar .osr: OK")
	quit(0)
