extends SceneTree

const Catalog := preload("res://performance_catalog.gd")
const Metrics := preload("res://activity_metrics.gd")
const Intensity := preload("res://workout_intensity.gd")
const Store := preload("res://activity_store.gd")
const Records := preload("res://activity_records.gd")
const Game := preload("res://main.gd")
const SAMPLES: Array[Dictionary] = [
	{"time_s":0.0, "distance_m":0.0, "game_speed_kmh":35.0, "power_w":210.0, "cadence_rpm":95.0},
	{"time_s":1.0, "distance_m":10.0, "game_speed_kmh":36.0, "power_w":240.0, "cadence_rpm":96.0, "heart_rate_bpm":158},
	{"time_s":2.0, "distance_m":20.0, "game_speed_kmh":37.0, "power_w":270.0, "cadence_rpm":97.0, "heart_rate_bpm":161}
]
const NO_SAMPLES: Array[Dictionary] = []
var failures := 0
var capture_folder := ""

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, description: String) -> void:
	if condition: return
	failures += 1
	push_error(description)

func select_value(option: OptionButton, marker: Variant) -> void:
	for i in range(option.item_count):
		if str(option.get_item_metadata(i)) == str(marker):
			option.select(i)
			option.item_selected.emit(i)
			return
	check(false, "Filter choice is available: " + str(marker))

func capture(name: String) -> void:
	if capture_folder.is_empty(): return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(capture_folder.path_join(name + ".png")) == OK, "Screenshot " + name)

func test_power_windows() -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	for second in range(1201):
		var watts := 400 if second >= 10 and second < 15 else 200
		samples.append({"time_s":second, "power_w":watts, "distance_m":10 * second,
			"game_speed_kmh":36.0, "cadence_rpm":90, "heart_rate_bpm":155})
	var best := Metrics.best_average_power(samples)
	for seconds in [5, 30, 60, 120, 480, 1200]:
		check(is_equal_approx(best.get(str(seconds), -1.0), 200.0 + 1000.0 / seconds),
			"Best power averages the complete %d-second window" % seconds)
	var irregular := [{"time_s":0.0,"power_w":200}, {"time_s":1.0,"power_w":100},
		{"time_s":2.5,"power_w":400}, {"time_s":4.0,"power_w":400},
		{"time_s":6.0,"power_w":400}, {"time_s":7.0,"power_w":50},
		{"time_s":8.0,"power_w":50}]
	var mid_sample := Metrics.best_average_power(irregular)
	check(is_equal_approx(mid_sample.get("5", -1.0), 370.0), "Best window can start between two samples")
	irregular[3].power_held = true
	check(is_equal_approx(Metrics.best_average_power(irregular).get("5", -1.0), 370.0), "A held reading of a few seconds is filled in")
	irregular[3].erase("power_held")
	irregular.remove_at(3)
	check(is_equal_approx(Metrics.best_average_power(irregular).get("5", -1.0), 370.0), "And so is a missing one")
	for i in range(3, irregular.size()): irregular[i].time_s += 1.6
	check(Metrics.best_average_power(irregular).is_empty(), "A dropout of more than five seconds interrupts the power window")
	check(Metrics.best_average_power(SAMPLES).is_empty(), "Short rides do not get estimates for longer windows")
	var coasting := [{"time_s":0.0,"power_w":0}, {"time_s":2.0,"power_w":0},
		{"time_s":4.0,"power_w":0}, {"time_s":5.0,"power_w":0}]
	check(Metrics.best_average_power(coasting).get("5", -1.0) == 0, "Recorded zero watts remain valid")
	return samples

