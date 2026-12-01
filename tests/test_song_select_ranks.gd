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

	var boton_abrir_mods: Button = game.get("btn_abrir_mods")
	var panel_mods: Control = game.get("panel_mods_selector")
	var boton_hidden: Button = game.get("btn_mod_hidden")
	if (
		boton_abrir_mods == null
		or panel_mods == null
		or panel_mods.visible
		or boton_hidden == null
		or boton_hidden.button_pressed
		or boton_hidden.get_parent().get_parent().name != "PanelModsOpciones"
	):
		push_error("Hidden no está organizado dentro del panel de modificadores")
		quit(1)
		return
	game.call("_alternar_panel_mods")
	if not panel_mods.visible:
		push_error("El botón Mods no abrió sus opciones")
		quit(1)
		return
	boton_hidden.button_pressed = true
	game.call("_alternar_mod_hidden")
	if (
		not game.get("mod_hidden_activo")
		or not boton_hidden.text.contains("ACTIVADO")
		or not boton_abrir_mods.text.contains("1 ACTIVO")
	):
		push_error("El selector no activó el mod Hidden")
		quit(1)
		return
	game.set("puntuacion", 0)
	game.call("_agregar_puntuacion", 300)
	if game.get("puntuacion") != 318:
		push_error("Hidden no aplicó su multiplicador de puntuación")
		quit(1)
		return

	var nota_hidden = load("res://nota.tscn").instantiate()
	nota_hidden.tiempo_objetivo = 2.0
	nota_hidden.tiempo_aparicion = 1.0
	nota_hidden.mod_hidden = true
	root.add_child(nota_hidden)
	await process_frame
	nota_hidden.actualizar(1.6)
	if not is_equal_approx(nota_hidden.opacidad_hidden, 1.0):
		push_error("Hidden empezó a desvanecer la nota antes del último tramo")
		quit(1)
		return
	nota_hidden.actualizar(1.8)
	if not is_equal_approx(nota_hidden.opacidad_hidden, 0.5):
		push_error("Hidden no desvaneció la nota al acercarse al golpe")
		quit(1)
		return
	nota_hidden.actualizar(2.0)
	if not is_equal_approx(nota_hidden.opacidad_hidden, 0.0):
		push_error("Hidden dejó visible la nota al llegar al golpe")
		quit(1)
		return
	nota_hidden.mod_hidden = false
	nota_hidden.actualizar(2.0)
	if not is_equal_approx(nota_hidden.opacidad_hidden, 1.0):
		push_error("La nota normal se desvaneció sin el mod Hidden")
		quit(1)
		return
	nota_hidden.queue_free()
	await process_frame

	boton_hidden.button_pressed = false
	game.call("_alternar_mod_hidden")
	game.call("_alternar_panel_mods")
	game.set("puntuacion", 0)

	var busqueda: LineEdit = game.get("campo_busqueda_mapa")
	busqueda.text = "tema"
	game.call("_on_busqueda_mapa_cambiada", "tema")
	await process_frame
	if lista.find_child("CancionMapa_0", true, false) == null:
		push_error("La búsqueda no encontró una canción por su título")
		quit(1)
		return
	busqueda.text = "sin coincidencias"
	game.call("_on_busqueda_mapa_cambiada", "sin coincidencias")
	await process_frame
	if lista.find_child("CancionMapa_0", true, false) != null:
		push_error("La búsqueda conservó resultados que no coinciden")
		quit(1)
		return
	busqueda.text = ""
	game.call("_on_busqueda_mapa_cambiada", "")
	await process_frame

	var skin_manager = game.get("skin_manager")
	var imagen_evento = Image.create(300, 200, false, Image.FORMAT_RGBA8)
	imagen_evento.fill(Color.TRANSPARENT)
	imagen_evento.fill_rect(Rect2i(10, 20, 70, 100), Color.RED)
	imagen_evento.fill_rect(Rect2i(50, 150, 200, 30), Color.BLUE)
	var evento_centrado: Texture2D = skin_manager.call(
		"_centrar_ilustracion_evento",
		ImageTexture.create_from_image(imagen_evento)
	)
	var imagen_evento_centrada := evento_centrado.get_image()
	if (
		imagen_evento_centrada.get_pixel(20, 30).a > 0.1
		or imagen_evento_centrada.get_pixel(125, 30).r < 0.9
		or imagen_evento_centrada.get_pixel(50, 160).b < 0.9
	):
		push_error("La ilustración de la skin no se centró preservando su banner")
		quit(1)
		return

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
	var ruta_fondo_skin = ProjectSettings.globalize_path("user://selector-menu-background-test.jpg")
	if image.save_jpg(ruta_fondo_skin) != OK:
		push_error("No se pudo preparar el fondo JPEG de prueba para la skin")
		quit(1)
		return
	var datos_fondo_skin: Dictionary = skin_manager.call(
		"_cargar_textura_skin",
		{"menu-background.jpg": ruta_fondo_skin},
		"menu-background"
	)
	if datos_fondo_skin.get("tex") == null:
		push_error("El selector no pudo cargar menu-background en formato JPEG")
		quit(1)
		return
	var texturas: Dictionary = skin_manager.get("texturas")
	texturas["menu-background"] = datos_fondo_skin
	skin_manager.set("texturas", texturas)
	game.get("fondo_sprite").texture = null
	game.set("video_activo", false)
	game.call("_actualizar_fondo_selector")
	game.call("_aplicar_skin_selector")
	var fondo_selector: TextureRect = game.get("fondo_selector_skin")
	if not fondo_selector.visible or fondo_selector.texture != datos_fondo_skin["tex"]:
		push_error("El fondo de la skin no se aplicó al selector")
		quit(1)
		return
	var fondo_menu: TextureRect = game.get("fondo_menu_skin")
	var fondo_opciones: TextureRect = game.get("fondo_opciones_skin")
	if (
		fondo_menu == null
		or not fondo_menu.visible
		or fondo_menu.texture != datos_fondo_skin["tex"]
		or fondo_opciones == null
		or not fondo_opciones.visible
		or fondo_opciones.texture != datos_fondo_skin["tex"]
	):
		push_error("La skin no se aplicó a las pantallas de inicio y opciones")
		quit(1)
		return
	DirAccess.remove_absolute(ruta_fondo_skin)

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
