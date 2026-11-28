extends SceneTree

const GameScript = preload("res://juego.gd")
const PerfilScript = preload("res://perfil_manager.gd")
const RankingScript = preload("res://ranking_manager.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var nota = load("res://nota.tscn").instantiate()
	nota.overall_difficulty = 5.0
	if not is_equal_approx(nota.ventana_300(), 0.050):
		push_error("OD 5 debe usar una ventana de 50 ms para 300")
		quit(1)
		return
	if not is_equal_approx(nota.ventana_100(), 0.100):
		push_error("OD 5 debe usar una ventana de 100 ms para 100")
		quit(1)
		return
	if not is_equal_approx(nota.ventana_50(), 0.150):
		push_error("OD 5 debe usar una ventana de 150 ms para 50")
		quit(1)
		return
	nota.queue_free()

	if GameScript.calcular_score_hit_v1(300, 0, 3.0) != 300:
		push_error("El primer hit no debe recibir multiplicador de combo")
		quit(1)
		return
	if GameScript.calcular_score_hit_v1(300, 11, 3.0) != 660:
		push_error("La puntuación ScoreV1 no aplica el multiplicador del combo")
		quit(1)
		return
	if RankingScript.calcular_variante_combo([300, 300, 300], true) != "GEKI":
		push_error("Un combo con todos los juicios 300 debe terminar en Geki")
		quit(1)
		return
	if RankingScript.calcular_variante_combo([300, 100, 300], true) != "KATU_300":
		push_error("Un combo sin 50/Miss que termina en 300 debe terminar en Katu 300")
		quit(1)
		return
	if RankingScript.calcular_variante_combo([300, 100], true) != "KATU_100":
		push_error("Un combo sin 50/Miss que termina en 100 debe terminar en Katu 100")
		quit(1)
		return
	if (
		RankingScript.calcular_variante_combo([300, 50, 300], true) != ""
		or RankingScript.calcular_variante_combo([300, 0, 100], true) != ""
		or RankingScript.calcular_variante_combo([300, 300], false) != ""
	):
		push_error("Katu/Geki no deben activarse con 50/Miss ni antes del final del combo")
		quit(1)
		return

	var limites_combo: Array = [
		{"combo_set_id": 0},
		{"combo_set_id": 0},
		{"combo_set_id": 1},
		{"combo_set_id": 1},
		{"combo_set_id": 2}
	]
	GameScript.marcar_fin_combo_sets(limites_combo)
	var finales_esperados = [false, true, false, true, true]
	var indices_esperados = [0, 1, 0, 1, 0]
	var tamanos_esperados = [2, 2, 2, 2, 1]
	for i in range(limites_combo.size()):
		if (
			bool(limites_combo[i]["es_ultimo_objeto_combo"]) != finales_esperados[i]
			or int(limites_combo[i]["combo_set_object_index"]) != indices_esperados[i]
			or int(limites_combo[i]["combo_set_size"]) != tamanos_esperados[i]
		):
			push_error("El parser no marcó correctamente los finales de combo-set")
			quit(1)
			return

	var slider = load("res://nota.tscn").instantiate()
	root.add_child(slider)
	await process_frame
	slider.es_slider = true
	slider.tiempo_objetivo = 0.0
	slider.duracion_slider = 1.0
	slider.puntos_slider = PackedVector2Array([Vector2.ZERO, Vector2(100, 0)])
	slider.repeticiones = 1
	slider.total_ticks_slider = 0
	slider.cabeza_resuelta = true
	slider.cabeza_acertada = true
	slider.cola_tocada = true
	slider.combo_antes_slider = 7
	var slider_resultados: Array = []
	var slider_bonos: Array[int] = []
	slider.nota_resuelta.connect(func(puntos: int, texto: String, _pos: Vector2, combo: int, es_slider: bool):
		slider_resultados.append([puntos, texto, combo, es_slider])
	)
	slider.slider_bonus.connect(func(puntos: int): slider_bonos.append(puntos))
	slider.actualizar(1.2)
	if slider_resultados != [[300, "300", 7, true]] or slider_bonos != [30]:
		push_error("El slider perfecto debe contar cabeza, cola, score y combo base")
		quit(1)
		return
	slider.queue_free()
	await process_frame

	var manager = PerfilScript.new()
	var migrado: Dictionary = manager.call("_normalizar", {
		"id": "perfil-prueba",
		"nombre": "Jugador",
		"foto": "avatar.png",
		"estadisticas": {
			"partidas_jugadas": 12,
			"score_total": 987654,
			"mejor_combo_global": 400
		}
	}, true)
	var stats: Dictionary = migrado["estadisticas"]
	if migrado["nombre"] != "Jugador" or migrado["foto"] != "avatar.png":
		push_error("La migración de récords no debe borrar el perfil")
		quit(1)
		return
	if stats["partidas_jugadas"] != 0 or stats["score_total"] != 0 or stats["mejor_combo_global"] != 0:
		push_error("Los récords antiguos no se reiniciaron para la nueva puntuación")
		quit(1)
		return
	manager.free()
	print("Ventanas OD, ScoreV1, Geki/Katu y migración de récords: OK")
	quit(0)
