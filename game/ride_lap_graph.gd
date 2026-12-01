extends Control

signal cursor_changed

const Graph := preload("res://ride_graph.gd")
const Style := preload("res://ride_analysis_theme.gd")
const MenuStyle := preload("res://menu_theme.gd")
const Analysis := preload("res://ride_analysis.gd")
const Metrics := preload("res://activity_metrics.gd")
const CONTEXT_SECONDS := 10.0

var samples: Array[Dictionary] = []
var times := PackedFloat64Array()
var lap := Vector2.ZERO
var view := Vector2.ZERO
var enabled := [true, true, true, true]
var traces: Array[Dictionary] = []
var cursor := -1.0
var cursor_sample := -1
var dragging := false

func _ready() -> void:
	custom_minimum_size.y = 307
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_HSIZE
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	resized.connect(queue_redraw)

func setup(readings: Array) -> void:
	times.clear()
	samples.clear()
	for sample in readings:
		var time := Metrics._sample_seconds(sample)
		if time < 0 or (not times.is_empty() and time <= times[-1]): continue
		times.append(time)
		samples.append(sample)

func set_lap(start: float, end: float) -> bool:
	traces.clear()
	cursor = -1.0
	cursor_sample = -1
	dragging = false
	lap = Vector2(start, end)
	view = lap
	queue_redraw()
	if times.is_empty() or end <= start or end < times[0] or start > times[-1]: return false
	view.x = minf(start, maxf(start - CONTEXT_SECONDS, times[0]))
	view.y = maxf(end, minf(end + CONTEXT_SECONDS, times[-1]))
	var first := maxi(0, times.bsearch(view.x) - 1)
	var last := mini(times.size() - 1, times.bsearch(view.y))
	for series in Graph.SERIES:
		traces.append(_trace(series[0], first, last))
	var has_measurements := traces.any(func(trace): return trace.scale > 0.0)
	if has_measurements:
		_move_cursor((start + end) * 0.5)
	return has_measurements

func series_scale(index: int) -> float:
	return traces[index].scale if index < traces.size() else 0.0

func set_series(index: int, state: bool) -> void:
	enabled[index] = state
	queue_redraw()

func cursor_reading(index: int) -> Variant:
	if cursor_sample < 0: return null
	return Analysis.value(samples[cursor_sample], Graph.SERIES[index][0])

func _move_cursor(time: float) -> void:
	cursor = clampf(time, view.x, view.y)
	var nearest := mini(times.bsearch(cursor), times.size() - 1)
	var left := nearest - 1
	if left >= 0 and times[left] >= view.x and (times[nearest] > view.y or cursor - times[left] < times[nearest] - cursor):
		nearest = left
	if times[nearest] < view.x or times[nearest] > view.y or absf(times[nearest] - cursor) > Metrics.POWER_MAX_GAP_S / 2.0:
		nearest = -1
	if cursor_sample != nearest:
		cursor_sample = nearest
		cursor_changed.emit()
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if traces.is_empty() or view.y <= view.x: return
	var plot := _plot()
	if event is InputEventMouseMotion and (dragging or plot.has_point(event.position)):
		_move_cursor(lerpf(view.x, view.y, (event.position.x - plot.position.x) / plot.size.x))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and plot.has_point(event.position):
			dragging = true
			grab_focus()
			_move_cursor(lerpf(view.x, view.y, (event.position.x - plot.position.x) / plot.size.x))
			accept_event()
		elif not event.pressed and dragging:
			dragging = false
			accept_event()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		var forward := event.is_action_pressed("ui_right")
		var step := 1 if forward else -1
		var next := cursor_sample + step if cursor_sample >= 0 else times.bsearch(cursor) + (0 if forward else -1)
		_move_cursor(times[next] if next >= 0 and next < times.size() else (view.y if forward else view.x))
		accept_event()

func _trace(field: String, first: int, last: int) -> Dictionary:
	var points := PackedVector2Array()
	for i in range(first, last + 1):
		var reading: Variant = Analysis.value(samples[i], field)
		points.append(Vector2(times[i], -1.0 if reading == null else float(reading)))
	var limits := [view.x, lap.x, lap.y, view.y]
	var segments: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
	var isolated := PackedVector2Array()
	var maximum := -1.0
	for i in range(points.size()):
		var point := points[i]
		if point.y < 0.0: continue
		var connects_left := i > 0 and point.x > view.x and _connected(points[i - 1], point)
		var connects_right := i + 1 < points.size() and point.x < view.y and _connected(point, points[i + 1])
		if not connects_left and not connects_right and point.x >= view.x and point.x <= view.y:
			isolated.append(point)
			maximum = maxf(maximum, point.y)
		if not connects_right: continue
		var next := points[i + 1]
		for band in range(3):
			var from := maxf(point.x, limits[band])
			var to := minf(next.x, limits[band + 1])
			if to <= from: continue
			var y_from := lerpf(point.y, next.y, inverse_lerp(point.x, next.x, from))
			var y_to := lerpf(point.y, next.y, inverse_lerp(point.x, next.x, to))
			segments[band].append(Vector2(from, y_from))
			segments[band].append(Vector2(to, y_to))
			maximum = maxf(maximum, maxf(y_from, y_to))
	return {"segments": segments, "isolated": isolated, "scale": Graph.axis_ceiling(maximum) if maximum >= 0.0 else 0.0}

