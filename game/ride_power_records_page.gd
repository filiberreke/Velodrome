extends VBoxContainer

const Analysis := preload("res://ride_analysis.gd")
const Book := preload("res://ride_power_records.gd")
const Style := preload("res://ride_analysis_theme.gd")
const PERIOD_LABELS := ["POWER_RECORDS_ALL_TIME", "POWER_RECORDS_YEAR", "POWER_RECORDS_MONTH"]
const SOURCE_LABELS := ["PERFORMANCE_PHYSICAL", "POWER_RECORDS_VIRTUAL"]

var store
var period: OptionButton
var source: OptionButton
var grid: GridContainer
var status: Label
var generation := 0

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 13)
	var filters := HFlowContainer.new()
	filters.add_theme_constant_override("h_separation", 12)
	add_child(filters)
	period = _filter(filters, "RidePowerRecordPeriod")
	source = _filter(filters, "RidePowerRecordSource")
	status = _label("", Style.MUTED)
	add_child(status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)

func _filter(parent: Control, control_name: String) -> OptionButton:
	var option := OptionButton.new()
	option.name = control_name
	option.custom_minimum_size.y = 40
	option.item_selected.connect(func(_index): refresh())
	parent.add_child(option)
	return option

func open(activity_store) -> void:
	store = activity_store
	relocalize()

func relocalize() -> void:
	for item in [[period, PERIOD_LABELS], [source, SOURCE_LABELS]]:
		var option: OptionButton = item[0]
		var selected := maxi(0, option.selected)
		option.clear()
		for key in item[1]: option.add_item(tr(key))
		option.select(selected)
	refresh.call_deferred()

func refresh() -> void:
	generation += 1
	var current := generation
	if not is_visible_in_tree() or store == null: return
	store.prepare_power_records()
	var kind: String = Book.SOURCES[source.selected]
	var pending: Array = store.pending_power_records.keys().filter(func(id): return store.pending_power_records[id] == kind)
	if not pending.is_empty():
		grid.hide()
		status.text = "POWER_RECORDS_LOADING"
		status.show()
		await get_tree().process_frame
		var frame_started := Time.get_ticks_usec()
		for id in pending:
			if current != generation or not is_visible_in_tree() or is_queued_for_deletion(): return
			store.backfill_power_record(id)
			if Time.get_ticks_usec() - frame_started >= 8000:
				await get_tree().process_frame
				frame_started = Time.get_ticks_usec()
	if current != generation or not is_visible_in_tree() or is_queued_for_deletion(): return
	var records: Dictionary = store.power_records.periods(kind, Time.get_unix_time_from_system())[period.selected]
	_render(records)

func _render(records: Dictionary) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	status.visible = records.is_empty()
	status.text = "POWER_RECORDS_EMPTY"
	grid.visible = not records.is_empty()
	if records.is_empty(): return
	for heading in ["HISTORY_DURATION", "PERFORMANCE_POWER", "POWER_RECORDS_DATE"]:
		grid.add_child(_label(tr(heading).to_upper(), Style.MUTED))
	for seconds in Analysis.WINDOWS:
		var record: Dictionary = records.get(str(seconds), {})
		var date := str(record.get("local_date", ""))
		if date.is_empty() and record.get("at", 0) > 0:
			date = Time.get_date_string_from_unix_time(int(record.at))
		grid.add_child(_label(_duration(seconds), Style.INK))
		grid.add_child(_label("—" if record.is_empty() else tr("PERFORMANCE_WATTS") % float(record.watts), Style.INK))
		grid.add_child(_label("—" if date.is_empty() else date, Style.MUTED))

func _duration(seconds: int) -> String:
	if seconds < 60: return tr("RIDES_SECONDS") % seconds
	if seconds % 3600 == 0: return tr("RIDES_HOURS") % (seconds / 3600.0)
	if seconds % 60 == 0: return tr("RIDES_MINUTES") % (seconds / 60.0)
	return "%d:%02d" % [floori(seconds / 60.0), seconds % 60]

func _label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", color)
	return label
