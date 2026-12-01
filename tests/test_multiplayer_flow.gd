extends SceneTree

const NetScript = preload("res://net_manager.gd")

class DescargadorSimulado:
	extends Control
	signal descarga_automatica_terminada(exito: bool, ruta: String, mensaje: String)
	var solicitudes: Array = []
	func descargar_automatico(artista: String, titulo: String, version: String, id: int, huella: String) -> void:
		solicitudes.append([artista, titulo, version, id, huella])

func _initialize():
	call_deferred("_ejecutar")


func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	game.call("mostrar_multijugador")
	if game.get("panel_menu_principal").visible or not game.get("panel_multijugador").visible:
		push_error("La sala multijugador quedó superpuesta al menú principal")
		quit(1)
		return
	var direccion_mj := str(game.get("lbl_mj_direccion").text)
	if (
		not direccion_mj.contains("navegador de salas")
		or direccion_mj.contains(NetScript.ip_local())
	):
		push_error("El menú debe usar el navegador de salas sin mostrar la IP local")
		quit(1)
		return
	for nombre_tarjeta in ["TarjetaPerfilMJ", "TarjetaMapaMJ", "TarjetaConexionMJ", "TarjetaJugadoresMJ"]:
		if game.get("panel_multijugador").find_child(nombre_tarjeta, true, false) == null:
			push_error("Falta la sección visual %s en el rediseño multijugador" % nombre_tarjeta)
			quit(1)
			return
	if game.get("panel_multijugador").find_child("PanelSalasPublicasMJ", true, false) == null:
		push_error("Falta el navegador de salas públicas en el menú multijugador")
		quit(1)
		return
	var campo_nombre_sala: LineEdit = game.get("panel_multijugador").find_child(
		"NombreSalaPublicaMJ",
		true,
		false
	)
	if campo_nombre_sala == null or campo_nombre_sala.max_length != 48:
		push_error("Falta el campo para asignar un nombre a las salas públicas")
		quit(1)
		return
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	game.call("_unhandled_input", escape)
	if not game.get("panel_menu_principal").visible or game.get("panel_multijugador").visible:
		push_error("Escape no devolvió al menú principal desde multijugador")
		quit(1)
		return
	game.call("mostrar_multijugador")

	var ruta_mapa := "user://test_multiplayer_flow_%d.osz" % Time.get_ticks_usec()
	var packer := ZIPPacker.new()
	if packer.open(ruta_mapa) != OK:
		push_error("No se pudo crear el beatmap temporal para la prueba")
		quit(1)
		return
	packer.start_file("map.osu")
	packer.write_file("""osu file format v14
[General]
AudioLeadIn: 1000
[Metadata]
Title:Test map
Artist:Test artist
Version:Normal
BeatmapSetID:123456
[Difficulty]
CircleSize:4
ApproachRate:5
SliderMultiplier:1.4
SliderTickRate:1
[TimingPoints]
0,500,4,2,0,100,1,0
[HitObjects]
256,192,3000,1,0,0:0:0:0:
""".to_utf8_buffer())
	packer.close_file()
	packer.close()

	game.set("biblioteca_mapas", [{
		"ruta": ruta_mapa,
		"titulo": "Test map",
		"artista": "Test artist",
		"creador": "Test mapper",
		"preview_ms": -1,
		"dificultades": [{
			"archivo": "map.osu",
			"offset_id": "test",
			"version": "Normal",
			"notas": 1,
			"cs": 4.0,
			"ar": 5.0
		}]
	}])
	var hash_mapa := str(game.call("_calcular_hash_dificultad", ruta_mapa, "map.osu"))
	if hash_mapa.length() != 64:
		push_error("No se generó la huella SHA-256 de la dificultad")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	var metadatos: Dictionary = game.call("leer_metadatos_osz", ruta_mapa)
	if int(metadatos["dificultades"][0].get("beatmapset_id", 0)) != 123456:
		push_error("La biblioteca debe conservar el ID del beatmapset para el multijugador")
		quit(1)
		return
	var descargador = game.get("ventana_osu")
	var resultados_descarga: Array = []
	descargador.descarga_automatica_terminada.connect(
		func(ok: bool, ruta: String, _mensaje: String): resultados_descarga.append([ok, ruta])
	)
	var carpeta_mapas: String = BeatpulseStorage.directorio_mapas_importacion()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(carpeta_mapas))
	var titulo_unico := "prueba-%d" % Time.get_ticks_usec()
	var existente := "%s/123456 %s.osz" % [carpeta_mapas, titulo_unico]
	var archivo_existente := FileAccess.open(existente, FileAccess.WRITE)
	archivo_existente.store_string("mapa existente")
	archivo_existente.close()
	var temporal := "%s/.prueba-%d.part" % [carpeta_mapas, Time.get_ticks_usec()]
	if DirAccess.copy_absolute(ProjectSettings.globalize_path(ruta_mapa), ProjectSettings.globalize_path(temporal)) != OK:
		push_error("No se pudo preparar la descarga de prueba")
		quit(1)
		return
	descargador.set("_auto_activo", true)
	descargador.set("_auto_set_id", 123456)
	descargador.set("_auto_titulo", titulo_unico)
	descargador.set("_auto_hash_esperado", hash_mapa)
	descargador.set("_auto_ruta_temporal", temporal)
	descargador.call("_on_auto_descarga", HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	if resultados_descarga.size() != 1 or not resultados_descarga[0][0] or not FileAccess.file_exists(resultados_descarga[0][1]):
		push_error("La descarga debe guardar una dificultad con huella idéntica")
		quit(1)
		return
	if FileAccess.get_file_as_string(existente) != "mapa existente":
		push_error("La descarga no debe sobrescribir mapas existentes")
		quit(1)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(str(resultados_descarga[0][1])))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(existente))
	resultados_descarga.clear()
	DirAccess.copy_absolute(ProjectSettings.globalize_path(ruta_mapa), ProjectSettings.globalize_path(temporal))
	descargador.set("_auto_activo", true)
	descargador.set("_auto_ruta_temporal", temporal)
	descargador.set("_auto_hash_esperado", "0".repeat(64))
	descargador.set("_auto_mirror", descargador.MIRRORS_DESCARGA.size() - 1)
	descargador.set("_auto_busqueda_realizada", true)
	descargador.set("_auto_busqueda_alternativa", true)
	descargador.call("_on_auto_descarga", HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	if resultados_descarga.size() != 1 or resultados_descarga[0][0] or FileAccess.file_exists(temporal):
		push_error("Una descarga con huella distinta debe rechazarse y limpiarse")
		quit(1)
		return
	var descriptor_mapa := {
		"titulo": "Test map",
		"artista": "Test artist",
		"version": "Normal",
		"archivo": "map.osu",
		"hash_sha256": hash_mapa
	}
	if not game.call("_seleccionar_mapa_de_red", descriptor_mapa):
		push_error("Se rechazó la dificultad con huella idéntica")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	var hash_incorrecto := descriptor_mapa.duplicate()
	hash_incorrecto["hash_sha256"] = "0".repeat(64)
	if game.call("_seleccionar_mapa_de_red", hash_incorrecto, false) or str(game.get("_mj_error_mapa")) == "":
		push_error("Se aceptó una dificultad cuyo contenido no coincide")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	var descargador_simulado := DescargadorSimulado.new()
	root.add_child(descargador_simulado)
	game.set("ventana_osu", descargador_simulado)
	hash_incorrecto["beatmapset_id"] = 123456
	game.call("_seleccionar_mapa_de_red", hash_incorrecto)
	if descargador_simulado.solicitudes.size() != 1 or descargador_simulado.solicitudes[0][3] != 123456 or descargador_simulado.solicitudes[0][4] != "0".repeat(64):
		push_error("Una versión distinta instalada debe solicitar el beatmapset y la huella exactos")
		quit(1)
		return
	game.set("ventana_osu", descargador)
	game.get("_mj_mapa_pendiente").clear()
	descargador_simulado.queue_free()

	game.call("_abrir_selector_mapa_mj")
	if game.get("panel_menu_principal").visible or game.get("panel_multijugador").visible or not game.get("panel_selector").visible:
		push_error("El selector de mapas no reemplazó la sala")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return

	game.call("seleccionar_cancion", 0, 0)
	game.call("_volver_a_sala_mj")
	if not game.get("panel_multijugador").visible or game.get("panel_selector").visible:
		push_error("No se volvió a la sala desde el selector")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	if not str(game.get("lbl_mj_mapa").text).contains("Test map"):
		push_error("La selección de mapa no persistió al volver a la sala")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	if not game.call("_preparar_mapa_sin_iniciar"):
		push_error("No se pudo preparar el mapa seleccionado: %s" % game.get("error_carga_mapa"))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	game.call("_on_jugar_presionado")
	if game.get("panel_menu_principal").visible or game.get("panel_selector").visible or game.get("panel_multijugador").visible or not game.get("jugando"):
		push_error("El menú principal o la sala quedó visible durante la partida")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	game.call("volver_al_menu")

	var net := NetScript.new()
	root.add_child(net)
	net.es_host = true
	net.estado = NetScript.Estado.HOSTEANDO
	net.jugadores = {
		1: {"id": 1, "nombre": "Host"},
		2: {"id": 2, "nombre": "Cliente"}
	}
	net._listos = {1: true}
	net.partida_en_curso = true
	net._esperando_listos = true
	net._tiempo_espera_listos = 0.1
	var inicios: Array = []
	var cancelaciones: Array[String] = []
	net.partida_iniciada.connect(func(_mapa: Dictionary, _inicio: int): inicios.append(true))
	net.partida_cancelada.connect(func(motivo: String): cancelaciones.append(motivo))
	net.call("_lanzar_cuenta_atras")
	if not inicios.is_empty():
		push_error("La partida inició sin que todos confirmaran el mapa")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	net._process(0.2)
	if net.partida_en_curso or cancelaciones.is_empty():
		push_error("La espera agotada no canceló la partida incompleta")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return

	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
	net.queue_free()

	var host := NetScript.new()
	var client := NetScript.new()
	root.add_child(host)
	root.add_child(client)
	host.nombre_local = "Host de prueba"
	client.nombre_local = "Cliente de prueba"
	if not host.hostear(0, 0):
		push_error("No se pudo abrir un puerto TCP temporal para la prueba")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	var puerto := host._servidor.get_local_port()
	if not client.unirse("127.0.0.1", puerto):
		push_error("No se pudo conectar al host TCP local")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	for _i in range(120):
		await process_frame
		if host.jugadores.size() == 2 and client.jugadores.size() == 2 and client.estado == NetScript.Estado.CONECTADO:
			break
	if host.jugadores.size() != 2 or client.estado != NetScript.Estado.CONECTADO:
		push_error("La sala TCP local no completó la conexión de cliente")
		host.queue_free()
		client.queue_free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return

	var chat_host: Array = []
	var chat_cliente: Array = []
	host.mensaje_sala.connect(func(id: int, nombre: String, texto: String): chat_host.append([id, nombre, texto]))
	client.mensaje_sala.connect(func(id: int, nombre: String, texto: String): chat_cliente.append([id, nombre, texto]))
	client.enviar_mensaje_sala("Hola desde LAN")
	for _i in range(120):
		await process_frame
		if not chat_host.is_empty() and not chat_cliente.is_empty():
			break
	if chat_host.size() != 1 or chat_cliente.size() != 1 or chat_host[0][2] != "Hola desde LAN" or chat_cliente[0][2] != "Hola desde LAN":
		push_error("El chat LAN no llegó al host y al cliente")
		quit(1)
		return
	host.enviar_mensaje_sala("Hola del anfitrión")
	for _i in range(120):
		await process_frame
		if chat_cliente.size() == 2:
			break
	if chat_host.size() != 2 or chat_cliente.size() != 2 or chat_cliente[1][0] != 1:
		push_error("El chat del anfitrión no llegó al cliente")
		quit(1)
		return
	if client.enviar_mensaje_sala("x".repeat(257)) or client.enviar_mensaje_sala("línea\nextra"):
		push_error("Se aceptó un mensaje de chat inválido")
		quit(1)
		return

	var inicio_host: Array = []
	var inicio_cliente: Array = []
	var preparaciones_cliente: Array = []
	var cancelado_host: Array[String] = []
	var cancelado_cliente: Array[String] = []
	client.partida_preparar.connect(func(mapa: Dictionary): preparaciones_cliente.append(mapa))
	host.partida_iniciada.connect(func(_mapa: Dictionary, _inicio: int): inicio_host.append(true))
	client.partida_iniciada.connect(func(_mapa: Dictionary, _inicio: int): inicio_cliente.append(true))
	host.partida_cancelada.connect(func(motivo: String): cancelado_host.append(motivo))
	client.partida_cancelada.connect(func(motivo: String): cancelado_cliente.append(motivo))
	descriptor_mapa["hash_sha256"] = hash_mapa
	host.seleccionar_mapa(descriptor_mapa)
	host.iniciar_partida()
	for _i in range(30):
		await process_frame
		if not preparaciones_cliente.is_empty():
			break
	if preparaciones_cliente.is_empty() or not inicio_host.is_empty() or not inicio_cliente.is_empty():
		push_error("La partida avanzó antes de recibir la confirmación del cliente")
		host.queue_free()
		client.queue_free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return
	client.marcar_listo()
	for _i in range(120):
		await process_frame
		if not inicio_host.is_empty() and not inicio_cliente.is_empty():
			break
	if inicio_host.is_empty() or inicio_cliente.is_empty():
		push_error("Host y cliente no iniciaron después de preparar ambos mapas")
		host.queue_free()
		client.queue_free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return

	client.marcar_no_listo("Fallo de prueba")
	for _i in range(120):
		await process_frame
		if not cancelado_host.is_empty() and not cancelado_cliente.is_empty():
			break
	if cancelado_host.is_empty() or cancelado_cliente.is_empty():
		push_error("La cancelación de preparación no llegó a ambos jugadores")
		host.queue_free()
		client.queue_free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
		quit(1)
		return

	cancelado_host.clear()
	cancelado_cliente.clear()
	host.iniciar_partida()
	if client.cancelar_partida_host() or not host.cancelar_partida_host():
		push_error("Solo el anfitrión debe poder cancelar una partida")
		quit(1)
		return
	for _i in range(120):
		await process_frame
		if not cancelado_cliente.is_empty():
			break
	if cancelado_host.is_empty() or cancelado_cliente.is_empty():
		push_error("La cancelación del anfitrión no llegó al cliente")
		quit(1)
		return
	var id_cliente: int = client._mi_id
	if client.expulsar_jugador(1) or host.expulsar_jugador(1) or not host.expulsar_jugador(id_cliente):
		push_error("Solo el anfitrión debe poder expulsar a otro jugador")
		quit(1)
		return
	for _i in range(240):
		await process_frame
		if client.estado == NetScript.Estado.DESCONECTADO:
			break
	if host.jugadores.has(id_cliente) or client.estado != NetScript.Estado.DESCONECTADO:
		push_error("La expulsión LAN no cerró la conexión del jugador")
		quit(1)
		return

	host.queue_free()
	client.queue_free()
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
	print("Selector, carga validada y coordinación TCP de multijugador: OK")
	quit(0)
