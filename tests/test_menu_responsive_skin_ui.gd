extends SceneTree

func _initialize():
	call_deferred("_run")

func _run():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var selector: Control = game.get("panel_selector")
	var columnas_selector := selector.find_child("ColumnasSelector", true, false) as BoxContainer
	if columnas_selector == null or columnas_selector.get_child(0) != game.get("panel_lateral_selector"):
		push_error("El ranking debe aparecer a la izquierda de la biblioteca")
		quit(1)
		return
	selector.size = Vector2(700, 600)
	game.call("_actualizar_layout_selector")
	if columnas_selector == null or not columnas_selector.vertical:
		push_error("El selector no adapta sus columnas a una resolución estrecha")
		quit(1)
		return
	selector.size = Vector2(1280, 720)
	game.call("_actualizar_layout_selector")
	if columnas_selector.vertical:
		push_error("El selector no recupera su distribución horizontal en escritorio")
		quit(1)
		return
	game.call("mostrar_selector_canciones")
	await process_frame
	await process_frame
	var barra_inferior: PanelContainer = game.panel_acciones_selector
	if barra_inferior.get_parent() != selector or not is_equal_approx(barra_inferior.size.x, selector.size.x):
		push_error("La barra inferior debe ocupar todo el ancho del selector")
		quit(1)
		return
	if game.boton_jugar.visible:
		push_error("El botón Jugar no debe aparecer en el selector de PC")
		quit(1)
		return
	selector.size = Vector2(700, 600)
	await process_frame
	await process_frame
	if not is_equal_approx(barra_inferior.size.x, selector.size.x) or barra_inferior.position.y < 0:
		push_error("La barra inferior debe permanecer dentro del selector en resoluciones compactas")
		quit(1)
		return
	selector.size = Vector2(1280, 720)
	await process_frame
	var importar := game.panel_menu_principal.find_child("ImportarMapasMenu", true, false) as Button
	var descargar := game.panel_menu_principal.find_child("DescargarMapasMenu", true, false) as Button
	if importar == null or descargar == null or not importar.pressed.is_connected(Callable(game, "_abrir_importacion_mapas")):
		push_error("El menú principal debe ofrecer importar y descargar mapas")
		quit(1)
		return
	for boton in selector.find_children("*", "Button", true, false):
		if boton.text.contains("Importar mapas") or boton.text.contains("Descargar mapas"):
			push_error("Importar y descargar mapas no deben ocupar espacio en el selector de PC")
			quit(1)
			return
	descargar.pressed.emit()
	if not game.ventana_osu.visible:
		push_error("Descargar mapas debe abrir el buscador")
		quit(1)
		return
	game.ventana_osu.visible = false
	game._abrir_selector_mapa_mj()
	if not game.btn_mj_volver_selector.visible or not barra_inferior.is_ancestor_of(game.btn_mj_volver_selector):
		push_error("El selector multijugador debe permitir volver a la sala desde la barra")
		quit(1)
		return
	game.btn_mj_volver_selector.pressed.emit()
	if not game.panel_multijugador.visible or game.panel_selector.visible:
		push_error("Volver desde el selector debe mostrar la sala multijugador")
		quit(1)
		return
	game.mostrar_selector_canciones()
	var scroll_canciones := selector.find_child("SelectorCancionesScroll", true, false) as ScrollContainer
	var barra_busqueda := selector.find_child("BarraBusquedaBiblioteca", true, false) as BoxContainer
	var abrir_gestion := selector.find_child("AbrirGestionBiblioteca", true, false) as Button
	if scroll_canciones == null or scroll_canciones.size.y < 350.0 or not barra_busqueda.vertical or not game.panel_cabecera_selector.is_ancestor_of(barra_busqueda) or abrir_gestion == null:
		push_error("El selector de escritorio debe reservar al menos 350 px a la lista y mantener accesible la gestión de biblioteca")
		quit(1)
		return
	abrir_gestion.pressed.emit()
	var gestion := game.get("capa_ui").find_child("GestionBiblioteca", true, false) as AcceptDialog
	await process_frame
	await process_frame
	if gestion == null or not gestion.visible or not gestion.is_ancestor_of(game.get("btn_favorito")):
		push_error("El panel de biblioteca debe permitir gestionar favoritos y colecciones")
		quit(1)
		return
	if gestion.size.y > 720:
		push_error("La gestión de biblioteca no debe desbordar la pantalla de escritorio")
		quit(1)
		return
	gestion.hide()
	game.mostrar_perfiles()
	var abrir_cuenta := game.panel_perfiles.find_child("AbrirCuentaOnline", true, false) as Button
	abrir_cuenta.pressed.emit()
	var cuenta := game.capa_ui.find_child("DialogoCuentaOnline", true, false) as AcceptDialog
	await process_frame
	await process_frame
	if cuenta == null or not cuenta.visible or cuenta.size.y > 720:
		push_error("El diálogo de cuenta debe caber en la pantalla de escritorio")
		quit(1)
		return
	if game.cursor_osu.lienzo.visible or Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
		push_error("El cursor nativo debe ser visible dentro del diálogo de cuenta")
		quit(1)
		return
	if cuenta.theme == null or not cuenta.theme.has_stylebox("panel", "AcceptDialog"):
		push_error("El diálogo de cuenta debe usar el tema de Beatpulse")
		quit(1)
		return
	cuenta.hide()
	if not game.cursor_osu.lienzo.visible or (DisplayServer.get_name() != "headless" and Input.get_mouse_mode() != Input.MOUSE_MODE_HIDDEN):
		push_error("Al cerrar el diálogo debe volver el cursor de la skin")
		quit(1)
		return
	game._avisar("Prueba")
	await process_frame
	if game.cursor_osu.lienzo.visible or Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
		push_error("Los diálogos creados después del inicio deben mostrar el cursor nativo")
		quit(1)
		return
	var aviso: AcceptDialog
	for ventana in game.capa_ui.get_children():
		if ventana is AcceptDialog and ventana.visible:
			aviso = ventana
	if aviso == null or aviso.theme != cuenta.theme:
		push_error("Los diálogos dinámicos deben compartir el tema")
		quit(1)
		return
	game.cursor_osu.establecer_pausado(true)
	aviso.hide()
	if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE or game.cursor_osu.lienzo.visible:
		push_error("Cerrar un diálogo no debe reactivar el cursor de juego mientras está pausado")
		quit(1)
		return
	game.cursor_osu.establecer_pausado(false)
	game.mostrar_selector_canciones()
	selector.size = Vector2(900, 720)
	game.call("_actualizar_layout_selector")
	if not barra_busqueda.vertical:
		push_error("La búsqueda y los filtros deben apilarse en resoluciones intermedias")
		quit(1)
		return

	var opciones: Control = game.get("panel_opciones")
	opciones.size = Vector2(800, 600)
	game.call("_actualizar_layout_opciones")
	var navegacion_opciones := opciones.find_child("NavegacionOpciones", true, false) as Control
	if navegacion_opciones == null or navegacion_opciones.visible:
		push_error("La navegación lateral de opciones no se repliega en resoluciones compactas")
		quit(1)
		return
	opciones.size = Vector2(1280, 720)
	game.call("_actualizar_layout_opciones")
	if not navegacion_opciones.visible:
		push_error("La navegación lateral de opciones no vuelve a mostrarse en escritorio")
		quit(1)
		return

	var multijugador: Control = game.get("panel_multijugador")
	var columnas_mj := multijugador.find_child("ColumnasMultijugador", true, false) as BoxContainer
	multijugador.size = Vector2(760, 600)
	game.call("_actualizar_layout_multijugador")
	if columnas_mj == null or not columnas_mj.vertical:
		push_error("El multijugador no se apila cuando el ancho disponible es reducido")
		quit(1)
		return
	multijugador.size = Vector2(1280, 720)
	game.call("_actualizar_layout_multijugador")
	if columnas_mj.vertical:
		push_error("El multijugador no recupera sus columnas en escritorio")
		quit(1)
		return

	var lista_usuarios := multijugador.find_child("ListaUsuariosOnlineMJ", true, false) as VBoxContainer
	var estado_usuarios := multijugador.find_child("EstadoUsuariosOnlineMJ", true, false) as Label
	if (
		lista_usuarios == null
		or lista_usuarios.custom_minimum_size.y < 150.0
		or estado_usuarios == null
	):
		push_error("Falta el espacio reservado para usuarios y estado online")
		quit(1)
		return

	var tarjeta_ranking := game.get("panel_ranking").find_child(
		"PanelRankingGeneralServidor",
		true,
		false
	) as PanelContainer
	var lista_ranking := game.get("panel_ranking").find_child(
		"ListaRankingGeneralServidor",
		true,
		false
	) as VBoxContainer
	var estado_ranking := game.get("panel_ranking").find_child(
		"EstadoRankingGeneralServidor",
		true,
		false
	) as Label
	var metricas: Array[Node] = game.get("panel_ranking").find_children("*", "Label", true, false)
	var metrica_valida := false
	for etiqueta in metricas:
		if etiqueta.text.contains("SUMA DE MEJORES SCORES") and etiqueta.text.contains("SIN PP"):
			metrica_valida = true
			break
	if tarjeta_ranking == null or lista_ranking == null or estado_ranking == null or not metrica_valida:
		push_error("La pantalla de ranking no reserva un área general para scores acumulados")
		quit(1)
		return

	var imagen := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	imagen.fill(Color.CORNFLOWER_BLUE)
	var ruta_foto := "user://foto_selector_prueba.png"
	if imagen.save_png(ruta_foto) != OK:
		push_error("No se pudo crear la foto de prueba")
		quit(1)
		return
	var perfil_original: String = game.perfil_manager.id_activo
	var perfil_nuevo: Dictionary = game.perfil_manager.crear_perfil("Perfil de prueba")
	var id_nuevo: String = perfil_nuevo.get("id", "")
	if id_nuevo.is_empty() or not game.perfil_manager.activar(id_nuevo):
		push_error("No se pudo activar el perfil de prueba")
		quit(1)
		return
	if game.lbl_perfil_selector.text != "Perfil de prueba" or game.avatar_perfil_selector.texture != null:
		push_error("La barra debe mostrar el perfil activo y limpiar la foto anterior")
		quit(1)
		return
	if not game.perfil_manager.establecer_foto(id_nuevo, ruta_foto) or game.avatar_perfil_selector.texture == null:
		push_error("Cambiar la foto debe actualizar el avatar del selector")
		quit(1)
		return
	imagen.fill(Color.CRIMSON)
	imagen.save_png(ruta_foto)
	if not game.perfil_manager.establecer_foto(id_nuevo, ruta_foto) or game.avatar_perfil_selector.texture.get_image().get_pixel(0, 0).r < 0.7:
		push_error("Reemplazar la foto debe actualizar el avatar del selector")
		quit(1)
		return
	game.perfil_manager.activar(perfil_original)
	if game.lbl_perfil_selector.text != game.perfil_manager.nombre_activo() or game.avatar_perfil_selector.texture != null:
		push_error("Cambiar de perfil debe actualizar nombre y avatar")
		quit(1)
		return
	game.perfil_manager.eliminar_perfil(id_nuevo)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_foto))
	var foto := Marshalls.raw_to_base64(imagen.save_png_to_buffer())
	var red = game.get("red")
	red.presencia_cambiada.emit([
		{"profile_id": "otro", "name": "Amiga", "photo": foto, "status": "jugando"}
	])
	var fila_usuario := lista_usuarios.get_child(0)
	if (
		fila_usuario.get_node("Foto").texture == null
		or fila_usuario.find_child("Nombre", true, false).text != "Amiga"
		or fila_usuario.find_child("Detalle", true, false).text != "Jugando"
	):
		push_error("La presencia debe mostrar foto, nombre y estado")
		quit(1)
		return
	red.presencia_cambiada.emit([])
	if lista_usuarios.get_child_count() != 0:
		push_error("La presencia desconectada no debe conservar usuarios anteriores")
		quit(1)
		return
	red.ranking_general_recibido.emit([
		{"rank": 1, "player_id": "otro", "name": "Amiga", "photo": foto, "score": 9000, "maps_played": 2}
	], 4, 8000, 3)
	var fila_ranking := lista_ranking.get_child(0)
	if (
		fila_ranking.get_node("Foto").texture == null
		or not fila_ranking.find_child("Nombre", true, false).text.contains("Amiga")
		or not estado_ranking.text.contains("#4")
	):
		push_error("El ranking general debe mostrar foto, jugador y puesto propio")
		quit(1)
		return
	red.error_ranking_general.emit("Conexión perdida")
	if lista_ranking.get_child_count() != 0 or not estado_ranking.text.contains("Conexión perdida"):
		push_error("El ranking debe borrar datos obsoletos y mostrar el error")
		quit(1)
		return

	var skin_manager = game.get("skin_manager")
	var textura := ImageTexture.create_from_image(imagen)
	for clave in ["songselect-top", "songselect-bottom", "menu-button-background"]:
		skin_manager.texturas[clave] = {"tex": textura, "hd": false}
	game.biblioteca_mapas = [{
		"ruta": "", "titulo": "Prueba", "artista": "Artista", "creador": "Creador",
		"dificultades": [{"archivo": "prueba.osu", "version": "Normal", "notas": 10, "cs": 4.0, "ar": 5.0, "hash_sha256": "a".repeat(64)}]
	}]
	game.indice_mapa_sel = 0
	game.indice_dif_sel = 0
	game._aplicar_skin_selector()
	var boton_mapa := selector.find_child("CancionMapa_0", true, false) as Button
	if (
		not game.panel_cabecera_selector.get_theme_stylebox("panel") is StyleBoxTexture
		or not game.panel_acciones_selector.get_theme_stylebox("panel") is StyleBoxTexture
		or boton_mapa == null or not boton_mapa.get_theme_stylebox("normal") is StyleBoxTexture
	):
		push_error("El selector debe usar los fondos de interfaz de la skin cuando existen")
		quit(1)
		return

	var directorio_skin := "user://skins/SelectorSkinPrueba"
	DirAccess.make_dir_recursive_absolute(directorio_skin)
	var imagen_compuesta := Image.create(800, 800, false, Image.FORMAT_RGBA8)
	imagen_compuesta.fill(Color(1.0, 0.3, 0.5))
	var imagen_boton := Image.create(154, 180, false, Image.FORMAT_RGBA8)
	imagen_boton.fill(Color.CORNFLOWER_BLUE)
	var imagen_atras := Image.create(500, 180, false, Image.FORMAT_RGBA8)
	imagen_atras.fill(Color.CORNFLOWER_BLUE)
	if (
		imagen_compuesta.save_png(directorio_skin.path_join("selection-mode@2x.png")) != OK
		or imagen_atras.save_png(directorio_skin.path_join("menu-back@2x.png")) != OK
		or imagen_boton.save_png(directorio_skin.path_join("selection-mods@2x.png")) != OK
		or imagen_boton.save_png(directorio_skin.path_join("selection-random@2x.png")) != OK
		or imagen_boton.save_png(directorio_skin.path_join("selection-options@2x.png")) != OK
		or imagen.save_png(directorio_skin.path_join("selection-mod-hardrock@2x.png")) != OK
		or imagen.save_png(directorio_skin.path_join("menu-button-background.png")) != OK
	):
		push_error("No se pudo crear la skin de prueba")
		quit(1)
		return
	game.fondo_sprite.texture = textura
	skin_manager.cargar_skin("SelectorSkinPrueba")
	await process_frame
	selector.size = Vector2(1280, 720)
	game._actualizar_layout_selector()
	var ilustracion := selector.find_child("IlustracionSelectorSkin", true, false) as TextureRect
	var recorte := selector.find_child("RecorteIlustracionSelectorSkin", true, false) as Control
	var margen_biblioteca := selector.find_child("MargenListaCancionesSelector", true, false) as MarginContainer
	var boton_volver := selector.find_child("VolverMenuSelector", true, false) as Button
	var imagen_volver := boton_volver.get_node("ImagenBotonSkin") as TextureRect
	var imagen_abrir_mods := game.btn_abrir_mods.get_node("ImagenBotonSkin") as TextureRect
	var grupo_acciones := selector.find_child("GrupoAccionesSelector", true, false) as PanelContainer
	var botones_grupo := grupo_acciones.get_child(0) as HBoxContainer
	var opciones_selector := selector.find_child("OpcionesSelector", true, false) as Button
	var ranking_selector := selector.find_child("RankingSelector", true, false) as Button
	var perfil_selector := selector.find_child("PerfilSelector", true, false) as HBoxContainer
	boton_mapa = selector.find_child("CancionMapa_0", true, false) as Button
	var miniatura := boton_mapa.find_child("MiniaturaMapa", true, false) as TextureRect
	var modo: Dictionary = skin_manager.obtener_textura("selection-mode")
	if (
		not modo.get("hd", false) or ilustracion == null or not ilustracion.visible
		or recorte == null or not recorte.clip_contents or recorte.mouse_filter != Control.MOUSE_FILTER_IGNORE
		or recorte.z_index <= barra_inferior.z_index
		or margen_biblioteca.get_theme_constant("margin_left") <= 0
		or imagen_volver.texture == null or not boton_volver.text.is_empty()
		or imagen_abrir_mods.texture == null
		or imagen_volver.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		or imagen_abrir_mods.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		or imagen_volver.mouse_filter != Control.MOUSE_FILTER_IGNORE
		or botones_grupo.get_child(0) != game.btn_abrir_mods
		or botones_grupo.get_child(1) != game.btn_mapa_aleatorio
		or botones_grupo.get_child(2) != opciones_selector
		or perfil_selector.get_global_rect().get_center().x < selector.size.x * 0.4
		or perfil_selector.get_global_rect().get_center().x > selector.size.x * 0.6
		or miniatura == null or miniatura.texture != textura
	):
		push_error("La skin debe aportar ilustración, botones y miniatura sin bloquear el selector")
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	game.lbl_info_sel.text = "Mapeado por Creador\nDuración: 01:27 · BPM: 181 · Objetos: 201\nCírculos: 96 · Sliders: 104 · Ruletas: 1\nCS 3.5 · AR 6.0 · OD 4.0 · HP 3.0 · ~1.98★ (estimadas)"
	await process_frame
	await process_frame
	var cabecera: Control = game.panel_cabecera_selector
	if (
		cabecera.size.y > 90.0
		or cabecera.position.y != 0.0
		or not cabecera.get_global_rect().encloses(game.lbl_info_sel.get_global_rect())
		or not cabecera.get_global_rect().encloses(barra_busqueda.get_global_rect())
		or game.lbl_info_sel.get_global_rect().intersects(barra_busqueda.get_global_rect())
		or absf(game.btn_abrir_mods.get_global_rect().get_center().y - game.btn_mapa_aleatorio.get_global_rect().get_center().y) > 1.0
		or absf(game.btn_abrir_mods.get_global_rect().get_center().y - opciones_selector.get_global_rect().get_center().y) > 1.0
	):
		push_error("Los filtros, la información y los iconos deben quedar alineados dentro de sus franjas")
		quit(1)
		return
	var rect_barra := barra_inferior.get_global_rect()
	var rect_grupo := grupo_acciones.get_global_rect()
	if (
		absf(rect_grupo.position.y - rect_barra.position.y - 5.0) > 1.0
		or absf(rect_grupo.end.y - rect_barra.end.y - 5.0) > 1.0
		or absf(game.btn_abrir_mods.get_global_rect().end.x - game.btn_mapa_aleatorio.get_global_rect().position.x) > 1.0
		or absf(game.btn_mapa_aleatorio.get_global_rect().end.x - opciones_selector.get_global_rect().position.x) > 1.0
		or absf(imagen_abrir_mods.size.x / imagen_abrir_mods.size.y - 154.0 / 180.0) > 0.02
		or not rect_barra.encloses(ranking_selector.get_global_rect())
		or (ranking_selector.get_theme_stylebox("normal") as StyleBoxFlat).corner_radius_top_left < 20
		or ranking_selector.alignment != HORIZONTAL_ALIGNMENT_CENTER
	):
		push_error("Los iconos deben conservar su proporción y quedar unidos a la barra inferior: barra=%s grupo=%s mods=%s aleatorio=%s opciones=%s imagen=%s" % [
			rect_barra, rect_grupo, game.btn_abrir_mods.get_global_rect(),
			game.btn_mapa_aleatorio.get_global_rect(), opciones_selector.get_global_rect(), imagen_abrir_mods.size
		])
		quit(1)
		return
	game.lbl_titulo_sel.text = "Título largo ".repeat(30)
	await process_frame
	if game.lbl_titulo_sel.get_global_rect().intersects(barra_busqueda.get_global_rect()):
		push_error("Un título largo no debe desplazar los filtros fuera de la cabecera")
		quit(1)
		return
	root.size = Vector2i(700, 600)
	await process_frame
	await process_frame
	if (
		not selector.get_global_rect().encloses(cabecera.get_global_rect())
		or not cabecera.get_global_rect().encloses(barra_busqueda.get_global_rect())
		or game.lbl_info_sel.get_global_rect().intersects(barra_busqueda.get_global_rect())
	):
		push_error("La cabecera y sus filtros deben caber sin solaparse en una ventana compacta")
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	selector.size = Vector2(1280, 720)
	await process_frame
	await process_frame
	var boton_dificultad := selector.find_child("Dificultad_0_0", true, false) as Button
	var mover_rango := InputEventMouseMotion.new()
	mover_rango.position = boton_dificultad.get_global_rect().end - Vector2(26, boton_dificultad.size.y / 2)
	mover_rango.global_position = mover_rango.position
	root.push_input(mover_rango)
	await process_frame
	if root.gui_get_hovered_control() != boton_dificultad:
		push_error("La zona de rango no debe bloquear el clic sobre la dificultad")
		quit(1)
		return
	var mover_parte_inferior := InputEventMouseMotion.new()
	mover_parte_inferior.position = Vector2(
		game.btn_abrir_mods.get_global_rect().get_center().x,
		barra_inferior.get_global_rect().end.y - 3.0
	)
	mover_parte_inferior.global_position = mover_parte_inferior.position
	root.push_input(mover_parte_inferior)
	await process_frame
	if root.gui_get_hovered_control() != game.btn_abrir_mods:
		push_error("La parte visible inferior del botón de mods debe seguir respondiendo al ratón")
		quit(1)
		return
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_LEFT
	clic.position = game.btn_abrir_mods.get_global_rect().get_center()
	clic.global_position = clic.position
	var mover := InputEventMouseMotion.new()
	mover.position = clic.position
	mover.global_position = clic.position
	root.push_input(mover)
	await process_frame
	clic.pressed = true
	root.push_input(clic)
	await process_frame
	var soltar := InputEventMouseButton.new()
	soltar.button_index = MOUSE_BUTTON_LEFT
	soltar.position = clic.position
	soltar.global_position = clic.position
	soltar.pressed = false
	root.push_input(soltar)
	await process_frame
	if not game.panel_mods_selector.visible:
		push_error("El icono de mods debe seguir respondiendo al clic")
		quit(1)
		return
	await process_frame
	var ayuda := game.panel_mods_selector.find_child("FilaModsAyuda", true, false) as GridContainer
	var dificultad := game.panel_mods_selector.find_child("FilaModsDificultad", true, false) as GridContainer
	var especiales := game.panel_mods_selector.find_child("CategoriaModsEspeciales", true, false) as VBoxContainer
	var tarjeta_mods := game.panel_mods_selector.find_child("PanelModsOpciones", true, false) as PanelContainer
	if ayuda == null or dificultad == null or especiales == null or tarjeta_mods == null:
		push_error("El panel debe separar los mods en ayuda, dificultad y especiales")
		quit(1)
		return
	for codigo in ["EZ", "NF", "HT"]:
		if game.botones_mods[codigo].get_parent() != ayuda:
			push_error("El mod %s debe pertenecer a la categoría de ayuda" % codigo)
			quit(1)
			return
	for codigo in ["HR", "SD", "DT", "PF", "NC", "FL"]:
		if game.botones_mods[codigo].get_parent() != dificultad:
			push_error("El mod %s debe pertenecer a la categoría de dificultad" % codigo)
			quit(1)
			return
	var fila_especiales := especiales.find_child("FilaModsEspeciales", true, false) as GridContainer
	for codigo in ["RX", "AP", "SO"]:
		if game.botones_mods[codigo].get_parent() != fila_especiales:
			push_error("El mod %s debe pertenecer a la categoría de especiales" % codigo)
			quit(1)
			return
	if game.btn_mod_hidden.get_parent() != dificultad or not Rect2(Vector2.ZERO, selector.size).encloses(tarjeta_mods.get_global_rect()):
		push_error("Hidden debe estar en dificultad y el panel debe caber en pantalla: padre=%s, panel=%s, selector=%s" % [game.btn_mod_hidden.get_parent().name, tarjeta_mods.get_global_rect(), selector.size])
		quit(1)
		return
	for boton in [game.botones_mods["EZ"], game.botones_mods["NF"], game.botones_mods["HT"], game.botones_mods["HR"], game.botones_mods["SD"], game.botones_mods["DT"], game.btn_mod_hidden]:
		if not boton.size.is_equal_approx(Vector2(88, 70)):
			push_error("Los iconos de mods deben mantener el mismo tamaño, con o sin skin: %s" % boton.size)
			quit(1)
			return
	var imagen_hr := game.botones_mods["HR"].get_node("ImagenBotonSkin") as TextureRect
	if imagen_hr.modulate.r >= 0.9:
		push_error("El icono de un mod inactivo debe distinguirse del activo")
		quit(1)
		return
	var clic_hr := InputEventMouseButton.new()
	clic_hr.button_index = MOUSE_BUTTON_LEFT
	clic_hr.position = game.botones_mods["HR"].get_global_rect().get_center()
	clic_hr.global_position = clic_hr.position
	var mover_hr := InputEventMouseMotion.new()
	mover_hr.position = clic_hr.position
	mover_hr.global_position = mover_hr.position
	root.push_input(mover_hr)
	clic_hr.pressed = true
	root.push_input(clic_hr)
	var soltar_hr := clic_hr.duplicate() as InputEventMouseButton
	soltar_hr.pressed = false
	root.push_input(soltar_hr)
	await process_frame
	if not game.mods_activos.has("HR") or imagen_hr.modulate != Color.WHITE or not game.lbl_resumen_mods.text.contains("HR"):
		push_error("El clic debe activar el mod y actualizar su icono y resumen")
		quit(1)
		return
	game._manejar_atras()
	if game.panel_mods_selector.visible or not selector.visible:
		push_error("Atrás debe cerrar los mods sin abandonar el selector")
		quit(1)
		return
	var f1 := InputEventKey.new()
	f1.keycode = KEY_F1
	f1.pressed = true
	game._unhandled_input(f1)
	if not game.panel_mods_selector.visible:
		push_error("F1 debe abrir el panel de mods en PC")
		quit(1)
		return
	root.size = Vector2i(700, 600)
	selector.size = Vector2(700, 600)
	await process_frame
	await process_frame
	if not Rect2(Vector2.ZERO, selector.size).encloses(tarjeta_mods.get_global_rect()):
		push_error("Las categorías de mods deben caber en una ventana compacta")
		quit(1)
		return
	game._manejar_atras()
	game.botones_mods["HR"].button_pressed = false
	root.size = Vector2i(1280, 720)
	selector.size = Vector2(1280, 720)
	await process_frame
	game._abrir_selector_mapa_mj()
	selector.size = Vector2(700, 600)
	await process_frame
	await process_frame
	var scroll_acciones := selector.find_child("AccionesSelectorScroll", true, false) as ScrollContainer
	scroll_acciones.ensure_control_visible(game.btn_mj_volver_selector)
	await process_frame
	var rect_scroll := scroll_acciones.get_global_rect()
	var rect_volver: Rect2 = game.btn_mj_volver_selector.get_global_rect()
	if rect_volver.position.x < rect_scroll.position.x or rect_volver.end.x > rect_scroll.end.x + 1.0:
		push_error("Volver a la sala debe seguir accesible al desplazar la barra en pantallas compactas")
		quit(1)
		return
	selector.size = Vector2(1280, 720)
	scroll_acciones.scroll_horizontal = 0
	game._volver_a_sala_mj()
	game.mostrar_selector_canciones()
	await process_frame
	game.botones_mods["HR"].button_pressed = true
	var icono_mod := game.iconos_mods_selector.find_child("ModActivoHR", false, false) as TextureRect
	var imagen_mod := game.botones_mods["HR"].get_node("ImagenBotonSkin") as TextureRect
	if imagen_mod.texture == null or imagen_mod.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED or not game.botones_mods["HR"].text.is_empty() or icono_mod == null or icono_mod.texture == null:
		push_error("Los mods deben usar los iconos de la skin en el panel y la barra")
		quit(1)
		return
	selector.size = Vector2(900, 720)
	game._actualizar_layout_selector()
	if margen_biblioteca.get_theme_constant("margin_left") != 0 or recorte.visible:
		push_error("La ilustración no debe reducir la lista en una pantalla compacta")
		quit(1)
		return
	selector.size = Vector2(1280, 720)
	game._actualizar_layout_selector()
	skin_manager.texturas.erase("selection-options")
	game._aplicar_skin_selector()
	var estilo_grupo_incompleto := grupo_acciones.get_theme_stylebox("panel") as StyleBoxFlat
	if estilo_grupo_incompleto.get_expand_margin(SIDE_TOP) != 0.0 or opciones_selector.text != "Opciones":
		push_error("Una skin incompleta debe conservar el fondo y el botón de opciones accesible")
		quit(1)
		return
	skin_manager.cargar_skin("Default")
	if ilustracion.visible or imagen_volver.texture != null or boton_volver.text != "← Menú":
		push_error("Cambiar a una skin sin ilustraciones debe restaurar los controles y el espacio")
		quit(1)
		return
	var estilo_grupo_sin_skin := grupo_acciones.get_theme_stylebox("panel") as StyleBoxFlat
	if estilo_grupo_sin_skin.get_expand_margin(SIDE_TOP) != 0.0:
		push_error("El grupo de respaldo debe cubrir los botones cuando la skin no aporta iconos")
		quit(1)
		return
	var mod_respaldo := game.iconos_mods_selector.find_child("ModActivoHR", false, false) as Label
	if imagen_mod.texture != null or game.botones_mods["HR"].text != "HR" or mod_respaldo == null or mod_respaldo.text != "HR":
		push_error("Una skin sin iconos debe conservar identificadores accesibles para los mods activos")
		quit(1)
		return
	for archivo in ["selection-mode@2x.png", "menu-back@2x.png", "selection-mods@2x.png", "selection-random@2x.png", "selection-options@2x.png", "selection-mod-hardrock@2x.png", "menu-button-background.png"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(directorio_skin.path_join(archivo)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directorio_skin))

	var audio_hit := AudioStreamWAV.new()
	var audio_back := AudioStreamWAV.new()
	skin_manager.menu_hit = audio_hit
	skin_manager.menu_back = audio_back
	game.call("_reproducir_sonido_menu")
	if game.get("reproductor_sonido_menu").stream != audio_hit:
		push_error("Los menús no usan el sonido compatible menu-hit de la skin")
		quit(1)
		return
	game.call("_reproducir_sonido_menu", true)
	if game.get("reproductor_sonido_menu").stream != audio_back:
		push_error("La navegación atrás no usa el sonido menu-back de la skin")
		quit(1)
		return

	skin_manager.menu_hit = null
	skin_manager.menu_back = null
	game.call("_reproducir_sonido_menu", true)
	if game.get("reproductor_sonido_menu").stream == null:
		push_error("Falta el sonido sintético de respaldo para los menús")
		quit(1)
		return

	var ruta_wav := "user://skin_menu_hit_%d.wav" % Time.get_ticks_usec()
	var archivo := FileAccess.open(ruta_wav, FileAccess.WRITE)
	if archivo == null:
		push_error("No se pudo crear el audio de prueba de la skin")
		quit(1)
		return
	archivo.store_buffer(_wav_de_prueba())
	archivo.close()
	var cargado: AudioStream = skin_manager.call(
		"_cargar_audio_skin_primero",
		{"menuhit.wav": ProjectSettings.globalize_path(ruta_wav)},
		["menuhit", "menu-hit"]
	)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_wav))
	if not cargado is AudioStreamWAV:
		push_error("No se cargó un sample de menú compatible de la skin")
		quit(1)
		return

	game.get("reproductor_sonido_menu").stop()
	game.queue_free()
	await process_frame
	print("Layouts adaptables, espacios de ranking/presencia y sonidos de skin: OK")
	quit(0)

func _wav_de_prueba() -> PackedByteArray:
	var pcm := PackedByteArray()
	pcm.resize(2)
	pcm.encode_s16(0, 0)
	var wav := PackedByteArray()
	wav.append_array("RIFF".to_ascii_buffer())
	wav.append_array(_u32(36 + pcm.size()))
	wav.append_array("WAVEfmt ".to_ascii_buffer())
	wav.append_array(_u32(16))
	wav.append_array(_u16(1))
	wav.append_array(_u16(1))
	wav.append_array(_u32(44100))
	wav.append_array(_u32(88200))
	wav.append_array(_u16(2))
	wav.append_array(_u16(16))
	wav.append_array("data".to_ascii_buffer())
	wav.append_array(_u32(pcm.size()))
	wav.append_array(pcm)
	return wav

func _u16(valor: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(2)
	bytes.encode_u16(0, valor)
	return bytes

func _u32(valor: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(4)
	bytes.encode_u32(0, valor)
	return bytes
