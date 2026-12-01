extends SceneTree

const NetScript = preload("res://net_manager.gd")
const RELAY_URL := "ws://127.0.0.1:28137"

class FakeProfileManager:
	extends RefCounted

	var id_activo := "profile-a"
	var nombre := "Foto A"
	var foto := ""

	func nombre_activo() -> String:
		return nombre

	func foto_activa_base64(_tam: int = 128) -> String:
		return foto


class FakeGameRoot:
	extends Node

	var perfil_manager := FakeProfileManager.new()


func _initialize() -> void:
	call_deferred("_ejecutar")


func _ejecutar() -> void:
	var foto := _foto_prueba()
	if not NetScript._foto_base64_valida(foto):
		push_error("El cliente rechazó una foto PNG de 128x128")
		quit(1)
		return
	if NetScript._foto_base64_valida("user://perfiles/avatar.png"):
		push_error("El cliente aceptó una ruta local como foto de red")
		quit(1)
		return
	var foto_512 := _foto_con_dimension(512)
	var foto_513 := _foto_con_dimension(513)
	if not NetScript._foto_base64_valida(foto_512) or NetScript._foto_base64_valida(foto_513):
		push_error("El cliente no aplicó el límite de dimensiones 512x512")
		quit(1)
		return
	var cabecera_enorme := _foto_solo_cabecera(0x7FFFFFFF, 0x7FFFFFFF)
	if NetScript._foto_base64_valida(cabecera_enorme):
		push_error("El cliente aceptó un IHDR con dimensiones enormes")
		quit(1)
		return
	var bytes_demasiado_grandes := PackedByteArray()
	bytes_demasiado_grandes.resize(262145)
	if NetScript._foto_base64_valida(Marshalls.raw_to_base64(bytes_demasiado_grandes)):
		push_error("El cliente aceptó una foto mayor que 262144 bytes")
		quit(1)
		return

	var raiz_juego := FakeGameRoot.new()
	raiz_juego.perfil_manager.foto = foto
	root.add_child(raiz_juego)
	var primero = NetScript.new()
	var segundo = NetScript.new()
	raiz_juego.add_child(primero)
	root.add_child(segundo)
	segundo.configurar_perfil_online("profile-b", "Foto B", "")
	var snapshots_primero: Array = []
	var snapshots_segundo: Array = []
	var ranking_general: Array = []
	var ranking_mapa: Array = []
	primero.presencia_cambiada.connect(func(usuarios: Array):
		snapshots_primero.append(usuarios)
	)
	segundo.presencia_cambiada.connect(func(usuarios: Array):
		snapshots_segundo.append(usuarios)
	)
	primero.ranking_general_recibido.connect(func(
		entradas: Array,
		puesto: int,
		puntuacion: int,
		mapas: int
	):
		ranking_general.append({
			"entries": entradas,
			"rank": puesto,
			"score": puntuacion,
			"maps": mapas
		})
	)
	primero.ranking_global_recibido.connect(func(
		_clave: String,
		entradas: Array,
		_puesto: int,
		_score: int
	):
		ranking_mapa.append(entradas)
	)

	if not primero.iniciar_presencia("", RELAY_URL + "/lobby"):
		push_error("El cliente no pudo iniciar presencia: %s" % primero.error_lobby)
		_terminar(primero, segundo, raiz_juego)
		quit(1)
		return
	if not segundo.iniciar_presencia("profile-b", RELAY_URL + "/lobby"):
		push_error("El segundo cliente no pudo iniciar presencia: %s" % segundo.error_lobby)
		_terminar(primero, segundo, raiz_juego)
		quit(1)
		return

	for _i in range(240):
		await process_frame
		if primero._lobby_ws != null and segundo._lobby_ws != null \
		and primero._lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN \
		and segundo._lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			break
	if not primero.iniciar_sesion_cuenta("Foto A", "test-password-123", true) \
	or not segundo.iniciar_sesion_cuenta("Foto B", "test-password-123", true):
		push_error("No se pudo solicitar la creación de cuentas")
		quit(1)
		return
	for _i in range(600):
		await process_frame
		if primero._cuenta_autenticada and segundo._cuenta_autenticada:
			break
	if not primero._cuenta_autenticada or not segundo._cuenta_autenticada:
		push_error("Las cuentas no iniciaron sesión en el relay")
		quit(1)
		return
	var cuenta_a: String = primero.cuenta_id
	var cuenta_b: String = segundo.cuenta_id
	for _i in range(240):
		await process_frame
		if _buscar_usuario(segundo.presencias_online, cuenta_a) != null \
		and _buscar_usuario(segundo.presencias_online, cuenta_b) != null:
			break
	var perfil_a = _buscar_usuario(segundo.presencias_online, cuenta_a)
	if perfil_a == null or str(perfil_a.get("photo", "")) != foto:
		push_error("El relay no publicó la foto activa validada en presencia")
		_terminar(primero, segundo, raiz_juego)
		return
	if snapshots_primero.is_empty() or snapshots_segundo.is_empty():
		push_error("El cliente no emitió presencia_cambiada al recibir el snapshot")
		_terminar(primero, segundo, raiz_juego)
		return

	primero.estado = NetScript.Estado.HOSTEANDO
	for _i in range(120):
		await process_frame
		perfil_a = _buscar_usuario(segundo.presencias_online, cuenta_a)
		if perfil_a != null and str(perfil_a.get("status", "")) == "sala":
			break
	if perfil_a == null or str(perfil_a.get("status", "")) != "sala":
		push_error("El estado de presencia no cambió a sala")
		_terminar(primero, segundo, raiz_juego)
		return

	primero.partida_en_curso = true
	for _i in range(120):
		await process_frame
		perfil_a = _buscar_usuario(segundo.presencias_online, cuenta_a)
		if perfil_a != null and str(perfil_a.get("status", "")) == "jugando":
			break
	if perfil_a == null or str(perfil_a.get("status", "")) != "jugando":
		push_error("El estado de presencia no cambió a jugando")
		_terminar(primero, segundo, raiz_juego)
		return
	primero.partida_en_curso = false
	primero.estado = NetScript.Estado.DESCONECTADO
	for _i in range(120):
		await process_frame
		perfil_a = _buscar_usuario(segundo.presencias_online, cuenta_a)
		if perfil_a != null and str(perfil_a.get("status", "")) == "menu":
			break
	if perfil_a == null or str(perfil_a.get("status", "")) != "menu":
		push_error("El estado de presencia no regresó a menu")
		_terminar(primero, segundo, raiz_juego)
		return

	primero.enviar_puntaje_global("a".repeat(64), "profile-a", "Foto A", 500, 0.99, 10, RELAY_URL + "/lobby", ["DT", "HD"])
	primero.enviar_puntaje_global("b".repeat(64), "profile-a", "Foto A", 1200, 0.98, 20, RELAY_URL + "/lobby")
	segundo.enviar_puntaje_global("a".repeat(64), "profile-b", "Foto B", 1400, 0.97, 30, RELAY_URL + "/lobby")
	primero.enviar_puntaje_global("a".repeat(64), "profile-a", "Foto A", 100, 0.5, 1, RELAY_URL + "/lobby")
	primero.solicitar_ranking_general("profile-a", RELAY_URL + "/lobby")
	for _i in range(240):
		await process_frame
		if not ranking_general.is_empty():
			break
	if ranking_general.is_empty():
		push_error("No llegó la respuesta del ranking general")
		_terminar(primero, segundo, raiz_juego)
		return
	var resultado: Dictionary = ranking_general.back()
	if (
		int(resultado.get("rank", 0)) != 1
		or int(resultado.get("score", 0)) != 1700
		or int(resultado.get("maps", 0)) != 2
	):
		push_error("El cliente recibió un agregado general incorrecto: %s" % str(resultado))
		_terminar(primero, segundo, raiz_juego)
		return
	var entrada_a = _buscar_usuario(resultado.get("entries", []), cuenta_a)
	if entrada_a == null or str(entrada_a.get("photo", "")) != foto:
		push_error("El ranking general no incluyó la foto PNG del perfil")
		_terminar(primero, segundo, raiz_juego)
		return
	primero.solicitar_ranking_global("a".repeat(64), "profile-a", RELAY_URL + "/lobby")
	for _i in range(240):
		await process_frame
		if not ranking_mapa.is_empty():
			break
	if ranking_mapa.is_empty():
		push_error("No llegó la respuesta del ranking por mapa")
		_terminar(primero, segundo, raiz_juego)
		return
	var entrada_mapa_a = _buscar_usuario(ranking_mapa.back(), cuenta_a)
	if entrada_mapa_a == null or str(entrada_mapa_a.get("photo", "")) != foto:
		push_error("El ranking por mapa no incluyó la foto PNG del perfil")
		_terminar(primero, segundo, raiz_juego)
		return
	if entrada_mapa_a.get("mods", []) != ["DT", "HD"]:
		push_error("El ranking por mapa debe conservar los mods de la mejor puntuación")
		_terminar(primero, segundo, raiz_juego)
		quit(1)
		return

	primero._lobby_ws.close()
	for _i in range(240):
		await process_frame
		if primero._lobby_ws == null:
			break
	if primero._lobby_ws != null:
		push_error("La desconexión de prueba no se completó")
		quit(1)
		return
	primero.solicitar_salones_publicos(RELAY_URL + "/lobby")
	var actualizaciones: Array = []
	primero.ranking_global_actualizado.connect(func(clave: String, _puesto: int, _score: int): actualizaciones.append(clave))
	primero.enviar_puntaje_global("c".repeat(64), "profile-a", "Foto A", 700, 1.0, 20, RELAY_URL + "/lobby")
	for _i in range(600):
		await process_frame
		if primero._cuenta_autenticada and actualizaciones.has("c".repeat(64)):
			break
	if not primero._cuenta_autenticada or primero.cuenta_id != cuenta_a or not actualizaciones.has("c".repeat(64)):
		push_error("La sesión y el envío pendiente no se recuperaron tras reconectar")
		quit(1)
		return

	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	var red_juego = juego.red
	if red_juego._lobby_ws != null:
		red_juego._lobby_ws.close()
		red_juego._lobby_ws = null
	red_juego.iniciar_presencia(juego.perfil_manager.id_activo, RELAY_URL + "/lobby")
	juego.mostrar_ranking(true)
	for _i in range(240):
		await process_frame
		if juego.lista_usuarios_online_mj.get_child_count() >= 2 and juego.lista_ranking_servidor.get_child_count() >= 2:
			break
	var encontro_usuario := false
	for fila in juego.lista_usuarios_online_mj.get_children():
		if fila.find_child("Nombre", true, false).text == "Foto A" and fila.get_node("Foto").texture != null:
			encontro_usuario = true
	var encontro_ranking := false
	for fila in juego.lista_ranking_servidor.get_children():
		if fila.find_child("Nombre", true, false).text.contains("Foto A") and fila.get_node("Foto").texture != null:
			encontro_ranking = true
	if not encontro_usuario or not encontro_ranking:
		push_error("La interfaz no mostró la foto del perfil recibido desde el relay")
		juego.queue_free()
		_terminar(primero, segundo, raiz_juego)
		quit(1)
		return
	juego.queue_free()
	_terminar(primero, segundo, raiz_juego)
	await process_frame
	print("Fotos validadas, presencia y ranking general por mejores dificultades: OK")
	quit(0)