func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture="): capture_folder = argument.trim_prefix("--capture=")
	if not capture_folder.is_empty(): DirAccess.make_dir_recursive_absolute(capture_folder)
	var uploads := root.get_node("ActivityUploads")
	var original_folder: String = uploads.store.folder
	var fixture := "user://performance_test_%d" % Time.get_ticks_usec()
	uploads.store.folder = fixture
	check(uploads.store.all().is_empty(), "A new installation has an empty archive")
	var steady := test_power_windows()
	var legacy := preload("res://training_store.gd").new()
	legacy.folder = fixture + "/legacy"
	var workout := {"version":1, "id":"existing_training", "kind":"free_ride", "started_unix":1730000000,
		"samples":SAMPLES, "demo":false, "final":true, "venue_id":"gent"}
	check(legacy.save(workout), "Create pre-existing training fixture")
	var same := workout.duplicate()
	same.erase("samples")
	same["title"] = "Existing Strava title"
	uploads.store.capture(same, SAMPLES)
	var receipt: Dictionary = uploads.store.load_activity(same.id)
	receipt.status = "uploaded"
	receipt.activity_id = "1234567"
	uploads.store.save(receipt)
	workout.id = "old_checkpoint"
	workout.final = false
	check(legacy.save(workout), "Create old checkpoint fixture")
	workout.id = "old_incomplete"
	workout.erase("samples")
	check(legacy.save(workout), "Create incomplete legacy metadata fixture")
	uploads.migrate_training(legacy.folder)
	uploads.migrate_training(legacy.folder)
	check(uploads.store.all().size() == 3, "Migration keeps one activity per source ID")
	receipt = uploads.store.load_activity("existing_training")
	check(receipt.status == "uploaded" and receipt.activity_id == "1234567" and receipt.title == "Existing Strava title",
		"Existing FIT and Strava receipt survive migration")
	check(Catalog.source(receipt) == "unknown", "Legacy power source remains unknown")
	check(not FileAccess.file_exists(uploads.store.path("old_checkpoint", "fit")), "Historical checkpoint receives no invented FIT")
	check(FileAccess.file_exists(legacy.folder.path_join("old_checkpoint.json")), "Legacy source remains readable")
	var fit: Array = preload("res://activity_metrics.gd").fit_samples(uploads.store.path("existing_training", "fit"))
	check(fit.size() == 3 and not fit[0].has("heart_rate_bpm") and fit[2].heart_rate_bpm == 161, "Read saved FIT without inventing missing heart rate")
	var live := {"id":"current_training", "kind":"erg_workout", "title":"Tempo 3 × 5", "power_source":"physical",
		"started_unix":1730000100, "venue_id":"gent", "samples":SAMPLES}
	check(uploads.capture_training(live, false, false, true) == live.id, "Write recoverable checkpoint")
	check(not FileAccess.file_exists(uploads.store.path(live.id, "fit")), "Checkpoint is not queued")
	check(uploads.capture_training(live, false, true, true) == live.id, "Finalize checkpoint under the same ID")
	check(uploads.store.load_activity(live.id).status == "pending", "FIT becomes available on completion")
	var location: Dictionary = uploads.store.load_activity(live.id).location
	var gent := preload("res://venues/venue_catalog.gd").location("gent")
	check(is_equal_approx(location.latitude, gent.latitude) and is_equal_approx(location.longitude, gent.longitude)
		and is_equal_approx(location.lap_length_m, gent.lap_length_m), "Venue GPS follows the saved venue")
	var restarted := Store.new()
	restarted.folder = fixture
	check(restarted.export_fit(live.id, fixture.path_join("copy.fit")) == OK, "Export real data after reopening storage")
	var seed := {"kind":"race", "race_mode":0, "venue_id":"gent", "geometry_version":1,
		"participants":8, "difficulty":80, "event_distance_m":2000, "power_source":"physical", "fit_eligible":false}
	for i in range(12):
		var race := seed.duplicate()
		race.id = "scratch_%d" % i
		race.started_unix = 1730010000 + i
		race.result = {"rank":i + 1}
		uploads.store.capture(race, NO_SAMPLES)
	for spec in [[80, "manual", "gent"], [90, "physical", "gent"], [80, "physical", "roubaix"], [80, "unknown", "gent"]]:
		var race := seed.duplicate()
		race.id = "race_%s_%s_%s" % spec
		race.started_unix = 1730030000
		race.difficulty = spec[0]
		race.power_source = spec[1]
		race.venue_id = spec[2]
		race.result = {"rank":2}
		uploads.store.capture(race, NO_SAMPLES)
	var racers := []
	for i in range(8): racers.append({"id":str(i), "name":"Rider %d" % i, "country":"NL", "is_player":i == 0})
	var omnium := {"id":"archive_fixture", "status":"completed", "ended":1730040000, "riders":racers,
		"format":"short", "strength":80, "venue_id":"gent", "results":[]}
	for kind in ["scratch", "tempo", "elimination", "points"]:
		var result := {"discipline":kind, "order":["0","1","2","3","4","5","6","7"], "finish_times":{"0":300.0}}
		if kind == "points": result.points = {"0":20}
		omnium.results.append(result)
	var first_ref := Records.omnium_activity_id(omnium, omnium.results[0], 0)
	omnium.results[0].activity_id = first_ref
	var state := {"active":{}, "archive":[omnium]}
	uploads.migrate_omniums(state)
	uploads.migrate_omniums(state)
	check(uploads.store.load_activity(first_ref).result.rank == 1, "Old omnium results link to a single real result")
	check(uploads.store.all().filter(func(entry): return entry.get("omnium_id") == omnium.id).size() == 4,
		"Repeated omnium migration produces four parts")
	var records := Records.new(uploads.store)
	var candidates := records.candidates([omnium])
	var winners := records.best(candidates)
	check(winners.any(func(item): return item.entry.id == "scratch_0"), "Best result survives outside latest ten")
	check(winners.any(func(item): return item.entry.get("race_mode") == 10 and item.metric == "points" and item.value == 140),
		"Omnium record uses existing scoring")
	var category := Catalog.category(uploads.store.load_activity("scratch_0"))
	check(winners.filter(func(item): return item.entry.id.begins_with("scratch_")).size() == 1, "Slower results cannot replace a better rank")
	check(records.reset_category(category, candidates), "Persist selective record reset")
	var restored_records := Records.new(restarted)
	winners = restored_records.best(restored_records.candidates([omnium]))
	check(not winners.any(func(item): return item.entry.id.begins_with("scratch_")), "Restart does not repopulate reset category")
	check(winners.any(func(item): return item.entry.get("difficulty") == 90), "Reset leaves other percentages intact")
	check(not restarted.load_activity("scratch_0").is_empty(), "Reset leaves the activity intact")
	var today := int(Time.get_unix_time_from_system())
	var measured: Dictionary = uploads.store.capture({"id":"steady_ride", "kind":"race", "race_mode":7,
		"started_unix":today - 1200, "power_source":"physical", "analysis_references":{"ftp_w":250},
		"lap_length_m":250, "lap_times_s":[25.0, 25.0]}, steady)
	check(measured.best_power_w.has("1200") and is_equal_approx(uploads.store.load_activity(measured.id).best_power_w["5"], 400.0),
		"New rides persist their best average power from original samples")
	var saved_samples := Metrics.fit_samples(uploads.store.path(measured.id, "fit"))
	check(is_equal_approx(Metrics.best_average_power(saved_samples).get("480", -1.0), 200.0 + 1000.0 / 480.0),
		"Existing FIT files support the same window calculation")
	var old_fit: Dictionary = uploads.store.capture({"id":"old_fit", "kind":"race", "race_mode":9,
		"started_unix":today - 3600}, SAMPLES)
	DirAccess.remove_absolute(uploads.store.path(old_fit.id, "samples"))
	for field in ["has_metrics_summary", "best_power_w", "avg_power_w", "max_power_w", "avg_heart_rate_bpm", "distance_m"]:
		old_fit.erase(field)
	check(uploads.store.save(old_fit), "Save a legacy ride with FIT and no metrics metadata")

	var game := Game.new()
	game.ride_power_mask = 1
	check(game._ride_power_source() == "physical", "Physical power is independent of navigation device")
	game.ride_power_held = true
	check(game._ride_power_source() == "mixed", "Held power excludes a fully measured record")
	game.ride_power_held = false
	game.ride_power_mask = 3
	check(game._ride_power_source() == "mixed", "Changing power source excludes a fully measured record")
	game.free()
	var screen = load("res://main.tscn").instantiate()
	root.add_child(screen)
	screen.set_physics_process(false)
	await process_frame
	var menu = screen.setup_panel
	menu.tournament_page.manager.state = {"version":1, "active":{}, "archive":[omnium]}
	TranslationServer.set_locale("en")
	await process_frame
	check(TranslationServer.translate("PERFORMANCE_TITLE") == "My Performance", "English translation loaded")
	var performance_tile: Button = menu.hub_page.find_child("PERFORMANCE_TITLE", true, false)
	var rides_tile: Button = menu.hub_page.find_child("MENU_MY_RIDES", true, false)
	check(menu.hub_page.find_child("MENU_PALMARE_S", true, false) == null, "Palmarès tile removed")
	check(performance_tile != null and performance_tile.get_index() == 1, "My Performance occupies the Palmarès slot")
	check(rides_tile != null and rides_tile.get_index() == 2 and rides_tile.tooltip_text.begins_with("My Activities"),
		"My Activities keeps its original slot and uses its new name")
	check(not menu.breadcrumb.visible, "The main menu has no version breadcrumb")
	await capture("01-main-menu")
	rides_tile.pressed.emit()
	var page = menu.performance_page
	check(page.visible and page.section == "rides" and page.table.columns == 11, "My Activities opens with measurement, intensity, TSS and sync columns")
	check(TranslationServer.translate(menu.page_title.text) == "My Activities" and not menu.breadcrumb.visible,
		"The activity overview shows its new title without a version breadcrumb")
	check(page.entries.any(func(entry): return entry.get("kind") == "erg_workout")
		and page.entries.any(func(entry): return entry.get("kind") == "free_ride")
		and page.entries.any(func(entry): return entry.get("kind") == "race"), "My Activities includes ERG, track and race activities")
	check(page.table.get_child(13).text == "12.00 km" and page.table.get_child(15).text == "400 W"
		and page.table.get_child(16).text == "155 bpm", "Ride row shows distance, peak power and average heart rate")
	var level := int(uploads.store.analysis_for(measured).intensity)
	check(page.table.get_child(17).texture == Intensity.meter_texture(level) and page.table.get_child(18).text != "—", "Measured ride shows the shared meter and TSS")
	check(page.filters.intensity.get_item_icon(level) == Intensity.meter_texture(level), "Ride filter uses the same meter as the ride row")
	check(not page.table.get_child(13).has_theme_stylebox_override("normal"), "Numeric values have no cell boxes")
	check(page.table.get_child(13).horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT, "Numeric columns align to the right")
	check(page.table.get_child(25).text == "225 W" and page.table.get_child(26).text == "270 W"
		and page.table.get_child(27).text == "158 bpm" and page.table.get_child(28).text == "—"
		and page.table.get_child(29).text == "—", "Legacy FIT supplies row statistics without inventing intensity or TSS")
	check("1/2 rides" in page.ride_summary_label.text, "Seven-day rollup counts rides with actual TSS")
	select_value(page.filters.intensity, level)
	check(page.table.get_child_count() == 22 and page.table.get_child(21).get_meta("activity_id") == "steady_ride", "Filter by intensity score")
	page.filters.intensity.select(0)
	page.filters.intensity.item_selected.emit(0)
	page.ride_search.text = "Flying Lap"
	page.ride_search.text_changed.emit(page.ride_search.text)
	check(page.table.get_child_count() == 22 and page.table.get_child(21).get_meta("activity_id") == "old_fit", "Search finds the localized ride type")
	page.ride_search.clear()
	page.ride_search.text_changed.emit("")
	page.ride_sort.select(5)
	page.ride_sort.item_selected.emit(5)
	check(page.table.get_child(21).get_meta("activity_id") == "steady_ride", "TSS sort places missing values last")
	page.ride_sort.select(0)
	page.ride_sort.item_selected.emit(0)
	await capture("08-my-rides")
	page.table.get_child(21).pressed.emit()
	check(page.dashboard.active_tab == 0, "Ride row opens Overview")
	check(TranslationServer.translate(page.back_button.text) == "← My Activities", "The detail back button uses the new name")
	var overview_meter := page.dashboard.find_child("IntensityMeter", true, false) as TextureRect
	check(overview_meter != null and overview_meter.texture == Intensity.meter_texture(level), "Ride overview uses the same meter as the ride row")
	await capture("09-ride-overview")
	page.dashboard.tab_buttons[1].pressed.emit()
	await capture("10-ride-analysis")
	page.dashboard.tab_buttons[2].pressed.emit()
	var windows: HFlowContainer = page.detail.find_child("RideBestPower", true, false)
	check(page.detail_measurements and windows != null and windows.get_child_count() == 6
		and windows.get_child(0).find_children("*", "Label", true, false).any(func(label): return label.text == "400 W"),
		"Ride details show all six power windows and the five-second wattage")
	await capture("11-ride-power")
	page.dashboard.tab_buttons[3].pressed.emit()
	await capture("12-ride-laps")
	menu.bridge_action("B")
	check(page.listing.visible and page.section == "rides", "Details return to My Activities")
	menu.bridge_action("B")
	check(menu.hub_page.visible, "My Activities returns to the main menu")
	performance_tile.pressed.emit()
	await process_frame
	check(menu.performance_hub.visible, "Performance hub opens from main tile")
	check(menu.performance_hub.find_child("PERFORMANCE_TRAINING", true, false) == null, "Performance has no training tile")
	check(menu.performance_hub.find_child("MENU_RECORDS", true, false) != null, "Performance retains Records")
	await capture("02-my-performance")
	menu.performance_hub.find_child("PERFORMANCE_RACES", true, false).pressed.emit()
	menu.performance_races.find_child("PERFORMANCE_STANDALONE", true, false).pressed.emit()
	check(page.entries.all(func(entry): return entry.get("kind") == "race"), "Performance history contains race results only")
	select_value(page.filters.type, 0)
	select_value(page.filters.venue, "gent")
	select_value(page.filters.source, "physical")
	select_value(page.filters.difficulty, 80)
	check(page.table.get_child_count() == 77 and not page.next.disabled, "Combined filters show first ten of twelve")
	await capture("04-races")
	page.next.pressed.emit()
	check(page.table.get_child_count() == 21 and page.next.disabled, "Older two races remain accessible")
	page.table.get_child(13).pressed.emit()
	check(page.detail.visible and not page.detail_measurements, "Performance details focus on results")
	await capture("06-activity-details")
	page.detail.find_child("RideMeasurements", true, false).pressed.emit()
	check(page.detail_measurements, "A race result opens the matching ride measurements")
	menu.bridge_action("B")
	check(page.detail.visible and not page.detail_measurements, "Measurements from a result return to that result")
	menu.bridge_action("B")
	check(page.listing.visible and page.page_index == 1, "Details return to the same page and filters")
	menu.bridge_action("B")
	menu.performance_races.find_child("PERFORMANCE_OMNIUM_ARCHIVE", true, false).pressed.emit()
	check(menu.tournament_page.archive_list, "Archive opens under Races")
	menu.tournament_page.open_archive(omnium)
	await capture("05-omnium-archive")
	menu.bridge_action("B")
	menu.bridge_action("B")
	check(menu.performance_races.visible, "Archive back returns to performance races")
	menu.show_choices()
	check(menu.gallery_grid.find_child("records", true, false) == null, "Race gallery has no Records tile")
	check(menu.breadcrumb.visible and menu.breadcrumb.text == "MENU_01_RACE_MODE_02_SETTINGS", "The race flow still shows its navigation steps")
	menu.show_tournaments()
	check(not menu.tournament_page.archive_list and menu.tournament_page.body.get_child_count() == 1, "Tournament menu has only live omnium entry")
	check(not menu.breadcrumb.visible, "The tournament menu clears the race breadcrumb")
	menu.show_records()
	check(page.section == "records" and page.visible, "Records opens under Performance")
	await capture("07-records")
	for historical_power in [["all_time_power", 400, 1.30], ["year_power", 100, 1.15]]:
		var earlier := measured.duplicate(true)
		earlier.id = historical_power[0]
		earlier.started_unix = today - historical_power[1] * 86400
		earlier.ended_unix = earlier.started_unix + 1200
		if earlier.id == "year_power":
			earlier.power_source = "manual"
			earlier.trainer_virtual = true
		for duration in earlier.best_power_w:
			earlier.best_power_w[duration] *= historical_power[2]
		check(uploads.store.save(earlier), "Save an example for the power records chart")
	page.power_records_button.pressed.emit()
	for frame in range(60):
		if page.power_records.grid.get_child_count() > 0: break
		await process_frame
	check(page.section == "power_records" and page.power_records.period.item_count == 3
		and page.power_records.grid.get_child_count() == 75
		and page.power_records.grid.get_child(1 + 3 * 3).text == "520 W",
		"Power records opens with three periods and all 24 durations, including the saved five-second best")
	var power_curves: Array[Dictionary] = page.power_records.chart.comparison_curves
	check(power_curves.size() == 3 and is_equal_approx(power_curves[0].values["5"], 520)
		and is_equal_approx(power_curves[1].values["5"], 460) and power_curves[2].values["5"] == 400
		and power_curves[0].color != power_curves[1].color and power_curves[1].color != power_curves[2].color
		and power_curves[0].color != power_curves[2].color, "Three period curves show distinct records and colors")
	page.power_records.period.select(2)
	page.power_records.period.item_selected.emit(2)
	check(page.power_records.grid.visible and page.power_records.grid.get_child(10).text == "400 W"
		and page.power_records.chart.comparison_curves.size() == 3, "The period filters the table while all curves remain visible")
	check(page.power_records.find_child("RidePowerRecordSource", true, false) == null,
		"Physical and virtual bridge records appear together without a source selector")
	await capture("13-power-records")
	var reset: Button = page.power_records.find_child("RidePowerRecordReset", true, false)
	reset.pressed.emit()
	check(is_instance_valid(page.power_records.reset_dialog) and page.power_records.chart_box.visible,
		"The power records reset waits for confirmation")
	page.power_records.reset_dialog.canceled.emit()
	await process_frame
	check(page.power_records.grid.visible, "Cancel keeps the records")
	reset.pressed.emit()
	page.power_records.reset_dialog.confirmed.emit()
	check(not page.power_records.grid.visible and not page.power_records.chart_box.visible
		and not uploads.store.load_activity(measured.id).is_empty(), "A confirmed reset empties the records and preserves the rides")
	await process_frame
	menu.bridge_action("B")
	check(page.section == "records" and page.listing.visible, "Back returns from Power records to the race records")
	await process_frame
	TranslationServer.set_locale("nl")
	check(TranslationServer.translate("PERFORMANCE_TITLE") == "Mijn prestaties", "Dutch translation loaded")
	check(TranslationServer.translate("MENU_MY_RIDES") == "Mijn activiteiten"
		and TranslationServer.translate("RIDES_BACK_TO_LIST") == "← Mijn activiteiten", "Dutch activity and back labels use the new name")
	screen.queue_free()
	await process_frame

	var bulk := Store.new()
	bulk.folder = fixture.path_join("bulk")
	for i in range(1500):
		bulk.capture({"id":"bulk_%d" % i, "kind":"race", "race_mode":0, "started_unix":1730050000+i, "fit_eligible":false}, [])
	var fresh := Store.new()
	fresh.folder = bulk.folder
	var start := Time.get_ticks_usec()
	var memory := OS.get_static_memory_usage()
	check(fresh.all().size() == 1500, "Index loads all 1,500 metadata entries")
	var cold_ms := (Time.get_ticks_usec() - start) / 1000.0
	var memory_delta := OS.get_static_memory_usage() - memory
	start = Time.get_ticks_usec()
	check(fresh.all().size() == 1500, "Cached metadata remains complete")
	print("PERFORMANCE_INDEX cold_ms=%.2f warm_ms=%.2f memory_delta_bytes=%d" % [cold_ms, (Time.get_ticks_usec() - start) / 1000.0, memory_delta])
	uploads.store.folder = original_folder
	print("MY_PERFORMANCE failures=", failures)
	quit(1 if failures else 0)
