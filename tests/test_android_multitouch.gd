extends SceneTree

const NotaScript = preload("res://nota.gd")
const VideoManagerScript = preload("res://video_manager.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var entrada = game.get("entrada")
	entrada.usar_dedo_primario_como_cursor = true
	entrada.configurar_jugadores([{"id": 0, "teclas": [KEY_Z, KEY_X], "zona": Rect2()}])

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
	arrastre.position = posicion_pantalla + Vector2(80.0, 0.0)
	entrada._input(arrastre)
	nota._input(arrastre)

	var segundo_dedo = InputEventScreenTouch.new()
	segundo_dedo.index = 1
	segundo_dedo.position = posicion_pantalla
	segundo_dedo.pressed = true
	entrada._input(segundo_dedo)
	nota._input(segundo_dedo)
	if not nota.cabeza_resuelta:
		push_error("El segundo dedo debe poder golpear una nota")
		quit(1)
		return
	if entrada.posicion_ultimo_puntero() != arrastre.position:
		push_error("El segundo dedo desplazó el cursor principal")
		quit(1)
		return

	primer_dedo.pressed = false
	entrada._input(primer_dedo)
	nota._input(primer_dedo)
	if not entrada.es_dedo_cursor(1):
		push_error("El dedo activo más antiguo no tomó el cursor al soltar el primero")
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
