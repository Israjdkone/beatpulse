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
signal salas_publicas_cambiadas(salas: Array)
signal ranking_global_recibido(clave_mapa: String, entradas: Array, puesto_local: int, puntuacion_local: int)
signal ranking_global_actualizado(clave_mapa: String, puesto: int, puntuacion: int)
signal error_ranking_global(clave_mapa: String, mensaje: String)
signal ranking_general_recibido(entradas: Array, puesto_local: int, puntuacion_local: int, mapas_locales: int)
signal error_ranking_general(mensaje: String)
signal presencia_cambiada(usuarios: Array)
signal error_presencia(mensaje: String)
signal mensaje_sala(id: int, nombre: String, texto: String)
signal cuenta_cambiada(nombre: String, mensaje: String)
signal replay_respuesta(tipo: String, datos: Dictionary)
signal error_replay(mensaje: String)

const PUERTO_DEFECTO: int = 27015
const PUERTO_WEBSOCKET_DEFECTO: int = 27016
const MAX_JUGADORES: int = 8
const VERSION_PROTOCOLO: int = 6
const INTERVALO_LATIDO: float = 0.5
const TIMEOUT_SEG: float = 6.0
const MAX_PAYLOAD: int = 1 << 20
const CABECERA: int = 8
const MAX_LOBBY_MESSAGE_BYTES: int = 8 << 20
const MAX_ENTRADAS_RANKING: int = 10
const MAX_PRESENCIA_ENTRADAS: int = 32
const MAX_CHAT_CARACTERES: int = 256
const MAX_FOTO_BYTES: int = 256 << 10
const MAX_FOTO_BASE64: int = 349528
const MAX_FOTO_DIMENSION: int = 512
const INTERVALO_SINCRONIZAR_PERFIL: float = 2.0
const INTERVALO_REINTENTO_LOBBY: float = 5.0
const ENDPOINT_SALAS_PUBLICAS: String = "wss://juego.lecthorium.com/lobby"
const ENDPOINT_RELAY_PUBLICO: String = "wss://juego.lecthorium.com/sala"
const DIR_SESIONES_RECORDADAS := "user://sesiones_online"
const PERMISOS_DIRECTORIO_PRIVADO := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER | FileAccess.UNIX_EXECUTE_OWNER
const PERMISOS_ARCHIVO_PRIVADO := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER

enum Estado { DESCONECTADO, HOSTEANDO, CONECTANDO, CONECTADO }

var estado: int = Estado.DESCONECTADO
var es_host: bool = false
var nombre_local: String = "Jugador"
## Foto de perfil local codificada en base64 (PNG, hasta 512x512) o "" si no hay.
var foto_local: String = ""
var id_perfil_local: String = ""
var error_ultimo: String = ""
var jugadores: Dictionary = {}
var mapa_actual: Dictionary = {}
var presencias_online: Array = []
var _listos: Dictionary = {}
var _esperando_listos: bool = false
var _tiempo_espera_listos: float = 0.0
const TIEMPO_MAX_ESPERA_LISTOS := 300.0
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
var _acum_sincronizar_perfil: float = 0.0
var _acum_reintento_lobby: float = 0.0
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
var _finalizados: Dictionary = {}
var _lobby_ws: WebSocketPeer = null
var _lobby_refresh_enviado: bool = false
var _lobby_outbox: Array[Dictionary] = []
var _puntajes_en_transito: Dictionary = {}
var salas_publicas: Array = []
var error_lobby: String = ""
var _presencia_habilitada: bool = false
var _presencia_estado: String = ""
var _presencia_pendiente: bool = false
var _presencia_salida_pendiente: bool = false
var _perfil_online_pendiente: bool = false
var _relay_host_mode: bool = false
var _relay_create_sent: bool = false
var _relay_join_room_id: String = ""
var _relay_room_id: String = ""
var _nombre_sala_publica: String = ""
var cuenta_id: String = ""
var cuenta_nombre: String = ""
var cuenta_recordada := false
var _cuenta_token: String = ""
var _cuenta_autenticada: bool = false
var _cuenta_reanudacion_enviada: bool = false
var _cuenta_solicitud_pendiente: bool = false
var _cuenta_tiempo_espera: float = 0.0
var _perfil_vinculado_cuenta: String = ""
var _cuenta_endpoint: String = ""
var _cuenta_recordar_solicitado := false
var _cierre_cuenta_pendiente := false
var _cierre_cuenta_tiempo := 0.0
var _cierre_error_local := false
var _lobby_url: String = ""
var _replay_solicitud_pendiente := false
var _replay_tiempo_espera := 0.0
var _foto_comprobada := ""
var _foto_comprobada_valida := true


func _ready() -> void:
	set_process(true)


func _exit_tree() -> void:
	desconectar()
	if _lobby_ws != null:
		_lobby_ws.close()
		_lobby_ws = null


func _process(delta: float) -> void:
	if _cierre_cuenta_pendiente:
		_cierre_cuenta_tiempo -= delta
		if _cierre_cuenta_tiempo <= 0.0:
			_cierre_cuenta_pendiente = false
			cuenta_cambiada.emit("", "El servidor no confirmó el cierre de sesión.")
	if _replay_solicitud_pendiente:
		_replay_tiempo_espera -= delta
		if _replay_tiempo_espera <= 0.0:
			_replay_solicitud_pendiente = false
			error_replay.emit("El servidor no respondió a la solicitud de replay.")
			if _lobby_ws != null:
				_lobby_ws.close()
	if _cuenta_solicitud_pendiente or (_cuenta_reanudacion_enviada and not _cuenta_autenticada):
		_cuenta_tiempo_espera -= delta
		if _cuenta_tiempo_espera <= 0.0:
			if _lobby_ws != null:
				_lobby_ws.close()
			_limpiar_cuenta()
			cuenta_cambiada.emit("", "El servidor no respondió a la solicitud de cuenta. Inténtalo nuevamente.")
	if _presencia_habilitada:
		_acum_sincronizar_perfil += delta
		if _acum_sincronizar_perfil >= INTERVALO_SINCRONIZAR_PERFIL:
			_acum_sincronizar_perfil = 0.0
			_sincronizar_perfil_activo()
	if _relay_host_mode:
		_poll_servidor_publico()
	elif es_host:
		_poll_servidor()
	else:
		_poll_cliente()
	_poll_lobby()
	if _presencia_habilitada and _lobby_ws == null:
		_acum_reintento_lobby += delta
		if _acum_reintento_lobby >= INTERVALO_REINTENTO_LOBBY:
			_acum_reintento_lobby = 0.0
			_perfil_online_pendiente = true
			_presencia_pendiente = true
			solicitar_salones_publicos(_lobby_url if not _lobby_url.is_empty() else ENDPOINT_SALAS_PUBLICAS)
	else:
		_acum_reintento_lobby = 0.0

	if estado == Estado.DESCONECTADO:
		_actualizar_estado_presencia()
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
	_actualizar_estado_presencia()


func _todos_listos() -> bool:
	for id in jugadores.keys():
		if not _listos.has(int(id)):
			return false
	return true


func _todos_finalizados() -> bool:
	for id in jugadores.keys():
		if not _finalizados.has(int(id)):
			return false
	return true


# ---------------------------------------------------------------- API publica

func activo() -> bool:
	return estado != Estado.DESCONECTADO


func hostear(puerto: int = PUERTO_DEFECTO, puerto_websocket: int = PUERTO_WEBSOCKET_DEFECTO) -> bool:
	_sincronizar_perfil_activo()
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
	jugadores[1]["foto"] = _foto_local_validada()
	estado = Estado.HOSTEANDO
	estado_cambiado.emit()
	jugadores_cambiados.emit()
	return true


