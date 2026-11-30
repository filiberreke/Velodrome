extends VBoxContainer

const Style := preload("res://menu_theme.gd")
const Catalog := preload("res://performance_catalog.gd")
const Metrics := preload("res://activity_metrics.gd")
const Records := preload("res://activity_records.gd")
const PAGE_SIZE := 10

var menu
var uploads
var section := "training"
var listing: VBoxContainer
var detail: VBoxContainer
var table: GridContainer
var scroll: ScrollContainer
var filters := {}
var back_button: Button
var previous: Button
var next: Button
var page_label: Label
var page_index := 0
var entries: Array = []
var record_candidates: Array = []
var model
var detail_id := ""
var detail_entry: Dictionary = {}
var detail_origin: Control
var detail_measurements := false
var reset_dialog: ConfirmationDialog

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	uploads = get_node("/root/ActivityUploads")
	model = Records.new(uploads.store)
	model.pursuit = menu.records_store
	listing = VBoxContainer.new()
	listing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(listing)
	var filter_row := HBoxContainer.new()
	listing.add_child(filter_row)
	for item in [["type", "PERFORMANCE_TYPE"], ["venue", "PERFORMANCE_VENUE"],
		["difficulty", "PERFORMANCE_DIFFICULTY"], ["source", "PERFORMANCE_SOURCE"], ["context", "PERFORMANCE_CONTEXT"]]:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		filter_row.add_child(box)
		box.add_child(menu.label(item[1], 16))
		var option := OptionButton.new()
		option.fit_to_longest_item = false
		option.clip_text = true
		option.custom_minimum_size.y = 42
		box.add_child(option)
		filters[item[0]] = option
		option.item_selected.connect(_changed_filter)
	scroll = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	listing.add_child(scroll)
	table = GridContainer.new()
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_theme_constant_override("h_separation", 10)
	table.add_theme_constant_override("v_separation", 5)
	scroll.add_child(table)
	var paging := HBoxContainer.new()
	paging.alignment = BoxContainer.ALIGNMENT_CENTER
	listing.add_child(paging)
	previous = _button(paging, "PERFORMANCE_PREVIOUS", _turn.bind(-1))
	page_label = menu.label("", 18)
	paging.add_child(page_label)
	next = _button(paging, "PERFORMANCE_NEXT", _turn.bind(1))
	detail = VBoxContainer.new()
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(detail)
	back_button = _button(self, "PERFORMANCE_TITLE", go_back)
	back_button.custom_minimum_size.y = 48
	uploads.changed.connect(_activity_changed)
	detail.hide()

