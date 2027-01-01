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
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		for with_leadout in [false, true]:
			test_race(venue_id, with_leadout, true)
		test_race(venue_id, true, true, true, 1200.0)
	test_race("gent", true, false)
	test_race("gent", true, true, false)
	test_race("gent", true, true, true, 850.0)
	test_race("velodrome", true, true, true, 250.0)
	test_draft()
	test_sling_timing()
	await test_menu()
	await create_timer(0.1).timeout
	DirAccess.remove_absolute(record_path)
	print("Flying lap: %d failures" % failures)
	quit(0 if failures == 0 else 1)

func test_race(venue_id: String, with_leadout: bool, take_exchange: bool, release_on_cue: bool = true, watts: float = 450.0) -> void:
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
	race.watts = watts
	var run_up = race.flying_start
	var leadout := race.flying_lap_leadout
	var pressed := false
	var released := false
	var previous_distance := 0.0
	var next_sample := 0.0
	var green_elapsed := 0.0
	var saw_receiver_in_the_wheel := false
	var approached_from_the_wheel := true
	var previous_gap := -leadout.WHEEL_GAP_M
	var kept_moving_forward := true
	var alongside_peak := 0.0
	var largest_drop := 0.0
	var measuring_pace := false
	while race.start_state == "RUN_UP" and run_up.elapsed < 150.0:
		if with_leadout and not leadout.handoff_done:
			measuring_pace = measuring_pace or leadout.madison.can_grab
			if measuring_pace:
				alongside_peak = maxf(alongside_peak, leadout.speeds[1])
				largest_drop = maxf(largest_drop, alongside_peak - leadout.speeds[1])
			var gap := leadout.distances[1] - leadout.distances[0]
			kept_moving_forward = kept_moving_forward and gap >= previous_gap - 0.00001
			previous_gap = gap
		if with_leadout and not pressed:
			var gap := leadout.distances[1] - leadout.distances[0]
			if not leadout.exchange_approach_started():
				saw_receiver_in_the_wheel = saw_receiver_in_the_wheel or is_equal_approx(gap, -leadout.WHEEL_GAP_M)
			if not leadout.madison.can_grab and green_elapsed == 0.0 and not leadout.handoff_done:
				approached_from_the_wheel = approached_from_the_wheel and gap < 0.0
			if leadout.madison.can_grab:
				check(leadout.bend_exit_m - leadout.distances[0] >= leadout.MIN_HOLD_BEFORE_EXIT_M, "The green grab window leaves time to hold before release")
				green_elapsed += DT
			else:
				green_elapsed = 0.0
			if take_exchange and green_elapsed >= 1.5:
				race._keyboard_race_action("madison_grab")
				pressed = true
		if pressed and release_on_cue and not released and leadout.distances[0] >= leadout.bend_exit_m:
			check(leadout.controls_leadout() and leadout.release_distance < 0.0, "Holding the hand does not trigger an automatic hand-sling")
			var giver_before := leadout.speeds[0]
			var receiver_before := leadout.speeds[1]
			check(receiver_before > giver_before, "The receiver is already faster before the release")
			leadout.grab_button("keyboard", false)
			var received := leadout.speeds[1] ** 2.0 - receiver_before ** 2.0
			var donated := giver_before ** 2.0 - leadout.speeds[0] ** 2.0
			check(received > 0.0 and is_equal_approx(received, donated), "The release transfers kinetic energy from the lead-out")
			check(is_equal_approx(received / (giver_before ** 2.0), leadout.SLING_ENERGY_FRACTION * leadout.madison.efficiency), "Timing determines the share of the lead-out's energy transferred")
			released = true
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
		check(pressed == take_exchange, "The green grab window allows a 1.5-second reaction at %.0f W on %s" % [watts, venue_id])
		check(kept_moving_forward, "The receiver never slides back relative to the lead-out during the exchange")
		if released:
			if watts == 250.0:
				check(largest_drop < 0.1, "The player holds their speed before and after the grab at steady 250 W")
			check(saw_receiver_in_the_wheel and approached_from_the_wheel, "The receiver starts behind and moves alongside once")
			check(absf(leadout.release_distance - leadout.bend_exit_m) < 0.5 and leadout.madison.efficiency > 0.0, "Releasing at the bend exit transfers speed at " + venue_id)
			check(leadout.madison.release_reason == "player", "The actual release input triggers the hand-sling")
		elif take_exchange:
			check(leadout.madison.release_reason == "max_hold" and leadout.madison.efficiency == 0.0, "Holding beyond the release window gives no boost")
		else:
			check(leadout.release_distance < 0.0, "A missed exchange lets the race continue without a hand-sling")
		check(race._draft_drag_reduction(0) == 0.0, "Slipstream ends before the timed lap")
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
	check(best > 0.0 and best <= race.finish_times[0] + 0.000001, "Completed lap updates its venue and start option record")
	check(not race.flying_lap_records.record(venue_id, with_leadout, best + 1.0), "A slower attempt preserves the record")
	race.free()