func hostear_publico(
	nombre_sala: String = "",
	direccion_relay: String = ENDPOINT_RELAY_PUBLICO
) -> bool:
	_sincronizar_perfil_activo()
	desconectar()
	_nombre_sala_publica = nombre_sala.strip_edges()
	if _nombre_sala_publica.is_empty():
		_nombre_sala_publica = "Sala de %s" % nombre_local
	var err := _conectar_websocket(direccion_relay)
	if err != OK:
		error_ultimo = "No se pudo iniciar la conexión al relay público (error %d)" % err
		estado = Estado.DESCONECTADO
		estado_cambiado.emit()
		return false
	_relay_host_mode = true
	_relay_create_sent = false
	_relay_room_id = ""
	es_host = true
	_mi_id = 1
	estado = Estado.CONECTANDO
	error_ultimo = ""
	jugadores.clear()
	_buf_cli = PackedByteArray()
	estado_cambiado.emit()
	return true


func solicitar_salones_publicos(direccion_directorio: String = ENDPOINT_SALAS_PUBLICAS) -> void:
	if _lobby_ws != null and _lobby_ws.get_ready_state() in [
		WebSocketPeer.STATE_CONNECTING,
		WebSocketPeer.STATE_OPEN
	]:
		if _lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_lobby_ws.send_text(JSON.stringify({"op": "refresh"}))
		return
	_lobby_ws = WebSocketPeer.new()
	_lobby_url = direccion_directorio
	_lobby_ws.inbound_buffer_size = MAX_LOBBY_MESSAGE_BYTES
	_lobby_ws.outbound_buffer_size = MAX_LOBBY_MESSAGE_BYTES
	_lobby_ws.max_queued_packets = 64
	var err := _lobby_ws.connect_to_url(direccion_directorio)
	if err != OK:
		_lobby_ws = null
		error_lobby = "No se pudo conectar al directorio de salas (error %d)" % err
		salas_publicas_cambiadas.emit([])
		return
	_lobby_refresh_enviado = false
	error_lobby = ""
	if _cuenta_token.is_empty() and not id_perfil_local.is_empty():
		_restaurar_sesion_recordada(id_perfil_local, direccion_directorio)


static func _endpoint_cuenta_seguro(endpoint: String) -> bool:
	if endpoint.begins_with("wss://"):
		return true
	var autoridad := endpoint.trim_prefix("ws://").get_slice("/", 0)
	for host_local in ["127.0.0.1:", "localhost:", "[::1]:"]:
		if endpoint.begins_with("ws://") and autoridad.begins_with(host_local):
			var puerto := autoridad.trim_prefix(host_local)
			return puerto.is_valid_int() and int(puerto) > 0 and int(puerto) <= 65535
	return false


static func _ruta_sesion_recordada(perfil: String, endpoint: String) -> String:
	return "%s/%s.json" % [DIR_SESIONES_RECORDADAS, (endpoint + "|" + perfil).sha256_text()]


func _guardar_sesion_recordada() -> bool:
	if OS.get_name() != "Linux" or _perfil_vinculado_cuenta.is_empty() or not _endpoint_cuenta_seguro(_cuenta_endpoint):
		return false
	var directorio := ProjectSettings.globalize_path(DIR_SESIONES_RECORDADAS)
	if DirAccess.make_dir_recursive_absolute(directorio) != OK \
	or FileAccess.set_unix_permissions(directorio, PERMISOS_DIRECTORIO_PRIVADO) != OK:
		push_error("No se pudo proteger el directorio de sesiones.")
		return false
	var ruta := ProjectSettings.globalize_path(_ruta_sesion_recordada(_perfil_vinculado_cuenta, _cuenta_endpoint))
	var archivo := FileAccess.open(ruta, FileAccess.WRITE)
	if archivo == null:
		push_error("No se pudo abrir el archivo de sesión para escritura.")
		return false
	if FileAccess.set_unix_permissions(ruta, PERMISOS_ARCHIVO_PRIVADO) != OK:
		archivo.close()
		if DirAccess.remove_absolute(ruta) != OK:
			push_error("No se pudo borrar el archivo de sesión sin proteger.")
		push_error("No se pudieron restringir los permisos del archivo de sesión.")
		return false
	archivo.store_string(JSON.stringify({
		"perfil": _perfil_vinculado_cuenta,
		"endpoint": _cuenta_endpoint,
		"id": cuenta_id,
		"nombre": cuenta_nombre,
		"token": _cuenta_token
	}))
	archivo.flush()
	var error := archivo.get_error()
	archivo.close()
	if error != OK:
		if DirAccess.remove_absolute(ruta) != OK:
			push_error("No se pudo borrar el archivo de sesión incompleto.")
		push_error("No se pudo guardar la sesión (error %d)." % error)
		return false
	return true


func _restaurar_sesion_recordada(perfil: String, endpoint: String) -> void:
	if OS.get_name() != "Linux" or not _endpoint_cuenta_seguro(endpoint):
		return
	var ruta := ProjectSettings.globalize_path(_ruta_sesion_recordada(perfil, endpoint))
	if not FileAccess.file_exists(ruta):
		return
	var directorio := ProjectSettings.globalize_path(DIR_SESIONES_RECORDADAS)
	if FileAccess.get_unix_permissions(directorio) != PERMISOS_DIRECTORIO_PRIVADO \
	or FileAccess.get_unix_permissions(ruta) != PERMISOS_ARCHIVO_PRIVADO:
		cuenta_cambiada.emit("", "Los permisos de la sesión guardada no son privados; inicia sesión nuevamente.")
		return
	var archivo := FileAccess.open(ruta, FileAccess.READ)
	if archivo == null or archivo.get_length() > 4096:
		cuenta_cambiada.emit("", "No se pudo leer la sesión guardada; inicia sesión nuevamente.")
		return
	var datos: Variant = JSON.parse_string(archivo.get_as_text())
	archivo.close()
	if typeof(datos) != TYPE_DICTIONARY or datos.get("perfil") != perfil or datos.get("endpoint") != endpoint \
	or typeof(datos.get("token")) != TYPE_STRING or str(datos["token"]).length() != 43 \
	or typeof(datos.get("nombre")) != TYPE_STRING or str(datos["nombre"]).is_empty():
		cuenta_cambiada.emit("", "La sesión guardada no es válida; inicia sesión nuevamente.")
		return
	cuenta_nombre = datos["nombre"]
	_cuenta_token = datos["token"]
	_cuenta_endpoint = endpoint
	_perfil_vinculado_cuenta = perfil
	cuenta_recordada = true
	cuenta_cambiada.emit(cuenta_nombre, "Reanudando sesión guardada...")


func _borrar_sesion_recordada(perfil: String, endpoint: String) -> bool:
	if OS.get_name() != "Linux" or perfil.is_empty() or endpoint.is_empty():
		return true
	var ruta := ProjectSettings.globalize_path(_ruta_sesion_recordada(perfil, endpoint))
	if not FileAccess.file_exists(ruta):
		return true
	var error := DirAccess.remove_absolute(ruta)
	if error != OK:
		push_error("No se pudo borrar la sesión guardada (error %d)." % error)
		return false
	return true


