extends Control

const Style := preload("res://menu_theme.gd")
const Analysis := preload("res://ride_analysis.gd")
var values := {}

func _ready() -> void:
	custom_minimum_size.y = 210
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	draw_style_box(Style.panel(Style.PAPER, Style.LINE, 10, 0), Rect2(Vector2.ZERO, size))
	var points := PackedVector2Array()
	var font := get_theme_default_font()
	var scale := maxf(100, ceilf(float(values.values().max()) / 100.0) * 100)
	var width := maxf(1, size.x - 86)
	var height := maxf(1, size.y - 48)
	var last := 1
	for seconds in Analysis.WINDOWS:
		if values.has(str(seconds)): last = seconds
	var log_end := log(maxf(2, last))
	for i in range(5):
		var y := 16 + height * (1.0 - i / 4.0)
		draw_line(Vector2(51, y), Vector2(51 + width, y), Style.LINE)
		draw_string(font, Vector2(8, y + 4), "%.0f" % (scale * i / 4.0), HORIZONTAL_ALIGNMENT_RIGHT, 36, 13, Style.MUTED)
	for seconds in [1, 5, 30, 120, 600, 3600]:
		if seconds > last: break
		var x := 51 + width * log(float(seconds)) / log_end
		var caption := tr("RIDES_SECONDS") % seconds if seconds < 60 else tr("RIDES_MINUTES") % (seconds / 60.0)
		draw_string(font, Vector2(x - 18, size.y - 9), caption, HORIZONTAL_ALIGNMENT_CENTER, 40, 13, Style.MUTED)
	for seconds in Analysis.WINDOWS:
		if values.has(str(seconds)):
			points.append(Vector2(51 + width * log(float(seconds)) / log_end, 16 + height * (1.0 - float(values[str(seconds)]) / scale)))
	if points.size() > 1: draw_polyline(points, Style.WOOD, 3.0, true)
	for point in points: draw_circle(point, 3.0, Style.WOOD)
