extends Control

signal selection_changed(start: float, end: float)

const Style := preload("res://ride_analysis_theme.gd")
const MenuStyle := preload("res://menu_theme.gd")
const Analysis := preload("res://ride_analysis.gd")
const Metrics := preload("res://activity_metrics.gd")
const SERIES := [
	["power_w", "PERFORMANCE_POWER", "W", Style.POWER],
	["heart_rate_bpm", "PERFORMANCE_HEART_RATE", "bpm", Style.HEART],
	["game_speed_kmh", "PERFORMANCE_SPEED", "COMMON_SPEED_UNIT", Style.SPEED],
	["cadence_rpm", "PERFORMANCE_CADENCE", "rpm", Style.CADENCE],
]
const LANE := 86.0
const LANE_TOP := 12.0
const LANE_BOTTOM := 72.0
const LABEL_RAIL := 166.0
const SCALE_RAIL := 64.0

var samples: Array = []
var enabled := [true, true, true, true]
var axis := PackedFloat64Array()
var distance_available := false
var distance_mode := false
var smoothing := 0.0
var view := Vector2(0, 1)
var cursor := -1.0
var anchor := -1.0
var selected := Vector2(-1, -1)
var dragging := false
var traces := {}
var smoothed_values := {}
var dirty := true

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	resized.connect(_invalidate)
	mouse_exited.connect(func():
		if not dragging:
			cursor = -1.0
			queue_redraw())
	_update_height()

func setup(values: Array) -> void:
	samples = values
	smoothed_values.clear()
	distance_available = samples.size() >= 2
	var previous := -1.0
	for sample in samples:
		var distance: Variant = sample.get("distance_m")
		if not Analysis.number(distance) or float(distance) < previous:
			distance_available = false
			break
		previous = float(distance)
	distance_available = distance_available and previous > float(samples[0].distance_m)
	set_axis(false)

func set_axis(use_distance: bool) -> void:
	distance_mode = use_distance and distance_available
	axis.clear()
	for sample in samples:
		axis.append(float(sample.distance_m) if distance_mode else Metrics._sample_seconds(sample))
	if not axis.is_empty():
		var origin := axis[0]
		for i in range(axis.size()): axis[i] -= origin
	reset_view()

func set_series(index: int, state: bool) -> void:
	enabled[index] = state
	_update_height()
	_invalidate()

func set_smoothing(seconds: float) -> void:
	smoothing = seconds
	smoothed_values.clear()
	_invalidate()

func _update_height() -> void:
	custom_minimum_size.y = maxf(76, enabled.count(true) * LANE + 27)

func _invalidate() -> void:
	dirty = true
	queue_redraw()

func reset_view() -> void:
	view = Vector2(0, maxf(1, axis[-1])) if not axis.is_empty() else Vector2(0, 1)
	cursor = -1.0
	anchor = -1.0
	selected = Vector2(-1, -1)
	selection_changed.emit(-1, -1)
	_invalidate()

func zoom(factor: float, around: float = -1.0) -> void:
	if axis.is_empty() or axis[-1] <= 0.0: return
	var span := view.y - view.x
	var target := clampf(span * factor, minf(axis[-1], 2.0), axis[-1])
	var center := (view.x + view.y) * 0.5 if around < 0.0 else around
	var start := clampf(center - target * clampf((center - view.x) / span, 0.0, 1.0), 0.0, axis[-1] - target)
	view = Vector2(start, start + target)
	_invalidate()

func zoom_selection() -> void:
	if selected.x < selected.y:
		view = selected
		_invalidate()

func select_time_range(start: float, end: float) -> void:
	set_axis(false)
	if axis.size() < 2: return
	var origin := Metrics._sample_seconds(samples[0])
	_select(clampf(start - origin, 0, axis[-1]), clampf(end - origin, 0, axis[-1]))
	zoom_selection()

func _plot_width() -> float:
	return maxf(1.0, size.x - LABEL_RAIL - SCALE_RAIL)

func _x(value: float) -> float:
	return LABEL_RAIL + (value - view.x) / (view.y - view.x) * _plot_width()

func _at(x: float) -> float:
	return lerpf(view.x, view.y, clampf((x - LABEL_RAIL) / _plot_width(), 0.0, 1.0))

func _index(value: float) -> int:
	var right := mini(axis.size() - 1, axis.bsearch(value))
	var left := maxi(0, right - 1)
	return left if value - axis[left] < axis[right] - value else right

