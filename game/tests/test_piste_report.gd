extends SceneTree
## Pause, clock, laps and report of the derny and free training, with a simulated trainer.
const Report := preload("res://piste_report.gd")
const Analysis := preload("res://ride_analysis.gd")
const Fit := preload("res://fit_export.gd")
const Graph := preload("res://training_graph.gd")
class Game extends "res://main.gd":
	var test_clock := 1000.0
	func _now_s() -> float: return test_clock
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
class FakeTrainer extends "res://trainer_control.gd":
	func tick(enabled: bool, _grade: float, _aero: float, now: float, _target: int = 0, _a: float = 0.0, _b: float = 0.0) -> void:
		enabled_before = enabled
		last_response = now
		state = {"mode":"SIM" if enabled else "RELEASED", "udp_owned":enabled, "simulation_supported":true}
var failures := 0
var game: Game
var menu
var sample := 0

func _initialize() -> void: call_deferred("run_test")
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)

func telemetry(watts: float) -> void:
	sample += 1
	game._process_bridge_packet({"type":"telemetry", "valid":true, "power_w":watts, "speed_kmh":30.0, "cadence_rpm":90.0,
		"sample_id":sample, "power_sample_id":sample, "power_age_s":0.0, "heart_rate_bpm":140})

## Rides on power, or in the wheel when watts is negative.
func ride(seconds: float, watts: float = -1.0) -> void:
	var scene = game.piste_training
	for i in range(roundi(seconds*10)):
		if i%3 == 0:
			var power := watts
			if watts < 0: power = scene.Session.required_power(scene.motor.speed_mps, scene.reduction)+(scene.gap()-3.2)*60.0+(scene.motor.speed_mps-scene.player_speed)*120.0
			telemetry(maxf(0, power))
		game.test_clock += .1
		game._physics_process(.1)

func run_test() -> void:
	_calculations()
	_graph()
	game = Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	for i in range(5): await process_frame
	game.trainer_control.close()
	game.trainer_control = FakeTrainer.new()
	menu = game.setup_panel
	game.bridge_devices.close_page()
	var store = root.get_node("ActivityUploads").store
	store.folder = "user://test_piste_report_%d" % Time.get_ticks_msec()
	telemetry(150)
	menu.show_derny()
	game.test_clock += 30
	menu.derny_page._refresh()
	check(menu.derny_page.start_button.disabled and menu.derny_page.start_hint.visible, "No fresh readings: the start button says why")
	telemetry(150)
	menu.derny_page._refresh()
	check(not menu.derny_page.start_button.disabled and not menu.derny_page.start_hint.visible, "It opens as soon as the trainer is back")
	await _derny(store)
	await _free(store)
	game.queue_free()
	print("PISTE_REPORT failures=", failures)
	quit(1 if failures else 0)

func _derny(store) -> void:
	menu.show_derny()
	menu.derny_page.pace_choice.select(0)
	menu.derny_page.waits_choice.button_pressed = true
	menu.derny_page.start_speed.value = 34
	menu.derny_page.begin()
	var scene = game.piste_training
	ride(150)
	check(scene.session.completed_kmh >= 34 and scene.gap() < 4, "Follows the derny")
	check(scene.countdown.beeps/3 == scene.session.completed_kmh-33, "Three beeps before every step")
	check(scene.countdown.changes == scene.session.completed_kmh-33, "A high beep on every change of speed")
	check(scene.hud.dial.gap_text == "%.1f m" % scene.wheel_gap(), "The distance to the motor is on screen")
	var before: float = scene.total_elapsed
	game._ride_action("Z")
	await process_frame
	check(scene.session.running() and menu.piste_pause.visible and game._ride_context() == "piste_pause", "Z asks before it stops")
	ride(5)
	check(scene.total_elapsed == before and game.trainer_control.enabled_before, "Paused: the clock stands still and the trainer stays connected")
	game._ride_action("B")
	await process_frame
	check(not menu.piste_pause.visible and scene.session.running(), "B rides on")
	game.get_node("GameSettings").panel_root.show()
	ride(5)
	check(scene.total_elapsed == before, "Settings pause the ride")
	game.get_node("GameSettings").panel_root.hide()
	ride(35, 0)
	check(scene.session.running(), "Not pedalling for a while does not end the training")
	ride(120, 0)
	before = scene.total_elapsed
	ride(20, 0)
	check(scene.session.waiting and scene.motor.speed_mps < .5 and scene.total_elapsed == before, "The derny waits and the clock stands still with you")
	check(scene.hud.phase_label.text == "DERNY_WAITS_FOR_YOU" and scene.hud.status_panel.visible, "The screen says so")
	for i in range(12): ride(10, 260.0 if scene.session.waiting else -1.0)
	check(not scene.session.waiting and scene.session.in_wheel(scene.gap(), 0.0), "Back in the wheel")
	ride(70)
	game._ride_action("Z")
	menu.piste_pause.stop_button.pressed.emit()
	for i in range(4): await process_frame
	var page = menu.derny_page
	check(not page.session.running() and page.report.visible and not page.upload_button.visible, "The full report opens")
	check(root.gui_get_focus_owner() == page.report.details, "A stray press does not start the next ride")
	var entry: Dictionary = store.load_activity(page.selected_activity.id)
	var laps := Analysis.laps(entry, store.samples_for(entry.id))
	var ridden := floori((scene.distance-scene.start_distance)/game.LAP)
	check(laps.size() == ridden and laps[0].seconds > 15, "Laps follow the line on the track: %d, %d" % [laps.size(), ridden])
	var steps := Report.steps(entry, store.samples_for(entry.id))
	check(steps[0].kmh == 34 and steps[0].done and steps[0].wheel_s > 55 and steps[0].gap_m < 3, "One row per speed: %s" % [steps[0]])
	check(steps.filter(func(step): return step.done).size() == entry.completed_kmh-33, "The table agrees with the highest completed step")
	check(Report.shelter(store.samples_for(entry.id)).saved_w > 50, "The slipstream saves power")
	check(page.report.record.visible, "The first derny is a record")
	var model = preload("res://activity_records.gd").new(store)
	check(model.best(model.candidates()).any(func(record): return record.metric == "speed_kmh" and record.value == entry.completed_kmh), "Records list the derny")

