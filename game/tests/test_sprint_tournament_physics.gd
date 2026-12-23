extends SceneTree

const Catalog := preload("res://rider_catalog.gd")
const Qualification := preload("res://sprint_tournament/sprint_qualification.gd")
const Qualifier := preload("res://sprint_tournament/qualification_simulation.gd")
const Venues := preload("res://venues/venue_catalog.gd")
const Cues := preload("res://race_lap_cues.gd")
const BroadcastCamera := preload("res://sprint_tournament/sprint_broadcast_camera.gd")

class Race extends "res://main.gd":
	func _ready() -> void: set_physics_process(false)
	func _spawn_peloton() -> void: pass

var failures := 0

func _initialize() -> void: call_deferred("_run")

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	var cfg := ConfigFile.new()
	Catalog.read_config("res://config/riders_config.example.cfg", cfg)
	var riders := [Catalog.entry(cfg, 124, 2), Catalog.entry(cfg, 127, 2)]
	for rider: Dictionary in riders:
		rider.form = 1.0
		rider.reserve = 0.65
	var qualifier := Qualifier.new()
	root.add_child(qualifier)
	var db := Qualification.new()
	db.load_times()
	check(db.basics.get("riders", {}).size() == 62, "Bundled 62-rider reference catalog")
	for venue in Venues.available_ids():
		var result := qualifier.measure(riders[0], venue, "flying_200")
		var base := db.estimate(riders[0], venue, "flying_200", 100.0, Callable())
		check(not base.is_empty() and not result.is_empty(), "Measured and bundled qualification " + venue)
		if not base.is_empty() and not result.is_empty():
			check(roundi(base.seconds * 1000.0) == result.ms, "Deterministic reference " + venue)
			check(result.split_ms > 0 and result.split_ms < result.ms, "Interpolated closing split " + venue)
		check(is_equal_approx(qualifier.distances[0], 200.0), "Exact timed distance " + venue)
		var total := 875.0 if venue == "velodrome" else 3500.0 / 6.0 if venue == "gent" else 1000.0
		check(is_equal_approx(qualifier._training_distance(), total), "Run-up plus timed distance " + venue)
		check(qualifier._at(qualifier._rider_distance(0, 200.0), qualifier.LANES[0]).is_equal_approx(qualifier._at(0.0, qualifier.LANES[0])), "Finish at painted line " + venue)
		if "--calibration" in OS.get_cmdline_user_args():
			_calibrate(venue, cfg, db)
		_check_camera(venue)
		_check_leading_ai(venue, riders)
		var first := _duel(venue, riders, 29, false)
		var second := _duel(venue, riders, 29, true)
		check(not first.is_empty() and first == second, "Stepwise and batched simulation agree " + venue)
		if not first.is_empty():
			print(venue, " H2H ", first.seconds, " seconds ", first.reserves)
	qualifier.free()
	print("Sprint tournament physics: ", failures, " failures")
	quit(1 if failures else 0)

func _check_leading_ai(venue: String, riders: Array) -> void:
	var game := Race.new()
	root.add_child(game)
	game.VenueRuntime.configure(game, Venues.find(venue))
	game.race_mode = game.SPRINT_MODE
	game.sprint_event = {"ai_only": false, "laps": 3, "seed": 5, "inside": riders[1].id, "riders": riders}
	game._configure_peloton()
	var lane: float = game.LANES[0]
	var lanes: Array[float] = [lane, lane]
	var finishes: Array[float] = [-1.0, -1.0]
	var speeds: Array[float] = [9.5, 7.0]
	for state in ["WAIT", "SURPLACE", "SETUP"]:
		game.x_ai.state = state
		game.x_ai.early_positioning = true
		game.x_ai.early_positioning_lane = game.LANES[2]
		for gap in [2.4, 7.0, 12.0]:
			var distances: Array[float] = [35.0 - gap, 35.0]
			game.x_ai._choose_line(distances, speeds, lanes, finishes)
			check(is_equal_approx(game.x_ai.lane_targets[1], lane), "Tournament leader keeps its lane while the opponent approaches")
	var separated: Array[float] = [10.0, 35.0]
	game.x_ai.state = "WAIT"
	game.x_ai._choose_line(separated, speeds, lanes, finishes)
	check(is_equal_approx(game.x_ai.lane_targets[1], lane), "Waiting leader does not open a passing lane")
	game.x_ai.state = "SETUP"
	game.x_ai._choose_line(separated, speeds, lanes, finishes)
	check(game.x_ai.lane_targets[1] > lane, "Free tactical repositioning with an open lead")
	game.free()

