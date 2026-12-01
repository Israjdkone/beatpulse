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
		or not panel_mods.is_ancestor_of(boton_hidden)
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
		or not boton_hidden.button_pressed
		or not boton_abrir_mods.tooltip_text.contains("HD")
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
	nota_hidden.actualizar(1.2)
	if not is_equal_approx(nota_hidden.alpha_entrada, 0.5):
		push_error("Hidden debe aparecer durante el 40% del preempt")
		quit(1)
		return
	nota_hidden.actualizar(1.4)
	if not is_equal_approx(nota_hidden.opacidad_hidden, 1.0):
		push_error("Hidden debe comenzar a desvanecerse después de aparecer")
		quit(1)
		return
	nota_hidden.actualizar(1.55)
	if not is_equal_approx(nota_hidden.opacidad_hidden, 0.5):
		push_error("Hidden debe desvanecerse durante el 30% del preempt")
		quit(1)
		return
	nota_hidden.actualizar(1.7)
	if not is_equal_approx(nota_hidden.opacidad_hidden, 0.0):
		push_error("Hidden debe desaparecer antes del golpe")
		quit(1)
		return
	nota_hidden.mod_hidden = false
	nota_hidden.actualizar(1.0 + 1.0 / 3.0)
	if not is_equal_approx(nota_hidden.opacidad_hidden, 1.0) or not is_equal_approx(nota_hidden.alpha_entrada, 0.5):
		push_error("La nota normal debe aparecer durante dos tercios del preempt")
		quit(1)
		return
	nota_hidden.mod_hidden = true
	for preempt in [0.45, 1.8]:
		nota_hidden.tiempo_aparicion = preempt
		var inicio: float = nota_hidden.tiempo_objetivo - preempt
		nota_hidden.actualizar(inicio + preempt * 0.55)
		if not is_equal_approx(nota_hidden.opacidad_hidden, 0.5):
			push_error("El desvanecimiento de Hidden debe ajustarse al AR")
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
	var titulo_categoria := panel_mods.find_child("TituloCategoriaMods", true, false) as Label
	if titulo_categoria == null or titulo_categoria.modulate != game.color_acento_selector.lightened(0.2):
		push_error("Las categorías de mods deben actualizarse con el color de la skin")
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

	var imagen_rango_grande := Image.create(1186, 490, false, Image.FORMAT_RGBA8)
	var imagen_rango_pequeno := Image.create(68, 80, false, Image.FORMAT_RGBA8)
	var textura_rango_pequeno := ImageTexture.create_from_image(imagen_rango_pequeno)
	texturas["ranking-x"] = {"tex": ImageTexture.create_from_image(imagen_rango_grande), "hd": true}
	texturas["ranking-x-small"] = {"tex": textura_rango_pequeno, "hd": true}
	skin_manager.set("texturas", texturas)
	game.call("construir_lista_visual")
	await process_frame
	var icono_rango: TextureRect = game.get("lista_canciones_vbox").find_child(
		"ImagenRangoDificultad",
		true,
		false
	)
	var boton_dificultad := lista.find_child("Dificultad_0_0", true, false) as Button
	if (
		icono_rango == null or icono_rango.texture != textura_rango_pequeno
		or icono_rango.expand_mode != TextureRect.EXPAND_IGNORE_SIZE
		or icono_rango.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		or not boton_dificultad.is_ancestor_of(icono_rango)
		or icono_rango.mouse_filter != Control.MOUSE_FILTER_IGNORE
	):
		push_error("El rango debe usar el icono pequeño sin deformar la fila ni interceptar clics")
		quit(1)
		return

	mapa["dificultades"][0]["fondo"] = "primero.jpg"
	mapa["dificultades"][1]["fondo"] = "otro.jpg"
	texturas["menu-button-background"] = {"tex": ImageTexture.create_from_image(image), "hd": false}
	game.fondo_sprite.texture = ImageTexture.create_from_image(image)
	game.construir_lista_visual()
	await process_frame
	var dificultad_actual := lista.find_child("Dificultad_0_0", true, false) as Button
	var otra_dificultad := lista.find_child("Dificultad_0_1", true, false) as Button
	if dificultad_actual.find_child("MiniaturaMapa", true, false) == null or otra_dificultad.find_child("MiniaturaMapa", true, false) != null:
		push_error("No debe mostrarse el fondo seleccionado en otra dificultad con imagen diferente")
		quit(1)
		return
	mapa["dificultades"][1]["fondo"] = "primero.jpg"
	game.construir_lista_visual()
	await process_frame
	otra_dificultad = lista.find_child("Dificultad_0_1", true, false) as Button
	if otra_dificultad.find_child("MiniaturaMapa", true, false) == null:
		push_error("Las dificultades con el mismo fondo deben compartir su miniatura")
		quit(1)
		return
	var ruta_mapa := "user://selector_fondos_prueba.osz"
	var paquete := ZIPPacker.new()
	if paquete.open(ruta_mapa) != OK:
		push_error("No se pudo crear el mapa de prueba para las miniaturas")
		quit(1)
		return
	paquete.start_file("mapa.osu")
	paquete.write_file(("[General]\nMode:0\n[Metadata]\nTitle:Prueba\nArtist:Test\nCreator:Mapper\nVersion:Normal\n" +
		"[Difficulty]\nCircleSize:4\nOverallDifficulty:6\nHPDrainRate:3\nSliderMultiplier:1.4\n" +
		"[Events]\nVideo,0,\"video.mp4\"\n0,0,\"FONDOS\\Portada.JPG\",0,0\n" +
		"[TimingPoints]\n0,500,4,2,1,100,1,0\n1000,-50,4,2,1,100,0,0\n3000,333.333,4,2,1,100,1,0\n" +
		"[HitObjects]\n64,64,1000,1,0,0:0:0:0:\n256,64,2000,2,0,L|320:64,1,100\n" +
		"256,192,4000,8,0,6000,0:0:0:0:\n").to_utf8_buffer())
	paquete.close_file()
	paquete.close()
	var metadatos: Dictionary = game.leer_metadatos_osz(ruta_mapa)
	var datos_mapa: Dictionary = metadatos["dificultades"][0]
	if not game.cargar_mapa_desde_osz(ruta_mapa, "mapa.osu") or not is_equal_approx(game.tiempo_preempt, 1.05):
		push_error("La partida debe usar OD como AR cuando el mapa no especifica AR")
		quit(1)
		return
	game._aplicar_mods_sala(["HR"])
	if not game.cargar_mapa_desde_osz(ruta_mapa, "mapa.osu") or not is_equal_approx(game.tiempo_preempt, 0.69):
		push_error("Hard Rock debe modificar el AR heredado de OD")
		quit(1)
		return
	game._aplicar_mods_sala([])
	if (
		datos_mapa["fondo"] != "fondos/portada.jpg"
		or datos_mapa["notas"] != 3 or datos_mapa["circulos"] != 1
		or datos_mapa["sliders"] != 1 or datos_mapa["ruletas"] != 1
		or not is_equal_approx(datos_mapa["duracion_objetos"], 3.0)
		or not is_equal_approx(datos_mapa["bpm_min"], 120.0)
		or not is_equal_approx(datos_mapa["bpm_max"], 180.00018)
		or datos_mapa["bpm_principal"] != 120.0
		or datos_mapa["ar"] != 6.0 or datos_mapa["od"] != 6.0 or datos_mapa["hp"] != 3.0
	):
		push_error("El selector debe leer fondo, objetos, duración, BPM y dificultad del mapa")
		quit(1)
		return
	game.biblioteca_mapas = [metadatos]
	game.seleccionar_cancion(0, 0)
	if (
		not game.lbl_info_sel.text.contains("Objetos: 3")
		or not game.lbl_info_sel.text.contains("BPM: 120–180")
		or not game.lbl_info_sel.text.contains("estimadas")
		or float(datos_mapa["estrellas_estimadas"]) <= 0.0
	):
		push_error("La cabecera debe mostrar las métricas y distinguir las estrellas estimadas")
		quit(1)
		return
	var rapido: Array[Dictionary] = [
		{"tiempo": 0.0, "posicion": Vector2.ZERO},
		{"tiempo": 100.0, "posicion": Vector2(300, 200)},
		{"tiempo": 200.0, "posicion": Vector2.ZERO}
	]
	var lento: Array[Dictionary] = [
		{"tiempo": 0.0, "posicion": Vector2.ZERO},
		{"tiempo": 1000.0, "posicion": Vector2(300, 200)},
		{"tiempo": 2000.0, "posicion": Vector2.ZERO}
	]
	if game._estimar_estrellas_selector(rapido, 4.0) <= game._estimar_estrellas_selector(lento, 4.0):
		push_error("La estimación debe reflejar las diferencias de velocidad")
		quit(1)
		return
	var sin_objetos: Array[Dictionary] = []
	var solo_un_objeto: Array[Dictionary] = [rapido[0]]
	var cambios_bpm: Array[Vector2] = [Vector2(0, 120), Vector2(3000, 180)]
	var sin_cambios: Array[Vector2] = []
	if (
		game._estimar_estrellas_selector(sin_objetos, 4.0) >= 0.0
		or game._estimar_estrellas_selector(solo_un_objeto, 4.0) >= 0.0
		or game._bpm_principal_selector(sin_cambios, 0, 1000) != 0.0
		or game._bpm_principal_selector(cambios_bpm, 3500, 3500) != 180.0
	):
		push_error("Los mapas sin suficientes objetos o con un único objeto deben mostrar métricas coherentes")
		quit(1)
		return

	var otra_dificultad_datos: Dictionary = datos_mapa.duplicate()
	otra_dificultad_datos["version"] = "Hard"
	otra_dificultad_datos["ar"] = 9.0
	metadatos["dificultades"].append(otra_dificultad_datos)
	busqueda.text = "hard"
	game._on_busqueda_mapa_cambiada("hard")
	game._seleccionar_mapa_aleatorio()
	if game.indice_dif_sel != 1 or game.btn_mapa_aleatorio.disabled:
		push_error("La selección aleatoria debe respetar la búsqueda de dificultad")
		quit(1)
		return
	game._seleccionar_mapa_aleatorio()
	if game.indice_dif_sel != 1:
		push_error("La selección aleatoria debe conservar la única dificultad disponible")
		quit(1)
		return
	busqueda.text = "sin coincidencias"
	game._on_busqueda_mapa_cambiada(busqueda.text)
	if not game.btn_mapa_aleatorio.disabled:
		push_error("La selección aleatoria debe estar deshabilitada sin resultados")
		quit(1)
		return
	busqueda.text = ""
	game._on_busqueda_mapa_cambiada("")
	game._seleccionar_mapa_aleatorio()
	if game.indice_dif_sel != 0:
		push_error("La selección aleatoria debe elegir otra dificultad si hay alternativas")
		quit(1)
		return
	game.filtro_ar.select(4)
	game._on_filtro_biblioteca(4)
	game._seleccionar_mapa_aleatorio()
	if game.indice_dif_sel != 1:
		push_error("La selección aleatoria debe respetar el filtro de AR")
		quit(1)
		return
	game.filtro_ar.select(0)
	game._on_filtro_biblioteca(0)

	root.size = Vector2i(1280, 720)
	game.mostrar_selector_canciones()
	await process_frame
	var tecla := InputEventKey.new()
	tecla.keycode = KEY_ENTER
	tecla.pressed = true
	busqueda.grab_focus()
	if root.gui_get_focus_owner() != busqueda:
		push_error("No se pudo enfocar la búsqueda para probar Enter")
		quit(1)
		return
	game._unhandled_input(tecla)
	if game.jugando:
		push_error("Enter no debe iniciar una partida mientras se escribe en la búsqueda")
		quit(1)
		return
	busqueda.release_focus()
	game._seleccionando_mapa_mj = true
	game._unhandled_input(tecla)
	if game.jugando:
		push_error("Enter no debe iniciar una partida durante la selección multijugador")
		quit(1)
		return
	game._seleccionando_mapa_mj = false
	game.boton_jugar.disabled = false
	game._unhandled_input(tecla)
	if not game.jugando:
		push_error("Enter debe iniciar la dificultad seleccionada sin necesitar el botón Jugar")
		quit(1)
		return
	game.jugando = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))

	game.queue_free()
	await process_frame
	print("Selector de niveles, colores de skin y rangos: OK")
	quit(0)
