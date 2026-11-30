extends VBoxContainer

const Style := preload("res://menu_theme.gd")
const Catalog := preload("res://performance_catalog.gd")
const Analysis := preload("res://ride_analysis.gd")
const Graph := preload("res://ride_graph.gd")
const Flames := preload("res://workout_intensity.gd")
const TIME := "HISTORY_DURATION"
const TABS := ["RIDES_OVERVIEW", "RIDES_ANALYSIS", "PERFORMANCE_POWER", "RIDES_LAPS"]
const SENSOR_FORMATS := ["PERFORMANCE_WATTS", "PERFORMANCE_BPM", "PERFORMANCE_KMH", "PERFORMANCE_RPM"]
const POWER_METRICS := [
	["RIDES_NP", "np", "PERFORMANCE_WATTS"], ["RIDES_IF", "if", "RIDES_RATIO"],
	["RIDES_TSS", "tss", "RIDES_DECIMAL"], ["RIDES_VI", "vi", "RIDES_RATIO"],
	["RIDES_WORK", "work_kj", "RIDES_KJ"], ["RIDES_CALORIES", "kcal", "RIDES_KCAL"],
	["RIDES_RELATIVE_POWER", "watts_kg", "RIDES_WATTS_KG"],
]
var entry: Dictionary
var data: Dictionary
var samples: Array
var store
var tab_buttons: Array[Button] = []
var tabs: Array[VBoxContainer] = []
var built := {}
var active_tab := 0
var result_text := ""
var analysis_graph: Control

static func format_value(data: Dictionary, key: String, format: String, scale: float = 1.0) -> String:
	var reading: Variant = data.get(key)
	if not Analysis.number(reading): return "—"
	return String(TranslationServer.translate(format)) % (float(reading) * scale)

static func intensity_label(level: int) -> String:
	return String(TranslationServer.translate(Flames.LABELS[level])) if level in range(1, 6) else "—"

static func intensity_icon(level: int) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = Flames.filter_icon(level)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(70, 23)
	rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.tooltip_text = intensity_label(level)
	return rect

func setup(activity: Dictionary, activities, title: String, date: String, result: String, initial_tab: int = 0) -> void:
	entry = activity
	store = activities
	samples = store.samples_for(str(entry.id))
	data = store.analysis_for(entry, samples).duplicate()
	data.merge(entry)
	result_text = result
	add_theme_constant_override("separation", 10)
	var subtitle := " · ".join([date, Catalog.venue(str(entry.get("venue_id", ""))), tr(Catalog.SOURCES[Catalog.source(entry)])])
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	add_child(top)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(identity)
	identity.add_child(_label(title, 30, Style.BLUE))
	identity.add_child(_label(subtitle, 17, Style.MUTED))
	var intensity := int(data.get("intensity", 0))
	top.add_child(_card("RIDES_INTENSITY", intensity_label(intensity), intensity, 120))
	top.add_child(_card("RIDES_TSS", format_value(data, "tss", "RIDES_DECIMAL"), 0, 100))
	var navigation := HFlowContainer.new()
	add_child(navigation)
	var group := ButtonGroup.new()
	for i in range(TABS.size()):
		var button := _button(navigation, TABS[i], _open_tab.bind(i))
		button.toggle_mode = true
		button.button_group = group
		tab_buttons.append(button)
		var tab := VBoxContainer.new()
		tab.add_theme_constant_override("separation", 12)
		tabs.append(tab)
	for tab in tabs:
		add_child(tab)
		tab.hide()
	_open_tab(initial_tab)

func _open_tab(tab: int) -> void:
	active_tab = tab
	for i in range(tabs.size()):
		tab_buttons[i].set_pressed_no_signal(i == tab)
		tabs[i].visible = i == tab
	if built.has(tab): return
	built[tab] = true
	match tab:
		0: _overview(tabs[0])
		1: _analysis(tabs[1])
		2: _power(tabs[2])
		3: _laps(tabs[3])

