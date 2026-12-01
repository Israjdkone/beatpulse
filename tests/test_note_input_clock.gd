extends SceneTree

const EntradaScript = preload("res://entrada_juego.gd")
const NotaScript = preload("res://nota.gd")

var _tiempo_reloj_prueba: float = 1.01
var _lecturas_reloj: int = 0

func _initialize():
	call_deferred("_ejecutar")

func _leer_tiempo_entrada() -> float:
	_lecturas_reloj += 1
	return _tiempo_reloj_prueba

func _ejecutar():
	var entrada = EntradaScript.new()
	root.add_child(entrada)
	entrada.configurar_jugadores([{"id": 0, "teclas": [KEY_Z, KEY_X], "zona": Rect2()}])

	var casos: Array[Dictionary] = [
		{"tipo": "mouse", "usar_reloj": true, "puntos": 300},
		{"tipo": "tecla", "usar_reloj": true, "puntos": 300},
		{"tipo": "mouse", "usar_reloj": false, "puntos": 100}
	]
	for caso in casos:
		var nota = NotaScript.new()
		nota.position = Vector2(220.0, 280.0)
		nota.radio = 48.0
		nota.tiempo_objetivo = 1.0
		nota.tiempo_actual = 1.09
		if bool(caso["usar_reloj"]):
			nota.proveedor_tiempo_entrada = Callable(self, "_leer_tiempo_entrada")
		root.add_child(nota)

		var puntuaciones: Array[int] = []
		var errores: Array[float] = []
		nota.nota_resuelta.connect(func(puntos: int, _texto: String, _pos: Vector2, _combo: int, _slider: bool):
			puntuaciones.append(puntos)
		)
		nota.desfase_golpe.connect(func(error: float): errores.append(error))
		var posicion_evento = root.canvas_transform * nota.global_position
		_lecturas_reloj = 0

		if caso["tipo"] == "mouse":
			var presionar = InputEventMouseButton.new()
			presionar.button_index = MOUSE_BUTTON_LEFT
			presionar.pressed = true
			presionar.position = posicion_evento
			entrada._input(presionar)
			nota._input(presionar)

			var soltar = InputEventMouseButton.new()
			soltar.button_index = MOUSE_BUTTON_LEFT
			soltar.pressed = false
			soltar.position = posicion_evento
			entrada._input(soltar)
		else:
			var movimiento = InputEventMouseMotion.new()
			movimiento.position = posicion_evento
			entrada._input(movimiento)

			var tecla = InputEventKey.new()
			tecla.keycode = KEY_Z
			tecla.pressed = true
			entrada._input(tecla)
			nota._input(tecla)

			tecla.pressed = false
			entrada._input(tecla)

		var puntos_esperados := int(caso["puntos"])
		if puntuaciones != [puntos_esperados] or not nota.cabeza_resuelta:
			push_error(
				"%s debía juzgarse como %d usando %s; resultado: %s"
				% [caso["tipo"], puntos_esperados, "reloj" if caso["usar_reloj"] else "fallback", puntuaciones]
			)
			quit(1)
			return
		var lecturas_esperadas := 1 if caso["usar_reloj"] else 0
		if _lecturas_reloj != lecturas_esperadas:
			push_error("El proveedor de tiempo se consultó %d veces" % _lecturas_reloj)
			quit(1)
			return
		var error_esperado := 10.0 if bool(caso["usar_reloj"]) else 90.0
		if errores.size() != 1 or absf(errores[0] - error_esperado) > 0.1:
			push_error("El gráfico debe registrar el error firmado del golpe real")
			quit(1)
			return

		nota.queue_free()
		await process_frame

	entrada.queue_free()
	await process_frame
	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	juego.jugando = true
	juego.musica_iniciada = false
	juego.tiempo_espera = 1.0
	juego.tiempo_preempt = 2.0
	juego.notas_pendientes = [{
		"tiempo": 1.0,
		"pos": Vector2(220.0, 280.0),
		"combo": 1,
		"color": Color.WHITE,
		"es_slider": false,
		"puntos": PackedVector2Array(),
		"duracion": 0.0,
		"repeticiones": 1,
		"es_spinner": false,
		"dur_spinner": 0.0
	}]
	juego.indice_nota_pendiente = 0
	juego._process(0.0)
	if juego.contenedor_notas.get_child_count() != 1:
		push_error("La nota de prueba no fue creada")
		quit(1)
		return
	var creada = juego.contenedor_notas.get_child(0)
	if not creada.proveedor_tiempo_entrada.is_valid():
		push_error("Las notas de partida deben utilizar el reloj de entrada del juego")
		quit(1)
		return
	var tiempo_proveedor: float = creada.proveedor_tiempo_entrada.call()
	if tiempo_proveedor < -1.0 or tiempo_proveedor > -0.8:
		push_error("El reloj de entrada debe conservar la cuenta atrás de la partida")
		quit(1)
		return
	juego._tiempo_entrada_ultimo_frame = -0.5
	juego._tiempo_entrada_ultimo_usec = Time.get_ticks_usec() - 3_000_000
	juego.pausa_activa = true
	if absf(juego._tiempo_juego_para_entrada() + 0.5) > 0.01:
		push_error("El reloj de entrada debe quedar congelado durante la pausa")
		quit(1)
		return
	juego.reanudar_juego()
	if absf(juego._tiempo_juego_para_entrada() + 0.5) > 0.1:
		push_error("La duración de la pausa no debe avanzar el reloj al reanudar")
		quit(1)
		return
	juego.errores_timing.clear()
	for i in range(10):
		juego._registrar_desfase_golpe(25.0)
	juego._actualizar_resultados_timing()
	if juego.btn_calibrar_timing.disabled or juego.grafico_timing.errores.size() != 10:
		push_error("El análisis debe mostrar las muestras y habilitar la calibración")
		quit(1)
		return
	juego._calibrar_offset_desde_timing()
	if juego.skin_manager.offset_global_ms != -25.0 or juego.slider_offset_global.value != -25.0:
		push_error("Un error tardío debe reducir el offset global y actualizar opciones")
		quit(1)
		return
	juego.jugando = false
	juego.queue_free()
	await process_frame
	print("Juicio usa tiempo actual del evento para mouse/tecla y conserva fallback: OK")
	quit(0)
