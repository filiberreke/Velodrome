extends PanelContainer

signal details_requested(id: String)
signal workouts_requested()

const Style := preload("res://ride_analysis_theme.gd")
const Metrics := preload("res://activity_metrics.gd")
const Actions := preload("res://activity_actions.gd")
const MEASURES := [
	["MENU_DURATION", "duration_s", "", Style.INK],
	["RECORDS_PAGE_DISTANCE", "distance_m", "PERFORMANCE_KM", Style.INK],
	["RIDES_AVG_POWER", "avg_power_w", "PERFORMANCE_WATTS", Style.POWER],
	["RIDES_PEAK_POWER", "max_power_w", "PERFORMANCE_WATTS", Style.POWER],
	["RIDES_AVG_HEART_RATE", "avg_heart_rate_bpm", "PERFORMANCE_BPM", Style.HEART],
	["WORKOUT_AVG_CADENCE", "avg_cadence_rpm", "PERFORMANCE_RPM", Style.CADENCE]
]

var outcome: Label
var trainer_status: Label
var metrics: HBoxContainer
var values: Array[Label] = []
var actions_slot: HBoxContainer
var status: Label
var actions: HBoxContainer
var details: Button
var workouts: Button
var activity_id := ""
var interval_scroll: ScrollContainer
var intervals: VBoxContainer

func _ready() -> void:
	theme = Style.create()
	add_theme_stylebox_override("panel", Style.Menu.panel(Style.SURFACE, Style.LINE, 18, 24))
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 20)
	add_child(content)
	var heading := HBoxContainer.new()
	content.add_child(heading)
	var title := Label.new()
	title.text = "WORKOUT_RESULT_SUMMARY"
	title.add_theme_font_override("font", Style.strong())
	title.add_theme_font_size_override("font_size", 32)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(title)
	trainer_status = Label.new()
	trainer_status.add_theme_color_override("font_color", Style.MUTED)
	heading.add_child(trainer_status)
	outcome = Label.new()
	outcome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(outcome)
	metrics = HBoxContainer.new()
	metrics.add_theme_constant_override("separation", 16)
	content.add_child(metrics)
	for measure in MEASURES: _add_metric(measure)
	content.add_child(Style.divider())
	actions_slot = HBoxContainer.new()
	actions_slot.add_theme_constant_override("separation", 12)
	content.add_child(actions_slot)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", Style.MUTED)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	actions_slot.add_child(status)
	details = _button("WORKOUT_VIEW_ACTIVITY_DETAILS", func(): details_requested.emit(activity_id))
	workouts = _button("WORKOUT_BROWSE_ERG", func(): workouts_requested.emit())
	interval_scroll = ScrollContainer.new()
	interval_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(interval_scroll)
	intervals = preload("res://erg_interval_table.gd").new()
	intervals.size_flags_horizontal = SIZE_EXPAND_FILL
	interval_scroll.add_child(intervals)
	hide()

func _add_metric(measure: Array) -> void:
	var tile := PanelContainer.new()
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	tile.add_theme_stylebox_override("panel", Style.Menu.panel(Style.CANVAS, Color.TRANSPARENT, 10, 15))
	metrics.add_child(tile)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	tile.add_child(column)
	var caption := Label.new()
	caption.text = measure[0]
	caption.add_theme_color_override("font_color", Style.MUTED)
	column.add_child(caption)
	var value := Label.new()
	value.add_theme_font_override("font", Style.numbers())
	value.add_theme_font_size_override("font_size", 27)
	value.add_theme_color_override("font_color", measure[3])
	column.add_child(value)
	values.append(value)

func _button(caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(action)
	actions_slot.add_child(button)
	return button

func present(reason: String, activity: Dictionary, saved: bool) -> void:
	clear()
	outcome.text = reason
	var summary := Metrics.summary(activity.get("samples", []))
	for key in ["duration_s", "distance_m"]:
		if activity.has(key): summary[key] = activity[key]
	for i in range(MEASURES.size()): values[i].text = _metric_text(summary, MEASURES[i])
	metrics.visible = not summary.is_empty()
	var steps: Array = activity.get("workout_steps", [])
	interval_scroll.visible = not steps.is_empty()
	if not steps.is_empty():
		intervals.setup(steps, activity.get("samples", []), true)
		# The page has room for this much; more steps scroll, all of them are in the details.
		interval_scroll.custom_minimum_size.y = minf(400.0, intervals.get_combined_minimum_size().y)
	if saved:
		activity_id = str(activity.id)
		actions = Actions.new()
		actions.activity_id = activity_id
		actions.size_flags_horizontal = SIZE_EXPAND_FILL
		actions.add_theme_constant_override("separation", 12)
		actions_slot.add_child(actions)
		actions_slot.move_child(actions, 0)
		actions.upload.text = "TRAINING_MENU_CARD_UPLOAD_TO_STRAVA"
		actions.export.text = "WORKOUT_DOWNLOAD_FIT"
		actions.status.add_theme_color_override("font_color", Style.MUTED)
	else:
		status.text = "WORKOUT_NO_RECORDED_DATA" if activity.is_empty() else "TRAINING_SAVE_FAILED"
	status.visible = not saved
	details.visible = saved
	show()

func clear() -> void:
	hide()
	activity_id = ""
	if actions != null:
		actions_slot.remove_child(actions)
		actions.queue_free()
		actions = null

func update_release(released: bool) -> void:
	var key := "WORKOUT_TRAINER_RELEASED" if released else "WORKOUT_TRAINER_BEING_RELEASED"
	trainer_status.text = tr(key).strip_edges()

func focus_result() -> void:
	if not is_visible_in_tree(): return
	(details if details.visible else workouts).grab_focus()

func _metric_text(summary: Dictionary, measure: Array) -> String:
	var key: String = measure[1]
	if not summary.has(key): return "—"
	var value := float(summary[key])
	if key == "duration_s":
		var seconds := roundi(value)
		return "%d:%02d:%02d" % [seconds / 3600, seconds / 60 % 60, seconds % 60]
	if key == "distance_m": value /= 1000.0
	return tr(measure[2]) % value