func _overview(body: VBoxContainer) -> void:
	var duration := Catalog.record_value("finish_seconds", float(data.duration_s)) if Analysis.number(data.get("duration_s")) else "—"
	var metrics := [[TIME, duration], ["RECORDS_PAGE_DISTANCE", format_value(data, "distance_m", "PERFORMANCE_KM", 0.001)]]
	for i in range(Graph.SERIES.size()):
		var series: Array = Graph.SERIES[i]
		var average := format_value(data, "avg_" + series[0], SENSOR_FORMATS[i])
		var maximum := format_value(data, "max_" + series[0], SENSOR_FORMATS[i])
		metrics.append([series[1], "%s\n%s" % [tr("PERFORMANCE_AVERAGE") % average, tr("PERFORMANCE_MAXIMUM") % maximum]])
	_cards(body, metrics)
	if not result_text.is_empty():
		body.add_child(_label("PERFORMANCE_RESULT", 22, Style.BLUE))
		body.add_child(_label(result_text, 17))

func _analysis(body: VBoxContainer) -> void:
	if not samples.is_empty() and Graph.SERIES.any(func(series): return data.has("max_" + series[0])):
		var graph := Graph.new()
		analysis_graph = graph
		graph.name = "RideGraph"
		graph.setup(samples)
		var controls := HFlowContainer.new()
		body.add_child(controls)
		var toggles := HFlowContainer.new()
		body.add_child(toggles)
		for index in range(Graph.SERIES.size()):
			var series: Array = Graph.SERIES[index]
			var toggle := CheckButton.new()
			toggle.text = series[1]
			toggle.disabled = not data.has("max_" + series[0])
			toggle.button_pressed = not toggle.disabled
			graph.set_series(index, not toggle.disabled)
			toggle.toggled.connect(func(enabled): graph.set_series(index, enabled))
			toggles.add_child(toggle)
		_option(controls, "RIDES_AXIS", ["RIDES_TIME", "RECORDS_PAGE_DISTANCE"], func(index): graph.set_axis(index == 1)).disabled = not graph.distance_available
		var smoothing := [0, 5, 15, 30]
		_option(controls, "RIDES_SMOOTHING", [tr("RIDES_RAW"), "5 s", "15 s", "30 s"], func(index): graph.set_smoothing(smoothing[index]))
		_button(controls, "+", graph.zoom.bind(0.65))
		_button(controls, "−", graph.zoom.bind(1.55))
		var selection_zoom := _button(controls, "RIDES_ZOOM_SELECTION", graph.zoom_selection)
		selection_zoom.disabled = true
		_button(controls, "RIDES_RESET_ZOOM", graph.reset_view)
		body.add_child(graph)
		var readout := _label("RIDES_SELECTION_HINT", 16, Style.MUTED)
		body.add_child(readout)
		graph.selection_changed.connect(func(start: float, end: float):
			selection_zoom.disabled = end <= start
			_show_selection(readout, start, end))
	else:
		body.add_child(_label("RIDES_NO_SAMPLES", 18, Style.MUTED))
	var metrics := []
	for metric in POWER_METRICS:
		metrics.append([metric[0], format_value(data, metric[1], metric[2])])
	_cards(body, metrics)
	var refs := Analysis.references(entry)
	body.add_child(_label(tr("RIDES_REFERENCES") % [
		format_value(refs, "ftp_w", "PERFORMANCE_WATTS"), format_value(refs, "hr_max_bpm", "PERFORMANCE_BPM"),
		format_value(refs, "weight_kg", "RIDES_KG")], 16, Style.MUTED))
	_zones(body, "RIDES_HEART_ZONES", data.get("hr_zones", []), Analysis.HR_BANDS)

func _show_selection(readout: Label, start: float, end: float) -> void:
	if end <= start:
		readout.text = "RIDES_SELECTION_HINT"
		return
	var averages := Analysis.segment(samples, start, end)
	var values := PackedStringArray([tr("RIDES_SELECTION") % [
		Catalog.record_value("finish_seconds", start), Catalog.record_value("finish_seconds", end)]])
	for i in range(Graph.SERIES.size()):
		var series: Array = Graph.SERIES[i]
		values.append("%s %s" % [tr(series[1]), format_value(averages, series[0], SENSOR_FORMATS[i])])
	readout.text = " · ".join(values)

