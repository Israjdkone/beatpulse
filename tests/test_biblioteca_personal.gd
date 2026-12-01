extends SceneTree

const BibliotecaPersonal = preload("res://biblioteca_personal.gd")

func _initialize() -> void:
	call_deferred("_ejecutar")

func _ejecutar() -> void:
	var juego = load("res://juego.tscn").instantiate()
	root.add_child(juego)
	await process_frame
	var mapa := {
		"ruta": "", "titulo": "Prueba", "artista": "Artista", "creador": "Creador",
		"dificultades": [
			{"archivo": "easy.osu", "version": "Easy", "notas": 10, "cs": 3.0, "ar": 3.0, "hash_sha256": "a".repeat(64)},
			{"archivo": "hard.osu", "version": "Hard", "notas": 20, "cs": 4.0, "ar": 8.0, "hash_sha256": "b".repeat(64)}
		]
	}
	juego.biblioteca_mapas = [mapa]
	juego.indice_mapa_sel = 0
	juego.indice_dif_sel = 0
	juego._refrescar_acciones_biblioteca()
	juego._alternar_favorito()
	juego.campo_nombre_coleccion.text = "Práctica"
	juego._crear_coleccion()
	juego._alternar_mapa_coleccion()
	var guardado = BibliotecaPersonal.new()
	guardado.cargar()
	if guardado.favoritos != ["a".repeat(64)] or guardado.colecciones.get("Práctica", []) != ["a".repeat(64)]:
		push_error("Favoritos y colecciones deben persistir por huella del mapa")
		quit(1)
		return
	if not juego._mapa_pasa_filtros(mapa, "hard"):
		push_error("La búsqueda debe encontrar nombres de dificultad")
		quit(1)
		return
	juego.filtro_ar.select(1)
	if juego._mapa_pasa_filtros(mapa, "hard") or not juego._mapa_pasa_filtros(mapa, "easy"):
		push_error("El filtro AR debe aplicarse a la dificultad buscada")
		quit(1)
		return
	juego._alternar_mapa_coleccion()
	if juego._mapa_pasa_filtros(mapa, ""):
		push_error("El mapa quitado no debe aparecer en la colección")
		quit(1)
		return
	juego.coleccion_pendiente_borrado = "Práctica"
	juego._borrar_coleccion()
	guardado = BibliotecaPersonal.new()
	guardado.cargar()
	if guardado.colecciones.has("Práctica") or guardado.favoritos != ["a".repeat(64)]:
		push_error("Eliminar una colección no debe eliminar favoritos")
		quit(1)
		return
	var ruta_mapa := "user://test_biblioteca_selector.osz"
	var packer := ZIPPacker.new()
	if packer.open(ruta_mapa) != OK:
		push_error("No se pudo crear el mapa de prueba")
		quit(1)
		return
	for archivo in ["easy.osu", "hard.osu"]:
		packer.start_file(archivo)
		packer.write_file("osu file format v14\n[General]\n[Metadata]\nTitle:Prueba\n[HitObjects]\n".to_utf8_buffer())
		packer.close_file()
	packer.close()
	mapa["ruta"] = ruta_mapa
	juego.filtro_ar.select(3)
	juego.campo_busqueda_mapa.text = "hard"
	juego.construir_lista_visual()
	await process_frame
	var boton := juego.lista_canciones_vbox.find_child("CancionMapa_0", true, false) as Button
	if boton == null:
		push_error("La dificultad filtrada no aparece en el selector")
		quit(1)
		return
	boton.pressed.emit()
	if juego.indice_dif_sel != 1:
		push_error("Al elegir una canción filtrada debe seleccionarse una dificultad visible")
		quit(1)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
	juego.queue_free()
	await process_frame
	print("Favoritos, colecciones y filtros de dificultad persistentes: OK")
	quit(0)