func _free(store) -> void:
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.pacer_inputs[1].value = 52
	menu.exercise_page.begin()
	var again = preload("res://piste_exercise_page.gd").new()
	root.add_child(again)
	check(again.pacer_inputs[1].value == 52, "Choices are there after a restart")
	again.free()
	var scene = game.piste_training
	ride(20, 0)
	check(scene.total_elapsed == 0, "The clock starts when you ride")
	ride(200, 220)
	check(scene.pacer_bikes[1].get_child(1).text == scene.Pacers.rider_name(52), "The pacers ride at the chosen speed")
	check(absf(scene.session.laps[2].mean_power_w-220) < .5 and scene.hud.fastest_label.visible, "Every lap has its power")
	menu.exercise_page.finish("stop")
	for i in range(4): await process_frame
	var entry: Dictionary = store.load_activity(menu.exercise_page.selected_activity.id)
	check(entry.laps.size() > 5 and entry.laps[0].seconds < 45, "Waiting does not count in the first lap: %.1f" % entry.laps[0].seconds)
	check(menu.exercise_page.report.visible and menu.exercise_page.report.table.get_child_count() == entry.laps.size()+2, "Every lap is in the report")
	menu.exercise_page.report.details.pressed.emit()
	await process_frame
	menu.performance_page.dashboard._open_tab(3)
	check(menu.page == 20 and menu.performance_page.dashboard.find_child("RideLapList", true, false) != null, "Details open the analysis")

func _calculations() -> void:
	var laps := []
	for seconds in [40, 30, 31, 29, 30, 200, 28, 30, 30, 30]: laps.append({"seconds":float(seconds), "tour":seconds == 200})
	var stats := Report.lap_stats(laps)
	check(stats.fastest == 28 and stats.fastest_index == 6 and is_equal_approx(stats.average, 238/8.0), "Roads and the standing start do not blur the averages")
	check(stats.best_4 == 118 and not stats.has("best_10"), "Four laps in a row, not across a tour")
	var ride := {"id":"b", "kind":"free_ride", "venue_id":"gent", "started_unix":200, "control_mode":"trainer", "power_source":"physical", "laps":[{"seconds":20.0}]}
	var slower: Dictionary = ride.merged({"id":"a", "started_unix":100, "laps":[{"seconds":21.0}]}, true)
	var elsewhere: Dictionary = ride.merged({"id":"c", "started_unix":100, "venue_id":"roubaix", "laps":[{"seconds":10.0}]}, true)
	var later: Dictionary = ride.merged({"id":"d", "started_unix":300, "laps":[{"seconds":10.0}]}, true)
	check(Report.new_record(ride, [slower, elsewhere, later, ride]).get("previous") == 21.0, "A record counts per track and from when it was ridden")
	check(Report.new_record(slower.merged({"started_unix":400}, true), [ride]).is_empty(), "A slower lap is no record")
	var samples: Array[Dictionary] = []
	for i in range(101): samples.append({"time_s":float(i), "distance_m":i*10.0, "power_w":200.0})
	var bounds := Fit._lap_bounds(samples, [{"elapsed_s":25.5}, {"elapsed_s":50.0}])
	check(bounds == [Vector2.ZERO, Vector2(25.5, 255), Vector2(50, 500), Vector2(100, 1000)], "FIT laps end on the line and cover the ride: %s" % [bounds])
	check(Fit._lap_bounds(samples, []).size() == 2, "Without laps the ride is one lap")

func _graph() -> void:
	var graph := Graph.new()
	var samples := []
	for i in range(3600):
		samples.append({"time_s":float(i), "power_w":100.0+i%2*100})
		if i%600 == 0: graph.set_samples(samples)
	graph.set_samples(samples)
	check(graph.sums[1].size() <= Graph.MAX_BUCKETS and graph.taken == 3600, "A long ride keeps a limited number of columns")
	check(is_equal_approx(graph.sums[1][3]/graph.weights[1][3], 150.0), "Neighbours are averaged")
	graph.free()