func iniciar_sesion_cuenta(nombre: String, clave: String, registrar: bool = false, recordar: bool = false) -> bool:
	if not cuenta_id.is_empty() or not _cuenta_token.is_empty() or _cuenta_solicitud_pendiente or _cierre_cuenta_pendiente:
		cuenta_cambiada.emit(cuenta_nombre, "Cierra la sesión actual o espera a que termine la solicitud.")
		return false
	if not _endpoint_cuenta_seguro(_lobby_url):
		cuenta_cambiada.emit(cuenta_nombre, "Las contraseñas solo se envían mediante WSS o al servidor local.")
		return false
	if recordar and OS.get_name() != "Linux":
		cuenta_cambiada.emit(cuenta_nombre, "Recordar sesión solo está disponible en Linux.")
		return false
	if _lobby_ws == null or _lobby_ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		cuenta_cambiada.emit(cuenta_nombre, "El servidor aún no está conectado. Inténtalo nuevamente.")
		return false
	if nombre.strip_edges().is_empty() or clave.length() < 10 or clave.length() > 128:
		cuenta_cambiada.emit(cuenta_nombre, "Escribe un nombre y una contraseña de 10 a 128 caracteres.")
		return false
	var error := _lobby_ws.send_text(JSON.stringify({
		"op": "account_register" if registrar else "account_login",
		"username": nombre.strip_edges(),
		"password": clave,
		"remember": recordar
	}))
	if error != OK:
		cuenta_cambiada.emit(cuenta_nombre, "No se pudo enviar la solicitud de cuenta (error %d)." % error)
		return false
	_cuenta_solicitud_pendiente = true
	_cuenta_recordar_solicitado = recordar
	_cuenta_endpoint = _lobby_url
	_perfil_vinculado_cuenta = id_perfil_local
	_cuenta_tiempo_espera = 15.0
	cuenta_cambiada.emit(cuenta_nombre, "Comprobando cuenta…")
	return true


func cerrar_sesion_cuenta() -> void:
	var borrada := _borrar_sesion_recordada(_perfil_vinculado_cuenta, _cuenta_endpoint)
	var socket_abierto := _lobby_ws != null and _lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN
	if socket_abierto and not _cuenta_autenticada and not _cuenta_reanudacion_enviada \
	and not _cuenta_token.is_empty() and _lobby_url == _cuenta_endpoint and _endpoint_cuenta_seguro(_lobby_url):
		var error_reanudar := _lobby_ws.send_text(JSON.stringify({"op": "account_resume", "token": _cuenta_token}))
		if error_reanudar != OK:
			_limpiar_cuenta()
			cuenta_cambiada.emit("", "No se pudo revocar la sesión en el servidor (error %d).%s" % [error_reanudar, "" if borrada else " No se pudo borrar el archivo local."])
			return
		_cuenta_reanudacion_enviada = true
	var puede_revocar := socket_abierto \
	and (_cuenta_autenticada or _cuenta_reanudacion_enviada or _cuenta_solicitud_pendiente)
	if puede_revocar:
		var error := _lobby_ws.send_text(JSON.stringify({"op": "account_logout"}))
		if error != OK:
			_lobby_ws.close()
			_limpiar_cuenta()
			cuenta_cambiada.emit("", "No se pudo revocar la sesión en el servidor (error %d).%s" % [error, "" if borrada else " No se pudo borrar el archivo local."])
			return
		_cierre_cuenta_pendiente = true
		_cierre_cuenta_tiempo = 15.0
		_cierre_error_local = not borrada
	_limpiar_cuenta()
	if not borrada:
		cuenta_cambiada.emit("", "No se pudo borrar la sesión guardada en este dispositivo.")
	elif not puede_revocar:
		cuenta_cambiada.emit("", "Sesión cerrada en este dispositivo; no se pudo revocar en el servidor sin conexión.")
	else:
		cuenta_cambiada.emit("", "Cerrando sesión...")


func _limpiar_cuenta() -> void:
	var solicitudes_restantes: Array[Dictionary] = []
	for solicitud in _lobby_outbox:
		if str(solicitud.get("command", {}).get("op", "")) == "leaderboard_submit":
			error_ranking_global.emit(str(solicitud.get("map_key", "")), "La sesión terminó antes de enviar la puntuación.")
		else:
			solicitudes_restantes.append(solicitud)
	_lobby_outbox = solicitudes_restantes
	cuenta_id = ""
	cuenta_nombre = ""
	_cuenta_token = ""
	_cuenta_autenticada = false
	_cuenta_solicitud_pendiente = false
	_cuenta_tiempo_espera = 0.0
	_cuenta_reanudacion_enviada = false
	_perfil_vinculado_cuenta = ""
	_cuenta_endpoint = ""
	_cuenta_recordar_solicitado = false
	cuenta_recordada = false
	_perfil_online_pendiente = false
	_presencia_pendiente = false


## Publica el perfil activo y mantiene presencia mientras este nodo siga vivo.
## El estado se deriva automáticamente: menu, sala o jugando.
func iniciar_presencia(
	id_perfil: String = "",
	direccion_directorio: String = ENDPOINT_SALAS_PUBLICAS
) -> bool:
	var id_limpio := id_perfil.strip_edges()
	if id_limpio.is_empty():
		id_limpio = _id_perfil_activo()
	if id_limpio.is_empty() or id_limpio.length() > 128:
		error_lobby = "El identificador del perfil no es válido."
		error_presencia.emit(error_lobby)
		return false
	id_perfil_local = id_limpio
	_sincronizar_perfil_activo()
	_presencia_habilitada = true
	_perfil_online_pendiente = true
	_presencia_pendiente = true
	solicitar_salones_publicos(direccion_directorio)
	_actualizar_estado_presencia(true)
	return _lobby_ws != null


## Actualiza los datos visibles del perfil y comparte la foto PNG activa.
func configurar_perfil_online(id_perfil: String, nombre: String, foto_base64: String) -> bool:
	var id_limpio := id_perfil.strip_edges()
	if id_limpio.is_empty() or id_limpio.length() > 128:
		error_lobby = "El identificador del perfil no es válido."
		error_presencia.emit(error_lobby)
		return false
	if not _perfil_vinculado_cuenta.is_empty() and _perfil_vinculado_cuenta != id_limpio:
		cerrar_sesion_cuenta()
	id_perfil_local = id_limpio
	nombre_local = nombre.strip_edges() if not nombre.strip_edges().is_empty() else "Jugador"
	foto_local = foto_base64 if _validar_foto_local(foto_base64) else ""
	_perfil_online_pendiente = true
	if _presencia_habilitada:
		_presencia_pendiente = true
		_actualizar_estado_presencia(true)
		if _lobby_ws == null or _lobby_ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			solicitar_salones_publicos()
		return _lobby_ws != null
	return true


func detener_presencia() -> void:
	_presencia_habilitada = false
	_presencia_pendiente = false
	if _lobby_ws != null and _lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		var error_envio := _lobby_ws.send_text(JSON.stringify({"op": "presence_leave"}))
		_presencia_salida_pendiente = error_envio != OK
	else:
		_presencia_salida_pendiente = true


func actualizar_presencia() -> void:
	if not _presencia_habilitada:
		return
	_perfil_online_pendiente = true
	_presencia_pendiente = true
	_actualizar_estado_presencia(true)
	if _lobby_ws == null or _lobby_ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		solicitar_salones_publicos()


func solicitar_ranking_global(
	clave_mapa: String,
	id_jugador: String,
	direccion_directorio: String = ENDPOINT_SALAS_PUBLICAS
) -> void:
	_sincronizar_perfil_activo()
	_registrar_perfil_para_lobby(id_jugador, direccion_directorio)
	_encolar_comando_lobby({
		"op": "leaderboard_get",
		"map_key": clave_mapa,
		"player_id": cuenta_id if not cuenta_id.is_empty() else id_jugador
	}, clave_mapa, direccion_directorio)


