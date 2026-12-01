extends SceneTree

const EntradaScript = preload("res://entrada_juego.gd")
const NotaScript = preload("res://nota.gd")

var reloj := 1.1

func _initialize() -> void:
	call_deferred("_ejecutar")

func _leer_reloj() -> float:
	return reloj

func _clic(posicion: Vector2) -> InputEventMouseButton:
	var evento := InputEventMouseButton.new()
	evento.button_index = MOUSE_BUTTON_LEFT
	evento.pressed = true
	evento.position = root.canvas_transform * posicion
	return evento

func _nota(contenedor: Node2D, posicion: Vector2, objetivo: float):
	var nota = NotaScript.new()
	nota.position = posicion
	nota.radio = 40.0
	nota.tiempo_objetivo = objetivo
	nota.proveedor_tiempo_entrada = Callable(self, "_leer_reloj")
	contenedor.add_child(nota)
	return nota

func _ejecutar() -> void:
	var entrada = EntradaScript.new()
	root.add_child(entrada)
	entrada.configurar_jugadores([{"id": 0, "teclas": [KEY_Z, KEY_X], "zona": Rect2()}])
	var contenedor := Node2D.new()
	root.add_child(contenedor)
	var primera = _nota(contenedor, Vector2(220, 250), 1.0)
	var segunda = _nota(contenedor, Vector2(240, 250), 1.1)
	var evento := _clic(segunda.global_position)
	segunda._input(evento)
	primera._input(evento)
	if not primera.cabeza_resuelta or segunda.cabeza_resuelta:
		push_error("La nota anterior debe tener prioridad aunque la entrada llegue primero a la posterior")
		quit(1)
		return
	segunda._input(_clic(segunda.global_position))
	if not segunda.cabeza_resuelta:
		push_error("La siguiente nota debe desbloquearse al resolver la anterior")
		quit(1)
		return
	primera.queue_free()
	segunda.queue_free()
	await process_frame

	primera = _nota(contenedor, Vector2(200, 250), 1.0)
	segunda = _nota(contenedor, Vector2(400, 250), 1.1)
	segunda._input(_clic(segunda.global_position))
	if segunda.cabeza_resuelta:
		push_error("Una nota anterior no resuelta debe bloquear la siguiente durante su ventana")
		quit(1)
		return
	reloj = 1.16
	segunda._input(_clic(segunda.global_position))
	if not segunda.cabeza_resuelta:
		push_error("La nota posterior debe desbloquearse al vencer la ventana anterior")
		quit(1)
		return
	contenedor.queue_free()
	entrada.queue_free()
	await process_frame
	print("Notelock: orden, pulsaciones solapadas y vencimiento de ventana: OK")
	quit(0)
