extends SceneTree

const TEXTURA_GEKI = preload("res://assets/judgements/geki.png")
const TEXTURA_KATU = preload("res://assets/judgements/katu.png")

func _initialize():
	call_deferred("_ejecutar")

func _resolver(game: Node, combo_set_id: int, indice: int, cantidad: int, puntos: int):
	var nota = load("res://nota.tscn").instantiate()
	nota.combo_set_id = combo_set_id
	nota.combo_set_object_index = indice
	nota.combo_set_size = cantidad
	nota.es_ultimo_objeto_combo = indice == cantidad - 1
	game.call(
		"_on_nota_resuelta",
		puntos,
		"300" if puntos == 300 else "100" if puntos == 100 else "50" if puntos == 50 else "MISS",
		Vector2.ZERO,
		0,
		true,
		nota
	)
	nota.free()

func _ejecutar():
	var game = load("res://juego.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var skin_manager = game.get("skin_manager")
	game.set("skin_manager", null)
	_resolver(game, 0, 1, 2, 300)
	if game.get("conteo_geki") != 0:
		push_error("Se clasificó un combo antes de resolver todos sus objetos")
		quit(1)
		return
	_resolver(game, 0, 0, 2, 100)
	_resolver(game, 1, 0, 2, 300)
	_resolver(game, 1, 1, 2, 300)
	_resolver(game, 2, 0, 2, 300)
	_resolver(game, 2, 1, 2, 50)
	_resolver(game, 3, 0, 2, 300)
	_resolver(game, 3, 1, 2, 100)
	if (
		game.get("conteo_geki") != 1
		or game.get("conteo_katu_300") != 1
		or game.get("conteo_katu_100") != 1
		or game.get("conteo_300") != 5
		or game.get("conteo_100") != 2
		or game.get("conteo_50") != 1
	):
		push_error("Los juicios no se agruparon correctamente al resolver notas fuera de orden")
		quit(1)
		return
	var mostro_geki = false
	var mostro_katu = false
	for hijo in game.get_children():
		if hijo is Sprite2D:
			mostro_geki = mostro_geki or (
				hijo.texture == TEXTURA_GEKI
				and hijo.modulate == Color(0.35, 0.85, 1.0)
				and hijo.scale.x < 0.25
			)
			mostro_katu = mostro_katu or (
				hijo.texture == TEXTURA_KATU
				and hijo.modulate == Color(0.4, 1.0, 0.65)
				and hijo.scale.x < 0.25
			)
	if not mostro_geki or not mostro_katu:
		push_error("La jugabilidad no mostró los indicadores gráficos de Geki/Katu")
		quit(1)
		return
	var imagen = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	imagen.fill(Color.WHITE)
	var textura_skin = ImageTexture.create_from_image(imagen)
	skin_manager.texturas["hit300g"] = {"tex": textura_skin, "hd": false}
	skin_manager.texturas["hit100k"] = {"tex": textura_skin, "hd": false}
	game.set("skin_manager", skin_manager)
	_resolver(game, 4, 0, 1, 300)
	_resolver(game, 5, 0, 2, 300)
	_resolver(game, 5, 1, 2, 100)
	var mostro_geki_skin = false
	var mostro_katu_skin = false
	for hijo in game.get_children():
		if hijo is Sprite2D and hijo.texture == textura_skin:
			mostro_geki_skin = mostro_geki_skin or hijo.modulate == Color(0.35, 0.85, 1.0)
			mostro_katu_skin = mostro_katu_skin or hijo.modulate == Color(0.4, 1.0, 0.65)
	if not mostro_geki_skin or not mostro_katu_skin:
		push_error("Los indicadores de Geki/Katu no usaron las imágenes de la skin")
		quit(1)
		return
	await create_timer(0.5).timeout
	game.queue_free()
	await process_frame
	print("Conteo Geki/Katu por combo-set y juicios fuera de orden: OK")
	quit(0)
