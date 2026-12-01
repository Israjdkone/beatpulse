extends SceneTree

const NotaScript = preload("res://nota.gd")
const VideoManagerScript = preload("res://video_manager.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	ProjectSettings.set_setting("input_devices/pointing/emulate_mouse_from_touch", false)
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var entrada = game.get("entrada")
	entrada.usar_dedo_primario_como_cursor = true
	entrada.configurar_jugadores([
		{"id": 0, "teclas": [KEY_Z, KEY_X], "zona": Rect2(500.0, 250.0, 280.0, 220.0)}
	])

	var nota = NotaScript.new()
	nota.position = Vector2(640.0, 360.0)
	nota.radio = 40.0
	nota.tiempo_objetivo = 1.0
	nota.tiempo_actual = 1.0
	game.get("contenedor_notas").add_child(nota)
	await process_frame
	var posicion_pantalla: Vector2 = game.get_viewport().get_canvas_transform() * nota.global_position

	var primer_dedo = InputEventScreenTouch.new()
	primer_dedo.index = 0
	primer_dedo.position = posicion_pantalla + Vector2(120.0, 0.0)
	primer_dedo.pressed = true
	entrada._input(primer_dedo)
	nota._input(primer_dedo)
	if nota.cabeza_resuelta or not entrada.es_dedo_cursor(0):
		push_error("El primer dedo debe controlar el cursor, no golpear notas")
		quit(1)
		return

	var arrastre = InputEventScreenDrag.new()
	arrastre.index = 0
	arrastre.position = posicion_pantalla
	entrada._input(arrastre)
	nota._input(arrastre)
	primer_dedo.pressed = false
	entrada._input(primer_dedo)
	nota._input(primer_dedo)
	primer_dedo.position = posicion_pantalla
	primer_dedo.pressed = true
	entrada._input(primer_dedo)
	nota._input(primer_dedo)
	if not nota.cabeza_resuelta:
		push_error("El dedo cursor también debe poder acertar una nota al tocarla")
		quit(1)
		return
	var nota_secundaria := NotaScript.new()
	nota_secundaria.position = Vector2(640.0, 360.0)
	nota_secundaria.radio = 40.0
	nota_secundaria.tiempo_objetivo = 1.0
	nota_secundaria.tiempo_actual = 1.0
	game.get("contenedor_notas").add_child(nota_secundaria)
	await process_frame

	var segundo_dedo = InputEventScreenTouch.new()
	segundo_dedo.index = 1
	segundo_dedo.position = posicion_pantalla + Vector2(300.0, 200.0)
	segundo_dedo.pressed = true
	entrada._input(segundo_dedo)
	nota_secundaria._input(segundo_dedo)
	if not nota_secundaria.cabeza_resuelta:
		push_error("El dedo secundario debe golpear la nota bajo el cursor desde cualquier punto")
		quit(1)
		return
	var movimiento_mouse_emulado := InputEventMouseMotion.new()
	movimiento_mouse_emulado.device = InputEvent.DEVICE_ID_EMULATION
	movimiento_mouse_emulado.position = segundo_dedo.position
	entrada._input(movimiento_mouse_emulado)
	if entrada.posicion_ultimo_puntero() != arrastre.position:
		push_error("El segundo dedo desplazó el cursor principal")
		quit(1)
		return

	if ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true):
		push_error("El gameplay multitáctil debe conservar los eventos táctiles nativos")
		quit(1)
		return

	var nota_cercana_a = NotaScript.new()
	nota_cercana_a.position = Vector2(640.0, 360.0)
	nota_cercana_a.radio = 40.0
	nota_cercana_a.tiempo_objetivo = 1.0
	nota_cercana_a.tiempo_actual = 1.0
	game.get("contenedor_notas").add_child(nota_cercana_a)
	var nota_cercana_b = NotaScript.new()
	nota_cercana_b.position = Vector2(642.0, 360.0)
	nota_cercana_b.radio = 40.0
	nota_cercana_b.tiempo_objetivo = 1.0
	nota_cercana_b.tiempo_actual = 1.0
	game.get("contenedor_notas").add_child(nota_cercana_b)
	await process_frame
	var clic_emulado := InputEventMouseButton.new()
	clic_emulado.device = InputEvent.DEVICE_ID_EMULATION
	clic_emulado.button_index = MOUSE_BUTTON_LEFT
	clic_emulado.position = game.get_viewport().get_canvas_transform() * nota_cercana_a.global_position
	clic_emulado.pressed = true
	entrada._input(clic_emulado)
	nota_cercana_a._input(clic_emulado)
	nota_cercana_b._input(clic_emulado)
	if (
		entrada.puntero_activo(entrada.PUNTERO_MOUSE)
		or nota_cercana_a.cabeza_resuelta
		or nota_cercana_b.cabeza_resuelta
	):
		push_error("Los clics emulados para la interfaz no deben golpear notas")
		quit(1)
		return

	var toque_una_vez := InputEventScreenTouch.new()
	toque_una_vez.index = 2
	toque_una_vez.position = game.get_viewport().get_canvas_transform() * nota_cercana_a.global_position
	toque_una_vez.pressed = true
	entrada._input(toque_una_vez)
	nota_cercana_a._input(toque_una_vez)
	nota_cercana_b._input(toque_una_vez)
	if nota_cercana_a.cabeza_resuelta == nota_cercana_b.cabeza_resuelta:
		push_error("Una pulsación solo debe resolver una de dos notas cercanas")
		quit(1)
		return

	primer_dedo.pressed = false
	entrada._input(primer_dedo)
	nota._input(primer_dedo)
	if not entrada.es_dedo_cursor(1):
		push_error("El dedo activo más antiguo no tomó el cursor al soltar el primero")
		quit(1)
		return
	if entrada.posicion_ultimo_puntero() != segundo_dedo.position:
		push_error("El cursor debe transferirse a la posición del siguiente dedo activo")
		quit(1)

	for indice in [2, 3, 4, 5]:
		var dedo := InputEventScreenTouch.new()
		dedo.index = indice
		dedo.position = posicion_pantalla + Vector2(150.0 + indice, 0.0)
		dedo.pressed = true
		entrada._input(dedo)
	var sexto_dedo := InputEventScreenTouch.new()
	sexto_dedo.index = 6
	sexto_dedo.position = posicion_pantalla + Vector2(180.0, 0.0)
	sexto_dedo.pressed = true
	entrada._input(sexto_dedo)
	if entrada.cantidad_punteros() != 5 or entrada.puntero_activo(6):
		push_error("Solo cinco dedos simultáneos deben registrarse, incluido el cursor")
		quit(1)
		return
	var liberar_dedo := InputEventScreenTouch.new()
	liberar_dedo.index = 2
	liberar_dedo.pressed = false
	entrada._input(liberar_dedo)
	var dedo_liberado := InputEventScreenTouch.new()
	dedo_liberado.index = 7
	dedo_liberado.position = posicion_pantalla + Vector2(190.0, 0.0)
	dedo_liberado.pressed = true
	entrada._input(dedo_liberado)
	if not entrada.puntero_activo(7) or entrada.cantidad_punteros() != 5:
		push_error("Un nuevo dedo debe aceptarse cuando se libera uno de los cinco activos")
		quit(1)
		return

	entrada.limpiar()
	var mouse_touch_sin_dedo := InputEventMouseMotion.new()
	mouse_touch_sin_dedo.device = InputEvent.DEVICE_ID_EMULATION
	mouse_touch_sin_dedo.position = Vector2(321.0, 234.0)
	entrada._input(mouse_touch_sin_dedo)
	if entrada.posicion_ultimo_puntero() != mouse_touch_sin_dedo.position:
		push_error("El fallback de mouse táctil debe posicionar el cursor cuando no hay dedo registrado")
		quit(1)
		return

	if VideoManagerScript.extension_nativa("fondo.mp4") or not VideoManagerScript.extension_nativa("fondo.ogv"):
		push_error("La ruta nativa debe aceptar Theora, no asignar formatos MP4 a VideoStreamTheora")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Multitouch Android y extensiones de video soportadas: OK")
	quit(0)