## Solicita el ranking general, suma de los mejores scores de cada dificultad
## guardados para el perfil. No es una métrica pp de osu!.
func solicitar_ranking_general(
	id_jugador: String,
	direccion_directorio: String = ENDPOINT_SALAS_PUBLICAS
) -> void:
	_sincronizar_perfil_activo()
	_registrar_perfil_para_lobby(id_jugador, direccion_directorio)
	_encolar_comando_lobby({
		"op": "leaderboard_general_get",
		"player_id": cuenta_id if not cuenta_id.is_empty() else id_jugador
	}, "", direccion_directorio)


func enviar_puntaje_global(
	clave_mapa: String,
	id_jugador: String,
	nombre_jugador: String,
	score: int,
	accuracy: float,
	max_combo: int,
	direccion_directorio: String = ENDPOINT_SALAS_PUBLICAS,
	mods: Array = [],
	replay: PackedByteArray = PackedByteArray(),
	solo_replay: bool = false
) -> void:
	if cuenta_id.is_empty():
		error_ranking_global.emit(clave_mapa, "Inicia sesión para publicar puntuaciones.")
		return
	_sincronizar_perfil_activo()
	nombre_local = nombre_jugador
	foto_local = _foto_local_validada()
	_registrar_perfil_para_lobby(id_jugador, direccion_directorio)
	var comando := {
		"op": "replay_save" if solo_replay else "leaderboard_submit",
		"map_key": clave_mapa,
		"player_id": cuenta_id,
		"name": cuenta_nombre,
		"photo": _foto_local_validada(),
		"score": score,
		"accuracy": accuracy,
		"max_combo": max_combo,
		"mods": mods
	}
	if not replay.is_empty():
		comando["replay"] = Marshalls.raw_to_base64(replay)
	_encolar_comando_lobby(comando, clave_mapa, direccion_directorio)


func solicitar_replay(comando: Dictionary, clave_mapa: String) -> void:
	if _replay_solicitud_pendiente:
		error_replay.emit("Ya hay una solicitud de replay en curso.")
		return
	if clave_mapa.length() != 64:
		error_replay.emit("Selecciona un mapa válido antes de solicitar una replay.")
		return
	if _lobby_outbox.size() >= 32:
		error_replay.emit("Demasiadas solicitudes pendientes.")
		return
	_replay_solicitud_pendiente = true
	_replay_tiempo_espera = 60.0
	_encolar_comando_lobby(comando, clave_mapa, ENDPOINT_SALAS_PUBLICAS)
	if _lobby_ws == null:
		_replay_solicitud_pendiente = false
		error_replay.emit(error_lobby if not error_lobby.is_empty() else "No se pudo conectar al servidor.")


func _registrar_perfil_para_lobby(id_jugador: String, direccion_directorio: String) -> void:
	var id_limpio := id_jugador.strip_edges()
	if id_limpio.is_empty() or id_limpio.length() > 128:
		return
	id_perfil_local = id_limpio
	if _lobby_ws == null or _lobby_ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		solicitar_salones_publicos(direccion_directorio)


func _encolar_comando_lobby(
	comando: Dictionary,
	clave_mapa: String,
	direccion_directorio: String
) -> void:
	var es_general := str(comando.get("op", "")) == "leaderboard_general_get"
	if not es_general and clave_mapa.length() != 64:
		error_ranking_global.emit(clave_mapa, "huella de mapa inválida")
		return
	if _lobby_outbox.size() >= 32:
		if es_general:
			error_ranking_general.emit("Demasiadas solicitudes pendientes.")
		else:
			error_ranking_global.emit(clave_mapa, "demasiadas solicitudes pendientes")
		return
	if _lobby_ws == null or _lobby_ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		solicitar_salones_publicos(direccion_directorio)
	if _lobby_ws == null:
		var error_conexion := error_lobby if not error_lobby.is_empty() else "No se pudo conectar al servidor."
		if es_general:
			error_ranking_general.emit(error_conexion)
		else:
			error_ranking_global.emit(clave_mapa, error_conexion)
		return
	_lobby_outbox.append({"command": comando, "map_key": clave_mapa})


func unirse_sala_publica(
	room_id: String,
	direccion_relay: String = ENDPOINT_RELAY_PUBLICO
) -> bool:
	if room_id.strip_edges().is_empty():
		error_ultimo = "La sala seleccionada no tiene un identificador válido."
		estado_cambiado.emit()
		return false
	_sincronizar_perfil_activo()
	desconectar()
	var err := _conectar_websocket(direccion_relay)
	if err != OK:
		error_ultimo = "No se pudo iniciar la conexión al relay público (error %d)" % err
		estado = Estado.DESCONECTADO
		estado_cambiado.emit()
		return false
	_relay_join_room_id = room_id
	estado = Estado.CONECTANDO
	error_ultimo = ""
	es_host = false
	_mi_id = 0
	_buf_cli = PackedByteArray()
	jugadores.clear()
	estado_cambiado.emit()
	return true


func _conectar_websocket(direccion: String) -> int:
	_cliente_ws = WebSocketPeer.new()
	_cliente_ws.inbound_buffer_size = MAX_PAYLOAD + CABECERA
	_cliente_ws.outbound_buffer_size = MAX_PAYLOAD + CABECERA
	_cliente_ws.max_queued_packets = 64
	var err := _cliente_ws.connect_to_url(direccion)
	if err != OK:
		_cliente_ws = null
	return err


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
	_sincronizar_perfil_activo()
	desconectar()
	var endpoint := _parsear_endpoint(direccion, puerto)
	if not endpoint["valido"]:
		error_ultimo = str(endpoint["error"])
		estado_cambiado.emit()
		return false

	var host := str(endpoint["host"])
	if bool(endpoint.get("websocket", false)):
		var err_ws := _conectar_websocket(host)
		if err_ws != OK:
			error_ultimo = "No se pudo iniciar WebSocket con %s (error %d)" % [host, err_ws]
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
	if _relay_host_mode and _cliente_ws != null and _cliente_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_cliente_ws.send_text(JSON.stringify({"op": "close_room"}))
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
	_relay_host_mode = false
	_relay_create_sent = false
	_relay_join_room_id = ""
	_relay_room_id = ""
	_nombre_sala_publica = ""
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
	_finalizados.clear()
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
	_actualizar_estado_sala_publica(partida_en_curso)

func expulsar_jugador(id: int) -> bool:
	if not es_host or not activo() or id <= 1 or not jugadores.has(id):
		return false
	if _relay_host_mode:
		if _cliente_ws == null or _cliente_ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
			error_ultimo = "No se pudo expulsar al jugador: el relay está desconectado."
			return false
		var error := _cliente_ws.send_text(JSON.stringify({"op": "kick_player", "player_id": id}))
		if error != OK:
			error_ultimo = "No se pudo expulsar al jugador (error %d)." % error
			return false
	else:
		_enviar_a(id, {"t": "error", "motivo": "El anfitrión te expulsó de la sala."})
		_quitar(id)
	return true


func cancelar_partida_host() -> bool:
	if not es_host or not activo() or not partida_en_curso:
		return false
	_cancelar_partida("El anfitrión canceló la partida.")
	return true


## El host avisa a los clientes que preparen el mapa. Cuando todos confirman
## con "listo", se fija el instante de arranque y se lanza la cuenta atras.
func iniciar_partida() -> void:
	if not es_host or not activo() or partida_en_curso or mapa_actual.is_empty():
		return
	partida_en_curso = true
	_esperando_listos = false
	_listos.clear()
	_finalizados.clear()
	_listos[1] = true
	_actualizar_estado_sala_publica(true)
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
	_actualizar_estado_sala_publica(true)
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
	_finalizados.clear()
	_actualizar_estado_sala_publica(false)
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
	_sincronizar_perfil_activo()
	var foto := _foto_local_validada()
	var j: Dictionary = jugadores.get(_mi_id, {})
	if j.is_empty():
		return
	j["nombre"] = nombre_local
	j["foto"] = foto
	jugadores[_mi_id] = j
	if es_host:
		_enviar_todos({"t": "nombre", "id": _mi_id, "nombre": nombre_local, "foto": foto})
		jugadores_cambiados.emit()
	else:
		_enviar_servidor({"t": "nombre", "nombre": nombre_local, "foto": foto})
	_actualizar_perfil_y_presencia()

