extends VBoxContainer

const Style := preload("res://ride_analysis_theme.gd")
const MenuStyle := preload("res://menu_theme.gd")
const Catalog := preload("res://performance_catalog.gd")
const Analysis := preload("res://ride_analysis.gd")
const Metrics := preload("res://activity_metrics.gd")
const PowerCurve := preload("res://ride_power_curve.gd")
const PowerRose := preload("res://ride_power_rose.gd")
const Graph := preload("res://ride_graph.gd")
const LapGraph := preload("res://ride_lap_graph.gd")
const Intensity := preload("res://workout_intensity.gd")
const IntervalTable := preload("res://erg_interval_table.gd")
const Report := preload("res://piste_report.gd")
const ReportTable := preload("res://piste_report_table.gd")
const AVERAGES := ["RIDES_AVERAGE_POWER", "RIDES_AVERAGE_HEART_RATE", "RIDES_AVERAGE_SPEED", "RIDES_AVERAGE_CADENCE"] # In the order of Graph.SERIES.
const TIME := "HISTORY_DURATION"
const TABS := ["RIDES_OVERVIEW", "RIDES_ANALYSIS", "PERFORMANCE_POWER", "RIDES_LAPS"]
const SENSOR_FORMATS := ["PERFORMANCE_WATTS", "PERFORMANCE_BPM", "PERFORMANCE_KMH", "PERFORMANCE_RPM"]
const LAP_COLUMN_WIDTHS := [52, 94, 88, 90, 86]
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

static func format_value(data: Dictionary, key: String, format: String, scale: float = 1.0) -> String:
	var reading: Variant = data.get(key)
	if not Analysis.number(reading): return "—"
	return String(TranslationServer.translate(format)) % (float(reading) * scale)

## Hundredths only matter for laps and races, not for the length of a training.
func _clock(seconds: float) -> String:
	if entry.get("kind") == "race": return Catalog.record_value("finish_seconds", seconds)
	return Catalog.clock(seconds)

static func intensity_label(level: int) -> String:
	return String(TranslationServer.translate(Intensity.LABELS[level])) if level in range(1, 6) else "—"

func setup(activity: Dictionary, activities, title: String, date: String, result: String, initial_tab: int = 0) -> void:
	entry = activity
	store = activities
	samples = store.samples_for(str(entry.id))
	data = store.analysis_for(entry, samples).duplicate()
	data.merge(entry)
	result_text = result
	add_theme_constant_override("separation", 13)
	var source := Catalog.source_label(Catalog.ride_source(entry))
	var context := [date, Catalog.venue(str(entry.get("venue_id", ""))), tr(source)]
	var subtitle := " · ".join(context.filter(func(value): return value != "—" and not value.is_empty()))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	add_child(top)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(identity)
	identity.add_child(_label(title, 34, Style.INK))
	identity.add_child(_label(subtitle, 17, Style.MUTED))
	var intensity := int(data.get("intensity", 0))
	var meter: TextureRect = Intensity.meter(intensity, true) if intensity > 0 else null
	top.add_child(_metric("RIDES_INTENSITY", "—", intensity_label(intensity) if meter != null else "", meter))
	top.add_child(_metric("RIDES_TSS", format_value(data, "tss", "RIDES_DECIMAL")))
	var navigation := HFlowContainer.new()
	navigation.add_theme_constant_override("h_separation", 16)
	add_child(navigation)
	var group := ButtonGroup.new()
	for i in range(TABS.size()):
		var caption: String = "ERG_INTERVALS" if i == 3 and not IntervalTable.steps_of(entry).is_empty() else "DERNY_STEPS" if i == 3 and entry.get("kind") == "derny" else "PISTE_EXCHANGES" if i == 3 and not entry.get("exchanges", []).is_empty() else TABS[i]
		var button := _button(navigation, caption, _open_tab.bind(i))
		Style.tab_button(button)
		button.toggle_mode = true
		button.button_group = group
		tab_buttons.append(button)
		var tab := VBoxContainer.new()
		tab.add_theme_constant_override("separation", 12)
		tabs.append(tab)
	add_child(Style.divider())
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
	var duration := _clock(float(data.duration_s)) if Analysis.number(data.get("duration_s")) else "—"
	var metrics := [[TIME, duration], ["RECORDS_PAGE_DISTANCE", format_value(data, "distance_m", "PERFORMANCE_KM", 0.001)]]
	for i in range(Graph.SERIES.size()):
		var series: Array = Graph.SERIES[i]
		var average := format_value(data, "avg_" + series[0], SENSOR_FORMATS[i])
		var maximum := format_value(data, "max_" + series[0], SENSOR_FORMATS[i])
		metrics.append([AVERAGES[i], average, tr("PERFORMANCE_MAXIMUM") % maximum])
	_metric_band(body, metrics)
	if not samples.is_empty() and (data.has("max_power_w") or data.has("max_heart_rate_bpm")):
		body.add_child(_label("RIDES_TRENDS", 22))
		var trends := Graph.new()
		trends.name = "RideTrends"
		body.add_child(trends)
		trends.setup(samples)
		trends.focus_mode = Control.FOCUS_NONE
		trends.mouse_filter = Control.MOUSE_FILTER_IGNORE
		trends.set_series(0, data.has("max_power_w"))
		trends.set_series(1, data.has("max_heart_rate_bpm"))
		trends.set_series(2, false)
		trends.set_series(3, false)
	if not result_text.is_empty():
		body.add_child(_label("PERFORMANCE_RESULT", 22, Style.INK))
		body.add_child(_label(result_text, 17))