func test_sling_timing() -> void:
	var race := Model.new()
	root.add_child(race)
	race.race_mode = race.FLYING_LAP_MODE
	race.race_laps = 1
	race.flying_lap_with_leadout = true
	race._configure_peloton()
	race._prepare_flying_lap()
	race._begin_riding()
	var leadout := race.flying_lap_leadout
	var prior := Vector2.ZERO
	for receiver_speed in [13.0, 14.0, 17.0]:
		leadout.prepare(race)
		var grab_at := leadout.bend_exit_m - 20.0
		leadout.distances.assign([grab_at, grab_at - 0.25])
		leadout.lane_offsets.assign([leadout.GIVER_LANE, leadout.RECEIVER_LANE])
		leadout.speeds.assign([13.0, receiver_speed])
		var exchange := leadout.madison
		exchange.step(leadout, DT)
		check(exchange.can_grab, "The rider can grab while alongside at matching or higher speed")
		leadout.grab_button("keyboard", true)
		exchange.step(leadout, exchange.grab_seconds)
		exchange.step(leadout, DT, exchange.peak_t)
		leadout.grab_button("keyboard", false)
		var outcome := Vector2(exchange.efficiency, leadout.speeds[1] ** 2.0 - receiver_speed ** 2.0)
		check(outcome.x > 0.0 and outcome.y > 0.0, "A timed release produces a boost")
		if prior != Vector2.ZERO:
			check(outcome.is_equal_approx(prior), "Identical timing transfers the same energy at different closing speeds")
		prior = outcome
	race.free()

func test_draft() -> void:
	var race := Model.new()
	root.add_child(race)
	race.race_mode = race.FLYING_LAP_MODE
	race.race_laps = 1
	race.flying_lap_with_leadout = true
	race._configure_peloton()
	race._prepare_flying_lap()
	race._begin_riding()
	var leadout := race.flying_lap_leadout
	race.watts = 350.0
	race.player_lane = 0
	for tick in range(900):
		race.flying_start.step(race, DT)
	check(is_equal_approx(leadout.lane_offsets[0], race.LANES[0]) and leadout.lane_offsets[1] == leadout.lane_offsets[0], "The race rider tracks the lead-out across lanes")
	var speed := leadout.speeds[0]
	var expected_reduction := race._single_wheel_drag_reduction(leadout.WHEEL_GAP_M, 0.0) * race._race_draft_speed_factor(speed)
	var air_drag := race.LEGACY_AIR_DRAG * speed * speed
	var expected_power := race.watts / (1.0 - expected_reduction * air_drag / (air_drag + race.LEGACY_ROLLING_FORCE_N))
	race.flying_start.step(race, DT)
	check(is_equal_approx(race._draft_drag_reduction(0), expected_reduction), "In the wheel, draft matches an ordinary race at the same gap and speed")
	check(is_equal_approx(leadout.leader_power_w, expected_power) and leadout.leader_power_w > race.watts, "Lead-out watts recover the power saved by riding in the draft")
	var unassisted_speed := race._next_speed(speed, race.watts, DT)
	check(leadout.speeds[1] > unassisted_speed, "The race rider goes faster at the same power")
	race.watts = 0.0
	race.flying_start.step(race, DT)
	check(leadout.leader_power_w == 0.0, "Draft cannot generate leader power when the player coasts")
	race.free()

