extends SceneTree

const Analysis := preload("res://ride_analysis.gd")
const Store := preload("res://activity_store.gd")
const Profile := preload("res://player_profile.gd")
const Dashboard := preload("res://ride_dashboard.gd")
const Intensity := preload("res://workout_intensity.gd")
const PowerRose := preload("res://ride_power_rose.gd")
const LapGraph := preload("res://ride_lap_graph.gd")
const Style := preload("res://ride_analysis_theme.gd")
const Catalog := preload("res://performance_catalog.gd")
const Metrics := preload("res://activity_metrics.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if condition: return
	failures += 1
	push_error(message)

func readings(seconds: int, watts: float, bpm: float) -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	for i in range(seconds + 1):
		var sample := {"time_s":i, "distance_m":i * 10, "game_speed_kmh":36, "cadence_rpm":90}
		if watts >= 0: sample.power_w = watts
		if bpm > 0: sample.heart_rate_bpm = bpm
		samples.append(sample)
	return samples

func power_note(page: Control, duration_index: int) -> String:
	var cards := page.find_child("RideBestPower", true, false)
	return cards.get_child(duration_index).get_child(0).get_child(0).get_child(2).text

func check_virtual_race_prs(archive: Store) -> void:
	var stamp := int(Time.get_unix_time_from_system()) - 5000
	var samples := readings(120, 400, -1)
	for i in range(30): samples[i].power_w = 655 if i < 5 else 496.6
	var previous := {"id":"prior_bridge", "version":1, "power_source":"physical", "started_unix":stamp - 1200,
		"best_power_w_version":Analysis.VERSION, "best_power_w":{"5":375, "30":220}}
	previous.best_power_w["60"] = Metrics.best_average_power(samples)["60"]
	check(archive.save(previous), "Save an earlier physical trainer record")
	var manual := previous.duplicate(true)
	manual.id = "keyboard_ride"
	manual.power_source = "manual"
	manual.best_power_w = {"5":1500, "30":1200}
	check(archive.save(manual), "Save a keyboard ride which cannot supply PR references")
	var ride: Dictionary = archive.capture({"id":"virtual_scratch", "kind":"race", "race_mode":0,
		"started_unix":stamp, "power_source":"manual", "trainer_virtual":true, "fit_eligible":false}, samples)
	check(Catalog.ride_source(ride) == "bridge" and Catalog.ride_source(previous) == "bridge"
		and Catalog.ride_source(manual) == "manual", "Activity labels group both bridges and keep manual rides separate")
	var dashboard := Dashboard.new()
	root.add_child(dashboard)
	dashboard.setup(ride, archive, "Scratch", "2026-01-01", "", 2)
	await process_frame
	check(power_note(dashboard, 0) == "New PR\nPrevious PR: 375 W" and power_note(dashboard, 1) == "New PR\nPrevious PR: 220 W",
		"The virtual race shows its two improved PRs and their earlier physical references")
	check(not power_note(dashboard, 2).begins_with("New PR") and power_note(dashboard, 3) == "New PR",
		"A tie keeps the earlier record and a first valid duration starts a record")
	var rose := dashboard.find_child("RidePowerRose", true, false) as PowerRose
	check(rose != null and is_equal_approx(rose.percentages[0], 655.0 / 375.0 * 100.0)
		and rose._spoke_reading(30) == "523 W", "The radar keeps the earlier physical bridge reference")
	dashboard.free()
	var mixed: Dictionary = archive.capture({"id":"mixed_scratch", "kind":"race", "race_mode":0,
		"started_unix":stamp + 200, "power_source":"mixed", "fit_eligible":false}, readings(120, 700, -1))
	dashboard = Dashboard.new()
	root.add_child(dashboard)
	dashboard.setup(mixed, archive, "Scratch", "2026-01-01", "", 2)
	await process_frame
	check(power_note(dashboard, 0) == "New PR\nPrevious PR: 655 W",
		"Mixed rides show their valid new record in the activity dashboard")
	dashboard.free()
	check(archive.reset_power_records(), "Reset the bridge records before reopening the same activity")
	dashboard = Dashboard.new()
	root.add_child(dashboard)
	dashboard.setup(ride, archive, "Scratch", "2026-01-01", "", 2)
	check(power_note(dashboard, 0) == "PR: —" and is_equal_approx(archive.best_power_for(ride)["5"], 655),
		"A reset clears the PR annotation but keeps the original wattage")
	dashboard.free()

func run() -> void:
	var refs := {"ftp_w":250, "hr_max_bpm":200, "weight_kg":75}
	var entry := {"id":"steady", "kind":"race", "power_source":"physical", "analysis_references":refs,
		"started_unix":int(Time.get_unix_time_from_system()), "lap_length_m":250, "lap_times_s":[25.0, 25.0]}
	var steady := readings(3600, 250, 160)
	var data := Analysis.calculate(entry, steady)
	check(is_equal_approx(data.get("np", NAN), 250.0), "Steady NP equals power")
	check(is_equal_approx(data.get("if", NAN), 1.0) and is_equal_approx(data.get("vi", NAN), 1.0), "Steady IF and VI")
	check(is_equal_approx(data.get("tss", NAN), 100.0), "One hour at FTP equals 100 TSS")
	check(is_equal_approx(data.get("work_kj", NAN), 900.0) and is_equal_approx(data.get("kcal", NAN), 900.0 / (4.184 * 0.24)), "Time-integrated work and estimated calories")
	check(is_equal_approx(data.get("watts_kg", NAN), 250.0 / 75.0), "Historical watts per kilogram")
	check(data.power_zones[3] == 3600 and data.hr_zones[3] == 3600, "Zone boundaries")
	check(data.get("intensity") == 4, "70/30 intensity blend on the ERG scale")
	var sprint := Analysis.calculate(entry, readings(15, 430, 100))
	check(sprint.get("intensity") == 5 and not sprint.has("tss"), "Short sprint shows maximum intensity without extrapolated TSS")
	var disconnected := Analysis.calculate(entry, readings(120, -1, 180))
	check(disconnected.get("intensity", 0) > 0 and not disconnected.has("tss") and not disconnected.has("np"), "Heart rate fallback without guessed power")
	var power_only := Analysis.calculate(entry, readings(120, 250, -1))
	check(power_only.get("intensity") == 5 and not power_only.has("hr_zones"), "Missing heart rate uses measured power")
	var gap := readings(120, 250, 160)
	for i in range(10, 70):
		gap[i]["power_held"] = true
	var interrupted := Analysis.calculate(entry, gap)
	check(not interrupted.has("tss"), "Held power never fills missing coverage")
	var variable := readings(60, 200, -1)
	for i in range(30, 61): variable[i].power_w = 400
	var fourth := 0.0
	for i in range(31): fourth += pow(200.0 + 200.0 * i / 30.0, 4)
	check(is_equal_approx(Analysis.calculate(entry, variable).get("np", NAN), pow(fourth / 31.0, 0.25)), "NP uses only full rolling windows and fourth-power weighting")
	var irregular := readings(62, 200, -1)
	for i in range(1, irregular.size() - 1, 2): irregular[i].time_s = i - 0.2
	check(is_equal_approx(Analysis.calculate(entry, irregular).get("np", NAN), 200.0), "Irregular sample timing integrates a steady signal")
	var manual := entry.duplicate()
	manual.power_source = "manual"
	check(Analysis.calculate(manual, readings(120, 1200, -1)).get("intensity", 0) == 0, "Simulated power cannot score intensity")
	check(Analysis.references({"ftp_reference_w":200, "analysis_references":{}}).is_empty(), "A current ride with an unset FTP does not inherit the default trainer target")
	check(Analysis.references({"ftp_reference_w":250}).get("ftp_w") == 250, "Recognize a legacy saved ride reference")
	var laps := Analysis.laps(entry, steady)
	check(laps.size() == 2 and laps[0].seconds == 25.0 and laps[0].power_w == 250.0, "Official lap timing and sample averages")
	var old_laps := Analysis.laps({"kind":"race", "result":{"splits":[12, 25, 38, 50]}}, steady)
	check(old_laps.size() == 2 and old_laps[0].seconds == 25.0 and not old_laps[0].has("power_w"), "Legacy half-lap crossings preserve official times without an assumed sensor offset")
	var archive := Store.new()
	archive.folder = "user://ride_analysis_test_%d" % Time.get_ticks_usec()
	var original := archive.capture(entry, steady)
	var persisted := archive.load_activity(original.id)
	check(Analysis.WINDOWS.size() == 24 and persisted.best_power_w_version == Analysis.VERSION
		and persisted.best_power_w["150"] == 250 and persisted.best_power_w["240"] == 250
		and persisted.best_power_w["3600"] == 250 and not persisted.best_power_w.has("5400"),
		"Completed rides store the full power grid up to the longest measured duration")
	check(archive.best_power_for(persisted)["240"] == 250 and not FileAccess.file_exists(archive.path(original.id, "analysis")),
		"A stored best can be read without opening the historical analysis")
	var legacy := {"id":"legacy", "kind":"race", "started_unix":entry.started_unix - 100, "power_source":"physical"}
	var legacy_capture := archive.capture(legacy, readings(60, 200, -1))
	legacy_capture.erase("best_power_w_version")
	legacy_capture.best_power_w = {"5":200, "30":200, "60":200}
	check(archive.save(legacy_capture), "Save a legacy six-window record for compatibility testing")
	DirAccess.remove_absolute(archive.path(legacy_capture.id, "samples"))
	var from_fit := archive.analysis_for(legacy_capture)
	check(from_fit.get("np", 0) == 200 and not from_fit.has("tss") and not from_fit.has("intensity"), "Legacy FIT preserves NP without assuming current FTP")
	check(archive.best_power_for(legacy_capture).get("3") == 200, "Legacy FIT can supply measured durations outside the original six windows")
	var profile := Profile.new()
	profile.path = archive.folder.path_join("profile.cfg")
	check(profile.analysis_references().is_empty(), "Default physics settings do not become historical references")
	profile.set_ftp(300)
	check(float(profile.analysis_references().ftp_w) == 300 and float(archive.load_activity(original.id).analysis_references.ftp_w) == 250, "Profile edits preserve ride reference")
	check(float(archive.analysis_for(original).tss) == 100 and FileAccess.file_exists(archive.path(original.id, "analysis")), "Versioned analysis is persisted")
	check(not archive.analysis_for(original).has("curve") and archive.analysis_for(original, steady, true).curve["3600"] == 250.0, "Duration curve is cached on demand")
	check(archive.save_samples(original.id, readings(3600, 125, -1)) and float(archive.analysis_for(original).get("np", NAN)) == 125, "Replacing raw samples invalidates the cache")
	check(archive.best_power_for(archive.load_activity(original.id))["240"] == 125, "Replacing raw samples invalidates the stored comparison curve")
	var prior := {"id":"stored_best", "version":1, "started_unix":entry.started_unix - 50, "power_source":"physical", "best_power_w":{"30":240}}
	check(archive.save(prior), "Legacy metadata can preserve a best even without samples")
	for changes in [
		{"id":"manual_best", "power_source":"manual"}, {"id":"mixed_best", "power_source":"mixed", "demo":true},
		{"id":"demo_best", "demo":true}, {"id":"unfinished_best", "final":false},
		{"id":"future_best", "started_unix":entry.started_unix + 50},
	]:
		var ineligible := prior.duplicate()
		ineligible["best_power_w"] = {"30":1000, "3600":700}
		ineligible.merge(changes, true)
		check(archive.save(ineligible), "Save ineligible reference fixture")
	var page := Dashboard.new()
	root.add_child(page)
	page.setup(original, archive, "Time trial", "2026-01-01", "")
	check(page.tab_buttons.size() == 4 and page.tabs[0].visible, "Dashboard defaults to Overview")
	page.tab_buttons[1].pressed.emit()
	var graph := page.find_child("RideGraph", true, false)
	check(graph != null and graph.distance_available and page.tabs[1].visible, "Analysis exposes a shared graph")
	if graph != null:
		graph.set_axis(true)
		graph.set_smoothing(5)
		graph.zoom(0.5)
		check(graph.distance_mode and graph.smoothing == 5 and graph.view.y - graph.view.x < float(graph.axis[-1]), "Distance, smoothing and zoom")
		var navigate := InputEventAction.new()
		navigate.action = "ui_right"
		navigate.pressed = true
		graph._gui_input(navigate)
		check(graph.cursor > graph.view.x, "Controller action moves the graph cursor")
	await process_frame
	page.data.power_zones = [0.0, 12.0, 0.0, 17.0, 3.0, 7.0, 11.0]
	page.tab_buttons[2].pressed.emit()
	var cards := page.find_child("RideBestPower", true, false)
	check(cards != null and cards.get_child_count() == 6, "Power tab shows all standard windows")
	var curve := page.find_child("RidePowerCurve", true, false)
	check(curve != null, "The power tab displays its duration curve")
	for frame in range(10):
		if page.find_child("RidePowerRoseSection", true, false) != null: break
		await process_frame
	var rose := page.find_child("RidePowerRose", true, false) as PowerRose
	check(rose != null and rose.percentages.size() == 6 and is_equal_approx(rose.percentages[1], 125.0 / 240 * 100),
		"The power radar scales its spoke against the highest eligible earlier best at the same duration")
	check(rose != null and rose.percentages[3] < 0 and rose.percentages[5] < 0,
		"The power radar leaves comparisons without an eligible prior ride empty")
	check(rose != null and rose._spoke_reading(30) == "125 W" and rose._spoke_reading(120) == "125 W",
		"The spoke labels show measured watts, even on a spoke without an earlier best")
	if cards != null and cards.get_child_count() == 6:
		var card: PanelContainer = cards.get_child(1)
		check(card.get_child(0).get_child(0).get_child(2).text == "PR: 240 W", "Each card labels the previous best in watts")
		check(card.get_theme_stylebox("panel").bg_color == Style.SURFACE.lerp(Style.POWER_ZONE_COLORS[0], 0.43),
			"The full card is tinted using the ride-to-PR comparison")
		var unrated_card: PanelContainer = cards.get_child(3)
		check(unrated_card.get_child(0).get_child(0).get_child(2).text == "New PR"
			and unrated_card.get_theme_stylebox("panel").bg_color == Style.SURFACE, "The first eligible effort sets a PR without a comparison tint")
	var record_rose := PowerRose.new()
	check(record_rose.set_comparison({"5":150}, {"5":100}) and record_rose.percentages[0] == 150.0 and record_rose._scale_limit() >= 150.0,
		"A personal best extends beyond the 100 percent reference ring without clipping")
	check(record_rose._spoke_reading(5) == "150 W" and record_rose._spoke_reading(30) == "—", "The radar only labels available watts")
	record_rose.free()
	var curve_scale := page.find_child("RidePowerCurveScale", true, false) as OptionButton
	check(curve_scale != null and curve_scale.selected == 0, "The time scale selector defaults to logarithmic")
	if curve != null and curve_scale != null:
		check(curve.logarithmic and curve._time_fraction(30, 3600) > 0.4 and curve._time_ticks(3600)[0] == 1,
			"Logarithmic mode spreads sprint durations without a zero tick")
		curve_scale.select(1)
		curve_scale.item_selected.emit(1)
		check(not curve.logarithmic and is_equal_approx(curve._time_fraction(30, 3600), 30.0 / 3600.0),
			"Linear spacing gives a 30-second effort one hundred twentieth of the one-hour axis")
		check(curve._axis_end(120) == 3600 and curve._axis_end(7200) == 7200,
			"Short rides use a one-hour axis and longer curves keep their full extent")
		check(curve._time_ticks(3600) == [0, 600, 1200, 1800, 2400, 3000, 3600], "Linear ticks cover the full hour at regular intervals")
		curve_scale.select(0)
		curve_scale.item_selected.emit(0)
		check(curve.logarithmic, "The scale selector restores the logarithmic view")
	var zones := page.find_child("RidePowerZones", true, false)
	check(zones != null and zones.get_child_count() == 8, "Power tab shows a heading and seven zones, including empty zones")
	if zones != null and zones.get_child_count() == 8:
		var thresholds := ["<55%", "55–<75%", "75–<90%", "90–<105%", "105–<120%", "120–<150%", "≥150%"]
		var durations := [0, 12, 0, 17, 3, 7, 11]
		var colors := Intensity.BAR_COLORS + [Color("aa263f"), Color("751a34")]
		for i in range(thresholds.size()):
			var row := zones.get_child(i + 1)
			var bar: ProgressBar = row.get_child(2)
			check(row.get_child(0).color == colors[i] and bar.get_theme_stylebox("fill").bg_color == colors[i], "Power zone %d matches the extended intensity palette" % (i + 1))
			check(row.get_child(1).text == "Z%d · %s" % [i + 1, thresholds[i]], "Power zone %d shows its FTP range" % (i + 1))
			check(bar.value == durations[i] and bar.max_value == 50, "Power zone %d preserves time from stored FTP bands" % (i + 1))
		check(zones.get_child(1).get_child(3).text == "00:00.00", "An empty measured zone shows zero seconds")
		var band_samples := [55, 60, 75, 85, 95, 100, 105]
		for i in range(band_samples.size()):
			check(Style.power_comparison_color(band_samples[i]) == colors[i], "Cards and radar share the same seven comparison colors")
	var legacy_page := Dashboard.new()
	root.add_child(legacy_page)
	legacy_page.setup(legacy_capture, archive, "Time trial", "2026-01-01", "", 2)
	var legacy_zones := legacy_page.find_child("RidePowerZones", true, false)
	check(legacy_zones != null and legacy_zones.get_child_count() == 8 and legacy_zones.get_child(7).get_child(3).text == "—",
		"An unknown FTP shows seven ranges with unavailable measurements")
	var legacy_rose := legacy_page.find_child("RidePowerRoseSection", true, false)
	check(legacy_rose != null and legacy_rose.find_child("RidePowerRose", true, false) == null
		and legacy_rose.get_child(1).text == "RIDES_POWER_ROSE_NO_REFERENCE", "An empty radar explains which data is needed")
	legacy_page.entry["result"] = {"splits": [12, 25, 38, 50]}
	legacy_page.tab_buttons[3].pressed.emit()
	var legacy_lap_graph := legacy_page.find_child("RideLapGraph", true, false) as LapGraph
	check(legacy_lap_graph != null and not legacy_lap_graph.visible and legacy_page.find_child("RideLapList", true, false).get_child_count() == 3,
		"Historic lap times remain selectable without assuming a sensor timestamp")
	legacy_page.free()
	await process_frame
	page.samples[32].power_w = 210
	page.samples[33].power_w = 240
	page.tab_buttons[3].pressed.emit()
	await process_frame
	await process_frame
	var lap_list := page.find_child("RideLapList", true, false) as VBoxContainer
	var lap_graph := page.find_child("RideLapGraph", true, false) as LapGraph
	check(page.tabs[3].visible and lap_list != null and lap_graph != null and lap_graph.visible, "Laps shows the timing table and its own chart")
	if lap_list != null and lap_graph != null:
		check(lap_graph.lap == Vector2(0, 25) and lap_graph.view == Vector2(0, 35), "The first lap uses the available context only")
		var first_row := lap_list.get_child(1) as Button
		var second_row := lap_list.get_child(2) as Button
		check(first_row.button_pressed and not second_row.button_pressed, "The complete first row is initially selected")
		var last_cell: Label = second_row.get_child(0).get_child(4)
		var position := last_cell.get_global_rect().get_center()
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.position = position
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = pressed
			root.push_input(click, true)
		check(second_row.button_pressed and not first_row.button_pressed and second_row.get_theme_stylebox("pressed").border_width_left > 0,
			"Clicking the last data column selects and highlights the entire row")
		check(page.active_tab == 3 and lap_graph.lap == Vector2(25, 50) and lap_graph.view == Vector2(15, 60),
			"Lap selection stays on the tab and shows exactly ten seconds on both sides")
		var legend := page.find_child("RideLapLegend", true, false)
		check(legend.get_child_count() == 4 and legend.get_child(1).disabled and not legend.get_child(0).disabled,
			"Legend lists all four series and disables an unavailable sensor")
		check(legend.get_index() < lap_graph.get_index() and lap_list.get_parent().size.x < lap_graph.size.x,
			"The legend precedes the plot and the narrower list leaves room for the graph")
		var motion := InputEventMouseMotion.new()
		var plot := lap_graph._plot()
		motion.position = Vector2(lap_graph._x(32, plot), plot.get_center().y)
		lap_graph._gui_input(motion)
		check(lap_graph.cursor_reading(0) == 210 and legend.get_child(0).text.contains("210 W")
			and legend.get_child(1).text.contains("—"), "Moving the mouse updates the legend with the selected sample")
		var next := InputEventAction.new()
		next.action = "ui_right"
		next.pressed = true
		lap_graph._gui_input(next)
		check(lap_graph.cursor_reading(0) == 240 and legend.get_child(0).text.contains("240 W"),
			"Keyboard and controller steps also update the legend")
		legend.get_child(0).button_pressed = false
		check(not lap_graph.enabled[0] and lap_graph.enabled[2], "Legend disables only the chosen series")
		first_row.button_pressed = true
		first_row.pressed.emit()
		check(not lap_graph.enabled[0] and lap_graph.lap == Vector2(0, 25), "Series preferences persist when switching laps")
		legend.get_child(0).button_pressed = true
		check(lap_graph.enabled[0], "Legend re-enables the series")
	var partial := LapGraph.new()
	partial.setup([{"time_s":5, "power_w":100}, {"time_s":6, "power_w":200}, {"time_s":8, "power_w":400},
		{"time_s":11, "power_w":350}, {"time_s":12, "power_w":250}])
	check(partial.set_lap(6.5, 11.5) and partial.view == Vector2(5, 12), "Context ends at the recorded samples")
	var lap_trace: Dictionary = partial.traces[0]
	check(lap_trace.segments[0][-1] == Vector2(6.5, 250) and lap_trace.segments[1][0] == Vector2(6.5, 250)
		and lap_trace.segments[1][-1] == Vector2(11.5, 300) and lap_trace.segments[2][0] == Vector2(11.5, 300),
		"Trace colors transition at the exact fractional lap boundaries")
	check(lap_trace.segments[1] == PackedVector2Array([Vector2(6.5, 250), Vector2(8, 400), Vector2(11, 350), Vector2(11.5, 300)]),
		"Gaps between samples do not produce invented connections")
	partial._move_cursor(9.5)
	check(partial.cursor_reading(0) == null, "The legend stays empty in the middle of a recording gap")
	check(not partial.set_lap(25, 30), "An interval entirely outside the sensor timeline has no preview")
	partial.free()
	await check_virtual_race_prs(archive)
	TranslationServer.set_locale("nl")
	check(TranslationServer.translate("RIDES_ANALYSIS") == "Analyse", "Dutch translations imported")
	check(TranslationServer.translate("RIDES_LAP_END") == "Einde", "Dutch label at the lap finish")
	check(TranslationServer.translate("RIDES_POWER_ROSE") == "Vermogensroos", "Dutch power radar title")
	check(TranslationServer.translate("RIDES_BEST_POWER_NEW_PR") == "Nieuw PR"
		and TranslationServer.translate("RIDES_BEST_POWER_PREVIOUS_PR") == "Vorig PR: %s", "Dutch record annotations")
	check(TranslationServer.translate("RIDES_CURVE_LOG") == "Logaritmisch" and curve != null and curve._time_caption(3600) == "1 u", "Dutch curve scale and time unit")
	TranslationServer.set_locale("en")
	check(TranslationServer.translate("RIDES_ANALYSIS") == "Analysis", "English translations imported")
	check(TranslationServer.translate("RIDES_LAP_END") == "Finish", "English label at the lap finish")
	check(TranslationServer.translate("RIDES_POWER_ROSE") == "Power radar", "English power radar title")
	check(TranslationServer.translate("RIDES_BEST_POWER_NEW_PR") == "New PR"
		and TranslationServer.translate("RIDES_BEST_POWER_PREVIOUS_PR") == "Previous PR: %s", "English record annotations")
	check(TranslationServer.translate("RIDES_CURVE_LOG") == "Logarithmic" and curve != null and curve._time_caption(3600) == "1 h", "English curve scale and time unit")
	page.free()
	var folder := DirAccess.open(archive.folder)
	for filename in folder.get_files(): folder.remove(filename)
	DirAccess.remove_absolute(archive.folder)
	print("RIDE_ANALYSIS failures=", failures)
	quit(1 if failures else 0)
