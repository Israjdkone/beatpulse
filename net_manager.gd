class_name NetManager
extends Node

## Multijugador LAN por TCP con protocolo binario propio.
##
## Formato de cada paquete en el cable:
##   [4 bytes] longitud del payload (big endian)
##   [4 bytes] CRC32 del payload (big endian)
##   [N bytes] payload = JSON UTF-8
##
## El framing por longitud evita los mensajes partidos o pegados que rompian
## la sincronizacion de golpes y sliders.

signal estado_cambiado
signal jugadores_cambiados
signal partida_preparar(mapa: Dictionary)
signal partida_iniciada(mapa: Dictionary, tiempo_inicio_ms: int)
signal partida_cancelada(motivo: String)
signal puntajes_actualizados
signal partida_terminada

const PUERTO_DEFECTO: int = 27015
const PUERTO_WEBSOCKET_DEFECTO: int = 27016
const MAX_JUGADORES: int = 8
const VERSION_PROTOCOLO: int = 5
const INTERVALO_LATIDO: float = 0.5
const TIMEOUT_SEG: float = 6.0
const MAX_PAYLOAD: int = 1 << 20
const CABECERA: int = 8

enum Estado { DESCONECTADO, HOSTEANDO, CONECTANDO, CONECTADO }

var estado: int = Estado.DESCONECTADO
var es_host: bool = false
var nombre_local: String = "Jugador"
## Foto de perfil local codificada en base64 (PNG 128x128) o "" si no hay.
var foto_local: String = ""
var error_ultimo: String = ""
var jugadores: Dictionary = {}
var mapa_actual: Dictionary = {}
var _listos: Dictionary = {}
var _esperando_listos: bool = false
var _tiempo_espera_listos: float = 0.0
const TIEMPO_MAX_ESPERA_LISTOS := 90.0
var partida_en_curso: bool = false

var _servidor: TCPServer = null
var _servidor_ws: TCPServer = null
var _conexiones: Dictionary = {}
var _conexiones_ws: Dictionary = {}
var _ws_bienvenida_enviada: Dictionary = {}
var _cliente: StreamPeerTCP = null
var _cliente_ws: WebSocketPeer = null
var _buf_cli: PackedByteArray = PackedByteArray()
var _buf_por_id: Dictionary = {}
var _ultimo_paquete: Dictionary = {}
var _acum_latido: float = 0.0
var _mi_id: int = 1
var _siguiente_id: int = 2
## reloj_local + _desfase_reloj = reloj_host (en ms).
var _desfase_reloj: float = 0.0
var _desfase_valido: bool = false
var _acum_sync: float = 0.0
var _sync_t0: int = 0
var _sync_mejor_rtt: float = 1e9
## Muestras recientes de desfase (ms) para quedarse con la mediana.
var _muestras_desfase: Array = []


func _ready() -> void:
	set_process(true)


func _exit_tree() -> void:
	desconectar()


func _process(delta: float) -> void:
	if es_host:
		_poll_servidor()
	else:
		_poll_cliente()

	if estado == Estado.DESCONECTADO:
		return

	_acum_latido += delta
	if _acum_latido >= INTERVALO_LATIDO:
		_acum_latido = 0.0
		_enviar_latido()

	_acum_sync += delta
	if _acum_sync >= 0.5:
		_acum_sync = 0.0
		_pedir_sync_reloj()
		_verificar_timeouts()

	if _esperando_listos:
		_tiempo_espera_listos -= delta
		if _tiempo_espera_listos <= 0.0:
			_cancelar_partida("Se agotó el tiempo esperando a que todos carguen el mapa.")


func _todos_listos() -> bool:
	for id in jugadores.keys():
		if not _listos.has(int(id)):
			return false
	return true


# ---------------------------------------------------------------- API publica

func activo() -> bool:
	return estado != Estado.DESCONECTADO


