extends SceneTree

const NotaScript = preload("res://nota.gd")

func _initialize():
	var casos: Array[Dictionary] = [
		{"duracion": 2.0, "od": 0.0, "giros": 3.5},
		{"duracion": 2.0, "od": 5.0, "giros": 5.5},
		{"duracion": 2.0, "od": 10.0, "giros": 8.0}
	]
	for caso in casos:
		var obtenido = NotaScript.calcular_rotaciones_spinner(
			float(caso["duracion"]), float(caso["od"])
		)
		if not is_equal_approx(obtenido, float(caso["giros"])):
			push_error(
				"Spinner %s OD: se esperaban %s medios giros, se obtuvieron %s"
				% [caso["od"], caso["giros"], obtenido]
			)
			quit(1)
			return
	print("Requisitos de spinner: fórmula OD, margen y redondeo de medios giros: OK")
	quit(0)