func record_telemetry(race: Model, next_sample: float) -> void:
	if not race.trainer_seen or race._training_seconds() < next_sample:
		return
	race._process_bridge_packet({"type": "telemetry", "valid": true, "power_w": race.watts, "speed_kmh": 45.0, "sample_id": roundi(next_sample * 5.0)})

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
	check(race.player_appearance.save_choices("default", "default", "doorzichtig") == OK, "Save the default avatar before starting")
	menu.start_button.pressed.emit()
	race.broadcast_intro.finish()
	race._begin_riding()
	check(race.start_state == "RUN_UP" and race.flying_lap_leadout.controls_leadout(), "Race starts in lead-out control")
	var race_lane := race.lane_offsets[0]
	race._steer_player(-1)
	race.flying_start.step(race, DT)
	check(race.flying_lap_leadout.lane_offsets[0] < race_lane and race.lane_offsets[0] == race.flying_lap_leadout.lane_offsets[0], "Steering the lead-out also moves the following rider")
	var leadout := race.flying_lap_leadout
	var player: Node = race.bikes[0].get_child(0)
	var teammate: Node = leadout.leadout.get_child(0)
	check(teammate.get_meta("appearance_profile") == player.get_meta("rider_index") and teammate.visor == player.visor, "The lead-out starts in the same default colours and visor")
	check(race.player_appearance.save_choices("portugal", "white", "donker") == OK, "Save the new avatar during the run-up")
	race.apply_player_appearance()
	check(teammate.skinsuit_png == player.skinsuit_png and teammate.skinsuit_png.ends_with("portugal/skinsuit.png"), "A live suit change applies to the lead-out")
	check(teammate.helmet_png == player.helmet_png and teammate.visor == "donker", "A live helmet and visor change applies to the lead-out")

	# The lead-out is in a bend while the follower is still upright.
	leadout.speeds[0] = 14.0
	leadout.distances[0] = race.LAP * 0.25
	var previous_camera_mode := race.camera_mode
	race.camera_mode = 2
	for frame in range(40):
		race._update_visuals(DT)
	var corner_roll := leadout.leadout.rotation.z
	check(corner_roll < 0.0 and is_zero_approx(race.visual_rolls[0]), "The lead-out leans into the bend independently of the follower")
	var view := -race.camera.global_basis.z
	var frame_up := leadout.leadout.global_basis.y
	var projected_up := (frame_up - view * frame_up.dot(view)).normalized()
	check(race.camera.global_basis.y.dot(projected_up) > 0.999, "The first-person camera follows the lead-out's lean")
	leadout.distances[0] = 0.0
	race._update_visuals(DT)
	check(absf(leadout.leadout.rotation.z) < absf(corner_roll), "The lead-out straightens on the straight")
	race.camera_mode = previous_camera_mode

	# Start the exchange approach from the outside edge to exercise automatic positioning.
	race.player_lane = race.LANES.size() - 1
	leadout.lane_offsets.fill(race.LANES[-1])
	leadout.distances.assign([leadout.grab_m - 80.0, leadout.grab_m - 80.0 - leadout.WHEEL_GAP_M])
	leadout.speeds.fill(14.0)
	var grabbed := false
	var released := false
	var rendered_exchange := false
	var showed_grab_window := false
	var showed_release_score := false
	var smooth_approach := true
	var held_contact := true
	var grab_gap := 0.0
	var grab_window := Vector2.ZERO
	var grab_marker := 0.0
	var same_grab_zone := true
	var leadout_stays_inside := true
	var green_elapsed := 0.0
	for frame in range(1200):
		if race.start_state != "RUN_UP": break
		var exchange_hud = race.race_overlay.madison_exchange
		if exchange_hud.visible and grabbed and not released:
			var state: Dictionary = exchange_hud.state
			same_grab_zone = same_grab_zone and Vector2(state.grab_left, state.grab_right) == grab_window
			same_grab_zone = same_grab_zone and state.approach_t == grab_marker and not state.has("release_window")
		green_elapsed = green_elapsed + DT if leadout.madison.can_grab else 0.0
		if green_elapsed >= 1.5 and not grabbed:
			showed_grab_window = exchange_hud.visible and exchange_hud.show_slider and exchange_hud.state.can_grab
			var key: String = race.keyboard_mapping.caption(race._keyboard_profile(), "madison_grab")
			check(exchange_hud.hint.text.contains(String(TranslationServer.translate("FLYING_LAP_GRAB")) % (key + " / Ride A")), "The grab prompt tells the player to hold")
			grab_window = Vector2(exchange_hud.state.grab_left, exchange_hud.state.grab_right)
			grab_marker = exchange_hud.state.approach_t
			grab_gap = leadout.distances[1] - leadout.distances[0]
			race._ride_raw_button({"source_button": "A", "pressed": true}, false)
			grabbed = true
			check(is_equal_approx(leadout.lane_offsets[0], leadout.GIVER_LANE) and is_equal_approx(leadout.lane_offsets[1], leadout.RECEIVER_LANE), "Automatic positioning finds a valid exchange from the outside lane")
			check(race._draft_drag_reduction(0) == 0.0, "Riders are out of the slipstream at the exchange")
		if grabbed and not released and leadout.distances[0] >= leadout.bend_exit_m:
			var state: Dictionary = exchange_hud.state
			var release_hint := String(TranslationServer.translate("MADISON_RELEASE_S_SCORE_D_100")) % [state.grab_key, roundi(state.score)]
			showed_release_score = exchange_hud.visible and exchange_hud.show_slider and state.efficiency > 0.0 and exchange_hud.hint.text.contains(release_hint)
			race._ride_raw_button({"source_button": "A", "pressed": false}, false)
			released = true
		if leadout.handoff_done:
			race._steer_player(-1)
		var previous_receiver := leadout.distances[1]
		race._physics_process(DT)
		var travelled := leadout.distances[1] - previous_receiver
		smooth_approach = smooth_approach and travelled >= 0.0 and travelled < 0.6
		if leadout.handoff_done:
			leadout_stays_inside = leadout_stays_inside and leadout.lane_offsets[0] <= leadout.GIVER_LANE
		if leadout.madison.phase in [leadout.Exchange.Phase.GRAB, leadout.Exchange.Phase.SLING]:
			var gap := leadout.distances[1] - leadout.distances[0]
			held_contact = held_contact and gap >= grab_gap - 0.001 and gap <= leadout.RECEIVER_RELEASE_LEAD_M
		rendered_exchange = rendered_exchange or is_instance_valid(leadout.animation.rig_g)
	check(grabbed and released and rendered_exchange and leadout.madison.efficiency > 0.0, "Ride A starts and releases the animated hand-sling")
	check(showed_grab_window and showed_release_score and same_grab_zone, "The same Madison bar keeps one grab zone and shows the release score while holding")
	check(smooth_approach and held_contact, "The receiver rolls ahead smoothly while keeping the hand in reach")
	check(leadout_stays_inside and leadout.lane_offsets[0] < leadout.GIVER_LANE, "The lead-out peels away on the inside after release")
	check(leadout.leadout.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_ON, "The lead-out interpolates between physics ticks just like the player")
	check(not race.race_overlay.madison_exchange.visible, "The timing bar hides at the start of the timed lap")
	check(race.lane_offsets[0] < leadout.RECEIVER_LANE and not leadout.leadout.visible, "Steering after the exchange affects the race rider and the lead-out leaves")
	check(race.start_state == "RACING" and race.race_overlay.signals.last_lap_announced, "The bell rings at the timed start")
	race._restart_same_race()
	check(race.flying_lap_leadout.controls_leadout() and not race.race_overlay.signals.last_lap_announced, "Restart restores the lead-out and resets the bell")
	var restarted_teammate: Node = leadout.leadout.get_child(0)
	check(restarted_teammate.skinsuit_png.ends_with("portugal/skinsuit.png") and restarted_teammate.helmet_png.ends_with("denmark/helmet.png") and restarted_teammate.visor == "donker", "The respawned lead-out wears the current outfit")
	race.free()