static func _connected(a: Vector2, b: Vector2) -> bool:
	return a.y >= 0.0 and b.y >= 0.0 and b.x > a.x and b.x - a.x <= Metrics.POWER_MAX_GAP_S + Metrics.TIME_EPSILON

func _x(time: float, plot: Rect2) -> float:
	return plot.position.x + inverse_lerp(view.x, view.y, time) * plot.size.x

func _pixel(point: Vector2, plot: Rect2, scale: float) -> Vector2:
	return Vector2(_x(point.x, plot), plot.end.y - point.y / scale * plot.size.y)

func _plot() -> Rect2:
	return Rect2(26, 39, maxf(1, size.x - 52), maxf(1, size.y - 78))

func _draw() -> void:
	draw_style_box(MenuStyle.panel(Style.SURFACE, Style.LINE, 0, 10), Rect2(Vector2.ZERO, size))
	if traces.is_empty() or view.y <= view.x: return
	var plot := _plot()
	var start := _x(lap.x, plot)
	var finish := _x(lap.y, plot)
	draw_rect(Rect2(plot.position, Vector2(start - plot.position.x, plot.size.y)), Style.GRID)
	draw_rect(Rect2(Vector2(finish, plot.position.y), Vector2(plot.end.x - finish, plot.size.y)), Style.GRID)
	for i in range(5):
		var fraction := i / 4.0
		var x := lerpf(plot.position.x, plot.end.x, fraction)
		var y := lerpf(plot.position.y, plot.end.y, fraction)
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Style.LINE)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Style.LINE)
		var seconds := maxi(0, roundi(lerpf(view.x, view.y, fraction)))
		var stamp := "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
		draw_string(Style.numbers(), Vector2(x - 26, plot.end.y + 21), stamp, HORIZONTAL_ALIGNMENT_CENTER, 52, 14, Style.MUTED)
	for index in range(traces.size()):
		if not enabled[index] or series_scale(index) <= 0.0: continue
		_draw_trace(traces[index], Graph.SERIES[index][3], plot)
	_draw_cursor(plot)
	_draw_boundary(start, "RIDES_LAP_START", plot)
	_draw_boundary(finish, "RIDES_LAP_END", plot)
	if has_focus(): draw_style_box(MenuStyle.focus_ring(10), Rect2(Vector2.ZERO, size))

func _draw_cursor(plot: Rect2) -> void:
	if cursor < view.x or cursor > view.y: return
	var time := times[cursor_sample] if cursor_sample >= 0 else cursor
	var x := _x(time, plot)
	draw_dashed_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Style.ACCENT, 1.4, 4.0)
	var inside := time >= lap.x and time <= lap.y
	for index in range(Graph.SERIES.size()):
		if not enabled[index] or series_scale(index) <= 0.0: continue
		var reading: Variant = cursor_reading(index)
		if reading == null: continue
		var color: Color = Graph.SERIES[index][3] if inside else Style.MUTED
		var point := _pixel(Vector2(time, reading), plot, series_scale(index))
		draw_circle(point, 4.8, Style.SURFACE, true, -1.0, true)
		draw_circle(point, 3.2, color, true, -1.0, true)

func _draw_trace(trace: Dictionary, color: Color, plot: Rect2) -> void:
	var context_color := Color(Style.MUTED, 0.66)
	for band in range(trace.segments.size()):
		var points := PackedVector2Array()
		for point in trace.segments[band]:
			points.append(_pixel(point, plot, trace.scale))
		if points.size() >= 2:
			draw_multiline(points, color if band == 1 else context_color, 2.4, true)
	for point: Vector2 in trace.isolated:
		var inside := point.x >= lap.x and point.x <= lap.y
		draw_circle(_pixel(point, plot, trace.scale), 3.2, color if inside else context_color, true, -1.0, true)

func _draw_boundary(x: float, key: String, plot: Rect2) -> void:
	draw_line(Vector2(x, plot.position.y - 5), Vector2(x, plot.end.y), Style.INK, 2.7, true)
	var left := clampf(x - 49, 5, size.x - 103)
	draw_string(Style.strong(), Vector2(left, 26), tr(key), HORIZONTAL_ALIGNMENT_CENTER, 98, 16, Style.INK)