func enviar_mensaje_sala(texto: String) -> bool:
	var limpio := _validar_mensaje_sala(texto)
	if limpio.is_empty() or estado not in [Estado.HOSTEANDO, Estado.CONECTADO] or not jugadores.has(_mi_id):
		return false
	if es_host:
		_retransmitir_mensaje_sala(_mi_id, limpio)
	else:
		_enviar_servidor({"t": "chat", "texto": limpio})
	return true


func _validar_mensaje_sala(texto: String) -> String:
	var limpio := texto.strip_edges()
	if limpio.is_empty() or limpio.length() > MAX_CHAT_CARACTERES:
		return ""
	for posicion in range(limpio.length()):
		var codigo := limpio.unicode_at(posicion)
		if codigo < 32 or codigo == 127:
			return ""
	return limpio


func _retransmitir_mensaje_sala(id: int, texto: String) -> void:
	if not jugadores.has(id):
		return
	var limpio := _validar_mensaje_sala(texto)
	if limpio.is_empty():
		return
	var nombre := str(jugadores[id].get("nombre", "Jugador"))
	_enviar_todos({"t": "chat", "id": id, "texto": limpio})
	mensaje_sala.emit(id, nombre, limpio)


func finalizar_partida() -> void:
	if not es_host:
		return
	partida_en_curso = false
	_esperando_listos = false
	_tiempo_espera_listos = 0.0
	_listos.clear()
	_finalizados.clear()
	_enviar_todos({"t": "fin"})
	_actualizar_estado_sala_publica(false)
	partida_terminada.emit()


func reportar_final_jugador() -> void:
	if not activo() or not partida_en_curso:
		return
	if es_host:
		_finalizados[_mi_id] = true
		if _todos_finalizados():
			finalizar_partida()
	else:
		_enviar_servidor({"t": "fin_jugador"})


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
			_enviar_a(id, {
				"t": "bienvenida",
				"id": id,
				"version": VERSION_PROTOCOLO,
				"foto": _foto_local_validada()
			})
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
			_enviar_a(id, {
				"t": "bienvenida",
				"id": id,
				"version": VERSION_PROTOCOLO,
				"foto": _foto_local_validada()
			})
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
	_finalizados.erase(id)
	if jugadores.erase(id):
		_difundir_estado()
		_actualizar_estado_sala_publica(partida_en_curso)
		jugadores_cambiados.emit()
		if _esperando_listos and _todos_listos():
			_lanzar_cuenta_atras()
		elif partida_en_curso and _todos_finalizados():
			finalizar_partida()


