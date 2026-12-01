extends Control

const Style := preload("res://ride_analysis_theme.gd")
const MenuStyle := preload("res://menu_theme.gd")
const Analysis := preload("res://ride_analysis.gd")
const HOUR_SECONDS := 3600
const LOG_TICKS := [1, 5, 30, 120, 600, 3600, 7200]
const COMPARISON_BANDS := [60, 75, 85, 95, 100, 105]
var values := {}
var previous_best := {}
var logarithmic := true

func _ready() -> void:
	custom_minimum_size.y = 233
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func set_logarithmic(enabled: bool) -> void:
	logarithmic = enabled
	queue_redraw()

func set_previous_best(best: Dictionary) -> void:
	previous_best = best
	queue_redraw()

func comparison(seconds: int) -> float:
	var key := str(seconds)
	var best := float(previous_best.get(key, 0.0))
	return float(values[key]) / best * 100.0 if best > 0.0 and values.has(key) else -1.0

func _draw() -> void:
	draw_style_box(MenuStyle.panel(Style.SURFACE, Style.LINE, 0, 10), Rect2(Vector2.ZERO, size))
	if values.is_empty(): return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var font := Style.numbers()
	var max_watts := maxf(100, ceilf(float(values.values().max()) / 100.0) * 100)
	var plot := Rect2(68, 23, maxf(1, size.x - 112), maxf(1, size.y - 61))
	var last := 1
	for seconds in Analysis.WINDOWS:
		if values.has(str(seconds)): last = seconds
	var axis_end := _axis_end(last)
	var previous_percent := -1.0
	for seconds in Analysis.WINDOWS:
		var key := str(seconds)
		if not values.has(key): continue
		var watts := float(values[key])
		var percent := comparison(seconds)
		var point := Vector2(plot.position.x + plot.size.x * _time_fraction(seconds, axis_end),
			plot.end.y - plot.size.y * watts / max_watts)
		if not points.is_empty():
			_draw_fill(points[-1], point, previous_percent, percent, plot.end.y)
		points.append(point)
		colors.append(_comparison_color(percent))
		previous_percent = percent
	for i in range(5):
		var y := plot.position.y + plot.size.y * (1.0 - i / 4.0)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Style.LINE if i == 0 else Style.GRID)
		draw_string(font, Vector2(12, y + 4), "%.0f" % (max_watts * i / 4.0), HORIZONTAL_ALIGNMENT_RIGHT, 46, 13, Style.MUTED)
	for seconds in _time_ticks(axis_end):
		var x := plot.position.x + plot.size.x * _time_fraction(seconds, axis_end)
		var caption := _time_caption(seconds)
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Style.GRID)
		draw_string(font, Vector2(x - 34, size.y - 14), caption, HORIZONTAL_ALIGNMENT_CENTER, 68, 13, Style.MUTED)
	if points.size() > 1: draw_polyline(points, Style.INK, 2.8, true)
	if logarithmic or points.size() == 1:
		for i in range(points.size()): draw_circle(points[i], 3.0, colors[i], true, -1.0, true)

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

func _draw_fill(first: Vector2, last: Vector2, start_percent: float, end_percent: float, baseline: float) -> void:
	var edges := _comparison_edges(start_percent, end_percent)
	var comparable := start_percent >= 0.0 and end_percent >= 0.0
	for i in range(1, edges.size()):
		var left := first.lerp(last, edges[i - 1])
		var right := first.lerp(last, edges[i])
		if left.x >= right.x or minf(left.y, right.y) >= baseline: continue
		var polygon := PackedVector2Array([left, right])
		if right.y < baseline: polygon.append(Vector2(right.x, baseline))
		if left.y < baseline: polygon.append(Vector2(left.x, baseline))
		var percent := lerpf(start_percent, end_percent, (edges[i - 1] + edges[i]) * 0.5) if comparable else -1.0
		draw_colored_polygon(polygon, Color(_comparison_color(percent), 0.46))

static func _comparison_edges(start_percent: float, end_percent: float) -> PackedFloat32Array:
	var edges := PackedFloat32Array([0.0, 1.0])
	if start_percent >= 0.0 and end_percent >= 0.0 and start_percent != end_percent:
		for threshold in COMPARISON_BANDS:
			var crossing := inverse_lerp(start_percent, end_percent, threshold)
			if crossing > 0.0 and crossing < 1.0: edges.append(crossing)
		edges.sort()
	return edges

static func _comparison_color(percent: float) -> Color:
	if percent < 0.0: return Style.MUTED
	for i in range(COMPARISON_BANDS.size()):
		if percent < COMPARISON_BANDS[i]: return Style.POWER_ZONE_COLORS[i]
	return Style.POWER_ZONE_COLORS[-1]
