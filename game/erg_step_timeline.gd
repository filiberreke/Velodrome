extends ScrollContainer
## Scrollable workout plan. Only visible rows are painted.
const Menu := preload("res://menu_theme.gd")
const Intensity := preload("res://workout_intensity.gd")
const TOO_HARD := Color("b35a00")
const TOO_EASY := Color("b82e58")
const ROW := 64.0
const EXTRA := 92.0
const TRANSITION := 0.42
var canvas := Control.new()
var run
var active := -1
var previous := -1
var fraction := 1.0
var scroll_origin := 0.0
var follow_transition := false
var remaining := 0
var watts := 0

func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	canvas.draw.connect(_paint)
	get_v_scroll_bar().value_changed.connect(func(_value: float): canvas.queue_redraw())
	get_v_scroll_bar().gui_input.connect(_manual_input)
	scroll_started.connect(func(): follow_transition = false)
	resized.connect(canvas.queue_redraw)
	resized.connect(_recentre.call_deferred) # A message below the list makes it shorter.
	set_process(false)

func _manual_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed or event is InputEventScreenTouch:
		follow_transition = false

func _gui_input(event: InputEvent) -> void:
	_manual_input(event)

func prepare(session) -> void:
	run = session
	active = -1
	previous = -1
	fraction = 1.0
	set_process(false)
	canvas.custom_minimum_size.y = ROW * run.blocks.size() + EXTRA
	scroll_vertical = 0

func update_step(index: int, target: int, seconds: float) -> void:
	watts = target
	remaining = ceili(seconds)
	if active != index:
		previous = active
		active = index
		fraction = 1.0 if previous < 0 else 0.0
		scroll_origin = scroll_vertical
		follow_transition = true
		if previous < 0: scroll_vertical = roundi(_follow_offset())
		else: set_process(true)
	canvas.queue_redraw()

func _follow_offset() -> float:
	var middle := (active + 0.5) * ROW + EXTRA * 0.5
	return clampf(middle - size.y * 0.5, 0.0, maxf(0.0, canvas.size.y - size.y))

func _recentre() -> void:
	if active >= 0 and follow_transition and fraction >= 1.0: scroll_vertical = roundi(_follow_offset())

func _process(delta: float) -> void:
	fraction = minf(1.0, fraction + delta / TRANSITION)
	var motion := smoothstep(0.0, 1.0, fraction)
	if follow_transition:
		scroll_vertical = roundi(lerpf(scroll_origin, _follow_offset(), motion))
	canvas.queue_redraw()
	if fraction >= 1.0: set_process(false)

func _clock(seconds: float) -> String:
	var total := ceili(seconds)
	return "%d:%02d" % [total / 60, total % 60]

func _weight(index: int) -> float:
	var motion := smoothstep(0.0, 1.0, fraction)
	if index == active: return motion
	if index == previous: return 1.0 - motion
	return 0.0

func _paint() -> void:
	if run == null or active < 0: return
	var first := maxi(0, floori((scroll_vertical - EXTRA) / ROW) - 1)
	var end := mini(run.blocks.size(), ceili((scroll_vertical + size.y) / ROW) + 1)
	var content_height: float = ROW * run.blocks.size() + EXTRA
	var y := ROW * first + maxf(0.0, (size.y - content_height) * 0.5)
	if active < first: y += EXTRA * _weight(active)
	if previous >= 0 and previous < first: y += EXTRA * _weight(previous)
	for i in range(first, end):
		var weight := _weight(i)
		var height := ROW + EXTRA * weight
		var radius := 16.0 + 46.0 * weight
		var center := Vector2(70, y + height * 0.5)
		if i > 0: canvas.draw_line(Vector2(70, y), center - Vector2(0, radius), Menu.LOGO_BLUE, 2)
		if i + 1 < run.blocks.size(): canvas.draw_line(center + Vector2(0, radius), Vector2(70, y + height), Menu.LOGO_BLUE, 2)
		_draw_step(i, center, radius, weight)
		y += height