func _analysis(body: VBoxContainer) -> void:
	if not samples.is_empty() and Graph.SERIES.any(func(series): return data.has("max_" + series[0])):
		var graph := Graph.new()
		graph.name = "RideGraph"
		graph.setup(samples)
		var controls := HFlowContainer.new()
		controls.add_theme_constant_override("h_separation", 12)
		body.add_child(controls)
		var toggles := HFlowContainer.new()
		toggles.add_theme_constant_override("h_separation", 22)
		body.add_child(toggles)
		for index in range(Graph.SERIES.size()):
			var series: Array = Graph.SERIES[index]
			var toggle := _series_toggle(series)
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
	_metric_band(body, metrics)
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
		_clock(start), _clock(end)]])
	for i in range(Graph.SERIES.size()):
		var series: Array = Graph.SERIES[i]
		values.append("%s %s" % [tr(series[1]), format_value(averages, series[0], SENSOR_FORMATS[i])])
	readout.text = " · ".join(values)

func _power(body: VBoxContainer) -> void:
	var charts := HFlowContainer.new()
	charts.add_theme_constant_override("h_separation", 24)
	charts.add_theme_constant_override("v_separation", 16)
	body.add_child(charts)
	var curve_section := VBoxContainer.new()
	curve_section.custom_minimum_size.x = 630
	curve_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	curve_section.size_flags_stretch_ratio = 1.5
	charts.add_child(curve_section)
	var curve_header := HBoxContainer.new()
	curve_section.add_child(curve_header)
	var curve_title := _label("RIDES_POWER_CURVE", 22, Style.INK)
	curve_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	curve_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	curve_header.add_child(curve_title)
	var curve: Dictionary = store.analysis_for(entry, samples, true).get("curve", {})
	if curve.is_empty():
		curve_section.add_child(_label("RIDES_NO_SAMPLES", 18, Style.MUTED))
	else:
		var plot := PowerCurve.new()
		plot.name = "RidePowerCurve"
		plot.values = curve
		var scale := _option(curve_header, "RIDES_CURVE_SCALE", ["RIDES_CURVE_LOG", "RIDES_CURVE_LINEAR"],
			func(index): plot.set_logarithmic(index == 0))
		scale.name = "RidePowerCurveScale"
		curve_section.add_child(plot)
		curve_section.add_child(_label("RIDES_POWER_CURVE_HINT", 16, Style.MUTED))
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 435
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 12)
	charts.add_child(side)
	var zones_section := VBoxContainer.new()
	zones_section.name = "RidePowerZones"
	side.add_child(zones_section)
	_zones(zones_section, "RIDES_POWER_ZONES", data.get("power_zones", []), Analysis.POWER_BANDS, Style.POWER_ZONE_COLORS)
	curve_section.add_child(_label("RIDES_BEST_POWER", 22, Style.INK))
	var windows := HFlowContainer.new()
	windows.name = "RideBestPower"
	windows.add_theme_constant_override("h_separation", 8)
	windows.add_theme_constant_override("v_separation", 8)
	curve_section.add_child(windows)
	var notes: Array[Label] = []
	var card_label_color := Style.INK.lerp(Style.MUTED, 0.3)
	for seconds in Metrics.POWER_WINDOWS:
		var key := str(seconds)
		var duration := tr("RIDES_SECONDS") % seconds if seconds < 60 else tr("RIDES_MINUTES") % (seconds / 60.0)
		var reading := format_value(curve, key, "PERFORMANCE_WATTS")
		var card := PanelContainer.new()
		card.custom_minimum_size.x = 146
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _power_card_skin(Style.SURFACE))
		windows.add_child(card)
		var metric := _metric(duration, reading)
		metric.custom_minimum_size.x = 0
		card.add_child(metric)
		var readings: VBoxContainer = metric.get_child(0)
		readings.get_child(0).add_theme_color_override("font_color", card_label_color)
		var note := _label(tr("RIDES_BEST_POWER_PR") % "—", 14, card_label_color)
		note.autowrap_mode = TextServer.AUTOWRAP_OFF
		readings.add_child(note)
		notes.append(note)
	if not curve.is_empty():
		_compare_power(curve, windows, notes, side)

