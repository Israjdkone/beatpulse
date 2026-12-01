extends SceneTree

var url := ""

func _initialize() -> void:
	call_deferred("_ejecutar")


func _usar_relay_aislado(juego: Node) -> void:
	if juego.red._lobby_ws != null:
		juego.red._lobby_ws.close()
		juego.red._lobby_ws = null
	juego.red.iniciar_presencia(juego.perfil_manager.id_activo, url)


func _esperar(condicion: Callable) -> bool:
	var limite := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < limite:
		if condicion.call():
			return true
		await create_timer(0.02).timeout
	return false


func _ejecutar() -> void:
	url = OS.get_environment("BEATPULSE_TEST_RELAY_URL")
	if url.is_empty():
		push_error("BEATPULSE_TEST_RELAY_URL debe apuntar a un relay aislado.")
		quit(1)
		return
	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	_usar_relay_aislado(juego)
	if not await _esperar(func(): return juego.red._lobby_ws != null and juego.red._lobby_ws.get_ready_state() == WebSocketPeer.STATE_OPEN):
		push_error("No se conectó el relay aislado.")
		quit(1)
		return
	var dialogo := juego.capa_ui.find_child("DialogoCuentaOnline", true, false) as AcceptDialog
	var recordar := dialogo.find_child("RecordarSesion", true, false) as CheckBox
	var crear := dialogo.find_child("CrearCuenta", true, false) as Button
	if recordar == null or recordar.disabled or crear == null:
		push_error("No aparece la opción de mantener sesión iniciada.")
		quit(1)
		return
	juego.campo_cuenta_nombre.text = "UI " + Crypto.new().generate_random_bytes(6).hex_encode()
	juego.campo_cuenta_clave.text = "test-password-123"
	recordar.button_pressed = true
	crear.pressed.emit()
	if not juego.campo_cuenta_clave.text.is_empty() \
	or not await _esperar(func(): return juego.red._cuenta_autenticada):
		push_error("La interfaz no inició sesión o no limpió la contraseña.")
		quit(1)
		return
	var nombre: String = juego.red.cuenta_nombre
	if not juego.red.cuenta_recordada:
		push_error("La opción de la interfaz no guardó la sesión.")
		quit(1)
		return
	juego.queue_free()
	await process_frame

	juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	_usar_relay_aislado(juego)
	if not await _esperar(func(): return juego.red._cuenta_autenticada) \
	or juego.red.cuenta_nombre != nombre or not juego.campo_cuenta_recordar.button_pressed \
	or juego.campo_cuenta_nombre.text != nombre:
		push_error("El juego no restauró la cuenta y la opción seleccionada al reiniciar.")
		quit(1)
		return
	dialogo = juego.capa_ui.find_child("DialogoCuentaOnline", true, false) as AcceptDialog
	var salir := dialogo.find_child("CerrarSesionCuenta", true, false) as Button
	salir.pressed.emit()
	if not await _esperar(func(): return not juego.red._cierre_cuenta_pendiente):
		push_error("El servidor no confirmó el cierre solicitado desde la interfaz.")
		quit(1)
		return
	juego.queue_free()
	await process_frame
	print("Interfaz de sesión recordada y restauración: OK")
	quit(0)