func hostear(puerto: int = PUERTO_DEFECTO, puerto_websocket: int = PUERTO_WEBSOCKET_DEFECTO) -> bool:
	desconectar()
	_servidor = TCPServer.new()
	var err := _servidor.listen(puerto, "*")
	if err != OK:
		error_ultimo = "No se pudo abrir el puerto TCP %d (error %d)" % [puerto, err]
		_servidor = null
		estado = Estado.DESCONECTADO
		estado_cambiado.emit()
		return false
	_servidor_ws = TCPServer.new()
	err = _servidor_ws.listen(puerto_websocket, "*")
	if err != OK:
		_servidor.stop()
		_servidor = null
		_servidor_ws = null
		error_ultimo = "No se pudo abrir el puerto WebSocket %d (error %d)" % [puerto_websocket, err]
		estado = Estado.DESCONECTADO
		estado_cambiado.emit()
		return false

	es_host = true
	_mi_id = 1
	_siguiente_id = 2
	error_ultimo = ""
	jugadores.clear()
	jugadores[1] = _nuevo_jugador(nombre_local, 1)
	jugadores[1]["foto"] = foto_local
	estado = Estado.HOSTEANDO
	estado_cambiado.emit()
	jugadores_cambiados.emit()
	return true


func _parsear_endpoint(entrada: String, puerto_defecto: int) -> Dictionary:
	var host := entrada.strip_edges()
	if host.begins_with("wss://") or host.begins_with("ws://"):
		var separador := host.find("://")
		var autoridad := host.substr(separador + 3).split("/", false, 1)[0]
		if autoridad.is_empty() or autoridad.contains("@") or autoridad.contains(" "):
			return {"valido": false, "error": "La URL WebSocket no tiene un host válido"}
		return {"valido": true, "host": host, "puerto": 0, "websocket": true}
	var puerto := puerto_defecto
	if host.begins_with("tcp://"):
		host = host.substr(6)

	if host.begins_with("["):
		var cierre := host.find("]")
		if cierre < 0:
			return {"valido": false, "error": "La dirección IPv6 debe cerrar con ]"}
		var resto := host.substr(cierre + 1)
		host = host.substr(1, cierre - 1)
		if resto != "":
			if not resto.begins_with(":") or not resto.substr(1).is_valid_int():
				return {"valido": false, "error": "Puerto inválido en la dirección"}
			puerto = int(resto.substr(1))
	elif host.find(":") == host.rfind(":") and host.find(":") >= 0:
		var separador := host.rfind(":")
		var puerto_texto := host.substr(separador + 1)
		if not puerto_texto.is_valid_int():
			return {"valido": false, "error": "Usa el formato host:puerto para el túnel"}
		host = host.substr(0, separador)
		puerto = int(puerto_texto)

	if host.is_empty():
		return {"valido": false, "error": "Escribe el host o la IP del servidor"}
	if puerto < 1 or puerto > 65535:
		return {"valido": false, "error": "El puerto debe estar entre 1 y 65535"}
	return {"valido": true, "host": host, "puerto": puerto, "websocket": false}


func unirse(direccion: String, puerto: int = PUERTO_DEFECTO) -> bool:
	desconectar()
	var endpoint := _parsear_endpoint(direccion, puerto)
	if not endpoint["valido"]:
		error_ultimo = str(endpoint["error"])
		estado_cambiado.emit()
		return false

	var host := str(endpoint["host"])
	if bool(endpoint.get("websocket", false)):
		_cliente_ws = WebSocketPeer.new()
		_cliente_ws.inbound_buffer_size = MAX_PAYLOAD + CABECERA
		_cliente_ws.outbound_buffer_size = MAX_PAYLOAD + CABECERA
		_cliente_ws.max_queued_packets = 64
		var err_ws := _cliente_ws.connect_to_url(host)
		if err_ws != OK:
			error_ultimo = "No se pudo iniciar WebSocket con %s (error %d)" % [host, err_ws]
			_cliente_ws = null
			estado = Estado.DESCONECTADO
			estado_cambiado.emit()
			return false
		es_host = false
		_mi_id = 0
		_buf_cli = PackedByteArray()
		error_ultimo = ""
		jugadores.clear()
		estado = Estado.CONECTANDO
		estado_cambiado.emit()
		return true
	var puerto_final := int(endpoint["puerto"])
	_cliente = StreamPeerTCP.new()
	var err := _cliente.connect_to_host(host, puerto_final)
	if err != OK:
		error_ultimo = "No se pudo conectar a %s:%d (error %d)" % [host, puerto_final, err]
		_cliente = null
		estado = Estado.DESCONECTADO
		estado_cambiado.emit()
		return false

	es_host = false
	_mi_id = 0
	_buf_cli = PackedByteArray()
	error_ultimo = ""
	jugadores.clear()
	estado = Estado.CONECTANDO
	estado_cambiado.emit()
	return true