func _compare_power(curve: Dictionary, windows: HFlowContainer, notes: Array[Label], side: VBoxContainer) -> void:
	var status := _label("RIDES_BEST_POWER_LOADING", 16, Style.MUTED)
	side.add_child(status)
	var previous := {}
	var stamp := float(entry.get("started_unix", entry.get("ended_unix", 0)))
	var eligible := false
	if stamp > 0.0:
		store.prepare_power_records()
		eligible = store.power_record_eligible(entry)
	if eligible:
		var frame_started := Time.get_ticks_usec()
		for ride in store.all():
			var before := float(ride.get("started_unix", ride.get("ended_unix", 0)))
			if before >= stamp: break
			if before <= 0 or not store.power_record_eligible(ride): continue
			var other: Dictionary = store.best_power_for(ride)
			for seconds in Metrics.POWER_WINDOWS:
				var key := str(seconds)
				var watts: Variant = other.get(key)
				if Analysis.number(watts) and float(watts) > 0.0:
					previous[key] = maxf(previous.get(key, 0.0), float(watts))
			# An uncached history can require reading FIT or sample files one ride at a time.
			if Time.get_ticks_usec() - frame_started >= 8000:
				await get_tree().process_frame
				if not is_inside_tree() or is_queued_for_deletion(): return
				frame_started = Time.get_ticks_usec()
	status.hide()
	status.queue_free()
	for i in range(Metrics.POWER_WINDOWS.size()):
		var key := str(Metrics.POWER_WINDOWS[i])
		var watts: Variant = curve.get(key)
		var previous_text := format_value(previous, key, "PERFORMANCE_WATTS")
		if eligible and Analysis.number(watts) and float(watts) > previous.get(key, 0.0):
			notes[i].text = tr("RIDES_BEST_POWER_NEW_PR")
			notes[i].add_theme_font_override("font", Style.strong())
			if previous.has(key):
				notes[i].text += "\n" + tr("RIDES_BEST_POWER_PREVIOUS_PR") % previous_text
		else:
			notes[i].text = tr("RIDES_BEST_POWER_PR") % previous_text
		var percent := Analysis.power_comparison_percent(watts, previous.get(key))
		if percent >= 0.0:
			var tint := Style.SURFACE.lerp(Style.power_comparison_color(percent), 0.43)
			windows.get_child(i).add_theme_stylebox_override("panel", _power_card_skin(tint))
	_show_power_rose(side, curve, previous)

