extends VBoxContainer

const Style := preload("res://ride_analysis_theme.gd")
const Catalog := preload("res://performance_catalog.gd")
const Dashboard := preload("res://ride_dashboard.gd")
const Analysis := preload("res://ride_analysis.gd")
const Records := preload("res://activity_records.gd")
const PowerRecordsPage := preload("res://ride_power_records_page.gd")
const Intensity := preload("res://workout_intensity.gd")
const PAGE_SIZE := 10

var menu
var uploads
var section := ""
var scope := "" ## Opened from ERG or track training: only the rides of that menu.
const SCOPES := {"erg":["erg_workout", "ftp_test"], "piste":["derny", "madison", "free_ride", "flying_start", "take_lap"]}
var listing: VBoxContainer
var power_records: PowerRecordsPage
var power_records_button: Button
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
var sync_client: Node
var ride_sync_icons := {}
var detail_id := ""
var detail_entry: Dictionary = {}
var detail_origin: Control
var detail_measurements := false
var reset_dialog: ConfirmationDialog
var ride_tools: HFlowContainer
var ride_summary_panel: VBoxContainer
var ride_summary_label: Label
var ride_summary_values: HFlowContainer
var ride_search: LineEdit
var ride_sort: OptionButton
var ride_period: OptionButton
var ride_stats := {}
var ride_stats_folder := ""
var analysis_generation := 0
var dashboard: VBoxContainer
const SORT_FIELDS := ["date", "duration_s", "distance_m", "avg_power_w", "intensity", "tss"]

func _ready() -> void:
	theme = Style.create()
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	uploads = get_node("/root/ActivityUploads")
	sync_client = get_node("/root/AccountSync")
	sync_client.changed.connect(_refresh_ride_sync_icons)
	model = Records.new(uploads.store)
	model.pursuit = menu.records_store
	listing = VBoxContainer.new()
	listing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	listing.add_theme_constant_override("separation", 13)
	add_child(listing)
	power_records_button = _button(listing, "POWER_RECORDS_TITLE", menu.show_activity_history.bind("power_records"))
	Style.quiet_button(power_records_button)
	_build_ride_tools()
	var filter_row := HFlowContainer.new()
	filter_row.add_theme_constant_override("h_separation", 12)
	listing.add_child(filter_row)
	for item in [["type", "PERFORMANCE_TYPE"], ["venue", "PERFORMANCE_VENUE"],
		["difficulty", "PERFORMANCE_DIFFICULTY"], ["source", "PERFORMANCE_SOURCE"], ["context", "PERFORMANCE_CONTEXT"],
		["intensity", "RIDES_INTENSITY"]]:
		var box := VBoxContainer.new()
		box.custom_minimum_size.x = 135
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		filter_row.add_child(box)
		box.add_child(menu.label(item[1], 15, Style.MUTED))
		var option := OptionButton.new()
		option.fit_to_longest_item = false
		option.clip_text = true
		option.custom_minimum_size.y = 36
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
	table.add_theme_constant_override("h_separation", 22)
	table.add_theme_constant_override("v_separation", 6)
	scroll.add_child(table)
	var paging := HBoxContainer.new()
	paging.alignment = BoxContainer.ALIGNMENT_END
	paging.add_theme_constant_override("separation", 12)
	listing.add_child(paging)
	previous = _button(paging, "PERFORMANCE_PREVIOUS", _turn.bind(-1))
	page_label = menu.label("", 15, Style.MUTED)
	page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	paging.add_child(page_label)
	next = _button(paging, "PERFORMANCE_NEXT", _turn.bind(1))
	Style.quiet_button(previous)
	Style.quiet_button(next)
	detail = VBoxContainer.new()
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(detail)
	power_records = PowerRecordsPage.new()
	add_child(power_records)
	power_records.hide()
	back_button = _button(self, "PERFORMANCE_TITLE", go_back)
	back_button.custom_minimum_size.y = 48
	uploads.changed.connect(_activity_changed)
	detail.hide()

