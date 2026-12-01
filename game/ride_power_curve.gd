extends Control

const Style := preload("res://ride_analysis_theme.gd")
const MenuStyle := preload("res://menu_theme.gd")
const Analysis := preload("res://ride_analysis.gd")
var values := {}
var ftp_w := 0.0

func _ready() -> void:
	custom_minimum_size.y = 233
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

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
	var log_end := log(maxf(2, last))
	var previous_watts := 0.0
	for seconds in Analysis.WINDOWS:
		var key := str(seconds)
		if not values.has(key): continue
		var watts := float(values[key])
		var point := Vector2(plot.position.x + plot.size.x * log(float(seconds)) / log_end,
			plot.end.y - plot.size.y * watts / max_watts)
		if not points.is_empty():
			_draw_fill(points[-1], point, previous_watts, watts, plot.end.y)
		points.append(point)
		colors.append(_zone_color(watts))
		previous_watts = watts
	for i in range(5):
		var y := plot.position.y + plot.size.y * (1.0 - i / 4.0)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Style.LINE if i == 0 else Style.GRID)
		draw_string(font, Vector2(12, y + 4), "%.0f" % (max_watts * i / 4.0), HORIZONTAL_ALIGNMENT_RIGHT, 46, 13, Style.MUTED)
	for seconds in [1, 5, 30, 120, 600, 3600]:
		if seconds > last: break
		var x := plot.position.x + plot.size.x * log(float(seconds)) / log_end
		var caption := tr("RIDES_SECONDS") % seconds if seconds < 60 else tr("RIDES_MINUTES") % (seconds / 60.0)
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Style.GRID)
		draw_string(font, Vector2(x - 34, size.y - 14), caption, HORIZONTAL_ALIGNMENT_CENTER, 68, 13, Style.MUTED)
	if points.size() > 1: draw_polyline(points, Style.INK, 2.8, true)
	for i in range(points.size()): draw_circle(points[i], 3.0, colors[i], true, -1.0, true)

func _draw_fill(first: Vector2, last: Vector2, start_watts: float, end_watts: float, baseline: float) -> void:
	var edges := _zone_edges(start_watts, end_watts)
	for i in range(1, edges.size()):
		var left := first.lerp(last, edges[i - 1])
		var right := first.lerp(last, edges[i])
		if left.x >= right.x or minf(left.y, right.y) >= baseline: continue
		var polygon := PackedVector2Array([left, right])
		if right.y < baseline: polygon.append(Vector2(right.x, baseline))
		if left.y < baseline: polygon.append(Vector2(left.x, baseline))
		var watts := lerpf(start_watts, end_watts, (edges[i - 1] + edges[i]) * 0.5)
		draw_colored_polygon(polygon, Color(_zone_color(watts), 0.46))

func _zone_edges(start_watts: float, end_watts: float) -> PackedFloat32Array:
	var edges := PackedFloat32Array([0.0, 1.0])
	if ftp_w > 0.0 and start_watts != end_watts:
		for threshold in Analysis.POWER_BANDS:
			var crossing := inverse_lerp(start_watts, end_watts, threshold * ftp_w)
			if crossing > 0.0 and crossing < 1.0: edges.append(crossing)
		edges.sort()
	return edges

func _zone_color(watts: float) -> Color:
	if ftp_w <= 0.0: return Style.MUTED
	for i in range(Analysis.POWER_BANDS.size()):
		if watts / ftp_w < Analysis.POWER_BANDS[i]: return Style.POWER_ZONE_COLORS[i]
	return Style.POWER_ZONE_COLORS[-1]
