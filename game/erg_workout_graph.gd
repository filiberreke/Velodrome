extends Control
## Live workout plan with measured traces in the activity analysis palette.

const Style := preload("res://ride_analysis_theme.gd")
const TARGET := Color("637b93")
const SERIES := [
	["w", Style.POWER, "PERFORMANCE_POWER", "W"],
	["hr", Style.HEART, "PERFORMANCE_HEART_RATE", "bpm"],
	["rpm", Style.CADENCE, "PERFORMANCE_CADENCE", "rpm"]
]
const MAX_GAP := 10.0
const BASE_MAXIMA: Array[float] = [100.0, 0.0, 0.0]

var samples: Array[Dictionary] = []
var workout_duration := 1.0
var elapsed := 0.0
var targets: Array[Vector4] = []
var maxima: Array[float] = BASE_MAXIMA.duplicate()
var sample_count := 0
var clock_tick := -1
var zone_ftp := 200.0

func _ready() -> void:
	custom_minimum_size.y = 182
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func prepare(blocks: Array, ftp: int, duration: float) -> void:
	targets.clear()
	maxima.assign(BASE_MAXIMA)
	sample_count = 0
	clock_tick = -1
	elapsed = 0.0
	samples = []
	workout_duration = maxf(1.0, duration)
	zone_ftp = maxf(1.0, ftp)
	var start := 0.0
	for block in blocks:
		var end := start + float(block.duration)
		if block.kind != "FreeRide":
			var low := float(block.power_low) * ftp
			var high := float(block.power_high) * ftp if block.kind in ["Warmup", "Cooldown", "Ramp"] else low
			targets.append(Vector4(start, end, low, high))
			maxima[0] = maxf(maxima[0], maxf(low, high))
		start = end
	queue_redraw()

## The rider changed the intensity: what is ridden stays, the rest of the plan moves.
func rescale(blocks: Array, ftp: float, from: float) -> void:
	var plan: Array[Vector4] = []
	for target in targets:
		if target.x >= from: continue
		var end := minf(target.y, from)
		plan.append(Vector4(target.x, end, target.z, lerpf(target.z, target.w, (end - target.x) / (target.y - target.x))))
	var start := 0.0
	for block in blocks:
		var end := start + float(block.duration)
		if block.kind != "FreeRide" and end > from:
			var low := float(block.power_low) * ftp
			var high := float(block.power_high) * ftp if block.kind in ["Warmup", "Cooldown", "Ramp"] else low
			var begin := maxf(start, from)
			plan.append(Vector4(begin, end, lerpf(low, high, (begin - start) / float(block.duration)), high))
			maxima[0] = maxf(maxima[0], maxf(low, high))
		start = end
	targets = plan
	queue_redraw()

func update_live(points: Array[Dictionary], seconds: float) -> void:
	var tick := floori(seconds * 4.0)
	if clock_tick == tick and sample_count == points.size(): return
	for i in range(sample_count, points.size()):
		for channel in range(SERIES.size()):
			maxima[channel] = maxf(maxima[channel], _value(points[i], channel))
	samples = points
	elapsed = seconds
	sample_count = points.size()
	clock_tick = tick
	queue_redraw()

func _value(sample: Dictionary, channel: int) -> float:
	var value := float(sample.get(SERIES[channel][0], -1.0))
	return -1.0 if channel == 1 and value == 0.0 else value

func _draw() -> void:
	if size.x < 140 or size.y < 130: return
	var plot := Rect2(52, 48, size.x - 78, size.y - 78)
	var scales: Array[float] = [
		ceilf(maxima[0] * 1.05 / 100.0) * 100.0,
		maxf(210.0, ceilf(maxima[1] / 10.0) * 10.0),
		maxf(140.0, ceilf(maxima[2] / 10.0) * 10.0)
	]
	var progress := _x(plot, elapsed)
	draw_rect(Rect2(Vector2(progress, plot.position.y), Vector2(plot.end.x - progress, plot.size.y)), Style.CANVAS)
	_draw_series(plot, 0, scales[0], true)
	_draw_axes(plot, scales[0])
	for target in targets: _draw_target(plot, target, scales[0])
	for channel in [2, 1, 0]: _draw_series(plot, channel, scales[channel])
	draw_line(Vector2(progress, plot.position.y), Vector2(progress, plot.end.y), Style.ACCENT, 1.0, true)
	draw_circle(Vector2(progress, plot.position.y), 3.0, Style.ACCENT, true, -1.0, true)
	_draw_header(scales)