func _power(body: VBoxContainer) -> void:
	body.add_child(_label("RIDES_POWER_CURVE", 22, Style.BLUE))
	var curve: Dictionary = store.analysis_for(entry, samples, true).get("curve", {})
	if curve.is_empty():
		body.add_child(_label("RIDES_NO_SAMPLES", 18, Style.MUTED))
	else:
		var plot := preload("res://ride_power_curve.gd").new()
		plot.values = curve
		body.add_child(plot)
	var previous := {}
	if Analysis.measured_power(entry):
		var stamp := float(entry.get("started_unix", entry.get("ended_unix", 0)))
		for ride in store.all():
			var before := float(ride.get("started_unix", ride.get("ended_unix", 0)))
			if before <= 0 or before >= stamp or not Analysis.measured_power(ride) or not ride.get("final", true): continue
			var other: Dictionary = ride.get("best_power_w", {})
			if not ride.has("best_power_w"):
				other = store.analysis_for(ride, null, true).get("curve", {})
			for window in preload("res://activity_metrics.gd").POWER_WINDOWS:
				var key := str(window)
				if other.has(key): previous[key] = maxf(previous.get(key, 0), other[key])
	body.add_child(_label("RIDES_BEST_POWER", 22, Style.BLUE))
	var windows := HFlowContainer.new()
	windows.name = "RideBestPower"
	body.add_child(windows)
	for seconds in preload("res://activity_metrics.gd").POWER_WINDOWS:
		var key := str(seconds)
		var duration := tr("RIDES_SECONDS") % seconds if seconds < 60 else tr("RIDES_MINUTES") % (seconds / 60.0)
		var reading := format_value(curve, key, "PERFORMANCE_WATTS")
		if entry.get("final", true) and curve.get(key, 0) > previous.get(key, INF):
			reading += "\n" + tr("RIDES_PERSONAL_RECORD")
		windows.add_child(_card(duration, reading))
	_zones(body, "RIDES_POWER_ZONES", data.get("power_zones", []), Analysis.POWER_BANDS)

func _zones(body: VBoxContainer, title: String, values: Array, bands: Array) -> void:
	body.add_child(_label(title, 22, Style.BLUE))
	if values.is_empty():
		body.add_child(_label("—", 18))
		return
	var total := 0.0
	for seconds in values: total += float(seconds)
	for i in range(values.size()):
		var row := HBoxContainer.new()
		body.add_child(row)
		var low := 0.0 if i == 0 else float(bands[i - 1])
		var threshold := "≥%d%%" % roundi(low * 100) if i == bands.size() else "%d–%d%%" % [roundi(low * 100), roundi(float(bands[i]) * 100)]
		var name := _label("Z%d · %s" % [i + 1, threshold], 16)
		name.custom_minimum_size.x = 130
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name)
		var bar := ProgressBar.new()
		bar.max_value = maxf(total, 1)
		bar.value = values[i]
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size.y = 14
		row.add_child(bar)
		var elapsed := _label(Catalog.record_value("finish_seconds", values[i]), 16)
		elapsed.autowrap_mode = TextServer.AUTOWRAP_OFF
		elapsed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		elapsed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		elapsed.custom_minimum_size = Vector2(102, 24)
		row.add_child(elapsed)