func _check_camera(venue: String) -> void:
	var game := Race.new()
	root.add_child(game)
	game.VenueRuntime.configure(game, Venues.find(venue))
	game.distances.assign([0.0, 0.0])
	for i in 2:
		var bike := Node3D.new()
		game.add_child(bike)
		game.bikes.append(bike)
	for sample in 48:
		var progress: float = game.LAP * float(sample) / 48.0
		game.distances.assign([progress, progress - 1.5])
		for i in 2:
			game.bikes[i].position = game._at(game.distances[i], game.LANES[i])
		for shot in BroadcastCamera.SHOTS.size():
			var pose := BroadcastCamera.shot_pose(game, float(shot) * 7.0, false)
			var offset: Vector3 = BroadcastCamera.SHOTS[shot]
			var source: Vector3 = game._at(progress + offset.x, offset.y)
			check(Vector2(pose.position.x, pose.position.z).is_equal_approx(Vector2(source.x, source.z)), "Shot stays in the infield " + venue)
			check(pose.position.y >= game._at(progress, game.TRACK_OUTER_EDGE).y + 1.59, "Camera clears the target banking " + venue)
	game.free()

func _calibrate(venue: String, cfg: ConfigFile, db: Qualification) -> void:
	var scenarios := [[124, 127], [154, 155], [100, 124], [108, 126], [154, 141], [125, 122]]
	for i in scenarios.size():
		var pair: Array = scenarios[i]
		var strength: float = [40.0, 80.0, 120.0, 100.0, 80.0, 100.0][i]
		var field := [Catalog.entry(cfg, pair[0], 2), Catalog.entry(cfg, pair[1], 2)]
		var input := []
		for j in range(2):
			field[j].form = 0.9875 + j * 0.025
			field[j].reserve = [0.20, 0.75, 0.60, 0.38, 0.88, 0.70][(i + j) % 6]
			var qualified := db.estimate(field[j], venue, "flying_200", strength, Callable())
			input.append([field[j].id, qualified.get("seconds"), field[j].cp_w, field[j].max_power_w, field[j].w_prime_j, field[j].reserve])
		var actual := _duel(venue, field, 29 + i, true, strength)
		check(not actual.is_empty(), "Calibration duel reaches the finish")
		print("SPRINT_CALIBRATION ", JSON.stringify({"venue": venue, "strength": strength, "riders": input, "actual": actual}))

func _duel(venue: String, riders: Array, seed: int, batched: bool, strength: float = 100.0) -> Dictionary:
	var game := Race.new()
	root.add_child(game)
	game.VenueRuntime.configure(game, Venues.find(venue))
	game.race_mode = game.SPRINT_MODE
	game.ai_difficulty = strength
	game.sprint_event = {"ai_only": true, "laps": 2 if venue == "roubaix" else 3,
		"seed": seed, "inside": riders[1].id, "riders": riders}
	game._configure_peloton()
	game.start_state = "RACING"
	check(game.lane_offsets[1] < game.lane_offsets[0], "Stored inside lane allocated")
	var before := game.sprint_first_ai.wprime[1]
	var start := Time.get_ticks_msec()
	while not game._all_riders_finished() and game.clock < 300.0:
		for _i in range(24 if batched else 1):
			if game._all_riders_finished(): break
			game.watts = 0.0 if batched else 1300.0
			game.clock += 1.0 / 60.0
			game._advance_race(1.0 / 60.0)
	var result := {}
	if game._all_riders_finished():
		check(game.sprint_first_ai.wprime[1] < before, "Rider zero draws from its own physical reserve")
		result = game.sprint_controller._race_result(game, "simulated")
		check(game.lap_times[0].size() == (2 if venue == "roubaix" else 3), "Correct sprint lap count")
	print(venue, " fixed step CPU ms ", Time.get_ticks_msec() - start)
	game.free()
	return result
