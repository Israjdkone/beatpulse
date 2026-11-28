extends SceneTree

func _initialize():
	call_deferred("_ejecutar")

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var pool: Array = game.get("pool_hitsounds")
	if pool.is_empty():
		push_error("La prueba requiere el pool de hitsounds del juego")
		quit(1)
		return

	var nota = Node2D.new()
	var indice_inicial = int(game.get("idx_hitsound"))
	game.call("_on_slider_tick", Vector2.ZERO, nota, false, true)
	var indice_despues_de_cola = int(game.get("idx_hitsound"))
	if indice_despues_de_cola != (indice_inicial + 1) % pool.size():
		push_error("La cola del slider no reprodujo un único hitsound")
		quit(1)
		return

	game.call("_on_nota_resuelta", 300, "300", Vector2.ZERO, 0, true)
	if int(game.get("idx_hitsound")) != indice_despues_de_cola:
		push_error("El resultado del slider volvió a reproducir el hitsound de la cola")
		quit(1)
		return

	nota.free()
	game.queue_free()
	await process_frame
	print("Hitsound de cola del slider: único")
	quit(0)