func desconectar() -> void:
	if _servidor != null:
		_servidor.stop()
		_servidor = null
	if _servidor_ws != null:
		_servidor_ws.stop()
		_servidor_ws = null
	for id in _conexiones.keys():
		var c: StreamPeerTCP = _conexiones[id]
		if c != null:
			c.disconnect_from_host()
	_conexiones.clear()
	for id in _conexiones_ws.keys():
		var ws: WebSocketPeer = _conexiones_ws[id]
		if ws != null:
			ws.close()
	_conexiones_ws.clear()
	_ws_bienvenida_enviada.clear()
	_buf_por_id.clear()
	_ultimo_paquete.clear()

	if _cliente != null:
		_cliente.disconnect_from_host()
		_cliente = null
	if _cliente_ws != null:
		_cliente_ws.close()
		_cliente_ws = null
	_buf_cli = PackedByteArray()

	es_host = false
	_mi_id = 1
	_siguiente_id = 2
	jugadores.clear()
	mapa_actual.clear()
	partida_en_curso = false
	_acum_latido = 0.0
	_acum_sync = 0.0
	_desfase_reloj = 0.0
	_desfase_valido = false
	_sync_t0 = 0
	_sync_mejor_rtt = 1e9
	_muestras_desfase.clear()
	_esperando_listos = false
	_tiempo_espera_listos = 0.0
	_listos.clear()
	if estado != Estado.DESCONECTADO:
		estado = Estado.DESCONECTADO
		estado_cambiado.emit()
		jugadores_cambiados.emit()


func lista_ordenada() -> Array:
	var lista: Array = jugadores.values()
	lista.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	return lista


func seleccionar_mapa(mapa: Dictionary) -> void:
	mapa_actual = mapa.duplicate(true)


## El host avisa a los clientes que preparen el mapa. Cuando todos confirman
## con "listo", se fija el instante de arranque y se lanza la cuenta atras.
func iniciar_partida() -> void:
	if not es_host or not activo() or partida_en_curso or mapa_actual.is_empty():
		return
	partida_en_curso = true
	_esperando_listos = false
	_listos.clear()
	_listos[1] = true
	_enviar_todos({"t": "preparar", "mapa": mapa_actual})
	# Si no hay clientes conectados arranca de inmediato.
	if jugadores.size() <= 1:
		_lanzar_cuenta_atras()
	else:
		_tiempo_espera_listos = TIEMPO_MAX_ESPERA_LISTOS
		_esperando_listos = true


func _lanzar_cuenta_atras() -> void:
	if not es_host or not partida_en_curso or not _todos_listos():
		return
	_esperando_listos = false
	# Margen para que ambos lados terminen de cargar y se estabilicen.
	var inicio := Time.get_ticks_msec() + 4000
	_enviar_todos({"t": "iniciar", "mapa": mapa_actual, "inicio": inicio})
	partida_iniciada.emit(mapa_actual, inicio)


## El cliente confirma que ya tiene el mapa cargado y puede empezar.
func marcar_listo() -> void:
	if es_host:
		return
	_enviar_servidor({"t": "listo"})


func marcar_no_listo(motivo: String) -> void:
	if es_host:
		_cancelar_partida(motivo)
		return
	_enviar_servidor({"t": "fallo_preparacion", "motivo": motivo})


func _cancelar_partida(motivo: String) -> void:
	if not partida_en_curso:
		return
	if es_host:
		_enviar_todos({"t": "cancelar", "motivo": motivo})
	partida_en_curso = false
	_esperando_listos = false
	_tiempo_espera_listos = 0.0
	_listos.clear()
	partida_cancelada.emit(motivo)


