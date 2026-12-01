extends Node2D

var segmentos: Array[Dictionary] = []
var primer_segmento := 0
var tiempo_actual := 0.0
var radio := 0.0
var escala_campo := 1.0
var frames: Array[Dictionary] = []
var fps_animacion := 60.0
var _dibujando := false


func configurar(notas: Array, preempt: float, radio_nota: float, escala: float, skin: SkinManager) -> void:
	segmentos.clear()
	primer_segmento = 0
	_dibujando = false
	radio = radio_nota
	escala_campo = escala
	frames.clear()
	if skin != null:
		frames.append_array(skin.frames_followpoint)
	fps_animacion = skin.skin_animation_framerate if skin != null else 60.0
	for i in range(notas.size() - 1):
		var anterior: Dictionary = notas[i]
		var siguiente: Dictionary = notas[i + 1]
		if anterior["es_spinner"] or siguiente["es_spinner"] or anterior["combo_set_id"] != siguiente["combo_set_id"]:
			continue
		var origen: Vector2 = anterior["pos"]
		var tiempo_origen := float(anterior["tiempo"])
		if anterior["es_slider"]:
			tiempo_origen += float(anterior["duracion"])
			var puntos: PackedVector2Array = anterior["puntos"]
			if int(anterior["repeticiones"]) % 2 == 1 and not puntos.is_empty():
				origen += puntos[-1]
		var destino: Vector2 = siguiente["pos"]
		var fin := float(siguiente["tiempo"])
		if fin <= tiempo_origen or origen.distance_to(destino) <= radio * 2.0:
			continue
		segmentos.append({
			"origen": origen,
			"destino": destino,
			"inicio": float(anterior["tiempo"]) - preempt,
			"fin": fin,
			"preempt": preempt
		})
	queue_redraw()


func actualizar(tiempo: float) -> void:
	tiempo_actual = tiempo
	while primer_segmento < segmentos.size() and tiempo >= float(segmentos[primer_segmento]["fin"]):
		primer_segmento += 1
	var visible_ahora := primer_segmento < segmentos.size() and tiempo >= float(segmentos[primer_segmento]["inicio"])
	if visible_ahora or _dibujando:
		queue_redraw()
	_dibujando = visible_ahora


func limpiar() -> void:
	segmentos.clear()
	primer_segmento = 0
	_dibujando = false
	queue_redraw()


func _draw() -> void:
	for i in range(primer_segmento, segmentos.size()):
		var segmento: Dictionary = segmentos[i]
		var inicio := float(segmento["inicio"])
		if tiempo_actual < inicio:
			break
		var fin := float(segmento["fin"])
		if tiempo_actual >= fin:
			continue
		var alpha := minf(
			clampf((tiempo_actual - inicio) / minf(0.4, float(segmento["preempt"])), 0.0, 1.0),
			clampf((fin - tiempo_actual) / 0.2, 0.0, 1.0)
		)
		var origen: Vector2 = segmento["origen"]
		var destino: Vector2 = segmento["destino"]
		var direccion := (destino - origen).normalized()
		var distancia := origen.distance_to(destino)
		var espacio := maxf(radio * 1.25, 1.0)
		var desplazamiento := radio + espacio * 0.5
		while desplazamiento < distancia - radio:
			var posicion := origen + direccion * desplazamiento
			if frames.is_empty():
				draw_circle(posicion, maxf(2.0, 2.5 * escala_campo), Color(1.0, 1.0, 1.0, alpha * 0.75))
			else:
				var indice := mini(int((tiempo_actual - inicio) * fps_animacion), frames.size() - 1)
				var frame: Dictionary = frames[indice]
				var textura: Texture2D = frame["tex"]
				var escala_hd := 0.5 if bool(frame["hd"]) else 1.0
				var tamano := textura.get_size() * escala_hd * escala_campo
				draw_set_transform(posicion, direccion.angle())
				draw_texture_rect(textura, Rect2(-tamano * 0.5, tamano), false, Color(1.0, 1.0, 1.0, alpha))
				draw_set_transform(Vector2.ZERO)
			desplazamiento += espacio
