extends VBoxContainer
## Target against delivered power for every step of a ridden workout.
const Style := preload("res://ride_analysis_theme.gd")
const Analysis := preload("res://ride_analysis.gd")
const ON_TARGET := Color("16804c")
const TOO_HARD := Color("b35a00")
const COLUMNS := [["", 48], ["ERG_STEP", 250], ["MENU_DURATION", 110], ["FTP_RAMP_HUD_TARGET", 110], ["ERG_DELIVERED", 120], ["ERG_DIFFERENCE", 120], ["PERFORMANCE_HEART_RATE", 120], ["PERFORMANCE_CADENCE", 160]]
const NAMES := {"Warmup":"WORKOUT_EDITOR_WARM_UP", "Recovery":"WORKOUT_EDITOR_RECOVERY", "FreeRide":"WORKOUT_FREE_RIDING", "Cooldown":"ERG_COOLDOWN", "Ramp":"ERG_RAMP"}

static func steps_of(activity: Dictionary) -> Array:
	var steps: Variant = activity.get("workout_steps")
	return steps if steps is Array else []

static func verdict(step: Dictionary) -> int:
	return preload("res://workout_run.gd").verdict(float(step.get("avg_w", -1)), float(step.get("target_w", 0)))

static func hard_steps(steps: Array) -> Array:
	return steps.filter(func(step): return step.get("interval", false))

static func clock(seconds: float) -> String:
	var total := roundi(seconds)
	return "%d:%02d" % [total / 60, total % 60]

func setup(steps: Array, samples: Array, only_intervals: bool = false) -> void:
	for child in get_children(): remove_child(child); child.queue_free()
	add_theme_constant_override("separation", 4)
	var hard := hard_steps(steps)
	var judged: Array = (hard if hard.size() > 1 else steps).filter(func(step): return step.has("target_w") and not step.get("skipped", false))
	var heading := _text("ERG_TARGET_AND_DELIVERED", 22)
	heading.add_theme_font_override("font", Style.strong())
	add_child(heading)
	if not judged.is_empty():
		var reached := judged.filter(func(step): return verdict(step) == 0).size()
		add_child(_text(tr("ERG_STEPS_ON_TARGET" if hard.size() < 2 else "ERG_INTERVALS_ON_TARGET") % [reached, judged.size()], 17, Style.MUTED))
	_row(COLUMNS.map(func(column): return tr(column[0]).to_upper() if not column[0].is_empty() else ""), true)
	add_child(Style.divider())
	for step in (hard if only_intervals and hard.size() > 1 else steps): _step(step, samples)

func _step(step: Dictionary, samples: Array) -> void:
	var length := float(step.end_s) - float(step.start_s)
	var measured: Dictionary = Analysis.segment(samples, float(step.start_s), float(step.end_s)) if length > 0 else {}
	var kind := str(step.kind)
	var name := tr(NAMES[kind]) if NAMES.has(kind) else tr("ERG_INTERVAL") if step.get("interval", false) else tr("ERG_STEADY")
	if step.get("skipped", false): name += " · " + tr("ERG_SKIPPED")
	var result := verdict(step)
	var gap := roundi(float(step.avg_w)) - roundi(float(step.target_w)) if result != 2 else 0
	var cadence := "%.0f rpm" % measured.cadence_rpm if measured.has("cadence_rpm") else "—"
	if step.has("cadence"): cadence += " / %d" % int(step.cadence)
	var row := _row([str(int(step.index) + 1), name, clock(length),
		"%.0f W" % step.target_w if step.has("target_w") else "—",
		"%.0f W" % step.avg_w if step.has("avg_w") else "—",
		("%+d W" % gap if gap != 0 else "0 W") if result != 2 else "—",
		"%.0f bpm" % measured.heart_rate_bpm if measured.has("heart_rate_bpm") else "—", cadence])
	if result != 2: row.get_child(5).add_theme_color_override("font_color", [ON_TARGET, TOO_HARD, Style.HEART][result])

func _row(values: Array, header: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	for i in range(values.size()):
		var cell := _text(values[i], 14 if header else 17, Style.MUTED if header else Style.INK)
		cell.custom_minimum_size = Vector2(COLUMNS[i][1], 0 if header else 26)
		cell.clip_text = true
		if i != 1: cell.add_theme_font_override("font", Style.strong() if header else Style.numbers())
		if i > 1: cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(cell)
	return row

func _text(value: String, size: int, colour: Color = Style.INK) -> Label:
	var node := Label.new()
	node.text = value
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", colour)
	return node
