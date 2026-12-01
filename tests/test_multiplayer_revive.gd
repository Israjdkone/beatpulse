extends SceneTree

const NetScript = preload("res://net_manager.gd")

func _initialize():
	call_deferred("_run")

func _run():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var network = game.get("red")
	network.estado = NetScript.Estado.HOSTEANDO
	network.es_host = true
	network.partida_en_curso = true
	game.set("jugando", true)
	game.set("vida_actual", 1.0)

	game.call("_cambiar_vida", -5.0)
	if (
		not is_equal_approx(float(game.get("vida_actual")), 100.0)
		or not game.get("_reanimacion_online_usada")
		or game.get("partida_terminada")
		or game.get("derrota_pendiente")
	):
		push_error("La primera derrota online debe restaurar toda la vida sin terminar la partida")
		quit(1)
		return

	game.set("_reanimacion_online_usada", false)
	game.set("vida_actual", 0.0)
	game.set("derrota_pendiente", true)
	game.call("_iniciar_derrota")
	if (
		not is_equal_approx(float(game.get("vida_actual")), 100.0)
		or game.get("partida_terminada")
		or game.get("derrota_pendiente")
	):
		push_error("La ruta directa de derrota también debe permitir la reanimación online")
		quit(1)
		return

	game.set("vida_actual", 1.0)
	game.call("_cambiar_vida", -101.0)
	if not game.get("derrota_pendiente"):
		push_error("La segunda derrota debe usar el flujo normal de derrota")
		quit(1)
		return

	game.queue_free()
	await process_frame
	print("Reanimación online única: OK")
	quit(0)
