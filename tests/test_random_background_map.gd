extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set("biblioteca_mapas", [
		{"ruta": "mapa_a.osz"},
		{"ruta": "mapa_b.osz"},
		{"ruta": "mapa_c.osz"}
	])
	game.set("indice_mapa_sel", -1)

	seed(7451)
	var indice_esperado = randi_range(0, 2)
	seed(7451)
	var indice_aleatorio = game.call("_elegir_indice_mapa_inicial")
	if indice_aleatorio != indice_esperado or indice_aleatorio < 0 or indice_aleatorio >= 3:
		push_error("La selección inicial no eligió un índice aleatorio válido")
		quit(1)
		return

	game.set("indice_mapa_sel", 2)
	if game.call("_elegir_indice_mapa_inicial") != 2:
		push_error("El reescaneo cambió el mapa que ya estaba seleccionado")
		quit(1)
		return
	if game.call("_elegir_indice_mapa_inicial", "mapa_a.osz") != 0:
		push_error("La importación no mantuvo su selección explícita")
		quit(1)
		return

	game.set("biblioteca_mapas", [])
	if game.call("_elegir_indice_mapa_inicial") != -1:
		push_error("La selección aleatoria no manejó una biblioteca vacía")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Selección aleatoria inicial y preservación de selección/importación: OK")
	quit(0)
