extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var barra: TextureProgressBar = game.get("barra_vida")
	var skin_manager = game.get("skin_manager")
	skin_manager.cargar_skin("Default")
	game.call("aplicar_configuracion_visual")
	if barra == null or not is_equal_approx(float(barra.value), 100.0):
		push_error("La barra de vida debe iniciar llena")
		quit(1)
		return
	if barra.position.x != 5.0 or barra.position.y != 16.0:
		push_error("La barra de vida debe respetar la posición superior izquierda de osu!")
		quit(1)
		return

	var textura_fondo = ImageTexture.create_from_image(Image.create(8, 8, false, Image.FORMAT_RGBA8))
	var textura_relleno = ImageTexture.create_from_image(Image.create(1000, 200, false, Image.FORMAT_RGBA8))
	var textura_marcador = ImageTexture.create_from_image(Image.create(4, 12, false, Image.FORMAT_RGBA8))
	skin_manager.texturas["scorebar-bg"] = {"tex": textura_fondo, "hd": false}
	skin_manager.texturas["scorebar-colour"] = {"tex": textura_relleno, "hd": true}
	skin_manager.texturas["scorebar-marker"] = {"tex": textura_marcador, "hd": false}
	game.call("aplicar_configuracion_visual")
	if game.get("fondo_barra_vida").texture != textura_fondo:
		push_error("La barra no aplicó la textura de fondo de la skin")
		quit(1)
		return
	if barra.texture_progress == null or barra.texture_progress.get_size() != barra.size:
		push_error("La barra no ajustó la textura de relleno de la skin al tamaño compacto")
		quit(1)
		return
	if barra.size.x > 420.0 or barra.size.y > 20.0:
		push_error("La barra de skin excedió el tamaño compacto esperado: %s" % barra.size)
		quit(1)
		return
	if game.get("marcador_barra_vida").texture != textura_marcador:
		push_error("La barra no aplicó el marcador de la skin")
		quit(1)
		return
	if barra.position.x != 12.0 or barra.position.y != 12.0:
		push_error("La skin con scorebar-marker no respetó su sangría")
		quit(1)
		return
	game.set("vida_hud_mostrada", 15.0)
	game.call("_actualizar_barra_vida")
	if barra.modulate.r < 0.99 or barra.modulate.g >= barra.modulate.r or game.get("marcador_barra_vida").modulate.a != 0.0:
		push_error("La zona crítica de la barra no activó el tinte y ocultado del marcador")
		quit(1)
		return

	skin_manager.cargar_skin("Default")
	game.call("aplicar_configuracion_visual")
	game.set("vida_hud_mostrada", 100.0)
	game.call("_actualizar_barra_vida")
	if barra.texture_progress == null or game.get("fondo_barra_vida").texture == null:
		push_error("La barra no restauró el relleno de respaldo")
		quit(1)
		return

	game.call("_cambiar_vida", -25.0)
	if not is_equal_approx(float(barra.value), 100.0) or not is_equal_approx(float(game.get("vida_actual")), 75.0):
		push_error("El cambio de vida no conservó la animación visual")
		quit(1)
		return
	game.call("_animar_barra_vida", 0.1)
	if not float(barra.value) < 100.0 or not float(barra.value) > 75.0:
		push_error("La barra no bajó suavemente hacia el nuevo valor")
		quit(1)
		return
	game.call("_animar_barra_vida", 1.0)
	if not is_equal_approx(float(barra.value), 75.0):
		push_error("La barra no alcanzó el valor actualizado")
		quit(1)
		return

	game.set("hp_drain_rate", 10.0)
	game.call("_actualizar_vida_por_resultado", "MISS")
	if not is_equal_approx(float(barra.value), 75.0):
		push_error("La penalización por fallo se aplicó visualmente de golpe")
		quit(1)
		return
	game.call("_animar_barra_vida", 0.05)
	if not float(barra.value) < 75.0 or not float(barra.value) > 55.0:
		push_error("La penalización por fallo no se animó")
		quit(1)
		return
	game.call("_animar_barra_vida", 1.0)
	if not is_equal_approx(float(barra.value), 55.0):
		push_error("La barra no reflejó la penalización completa")
		quit(1)
		return

	var periodos: Array[Vector2] = [Vector2(12.0, 18.0)]
	game.set("periodos_descanso", periodos)
	if not game.call("_esta_en_break", 15.0) or game.call("_esta_en_break", 18.0):
		push_error("Los descansos del mapa no se reconocieron correctamente")
		quit(1)
		return

	game.call("_on_spinner_limpiado")
	game.call("_animar_barra_vida", 0.03)
	if not float(barra.value) > 55.0 or not float(barra.value) < 60.0:
		push_error("La recuperación del spinner se mostró de golpe")
		quit(1)
		return
	game.call("_animar_barra_vida", 1.0)
	if not is_equal_approx(float(barra.value), 60.0):
		push_error("Completar el spinner no recuperó vida")
		quit(1)
		return

	var notas_prueba: Array[Dictionary] = []
	for i in range(100):
		notas_prueba.append({
			"tiempo": 2.0 + float(i) * 0.5,
			"es_slider": false,
			"es_spinner": false
		})
	game.set("notas_pendientes", notas_prueba)
	game.set("periodos_descanso", [Vector2(12.0, 18.0)])
	game.set("tiempo_primer_objeto", 2.0)
	game.set("tiempo_fin_ultima_nota", 51.5)
	game.set("tiempo_fin_mapa", 54.0)
	game.set("hp_drain_rate", 5.0)
	game.call("_preparar_drenaje_mapa")
	var drenajes_calibrados: Array[float] = []
	for caso in [[0.0, 99.0], [5.0, 90.0], [10.0, 40.0]]:
		game.set("hp_drain_rate", caso[0])
		game.call("_preparar_drenaje_mapa")
		var eventos_salud: Array = game.call("_crear_eventos_salud_perfecta")
		var vida_minima: float = game.call(
			"_simular_salud_minima",
			eventos_salud,
			float(game.get("drenaje_hp_por_segundo"))
		)
		if (
			float(game.get("drenaje_hp_por_segundo")) <= 0.0
			or absf(vida_minima - caso[1]) > 0.02
		):
			push_error("El drenaje no se calibró al mínimo esperado para HP%.0f" % caso[0])
			quit(1)
			return
		drenajes_calibrados.append(float(game.get("drenaje_hp_por_segundo")))
	if not (drenajes_calibrados[0] < drenajes_calibrados[1] and drenajes_calibrados[1] < drenajes_calibrados[2]):
		push_error("El drenaje no aumentó de forma monotónica con HP")
		quit(1)
		return
	if (
		not game.call("_esta_en_break", 14.0)
		or game.call("_esta_en_break", 11.0)
		or game.call("_esta_en_break", 18.0)
	):
		push_error("El intervalo sin drenaje no abarcó el descanso y los objetos adyacentes")
		quit(1)
		return

	game.set("hp_drain_rate", 5.0)
	game.call("_preparar_drenaje_mapa")
	game.set_process(false)
	game.set("jugando", true)
	game.set("musica_iniciada", true)
	game.set("partida_terminada", false)
	game.set("pausa_activa", false)
	game.set("vida_actual", 100.0)
	game.call("_aplicar_drenaje_pasivo", 1.0, 5.0)
	if not float(game.get("vida_actual")) < 100.0:
		push_error("La vida no drenó mientras se jugaba y se acertaban notas")
		quit(1)
		return

	game.set("vida_actual", 100.0)
	game.call("_aplicar_drenaje_pasivo", 10.0, 14.0)
	if not is_equal_approx(float(game.get("vida_actual")), 100.0):
		push_error("El drenaje pasivo se aplicó durante un descanso largo")
		quit(1)
		return

	game.set("pausa_activa", true)
	game.call("_aplicar_drenaje_pasivo", 10.0, 5.0)
	if not is_equal_approx(float(game.get("vida_actual")), 100.0):
		push_error("El drenaje pasivo se aplicó durante la pausa")
		quit(1)
		return

	game.set("pausa_activa", false)
	game.set("vida_actual", 100.0)
	game.call("_aplicar_drenaje_pasivo", 1.0, 51.49)
	if not float(game.get("vida_actual")) < 100.0:
		push_error("La vida dejó de drenar antes de la última nota")
		quit(1)
		return
	game.set("vida_actual", 100.0)
	game.call("_aplicar_drenaje_pasivo", 1.0, 51.5)
	if not is_equal_approx(float(game.get("vida_actual")), 100.0):
		push_error("La vida siguió drenando después de la última nota")
		quit(1)
		return

	game.set("vida_actual", 50.0)
	game.set("hp_drain_rate", 5.0)
	game.call("_actualizar_vida_por_resultado", "300")
	if not is_equal_approx(float(game.get("vida_actual")), 53.0):
		push_error("Un 300 no recuperó la cantidad de vida esperada por osu!")
		quit(1)
		return
	game.set("vida_actual", 50.0)
	game.call("_actualizar_vida_por_resultado", "MISS")
	if not is_equal_approx(float(game.get("vida_actual")), 37.5):
		push_error("Un miss no aplicó la penalización de vida correspondiente a HP5")
		quit(1)
		return

	var notas_compuestas: Array[Dictionary] = [
		{
			"tiempo": 1.0,
			"es_slider": true,
			"es_spinner": false,
			"duracion": 2.0,
			"repeticiones": 2,
			"tiempos_ticks": PackedFloat32Array([0.25, 0.75])
		},
		{
			"tiempo": 4.0,
			"es_slider": false,
			"es_spinner": true,
			"dur_spinner": 2.0
		}
	]
	var descansos_vacios: Array[Vector2] = []
	game.set("notas_pendientes", notas_compuestas)
	game.set("periodos_descanso", descansos_vacios)
	game.set("tiempo_fin_ultima_nota", 6.0)
	game.set("tiempo_fin_mapa", 8.5)
	game.call("_preparar_drenaje_mapa")
	var eventos_compuestos: Array = game.call("_crear_eventos_salud_perfecta")
	var recuperacion_esperada = 0.0
	for evento in eventos_compuestos:
		recuperacion_esperada += float(evento["cambio"])
	if eventos_compuestos.size() != 6 or not is_equal_approx(recuperacion_esperada, 18.0):
		push_error("La simulación de salud omitió eventos de slider/spinner: %d eventos, %.2f recuperación" % [eventos_compuestos.size(), recuperacion_esperada])
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Barra de vida, drenaje y recuperación: OK")
	quit(0)