func _select(from: float, to: float, finished: bool = true) -> void:
	selected = Vector2(minf(from, to), maxf(from, to))
	if finished:
		selection_changed.emit(Metrics._sample_seconds(samples[_index(selected.x)]), Metrics._sample_seconds(samples[_index(selected.y)]))
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if axis.size() < 2: return
	if event is InputEventMouseMotion:
		cursor = _at(event.position.x)
		if dragging: _select(anchor, cursor, false)
		queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		cursor = _at(event.position.x)
		if event.pressed:
			grab_focus()
			anchor = cursor
			dragging = true
		else:
			if dragging: _select(anchor, cursor)
			dragging = false
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.ctrl_pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom(0.65 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.55, _at(event.position.x))
		accept_event()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right") or (event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT]):
		var before := view.x if cursor < view.x else cursor
		var step := (view.y - view.x) / 40.0
		var left: bool = event.is_action_pressed("ui_left") or (event is InputEventKey and event.keycode == KEY_LEFT)
		cursor = clampf(before + step * (-1 if left else 1), view.x, view.y)
		if event is InputEventKey and event.shift_pressed:
			if anchor < 0: anchor = before
			_select(anchor, cursor)
		queue_redraw()
		accept_event()
	elif event.is_action_pressed("ui_accept"):
		var before := maxf(cursor, view.x)
		if anchor < 0.0: anchor = before
		else:
			_select(anchor, before)
			anchor = -1.0
		accept_event()

func _readings(field: String) -> Array:
	if smoothed_values.has(field): return smoothed_values[field]
	var values := []
	var left := 0
	var energy := 0.0
	for i in range(samples.size()):
		var current: Variant = Analysis.value(samples[i], field)
		var time := Metrics._sample_seconds(samples[i])
		var previous: Variant = Analysis.value(samples[i - 1], field) if i > 0 else null
		var dt := time - Metrics._sample_seconds(samples[i - 1]) if i > 0 else 0.0
		if smoothing <= 0.0 or current == null or previous == null or dt <= 0.0 or dt > 2.0:
			left = i
			energy = 0.0
			values.append(current)
			continue
		energy += float(previous) * dt
		var start := time - smoothing
		while left < i - 1 and Metrics._sample_seconds(samples[left + 1]) <= start:
			energy -= float(Analysis.value(samples[left], field)) * (Metrics._sample_seconds(samples[left + 1]) - Metrics._sample_seconds(samples[left]))
			left += 1
		var left_time := Metrics._sample_seconds(samples[left])
		var partial := maxf(0.0, start - left_time)
		values.append(maxf(0, (energy - float(Analysis.value(samples[left], field)) * partial) / (time - left_time - partial)))
	smoothed_values[field] = values
	return values

func _build() -> void:
	traces.clear()
	dirty = false
	if axis.is_empty(): return
	var first := maxi(0, axis.bsearch(view.x) - 1)
	var last := mini(axis.size(), axis.bsearch(view.y) + 1)
	for index in range(SERIES.size()):
		if not enabled[index]: continue
		var values := _readings(SERIES[index][0])
		var maximum := 0.0
		for i in range(first, last):
			if values[i] != null: maximum = maxf(maximum, float(values[i]))
		var paths := []
		var points := PackedVector2Array()
		var ceiling := _axis_ceiling(maximum)
		var min_step := maxi(1, ceili(float(last - first) / maxf(1, size.x * 2.0)))
		for i in range(first, last):
			if values[i] == null or (i > first and Metrics._sample_seconds(samples[i]) - Metrics._sample_seconds(samples[i - 1]) > 2.0):
				if not points.is_empty(): paths.append(points)
				points = PackedVector2Array()
			if values[i] != null and (i % min_step == 0 or points.is_empty() or i == last - 1):
				points.append(Vector2(clampf(_x(axis[i]), LABEL_RAIL, LABEL_RAIL + _plot_width()), lerpf(LANE_BOTTOM, LANE_TOP, float(values[i]) / ceiling)))
		if not points.is_empty(): paths.append(points)
		traces[index] = {"paths":paths, "scale":ceiling, "values":values}

static func _axis_ceiling(maximum: float) -> float:
	if maximum <= 0.0: return 2.0
	var half := maximum / 2.0
	var magnitude := pow(10.0, floorf(log(half) / log(10.0)))
	for multiple in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if half <= magnitude * multiple:
			return 2.0 * magnitude * multiple
	return maximum