## Convierte un instante del reloj del host al reloj local.
func reloj_local_desde_host(ms_host: int) -> int:
	return int(round(float(ms_host) - _desfase_reloj))


## Desfase actual en ms (reloj_local + desfase = reloj_host).
func desfase_reloj() -> float:
	return _desfase_reloj


func reloj_sincronizado() -> bool:
	return _desfase_valido


func enviar_puntaje(score: int, combo: int, acc: float) -> void:
	if not activo():
		return
	var j: Dictionary = jugadores.get(_mi_id, {})
	if j.is_empty():
		return
	j["score"] = score
	j["combo"] = combo
	j["acc"] = acc
	jugadores[_mi_id] = j

	if es_host:
		_enviar_todos({"t": "puntaje", "id": _mi_id, "score": score, "combo": combo, "acc": acc})
		puntajes_actualizados.emit()
	else:
		_enviar_servidor({"t": "puntaje", "score": score, "combo": combo, "acc": acc})


func enviar_nombre() -> void:
	if not activo():
		return
	var j: Dictionary = jugadores.get(_mi_id, {})
	if j.is_empty():
		return
	j["nombre"] = nombre_local
	j["foto"] = foto_local
	jugadores[_mi_id] = j
	if es_host:
		_enviar_todos({"t": "nombre", "id": _mi_id, "nombre": nombre_local, "foto": foto_local})
		jugadores_cambiados.emit()
	else:
		_enviar_servidor({"t": "nombre", "nombre": nombre_local, "foto": foto_local})


func finalizar_partida() -> void:
	if not es_host:
		return
	partida_en_curso = false
	_esperando_listos = false
	_tiempo_espera_listos = 0.0
	_listos.clear()
	_enviar_todos({"t": "fin"})
	partida_terminada.emit()


# ---------------------------------------------------------------- servidor

func _poll_servidor() -> void:
	if _servidor == null and _servidor_ws == null:
		return

	if _servidor != null:
		while _servidor.is_connection_available():
			var c := _servidor.take_connection()
			if c == null:
				continue
			if partida_en_curso or jugadores.size() >= MAX_JUGADORES:
				c.disconnect_from_host()
				continue
			c.set_no_delay(true)
			var id := _siguiente_id
			_siguiente_id += 1
			_conexiones[id] = c
			_buf_por_id[id] = PackedByteArray()
			_ultimo_paquete[id] = Time.get_ticks_msec()
			jugadores[id] = _nuevo_jugador("Jugador %d" % id, id)
			_enviar_a(id, {"t": "bienvenida", "id": id, "version": VERSION_PROTOCOLO, "foto": foto_local})
			_difundir_estado()
			jugadores_cambiados.emit()

	if _servidor_ws != null:
		while _servidor_ws.is_connection_available():
			var stream := _servidor_ws.take_connection()
			if stream == null:
				continue
			if partida_en_curso or jugadores.size() >= MAX_JUGADORES:
				stream.disconnect_from_host()
				continue
			var ws := WebSocketPeer.new()
			ws.inbound_buffer_size = MAX_PAYLOAD + CABECERA
			ws.outbound_buffer_size = MAX_PAYLOAD + CABECERA
			ws.max_queued_packets = 64
			var err := ws.accept_stream(stream)
			if err != OK:
				stream.disconnect_from_host()
				continue
			var id := _siguiente_id
			_siguiente_id += 1
			_conexiones_ws[id] = ws
			_buf_por_id[id] = PackedByteArray()
			_ultimo_paquete[id] = Time.get_ticks_msec()
			jugadores[id] = _nuevo_jugador("Jugador %d" % id, id)
			_difundir_estado()
			jugadores_cambiados.emit()

	for id in _conexiones.keys().duplicate():
		var c: StreamPeerTCP = _conexiones[id]
		if c == null:
			_quitar(id)
			continue
		c.poll()
		if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			# Estado transitorio: el timeout por paquetes decide la expulsion.
			continue
		var disponibles := c.get_available_bytes()
		if disponibles <= 0:
			continue
		var res: Array = c.get_partial_data(disponibles)
		if int(res[0]) != OK:
			continue
		_ultimo_paquete[id] = Time.get_ticks_msec()
		var buf: PackedByteArray = _buf_por_id.get(id, PackedByteArray())
		buf.append_array(res[1])
		_buf_por_id[id] = buf
		_drenar(id, true)

	for id in _conexiones_ws.keys().duplicate():
		var ws: WebSocketPeer = _conexiones_ws[id]
		if ws == null:
			_quitar(id)
			continue
		ws.poll()
		var estado_ws := ws.get_ready_state()
		if estado_ws == WebSocketPeer.STATE_CLOSED:
			_quitar(id)
			continue
		if estado_ws != WebSocketPeer.STATE_OPEN:
			continue
		if not _ws_bienvenida_enviada.has(id):
			_ws_bienvenida_enviada[id] = true
			_enviar_a(id, {"t": "bienvenida", "id": id, "version": VERSION_PROTOCOLO, "foto": foto_local})
			_difundir_estado()
		while ws.get_available_packet_count() > 0:
			var paquete := ws.get_packet()
			if ws.was_string_packet():
				_quitar(id)
				break
			_ultimo_paquete[id] = Time.get_ticks_msec()
			var buf: PackedByteArray = _buf_por_id.get(id, PackedByteArray())
			buf.append_array(paquete)
			_buf_por_id[id] = buf
			_drenar(id, true)
			if not _conexiones_ws.has(id):
				break


