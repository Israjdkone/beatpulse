extends SceneTree

func _initialize() -> void:
	call_deferred("_ejecutar")

func _ejecutar() -> void:
	var endpoint := OS.get_environment("BEATPULSE_TEST_RELAY_URL")
	if endpoint.is_empty():
		push_error("BEATPULSE_TEST_RELAY_URL debe apuntar a un relay aislado.")
		quit(1)
		return
	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	if juego.red._lobby_ws != null:
		juego.red._lobby_ws.close()
		juego.red._lobby_ws = null
	juego.red.solicitar_salones_publicos(endpoint)
	for _i in range(240):
		await process_frame
		if juego.red._lobby_ws != null and juego.red._lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			break
	juego.mostrar_perfiles()
	var abrir := juego.panel_perfiles.find_child("AbrirCuentaOnline", true, false) as Button
	abrir.pressed.emit()
	var dialogo := juego.capa_ui.find_child("DialogoCuentaOnline", true, false) as AcceptDialog
	var crear := dialogo.find_child("CrearCuenta", true, false) as Button
	juego.campo_cuenta_nombre.text = "Cuenta UI %d" % Time.get_ticks_usec()
	juego.campo_cuenta_clave.text = "test-password-123"
	crear.pressed.emit()
	if not juego.campo_cuenta_clave.text.is_empty():
		push_error("La contraseña no debe permanecer en el campo después de enviarse")
		quit(1)
		return
	for _i in range(600):
		await process_frame
		if juego.red._cuenta_autenticada:
			break
	if not juego.red._cuenta_autenticada or not juego.lbl_cuenta_online.text.contains("Cuenta UI"):
		push_error("La interfaz no registró y mostró la cuenta online: %s" % juego.lbl_estado_cuenta.text)
		quit(1)
		return
	var perfil_guardado := FileAccess.get_file_as_string("user://perfiles.json")
	if perfil_guardado.contains("test-password-123") or perfil_guardado.contains(juego.red._cuenta_token):
		push_error("El perfil local no debe guardar la contraseña ni el token")
		quit(1)
		return
	var nuevo: Dictionary = juego.perfil_manager.crear_perfil("Otro perfil")
	juego.perfil_manager.activar(nuevo["id"])
	if not juego.red.cuenta_id.is_empty() or not juego.lbl_cuenta_online.text.contains("sin iniciar"):
		push_error("Cambiar de perfil local debe cerrar la cuenta vinculada")
		quit(1)
		return
	juego.queue_free()
	await process_frame
	print("Cuenta online en interfaz, credenciales temporales y cambio de perfil: OK")
	quit(0)
