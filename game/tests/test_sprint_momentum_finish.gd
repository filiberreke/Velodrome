extends "res://tests/test_sprint_simulations.gd"
var momentum_results: Array[Dictionary] = []

func arriving(venue_id: String, low_reserve: bool, remaining: float) -> void:
	var game = fixture(venue_id, 3, 1, 80.0)
	var line: float = game._race_length()
	game.distances.assign([line - remaining, line - remaining - 10.0])
	game.speeds.assign([11.0, 13.8]); game.baseline_speed = 11.0
	game.lane_offsets.assign([2.38, 1.18]); game.player_lane = 2
	game.x_ai.lane_targets.assign([2.38, 1.18]); game.x_ai.wheel_chase_active = true
	if low_reserve: game.x_ai.wprime[1] = 0.0
	game.clock = 60.0
	var committed_at := -1.0; var passed_at := -1.0
	var minimum_speed := 13.8
	var intentional_coast_s := 0.0
	var healthy := true
	while not game._all_riders_finished() and game.clock < 120.0:
		game.watts = 350.0
		var capacity: float = game.x_ai.power_limit(1, 0.1)
		var hold_power: float = game.SprintAI.road_power(game.speeds[1], 1.0) / game.SprintAI.DRIVETRAIN
		game.clock += 0.1; game._advance_race(0.1)
		var elapsed: float = game.clock - 60.0
		var momentum_active: bool = game.x_ai.get("momentum_finish_active") == true
		if momentum_active and committed_at < 0.0: committed_at = elapsed
		if game.distances[1] > game.distances[0] and passed_at < 0.0: passed_at = elapsed
		if passed_at < 0.0:
			minimum_speed = minf(minimum_speed, game.speeds[1])
			if game.ai_power_w[1] < minf(hold_power, capacity) * 0.95: intentional_coast_s += 0.1
		if game.finish_times[1] < 0.0: healthy = healthy and game.ai_power_w[1] <= capacity + 0.001
		healthy = healthy and game.x_ai.wprime[1] >= 0.0 and is_finite(game.speeds[1])
		if low_reserve and elapsed <= 0.5:
			check(not momentum_active, "An exhausted rider cannot promise an unsheltered high-speed finish")
	check(healthy and game._all_riders_finished(), "Momentum scenario completes within real physical limits")
	if not low_reserve:
		check(committed_at >= 0.0 and committed_at <= 0.2, "Arriving fast in a free corridor commits immediately instead of waiting for a later sprint cue")
		check(passed_at >= 0.0 and passed_at <= 6.0, "Use the closing speed to pass the player round the outside")
		check(intentional_coast_s <= 0.1 and minimum_speed >= 13.0, "Keep driving the arrival speed instead of coasting to the wheel; allow real slope losses")
	momentum_results.append({"venue":venue_id,"remaining_m":remaining,"low_reserve":low_reserve,"committed_s":committed_at,"passed_s":passed_at,"minimum_arrival_speed_mps":minimum_speed,"intentional_coast_s":intentional_coast_s})
	game.free()

func full_race(venue_id: String) -> void:
	var game = fixture(venue_id, 3, 1, 80.0)
	var healthy := true; var opened := false
	while not game._all_riders_finished() and game.clock < 350.0:
		game.watts = 200.0 if game.distances[0] < game.LAP else 350.0
		if game.distances[0] >= game._race_length() - 100.0:
			game.player_lane = 2; opened = true
		var capacity: float = game.x_ai.power_limit(1, 0.1)
		game.clock += 0.1; game._advance_race(0.1)
		if game.finish_times[1] < 0.0: healthy = healthy and game.ai_power_w[1] <= capacity + 0.001
		healthy = healthy and game.x_ai.wprime[1] >= 0.0
	check(opened and healthy and game._all_riders_finished(), "Standing race with a 350 W attack two laps out and real steering at 100 m completes")
	game.free()

func run() -> void:
	var ai := SprintAI.new()
	ai.reset([0, 3], [1.0, 1.0], [1.18, 1.18])
	check(not ai._can_finish_from_momentum(100.0, 2.0, [650.0, 648.0], [11.0, 14.0], [1.18, 1.18], [-1.0, -1.0]), "Enough energy cannot justify cutting through an occupied passing corridor")
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		for remaining in [100.0, 150.0]: arriving(venue_id, false, remaining)
		arriving(venue_id, true, 100.0)
		full_race(venue_id)
	print("SPRINT_MOMENTUM_RESULTS ", JSON.stringify(momentum_results))
	print("SPRINT_MOMENTUM races=12 checks=",checks," failures=",failures)
	quit(0 if failures == 0 else 1)