func _power_card_skin(fill: Color) -> StyleBoxFlat:
	return MenuStyle.panel(fill, Color.TRANSPARENT, 8, 8)

func _show_power_rose(side: VBoxContainer, curve: Dictionary, previous: Dictionary) -> void:
	var section := VBoxContainer.new()
	section.name = "RidePowerRoseSection"
	side.add_child(section)
	var header := HBoxContainer.new()
	section.add_child(header)
	var title := _label("RIDES_POWER_ROSE", 22, Style.INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var rose := PowerRose.new()
	if rose.set_comparison(curve, previous):
		var reference := _label("RIDES_POWER_ROSE_REFERENCE", 16, Style.MUTED)
		reference.autowrap_mode = TextServer.AUTOWRAP_OFF
		reference.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		header.add_child(reference)
		rose.name = "RidePowerRose"
		section.add_child(rose)
	else:
		rose.free()
		section.add_child(_label("RIDES_POWER_ROSE_NO_REFERENCE", 16, Style.MUTED))

static func _range_label(low: int, high: int) -> String:
	if low == 0: return "<%d%%" % high
	if high == 0: return "≥%d%%" % low
	return "%d–<%d%%" % [low, high]

func _power_swatch(color: Color) -> ColorRect:
	var swatch := ColorRect.new()
	swatch.color = color
	swatch.custom_minimum_size = Vector2(8, 8)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return swatch

func _zones(body: VBoxContainer, title: String, values: Array, bands: Array, palette: Array = []) -> void:
	body.add_child(_label(title, 22, Style.INK))
	var has_data := not values.is_empty()
	if not has_data and palette.is_empty():
		body.add_child(_label("—", 18))
		return
	var total := 0.0
	for seconds in values: total += float(seconds)
	for i in range(bands.size() + 1):
		var color: Color = Style.HEART if palette.is_empty() else palette[i]
		var row := HBoxContainer.new()
		body.add_child(row)
		if not palette.is_empty():
			row.add_child(_power_swatch(color))
		var low := 0 if i == 0 else roundi(float(bands[i - 1]) * 100)
		var high := 0 if i == bands.size() else roundi(float(bands[i]) * 100)
		var name := _label("Z%d · %s" % [i + 1, _range_label(low, high)], 16)
		name.custom_minimum_size.x = 155
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name)
		var bar := ProgressBar.new()
		bar.max_value = maxf(total, 1)
		var seconds: float = float(values[i]) if has_data else 0.0
		bar.value = seconds
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size.y = 8
		bar.add_theme_stylebox_override("background", MenuStyle.panel(Style.GRID, Color.TRANSPARENT, 0, 4))
		bar.add_theme_stylebox_override("fill", MenuStyle.panel(color, Color.TRANSPARENT, 0, 4))
		row.add_child(bar)
		var elapsed := _label(_clock(seconds) if has_data else "—", 16)
		elapsed.add_theme_font_override("font", Style.numbers())
		elapsed.autowrap_mode = TextServer.AUTOWRAP_OFF
		elapsed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		elapsed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		elapsed.custom_minimum_size = Vector2(102, 24)
		row.add_child(elapsed)

func _laps(body: VBoxContainer) -> void:
	var steps := IntervalTable.steps_of(entry)
	if not steps.is_empty():
		# Laps say nothing about a workout; target against delivered does.
		var table := IntervalTable.new()
		table.name = "RideIntervals"
		body.add_child(table)
		table.setup(steps, samples)
		return
	var laps := Analysis.laps(entry, samples)
	if Report.covers(entry): _training_report(body, laps)
	if not entry.get("exchanges", []).is_empty(): _report_table(body, "PISTE_EXCHANGES").show_exchanges(entry.exchanges)
	if laps.is_empty() and not entry.get("exchanges", []).is_empty(): return
	var result: Dictionary = entry.get("result", {})
	var split_times: Array = result.get("splits", [])
	if not split_times.is_empty():
		body.add_child(_label("RIDES_SPLITS", 22, Style.INK))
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
		body.add_child(_label("RIDES_RACE_EVENTS", 22, Style.INK))
		body.add_child(_label("\n".join(race_events), 17))
	if Report.covers(entry):
		if laps.is_empty(): return
		body.add_child(_label("RIDES_LAPS", 22, Style.INK))
		_lap_inspector(body, laps)
		return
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
	_metric_band(body, summary)
	if laps.is_empty():
		body.add_child(_label("RIDES_NO_LAPS", 18, Style.MUTED))
		return
	_lap_inspector(body, laps)

