extends SceneTree

const Net = preload("res://net_manager.gd")
const Replay = preload("res://replay_beatpulse.gd")
const ENDPOINT := "ws://127.0.0.1:28137/lobby"

func _initialize() -> void:
	call_deferred("_ejecutar")

func _ejecutar() -> void:
	var creador := Net.new()
	var observador := Net.new()
	root.add_child(creador)
	root.add_child(observador)
	creador.configurar_perfil_online("perfil", "Replay Test", "")
	creador.solicitar_salones_publicos(ENDPOINT)
	observador.solicitar_salones_publicos(ENDPOINT)
	for _i in range(600):
		await process_frame
		if creador._lobby_ws != null and observador._lobby_ws != null \
		and creador._lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN \
		and observador._lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			break
	if not creador.iniciar_sesion_cuenta("Replay Test", "test-password-123", true):
		push_error("No se pudo solicitar la cuenta de prueba.")
		quit(1)
		return
	for _i in range(1000):
		await process_frame
		if creador._cuenta_autenticada:
			break
	if not creador._cuenta_autenticada:
		push_error("La cuenta de prueba no inició sesión.")
		quit(1)
		return
	var errores: Array[String] = []
	var actualizaciones: Array = []
	var respuestas: Array = []
	creador.error_ranking_global.connect(func(_clave: String, error: String): errores.append(error))
	creador.ranking_global_actualizado.connect(func(_clave: String, puesto: int, score: int):
		actualizaciones.append([puesto, score])
	)
	observador.error_replay.connect(func(error: String): errores.append(error))
	observador.replay_respuesta.connect(func(tipo: String, mensaje: Dictionary):
		respuestas.append({"tipo": tipo, "mensaje": mensaje})
	)
	var clave := "a".repeat(64)
	var replay := Replay.codificar({
		"format": 1, "map_sha256": clave, "map_md5": "b".repeat(32),
		"player": "Replay Test", "frames": [[0, 256, 192, 0], [1000, 50, 60, 4]],
		"counts": [1, 0, 0, 0, 0, 0], "score": 300, "combo": 1,
		"perfect": true, "mods": []
	})
	creador.enviar_puntaje_global(clave, "perfil", "Replay Test", 300, 1.0, 1, ENDPOINT, [], replay)
	for _i in range(1200):
		await process_frame
		if not actualizaciones.is_empty() or not errores.is_empty():
			break
	if actualizaciones.is_empty() or not errores.is_empty():
		push_error("Falló el envío de la replay: %s" % [errores])
		quit(1)
		return
	observador.solicitar_replay({"op": "replay_list", "map_key": clave, "player_id": creador.cuenta_id}, clave)
	for _i in range(1000):
		await process_frame
		if not respuestas.is_empty() or not errores.is_empty():
			break
	if respuestas.is_empty() or not errores.is_empty():
		push_error("No se recibió el historial: %s" % [errores])
		quit(1)
		return
	var entradas: Array = respuestas.pop_front()["mensaje"]["entries"]
	if entradas.size() != 1 or entradas[0].has("data"):
		push_error("El historial no debe descargar la replay automáticamente.")
		quit(1)
		return
	observador.solicitar_replay({"op": "replay_get", "replay_id": int(entradas[0]["id"])}, clave)
	for _i in range(1000):
		await process_frame
		if not respuestas.is_empty() or not errores.is_empty():
			break
	if respuestas.is_empty() or not errores.is_empty():
		push_error("No se recibió la replay solicitada: %s" % [errores])
		quit(1)
		return
	var recibida := Replay.decodificar(Marshalls.base64_to_raw(str(respuestas[0]["mensaje"]["data"])))
	if recibida.get("score") != 300 or recibida.get("map_sha256") != clave:
		push_error("La replay descargada no corresponde al score.")
		quit(1)
		return
	creador.queue_free()
	observador.queue_free()
	await process_frame
	print("Replay online: envío, historial sin descarga y descarga a petición: OK")
	quit(0)
