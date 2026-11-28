extends SceneTree

const RankingScript = preload("res://ranking_manager.gd")

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var mapa = {
		"ruta": "",
		"titulo": "Tema de prueba",
		"artista": "Artista de prueba",
		"creador": "Mapper",
		"preview_ms": 0,
		"dificultades": [
			{"archivo": "", "offset_id": "", "version": "Hard", "notas": 250, "cs": 4.0, "ar": 8.0},
			{"archivo": "", "offset_id": "", "version": "Insane", "notas": 500, "cs": 4.2, "ar": 9.0}
		]
	}
	game.set("biblioteca_mapas", [mapa])
	game.set("indice_mapa_sel", 0)
	game.set("indice_dif_sel", 0)

	var ranking = game.get("ranking_manager")
	var datos: Dictionary = ranking.get("datos")
	var mapas_ranking: Dictionary = datos.get("mapas", {})
	var clave = RankingScript.clave_mapa("Tema de prueba", "Artista de prueba", "Hard")
	mapas_ranking[clave] = [{"rango": "SS", "score": 999999, "accuracy": 1.0}]
	datos["mapas"] = mapas_ranking
	ranking.set("datos", datos)

	game.call("construir_lista_visual")
	await process_frame
	var lista: VBoxContainer = game.get("lista_canciones_vbox")
	var rango_jugado: PanelContainer = lista.find_child("RangoDificultad_0", true, false)
	var rango_sin_jugar: PanelContainer = lista.find_child("RangoDificultad_1", true, false)
	var conteo: Label = game.get("lbl_conteo_mapas_sel")
	if rango_jugado == null or rango_sin_jugar == null:
		push_error("La lista no creó placas de rango para las dificultades")
		quit(1)
		return
	var texto_rango_jugado: Label = rango_jugado.find_child("TextoRangoDificultad", true, false)
	var texto_rango_sin_jugar: Label = rango_sin_jugar.find_child("TextoRangoDificultad", true, false)
	if texto_rango_jugado == null or texto_rango_jugado.text != "SS":
		push_error("Rango mostrado: %s; rango calculado: %s" % [
			texto_rango_jugado.text if texto_rango_jugado != null else "sin texto",
			game.call("_obtener_rango_mejor_dificultad", mapa, mapa["dificultades"][0])
		])
		quit(1)
		return
	if texto_rango_sin_jugar == null or texto_rango_sin_jugar.text != "—":
		push_error("Una dificultad sin partidas mostró un rango incorrecto")
		quit(1)
		return
	if conteo.text != "1 canción  ·  2 dificultades":
		push_error("El encabezado no muestra el conteo de la biblioteca")
		quit(1)
		return

	var skin_manager = game.get("skin_manager")
	var ruta_skin_test = "user://selector_skin_test.ini"
	var archivo_skin = FileAccess.open(ruta_skin_test, FileAccess.WRITE)
	if archivo_skin == null:
		push_error("No se pudo crear skin.ini temporal para probar sus colores")
		quit(1)
		return
	archivo_skin.store_string(
		"[Colours]\nMenuGlow: 190,25,145\nSongSelectActiveText: 0,0,0\nSongSelectInactiveText: 40,40,40\n"
	)
	archivo_skin.close()
	skin_manager.call("_parsear_skin_ini", ProjectSettings.globalize_path(ruta_skin_test))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_skin_test))
	game.call("_aplicar_skin_selector")
	if skin_manager.get("color_menu_glow") != Color(190.0 / 255.0, 25.0 / 255.0, 145.0 / 255.0):
		push_error("No se parseó MenuGlow desde skin.ini")
		quit(1)
		return
	var color_texto_activo: Color = game.get("color_texto_activo_selector")
	if color_texto_activo.get_luminance() < 0.3:
		push_error("El texto activo del selector no conserva contraste con una skin oscura")
		quit(1)
		return

	var image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var texturas: Dictionary = skin_manager.get("texturas")
	texturas["ranking-x"] = {"tex": ImageTexture.create_from_image(image), "hd": false}
	skin_manager.set("texturas", texturas)
	game.call("construir_lista_visual")
	await process_frame
	var icono_rango: TextureRect = game.get("lista_canciones_vbox").find_child(
		"ImagenRangoDificultad",
		true,
		false
	)
	if icono_rango == null:
		push_error("La skin no se aplicó al icono del rango")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Selector de niveles, colores de skin y rangos: OK")
	quit(0)