func _draw_axes(plot: Rect2, watts: float) -> void:
	var font := Style.numbers()
	for i in range(5):
		var y := lerpf(plot.end.y, plot.position.y, i / 4.0)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Style.GRID, 1.0)
		draw_string(font, Vector2(0, y + 5), "%d" % roundi(watts * i / 4.0), HORIZONTAL_ALIGNMENT_RIGHT, 40, 14, Style.MUTED)
	for i in range(7):
		var seconds := roundi(workout_duration * i / 6.0)
		var tick := "%d:%02d" % [seconds / 60, seconds % 60]
		var x := lerpf(plot.position.x, plot.end.x, i / 6.0)
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Style.GRID, 1.0)
		draw_string(font, Vector2(x - 40, plot.end.y + 23), tick, HORIZONTAL_ALIGNMENT_CENTER, 80, 14, Style.MUTED)

func _draw_header(scales: Array[float]) -> void:
	draw_string(Style.strong(), Vector2(0, 23), tr("WORKOUT_LIVE_PROFILE"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Style.INK)
	var x := size.x
	for channel in [2, 1, 0]:
		var series: Array = SERIES[channel]
		var unit: String = series[3]
		var scale := " · 0–%.0f %s" % [scales[channel], unit] if channel != 0 else " · " + unit
		x = _legend_item(x, tr(series[2]) + scale, series[1], false)
	_legend_item(x, tr("WORKOUT_PLANNED_POWER"), TARGET, true)

func _legend_item(right: float, caption: String, color: Color, dashed: bool) -> float:
	var font := Style.sans()
	var x := right - font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var start := Vector2(x - 24, 17)
	var end := Vector2(x - 7, 17)
	if dashed: draw_dashed_line(start, end, color, 2.0, 4.0, false, true)
	else: draw_line(start, end, color, 2.0, true)
	draw_string(font, Vector2(x, 23), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Style.INK)
	return x - 46

func _draw_target(plot: Rect2, target: Vector4, scale: float) -> void:
	var a := _point(plot, target.x, target.z, scale)
	var b := _point(plot, target.y, target.w, scale)
	draw_colored_polygon(PackedVector2Array([a, b, Vector2(b.x, plot.end.y), Vector2(a.x, plot.end.y)]), Color(TARGET, 0.12))
	draw_dashed_line(a, b, TARGET, 2.0, 5.0, false, true)

func _draw_series(plot: Rect2, channel: int, scale: float, fill: bool = false) -> void:
	var color: Color = SERIES[channel][1]
	var points := PackedVector2Array()
	var last_time := -INF
	var stride := maxi(1, ceili(samples.size() / plot.size.x))
	for i in range(samples.size()):
		var sample := samples[i]
		var seconds := float(sample.t)
		var value := _value(sample, channel)
		if value < 0.0 or seconds - last_time > MAX_GAP:
			_draw_run(points, color, channel, plot, scale, fill)
			points.clear()
		if value >= 0.0 and (i % stride == 0 or points.is_empty() or i == samples.size() - 1):
			points.append(_point(plot, seconds, value, scale))
		last_time = seconds
	_draw_run(points, color, channel, plot, scale, fill)

func _draw_run(points: PackedVector2Array, color: Color, channel: int, plot: Rect2, scale: float, fill: bool) -> void:
	if fill:
		for i in range(1, points.size()):
			var a := points[i-1]
			var b := points[i]
			if a.x >= b.x or minf(a.y, b.y) >= plot.end.y: continue
			var ca := _fill_color(a, plot, scale)
			var cb := _fill_color(b, plot, scale)
			draw_primitive(PackedVector2Array([a, b, Vector2(b.x, plot.end.y), Vector2(a.x, plot.end.y)]), PackedColorArray([ca, cb, cb, ca]), PackedVector2Array())
		return
	if points.size() > 1: draw_polyline(points, color, 3.0 if channel == 0 else 2.0, true)
	elif points.size() == 1: draw_circle(points[0], 2.0, color, true, -1.0, true)

func _fill_color(point: Vector2, plot: Rect2, scale: float) -> Color:
	var watts := roundi((plot.end.y - point.y) * scale / plot.size.y)
	return Color(preload("res://workout_intensity.gd").zone_color(watts / zone_ftp), 0.38)

func _x(plot: Rect2, seconds: float) -> float:
	return lerpf(plot.position.x, plot.end.x, clampf(seconds / workout_duration, 0.0, 1.0))

func _point(plot: Rect2, seconds: float, value: float, scale: float) -> Vector2:
	return Vector2(_x(plot, seconds), lerpf(plot.end.y, plot.position.y, clampf(value / scale, 0.0, 1.0)))