func _training_report(body: VBoxContainer, laps: Array) -> void:
	_metric_band(body, preload("res://piste_result.gd").figures(entry, samples, laps))
	var steps: Array = Report.steps(entry, samples) if entry.kind == "derny" else []
	var sectors: Array = entry.get("tour_sectors", [])
	if not steps.is_empty(): _report_table(body, "DERNY_STEPS").show_steps(steps)
	if not sectors.is_empty(): _report_table(body, "TOUR_SEGMENTS_TITLE").show_segments(sectors)

func _report_table(body: VBoxContainer, title: String) -> VBoxContainer:
	body.add_child(_label(title, 22, Style.INK))
	var table := ReportTable.new()
	body.add_child(table)
	return table

func _lap_inspector(body: VBoxContainer, laps: Array) -> void:
	var layout := HFlowContainer.new()
	layout.add_theme_constant_override("h_separation", 24)
	layout.add_theme_constant_override("v_separation", 16)
	body.add_child(layout)
	var list := ScrollContainer.new()
	list.custom_minimum_size = Vector2(484, 382)
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.follow_focus = true
	layout.add_child(list)
	var table := VBoxContainer.new()
	table.name = "RideLapList"
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.add_theme_constant_override("separation", 4)
	list.add_child(table)
	var inspector := VBoxContainer.new()
	inspector.custom_minimum_size.x = 520
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(inspector)
	var heading := _label("", 22)
	heading.name = "RideLapTitle"
	inspector.add_child(heading)
	var legend := HFlowContainer.new()
	legend.name = "RideLapLegend"
	legend.add_theme_constant_override("h_separation", 10)
	inspector.add_child(legend)
	var graph := LapGraph.new()
	graph.name = "RideLapGraph"
	inspector.add_child(graph)
	graph.setup(samples)
	graph.cursor_changed.connect(_update_lap_legend.bind(graph, legend))
	var empty := _label("RIDES_NO_LAP_MEASUREMENTS", 17, Style.MUTED)
	inspector.add_child(empty)
	for index in range(Graph.SERIES.size()):
		var toggle := _series_toggle(Graph.SERIES[index])
		toggle.custom_minimum_size = Vector2(224, 52)
		toggle.clip_text = true
		toggle.button_pressed = true
		toggle.toggled.connect(func(visible): graph.set_series(index, visible))
		legend.add_child(toggle)
	var captions := []
	for key in ["RIDES_LAP", TIME, "PERFORMANCE_SPEED", "PERFORMANCE_POWER", "PERFORMANCE_HEART_RATE"]:
		captions.append(tr(key).to_upper())
	var header := MarginContainer.new()
	header.add_theme_constant_override("margin_left", 10)
	header.add_theme_constant_override("margin_bottom", 4)
	table.add_child(header)
	header.add_child(_lap_columns(captions, true))
	var selected := MenuStyle.panel(Style.SELECTED.darkened(0.055), Style.ACCENT, 0, 6)
	selected.set_border_width_all(0)
	selected.border_width_left = 3
	var group := ButtonGroup.new()
	var fastest := int(Report.lap_stats(laps).get("fastest_index", -1))
	for i in range(laps.size()):
		var lap: Dictionary = laps[i]
		var show_lap := _inspect_lap.bind(i + 1, lap, graph, heading, empty, legend)
		var time := Catalog.record_value("finish_seconds", lap.seconds)
		var button := _button(table, "", show_lap)
		Style.quiet_button(button)
		button.add_theme_stylebox_override("pressed", selected)
		button.add_theme_stylebox_override("hover_pressed", selected)
		button.toggle_mode = true
		button.button_group = group
		button.accessibility_name = tr("RIDES_LAP_TITLE") % [i + 1, time]
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.tooltip_text = "RIDES_ANALYSE_LAP"
		var row := _lap_columns([str(i + 1), time,
			format_value(lap, "game_speed_kmh", "PERFORMANCE_KMH"),
			format_value(lap, "power_w", "PERFORMANCE_WATTS"),
			format_value(lap, "heart_rate_bpm", "PERFORMANCE_BPM")])
		if i == fastest:
			for cell in row.get_children(): cell.add_theme_color_override("font_color", ReportTable.GOOD)
		button.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE)
		row.offset_left = 10
		row.offset_right = -10
		if i == 0:
			button.set_pressed_no_signal(true)
			show_lap.call()

