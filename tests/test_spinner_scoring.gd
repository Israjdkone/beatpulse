extends SceneTree

const NotaScript = preload("res://nota.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var nota = load("res://nota.tscn").instantiate()
	var bonos: Array[int] = []
	var limpiados: Array[int] = []
	nota.spinner_bonus.connect(func(puntos: int): bonos.append(puntos))
	nota.spinner_limpiado.connect(func(): limpiados.append(1))
	root.add_child(nota)
	await process_frame

	nota.call("_registrar_angulo_spinner", 0.0, 1.0 / 30.0)
	for _rotacion in range(6):
		for angulo in [PI / 2.0, PI, -PI / 2.0, 0.0]:
			nota.call("_registrar_angulo_spinner", angulo, 1.0 / 30.0)

	if bonos != [100, 100, 100, 100, 100, 1100]:
		push_error("Los giros extra deben dar 100 antes de completar y 1100 después")
		quit(1)
		return
	if absf(float(nota.progreso_spinner) - 6.0) > 0.0001:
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

	if not is_equal_approx(NotaScript.calcular_rotaciones_spinner(2.0, 5.0), 5.5):
		push_error("El requisito de giros del spinner no coincide con OD y duración")
		quit(1)
		return

	nota.queue_free()
	await process_frame
	print("Bono de spinner según vueltas requeridas: OK")
	quit(0)
