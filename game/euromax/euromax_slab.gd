extends Control
## Schuin vlak (parallellogram) met slagschaduw; skew > 0 leunt naar rechts zoals de cursieve letters van het logo.
const SHADOW := Color(0.02, 0.04, 0.14, 0.55)
var fill := Color.WHITE
var skew := 14.0
var shadow := true
var rule := Color.TRANSPARENT
var rule_h := 0.0

func _points(offset := Vector2.ZERO) -> PackedVector2Array:
	return PackedVector2Array([Vector2(skew, 0) + offset, Vector2(size.x, 0) + offset, Vector2(size.x - skew, size.y) + offset, Vector2(0, size.y) + offset])

func _draw() -> void:
	if shadow: draw_colored_polygon(_points(Vector2(5, 6)), SHADOW)
	draw_colored_polygon(_points(), fill)
	if rule_h > 0.0:
		draw_colored_polygon(PackedVector2Array([Vector2(skew * (1.0 - rule_h / size.y), size.y - rule_h), Vector2(size.x - skew * rule_h / size.y, size.y - rule_h), Vector2(size.x - skew, size.y), Vector2(0, size.y)]), rule)
