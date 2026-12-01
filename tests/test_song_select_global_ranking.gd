extends SceneTree

func _initialize():
	call_deferred("_run")


func _run():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var route := "user://global_ranking_test_%d.osz" % Time.get_ticks_usec()
	var packer := ZIPPacker.new()
	if packer.open(route) != OK:
		push_error("No se pudo preparar una dificultad para probar el ranking global")
		quit(1)
		return
	packer.start_file("map.osu")
	packer.write_file("""osu file format v14
[Metadata]
Title:Global test
Artist:Test artist
Version:Normal
[HitObjects]
256,192,1000,1,0,0:0:0:0:
""".to_utf8_buffer())
	packer.close_file()
	packer.close()

	var mapa := {
		"ruta": route,
		"titulo": "Global test",
		"artista": "Test artist",
		"creador": "Mapper",
		"dificultades": [{
			"archivo": "map.osu",
			"version": "Normal",
			"notas": 1,
			"cs": 4.0,
			"ar": 5.0,
			"offset_id": ""
		}]
	}
	game.set("red", null)
	game.set("biblioteca_mapas", [mapa])
	game.set("indice_mapa_sel", 0)
	game.set("indice_dif_sel", 0)
	game.call("construir_lista_visual")
	await process_frame
	game.call("_actualizar_resumen_mejor_dificultad", mapa, mapa["dificultades"][0])

	var key := str(game.call("_clave_global_dificultad", mapa, mapa["dificultades"][0]))
	var placa: Label = game.get("lista_canciones_vbox").find_child(
		"RankingGlobalDificultad_0",
		true,
		false
	)
	if key.length() != 64 or placa == null:
		push_error("La dificultad no mostró su puesto global en la lista de mapas")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		quit(1)
		return

	var imagen := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	imagen.fill(Color.CORNFLOWER_BLUE)
	var foto := Marshalls.raw_to_base64(imagen.save_png_to_buffer())
	game.call("_on_ranking_global_recibido", key, [
		{"rank": 1, "player_id": "top-player", "name": "Líder", "score": 9000, "photo": foto},
		{
			"rank": 2,
			"player_id": game.get("perfil_manager").id_activo,
			"name": game.get("perfil_manager").nombre_activo(),
			"score": 4000
		}
	], 2, 4000)
	var resumen: Label = game.get("lbl_ranking_global_sel")
	if (
		placa.text != "#2"
		or not resumen.text.contains("#1")
		or not resumen.text.contains("#2")
		or not resumen.text.contains("(tú)")
	):
		push_error("La lista no reflejó el top global ni el puesto del perfil activo")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		quit(1)
		return
	var avatar: TextureRect = game.get("avatares_ranking_mapa").find_child("FotoPuesto1", true, false)
	if avatar == null or avatar.texture == null:
		push_error("El ranking de la dificultad debe mostrar la foto del jugador")
		quit(1)
		return
	game.call("_actualizar_ranking_global_dificultad", {}, {})
	if game.get("avatares_ranking_mapa").get_child_count() != 0:
		push_error("Las fotos de la dificultad anterior no deben quedar visibles")
		quit(1)
		return

	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
	print("Puestos globales visibles en el selector de mapas: OK")
	quit(0)
