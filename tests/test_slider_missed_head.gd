extends SceneTree

const EntradaScript = preload("res://entrada_juego.gd")
const NotaScript = preload("res://nota.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var entrada = EntradaScript.new()
	root.add_child(entrada)
	entrada.configurar_jugadores([{"id": 0, "teclas": [KEY_Z, KEY_X], "zona": Rect2()}])

	var slider = NotaScript.new()
	slider.position = Vector2(200.0, 200.0)
	slider.es_slider = true
	slider.tiempo_objetivo = 0.0
	slider.duracion_slider = 1.0
	slider.overall_difficulty = 5.0
	slider.repeticiones = 2
	slider.puntos_slider = PackedVector2Array([Vector2.ZERO, Vector2(100.0, 0.0)])
	slider.tiempos_ticks_slider = PackedFloat32Array([0.5])
	root.add_child(slider)
	await process_frame

	var ticks: Array[Array] = []
	var bonos: Array[int] = []
	var breaks: Array[Array] = []
	slider.slider_tick.connect(func(pos: Vector2, _nota: Node2D, es_cabeza: bool, es_bono: bool):
		ticks.append([pos, es_cabeza, es_bono])
	)
	slider.slider_bonus.connect(func(puntos: int): bonos.append(puntos))
	slider.slider_combo_break.connect(func(es_cabeza: bool, es_cola: bool):
		breaks.append([es_cabeza, es_cola])
	)

	var presionar = InputEventMouseButton.new()
	presionar.button_index = MOUSE_BUTTON_LEFT
	presionar.pressed = true
	presionar.position = root.canvas_transform * (slider.global_position + Vector2(100.0, 0.0))
	entrada._input(presionar)
	slider._input(presionar)
	slider.actualizar(0.151)
	if not slider.cabeza_resuelta or slider.cabeza_acertada or breaks != [[true, false]]:
		push_error("La cabeza perdida debe romper combo sin impedir seguir el cuerpo")
		quit(1)
		return

	slider.actualizar(0.5)
	if (
		slider.ticks_tocados != 1
		or slider.repeticiones_tocadas != 1
		or ticks != [
			[slider.global_position + Vector2(100.0, 0.0), false, false],
			[slider.global_position + Vector2(100.0, 0.0), false, true]
		]
		or bonos != [10, 30]
	):
		push_error("Tick y repetición deben poder acertarse tras fallar la cabeza si se mantiene el slider")
		quit(1)
		return

	var soltar = InputEventMouseButton.new()
	soltar.button_index = MOUSE_BUTTON_LEFT
	soltar.pressed = false
	soltar.position = presionar.position
	entrada._input(soltar)
	slider.queue_free()
	entrada.queue_free()
	await process_frame
	print("Slider: tick del cuerpo tras fallar la cabeza y mantener pulsado: OK")
	quit(0)
