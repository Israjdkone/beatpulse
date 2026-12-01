extends SceneTree

const NetScript = preload("res://net_manager.gd")
const Replay = preload("res://replay_beatpulse.gd")
var RELAY_URL := OS.get_environment("BEATPULSE_TEST_RELAY_URL")

func _initialize():
	call_deferred("_run")

func _run():
	if RELAY_URL.is_empty():
		push_error("Define BEATPULSE_TEST_RELAY_URL con un relay de prueba aislado.")
		quit(1)
		return
	var host = NetScript.new()
	var client = NetScript.new()
	root.add_child(host)
	root.add_child(client)
	host.nombre_local = "Host de integración"
	client.nombre_local = "Cliente de integración"
	var host_finished: Array[bool] = []
	var client_finished: Array[bool] = []
	host.partida_terminada.connect(func(): host_finished.append(true))
	client.partida_terminada.connect(func(): client_finished.append(true))

	if not host.hostear_publico("Sala de integración", RELAY_URL + "/sala"):
		push_error("No se pudo iniciar el host conectado al relay local: %s" % host.error_ultimo)
		quit(1)
		return
	for _i in range(120):
		await process_frame
		if host.estado == NetScript.Estado.HOSTEANDO:
			break
	if host.estado != NetScript.Estado.HOSTEANDO:
		push_error("El relay no confirmó la creación de la sala pública")
		quit(1)
		return

	client.solicitar_salones_publicos(RELAY_URL + "/lobby")
	for _i in range(120):
		await process_frame
		if not client.salas_publicas.is_empty():
			break
	if client.salas_publicas.size() != 1:
		push_error("El directorio no publicó la sala recién creada")
		quit(1)
		return
	var room_id := str(client.salas_publicas[0].get("id", ""))
	if not client.unirse_sala_publica(room_id, RELAY_URL + "/sala"):
		push_error("No se pudo solicitar la unión a la sala pública")
		quit(1)
		return
	for _i in range(120):
		await process_frame
		if host.jugadores.size() == 2 and client.jugadores.size() == 2:
			break
	if host.jugadores.size() != 2 or client.jugadores.size() != 2:
		push_error("El relay no conectó ambos clientes a la misma sala")
		quit(1)
		return

	var chat_host: Array = []
	var chat_cliente: Array = []
	host.mensaje_sala.connect(func(id: int, nombre: String, texto: String): chat_host.append([id, nombre, texto]))
	client.mensaje_sala.connect(func(id: int, nombre: String, texto: String): chat_cliente.append([id, nombre, texto]))
	client.enviar_mensaje_sala("Hola por relay")
	host.enviar_mensaje_sala("Hola desde host")
	for _i in range(120):
		await process_frame
		if chat_host.size() == 2 and chat_cliente.size() == 2:
			break
	if chat_host.size() != 2 or chat_cliente.size() != 2:
		push_error("El chat no se retransmitió por la sala pública")
		quit(1)
		return

	host.enviar_puntaje(1200, 5, 0.96)
	client.enviar_puntaje(3400, 8, 0.98)
	for _i in range(60):
		await process_frame
		if int(host.jugadores.get(client._mi_id, {}).get("score", 0)) == 3400:
			break
	if int(host.jugadores.get(client._mi_id, {}).get("score", 0)) != 3400:
		push_error("El relay no enrutó el puntaje del cliente al host: id=%d, host=%s, cliente=%s" % [
			client._mi_id,
			str(host.jugadores),
			str(client.jugadores)
		])
		quit(1)
		return

	host.partida_en_curso = true
	client.partida_en_curso = true
	client.reportar_final_jugador()
	host.reportar_final_jugador()
	for _i in range(120):
		await process_frame
		if not host_finished.is_empty() and not client_finished.is_empty():
			break
	if host_finished.is_empty() or client_finished.is_empty():
		push_error("No se completó el cierre coordinado de la partida en el relay")
		quit(1)
		return

	var clave_global := ("integration-%d" % Time.get_ticks_usec()).sha256_text()
	var id_global := "integration-player-%d" % Time.get_ticks_usec()
	var nombre_cuenta := "test%d" % Time.get_ticks_usec()
	if not client.iniciar_sesion_cuenta(nombre_cuenta, "test-password-123", true):
		push_error("No se pudo solicitar la cuenta de integración")
		quit(1)
		return
	for _i in range(600):
		await process_frame
		if client._cuenta_autenticada:
			break
	if not client._cuenta_autenticada:
		push_error("No se pudo registrar la cuenta de integración")
		quit(1)
		return
	var recibidos: Array[Dictionary] = []
	var actualizados: Array[Dictionary] = []
	client.ranking_global_recibido.connect(func(
		clave: String,
		entradas: Array,
		puesto: int,
		score: int
	):
		recibidos.append({
			"key": clave,
			"entries": entradas,
			"rank": puesto,
			"score": score
		})
	)
	client.ranking_global_actualizado.connect(func(clave: String, puesto: int, score: int):
		actualizados.append({"key": clave, "rank": puesto, "score": score})
	)
	client.solicitar_ranking_global(clave_global, id_global, RELAY_URL + "/lobby")
	for _i in range(120):
		await process_frame
		if not recibidos.is_empty():
			break
	if recibidos.is_empty() or int(recibidos[-1].get("rank", -1)) != 0:
		push_error("El cliente no pudo consultar el ranking global vacío")
		quit(1)
		return
	var replay := Replay.codificar({
		"format": 1, "map_sha256": clave_global, "map_md5": "b".repeat(32),
		"player": nombre_cuenta, "frames": [[0, 256, 192, 0], [1000, 50, 60, 4]],
		"counts": [10, 0, 0, 0, 0, 0], "score": 3400, "combo": 8,
		"perfect": true, "mods": []
	})
	client.enviar_puntaje_global(
		clave_global,
		id_global,
		"Jugador de integración",
		3400,
		0.98,
		8,
		RELAY_URL + "/lobby",
		[],
		replay
	)
	for _i in range(120):
		await process_frame
		if not actualizados.is_empty():
			break
	if actualizados.is_empty() or int(actualizados[-1].get("rank", 0)) != 1:
		push_error("La puntuación no se guardó ni obtuvo su puesto global")
		quit(1)
		return
	recibidos.clear()
	client.solicitar_ranking_global(clave_global, id_global, RELAY_URL + "/lobby")
	for _i in range(120):
		await process_frame
		if not recibidos.is_empty():
			break
	if (
		recibidos.is_empty()
		or int(recibidos[-1].get("rank", 0)) != 1
		or int(recibidos[-1].get("score", 0)) != 3400
	):
		push_error("La consulta del ranking no devolvió la puntuación y el puesto almacenados")
		quit(1)
		return

	var juego_nombre = load("res://juego.tscn").instantiate()
	root.add_child(juego_nombre)
	await process_frame
	juego_nombre.campo_mj_nombre_sala.text = "Nombre desde el menú"
	juego_nombre.call("_on_mj_host", RELAY_URL + "/sala")
	for _i in range(120):
		await process_frame
		if juego_nombre.red.estado == NetScript.Estado.HOSTEANDO:
			break
	if juego_nombre.red.estado != NetScript.Estado.HOSTEANDO:
		push_error("El botón del menú no creó una sala pública")
		juego_nombre.queue_free()
		quit(1)
		return
	client.solicitar_salones_publicos(RELAY_URL + "/lobby")
	var nombre_publicado := false
	for _i in range(120):
		await process_frame
		for sala in client.salas_publicas:
			if str(sala.get("name", "")) == "Nombre desde el menú":
				nombre_publicado = true
				break
		if nombre_publicado:
			break
	if not nombre_publicado:
		push_error("El nombre escrito no llegó a la lista pública de salas")
		juego_nombre.queue_free()
		quit(1)
		return
	juego_nombre.queue_free()
	await process_frame

	var id_cliente: int = client._mi_id
	if client.expulsar_jugador(1) or not host.expulsar_jugador(id_cliente):
		push_error("La expulsión debe estar reservada al anfitrión")
		quit(1)
		return
	for _i in range(240):
		await process_frame
		if not host.jugadores.has(id_cliente) and client.estado == NetScript.Estado.DESCONECTADO:
			break
	if host.jugadores.has(id_cliente) or client.estado != NetScript.Estado.DESCONECTADO or not client.error_ultimo.contains("expulsó"):
		push_error("El relay no expulsó al cliente o no informó el motivo: %s" % client.error_ultimo)
		quit(1)
		return

	host.desconectar()
	client.desconectar()
	host.queue_free()
	client.queue_free()
	await process_frame
	print("Salas públicas, puntajes de partida y ranking global persistente: OK")
	quit(0)