func _buscar_usuario(usuarios: Array, id: String):
	for usuario in usuarios:
		if typeof(usuario) == TYPE_DICTIONARY and str(usuario.get("profile_id", usuario.get("player_id", ""))) == id:
			return usuario
	return null


func _foto_prueba() -> String:
	return _foto_con_dimension(128)


func _foto_con_dimension(dimension: int) -> String:
	var image := Image.create(dimension, dimension, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.25, 0.6, 0.9, 1.0))
	return Marshalls.raw_to_base64(image.save_png_to_buffer())


func _foto_solo_cabecera(ancho: int, alto: int) -> String:
	var ihdr := PackedByteArray([
		(ancho >> 24) & 0xFF,
		(ancho >> 16) & 0xFF,
		(ancho >> 8) & 0xFF,
		ancho & 0xFF,
		(alto >> 24) & 0xFF,
		(alto >> 16) & 0xFF,
		(alto >> 8) & 0xFF,
		alto & 0xFF,
		8,
		6,
		0,
		0,
		0,
	])
	var png := PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13])
	var tipo := "IHDR".to_ascii_buffer()
	png.append_array(tipo)
	png.append_array(ihdr)
	var crc_datos := tipo.duplicate()
	crc_datos.append_array(ihdr)
	var crc: int = NetScript._crc32(crc_datos)
	png.append_array(PackedByteArray([
		(crc >> 24) & 0xFF,
		(crc >> 16) & 0xFF,
		(crc >> 8) & 0xFF,
		crc & 0xFF,
	]))
	return Marshalls.raw_to_base64(png)


func _terminar(primero: Node, segundo: Node, raiz_juego: Node) -> void:
	if primero.get_parent() != raiz_juego:
		primero.queue_free()
	segundo.queue_free()
	raiz_juego.queue_free()
