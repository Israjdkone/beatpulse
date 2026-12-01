extends SceneTree

const NetScript = preload("res://net_manager.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var host := NetScript.new()
	var cliente := NetScript.new()
	root.add_child(host)
	root.add_child(cliente)
	host.nombre_local = "Host WS"
	cliente.nombre_local = "Cliente WS"

	if not host.hostear(0, 0):
		push_error("No se pudieron abrir los puertos efímeros para TCP y WebSocket")
		quit(1)
		return
	var puerto_ws := host._servidor_ws.get_local_port()
	if puerto_ws <= 0 or not cliente.unirse("ws://127.0.0.1:%d/sala" % puerto_ws):
		push_error("No se pudo iniciar el cliente WebSocket local")
		host.queue_free()
		cliente.queue_free()
		quit(1)
		return

	for _i in range(180):
		await process_frame
		if host.jugadores.size() == 2 and cliente.estado == NetScript.Estado.CONECTADO:
			break
	if host.jugadores.size() != 2 or cliente.estado != NetScript.Estado.CONECTADO:
		push_error("El cliente WebSocket no completó handshake y bienvenida: %s" % cliente.error_ultimo)
		host.queue_free()
		cliente.queue_free()
		quit(1)
		return

	cliente.enviar_nombre()
	cliente.enviar_puntaje(12345, 17, 0.987)
	for _i in range(30):
		await process_frame
		if int(host.jugadores[2].get("score", 0)) == 12345:
			break
	if str(host.jugadores[2].get("nombre", "")) != "Cliente WS" or int(host.jugadores[2].get("score", 0)) != 12345:
		push_error("Los paquetes WebSocket no actualizaron nombre y puntaje en el host")
		host.queue_free()
		cliente.queue_free()
		quit(1)
		return

	host.queue_free()
	cliente.queue_free()
	await process_frame
	print("Conexión y protocolo multijugador WebSocket local: OK")
	quit(0)