func _button(parent: Node, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 40
	if action.is_valid(): button.pressed.connect(action)
	parent.add_child(button)
	return button

func open(value: String) -> void:
	_clear(detail)
	detail_id = ""
	detail_origin = null
	detail.hide()
	listing.show()
	var retain_filters := section == value
	section = value
	back_button.text = _back_caption()
	page_index = 0
	_load_filters(retain_filters)
	_render()

func _back_caption() -> String:
	return {"rides":"RACE_MENU_MAIN_MENU", "race":"PERFORMANCE_RACES"}.get(section, "PERFORMANCE_TITLE")

func _source_entries() -> Array:
	if section == "records":
		record_candidates = model.candidates(menu.tournament_page.manager.state.archive)
		return model.best(record_candidates).map(func(record): return record.entry)
	if section == "rides": return uploads.store.all()
	return uploads.store.all().filter(func(entry):
		return (entry.get("kind") == "race") == (section == "race"))

func _load_filters(retain_filters: bool) -> void:
	entries = _source_entries()
	var types := {}
	var venues := {}
	var levels := {}
	var sources := {}
	for entry in entries:
		var code := _type(entry)
		types[code] = Catalog.kind(entry)
		var venue := str(entry.get("venue_id", ""))
		venues[venue] = Catalog.venue(venue) if not venue.is_empty() else tr("PERFORMANCE_UNKNOWN")
		var difficulty := _difficulty(entry)
		levels[difficulty] = _percent(difficulty) if difficulty != "" else tr("PERFORMANCE_UNKNOWN")
		var source := Catalog.source(entry)
		sources[source] = tr(Catalog.SOURCES[source])
	_populate("type", types, retain_filters)
	_populate("venue", venues, retain_filters)
	_populate("difficulty", levels, retain_filters)
	_populate("source", sources, retain_filters)
	_populate("context", {"standalone":tr("PERFORMANCE_STANDALONE"), "omnium":tr("MENU_OMNIUM")}, retain_filters)
	if section == "race" and not retain_filters:
		filters.context.select(2 if filters.context.get_item_metadata(2) == "standalone" else 1)
	filters.difficulty.get_parent().visible = section in ["race", "records"]
	filters.context.get_parent().visible = section == "race"

func _populate(key: String, values: Dictionary, retain: bool) -> void:
	var option: OptionButton = filters[key]
	var before: Variant = option.get_selected_metadata() if retain else null
	option.clear()
	option.add_item(tr("PERFORMANCE_ALL"))
	option.set_item_metadata(0, null)
	var keys := values.keys()
	keys.sort_custom(func(a, b): return str(values[a]).naturalnocasecmp_to(str(values[b])) < 0)
	for value in keys:
		var i := option.item_count
		option.add_item(str(values[value]))
		option.set_item_metadata(i, value)
		if before != null and str(value) == str(before): option.select(i)

func _type(entry: Dictionary) -> String:
	if entry.get("kind") == "race": return str(int(entry.get("race_mode", -1)))
	return "omnium_warmup" if not str(entry.get("omnium_id", "")).is_empty() else entry.get("kind", "derny")

func _includes(entry: Dictionary) -> bool:
	var values := {"type":_type(entry), "venue":str(entry.get("venue_id", "")),
		"difficulty":_difficulty(entry), "source":Catalog.source(entry),
		"context":"standalone" if str(entry.get("omnium_id", "")).is_empty() else "omnium"}
	for key in filters:
		if not filters[key].get_parent().visible: continue
		var selected: Variant = filters[key].get_selected_metadata()
		if selected != null and selected != values[key]: return false
	return true

func _changed_filter(_index: int) -> void:
	page_index = 0
	_render()

func _turn(direction: int) -> void:
	page_index += direction
	_render()
	var focus := next if direction > 0 else previous
	if focus.disabled: focus = previous if direction > 0 else next
	if not focus.disabled: focus.grab_focus()

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _render() -> void:
	_clear(table)
	scroll.set_deferred("scroll_vertical", 0)
	var rows: Array = []
	if section == "records":
		rows = model.best(record_candidates).filter(func(record): return _includes(record.entry))
	else:
		rows = entries.filter(_includes)
		rows.reverse()
	var last_page := maxi(0, ceili(float(rows.size()) / PAGE_SIZE) - 1)
	page_index = clampi(page_index, 0, last_page)
	var headings := ["PERFORMANCE_DATE", "PERFORMANCE_TYPE", "PERFORMANCE_VENUE",
		"PERFORMANCE_RESULT", "PERFORMANCE_SOURCE", "PERFORMANCE_STRAVA", ""]
	if section == "records":
		headings = ["PERFORMANCE_TYPE", "PERFORMANCE_VENUE", "PERFORMANCE_SOURCE",
			"PERFORMANCE_CATEGORY", "PERFORMANCE_RESULT", ""]
	elif section == "rides":
		headings = ["PERFORMANCE_DATE", "PERFORMANCE_TYPE", "RECORDS_PAGE_DISTANCE",
			"RIDES_AVG_POWER", "RIDES_PEAK_POWER", "RIDES_AVG_HEART_RATE", "PERFORMANCE_SOURCE", ""]
	table.columns = headings.size()
	if rows.is_empty():
		table.columns = 1
		_cell(tr("PERFORMANCE_NO_RECORDS" if section == "records" else "PERFORMANCE_EMPTY"), false)
	else:
		for i in range(headings.size()):
			var heading: String = headings[i]
			_cell(tr(heading) if not heading.is_empty() else "", true, 1.0, section == "rides" and i in [2, 3, 4, 5])
		for value in rows.slice(page_index * PAGE_SIZE, (page_index + 1) * PAGE_SIZE):
			if section == "records": _record_row(value)
			elif section == "rides": _ride_row(value)
			else: _activity_row(value)
	previous.disabled = page_index == 0
	next.disabled = page_index == last_page
	page_label.text = tr("PERFORMANCE_PAGE") % [page_index + 1, last_page + 1]

func _cell(text: String, header: bool, weight: float = 1.0, right_aligned: bool = false) -> void:
	var label: Label = menu.label(text, 16 if header else 18, Style.BLUE if header else Style.INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.size_flags_stretch_ratio = weight
	if weight > 1.0:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.max_lines_visible = 2
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if right_aligned: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = text
	label.custom_minimum_size.y = 36
	label.add_theme_stylebox_override("normal", Style.panel(Style.PALE if header else Style.PAPER, Color.TRANSPARENT, 8, 4))
	table.add_child(label)

func _activity_row(entry: Dictionary) -> void:
	_cell(_date(entry), false)
	var kind := Catalog.kind(entry)
	var title := _training_title(entry) if section == "training" else ""
	if section == "race" and not str(entry.get("omnium_id", "")).is_empty(): title = tr("MENU_OMNIUM")
	if not title.is_empty() and title != kind: kind += "\n" + title
	_cell(kind, false)
	_cell(Catalog.venue(str(entry.get("venue_id", ""))), false)
	var result := _summary(entry)
	_cell("—" if result.is_empty() else " · ".join(result), false, 3.0)
	_cell(tr(Catalog.SOURCES[Catalog.source(entry)]), false)
	_cell(_status(entry), false)
	_activity_details_button(entry)

func _ride_row(entry: Dictionary) -> void:
	var summary: Dictionary = uploads.store.ride_summary(entry)
	var kind := Catalog.kind(entry)
	var name := _training_title(entry)
	if not name.is_empty() and name != kind: kind += "\n" + name
	_cell(_date(entry), false)
	_cell(kind, false, 1.35)
	_cell(_measurement(summary, "distance_m", "PERFORMANCE_KM", 0.001), false, 1.0, true)
	_cell(_measurement(summary, "avg_power_w", "PERFORMANCE_WATTS"), false, 1.0, true)
	_cell(_measurement(summary, "max_power_w", "PERFORMANCE_WATTS"), false, 1.0, true)
	_cell(_measurement(summary, "avg_heart_rate_bpm", "PERFORMANCE_BPM"), false, 1.0, true)
	_cell(tr(Catalog.SOURCES[Catalog.source(entry)]), false)
	_activity_details_button(entry)

func _measurement(summary: Dictionary, key: String, format: String, scale: float = 1.0) -> String:
	var value: Variant = summary.get(key)
	if not (value is float or value is int) or not is_finite(float(value)) or float(value) < 0: return "—"
	return tr(format) % (float(value) * scale)

func _activity_details_button(entry: Dictionary) -> void:
	var button := _button(table, "PERFORMANCE_DETAILS", Callable())
	button.pressed.connect(func(): show_detail(entry, button, section == "rides"))

func _record_row(record: Dictionary) -> void:
	var entry: Dictionary = record.entry
	_cell(Catalog.kind(entry), false)
	_cell(Catalog.venue(str(entry.get("venue_id", ""))), false)
	_cell(tr(Catalog.SOURCES[Catalog.source(entry)]), false)
	_cell(" · ".join(_category(entry)), false, 2.5)
	_cell("%s\n%s" % [tr(Catalog.METRICS[record.metric]), Catalog.record_value(record.metric, record.value)], false)
	_activity_details_button(entry)

func _date(entry: Dictionary) -> String:
	var local := str(entry.get("started_local", "")).replace("T", " ")
	if not local.is_empty(): return local.left(16)
	var stamp := int(entry.get("started_unix", entry.get("ended_unix", 0)))
	return Time.get_datetime_string_from_unix_time(stamp).replace("T", " ").left(16) + " UTC" if stamp > 0 else "—"

func _difficulty(entry: Dictionary) -> String:
	var value: Variant = entry.get("difficulty")
	return String.num(float(value), 3).trim_suffix(".0") if value is int or value is float else ""

func _percent(value: Variant) -> String:
	return "%s%%" % str(value)

func _status(entry: Dictionary) -> String:
	if entry.get("needs_auth", false): return tr("ACTIVITY_RECONNECT")
	return tr("ACTIVITY_" + str(entry.get("status", "unavailable")).to_upper())

func _training_title(entry: Dictionary) -> String:
	var key := str(entry.get("training_title_key", ""))
	if not key.is_empty(): return tr(key)
	if entry.get("kind") == "erg_workout": return str(entry.get("training_title", ""))
	if entry.get("kind") == "ftp_test": return str(entry.get("training_title", ""))
	return ""

func _category(entry: Dictionary) -> PackedStringArray:
	var values := PackedStringArray()
	var variant := Catalog.variant(entry)
	if not variant.is_empty(): values.append(variant)
	if entry.has("event_distance_m"): values.append(tr("PERFORMANCE_METRES") % int(entry.event_distance_m))
	if entry.has("participants"): values.append(tr("PERFORMANCE_FIELD_COUNT") % int(entry.participants))
	if entry.has("difficulty"): values.append(_percent(_difficulty(entry)))
	return values

func _summary(entry: Dictionary) -> PackedStringArray:
	var values := PackedStringArray()
	var result: Dictionary = entry.get("result", {})
	if entry.get("kind") == "race":
		if result.has("rank"): values.append(tr("PERFORMANCE_PLACE") % int(result.rank))
		if result.has("points"): values.append(tr("PERFORMANCE_POINT_COUNT") % int(result.points))
		if result.has("lap_credit"): values.append(tr("PERFORMANCE_LAP_COUNT") % int(result.lap_credit))
		if result.has("finish_seconds"): values.append(Catalog.record_value("finish_seconds", result.finish_seconds))
		if result.has("outcome"): values.append(tr(result.outcome))
		if not entry.get("result_final", true) and not result.has("rank"): values.append(tr("PERFORMANCE_RESULT_PENDING"))
		values.append_array(_category(entry))
	else:
		if float(entry.get("ftp_w", 0)) > 0:
			values.append("%s %s" % [tr("PERFORMANCE_FTP"), tr("PERFORMANCE_WATTS") % float(entry.ftp_w)])
		if int(entry.get("completed_kmh", 0)) > 0:
			values.append(tr("PERFORMANCE_BEST_DERNY") + " " + tr("PERFORMANCE_KMH") % float(entry.completed_kmh))
		if float(entry.get("entry_speed_kmh", 0)) > 0:
			values.append(tr("PERFORMANCE_ENTRY_SPEED") + " " + tr("PERFORMANCE_KMH") % float(entry.entry_speed_kmh))
		if entry.has("successes") and entry.has("attempts"):
			values.append(tr("PERFORMANCE_EXCHANGE_RESULT") % [int(entry.successes), int(entry.attempts)])
		if not entry.get("final", true): values.append(tr("PERFORMANCE_CHECKPOINT"))
		elif not str(entry.get("reason", "")).is_empty(): values.append(tr(str(entry.reason)))
	return values

func show_detail(entry: Dictionary, origin: Control, measurements: bool = false) -> void:
	listing.hide()
	_clear(detail)
	detail_id = str(entry.id)
	detail_entry = entry
	detail_origin = origin
	detail_measurements = measurements
	detail.show()
	back_button.text = "PERFORMANCE_RESULT" if measurements and section != "rides" else "ERG_OVERVIEW"
	var inner_scroll := ScrollContainer.new()
	inner_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inner_scroll.follow_focus = true
	detail.add_child(inner_scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	inner_scroll.add_child(body)
	var title := _training_title(entry)
	if title.is_empty(): title = Catalog.kind(entry)
	body.add_child(menu.label(title, 28, Style.BLUE))
	var info := GridContainer.new()
	info.columns = 2
	body.add_child(info)
	_detail_cell(info, "PERFORMANCE_DATE", _date(entry))
	_detail_cell(info, "PERFORMANCE_TYPE", Catalog.kind(entry))
	_detail_cell(info, "PERFORMANCE_VENUE", Catalog.venue(str(entry.get("venue_id", ""))))
	_detail_cell(info, "PERFORMANCE_SOURCE", tr(Catalog.SOURCES[Catalog.source(entry)]))
	var saved_activity: bool = not entry.get("legacy_record", false) and not entry.has("omnium_record")
	if measurements:
		_show_measurements(body, info, entry)
	else:
		if entry.has("player_name"): _detail_cell(info, "OMNIUM_OMNIUM_PAGE_PLAYER", str(entry.player_name))
		_detail_cell(info, "PERFORMANCE_RESULT", " · ".join(_summary(entry)))
		if not str(entry.get("omnium_id", "")).is_empty(): _detail_cell(info, "MENU_OMNIUM", str(entry.omnium_id))
		if saved_activity:
			var button := _button(body, "RIDES_MEASUREMENTS", show_detail.bind(entry, origin, true))
			button.name = "RideMeasurements"
	if saved_activity:
		var actions := preload("res://activity_actions.gd").new()
		actions.activity_id = detail_id
		body.add_child(actions)
	if section == "records" and not measurements:
		_button(body, "PERFORMANCE_RESET", _confirm_reset.bind(entry))
		if entry.has("omnium_record"):
			for tournament in menu.tournament_page.manager.state.archive:
				if str(tournament.id) == entry.omnium_record:
					_button(body, "PERFORMANCE_OMNIUM_ARCHIVE", menu.show_omnium_archive.bind(tournament))
					break
	back_button.grab_focus.call_deferred()

func _show_measurements(body: VBoxContainer, info: GridContainer, entry: Dictionary) -> void:
	var samples: Array = uploads.store.samples_for(detail_id)
	var summary := Metrics.summary(samples)
	summary.merge(entry, true)
	if summary.has("duration_s"): _detail_cell(info, "HISTORY_DURATION", Catalog.record_value("finish_seconds", summary.duration_s))
	_detail_cell(info, "RECORDS_PAGE_DISTANCE", _measurement(summary, "distance_m", "PERFORMANCE_KM", 0.001))
	var fields := [["game_speed_kmh", "PERFORMANCE_SPEED", "PERFORMANCE_KMH"], ["power_w", "PERFORMANCE_POWER", "PERFORMANCE_WATTS"],
		["heart_rate_bpm", "PERFORMANCE_HEART_RATE", "PERFORMANCE_BPM"], ["cadence_rpm", "PERFORMANCE_CADENCE", "PERFORMANCE_RPM"]]
	for row in fields:
		var values := PackedStringArray()
		if summary.has("avg_" + row[0]): values.append(tr("PERFORMANCE_AVERAGE") % (tr(row[2]) % float(summary["avg_" + row[0]])))
		if summary.has("max_" + row[0]): values.append(tr("PERFORMANCE_MAXIMUM") % (tr(row[2]) % float(summary["max_" + row[0]])))
		_detail_cell(info, row[1], " · ".join(values))
	if not samples.is_empty() and Metrics.FIELDS.any(func(field): return summary.has("max_" + field)):
		var graph := preload("res://training_graph.gd").new()
		body.add_child(graph)
		graph.set_samples(samples)
	body.add_child(menu.label("RIDES_BEST_POWER", 22, Style.BLUE))
	var best: Dictionary = entry.best_power_w if entry.has("best_power_w") else Metrics.best_average_power(samples)
	var windows := HBoxContainer.new()
	windows.name = "RideBestPower"
	body.add_child(windows)
	for seconds in Metrics.POWER_WINDOWS:
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override("panel", Style.panel(Style.PAPER, Style.LINE, 10, 8))
		windows.add_child(panel)
		var metrics := VBoxContainer.new()
		panel.add_child(metrics)
		var duration := tr("RIDES_SECONDS") % seconds if seconds < 60 else tr("RIDES_MINUTES") % (seconds / 60)
		metrics.add_child(menu.label(duration, 16, Style.MUTED))
		metrics.add_child(menu.label(_measurement(best, str(seconds), "PERFORMANCE_WATTS"), 22))

func _detail_cell(info: GridContainer, caption: String, value: String) -> void:
	if value.is_empty(): return
	var label: Label = menu.label(caption, 18, Style.MUTED)
	label.custom_minimum_size.x = 180
	info.add_child(label)
	var text: Label = menu.label(value, 18)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(text)

func _confirm_reset(entry: Dictionary) -> void:
	reset_dialog = ConfirmationDialog.new()
	reset_dialog.title = tr("PERFORMANCE_RESET")
	reset_dialog.dialog_text = tr("PERFORMANCE_CONFIRM") % [Catalog.kind(entry), Catalog.venue(str(entry.get("venue_id", ""))),
		tr(Catalog.SOURCES[Catalog.source(entry)]), " · ".join(_category(entry))]
	reset_dialog.ok_button_text = tr("PERFORMANCE_RESET")
	reset_dialog.cancel_button_text = tr("WORKOUT_EDITOR_CANCEL")
	reset_dialog.confirmed.connect(func():
		var latest: Array = model.candidates(menu.tournament_page.manager.state.archive)
		if model.reset_category(Catalog.category(entry), latest):
			go_back()
		else:
			var error := AcceptDialog.new()
			error.dialog_text = tr("ACTIVITY_SAVE_FAILED")
			error.confirmed.connect(error.queue_free)
			error.canceled.connect(error.queue_free)
			add_child(error)
			error.popup_centered()
		reset_dialog.queue_free())
	reset_dialog.canceled.connect(reset_dialog.queue_free)
	add_child(reset_dialog)
	reset_dialog.popup_centered(Vector2i(520, 240))

func go_back() -> void:
	if detail.visible:
		if detail_measurements and section != "rides":
			show_detail(detail_entry, detail_origin)
			return
		_clear(detail)
		detail_id = ""
		detail.hide()
		listing.show()
		back_button.text = _back_caption()
		var row := detail_origin.get_index() if is_instance_valid(detail_origin) else -1
		_load_filters(true)
		_render()
		var target: Control = table.get_child(row) if row >= 0 and row < table.get_child_count() else back_button
		if target.focus_mode == Control.FOCUS_NONE: target = back_button
		_restore_focus.call_deferred(target)
	elif section == "race": menu.show_performance_races()
	elif section == "rides": menu.show_hub()
	else: menu.show_performance()

func _restore_focus(target: Control) -> void:
	if is_instance_valid(target) and target.is_visible_in_tree(): target.grab_focus()

func _activity_changed(_id: String) -> void:
	if not is_visible_in_tree() or not listing.visible: return
	_load_filters(true)
	_render()

func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready() or not is_visible_in_tree(): return
	if detail.visible and not detail_entry.is_empty():
		show_detail(detail_entry, detail_origin, detail_measurements)
	elif listing.visible:
		_load_filters(true)
		_render()
