extends Control
## Gele ster uit de sterrenboog van het EuroMax-logo.
var colour := Color("f6c21e")

static func points(center: Vector2, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		var rr := radius if i % 2 == 0 else radius * 0.40
		var a := deg_to_rad(-90.0 + i * 36.0)
		pts.append(center + Vector2(cos(a), sin(a)) * rr)
	return pts

func _draw() -> void:
	draw_colored_polygon(points(size * 0.5, minf(size.x, size.y) * 0.5), colour)
