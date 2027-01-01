extends SceneTree
class Screen extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
	func _capture_player_demo_fit_sample(_force: bool = false) -> void: pass
const Coach := preload("res://coach_visual.gd")
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func _initialize() -> void: call_deferred("run")

func check_place(game, coach: Node3D, label: String) -> void:
	var at := Coach.spot(game)
	check(absf(at - game.OPPOSITE_STRAIGHT_GATE_M) < game.STRAIGHT * 0.5, label + ": on the straight opposite the finish")
	if game.venue.id == "velodrome": check(preload("res://infield_layout.gd").coach_gate(Vector3(-12.0, 0, coach.position.z)), label + ": at the staff passage between the boxes")
	var beside: Vector3 = game._at(at, 0.0)
	beside.y = 0.0
	check(absf(coach.position.distance_to(beside) - 1.0) < 0.03, label + ": coach stands beside the track")
	var forward: Vector3 = game._direction(at, 0.0)
	check(coach.basis.z.dot(forward) < -0.8, label + ": board faces the oncoming rider")
	var outward: Vector3 = (game._at(at, 0.5) - beside)
	outward.y = 0.0
	outward = outward.normalized()
	for x in [-1.0, 1.0]:
		var corner: Vector3 = coach.transform * (Coach.SCREEN_CENTER + Vector3(x * Coach.SCREEN_SIZE.x * 0.5, 0, 0))
		check((corner - beside).dot(outward) < 0.0, label + ": board never sticks out over the riding surface")

func run() -> void:
	TranslationServer.set_locale("nl")
	check(Coach.lap_text(18.44) == "18.4" and Coach.lap_text(99.96) == "1:40.0" and Coach.clock_text(59.97) == "1:00.0", "Times never show 60 seconds")
	var game := Screen.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		game._set_menu_visible(false)
		check(game._use_venue(venue_id), "Venue " + venue_id)
		for mode in [4, 5, 7, 9, 12]:
			game.race_mode = mode
			game.race_laps = 4
			game._configure_peloton()
			game._update_visuals(0.0)
			check(game.race_coach.coach == null, "No coach before the race is opened")
			game.start_state = "WAIT_STOP"
			game._update_visuals(0.0)
			var coach = game.race_coach.coach
			var label := "%s mode %d" % [venue_id, mode]
			check(coach != null and coach.visible, label + ": coach present")
			check_place(game, coach, label)
			check(coach.main_label.text.is_empty(), label + ": empty board before the first lap")
			game.start_state = "RACING"
			if mode == 12: game.finish_times[0] = 10.52
			else:
				game.clock = 18.44
				game._register_lap_crossings(0, game.LAP - 0.5, 0.5, 0.02)
			game._update_visuals(0.0)
			check(coach.main_label.text == ("10.5" if mode == 12 else "18.4"), label + ": last lap on the board, got " + coach.main_label.text)
			if mode != 12:
				game.clock = 35.0
				game._register_lap_crossings(0, game.LAP * 2.0 - 0.5, 0.5, 0.02)
				game._update_visuals(0.0)
				check(coach.main_label.text == "16.6" and coach.small_label.text == "0:35.0", label + ": lap and total are updated")
			game.start_state = "SETUP"
		game.race_mode = 0
		game.rider_count = 4
		game._configure_peloton()
		game.start_state = "RACING"
		game._update_visuals(0.0)
		check(game.race_coach.coach == null, "No coach in bunch races")
		game.start_state = "SETUP"
		game._set_menu_visible(true)
		var menu = game.setup_panel
		menu.venue_id = venue_id
		menu.ftp_page.set_process(false)
		# FTP test: 36 km/h on the trainer, constant speed on the lowest lane.
		menu.show_ftp()
		var packet := {"type":"telemetry", "valid":true, "power_w":200.0, "speed_kmh":36.0, "cadence_rpm":85.0, "sample_id":1, "power_sample_id":1, "power_age_s":0.0, "gear":4}
		game._process_bridge_packet(packet)
		menu.ftp_page.begin()
		var scene = game.training_environment
		check(scene.active and scene.coach.is_visible_in_tree(), venue_id + ": coach at the FTP test")
		check_place(game, scene.coach, venue_id + " FTP")
		check(scene.coach.main_label.text == "ALLEZ!", "Encouragement until the first lap time")
		var seconds := 0.0
		var sample := 1
		while scene.distance < scene.start_distance + game.LAP + 1.0 and seconds < 120.0:
			sample += 1
			packet.sample_id = sample; packet.power_sample_id = sample
			game._process_bridge_packet(packet)
			scene.advance(0.05)
			seconds += 0.05
		check(scene.coach.laps == 1 and absf(scene.coach.last_lap_s - seconds) < 0.25, venue_id + ": measured FTP lap on the board")
		check(scene.coach.main_label.text == Coach.lap_text(scene.coach.last_lap_s) and scene.coach.small_label.text == "KOM OP!", "Lap time with encouragement")
		menu.ftp_page.leave()
		check(not scene.coach.is_visible_in_tree(), "Coach leaves with the training")
		game.trainer_seen = false
		for kind in ["free_ride", "flying_start", "take_lap"]:
			menu.show_piste_exercise(kind)
			menu.exercise_page.begin()
			var exercise = game.exercise_training_environment
			check(exercise != null and exercise.active and exercise.coach.is_visible_in_tree(), venue_id + " " + kind + ": coach present")
			if exercise == null or not exercise.active: continue
			check_place(game, exercise.coach, venue_id + " " + kind)
			check(exercise.coach.laps == 0 and exercise.coach.main_label.text == "ALLEZ!", kind + ": every session starts afresh")
			if kind == "free_ride":
				for i in range(4000):
					exercise.advance(0.05)
					if exercise.session.laps.size() >= 2: break
				check(exercise.coach.laps == 2 and absf(exercise.coach.last_lap_s - float(exercise.session.laps[-1].seconds)) < 0.02, venue_id + ": board equals the lap times in the HUD")
			menu.exercise_page.leave()
	game.free()
	print("COACH failures=", failures)
	quit(0 if failures == 0 else 1)
