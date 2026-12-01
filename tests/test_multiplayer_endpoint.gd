extends SceneTree

func _initialize():
	var net := NetManager.new()
	var casos: Array[Dictionary] = [
		{"entrada": "192.168.1.10", "host": "192.168.1.10", "puerto": 27015},
		{"entrada": "relay.example.net:30123", "host": "relay.example.net", "puerto": 30123},
		{"entrada": "tcp://relay.example.net:30123", "host": "relay.example.net", "puerto": 30123},
		{"entrada": "[2001:db8::1]:30123", "host": "2001:db8::1", "puerto": 30123}
	]
	for caso in casos:
		if not _comprobar_endpoint(net, str(caso["entrada"]), str(caso["host"]), int(caso["puerto"])):
			net.free()
			quit(1)
			return

	var websocket: Dictionary = net.call("_parsear_endpoint", "wss://juego.lecthorium.com", 27015)
	if not websocket.get("valido", false) or not websocket.get("websocket", false) or websocket.get("host") != "wss://juego.lecthorium.com":
		push_error("No se reconoció la URL WebSocket segura")
		net.free()
		quit(1)
		return

	websocket = net.call("_parsear_endpoint", "ws://localhost:27016/test", 27015)
	if not websocket.get("valido", false) or not websocket.get("websocket", false):
		push_error("No se reconoció una URL WebSocket local con ruta")
		net.free()
		quit(1)
		return

	var invalido: Dictionary = net.call("_parsear_endpoint", "relay.example.net:70000", 27015)
	if invalido.get("valido", true):
		push_error("Se aceptó un puerto fuera de rango")
		net.free()
		quit(1)
		return

	invalido = net.call("_parsear_endpoint", "relay.example.net:abc", 27015)
	if invalido.get("valido", true):
		push_error("Se aceptó un puerto no numérico")
		net.free()
		quit(1)
		return

	invalido = net.call("_parsear_endpoint", "[]:30123", 27015)
	if invalido.get("valido", true):
		push_error("Se aceptó un host vacío")
		net.free()
		quit(1)
		return

	net.free()
	print("Direcciones LAN y de túnel TCP: OK")
	quit(0)


func _comprobar_endpoint(net: NetManager, entrada: String, host_esperado: String, puerto_esperado: int) -> bool:
	var resultado: Dictionary = net.call("_parsear_endpoint", entrada, 27015)
	if not resultado.get("valido", false):
		push_error("Se rechazó el endpoint válido %s" % entrada)
		return false
	if resultado.get("host") != host_esperado or resultado.get("puerto") != puerto_esperado:
		push_error("Endpoint mal interpretado: %s" % entrada)
		return false
	return true