func _quitar(id: int) -> void:
	if _conexiones.has(id):
		var c: StreamPeerTCP = _conexiones[id]
		if c != null:
			c.disconnect_from_host()
		_conexiones.erase(id)
	if _conexiones_ws.has(id):
		var ws: WebSocketPeer = _conexiones_ws[id]
		if ws != null:
			ws.close()
		_conexiones_ws.erase(id)
	_ws_bienvenida_enviada.erase(id)
	_buf_por_id.erase(id)
	_ultimo_paquete.erase(id)
	if jugadores.erase(id):
		_difundir_estado()
		jugadores_cambiados.emit()
		if _esperando_listos and _todos_listos():
			_lanzar_cuenta_atras()


func _procesar_mensaje(id: int, msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"hola":
			if int(msg.get("version", -1)) != VERSION_PROTOCOLO:
				error_ultimo = "Un jugador usa una versión incompatible de Beatpulse."
				_quitar(id)
				return
			var j: Dictionary = jugadores.get(id, _nuevo_jugador("Jugador %d" % id, id))
			j["nombre"] = str(msg.get("nombre", "Jugador %d" % id))
			j["foto"] = str(msg.get("foto", ""))
			jugadores[id] = j
			_difundir_estado()
			jugadores_cambiados.emit()
		"puntaje":
			var j: Dictionary = jugadores.get(id, {})
			if j.is_empty():
				return
			j["score"] = int(msg.get("score", 0))
			j["combo"] = int(msg.get("combo", 0))
			j["acc"] = float(msg.get("acc", 0.0))
			jugadores[id] = j
			_enviar_todos({"t": "puntaje", "id": id, "score": j["score"], "combo": j["combo"], "acc": j["acc"]})
			puntajes_actualizados.emit()
		"nombre":
			var j: Dictionary = jugadores.get(id, {})
			if j.is_empty():
				return
			j["nombre"] = str(msg.get("nombre", j.get("nombre", "Jugador")))
			j["foto"] = str(msg.get("foto", j.get("foto", "")))
			jugadores[id] = j
			_enviar_todos({"t": "nombre", "id": id, "nombre": j["nombre"], "foto": j["foto"]})
			jugadores_cambiados.emit()
		"listo":
			if not _esperando_listos or not jugadores.has(id):
				return
			_listos[id] = true
			if _esperando_listos and _todos_listos():
				_lanzar_cuenta_atras()
		"fallo_preparacion":
			if not partida_en_curso or not jugadores.has(id):
				return
			_cancelar_partida("%s no pudo preparar el mapa: %s" % [
				str(jugadores.get(id, {}).get("nombre", "Un jugador")),
				str(msg.get("motivo", "error desconocido"))
			])
		"latido":
			pass
		"sync":
			_enviar_a(id, {"t": "sync_r", "t0": int(msg.get("t0", 0)), "th": Time.get_ticks_msec()})


func _difundir_estado() -> void:
	_enviar_todos({"t": "estado", "jugadores": _serializar_jugadores(), "mapa": mapa_actual})


func _serializar_jugadores() -> Array:
	var arr: Array = []
	for id in jugadores.keys():
		var j: Dictionary = jugadores[id]
		arr.append({
			"id": int(id),
			"nombre": str(j["nombre"]),
			"foto": str(j.get("foto", "")),
			"score": int(j["score"]),
			"combo": int(j["combo"]),
			"acc": float(j["acc"])
		})
	return arr


# ---------------------------------------------------------------- cliente

func _poll_cliente() -> void:
	if _cliente_ws != null:
		_poll_cliente_websocket()
		return
	if _cliente == null:
		return

	_cliente.poll()
	var st := _cliente.get_status()

	if estado == Estado.CONECTANDO:
		if st == StreamPeerTCP.STATUS_CONNECTED:
			_cliente.set_no_delay(true)
			estado = Estado.CONECTADO
			_ultimo_paquete[0] = Time.get_ticks_msec()
			_enviar_servidor({"t": "hola", "nombre": nombre_local, "foto": foto_local, "version": VERSION_PROTOCOLO})
			estado_cambiado.emit()
		elif st == StreamPeerTCP.STATUS_ERROR:
			error_ultimo = "No se pudo conectar al host"
			desconectar()
		return

	if st != StreamPeerTCP.STATUS_CONNECTED:
		# Godot puede reportar STATUS_NONE de forma transitoria; el timeout
		# por paquetes es la fuente de verdad para decidir la desconexion.
		return

	var disponibles := _cliente.get_available_bytes()
	if disponibles <= 0:
		return
	var res: Array = _cliente.get_partial_data(disponibles)
	if int(res[0]) != OK:
		return
	_ultimo_paquete[0] = Time.get_ticks_msec()
	_buf_cli.append_array(res[1])
	_drenar(0, false)

func _poll_cliente_websocket() -> void:
	_cliente_ws.poll()
	var estado_ws := _cliente_ws.get_ready_state()
	if estado_ws == WebSocketPeer.STATE_CLOSED:
		if estado != Estado.DESCONECTADO:
			error_ultimo = "Se cerró la conexión WebSocket"
			desconectar()
		return
	if estado_ws != WebSocketPeer.STATE_OPEN:
		return

	if estado == Estado.CONECTANDO:
		estado = Estado.CONECTADO
		_ultimo_paquete[0] = Time.get_ticks_msec()
		_enviar_servidor({"t": "hola", "nombre": nombre_local, "foto": foto_local, "version": VERSION_PROTOCOLO})
		estado_cambiado.emit()

	while _cliente_ws.get_available_packet_count() > 0:
		var paquete := _cliente_ws.get_packet()
		if _cliente_ws.was_string_packet():
			error_ultimo = "El servidor WebSocket envió un paquete de texto inesperado"
			desconectar()
			return
		_ultimo_paquete[0] = Time.get_ticks_msec()
		_buf_cli.append_array(paquete)
		_drenar(0, false)
		if estado == Estado.DESCONECTADO:
			return


func _procesar_mensaje_cliente(msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"bienvenida":
			if int(msg.get("version", -1)) != VERSION_PROTOCOLO:
				error_ultimo = "La versión del anfitrión no es compatible. Actualicen Beatpulse."
				desconectar()
				return
			_mi_id = int(msg.get("id", 0))
			if _mi_id <= 0:
				error_ultimo = "Version incompatible del host"
				desconectar()
				return
			var foto_host := str(msg.get("foto", ""))
			if foto_host != "":
				var jh: Dictionary = jugadores.get(1, _nuevo_jugador("Host", 1))
				jh["foto"] = foto_host
				jugadores[1] = jh
		"error":
			error_ultimo = str(msg.get("motivo", "El anfitrión rechazó la conexión."))
			desconectar()
		"estado":
			jugadores.clear()
			for j in msg.get("jugadores", []):
				if typeof(j) != TYPE_DICTIONARY:
					continue
				var jid := int(j.get("id", 0))
				var e := _nuevo_jugador(str(j.get("nombre", "Jugador")), jid)
				e["foto"] = str(j.get("foto", ""))
				e["score"] = int(j.get("score", 0))
				e["combo"] = int(j.get("combo", 0))
				e["acc"] = float(j.get("acc", 0.0))
				jugadores[jid] = e
			mapa_actual = msg.get("mapa", {})
			jugadores_cambiados.emit()
			puntajes_actualizados.emit()
		"puntaje":
			var id := int(msg.get("id", 0))
			if not jugadores.has(id):
				jugadores[id] = _nuevo_jugador("Jugador %d" % id, id)
			var j: Dictionary = jugadores[id]
			j["score"] = int(msg.get("score", 0))
			j["combo"] = int(msg.get("combo", 0))
			j["acc"] = float(msg.get("acc", 0.0))
			jugadores[id] = j
			puntajes_actualizados.emit()
		"nombre":
			var id := int(msg.get("id", 0))
			if not jugadores.has(id):
				jugadores[id] = _nuevo_jugador("Jugador %d" % id, id)
			var j: Dictionary = jugadores[id]
			j["nombre"] = str(msg.get("nombre", j.get("nombre", "Jugador")))
			j["foto"] = str(msg.get("foto", j.get("foto", "")))
			jugadores[id] = j
			jugadores_cambiados.emit()
		"preparar":
			mapa_actual = msg.get("mapa", {})
			partida_en_curso = true
			partida_preparar.emit(mapa_actual)
		"iniciar":
			mapa_actual = msg.get("mapa", {})
			partida_en_curso = true
			partida_iniciada.emit(mapa_actual, int(msg.get("inicio", 0)))
		"sync_r":
			var t0 := int(msg.get("t0", 0))
			var th := int(msg.get("th", 0))
			var t1 := Time.get_ticks_msec()
			if t0 <= 0 or th <= 0 or t1 < t0:
				return
			var rtt := float(t1 - t0)
			# Se descartan muestras con RTT alto: sesgan el desfase.
			if rtt > _sync_mejor_rtt * 2.5 + 40.0:
				return
			_sync_mejor_rtt = minf(_sync_mejor_rtt, rtt)
			var host_ahora := float(th) + rtt * 0.5
			var nuevo := host_ahora - float(t1)
			# La mediana de varias muestras ignora los picos de latencia que
			# hacian que un jugador arrancara desfasado respecto al otro.
			_muestras_desfase.append(nuevo)
			if _muestras_desfase.size() > 9:
				_muestras_desfase.pop_front()
			var ordenadas := _muestras_desfase.duplicate()
			ordenadas.sort()
			_desfase_reloj = float(ordenadas[ordenadas.size() / 2])
			_desfase_valido = true
		"fin":
			partida_en_curso = false
			partida_terminada.emit()
		"cancelar":
			partida_en_curso = false
			_esperando_listos = false
			_tiempo_espera_listos = 0.0
			_listos.clear()
			partida_cancelada.emit(str(msg.get("motivo", "El anfitrión canceló la partida.")))


# ---------------------------------------------------------------- framing

func _drenar(id: int, es_servidor: bool) -> void:
	var buf: PackedByteArray
	if es_servidor:
		buf = _buf_por_id.get(id, PackedByteArray())
	else:
		buf = _buf_cli

	var pos := 0
	var total := buf.size()
	while total - pos >= CABECERA:
		var largo := buf.decode_u32(pos)
		if largo <= 0 or largo > MAX_PAYLOAD:
			# Stream corrupto: se descarta todo para no quedar desincronizado.
			pos = total
			break
		if total - pos - CABECERA < largo:
			break
		var crc := buf.decode_u32(pos + 4)
		var payload := buf.slice(pos + CABECERA, pos + CABECERA + largo)
		pos += CABECERA + largo
		if _crc32(payload) != crc:
			continue
		var datos = JSON.parse_string(payload.get_string_from_utf8())
		if typeof(datos) != TYPE_DICTIONARY:
			continue
		if es_servidor:
			_procesar_mensaje(id, datos)
			if not _conexiones.has(id) and not _conexiones_ws.has(id):
				return
		else:
			_procesar_mensaje_cliente(datos)
			if estado == Estado.DESCONECTADO:
				return

	if pos > 0:
		buf = buf.slice(pos)
	if es_servidor:
		_buf_por_id[id] = buf
	else:
		_buf_cli = buf


func _empaquetar(msg: Dictionary) -> PackedByteArray:
	var payload := JSON.stringify(msg).to_utf8_buffer()
	var out := PackedByteArray()
	out.resize(CABECERA)
	out.encode_u32(0, payload.size())
	out.encode_u32(4, _crc32(payload))
	out.append_array(payload)
	return out


# ---------------------------------------------------------------- envio

func _enviar_latido() -> void:
	if es_host:
		_enviar_todos({"t": "latido"})
	else:
		_enviar_servidor({"t": "latido"})


func _verificar_timeouts() -> void:
	var ahora := Time.get_ticks_msec()
	if es_host:
		for id in _conexiones.keys().duplicate():
			var ultimo := int(_ultimo_paquete.get(id, ahora))
			if (ahora - ultimo) / 1000.0 > TIMEOUT_SEG:
				_quitar(id)
		for id in _conexiones_ws.keys().duplicate():
			var ultimo := int(_ultimo_paquete.get(id, ahora))
			if (ahora - ultimo) / 1000.0 > TIMEOUT_SEG:
				_quitar(id)
	else:
		var ultimo := int(_ultimo_paquete.get(0, ahora))
		if (ahora - ultimo) / 1000.0 > TIMEOUT_SEG:
			error_ultimo = "El host dejo de responder"
			desconectar()


func _enviar_todos(msg: Dictionary) -> void:
	var paquete := _empaquetar(msg)
	for id in _conexiones.keys():
		var c: StreamPeerTCP = _conexiones[id]
		if c == null:
			continue
		if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			continue
		c.put_data(paquete)
	for id in _conexiones_ws.keys():
		var ws: WebSocketPeer = _conexiones_ws[id]
		if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.put_packet(paquete)


func _enviar_a(id: int, msg: Dictionary) -> void:
	var c: StreamPeerTCP = _conexiones.get(id, null)
	if c != null:
		if c.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			c.put_data(_empaquetar(msg))
		return
	var ws: WebSocketPeer = _conexiones_ws.get(id, null)
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.put_packet(_empaquetar(msg))


func _enviar_servidor(msg: Dictionary) -> void:
	if _cliente_ws != null:
		if _cliente_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_cliente_ws.put_packet(_empaquetar(msg))
		return
	if _cliente == null:
		return
	if _cliente.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	_cliente.put_data(_empaquetar(msg))


func _pedir_sync_reloj() -> void:
	if estado != Estado.CONECTADO or es_host:
		return
	_sync_t0 = Time.get_ticks_msec()
	_enviar_servidor({"t": "sync", "t0": _sync_t0})


# ---------------------------------------------------------------- utilidades

func _nuevo_jugador(nombre: String, id: int = 0) -> Dictionary:
	return {"id": id, "nombre": nombre, "foto": "", "score": 0, "combo": 0, "acc": 0.0}


## CRC32 (polinomio IEEE) sobre el payload, para descartar paquetes corruptos.
static func _crc32(datos: PackedByteArray) -> int:
	var crc: int = 0xFFFFFFFF
	for b in datos:
		crc ^= b
		for _i in range(8):
			if crc & 1:
				crc = (crc >> 1) ^ 0xEDB88320
			else:
				crc >>= 1
	return crc ^ 0xFFFFFFFF


static func ip_local() -> String:
	var preferida := ""
	for ip in IP.get_local_addresses():
		if ip.contains(":"):
			continue
		if ip.begins_with("127.") or ip.begins_with("169.254."):
			continue
		if ip.begins_with("192.168.") or ip.begins_with("10."):
			return ip
		if preferida == "":
			preferida = ip
	return preferida if preferida != "" else "127.0.0.1"