func _draw() -> void:
	draw_style_box(MenuStyle.panel(Style.SURFACE, Style.LINE, 0, 10), Rect2(Vector2.ZERO, size))
	if dirty: _build()
	if traces.is_empty():
		draw_string(Style.sans(), Vector2(18, 33), "—", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Style.MUTED)
		return
	var font := Style.sans()
	var digits := Style.numbers()
	var plot_right := LABEL_RAIL + _plot_width()
	var y := 0.0
	var inspecting := cursor >= view.x and cursor <= view.y
	var cursor_index := _index(cursor) if inspecting else -1
	for index in traces:
		var series: Array = SERIES[index]
		var trace: Dictionary = traces[index]
		var unit := tr(series[2])
		var reading: Variant = trace.values[cursor_index] if inspecting else null
		var caption := ("—" if reading == null else "%.0f %s" % [reading, unit]) if inspecting else unit
		draw_line(Vector2(17, y + 23), Vector2(29, y + 23), series[3], 3, true)
		draw_string(Style.strong(), Vector2(37, y + 28), tr(series[1]), HORIZONTAL_ALIGNMENT_LEFT, LABEL_RAIL - 46, 15, Style.INK)
		draw_string(digits, Vector2(17, y + 57), caption, HORIZONTAL_ALIGNMENT_LEFT, LABEL_RAIL - 31, 18, series[3])
		for i in range(5):
			var x := lerpf(LABEL_RAIL, plot_right, i / 4.0)
			draw_line(Vector2(x, y + LANE_TOP), Vector2(x, y + LANE_BOTTOM), Style.GRID)
		for i in range(3):
			var fraction := i / 2.0
			var tick_y := y + lerpf(LANE_BOTTOM, LANE_TOP, fraction)
			draw_line(Vector2(LABEL_RAIL, tick_y), Vector2(plot_right, tick_y), Style.LINE if i == 0 else Style.GRID)
			var tick := String.num(float(trace.scale) * fraction, 2).trim_suffix(".0")
			draw_string(digits, Vector2(plot_right + 7, tick_y + 4), tick, HORIZONTAL_ALIGNMENT_RIGHT, SCALE_RAIL - 20, 12, Style.MUTED)
		if selected.y > selected.x:
			var start := _x(clampf(selected.x, view.x, view.y))
			var end := _x(clampf(selected.y, view.x, view.y))
			draw_rect(Rect2(start, y + LANE_TOP, end - start, LANE_BOTTOM - LANE_TOP), Style.SELECTED)
		draw_set_transform(Vector2(0, y))
		for points in trace.paths:
			if points.size() > 1: draw_polyline(points, series[3], 2.3, true)
			else: draw_circle(points[0], 2.5, series[3], true, -1.0, true)
		draw_set_transform(Vector2.ZERO)
		if inspecting:
			var cursor_x := _x(cursor)
			draw_dashed_line(Vector2(cursor_x, y + LANE_TOP), Vector2(cursor_x, y + LANE_BOTTOM), Style.MUTED, 1.0, 3.0)
			if reading != null and axis[cursor_index] >= view.x and axis[cursor_index] <= view.y:
				var point := Vector2(_x(axis[cursor_index]), y + lerpf(LANE_BOTTOM, LANE_TOP, float(reading) / float(trace.scale)))
				draw_circle(point, 4.2, series[3], true, -1.0, true)
				draw_circle(point, 2, Style.SURFACE, true, -1.0, true)
		y += LANE
	for i in range(5):
		var tick := lerpf(view.x, view.y, i / 4.0)
		var seconds := int(tick)
		var label := tr("PERFORMANCE_KM") % (tick / 1000.0) if distance_mode else "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
		draw_string(digits, Vector2(_x(tick) - 44, y + 8), label, HORIZONTAL_ALIGNMENT_CENTER, 88, 13, Style.MUTED)
	draw_string(font, Vector2(17, y + 8), tr("RECORDS_PAGE_DISTANCE" if distance_mode else "RIDES_TIME"), HORIZONTAL_ALIGNMENT_LEFT, LABEL_RAIL - 30, 13, Style.MUTED)
	if has_focus(): draw_style_box(MenuStyle.focus_ring(10), Rect2(Vector2.ZERO, size))
