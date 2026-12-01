extends SceneTree

const Analysis := preload("res://ride_analysis.gd")
const Store := preload("res://activity_store.gd")
const Profile := preload("res://player_profile.gd")
const Dashboard := preload("res://ride_dashboard.gd")
const Intensity := preload("res://workout_intensity.gd")
const PowerCurve := preload("res://ride_power_curve.gd")
const PowerRose := preload("res://ride_power_rose.gd")
const Style := preload("res://ride_analysis_theme.gd")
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
		{"id":"manual_best", "power_source":"manual"}, {"id":"mixed_best", "power_source":"mixed"},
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
	check(page.find_child("RideBestPower", true, false).get_child_count() == 6, "Power tab shows all standard windows")
	var curve := page.find_child("RidePowerCurve", true, false)
	check(curve != null, "The power tab displays its duration curve")
	if curve != null:
		for frame in range(10):
			if not curve.previous_best.is_empty(): break
			await process_frame
		check(is_equal_approx(curve.comparison(3), 62.5), "A duration outside the six saved windows can use prior measured FIT data")
		check(is_equal_approx(curve.comparison(30), 125.0 / 240 * 100), "Use the highest eligible earlier value at the exact same duration")
		check(curve.comparison(3600) == -1.0, "Do not reuse shorter durations, the current ride or future rides as references")
	var rose := page.find_child("RidePowerRose", true, false) as PowerRose
	check(rose != null and rose.percentages.size() == 6 and is_equal_approx(rose.percentages[1], 125.0 / 240 * 100),
		"The power radar reuses the curve percentage for the matching spoke")
	check(rose != null and rose.percentages[3] < 0 and rose.percentages[5] < 0,
		"The power radar leaves durations without a comparison empty")
	var record_curve := PowerCurve.new()
	record_curve.values = {"5":150}
	record_curve.previous_best = {"5":100}
	var record_rose := PowerRose.new()
	check(record_rose.set_comparison(record_curve) and record_rose.percentages[0] == 150.0 and record_rose._scale_limit() >= 150.0,
		"A personal best extends beyond the 100 percent reference ring without clipping")
	record_rose.free()
	record_curve.free()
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
		var crossings := PowerCurve._comparison_edges(110, 50)
		check(crossings.size() == 8 and is_equal_approx(crossings[1], 5.0 / 60) and is_equal_approx(crossings[6], 50.0 / 60),
			"One descending curve segment is split at every personal-best threshold")
		for i in range(crossings.size() - 1):
			var midpoint := lerpf(110, 50, (crossings[i] + crossings[i + 1]) * 0.5)
			check(PowerCurve.comparison_color(midpoint) == colors[colors.size() - i - 1], "Curve fill reuses the seven colours")
		check(PowerCurve._comparison_edges(-1, 150) == PackedFloat32Array([0.0, 1.0]) and PowerCurve.comparison_color(-1) == Style.MUTED,
			"Missing comparisons stay grey instead of interpolating from zero")
		check(PowerCurve.comparison_color(100) == colors[5], "Matching an earlier best starts the dark-red band")
	var legacy_page := Dashboard.new()
	root.add_child(legacy_page)
	legacy_page.setup(legacy_capture, archive, "Time trial", "2026-01-01", "", 2)
	var legacy_zones := legacy_page.find_child("RidePowerZones", true, false)
	check(legacy_zones != null and legacy_zones.get_child_count() == 8 and legacy_zones.get_child(7).get_child(3).text == "—",
		"An unknown FTP shows seven ranges with unavailable measurements")
	var legacy_curve := legacy_page.find_child("RidePowerCurve", true, false)
	check(legacy_curve != null and legacy_curve.comparison(30) == -1.0, "A first measured ride has no earlier reference")
	var legacy_rose := legacy_page.find_child("RidePowerRoseSection", true, false)
	check(legacy_rose != null and legacy_rose.find_child("RidePowerRose", true, false) == null
		and legacy_rose.get_child(1).text == "RIDES_POWER_ROSE_NO_REFERENCE", "An empty radar explains which data is needed")
	legacy_page.free()
	await process_frame
	page.tab_buttons[3].pressed.emit()
	check(page.tabs[3].visible and page.find_children("*", "GridContainer", true, false).size() == 1, "Laps shows recorded timing table")
	var lap_grid: GridContainer = page.find_children("*", "GridContainer", true, false)[0]
	lap_grid.get_child(5).pressed.emit()
	check(page.active_tab == 1 and graph.selected == Vector2(0, 25) and graph.view == graph.selected, "Lap button selects and zooms its sample range")
	TranslationServer.set_locale("nl")
	check(TranslationServer.translate("RIDES_ANALYSIS") == "Analyse", "Dutch translations imported")
	check(TranslationServer.translate("RIDES_POWER_ROSE") == "Vermogensroos", "Dutch power radar title")
	check(TranslationServer.translate("RIDES_CURVE_LOG") == "Logaritmisch" and curve != null and curve._time_caption(3600) == "1 u", "Dutch curve scale and time unit")
	TranslationServer.set_locale("en")
	check(TranslationServer.translate("RIDES_ANALYSIS") == "Analysis", "English translations imported")
	check(TranslationServer.translate("RIDES_POWER_ROSE") == "Power radar", "English power radar title")
	check(TranslationServer.translate("RIDES_CURVE_LOG") == "Logarithmic" and curve != null and curve._time_caption(3600) == "1 h", "English curve scale and time unit")
	page.free()
	var folder := DirAccess.open(archive.folder)
	for filename in folder.get_files(): folder.remove(filename)
	DirAccess.remove_absolute(archive.folder)
	print("RIDE_ANALYSIS failures=", failures)
	quit(1 if failures else 0)
