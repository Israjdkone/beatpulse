extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set("ranking_manager", null)
	game.set("perfil_manager", null)
	game.set("conteo_300", 18)
	game.set("conteo_100", 1)
	game.set("conteo_50", 1)
	game.set("conteo_miss", 1)
	game.set("puntuacion", 123456)
	game.set("max_combo", 42)
	game.set("tiempo_jugado_seg", 95.0)
	game.call("_mostrar_resultados", false)
	await process_frame

	if not game.get("panel_resultados").visible:
		push_error("No se mostró la pantalla de resultados")
		quit(1)
		return
	var tamano_panel: Vector2 = game.get("panel_visual_resultados").size
	var tamano_ventana: Vector2 = game.get_viewport_rect().size
	if tamano_panel.x > tamano_ventana.x or tamano_panel.y > tamano_ventana.y:
		push_error("El panel de resultados excedió el tamaño visible de la ventana")
		quit(1)
		return
	if game.get("lbl_res_score").text != "00123456":
		push_error("La pantalla no mostró el puntaje final")
		quit(1)
		return
	if game.get("lbl_res_acc").text != "88.10%" or not is_equal_approx(float(game.get("barra_res_precision").value), 88.1):
		push_error("La pantalla no reflejó la precisión final")
		quit(1)
		return
	if game.get("lbl_res_combo").text != "42x" or game.get("lbl_res_tiempo").text != "01:35":
		push_error("La pantalla no mostró el combo o el tiempo de juego")
		quit(1)
		return
	var valores: Array = game.get("lbl_res_hit_values")
	var porcentajes: Array = game.get("lbl_res_hit_percentages")
	if (
		valores.size() != 6
		or valores[0].text != "18"
		or valores[1].text != "1"
		or valores[2].text != "1"
		or valores[3].text != "0"
		or valores[4].text != "0"
		or valores[5].text != "1"
	):
		push_error("La pantalla no mostró las seis categorías de aciertos")
		quit(1)
		return
	var encabezados: Array[String] = []
	var colores_encabezados: Array[Color] = []
	for valor in valores:
		var fila: HBoxContainer = valor.get_parent().get_child(0)
		var encabezado: Label = fila.get_child(1)
		encabezados.append(encabezado.text)
		colores_encabezados.append(encabezado.modulate)
	if encabezados != ["300", "100", "50", "GEKI", "KATU", "MISS"]:
		push_error("Las categorías no están ordenadas con 100 sobre Katu y 50 sobre Miss")
		quit(1)
		return
	if (
		colores_encabezados[3] != Color(0.35, 0.85, 1.0)
		or colores_encabezados[4] != Color(0.4, 1.0, 0.65)
	):
		push_error("Geki/Katu no usaron azul/verde en los resultados")
		quit(1)
		return
	if porcentajes[0].text != "85.7%" or porcentajes[5].text != "4.8%":
		push_error("La pantalla no mostró los porcentajes de aciertos")
		quit(1)
		return
	game.set("conteo_300", 20)
	game.set("conteo_100", 5)
	game.set("conteo_50", 2)
	game.set("conteo_miss", 1)
	game.set("conteo_geki", 2)
	game.set("conteo_katu_300", 3)
	game.set("conteo_katu_100", 1)
	game.call("_mostrar_resultados", false)
	await process_frame
	if (
		valores[0].text != "15"
		or valores[1].text != "4"
		or valores[2].text != "2"
		or valores[3].text != "2"
		or valores[4].text != "4"
		or valores[5].text != "1"
		or game.get("lbl_res_conteos").text != "GOLPES CONTABILIZADOS: 28"
	):
		push_error("Los especiales Geki/Katu se duplicaron o no se desglosaron bien")
		quit(1)
		return
	if game.get("lbl_res_acc").text != "78.57%":
		push_error("Los juicios especiales alteraron el cálculo base de precisión")
		quit(1)
		return

	var imagen = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	imagen.fill(Color.WHITE)
	var textura = ImageTexture.create_from_image(imagen)
	var imagen_encabezado = Image.create(150, 40, false, Image.FORMAT_RGBA8)
	imagen_encabezado.fill(Color.WHITE)
	var textura_encabezado = ImageTexture.create_from_image(imagen_encabezado)
	var imagen_boton_pausa = Image.create(1360, 70, false, Image.FORMAT_RGBA8)
	imagen_boton_pausa.fill(Color.WHITE)
	var textura_boton_pausa = ImageTexture.create_from_image(imagen_boton_pausa)
	var skin = game.get("skin_manager")
	skin.texturas["ranking-b"] = {"tex": textura, "hd": false}
	skin.texturas["ranking-c"] = {"tex": textura, "hd": false}
	skin.texturas["ranking-300"] = {"tex": textura, "hd": false}
	skin.texturas["ranking-300g"] = {"tex": textura, "hd": false}
	skin.texturas["ranking-100k"] = {"tex": textura, "hd": false}
	skin.texturas["ranking-panel"] = {"tex": textura, "hd": false}
	skin.texturas["ranking-accuracy"] = {"tex": textura_encabezado, "hd": false}
	skin.texturas["ranking-maxcombo"] = {"tex": textura_encabezado, "hd": false}
	skin.texturas["pause-retry"] = {"tex": textura_boton_pausa, "hd": false}
	skin.texturas["pause-back"] = {"tex": textura_boton_pausa, "hd": false}
	game.call("aplicar_configuracion_visual")
	var estilo_panel = game.get("panel_visual_resultados").get_theme_stylebox("panel")
	if estilo_panel is StyleBoxTexture:
		push_error("La composición del panel de skin se estiró sobre la tarjeta de resultados")
		quit(1)
		return
	var boton_reintentar: Button = game.get("btn_res_reintentar")
	var boton_volver: Button = game.get("btn_res_volver")
	if (
		boton_reintentar.get_theme_stylebox("normal") is StyleBoxTexture
		or boton_volver.get_theme_stylebox("normal") is StyleBoxTexture
		or boton_reintentar.text != "REINTENTAR"
		or boton_volver.text != "ATRÁS"
		or boton_reintentar.custom_minimum_size.y < 42.0
	):
		push_error("Los botones de resultados heredaron tiras de textura de la pausa")
		quit(1)
		return
	if not game.get("img_res_rango").visible or game.get("lbl_res_rango").visible:
		push_error("La calificación no usó la imagen correspondiente de la skin")
		quit(1)
		return
	if (
		not game.get("img_res_accuracy_skin").visible
		or game.get("lbl_res_accuracy_titulo").visible
		or game.get("img_res_combo_skin").size.x < 80.0
		or game.get("lbl_res_combo_titulo").visible
		or game.get("img_res_rango").global_position.x <= game.get("lbl_res_score").global_position.x
	):
		push_error("La pantalla no respetó la composición de estadísticas y rango")
		quit(1)
		return
	var iconos: Array = game.get("img_res_hits")
	if (
		not iconos[0].visible
		or iconos[0].texture != textura
		or not iconos[3].visible
		or not iconos[4].visible
		or iconos[3].modulate != Color(0.35, 0.85, 1.0)
		or iconos[4].modulate != Color(0.4, 1.0, 0.65)
	):
		push_error("El panel de aciertos no usó las texturas normales y especiales de la skin")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Resultados, estadísticas y adaptación a skin: OK")
	quit(0)
