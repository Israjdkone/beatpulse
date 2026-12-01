extends SceneTree

const Replay = preload("res://replay_beatpulse.gd")

func _initialize() -> void:
	var replay := Replay.new()
	if not replay.registrar(-200, Vector2(256, 192), 0):
		push_error(replay.error)
		quit(1)
		return
	replay.registrar(-200, Vector2(256, 192), 0)
	if replay.fotogramas.size() != 1:
		push_error("Los cuadros idénticos del mismo milisegundo no deben ocupar espacio.")
		quit(1)
		return
	replay.registrar(1000, Vector2(100.5, 120), 4)
	replay.registrar(999, Vector2(120, 130), 0)
	var datos := {"frames": replay.fotogramas, "map_md5": "a".repeat(32)}
	var comprimido := Replay.codificar(datos)
	var leido := Replay.decodificar(comprimido)
	if leido.get("frames", []) != datos.frames or int(leido.frames[2][0]) != 1000:
		push_error("La replay debe conservar los fotogramas y el orden temporal: %s / %s" % [leido, datos])
		quit(1)
		return
	for frames in [
		[], [[2, 0, 0, 0], [1, 0, 0, 0]], [[0, INF, 0, 0]],
		[[0, 0, 0, 16]], [[0, 5000, 0, 0]], [[0.5, 0, 0, 0]]
	]:
		if Replay.validar_fotogramas(frames):
			push_error("La replay aceptó fotogramas inválidos: %s" % [frames])
			quit(1)
			return
	if not Replay.decodificar(PackedByteArray([1, 2, 3])).is_empty():
		push_error("La replay aceptó datos comprimidos inválidos.")
		quit(1)
		return
	print("Replay: captura ordenada, compresión y validación: OK")
	quit(0)
