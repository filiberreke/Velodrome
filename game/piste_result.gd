extends "res://erg_workout_summary.gd"
## The same result as after an ERG workout, for a derny or free training.
const Report := preload("res://piste_report.gd")
const Catalog := preload("res://performance_catalog.gd")
var record: Label
var highlights: HFlowContainer
var body: HBoxContainer
var table: VBoxContainer
var graph: Control

func _ready() -> void:
	super._ready()
	workouts.hide()
	trainer_status.hide()
	var content := outcome.get_parent()
	content.add_theme_constant_override("separation", 14)
	record = Label.new()
	record.add_theme_font_override("font", Style.strong())
	record.add_theme_font_size_override("font_size", 22)
	record.add_theme_color_override("font_color", Color("16804c"))
	content.add_child(record)
	content.move_child(record, outcome.get_index()+1)
	highlights = HFlowContainer.new()
	highlights.add_theme_constant_override("h_separation", 40)
	content.add_child(highlights)
	content.move_child(highlights, metrics.get_index()+1)
	body = HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	content.add_child(body)
	interval_scroll.reparent(body)
	interval_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	intervals.queue_free()
	table = preload("res://piste_report_table.gd").new()
	interval_scroll.add_child(table)
	graph = preload("res://training_graph.gd").new()
	graph.size_flags_horizontal = SIZE_EXPAND_FILL
	graph.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(graph)

func present(reason: String, activity: Dictionary, saved: bool) -> void:
	super.present(reason, activity, saved)
	var samples: Array = activity.get("samples", [])
	var laps: Array = Report.Analysis.laps(activity, samples)
	var stats := Report.lap_stats(laps)
	var steps: Array = Report.steps(activity, samples) if activity.get("kind") == "derny" else []
	for child in highlights.get_children():
		highlights.remove_child(child)
		child.queue_free()
	for item in figures(activity, samples, laps): _highlight(item[0], item[1])
	if activity.get("kind") == "derny": table.show_steps(steps)
	else: table.show_laps(laps, stats)
	interval_scroll.visible = not steps.is_empty() or not laps.is_empty()
	interval_scroll.custom_minimum_size = Vector2(table.get_combined_minimum_size().x+16, 0)
	graph.set_marks((steps.map(func(step): return step.start_s) if activity.get("kind") == "derny" else laps.filter(func(lap): return lap.has("end_s")).map(func(lap): return lap.end_s)))
	graph.show_ride(activity)
	var best := {}
	if saved:
		var store = get_node("/root/ActivityUploads").store
		best = Report.new_record(store.load_activity(activity_id), store.all())
	record.visible = not best.is_empty()
	if not best.is_empty():
		record.text = tr("PISTE_NEW_RECORD") % [tr(Catalog.METRICS[best.metric]), Catalog.record_value(best.metric, best.value)]
		if best.has("previous"): record.text += "  ·  " + tr("PISTE_PREVIOUS_RECORD") % Catalog.record_value(best.metric, best.previous)
	if not saved: status.text = "TRAINING_PC_TEST_RIDE_SIMULATED_ACTIVITY" if activity.get("demo", false) else "TRAINING_SAVE_FAILED"

func focus_target() -> Control: return details if details.visible else null

## The figures that matter for this training, also shown in the full analysis.
static func figures(activity: Dictionary, samples: Array, laps: Array) -> Array:
	var result := []
	var wind := Report.shelter(samples)
	var stats := Report.lap_stats(laps)
	if activity.get("kind") == "derny":
		var speed := int(activity.get("completed_kmh", 0))
		result.append(["DERNY_BEST_HELD", _tr("PERFORMANCE_KMH_WHOLE") % speed if speed > 0 else "—"])
		result.append(["DERNY_TIME_IN_WHEEL", Catalog.clock(wind.seconds)])
	else:
		result.append(["RIDES_FASTEST_LAP", _lap(stats.get("fastest"))])
		result.append(["RIDES_AVERAGE_LAP", _lap(stats.get("average"))])
		result.append(["PISTE_REGULARITY", "± %.2f s" % stats.spread if stats.has("spread") else "—"])
		result.append(["PISTE_BEST_4", _lap(stats.get("best_4"))])
		result.append(["PISTE_BEST_10", _lap(stats.get("best_10"))])
		result.append(["PISTE_TIME_IN_WAKE", Catalog.clock(wind.seconds)])
	result.append(["PISTE_POWER_SAVED", _tr("PERFORMANCE_WATTS") % wind.saved_w])
	return result

static func _tr(key: String) -> String: return String(TranslationServer.translate(key))

static func _lap(seconds: Variant) -> String:
	return Catalog.record_value("finish_seconds", float(seconds)) if seconds != null else "—"

func _highlight(caption: String, reading: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	highlights.add_child(box)
	var name_label := Label.new()
	name_label.text = caption
	name_label.add_theme_color_override("font_color", Style.MUTED)
	name_label.add_theme_font_size_override("font_size", 16)
	box.add_child(name_label)
	var value := Label.new()
	value.text = reading
	value.add_theme_font_override("font", Style.numbers())
	value.add_theme_font_size_override("font_size", 23)
	box.add_child(value)
