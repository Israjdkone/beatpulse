extends SceneTree

const VideoManagerScript = preload("res://video_manager.gd")

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not VideoManagerScript.ffmpeg_disponible():
		print("Prueba de preparación de video omitida: FFmpeg no está disponible.")
		quit(0)
		return
	var nombre := "video-test-%d" % Time.get_ticks_usec()
	var directorio := "user://%s" % nombre
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directorio))
	var video := "%s/video.mp4" % directorio
	var salida: Array = []
	var codigo := OS.execute(VideoManagerScript._buscar_ffmpeg(), [
		"-v", "error", "-f", "lavfi", "-i", "color=c=red:s=64x64:r=10",
		"-t", "1", "-c:v", "mpeg4", ProjectSettings.globalize_path(video)
	], salida, true)
	if codigo != 0:
		push_error("No se pudo crear el video de prueba: %s" % str(salida))
		quit(1)
		return
	var ruta_mapa := "%s/mapa.osz" % directorio
	var packer := ZIPPacker.new()
	if packer.open(ruta_mapa) != OK:
		push_error("No se pudo crear el mapa de prueba")
		quit(1)
		return
	packer.start_file("map.osu")
	packer.write_file("""osu file format v14
[General]
AudioLeadIn: 1000
[Metadata]
Title:Video test
Artist:Test
Version:Normal
[Difficulty]
CircleSize:4
ApproachRate:5
SliderMultiplier:1.4
SliderTickRate:1
[Events]
Video,0,"video.mp4",0,0
[TimingPoints]
0,500,4,2,0,100,1,0
[HitObjects]
256,192,3000,1,0,0:0:0:0:
""".to_utf8_buffer())
	packer.close_file()
	packer.start_file("video.mp4")
	packer.write_file(FileAccess.get_file_as_bytes(video))
	packer.close_file()
	packer.close()

	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.skin_manager.mostrar_videos = true
	game.biblioteca_mapas = [{
		"ruta": ruta_mapa, "titulo": "Video test", "artista": "Test", "creador": "Test",
		"preview_ms": -1, "dificultades": [{"archivo": "map.osu", "version": "Normal"}]
	}]
	game.indice_mapa_sel = 0
	game.indice_dif_sel = 0
	game.cargar_fondo_desde_osz(ruta_mapa, "map.osu")
	if game.video_pendiente.is_empty() or game.video_manager.tiene_cache(ruta_mapa, "video.mp4"):
		push_error("La conversión pendiente no debe aparecer como una caché terminada")
		quit(1)
		return
	game._on_jugar_presionado()
	if not game._juego_esperando_video or game.jugando:
		push_error("La partida debe esperar al video antes de comenzar")
		quit(1)
		return
	var limite := Time.get_ticks_msec() + 15000
	while not game.jugando and Time.get_ticks_msec() < limite:
		await create_timer(0.02).timeout
	if not game.jugando or not game.video_activo or not game.video_manager.tiene_cache(ruta_mapa, "video.mp4"):
		push_error("La partida no comenzó con el video ya preparado")
		quit(1)
		return
	if not game._video_espera_audio or not game.video_player.paused:
		push_error("El video debe permanecer pausado durante la cuenta atrás")
		quit(1)
		return
	game.detener_video()
	var cache: String = game.video_manager.ruta_cache(ruta_mapa, "video.mp4")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cache))
	game.video_manager.convertir(ruta_mapa, "video.mp4")
	if not game.video_manager.esta_convirtiendo():
		push_error("No se inició la segunda conversión")
		quit(1)
		return
	game.detener_video()
	if game.video_manager.esta_convirtiendo() or game.video_manager.tiene_cache(ruta_mapa, "video.mp4"):
		push_error("Cancelar no debe dejar una caché incompleta")
		quit(1)
		return
	game.jugando = false
	var ruta_segunda := "%s/segundo.osz" % directorio
	DirAccess.copy_absolute(ProjectSettings.globalize_path(ruta_mapa), ProjectSettings.globalize_path(ruta_segunda))
	game.cargar_fondo_desde_osz(ruta_mapa, "map.osu")
	game.cargar_fondo_desde_osz(ruta_segunda, "map.osu")
	if game.video_pendiente.get("ruta", "") != ruta_segunda:
		push_error("Al cambiar de mapa debe prepararse el video nuevo")
		quit(1)
		return
	game.biblioteca_mapas[0]["ruta"] = ruta_segunda
	game._on_jugar_presionado()
	game.mostrar_menu_principal()
	limite = Time.get_ticks_msec() + 15000
	while not game.video_activo and Time.get_ticks_msec() < limite:
		await create_timer(0.02).timeout
	if game.jugando or game.video_ruta_zip_actual != ruta_segunda or game.video_manager.tiene_cache(ruta_mapa, "video.mp4"):
		push_error("La conversión anterior no debe ocupar el lugar del video nuevo")
		quit(1)
		return
	game.detener_video()
	var cache_segunda: String = game.video_manager.ruta_cache(ruta_segunda, "video.mp4")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cache_segunda))
	game.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_mapa))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ruta_segunda))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(video))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directorio))
	print("Preparación, inicio y cancelación de video: OK")
	quit(0)
