extends SceneTree

class FakeNetwork extends Node:
	var submissions: Array[Dictionary] = []

	func activo() -> bool:
		return false

	func enviar_puntaje_global(
		map_key: String,
		player_id: String,
		player_name: String,
		score: int,
		accuracy: float,
		max_combo: int
	) -> void:
		submissions.append({
			"map_key": map_key,
			"player_id": player_id,
			"name": player_name,
			"score": score,
			"accuracy": accuracy,
			"max_combo": max_combo
		})


func _initialize():
	call_deferred("_run")


func _run():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame

	var route := "user://global_score_test_%d.osz" % Time.get_ticks_usec()
	var packer := ZIPPacker.new()
	if packer.open(route) != OK:
		push_error("No se pudo preparar el mapa temporal para la puntuación global")
		quit(1)
		return
	packer.start_file("map.osu")
	packer.write_file("""osu file format v14
[Metadata]
Title:Score test
Artist:Test artist
Version:Normal
[HitObjects]
256,192,1000,1,0,0:0:0:0:
""".to_utf8_buffer())
	packer.close_file()
	packer.close()

	var dificultad := {"archivo": "map.osu", "version": "Normal"}
	var mapa := {"ruta": route, "dificultades": [dificultad]}
	game.set("biblioteca_mapas", [mapa])
	game.set("indice_mapa_sel", 0)
	game.set("indice_dif_sel", 0)
	game.set("puntuacion", 123456)
	game.set("max_combo", 123)
	var fake_network := FakeNetwork.new()
	game.add_child(fake_network)
	game.set("red", fake_network)

	game.call("_enviar_puntaje_final", false)
	if fake_network.submissions.size() != 1:
		push_error("Completar una dificultad no envió su puntuación global")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		quit(1)
		return
	var submission: Dictionary = fake_network.submissions[0]
	if (
		submission.get("map_key", "").length() != 64
		or submission.get("player_id", "") != game.get("perfil_manager").id_activo
		or submission.get("score", 0) != 123456
		or submission.get("max_combo", 0) != 123
	):
		push_error("La puntuación global no incluyó la dificultad y el perfil correctos")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		quit(1)
		return

	game.call("_enviar_puntaje_final", true)
	if fake_network.submissions.size() != 1:
		push_error("Una derrota no debe enviar una puntuación al ranking global")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		quit(1)
		return

	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
	print("Envío global solo al completar el mapa: OK")
	quit(0)
