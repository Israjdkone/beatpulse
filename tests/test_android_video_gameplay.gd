extends SceneTree

const JuegoScene = preload("res://juego.tscn")

class VideoPlayerStub:
	extends RefCounted

	var stream = "map-video"
	var stream_position: float = 12.0
	var stop_calls: int = 0
	var play_calls: int = 0
	var paused: bool = false
	var position: Vector2
	var size: Vector2
	var stretch_mode: int = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

	func stop() -> void:
		stop_calls += 1

	func play() -> void:
		play_calls += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = JuegoScene.instantiate()
	root.add_child(game)
	await process_frame
	game.set("video_activo", true)
	game.set("video_es_android", true)
	game.call("_actualizar_fondo_video_negro")
	var black_background: ColorRect = game.get("fondo_video_negro")
	if not black_background.visible or black_background.color != Color.BLACK:
		push_error("El video Android no muestra el fondo negro detrás de las franjas")
		game.queue_free()
		quit(1)
		return
	var player := VideoPlayerStub.new()
	game.set("video_player_android", player)
	var route := "user://video_gameplay_test_%d.osz" % Time.get_ticks_usec()
	var packer := ZIPPacker.new()
	if packer.open(route) != OK:
		push_error("No se pudo crear el mapa temporal con video")
		game.queue_free()
		quit(1)
		return
	packer.start_file("map.osu")
	packer.write_file("""osu file format v14
[Events]
Video,0,"video.mp4",0,0
""".to_utf8_buffer())
	packer.close_file()
	packer.start_file("video.mp4")
	packer.write_file(PackedByteArray([0]))
	packer.close_file()
	packer.close()
	game.set("video_ruta_zip_actual", route)
	game.set("video_archivo_actual", "video.mp4")
	game.call("cargar_fondo_desde_osz", route, "map.osu")
	if player.stop_calls != 0 or not game.get("video_activo"):
		push_error("Recargar el fondo del mismo mapa detuvo el video Android")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		game.queue_free()
		quit(1)
		return

	game.call("_reiniciar_video_para_juego")
	if player.stop_calls != 0:
		push_error("La transición a gameplay no debe detener el decoder Android")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		game.queue_free()
		quit(1)
		return
	if player.play_calls != 1 or not is_zero_approx(player.stream_position):
		push_error("El video Android no se reinició desde el inicio al entrar a gameplay")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		game.queue_free()
		quit(1)
		return
	if not player.paused:
		push_error("El video debe esperar al inicio de la música")
		quit(1)
		return

	game.get("skin_manager").modo_aspecto_video = "stretch"
	game.call("_aplicar_modo_aspecto_video")
	if player.stretch_mode != TextureRect.STRETCH_SCALE:
		push_error("El modo de pantalla completa no estira el video Android")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		game.queue_free()
		quit(1)
		return
	game.get("skin_manager").modo_aspecto_video = "original"
	game.call("_aplicar_modo_aspecto_video")
	if player.stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
		push_error("El modo original no conserva la proporción del video Android")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		game.queue_free()
		quit(1)
		return

	game.set("video_es_android", false)
	game.set("video_activo", true)
	game.get("skin_manager").modo_aspecto_video = "stretch"
	game.call("_aplicar_modo_aspecto_video")
	var native_player: VideoStreamPlayer = game.get("video_player")
	if not native_player.expand or native_player.size != game.get_viewport_rect().size:
		push_error("El modo estirado no ocupa la pantalla en VideoStreamPlayer")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		game.queue_free()
		quit(1)
		return
	var fitted: Rect2 = game.call(
		"_calcular_rect_video_proporcional",
		Vector2(1920, 1080),
		Vector2(2000, 900)
	)
	if (
		not is_equal_approx(fitted.position.x, 200.0)
		or not is_zero_approx(fitted.position.y)
		or not is_equal_approx(fitted.size.x, 1600.0)
		or not is_equal_approx(fitted.size.y, 900.0)
	):
		push_error("El modo normal no centra el video con su proporción original")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
		game.queue_free()
		quit(1)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(route))
	game.queue_free()
	await process_frame
	print("Transición a gameplay y modos de aspecto Android/escritorio: OK")
	quit(0)
