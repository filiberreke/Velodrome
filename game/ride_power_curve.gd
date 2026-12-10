extends Control

const Style := preload("res://ride_analysis_theme.gd")
const MenuStyle := preload("res://menu_theme.gd")
const Analysis := preload("res://ride_analysis.gd")
const HOUR_SECONDS := 3600
const LOG_TICKS := [1, 5, 30, 120, 600, 3600, 7200]
var values := {}
var comparison_curves: Array[Dictionary] = []
var logarithmic := true

func _ready() -> void:
	custom_minimum_size.y = 233
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func set_logarithmic(enabled: bool) -> void:
	logarithmic = enabled
	queue_redraw()

func set_comparison_curves(curves: Array[Dictionary]) -> void:
	comparison_curves = curves
	queue_redraw()

func _draw() -> void:
	draw_style_box(MenuStyle.panel(Style.SURFACE, Style.LINE, 0, 10), Rect2(Vector2.ZERO, size))
	var curves := comparison_curves
	if curves.is_empty():
		if values.is_empty(): return
		curves = [{"values": values, "color": Style.INK, "width": 2.8}]
	var font := Style.numbers()
	var last := 1
	var maximum := 0.0
	for curve in curves:
		for seconds in Analysis.WINDOWS:
			var key := str(seconds)
			if not curve.values.has(key): continue
			last = maxi(last, seconds)
			maximum = maxf(maximum, float(curve.values[key]))
	var max_watts := maxf(100, ceilf(maximum / 100.0) * 100)
	var plot := Rect2(68, 23, maxf(1, size.x - 112), maxf(1, size.y - 61))
	var axis_end := _axis_end(last)
	for i in range(5):
		var y := plot.position.y + plot.size.y * (1.0 - i / 4.0)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Style.LINE if i == 0 else Style.GRID)
		draw_string(font, Vector2(12, y + 4), "%.0f" % (max_watts * i / 4.0), HORIZONTAL_ALIGNMENT_RIGHT, 46, 13, Style.MUTED)
	for seconds in _time_ticks(axis_end):
		var x := plot.position.x + plot.size.x * _time_fraction(seconds, axis_end)
		var caption := _time_caption(seconds)
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Style.GRID)
		draw_string(font, Vector2(x - 34, size.y - 14), caption, HORIZONTAL_ALIGNMENT_CENTER, 68, 13, Style.MUTED)
	for curve in curves:
		_draw_curve(curve, plot, axis_end, max_watts)

func _draw_curve(curve: Dictionary, plot: Rect2, axis_end: int, max_watts: float) -> void:
	var points := PackedVector2Array()
	for seconds in Analysis.WINDOWS:
		var key := str(seconds)
		if not curve.values.has(key): continue
		var watts := float(curve.values[key])
		points.append(Vector2(plot.position.x + plot.size.x * _time_fraction(seconds, axis_end),
			plot.end.y - plot.size.y * watts / max_watts))
	if points.size() > 1: draw_polyline(points, curve.color, curve.width, true)
	if points.size() == 1 or (comparison_curves.is_empty() and logarithmic):
		var radius: float = 3.0 if comparison_curves.is_empty() else float(curve.width) * 0.7 + 0.9
		for point in points: draw_circle(point, radius, curve.color, true, -1.0, true)

static func _axis_end(last: int) -> int:
	return maxi(1, ceili(float(last) / HOUR_SECONDS)) * HOUR_SECONDS

func _time_fraction(seconds: int, axis_end: int) -> float:
	if logarithmic:
		return log(float(seconds)) / log(float(axis_end))
	return float(seconds) / axis_end

func _time_ticks(axis_end: int) -> Array:
	if logarithmic:
		return LOG_TICKS.filter(func(seconds): return seconds <= axis_end)
	var ticks: Array[int] = []
	for i in range(7):
		ticks.append(roundi(axis_end * i / 6.0))
	return ticks

func _time_caption(seconds: int) -> String:
	if seconds >= HOUR_SECONDS and seconds % HOUR_SECONDS == 0:
		return tr("RIDES_HOURS") % (seconds / float(HOUR_SECONDS))
	if seconds >= 60:
		return tr("RIDES_MINUTES") % (seconds / 60.0)
	return tr("RIDES_SECONDS") % seconds
