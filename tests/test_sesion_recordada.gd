extends SceneTree

const NetScript = preload("res://net_manager.gd")
const PERFIL := "perfil-prueba-recordar"
const CLAVE := "test-password-123"

func _initialize() -> void:
	call_deferred("_ejecutar")


func _esperar_conexion(red: NetManager) -> bool:
	var limite := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < limite:
		if red._lobby_ws != null and red._lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			return true
		await create_timer(0.02).timeout
	return false


func _esperar_autenticacion(red: NetManager) -> bool:
	var limite := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < limite:
		if red._cuenta_autenticada:
			return true
		await create_timer(0.02).timeout
	return false


func _ejecutar() -> void:
	var url := OS.get_environment("BEATPULSE_TEST_RELAY_URL")
	if url.is_empty():
		push_error("BEATPULSE_TEST_RELAY_URL debe apuntar a un relay aislado.")
		quit(1)
		return
	if OS.get_name() != "Linux":
		push_error("La prueba de sesión recordada requiere Linux.")
		quit(1)
		return
	var red := NetScript.new()
	root.add_child(red)
	red.iniciar_presencia(PERFIL, url)
	var nombre := "Sesion " + Crypto.new().generate_random_bytes(6).hex_encode()
	if not await _esperar_conexion(red) or not red.iniciar_sesion_cuenta(nombre, CLAVE, true, true):
		push_error("No se pudo iniciar el registro en el relay aislado.")
		quit(1)
		return
	if not await _esperar_autenticacion(red) or not red.cuenta_recordada:
		push_error("No se guardó la sesión autenticada.")
		quit(1)
		return
	var ruta: String = NetScript._ruta_sesion_recordada(PERFIL, url)
	var ruta_abs := ProjectSettings.globalize_path(ruta)
	var archivo := FileAccess.get_file_as_string(ruta)
	var cuenta := red.cuenta_id
	if not FileAccess.file_exists(ruta) or archivo.contains(CLAVE) \
	or FileAccess.get_unix_permissions(ruta_abs) != NetScript.PERMISOS_ARCHIVO_PRIVADO \
	or FileAccess.get_unix_permissions(ProjectSettings.globalize_path(NetScript.DIR_SESIONES_RECORDADAS)) != NetScript.PERMISOS_DIRECTORIO_PRIVADO:
		push_error("La sesión debe guardar solo el token con permisos privados.")
		quit(1)
		return
	red.queue_free()
	await process_frame

	FileAccess.set_unix_permissions(ruta_abs, NetScript.PERMISOS_ARCHIVO_PRIVADO | FileAccess.UNIX_READ_GROUP)
	red = NetScript.new()
	root.add_child(red)
	red.iniciar_presencia(PERFIL, url)
	if not red._cuenta_token.is_empty():
		push_error("No debe usarse una sesión con permisos de archivo inseguros.")
		quit(1)
		return
	red.queue_free()
	await process_frame
	FileAccess.set_unix_permissions(ruta_abs, NetScript.PERMISOS_ARCHIVO_PRIVADO)

	red = NetScript.new()
	root.add_child(red)
	red.iniciar_presencia("otro-perfil", url)
	if not red._cuenta_token.is_empty():
		push_error("Otro perfil no debe recuperar la sesión.")
		quit(1)
		return
	red.queue_free()
	await process_frame

	red = NetScript.new()
	root.add_child(red)
	red.iniciar_presencia(PERFIL, url)
	if not await _esperar_autenticacion(red) or red.cuenta_id != cuenta or not red.cuenta_recordada:
		push_error("La sesión no se restauró al reiniciar el cliente.")
		quit(1)
		return
	red.cerrar_sesion_cuenta()
	if FileAccess.file_exists(ruta):
		push_error("Cerrar sesión debe eliminar el token local.")
		quit(1)
		return
	var limite := Time.get_ticks_msec() + 10000
	while red._cierre_cuenta_pendiente and Time.get_ticks_msec() < limite:
		await create_timer(0.02).timeout
	if red._cierre_cuenta_pendiente:
		push_error("El servidor no confirmó el cierre de sesión.")
		quit(1)
		return
	red.queue_free()
	await process_frame
	print("Sesión recordada, aislamiento por perfil y cierre: OK")
	quit(0)