func _draw_step(i: int, center: Vector2, radius: float, weight: float) -> void:
	var block: Dictionary = run.blocks[i]
	var free: bool = block.kind == "FreeRide"
	var scale: float = run.intensity
	var low := float(block.get("power_low", 0))
	var high := float(block.get("power_high", low)) if block.kind in ["Ramp","Warmup","Cooldown"] else low
	var start_color := Intensity.FREE if free else Intensity.zone_color(low * scale)
	var end_color := Intensity.FREE if free else Intensity.zone_color(high * scale)
	var duration := float(block.duration)
	var caption := tr("ERG_DIAL_FREE") if free else "%d W" % run.watts(low)
	if low != high:
		caption = "%d %s %d W" % [run.watts(low), "↗" if high > low else "↘", run.watts(high)]
	elif i < active and not free and run.average_target(i) >= 0:
		caption = "%d W" % roundi(run.average_target(i)) # As ridden, not as adjusted since.
	var cadence := "%d rpm" % int(block.cadence) if block.has("cadence") else ""
	var font := get_theme_default_font()
	var right := canvas.size.x - 6
	canvas.draw_string(font, Vector2(right - 58, center.y + 7), _clock(duration), HORIZONTAL_ALIGNMENT_RIGHT, 58, 18, Menu.NAVY)
	if i == active and weight > 0.5:
		var progress := clampf(1.0 - float(remaining) / duration, 0, 1)
		canvas.draw_arc(center, radius, 0, TAU, 80, Color("869dad"), 7, true)
		if progress > 0: canvas.draw_arc(center, radius, -PI/2, -PI/2 + TAU * progress, 80, Intensity.FREE if free else Intensity.zone_color(float(watts)/run.ftp_w), 7, true)
		canvas.draw_string(Menu.display(), center + Vector2(-radius, 0), tr("ERG_DIAL_FREE") if free else "%d W" % watts, HORIZONTAL_ALIGNMENT_CENTER, radius*2, 24, Menu.NAVY)
		canvas.draw_string(font, center + Vector2(-radius, 22), _clock(remaining), HORIZONTAL_ALIGNMENT_CENTER, radius*2, 17, Menu.NAVY)
		if low != high: canvas.draw_string(font, Vector2(140, center.y + 6), caption, HORIZONTAL_ALIGNMENT_LEFT, right-200, 15, Menu.NAVY)
		if not cadence.is_empty(): canvas.draw_string(font, Vector2(right - 102, center.y + 27), cadence, HORIZONTAL_ALIGNMENT_RIGHT, 102, 15, Menu.NAVY)
		return
	var completed := i < active
	var passed: bool = completed and run.step_passed(i)
	if completed:
		var average: float = run.average_watts(i)
		var actual := tr("ERG_SKIPPED") if run.skipped.has(i) else "Ø %d W" % roundi(average) if average >= 0 else "Ø — W"
		canvas.draw_string(font, Vector2(right - 102, center.y + 25), actual, HORIZONTAL_ALIGNMENT_RIGHT, 102, 15, {1:TOO_HARD, -1:TOO_EASY}.get(run.step_verdict(i), Menu.NAVY))
	elif not cadence.is_empty():
		canvas.draw_string(font, Vector2(right - 102, center.y + 25), cadence, HORIZONTAL_ALIGNMENT_RIGHT, 102, 15, Menu.NAVY)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for j in range(64):
		var direction := Vector2.from_angle(j * TAU / 64)
		var color := start_color.lerp(end_color, (direction.x + 1) * 0.5)
		points.append(center + direction * radius)
		colors.append(Color(color, 0.45) if passed else Color(0.45,0.48,0.50,0.58))
	if completed: canvas.draw_polygon(points, colors)
	for j in range(points.size()):
		var color := start_color.lerp(end_color, (points[j].x-center.x+radius)/(2*radius))
		canvas.draw_line(points[j], points[(j+1)%64], color, 3.5, true)
	canvas.draw_string(Menu.display(), Vector2(center.x+radius+12, center.y+7), caption, HORIZONTAL_ALIGNMENT_LEFT, maxf(1,right-70-center.x-radius), 20, Menu.NAVY)
