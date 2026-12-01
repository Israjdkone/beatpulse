extends Control

var errores := PackedFloat32Array()

func establecer_errores(valores: PackedFloat32Array) -> void:
	errores = valores.duplicate()
	queue_redraw()

func _draw() -> void:
	var margen := 8.0
	var alto := maxf(size.y - margen * 2.0, 1.0)
	var ancho := maxf(size.x - margen * 2.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.025, 0.035, 0.055, 0.95))
	draw_line(Vector2(margen, size.y / 2.0), Vector2(size.x - margen, size.y / 2.0), Color(0.55, 0.7, 0.8, 0.8))
	for i in range(errores.size()):
		var x := margen + ancho * float(i) / float(maxi(errores.size() - 1, 1))
		var y := margen + alto * (0.5 + clampf(errores[i] / 400.0, -0.5, 0.5))
		draw_circle(Vector2(x, y), 2.0, Color(0.35, 0.85, 1.0))
