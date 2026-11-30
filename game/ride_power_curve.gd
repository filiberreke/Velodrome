extends Control

const Style := preload("res://ride_analysis_theme.gd")
const MenuStyle := preload("res://menu_theme.gd")
const Analysis := preload("res://ride_analysis.gd")
var values := {}

func _ready() -> void:
	custom_minimum_size.y = 233
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	draw_style_box(MenuStyle.panel(Style.SURFACE, Style.LINE, 0, 10), Rect2(Vector2.ZERO, size))
	if values.is_empty(): return
	var points := PackedVector2Array()
	var font := Style.numbers()
	var scale := maxf(100, ceilf(float(values.values().max()) / 100.0) * 100)
	var plot := Rect2(68, 23, maxf(1, size.x - 112), maxf(1, size.y - 61))
	var last := 1
	for seconds in Analysis.WINDOWS:
		if values.has(str(seconds)): last = seconds
	var log_end := log(maxf(2, last))
	for i in range(5):
		var y := plot.position.y + plot.size.y * (1.0 - i / 4.0)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Style.LINE if i == 0 else Style.GRID)
		draw_string(font, Vector2(12, y + 4), "%.0f" % (scale * i / 4.0), HORIZONTAL_ALIGNMENT_RIGHT, 46, 13, Style.MUTED)
	for seconds in [1, 5, 30, 120, 600, 3600]:
		if seconds > last: break
		var x := plot.position.x + plot.size.x * log(float(seconds)) / log_end
		var caption := tr("RIDES_SECONDS") % seconds if seconds < 60 else tr("RIDES_MINUTES") % (seconds / 60.0)
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Style.GRID)
		draw_string(font, Vector2(x - 34, size.y - 14), caption, HORIZONTAL_ALIGNMENT_CENTER, 68, 13, Style.MUTED)
	for seconds in Analysis.WINDOWS:
		if values.has(str(seconds)):
			points.append(Vector2(plot.position.x + plot.size.x * log(float(seconds)) / log_end,
				plot.position.y + plot.size.y * (1.0 - float(values[str(seconds)]) / scale)))
	if points.size() > 1: draw_polyline(points, Style.POWER, 2.8, true)
	for point in points: draw_circle(point, 3.0, Style.POWER, true, -1.0, true)