func _procesar_mensaje(id: int, msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"hola":
			if int(msg.get("version", -1)) != VERSION_PROTOCOLO:
				error_ultimo = "Un jugador usa una versión incompatible de Beatpulse."
				_quitar(id)
				return
			var j: Dictionary = jugadores.get(id, _nuevo_jugador("Jugador %d" % id, id))
			j["nombre"] = str(msg.get("nombre", "Jugador %d" % id))
			j["foto"] = _foto_base64_validada(str(msg.get("foto", "")))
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
		"fin_jugador":
			if not partida_en_curso or not jugadores.has(id):
				return
			_finalizados[id] = true
			if _todos_finalizados():
				finalizar_partida()
		"chat":
			if typeof(msg.get("texto")) == TYPE_STRING:
				_retransmitir_mensaje_sala(id, msg["texto"])
		"nombre":
			var j: Dictionary = jugadores.get(id, {})
			if j.is_empty():
				return
			j["nombre"] = str(msg.get("nombre", j.get("nombre", "Jugador")))
			j["foto"] = _foto_base64_validada(str(msg.get("foto", j.get("foto", ""))))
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
			"foto": _foto_base64_validada(str(j.get("foto", ""))),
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
			_enviar_servidor({
				"t": "hola",
				"nombre": nombre_local,
				"foto": _foto_local_validada(),
				"version": VERSION_PROTOCOLO
			})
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
	if estado_ws == WebSocketPeer.STATE_CONNECTING:
		return

	if estado == Estado.CONECTANDO and estado_ws == WebSocketPeer.STATE_OPEN:
		estado = Estado.CONECTADO
		_ultimo_paquete[0] = Time.get_ticks_msec()
		if _relay_join_room_id.is_empty():
			_enviar_servidor({
				"t": "hola",
				"nombre": nombre_local,
				"foto": _foto_local_validada(),
				"version": VERSION_PROTOCOLO
			})
		else:
			_cliente_ws.send_text(JSON.stringify({"op": "join_room", "room_id": _relay_join_room_id}))
		estado_cambiado.emit()

	while _cliente_ws.get_available_packet_count() > 0:
		var paquete := _cliente_ws.get_packet()
		if _cliente_ws.was_string_packet():
			var control = JSON.parse_string(paquete.get_string_from_utf8())
			if typeof(control) != TYPE_DICTIONARY:
				error_ultimo = "El relay envió un mensaje de control inválido."
				desconectar()
				return
			match str(control.get("op", "")):
				"room_joined":
					_relay_room_id = str(control.get("room_id", ""))
				"room_error":
					error_ultimo = str(control.get("reason", "No se pudo unir a la sala."))
					desconectar()
					return
				"host_disconnected":
					error_ultimo = "El anfitrión cerró la sala."
					desconectar()
					return
				"room_kicked":
					error_ultimo = str(control.get("reason", "El anfitrión te expulsó de la sala."))
					desconectar()
					return
				_:
					error_ultimo = "El relay envió un mensaje de control inesperado."
					desconectar()
					return
			continue
		_ultimo_paquete[0] = Time.get_ticks_msec()
		_buf_cli.append_array(paquete)
		_drenar(0, false)
		if estado == Estado.DESCONECTADO:
			return
	if estado_ws == WebSocketPeer.STATE_CLOSED and estado != Estado.DESCONECTADO:
		var motivo_cierre := _cliente_ws.get_close_reason().strip_edges()
		error_ultimo = motivo_cierre.left(120) if not motivo_cierre.is_empty() else "Se cerró la conexión WebSocket"
		desconectar()


func _poll_servidor_publico() -> void:
	if _cliente_ws == null:
		return
	_cliente_ws.poll()
	var ws_state := _cliente_ws.get_ready_state()
	if ws_state == WebSocketPeer.STATE_CLOSED:
		error_ultimo = "Se perdió la conexión con el relay público."
		desconectar()
		return
	if ws_state != WebSocketPeer.STATE_OPEN:
		return
	if not _relay_create_sent:
		_relay_create_sent = true
		_cliente_ws.send_text(JSON.stringify({
			"op": "create_room",
			"name": _nombre_sala_publica,
			"host": nombre_local
		}))
	while _cliente_ws.get_available_packet_count() > 0:
		var paquete := _cliente_ws.get_packet()
		if _cliente_ws.was_string_packet():
			var control = JSON.parse_string(paquete.get_string_from_utf8())
			if typeof(control) == TYPE_DICTIONARY:
				_procesar_control_relay_host(control)
			continue
		if paquete.size() <= 4:
			continue
		var id := int(paquete.decode_u32(0))
		if not jugadores.has(id):
			continue
		_ultimo_paquete[id] = Time.get_ticks_msec()
		var buf: PackedByteArray = _buf_por_id.get(id, PackedByteArray())
		buf.append_array(paquete.slice(4))
		_buf_por_id[id] = buf
		_drenar(id, true)


func _procesar_control_relay_host(control: Dictionary) -> void:
	match str(control.get("op", "")):
		"room_created":
			_relay_room_id = str(control.get("room_id", ""))
			_mi_id = 1
			_siguiente_id = 2
			jugadores.clear()
			jugadores[1] = _nuevo_jugador(nombre_local, 1)
			jugadores[1]["foto"] = _foto_local_validada()
			estado = Estado.HOSTEANDO
			error_ultimo = ""
			_actualizar_estado_sala_publica(false)
			estado_cambiado.emit()
			jugadores_cambiados.emit()
		"peer_joined":
			var id := int(control.get("player_id", 0))
			if id <= 1 or id > MAX_JUGADORES:
				return
			_siguiente_id = maxi(_siguiente_id, id + 1)
			jugadores[id] = _nuevo_jugador("Jugador %d" % id, id)
			_ultimo_paquete[id] = Time.get_ticks_msec()
			_enviar_a(id, {
				"t": "bienvenida",
				"id": id,
				"version": VERSION_PROTOCOLO,
				"foto": _foto_local_validada()
			})
			_difundir_estado()
			jugadores_cambiados.emit()
			puntajes_actualizados.emit()
		"peer_left":
			_quitar(int(control.get("player_id", 0)))
		"room_error":
			error_ultimo = str(control.get("reason", "El relay rechazó la sala."))
			desconectar()
		_:
			error_ultimo = "El relay envió un mensaje de control inesperado."
			desconectar()


func _poll_lobby() -> void:
	if _lobby_ws == null:
		return
	_lobby_ws.poll()
	var ws_state := _lobby_ws.get_ready_state()
	if ws_state == WebSocketPeer.STATE_CLOSED:
		error_lobby = "Se perdió la conexión con el directorio de salas."
		if _cierre_cuenta_pendiente:
			_cierre_cuenta_pendiente = false
			cuenta_cambiada.emit("", "Se perdió la conexión antes de confirmar el cierre de sesión.")
		_lobby_ws = null
		_lobby_refresh_enviado = false
		_cuenta_autenticada = false
		_cuenta_reanudacion_enviada = false
		_cuenta_solicitud_pendiente = false
		if _replay_solicitud_pendiente:
			_replay_solicitud_pendiente = false
			error_replay.emit("Se perdió la conexión antes de recibir la replay.")
		for solicitud in _lobby_outbox:
			var operacion_pendiente := str(solicitud.get("command", {}).get("op", ""))
			if operacion_pendiente.begins_with("replay_") and operacion_pendiente != "replay_save":
				continue
			if operacion_pendiente == "leaderboard_general_get":
				error_ranking_general.emit("Se perdió la conexión con el servidor.")
			else:
				error_ranking_global.emit(
					str(solicitud.get("map_key", "")),
					"se perdió la conexión con el servidor"
				)
		_lobby_outbox.clear()
		for clave in _puntajes_en_transito:
			error_ranking_global.emit(str(clave), "Se perdió la conexión antes de confirmar el envío.")
		_puntajes_en_transito.clear()
		presencias_online.clear()
		presencia_cambiada.emit([])
		salas_publicas.clear()
		salas_publicas_cambiadas.emit([])
		return
	if ws_state != WebSocketPeer.STATE_OPEN:
		return
	if not _lobby_refresh_enviado:
		_lobby_refresh_enviado = true
		_lobby_ws.send_text(JSON.stringify({"op": "refresh"}))
	if not _cuenta_token.is_empty() and not _cuenta_autenticada and not _cuenta_reanudacion_enviada:
		if _lobby_url != _cuenta_endpoint or not _endpoint_cuenta_seguro(_lobby_url):
			_limpiar_cuenta()
			cuenta_cambiada.emit("", "No se puede reanudar la sesión en otro servidor o por una conexión insegura.")
			return
		var error_sesion := _lobby_ws.send_text(JSON.stringify({"op": "account_resume", "token": _cuenta_token}))
		if error_sesion != OK:
			error_lobby = "No se pudo reanudar la sesión (error %d)." % error_sesion
			cuenta_cambiada.emit(cuenta_nombre, error_lobby)
		else:
			_cuenta_reanudacion_enviada = true
			_cuenta_tiempo_espera = 15.0
	if _presencia_salida_pendiente:
		if _lobby_ws.send_text(JSON.stringify({"op": "presence_leave"})) == OK:
			_presencia_salida_pendiente = false
	if _perfil_online_pendiente and _cuenta_autenticada:
		var error_perfil := _lobby_ws.send_text(JSON.stringify({
			"op": "profile_update",
			"profile_id": id_perfil_local,
			"name": nombre_local,
			"photo": _foto_local_validada()
		}))
		if error_perfil == OK:
			_perfil_online_pendiente = false
		else:
			error_lobby = "No se pudo enviar el perfil online (error %d)." % error_perfil
			error_presencia.emit(error_lobby)
	if _presencia_pendiente and _presencia_habilitada and _cuenta_autenticada:
		var error_presencia_envio := _lobby_ws.send_text(JSON.stringify({
			"op": "presence_update",
			"profile_id": id_perfil_local,
			"name": nombre_local,
			"photo": _foto_local_validada(),
			"status": _presencia_estado if not _presencia_estado.is_empty() else "menu"
		}))
		if error_presencia_envio == OK:
			_presencia_pendiente = false
		else:
			error_lobby = "No se pudo actualizar la presencia (error %d)." % error_presencia_envio
			error_presencia.emit(error_lobby)
	while not _lobby_outbox.is_empty():
		if str(_lobby_outbox[0].get("command", {}).get("op", "")) in ["leaderboard_submit", "replay_save"] and not _cuenta_autenticada:
			break
		var solicitud: Dictionary = _lobby_outbox.pop_front()
		var err := _lobby_ws.send_text(JSON.stringify(solicitud.get("command", {})))
		if err == OK and str(solicitud.get("command", {}).get("op", "")) in ["leaderboard_submit", "replay_save"]:
			var clave_enviada := str(solicitud.get("map_key", ""))
			_puntajes_en_transito[clave_enviada] = int(_puntajes_en_transito.get(clave_enviada, 0)) + 1
		if err != OK:
			var operacion_fallida := str(solicitud.get("command", {}).get("op", ""))
			if operacion_fallida.begins_with("replay_") and operacion_fallida != "replay_save":
				_replay_solicitud_pendiente = false
				error_replay.emit("No se pudo enviar la solicitud (error %d)." % err)
			elif operacion_fallida == "leaderboard_general_get":
				error_ranking_general.emit("No se pudo enviar la solicitud (error %d)." % err)
			else:
				error_ranking_global.emit(
					str(solicitud.get("map_key", "")),
					"No se pudo enviar la solicitud (error %d)" % err
				)
	while _lobby_ws.get_available_packet_count() > 0:
		var paquete := _lobby_ws.get_packet()
		if not _lobby_ws.was_string_packet():
			continue
		var mensaje = JSON.parse_string(paquete.get_string_from_utf8())
		if typeof(mensaje) != TYPE_DICTIONARY:
			continue
		match str(mensaje.get("op", "")):
			"replay_data", "replay_list", "replay_imported", "replay_exported":
				_replay_solicitud_pendiente = false
				replay_respuesta.emit(str(mensaje["op"]), mensaje)
			"replay_saved":
				_confirmar_puntaje_en_transito(str(mensaje.get("map_key", "")))
				replay_respuesta.emit("replay_saved", mensaje)
			"replay_error":
				_replay_solicitud_pendiente = false
				error_replay.emit(str(mensaje.get("reason", "No se pudo procesar la replay.")))
			"account_authenticated":
				if _cierre_cuenta_pendiente:
					continue
				var recordar_solicitado := _cuenta_recordar_solicitado
				var era_recordada := cuenta_recordada
				cuenta_id = str(mensaje.get("account_id", ""))
				cuenta_nombre = str(mensaje.get("username", ""))
				_cuenta_token = str(mensaje.get("token", ""))
				_cuenta_autenticada = not cuenta_id.is_empty() and not _cuenta_token.is_empty()
				_cuenta_solicitud_pendiente = false
				_cuenta_reanudacion_enviada = false
				_cuenta_recordar_solicitado = false
				_cuenta_tiempo_espera = 0.0
				_perfil_vinculado_cuenta = id_perfil_local
				_perfil_online_pendiente = _cuenta_autenticada
				_presencia_pendiente = _cuenta_autenticada and _presencia_habilitada
				var aviso := "Sesión iniciada." if _cuenta_autenticada else "Respuesta de cuenta inválida."
				if _cuenta_autenticada and (recordar_solicitado or era_recordada):
					if mensaje.get("remembered", false) != true:
						if not _borrar_sesion_recordada(_perfil_vinculado_cuenta, _cuenta_endpoint):
							aviso = "El servidor no recordó la sesión y no se pudo borrar el archivo local."
						else:
							aviso = "El servidor no pudo recordar la sesión; comprueba que esté actualizado."
						cuenta_recordada = false
					elif recordar_solicitado:
						cuenta_recordada = _guardar_sesion_recordada()
						aviso = "Sesión recordada en este dispositivo." if cuenta_recordada else "Sesión iniciada, pero no se pudo guardar de forma privada."
				cuenta_cambiada.emit(cuenta_nombre, aviso)
			"account_error":
				if _cierre_cuenta_pendiente:
					continue
				var razon := str(mensaje.get("reason", "No se pudo iniciar sesión."))
				if not _cuenta_autenticada and _cuenta_reanudacion_enviada:
					if not _borrar_sesion_recordada(_perfil_vinculado_cuenta, _cuenta_endpoint):
						razon += " No se pudo borrar la sesión guardada."
					_limpiar_cuenta()
				elif _cuenta_solicitud_pendiente:
					_limpiar_cuenta()
				_cuenta_solicitud_pendiente = false
				cuenta_cambiada.emit(cuenta_nombre, razon)
			"account_logged_out":
				if _cierre_cuenta_pendiente:
					_cierre_cuenta_pendiente = false
					cuenta_cambiada.emit("", "El servidor cerró la sesión, pero no se pudo borrar el archivo local." if _cierre_error_local else "Sesión cerrada.")
			"account_expired":
				if _cierre_cuenta_pendiente:
					continue
				var razon := str(mensaje.get("reason", "La sesión ha vencido."))
				if mensaje.get("token_revoked", true) != false \
				and not _borrar_sesion_recordada(_perfil_vinculado_cuenta, _cuenta_endpoint):
					razon += " No se pudo borrar la sesión guardada."
				_limpiar_cuenta()
				cuenta_cambiada.emit("", razon)
			"lobby_error":
				if _cuenta_solicitud_pendiente:
					_cuenta_solicitud_pendiente = false
					cuenta_cambiada.emit(cuenta_nombre, str(mensaje.get("reason", "El servidor rechazó la solicitud.")))
				elif _cuenta_reanudacion_enviada and not _cuenta_autenticada:
					_limpiar_cuenta()
					cuenta_cambiada.emit("", "El servidor no pudo reanudar la sesión.")
				elif _replay_solicitud_pendiente:
					_replay_solicitud_pendiente = false
					error_replay.emit(str(mensaje.get("reason", "El servidor rechazó la solicitud.")))
			"rooms":
				var recibidas: Array = []
				for sala in mensaje.get("rooms", []):
					if typeof(sala) == TYPE_DICTIONARY:
						recibidas.append(sala)
				salas_publicas = recibidas
				error_lobby = ""
				salas_publicas_cambiadas.emit(salas_publicas.duplicate(true))
			"leaderboard":
				var entradas: Array = []
				for entrada in mensaje.get("entries", []):
					if entradas.size() >= MAX_ENTRADAS_RANKING:
						break
					if typeof(entrada) == TYPE_DICTIONARY:
						var entrada_mapa_limpia: Dictionary = entrada.duplicate(true)
						entrada_mapa_limpia["photo"] = _foto_base64_validada(
							str(entrada_mapa_limpia.get("photo", ""))
						)
						entradas.append(entrada_mapa_limpia)
				ranking_global_recibido.emit(
					str(mensaje.get("map_key", "")),
					entradas,
					int(mensaje.get("player_rank", 0)),
					int(mensaje.get("player_score", 0))
				)
			"leaderboard_general":
				var entradas_generales: Array = []
				for entrada in mensaje.get("entries", []):
					if entradas_generales.size() >= MAX_ENTRADAS_RANKING:
						break
					if typeof(entrada) == TYPE_DICTIONARY:
						var entrada_general_limpia: Dictionary = entrada.duplicate(true)
						entrada_general_limpia["photo"] = _foto_base64_validada(
							str(entrada_general_limpia.get("photo", ""))
						)
						entradas_generales.append(entrada_general_limpia)
				ranking_general_recibido.emit(
					entradas_generales,
					int(mensaje.get("player_rank", 0)),
					int(mensaje.get("player_score", 0)),
					int(mensaje.get("maps_played", 0))
				)
			"score_submitted":
				_confirmar_puntaje_en_transito(str(mensaje.get("map_key", "")))
				ranking_global_actualizado.emit(
					str(mensaje.get("map_key", "")),
					int(mensaje.get("rank", 0)),
					int(mensaje.get("score", 0))
				)
			"leaderboard_error":
				if str(mensaje.get("scope", "")) == "submit":
					_confirmar_puntaje_en_transito(str(mensaje.get("map_key", "")))
				if str(mensaje.get("scope", "")) == "general":
					error_ranking_general.emit(str(mensaje.get("reason", "Solicitud rechazada.")))
				else:
					error_ranking_global.emit(
						str(mensaje.get("map_key", "")),
						str(mensaje.get("reason", "solicitud rechazada"))
					)
			"presence":
				var usuarios: Array = []
				for usuario in mensaje.get("users", []):
					if usuarios.size() >= MAX_PRESENCIA_ENTRADAS:
						break
					if typeof(usuario) == TYPE_DICTIONARY:
						var usuario_limpio: Dictionary = usuario.duplicate(true)
						if (
							str(usuario_limpio.get("profile_id", "")).length() > 128
							or str(usuario_limpio.get("name", "")).length() > 24
							or not (str(usuario_limpio.get("status", "")) in ["menu", "sala", "jugando"])
						):
							continue
						usuario_limpio["photo"] = _foto_base64_validada(
							str(usuario_limpio.get("photo", ""))
						)
						usuarios.append(usuario_limpio)
				presencias_online = usuarios
				presencia_cambiada.emit(presencias_online.duplicate(true))
			"presence_error":
				error_lobby = str(mensaje.get("reason", "Datos de presencia rechazados."))
				error_presencia.emit(error_lobby)
			"profile_error":
				error_lobby = str(mensaje.get("reason", "Datos de perfil rechazados."))
				error_presencia.emit(error_lobby)

func _confirmar_puntaje_en_transito(clave: String) -> void:
	if not _puntajes_en_transito.has(clave):
		return
	var restantes := int(_puntajes_en_transito[clave]) - 1
	if restantes <= 0:
		_puntajes_en_transito.erase(clave)
	else:
		_puntajes_en_transito[clave] = restantes


func _actualizar_estado_sala_publica(en_partida: bool = false) -> void:
	if not _relay_host_mode or _relay_room_id.is_empty() or _cliente_ws == null:
		return
	if _cliente_ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var titulo_mapa := ""
	if not mapa_actual.is_empty():
		titulo_mapa = str(mapa_actual.get("titulo", ""))
	_cliente_ws.send_text(JSON.stringify({
		"op": "room_update",
		"name": _nombre_sala_publica,
		"map": titulo_mapa,
		"playing": en_partida
	}))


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
			var foto_host := _foto_base64_validada(str(msg.get("foto", "")))
			if foto_host != "":
				var jh: Dictionary = jugadores.get(1, _nuevo_jugador("Host", 1))
				jh["foto"] = foto_host
				jugadores[1] = jh
			if not _relay_join_room_id.is_empty():
				_relay_join_room_id = ""
				_enviar_servidor({
					"t": "hola",
					"nombre": nombre_local,
					"foto": _foto_local_validada(),
					"version": VERSION_PROTOCOLO
				})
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
				e["foto"] = _foto_base64_validada(str(j.get("foto", "")))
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
			j["foto"] = _foto_base64_validada(str(msg.get("foto", j.get("foto", ""))))
			jugadores[id] = j
			jugadores_cambiados.emit()
		"chat":
			var id := int(msg.get("id", 0))
			if jugadores.has(id) and typeof(msg.get("texto")) == TYPE_STRING:
				var texto := _validar_mensaje_sala(msg["texto"])
				if not texto.is_empty():
					mensaje_sala.emit(id, str(jugadores[id].get("nombre", "Jugador")), texto)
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
			if (
				not _conexiones.has(id)
				and not _conexiones_ws.has(id)
				and not (_relay_host_mode and jugadores.has(id))
			):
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
		if _relay_host_mode:
			for id in jugadores.keys():
				if int(id) == _mi_id:
					continue
				var ultimo := int(_ultimo_paquete.get(id, ahora))
				if (ahora - ultimo) / 1000.0 > TIMEOUT_SEG:
					_quitar(int(id))
			return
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
	if _relay_host_mode:
		if _cliente_ws != null and _cliente_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_cliente_ws.send_text(JSON.stringify({
				"op": "broadcast",
				"data": Marshalls.raw_to_base64(paquete)
			}))
		return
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
	if _relay_host_mode:
		if (
			id > 1
			and jugadores.has(id)
			and _cliente_ws != null
			and _cliente_ws.get_ready_state() == WebSocketPeer.STATE_OPEN
		):
			_cliente_ws.send_text(JSON.stringify({
				"op": "send",
				"player_id": id,
				"data": Marshalls.raw_to_base64(_empaquetar(msg))
			}))
		return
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


func _actualizar_estado_presencia(forzar: bool = false) -> void:
	if not _presencia_habilitada:
		return
	var estado_nuevo := "menu"
	if estado != Estado.DESCONECTADO:
		estado_nuevo = "jugando" if partida_en_curso else "sala"
	if forzar or estado_nuevo != _presencia_estado:
		_presencia_estado = estado_nuevo
		_presencia_pendiente = true


func _actualizar_perfil_y_presencia() -> void:
	if id_perfil_local.is_empty():
		return
	_perfil_online_pendiente = true
	if _presencia_habilitada:
		_presencia_pendiente = true
		if _lobby_ws == null or _lobby_ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			solicitar_salones_publicos()


func _manager_perfil_activo():
	var padre := get_parent()
	if padre == null:
		return null
	for propiedad: Dictionary in padre.get_property_list():
		if str(propiedad.get("name", "")) == "perfil_manager":
			var manager = padre.get("perfil_manager")
			if (
				manager != null
				and is_instance_valid(manager)
				and manager.has_method("foto_activa_base64")
				and manager.has_method("nombre_activo")
			):
				return manager
	return null


func _id_perfil_activo() -> String:
	var manager = _manager_perfil_activo()
	return str(manager.get("id_activo")) if manager != null else ""


func _sincronizar_perfil_activo() -> void:
	var manager = _manager_perfil_activo()
	if manager == null:
		return
	var perfil_id := str(manager.get("id_activo"))
	var nombre := str(manager.call("nombre_activo"))
	var foto := str(manager.call("foto_activa_base64", 128))
	if not _validar_foto_local(foto):
		foto = ""
	if (
		(not perfil_id.is_empty() and id_perfil_local != perfil_id)
		or nombre_local != nombre
		or foto_local != foto
	):
		if not perfil_id.is_empty() and perfil_id.length() <= 128:
			id_perfil_local = perfil_id
		nombre_local = nombre
		foto_local = foto
		_perfil_online_pendiente = true
		if _presencia_habilitada:
			_presencia_pendiente = true


func _foto_local_validada() -> String:
	if not _validar_foto_local(foto_local):
		foto_local = ""
	return foto_local

func _validar_foto_local(foto: String) -> bool:
	if foto != _foto_comprobada:
		_foto_comprobada = foto
		_foto_comprobada_valida = _foto_base64_valida(foto)
	return _foto_comprobada_valida


static func _foto_base64_valida(foto: String) -> bool:
	if foto.is_empty():
		return true
	if foto.length() > MAX_FOTO_BASE64 or foto.length() % 4 != 0:
		return false
	var relleno := 0
	var inicio_relleno := false
	for indice in range(foto.length()):
		var caracter := foto.unicode_at(indice)
		if caracter == 61:
			inicio_relleno = true
			relleno += 1
			if relleno > 2 or indice < foto.length() - 2:
				return false
		elif inicio_relleno:
			return false
		elif not (
			(caracter >= 65 and caracter <= 90)
			or (caracter >= 97 and caracter <= 122)
			or (caracter >= 48 and caracter <= 57)
			or caracter == 43
			or caracter == 47
		):
			return false
	var bytes := Marshalls.base64_to_raw(foto)
	if (
		bytes.is_empty()
		or bytes.size() > MAX_FOTO_BYTES
		or Marshalls.raw_to_base64(bytes) != foto
	):
		return false
	if (
		bytes.size() < 33
		or bytes.slice(0, 8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10])
		or _png_u32_be(bytes, 8) != 13
		or bytes.slice(12, 16) != "IHDR".to_ascii_buffer()
	):
		return false
	var ancho := _png_u32_be(bytes, 16)
	var alto := _png_u32_be(bytes, 20)
	if (
		ancho <= 0
		or alto <= 0
		or ancho > MAX_FOTO_DIMENSION
		or alto > MAX_FOTO_DIMENSION
		or _png_u32_be(bytes, 29) != _crc32(bytes.slice(12, 29))
	):
		return false
	var imagen := Image.new()
	if imagen.load_png_from_buffer(bytes) != OK:
		return false
	return (
		imagen.get_width() > 0
		and imagen.get_height() > 0
		and imagen.get_width() <= MAX_FOTO_DIMENSION
		and imagen.get_height() <= MAX_FOTO_DIMENSION
	)


static func _png_u32_be(bytes: PackedByteArray, offset: int) -> int:
	return (
		(int(bytes[offset]) << 24)
		| (int(bytes[offset + 1]) << 16)
		| (int(bytes[offset + 2]) << 8)
		| int(bytes[offset + 3])
	)


static func _foto_base64_validada(foto: String) -> String:
	return foto if _foto_base64_valida(foto) else ""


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
