extends SceneTree

const NotaScript = preload("res://nota.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	var nota = load("res://nota.tscn").instantiate()
	var bonos: Array[int] = []
	var limpiados: Array[int] = []
	nota.rotaciones_spinner_requeridas = 5.0
	nota.spinner_bonus.connect(func(puntos: int): bonos.append(puntos))
	nota.spinner_bonus.connect(Callable(game, "_on_spinner_bonus"))
	nota.spinner_limpiado.connect(func(): limpiados.append(1))
	root.add_child(nota)
	await process_frame

	nota.call("_registrar_angulo_spinner", 0.0, 1.0 / 30.0)
	for _rotacion in range(6):
		for angulo in [PI / 2.0, PI, -PI / 2.0, 0.0]:
			nota.call("_registrar_angulo_spinner", angulo, 1.0 / 30.0)

	if nota.call("_texto_indicador_bono_spinner") != "":
		push_error("El contador debe permanecer oculto durante los giros normales")
		quit(1)
		return

	for _rotacion in range(2):
		for angulo in [PI / 2.0, PI, -PI / 2.0, 0.0]:
			nota.call("_registrar_angulo_spinner", angulo, 1.0 / 30.0)

	if bonos != [100, 100, 100, 100, 100, 100, 1000, 1000]:
		push_error("El bono grande debe iniciar tras los dos giros extra de osu!stable")
		quit(1)
		return
	if (
		nota.puntuacion_bonus_extra_spinner != 2000
		or nota.call("_texto_indicador_bono_spinner") != "+2000"
	):
		push_error("El indicador debe sumar solo los bonos extra de 1000 puntos")
		quit(1)
		return
	if int(game.get("puntuacion")) != 2600:
		push_error("El puntaje del juego no coincidió con los bonos del spinner")
		quit(1)
		return
	if absf(float(nota.progreso_spinner) - 8.0) > 0.0001:
		push_error("El progreso del spinner no cuenta vueltas completas correctamente")
		quit(1)
		return
	if not nota.spinner_completado or limpiados.size() != 1:
		push_error("El spinner debe avisar una sola vez cuando completa el medidor")
		quit(1)
		return
	if nota.velocidad_spinner_rpm <= 0.0 or nota.velocidad_spinner_rpm > 477.0:
		push_error("La velocidad del spinner debe respetar el límite de RPM")
		quit(1)
		return

	if (
		not is_equal_approx(NotaScript.calcular_rotaciones_spinner(2.0, 0.0), 3.5)
		or not is_equal_approx(NotaScript.calcular_rotaciones_spinner(2.0, 5.0), 5.5)
		or not is_equal_approx(NotaScript.calcular_rotaciones_spinner(2.0, 10.0), 8.0)
	):
		push_error("El requisito de giros debe incluir el margen y redondeo de medios giros de osu!stable")
		quit(1)
		return

	nota.queue_free()
	game.queue_free()
	await process_frame
	print("Puntaje e indicador acumulado del spinner: OK")
	quit(0)