func _lap_columns(values: Array, header: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in range(values.size()):
		var cell := _label(values[index], 13 if header else 16, Style.MUTED if header else Style.INK)
		cell.custom_minimum_size.x = LAP_COLUMN_WIDTHS[index]
		cell.autowrap_mode = TextServer.AUTOWRAP_OFF
		cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not header: cell.add_theme_font_override("font", Style.numbers())
		row.add_child(cell)
	return row

func _inspect_lap(number: int, lap: Dictionary, graph: LapGraph, heading: Label, empty: Label, legend: HFlowContainer) -> void:
	heading.text = tr("RIDES_LAP_TITLE") % [number, Catalog.record_value("finish_seconds", lap.seconds)]
	var has_measurements := graph.set_lap(float(lap.get("start_s", 0)), float(lap.get("end_s", 0)))
	graph.visible = has_measurements
	empty.visible = not has_measurements
	legend.visible = has_measurements
	_update_lap_legend(graph, legend)

func _update_lap_legend(graph: LapGraph, legend: HFlowContainer) -> void:
	for index in range(Graph.SERIES.size()):
		var toggle: CheckButton = legend.get_child(index)
		var series: Array = Graph.SERIES[index]
		var scale := graph.series_scale(index)
		var reading: Variant = graph.cursor_reading(index)
		var value := tr(SENSOR_FORMATS[index]) % float(reading) if reading != null else "—"
		var range_text := tr("RIDES_LAP_SERIES_SCALE") % [String.num(scale, 2).trim_suffix(".0"), tr(series[2])] if scale > 0 else "—"
		toggle.disabled = scale <= 0.0
		toggle.text = "%s · %s\n%s" % [tr(series[1]), value, range_text]

func _series_toggle(series: Array) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.text = series[1]
	toggle.add_theme_color_override("font_color", series[3])
	toggle.add_theme_color_override("font_pressed_color", series[3])
	return toggle

func _metric_band(body: Node, metrics: Array) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 24)
	row.add_theme_constant_override("v_separation", 12)
	body.add_child(row)
	for metric in metrics:
		var column := _metric(metric[0], metric[1], metric[2] if metric.size() > 2 else "")
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)

func _metric(caption: String, reading: String, note: String = "", graphic: Control = null) -> MarginContainer:
	var cell := MarginContainer.new()
	cell.custom_minimum_size.x = 158
	cell.add_theme_constant_override("margin_top", 6)
	cell.add_theme_constant_override("margin_bottom", 8)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	cell.add_child(box)
	box.add_child(_label(tr(caption).to_upper(), 13, Style.MUTED))
	if graphic != null:
		box.add_child(graphic)
	else:
		var value := _label(reading, 28)
		value.add_theme_font_override("font", Style.numbers())
		box.add_child(value)
	if not note.is_empty(): box.add_child(_label(note, 14, Style.MUTED))
	return cell

func _label(caption: String, font_size: int, color: Color = Style.INK) -> Label:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	if font_size >= 22: label.add_theme_font_override("font", Style.strong())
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
