extends SceneTree

const Catalogo = preload("res://osu_oficial.gd")

func _initialize() -> void:
	call_deferred("_ejecutar")


func _ejecutar() -> void:
	var catalogo = Catalogo.new()
	root.add_child(catalogo)
	catalogo.trabajadores_img.clear()
	catalogo.resultados_crudos = [
		{"id": 1, "title": "Con", "video": true},
		{"id": 2, "title": "Sin", "video": false},
		{"id": 3, "title": "Desconocido"},
		{"id": 4, "title": "Numérico", "video": 1},
		{"id": 5, "title": "Inválido", "video": "false"}
	]
	catalogo._renderizar_resultados()
	var esperados := ["Con vídeo", "Sin vídeo", "Vídeo desconocido", "Con vídeo", "Vídeo desconocido"]
	for i in range(esperados.size()):
		var indicador := catalogo.lista_resultados.get_child(i).find_child("IndicadorVideo", true, false) as Label
		if indicador == null or indicador.text != esperados[i]:
			push_error("Indicador de vídeo incorrecto en el resultado %d" % i)
			quit(1)
			return
	catalogo.queue_free()
	await process_frame
	print("Indicadores de vídeo del catálogo: OK")
	quit(0)
