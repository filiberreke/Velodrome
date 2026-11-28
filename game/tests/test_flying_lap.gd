extends SceneTree

class Model extends "res://main.gd":
	func _ready() -> void: set_physics_process(false)
	func _spawn_peloton() -> void: pass
	func _take_finish_photo(_winner: int) -> void: pass
	func _save_recording(_reason: String) -> void: pass

class Screen extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return OK
	func _save_recording(_reason: String) -> void: pass

const DT := 1.0 / 60.0
const RECORD_PATH := "user://flying_lap_test.cfg"
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func run() -> void:
	var record_path := ProjectSettings.globalize_path(RECORD_PATH)
	DirAccess.remove_absolute(record_path)
	for venue_id in ["velodrome", "gent", "roubaix"]:
		for with_leadout in [false, true]:
			test_race(venue_id, with_leadout, true)
	test_race("gent", true, false)
	await test_menu()
	DirAccess.remove_absolute(record_path)
	print("Flying lap: %d failures" % failures)
	quit(0 if failures == 0 else 1)

func test_race(venue_id: String, with_leadout: bool, take_exchange: bool) -> void:
	var race := Model.new()
	root.add_child(race)
	race.VenueRuntime.configure(race, race.VenueCatalog.resolved(venue_id))
	race.race_mode = race.FLYING_LAP_MODE
	race.race_laps = 1
	race.flying_lap_with_leadout = with_leadout
	race.flying_lap_records.path = RECORD_PATH
	race._configure_peloton()
	race._prepare_flying_lap()
	race.trainer_seen = with_leadout
	race._begin_riding()
	race.watts = 450.0
	var run_up = race.flying_start
	var leadout := race.flying_lap_leadout
	var pressed := false
	var previous_distance := 0.0
	var next_sample := 0.0
	while race.start_state == "RUN_UP" and run_up.elapsed < 150.0:
		if with_leadout and take_exchange and not pressed and leadout.madison.can_grab:
			race._keyboard_race_action("madison_grab")
			pressed = true
		record_telemetry(race, next_sample)
		if race._training_seconds() >= next_sample: next_sample += 0.2
		run_up.step(race, DT)
		var distance := race._training_distance()
		if distance + 0.000001 < previous_distance:
			check(false, "Run-up distance stays monotonic at " + venue_id)
			break
		previous_distance = distance
		if race.start_state == "RUN_UP" and race.clock != 0.0:
			check(false, "Run-up leaves the race clock at zero")
			break
	check(race.start_state == "RACING" and absf(run_up.distance_offset - 500.0) < 0.001, "500 m run-up enters timed lap at " + venue_id)
	check(race.clock <= DT and race.pursuit_half_crossings[0].is_empty(), "Race clock and splits begin at the bell")
	if with_leadout:
		check(leadout.handoff_done and race.rider_count == 1, "Only the race rider is timed")
		check(pressed == take_exchange, "The Madison input window is available during the approach")
		if take_exchange:
			check(absf(leadout.release_distance - leadout.bend_exit_m) < 0.35 and leadout.madison.efficiency > 0.0, "The hand-sling transfers speed at the bend exit at " + venue_id)
		else:
			check(leadout.release_distance < 0.0, "A missed exchange lets the race continue without a hand-sling")
	while not race.finished and race.clock < 150.0:
		record_telemetry(race, next_sample)
		if race._training_seconds() >= next_sample: next_sample += 0.2
		race.clock += DT
		race._update_race(DT)
	check(race.finished and race.lap_times[0].size() == 1 and race.pursuit_half_crossings[0].size() == 2, "Exactly one lap and two half-lap splits are timed at " + venue_id)
	var samples: Array[Dictionary] = race._player_activity_samples()
	check(samples.size() >= 2 and is_zero_approx(float(samples[0].distance_m)), "Activity starts at the beginning of the run-up")
	check(is_equal_approx(float(samples[-1].distance_m), 500.0 + race.LAP), "Activity records the full distance including the finish")
	check(is_equal_approx(float(samples[-1].time_s), run_up.elapsed + race.finish_times[0]), "Activity includes the run-up and timed lap")
	var best := race.flying_lap_records.best(venue_id, with_leadout)
	check(best > 0.0 and best <= race.finish_times[0], "Completed lap updates its venue and start option record")
	check(not race.flying_lap_records.record(venue_id, with_leadout, best + 1.0), "A slower attempt preserves the record")
	race.free()

func record_telemetry(race: Model, next_sample: float) -> void:
	if not race.trainer_seen or race._training_seconds() < next_sample:
		return
	race._process_bridge_packet({"type": "telemetry", "valid": true, "power_w": 450.0, "speed_kmh": 45.0, "sample_id": roundi(next_sample * 5.0)})

func test_menu() -> void:
	var race := Screen.new()
	race.flying_lap_records.path = RECORD_PATH
	root.add_child(race)
	race.set_physics_process(false)
	await process_frame
	var menu = race.setup_panel
	menu.show_choices()
	menu.cards[menu.FLYING_LAP_INDEX].pressed.emit()
	menu.select_venue("gent")
	var gent_solo := race.flying_lap_records.best("gent", false)
	var gent_leadout := race.flying_lap_records.best("gent", true)
	check(menu.flying_lap_record_label.text.contains("%.3f" % gent_solo), "Venue selection shows the solo track record")
	menu.flying_lap_variant.select(1)
	menu.flying_lap_variant.item_selected.emit(1)
	check(menu.flying_lap_record_label.text.contains("%.3f" % gent_leadout), "Lead-out has its own track record")
	menu.select_venue("roubaix")
	check(menu.flying_lap_record_label.text.contains("%.3f" % race.flying_lap_records.best("roubaix", true)), "Switching venues replaces the displayed record")
	menu.start_button.pressed.emit()
	race.broadcast_intro.finish()
	race._begin_riding()
	check(race.start_state == "RUN_UP" and race.flying_lap_leadout.controls_leadout(), "Race starts in lead-out control")
	var race_lane := race.lane_offsets[0]
	race._steer_player(-1)
	race.flying_start.step(race, DT)
	check(race.flying_lap_leadout.lane_offsets[0] < race_lane and race.lane_offsets[0] == race_lane, "Steering before the exchange affects the lead-out")
	var leadout := race.flying_lap_leadout
	race.player_lane = race.LANES.find(leadout.GIVER_LANE)
	leadout.distances.assign([leadout.grab_m - 80.0, leadout.grab_m - 83.0])
	leadout.speeds.fill(14.0)
	var grabbed := false
	var rendered_exchange := false
	for frame in range(1200):
		if race.start_state != "RUN_UP": break
		if leadout.madison.can_grab and not grabbed:
			race._ride_raw_button({"source_button": "A", "pressed": true}, false)
			grabbed = true
		if leadout.handoff_done:
			race._steer_player(-1)
		race.flying_start.step(race, DT)
		race._update_visuals(DT)
		rendered_exchange = rendered_exchange or is_instance_valid(leadout.animation.rig_g)
	check(grabbed and rendered_exchange and leadout.madison.efficiency > 0.0, "Ride A starts the animated hand-sling")
	check(race.lane_offsets[0] < leadout.RECEIVER_LANE and not leadout.leadout.visible, "Steering after the exchange affects the race rider and the lead-out leaves")
	check(race.start_state == "RACING" and race.race_overlay.signals.last_lap_announced, "The bell rings at the timed start")
	race._restart_same_race()
	check(race.flying_lap_leadout.controls_leadout() and not race.race_overlay.signals.last_lap_announced, "Restart restores the lead-out and resets the bell")
	race.free()
