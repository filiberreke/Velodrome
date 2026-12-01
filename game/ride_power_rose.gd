extends Control

const Metrics := preload("res://activity_metrics.gd")
const Analysis := preload("res://ride_analysis.gd")
const Style := preload("res://ride_analysis_theme.gd")
const MenuStyle := preload("res://menu_theme.gd")
const REFERENCE := 100.0
var percentages: Array[float] = []
var watts_by_duration := {}

func _ready() -> void:
	custom_minimum_size.y = 255
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func set_comparison(watts: Dictionary, previous_best: Dictionary) -> bool:
	watts_by_duration = watts
	percentages.clear()
	for seconds in Metrics.POWER_WINDOWS:
		var key := str(seconds)
		percentages.append(Analysis.power_comparison_percent(watts.get(key), previous_best.get(key)))
	queue_redraw()
	return percentages.max() >= 0.0

func _scale_limit() -> float:
	return maxf(120.0, ceilf(percentages.max() / 20.0) * 20.0)

func _draw() -> void:
	draw_style_box(MenuStyle.panel(Style.SURFACE, Style.LINE, 0, 10), Rect2(Vector2.ZERO, size))
	if percentages.is_empty(): return
	var center := size * 0.5
	var radius := minf((size.y - 96.0) * 0.5, (size.x - 146.0) * 0.5)
	if radius <= 0.0: return
	var scale := radius / _scale_limit()
	var axes := PackedVector2Array()
	var points := PackedVector2Array()
	for i in range(percentages.size()):
		var axis := Vector2.from_angle(TAU * i / percentages.size() - PI * 0.5)
		axes.append(axis)
		points.append(center + axis * maxf(0.0, percentages[i]) * scale)
	for i in range(points.size()):
		var next := (i + 1) % points.size()
		if percentages[i] > 0.0 and percentages[next] > 0.0:
			draw_colored_polygon(PackedVector2Array([center, points[i], points[next]]), Color(Style.POWER, 0.14))
	for ring in [25.0, 50.0, 75.0]:
		draw_arc(center, ring * scale, 0.0, TAU, 48, Style.GRID, 1.0, true)
	for axis in axes:
		draw_line(center, center + axis * radius, Style.LINE, 1.0, true)
	var dash := TAU / 24.0
	for i in range(24):
		draw_arc(center, REFERENCE * scale, i * dash, (i + 0.65) * dash, 4, Style.ACCENT, 1.25, true)
	for i in range(points.size()):
		var next := (i + 1) % points.size()
		if percentages[i] >= 0.0 and percentages[next] >= 0.0:
			draw_line(points[i], points[next], Style.POWER, 2.3, true)
	for i in range(points.size()):
		if percentages[i] >= 0.0:
			draw_circle(points[i], 5.0, Style.SURFACE, true, -1.0, true)
			draw_circle(points[i], 3.8, Style.power_comparison_color(percentages[i]), true, -1.0, true)
		_draw_spoke_label(center, radius, axes[i], Metrics.POWER_WINDOWS[i])

func _draw_spoke_label(center: Vector2, radius: float, axis: Vector2, seconds: int) -> void:
	var anchor := center + axis * (radius + 26.0)
	anchor.x += axis.x * 30.0
	var duration := tr("RIDES_SECONDS") % seconds if seconds < 60 else tr("RIDES_MINUTES") % (seconds / 60.0)
	draw_string(Style.strong(), anchor + Vector2(-40, -3), duration, HORIZONTAL_ALIGNMENT_CENTER, 80, 16, Style.INK)
	draw_string(Style.numbers(), anchor + Vector2(-40, 15), _spoke_reading(seconds), HORIZONTAL_ALIGNMENT_CENTER, 80, 16, Style.MUTED)

func _spoke_reading(seconds: int) -> String:
	var watts: Variant = watts_by_duration.get(str(seconds))
	return tr("PERFORMANCE_WATTS") % float(watts) if Analysis.number(watts) else "—"