func _build_ride_tools() -> void:
	ride_summary_panel = VBoxContainer.new()
	ride_summary_panel.add_theme_constant_override("separation", 6)
	listing.add_child(ride_summary_panel)
	var heading := HFlowContainer.new()
	heading.add_theme_constant_override("h_separation", 14)
	ride_summary_panel.add_child(heading)
	var summary_title: Label = menu.label("RIDES_TRAINING_SUMMARY", 22, Style.INK)
	summary_title.add_theme_font_override("font", Style.strong())
	summary_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(summary_title)
	ride_period = OptionButton.new()
	heading.add_child(ride_period)
	ride_period.item_selected.connect(func(_index): _update_ride_summary())
	ride_summary_values = HFlowContainer.new()
	ride_summary_values.add_theme_constant_override("h_separation", 40)
	ride_summary_panel.add_child(ride_summary_values)
	ride_summary_label = menu.label("", 14, Style.MUTED)
	ride_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ride_summary_panel.add_child(ride_summary_label)
	ride_tools = HFlowContainer.new()
	ride_tools.add_theme_constant_override("h_separation", 12)
	listing.add_child(ride_tools)
	ride_search = LineEdit.new()
	ride_search.name = "RideSearch"
	ride_search.custom_minimum_size = Vector2(220, 38)
	ride_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ride_search.clear_button_enabled = true
	ride_search.text_changed.connect(func(_value): _changed_filter(0))
	ride_tools.add_child(ride_search)
	ride_sort = OptionButton.new()
	ride_sort.name = "RideSort"
	ride_sort.item_selected.connect(_changed_filter)
	ride_tools.add_child(ride_sort)

func _localize_ride_tools() -> void:
	var period_selection := maxi(0, ride_period.selected)
	var sort_selection := maxi(0, ride_sort.selected)
	ride_period.clear()
	for key in ["RIDES_7_DAYS", "RIDES_30_DAYS", "RIDES_YEAR"]: ride_period.add_item(tr(key))
	ride_period.select(period_selection)
	ride_sort.clear()
	for key in ["RIDES_SORT_DATE", "RIDES_SORT_DURATION", "RIDES_SORT_DISTANCE", "RIDES_SORT_POWER", "RIDES_SORT_INTENSITY", "RIDES_SORT_TSS"]:
		ride_sort.add_item(tr(key))
	ride_sort.select(sort_selection)
	ride_search.placeholder_text = tr("RIDES_SEARCH")