func _laps(body: VBoxContainer) -> void:
	var laps := Analysis.laps(entry, samples)
	var result: Dictionary = entry.get("result", {})
	var split_times: Array = result.get("splits", [])
	if not split_times.is_empty():
		body.add_child(_label("RIDES_SPLITS", 22, Style.BLUE))
		var splits := PackedStringArray()
		for i in range(split_times.size()):
			if Analysis.number(split_times[i]): splits.append("%d · %s" % [i + 1, Catalog.record_value("finish_seconds", split_times[i])])
		body.add_child(_label("   ".join(splits), 17))
	var race_events := PackedStringArray()
	for sprint in result.get("sprints", []):
		race_events.append(tr("RIDES_SPRINT_RESULT") % [int(sprint.lap), int(sprint.rank), int(sprint.points)])
	for event in result.get("lap_events", []):
		race_events.append(tr("RIDES_LAP_EVENT") % [Catalog.record_value("finish_seconds", float(event.seconds)), int(event.delta)])
	if Analysis.number(result.get("eliminated_at_s")):
		race_events.append(tr("RIDES_ELIMINATED_AT") % Catalog.record_value("finish_seconds", float(result.eliminated_at_s)))
	if not race_events.is_empty():
		body.add_child(_label("RIDES_RACE_EVENTS", 22, Style.BLUE))
		body.add_child(_label("\n".join(race_events), 17))
	var fastest := -1.0
	var total := 0.0
	for lap in laps:
		var seconds: float = lap.seconds
		fastest = seconds if fastest < 0 else minf(fastest, seconds)
		total += seconds
	var summary := [
		["RIDES_TRACK_LENGTH", format_value(entry, "lap_length_m", "PERFORMANCE_METRES")],
		["RIDES_FASTEST_LAP", Catalog.record_value("finish_seconds", fastest) if fastest > 0 else "—"],
		["RIDES_AVERAGE_LAP", Catalog.record_value("finish_seconds", total / laps.size()) if not laps.is_empty() else "—"],
	]
	_cards(body, summary)
	if laps.is_empty():
		body.add_child(_label("RIDES_NO_LAPS", 18, Style.MUTED))
		return
	var table := GridContainer.new()
	table.columns = 5
	body.add_child(table)
	for key in ["RIDES_LAP", TIME, "PERFORMANCE_SPEED", "PERFORMANCE_POWER", "PERFORMANCE_HEART_RATE"]:
		table.add_child(_label(key, 16, Style.BLUE))
	for i in range(laps.size()):
		var lap: Dictionary = laps[i]
		var number := str(i + 1)
		if lap.has("start_s") and samples.size() >= 2:
			_button(table, number, _inspect_lap.bind(lap)).tooltip_text = "RIDES_ANALYSE_LAP"
		else:
			var cell := _label(number, 16)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			table.add_child(cell)
		for reading in [Catalog.record_value("finish_seconds", lap.seconds),
			format_value(lap, "game_speed_kmh", "PERFORMANCE_KMH"),
			format_value(lap, "power_w", "PERFORMANCE_WATTS"), format_value(lap, "heart_rate_bpm", "PERFORMANCE_BPM")]:
			var label := _label(reading, 16)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			table.add_child(label)

func _inspect_lap(lap: Dictionary) -> void:
	_open_tab(1)
	if is_instance_valid(analysis_graph):
		analysis_graph.select_time_range(lap.start_s, lap.end_s)
		analysis_graph.grab_focus()

func _cards(body: Node, metrics: Array) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	body.add_child(row)
	for metric in metrics:
		var card := _card(metric[0], metric[1], 0, 205)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(card)

func _card(caption: String, reading: String, level: int = 0, width: float = 145) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.add_theme_stylebox_override("panel", Style.panel(Style.PAPER, Style.LINE, 10, 10))
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(_label(caption, 16, Style.MUTED))
	if level > 0:
		var icon := intensity_icon(level)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		box.add_child(icon)
	box.add_child(_label(reading, 20))
	return panel

func _label(caption: String, font_size: int, color: Color = Style.INK) -> Label:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _button(parent: Node, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 40
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _option(parent: Node, caption: String, options: Array, action: Callable) -> OptionButton:
	var box := HBoxContainer.new()
	parent.add_child(box)
	var label := _label(caption, 16)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(label)
	var option := OptionButton.new()
	for text in options: option.add_item(tr(text))
	option.item_selected.connect(action)
	option.custom_minimum_size.y = 40
	box.add_child(option)
	return option
