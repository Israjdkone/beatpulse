extends SceneTree

const GameScript = preload("res://juego.gd")
const PerfilScript = preload("res://perfil_manager.gd")
const RankingScript = preload("res://ranking_manager.gd")

class RankingTemporal extends RankingManager:
	func guardar():
		pass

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

	var ranking := RankingTemporal.new()
	var registro := ranking.registrar_partida("Test", "Test", "Normal", 1000, 0.9876, 50, 1, 0, 0, 0, 10.0)
	if not is_equal_approx(float(registro["accuracy"]), 0.9876):
		push_error("La precisión guardada debe conservar dos decimales porcentuales")
		ranking.free()
		quit(1)
		return
	ranking.registrar_partida("Test", "Test", "Normal", 500, 1.0, 60, 1, 0, 0, 0, 10.0)
	ranking.registrar_partida("Test", "Test", "Normal", 1000, 1.0, 60, 1, 0, 0, 0, 10.0)
	var mejor: Array = ranking.obtener_ranking_mapa("Test", "Test", "Normal")
	if mejor.size() != 1 or int(mejor[0]["score"]) != 1000 or int(mejor[0]["max_combo"]) != 50:
		push_error("El ranking local debe conservar solo el récord superior, no empates o scores inferiores")
		ranking.free()
		quit(1)
		return
	ranking.registrar_partida("Test", "Test", "Normal", 1200, 0.9, 70, 1, 0, 0, 0, 10.0)
	mejor = ranking.obtener_ranking_mapa("Test", "Test", "Normal")
	if mejor.size() != 1 or int(mejor[0]["score"]) != 1200:
		push_error("Un récord local superior debe sustituir al anterior")
		ranking.free()
		quit(1)
		return
	ranking.free()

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

	var ruta_mapa := "user://reglas_slider.osz"
	var zip := ZIPPacker.new()
	if zip.open(ruta_mapa) != OK:
		push_error("No se pudo crear el mapa de reglas")
		quit(1)
		return
	zip.start_file("map.osu")
	zip.write_file("""osu file format v14
[Difficulty]
CircleSize:4
ApproachRate:5
OverallDifficulty:5
HPDrainRate:5
SliderMultiplier:1
SliderTickRate:1
[TimingPoints]
0,500,4,2,1,100,1,0
2000,-50,4,2,1,100,0,0
[HitObjects]
100,100,500,1,0,0:0:0:0:
100,100,1000,2,0,L|350:100,2,250
100,100,1200,2,0,L|202:100,1,102
100,100,1600,37,0,0:0:0:0:
""".to_utf8_buffer())
	zip.close_file()
	zip.close()
	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	juego.set_process(false)
	if not juego.cargar_mapa_desde_osz(ruta_mapa, "map.osu"):
		push_error("No se pudo cargar el mapa de reglas: %s" % juego.error_carga_mapa)
		quit(1)
		return
	var objetos: Array = juego.notas_pendientes
	var ticks: PackedFloat32Array = objetos[1]["tiempos_ticks"]
	if ticks.size() != 4:
		push_error("El slider repetido debe tener cuatro ticks")
		quit(1)
		return
	for i in range(4):
		if absf(ticks[i] - [0.2, 0.4, 0.6, 0.8][i]) > 0.0001:
			push_error("El tramo inverso debe usar ticks en las mismas posiciones del trayecto")
			quit(1)
			return
	if not objetos[2]["tiempos_ticks"].is_empty():
		push_error("No debe existir un tick a 10 ms o menos del final de un tramo")
		quit(1)
		return
	if objetos[0]["combo"] != 1 or objetos[1]["combo"] != 2 or objetos[3]["combo"] != 1:
		push_error("El primer combo debe empezar en 1 y reiniciarse en cada combo")
		quit(1)
		return
	if objetos[3]["color"] != juego.colores_combo[3]:
		push_error("El nuevo combo debe respetar los colores omitidos en el beatmap")
		quit(1)
		return
	if juego.obtener_datos_timing([[0.0, 500.0], [2.0, -50.0]], 1.995)[1] != 1.0:
		push_error("Un cambio de velocidad no debe adelantarse 10 ms")
		quit(1)
		return
	juego.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))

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