func _button(parent: Node, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 40
	if action.is_valid(): button.pressed.connect(action)
	parent.add_child(button)
	return button

func open(value: String, only: String = "") -> void:
	_clear(detail)
	detail_id = ""
	detail_origin = null
	detail.hide()
	var retain_filters := section == value and scope == only
	scope = only
	section = value
	power_records.visible = section == "power_records"
	listing.visible = not power_records.visible
	power_records_button.visible = section == "records"
	back_button.text = _back_caption()
	if power_records.visible:
		power_records.open(uploads.store)
		return
	ride_tools.visible = section == "rides"
	ride_summary_panel.visible = section == "rides"
	if section == "rides": _localize_ride_tools()
	page_index = 0
	_load_filters(retain_filters)
	_render()

func _back_caption() -> String:
	if section == "rides" and not scope.is_empty(): return "WORKOUT_EDITOR_ERG_TRAINING" if scope == "erg" else "TRAINING_HISTORY_TRACK_TRAINING"
	return {"rides":"RACE_MENU_MAIN_MENU", "race":"PERFORMANCE_RACES", "power_records":"MENU_RECORDS"}.get(section, "PERFORMANCE_TITLE")

func _source_entries() -> Array:
	if section == "records":
		record_candidates = model.candidates(menu.tournament_page.manager.state.archive)
		return model.best(record_candidates).map(func(record): return record.entry)
	if section == "rides": return uploads.store.all().filter(func(entry): return scope.is_empty() or entry.get("kind", "derny") in SCOPES[scope])
	return uploads.store.all().filter(func(entry): return entry.get("kind") == "race")

func _load_filters(retain_filters: bool) -> void:
	entries = _source_entries()
	if section == "rides" and ride_stats_folder != uploads.store.folder:
		ride_stats.clear()
		ride_stats_folder = uploads.store.folder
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
		var source := _filter_source(entry)
		sources[source] = tr(Catalog.source_label(source))
	_populate("type", types, retain_filters)
	_populate("venue", venues, retain_filters)
	_populate("difficulty", levels, retain_filters)
	_populate("source", sources, retain_filters)
	_populate("context", {"standalone":tr("PERFORMANCE_STANDALONE"), "omnium":tr("MENU_OMNIUM")}, retain_filters)
	if section == "rides": _intensity_filter(retain_filters)
	if section == "race" and not retain_filters:
		filters.context.select(2 if filters.context.get_item_metadata(2) == "standalone" else 1)
	filters.difficulty.get_parent().visible = section in ["race", "records"]
	filters.context.get_parent().visible = section == "race"
	filters.intensity.get_parent().visible = section == "rides"
	analysis_generation += 1
	if section == "rides": _scan_ride_stats.call_deferred(analysis_generation)

func _intensity_filter(retain: bool) -> void:
	var option: OptionButton = filters.intensity
	var selected := maxi(0, option.selected) if retain else 0
	option.clear()
	option.add_item(tr("PERFORMANCE_ALL"))
	for level in range(1, 6):
		option.add_icon_item(Intensity.meter_texture(level), Dashboard.intensity_label(level))
		option.set_item_metadata(level, level)
	option.add_item(tr("PERFORMANCE_UNKNOWN"))
	option.set_item_metadata(6, 0)
	option.select(selected)

func _ride_stats(entry: Dictionary) -> Dictionary:
	var id := str(entry.id)
	if not ride_stats.has(id):
		var data: Dictionary = uploads.store.analysis_for(entry)
		data.merge(entry)
		ride_stats[id] = data
	return ride_stats[id]

func _scan_ride_stats(generation: int) -> void:
	var deadline := Time.get_ticks_msec() + 6
	for entry in entries:
		if generation != analysis_generation or not is_visible_in_tree() or not listing.visible: return
		_ride_stats(entry)
		if Time.get_ticks_msec() >= deadline:
			await get_tree().process_frame
			deadline = Time.get_ticks_msec() + 6
	if generation != analysis_generation or not is_visible_in_tree() or not listing.visible: return
	_update_ride_summary()
	if filters.intensity.selected > 0 or ride_sort.selected > 0:
		var focused := get_viewport().gui_get_focus_owner()
		var active_id := str(focused.get_meta("activity_id", "")) if is_instance_valid(focused) else ""
		_render(false)
		if not active_id.is_empty(): _restore_focus.call_deferred(_ride_row_focus(active_id))

func _ride_row_focus(id: String) -> Control:
	for cell in table.get_children():
		if cell.get_meta("activity_id", "") == id: return cell
	return back_button

func _stamp(entry: Dictionary) -> float:
	return float(entry.get("started_unix", entry.get("ended_unix", 0)))

func _update_ride_summary() -> void:
	if section != "rides": return
	_clear(ride_summary_values)
	var period := maxi(0, ride_period.selected)
	var now := Time.get_unix_time_from_system()
	var start: float = now - [7, 30, 365][period] * 86400.0
	var count := 0
	var tss_count := 0
	var tss := 0.0
	var distance := 0.0
	var distance_count := 0
	var duration := 0.0
	var duration_count := 0
	for entry in entries:
		var stamp := _stamp(entry)
		if stamp < start or stamp > now or not entry.get("final", true): continue
		count += 1
		if not ride_stats.has(str(entry.id)):
			ride_summary_label.text = tr("RIDES_CALCULATING")
			return
		var stats: Dictionary = ride_stats[str(entry.id)]
		if Analysis.number(stats.get("tss")):
			tss_count += 1
			tss += float(stats.tss)
		if Analysis.number(stats.get("distance_m")):
			distance_count += 1
			distance += float(stats.distance_m)
		if Analysis.number(stats.get("duration_s")):
			duration_count += 1
			duration += float(stats.duration_s)
	for stat in [
		["RIDES_ACTIVITY_COUNT", str(count)],
		["HISTORY_DURATION", Catalog.clock(duration) if duration_count > 0 else "—"],
		["RECORDS_PAGE_DISTANCE", tr("PERFORMANCE_KM") % (distance / 1000.0) if distance_count > 0 else "—"],
		["RIDES_TOTAL_TSS", tr("RIDES_DECIMAL") % tss if tss_count > 0 else "—"],
	]:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		ride_summary_values.add_child(column)
		column.add_child(menu.label(tr(stat[0]).to_upper(), 13, Style.MUTED))
		var reading: Label = menu.label(stat[1], 25, Style.INK)
		reading.add_theme_font_override("font", Style.numbers())
		column.add_child(reading)
	ride_summary_label.text = tr("RIDES_TSS_COVERAGE") % [tss_count, count]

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

func _filter_source(entry: Dictionary) -> String:
	return Catalog.ride_source(entry) if section == "rides" else Catalog.source(entry)

func _includes(entry: Dictionary) -> bool:
	var values := {"type":_type(entry), "venue":str(entry.get("venue_id", "")),
		"difficulty":_difficulty(entry), "source":_filter_source(entry),
		"context":"standalone" if str(entry.get("omnium_id", "")).is_empty() else "omnium"}
	for key in filters:
		if not filters[key].get_parent().visible: continue
		var selected: Variant = filters[key].get_selected_metadata()
		if selected == null: continue
		if key == "intensity":
			if not ride_stats.has(str(entry.id)) or selected != int(ride_stats[str(entry.id)].get("intensity", 0)): return false
		elif selected != values[key]: return false
	if section == "rides" and not ride_search.text.strip_edges().is_empty():
		var term := ride_search.text.strip_edges().to_lower()
		return term in " ".join([Catalog.kind(entry), _training_title(entry), str(entry.get("title", "")),
			Catalog.venue(str(entry.get("venue_id", ""))), _date(entry)]).to_lower()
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

func _render(reset_scroll: bool = true) -> void:
	ride_sync_icons.clear()
	_clear(table)
	if reset_scroll: scroll.set_deferred("scroll_vertical", 0)
	var rows: Array = []
	if section == "records":
		rows = model.best(record_candidates).filter(func(record): return _includes(record.entry))
	else:
		rows = entries.filter(_includes)
		rows.reverse()
		if section == "rides" and ride_sort.selected > 0:
			rows.sort_custom(_ride_before.bind(SORT_FIELDS[ride_sort.selected]))
	var last_page := maxi(0, ceili(float(rows.size()) / PAGE_SIZE) - 1)
	page_index = clampi(page_index, 0, last_page)
	var headings := ["PERFORMANCE_DATE", "PERFORMANCE_TYPE", "PERFORMANCE_VENUE",
		"PERFORMANCE_RESULT", "PERFORMANCE_SOURCE", "PERFORMANCE_STRAVA", ""]
	if section == "records":
		headings = ["PERFORMANCE_TYPE", "PERFORMANCE_VENUE", "PERFORMANCE_SOURCE",
			"PERFORMANCE_CATEGORY", "PERFORMANCE_RESULT", ""]
	elif section == "rides":
		headings = ["PERFORMANCE_DATE", "PERFORMANCE_TYPE", "RECORDS_PAGE_DISTANCE",
			"RIDES_AVG_POWER", "RIDES_PEAK_POWER", "RIDES_AVG_HEART_RATE", "RIDES_INTENSITY", "RIDES_TSS", "PERFORMANCE_SOURCE", "SYNC_RIDE_STATUS", ""]
	table.columns = headings.size()
	if rows.is_empty():
		table.columns = 1
		_cell(tr("PERFORMANCE_NO_RECORDS" if section == "records" else "PERFORMANCE_EMPTY"), false)
	else:
		for i in range(headings.size()):
			var heading: String = headings[i]
			_cell(tr(heading) if not heading.is_empty() else "", true, 1.0, section == "rides" and i in [2, 3, 4, 5, 7])
		for value in rows.slice(page_index * PAGE_SIZE, (page_index + 1) * PAGE_SIZE):
			if section == "records": _record_row(value)
			elif section == "rides": _ride_row(value)
			else: _activity_row(value)
	previous.disabled = page_index == 0
	next.disabled = page_index == last_page
	page_label.text = tr("PERFORMANCE_PAGE") % [page_index + 1, last_page + 1]
	if section == "rides":
		page_label.text += " · " + tr("RIDES_MATCH_COUNT") % rows.size()
		_update_ride_summary()

func _ride_before(a: Dictionary, b: Dictionary, key: String) -> bool:
	var left: Variant = ride_stats.get(str(a.id), a).get(key)
	var right: Variant = ride_stats.get(str(b.id), b).get(key)
	var first := float(left) if Analysis.number(left) else -1.0
	var second := float(right) if Analysis.number(right) else -1.0
	if first != second: return first > second
	if _stamp(a) != _stamp(b): return _stamp(a) > _stamp(b)
	return str(a.id) > str(b.id)

func _cell(text: String, header: bool, weight: float = 1.0, right_aligned: bool = false, min_width: float = 0.0) -> void:
	var label: Label = menu.label(text.to_upper() if header else text, 14 if header else 17, Style.MUTED if header else Style.INK)
	if header: label.add_theme_font_override("font", Style.strong())
	elif right_aligned: label.add_theme_font_override("font", Style.numbers())
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.size_flags_stretch_ratio = weight
	if header or weight > 1.0:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.max_lines_visible = 2
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if right_aligned: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text = text
	label.custom_minimum_size = Vector2(min_width, 34)
	table.add_child(label)

func _activity_row(entry: Dictionary) -> void:
	_cell(_date(entry), false)
	var kind := Catalog.kind(entry)
	var omnium := tr("MENU_OMNIUM")
	if kind != omnium and not str(entry.get("omnium_id", "")).is_empty(): kind += "\n" + omnium
	_cell(kind, false)
	_cell(Catalog.venue(str(entry.get("venue_id", ""))), false)
	var result := _summary(entry)
	_cell("—" if result.is_empty() else " · ".join(result), false, 3.0)
	_cell(tr(Catalog.SOURCES[Catalog.source(entry)]), false)
	_cell(_status(entry), false)
	_activity_details_button(entry)

func _ride_row(entry: Dictionary) -> void:
	var summary := _ride_stats(entry)
	var kind := Catalog.kind(entry)
	var name := _training_title(entry)
	if not name.is_empty() and name != kind: kind += " · " + name
	_cell(_date(entry), false, 1.0, false, 216)
	_cell(kind, false, 1.0, false, 238)
	_cell(_measurement(summary, "distance_m", "PERFORMANCE_KM", 0.001), false, 1.0, true)
	_cell(_measurement(summary, "avg_power_w", "PERFORMANCE_WATTS"), false, 1.0, true)
	_cell(_measurement(summary, "max_power_w", "PERFORMANCE_WATTS"), false, 1.0, true)
	_cell(_measurement(summary, "avg_heart_rate_bpm", "PERFORMANCE_BPM"), false, 1.0, true)
	var level := int(summary.get("intensity", 0))
	if level > 0: table.add_child(Intensity.meter(level, true))
	else: _cell("—", false)
	_cell(_measurement(summary, "tss", "RIDES_DECIMAL"), false, 1.0, true)
	_cell(tr(Catalog.source_label(Catalog.ride_source(entry))), false, 1.0, false, 176)
	var icon := Label.new()
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	icon.add_theme_font_size_override("font_size", 22)
	table.add_child(icon)
	ride_sync_icons[str(entry.id)] = icon
	_update_ride_sync_icon(str(entry.id), icon)
	_activity_details_button(entry)

func _refresh_ride_sync_icons() -> void:
	if not is_visible_in_tree() or section != "rides": return
	for id in ride_sync_icons:
		_update_ride_sync_icon(id, ride_sync_icons[id])

func _update_ride_sync_icon(id: String, icon: Label) -> void:
	var state: String = sync_client.ride_share_state(id)
	var display: Array = {
		"SYNC_MEASURED_SHARED":["✓",Color("#16804c"),"SYNC_MEASURED_SHARED"],
		"SYNC_MEASURED_QUEUED":["↻",Color("#1867b5"),"SYNC_MEASURED_QUEUED"],
		"SYNC_MEASURED_FAILED":["!",Color("#bd2e2e"),"SYNC_RIDE_ERROR"],
	}.get(state,["",Color.WHITE,""])
	icon.text = display[0]
	icon.add_theme_color_override("font_color", display[1])
	icon.tooltip_text = tr(display[2]) if not str(display[2]).is_empty() else ""

func _measurement(summary: Dictionary, key: String, format: String, scale: float = 1.0) -> String:
	var value: Variant = summary.get(key)
	if not (value is float or value is int) or not is_finite(float(value)) or float(value) < 0: return "—"
	return tr(format) % (float(value) * scale)

func _activity_details_button(entry: Dictionary) -> void:
	var button := _button(table, tr("PERFORMANCE_DETAILS") + "  →", Callable())
	Style.quiet_button(button)
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.custom_minimum_size.y = 36
	button.set_meta("activity_id", entry.id)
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
	if entry.get("status") == "unavailable" and uploads.can_upload(entry): return tr("ACTIVITY_PENDING")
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

func show_detail(entry: Dictionary, origin: Control, measurements: bool = false, initial_tab: int = 0) -> void:
	listing.hide()
	_clear(detail)
	detail_id = str(entry.id)
	detail_entry = entry
	detail_origin = origin
	detail_measurements = measurements
	detail.show()
	back_button.text = "ERG_OVERVIEW" if section == "rides" and not scope.is_empty() else "RIDES_BACK_TO_LIST" if section == "rides" else ("PERFORMANCE_RESULT" if measurements else "ERG_OVERVIEW")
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
	var saved_activity: bool = not entry.get("legacy_record", false) and not entry.has("omnium_record")
	if measurements:
		dashboard = Dashboard.new()
		body.add_child(dashboard)
		dashboard.setup(entry, uploads.store, title, _date(entry), " · ".join(_summary(entry)), initial_tab)
	else:
		body.add_child(menu.label(title, 28, Style.INK))
		var info := GridContainer.new()
		info.columns = 2
		body.add_child(info)
		_detail_cell(info, "PERFORMANCE_DATE", _date(entry))
		_detail_cell(info, "PERFORMANCE_TYPE", Catalog.kind(entry))
		_detail_cell(info, "PERFORMANCE_VENUE", Catalog.venue(str(entry.get("venue_id", ""))))
		_detail_cell(info, "PERFORMANCE_SOURCE", tr(Catalog.SOURCES[Catalog.source(entry)]))
		if entry.has("player_name"): _detail_cell(info, "OMNIUM_OMNIUM_PAGE_PLAYER", str(entry.player_name))
		_detail_cell(info, "PERFORMANCE_RESULT", " · ".join(_summary(entry)))
		if not str(entry.get("omnium_id", "")).is_empty(): _detail_cell(info, "MENU_OMNIUM", str(entry.omnium_id))
		if saved_activity:
			var button := _button(body, "RIDES_MEASUREMENTS", show_detail.bind(entry, origin, true))
			button.name = "RideMeasurements"
	if saved_activity:
		var actions := preload("res://activity_actions.gd").new()
		actions.activity_id = detail_id
		if measurements:
			var footer := HBoxContainer.new()
			detail.add_child(footer)
			_scroll_buttons(footer, inner_scroll)
			actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			footer.add_child(actions)
		else:
			body.add_child(actions)
	if section == "records" and not measurements:
		_button(body, "PERFORMANCE_RESET", _confirm_reset.bind(entry))
		if entry.has("omnium_record"):
			for tournament in menu.tournament_page.manager.state.archive:
				if str(tournament.id) == entry.omnium_record:
					_button(body, "PERFORMANCE_OMNIUM_ARCHIVE", menu.show_omnium_archive.bind(tournament))
					break
	_restore_focus.call_deferred(back_button)

func _scroll_buttons(footer: HBoxContainer, container: ScrollContainer) -> void:
	var buttons := HBoxContainer.new()
	footer.add_child(buttons)
	var up := _button(buttons, "↑", func(): container.scroll_vertical -= roundi(container.size.y * 0.75))
	var down := _button(buttons, "↓", func(): container.scroll_vertical += roundi(container.size.y * 0.75))
	up.tooltip_text = "RIDES_SCROLL_UP"
	down.tooltip_text = "RIDES_SCROLL_DOWN"
	var bar := container.get_v_scroll_bar()
	var update := func(): buttons.visible = bar.max_value > bar.page + 1
	buttons.hide()
	bar.changed.connect(update)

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
		var id := str(detail_entry.id)
		_load_filters(true)
		_render()
		_restore_focus.call_deferred(_ride_row_focus(id))
	elif section == "race": menu.show_performance_races()
	elif section == "rides" and scope == "erg": menu.show_training()
	elif section == "rides" and scope == "piste": menu.show_piste_training()
	elif section == "rides": menu.show_hub()
	elif section == "power_records": menu.show_records()
	else: menu.show_performance()

func _restore_focus(target: Control) -> void:
	if is_instance_valid(target) and target.is_visible_in_tree(): target.grab_focus()

func _activity_changed(id: String) -> void:
	ride_stats.erase(id)
	if not is_visible_in_tree(): return
	if power_records.visible:
		power_records.refresh.call_deferred()
		return
	if not listing.visible: return
	_load_filters(true)
	_render()

func _notification(what: int) -> void:
	if what != NOTIFICATION_TRANSLATION_CHANGED or not is_node_ready() or not is_visible_in_tree(): return
	if power_records.visible:
		power_records.relocalize()
	elif detail.visible and not detail_entry.is_empty():
		show_detail(detail_entry, detail_origin, detail_measurements, dashboard.active_tab if detail_measurements and is_instance_valid(dashboard) else 0)
	elif listing.visible:
		if section == "rides": _localize_ride_tools()
		_load_filters(true)
		_render()
