extends "res://tests/test_sprint_simulations.gd"
## A three-second acceleration into a sustained escape, 2.5 laps from the finish.
## Report physical wheel capture, not just the controller's CHASE label.

func escape(venue_id: String, profile: int, sample: int, kick_w: float, sustained_w: float, strength: float = 100.0) -> void:
	var game = fixture(venue_id, profile, sample, strength)
	var attack_position: float = game.LAP * 0.5
	game.distances.assign([attack_position, attack_position - 2.7])
	game.lane_offsets.fill(1.18); game.x_ai.lane_targets.fill(1.18)
	game.speeds.fill(12.0); game.baseline_speed = 12.0
	game.clock = 20.0
	game.x_ai.has_rolled = true; game.x_ai.prefers_lead = false
	game.x_ai.previous_player_speed = 12.0
	game.draft_strengths[1] = game._draft_target(1)
	var dt := 0.1
	var reaction_s := -1.0
	var capture_s := -1.0
	var stable_seconds := 0.0
	var largest_gap_m := 2.7
	var gap_after_10_s := -1.0
	var peak_w := 0.0
	var healthy := true
	var initial_reserve: float = game.x_ai.wprime[1]
	var reserve_after_10_s := initial_reserve
	var trace: Array[Dictionary] = []
	while not game._all_riders_finished() and game.clock < 350.0:
		var elapsed: float = game.clock - 20.0
		game.watts = kick_w if elapsed < 3.0 else sustained_w
		var capacity: float = game.x_ai.power_limit(1, dt)
		game.clock += dt
		game._advance_race(dt)
		elapsed = game.clock - 20.0
		var gap: float = game.distances[0] - game.distances[1]
		if reaction_s < 0.0 and game.clock <= game.x_ai.react_until: reaction_s = elapsed
		if elapsed <= 10.0 + 0.001:
			largest_gap_m = maxf(largest_gap_m, gap)
			peak_w = maxf(peak_w, game.ai_power_w[1])
			gap_after_10_s = gap
			reserve_after_10_s = game.x_ai.wprime[1]
		var on_wheel: bool = gap >= 1.2 and gap <= 4.0 and game._draft_drag_reduction(1) >= 0.30 and absf(game.speeds[0] - game.speeds[1]) <= 0.35
		stable_seconds = stable_seconds + dt if reaction_s >= 0.0 and elapsed >= reaction_s + 0.3 and on_wheel else 0.0
		if capture_s < 0.0 and stable_seconds >= 1.0 - 0.000001: capture_s = elapsed - stable_seconds + dt
		if elapsed <= 12.0 and roundi(elapsed * 10.0) % 10 == 0:
			trace.append({"s":elapsed,"gap_m":gap,"state":game.x_ai.state,"ai_w":game.ai_power_w[1],"draft_reduction":game._draft_drag_reduction(1),"speed_deficit_mps":game.speeds[0] - game.speeds[1]})
		for i in range(2):
			healthy = healthy and is_finite(game.distances[i]) and is_finite(game.speeds[i]) and game.speeds[i] >= 0.0
			healthy = healthy and game.lane_offsets[i] >= game.LANES[0] - 0.001 and game.lane_offsets[i] <= game.LANES[-1] + 0.001
		if game.finish_times[1] < 0.0: healthy = healthy and game.ai_power_w[1] <= capacity + 0.001
		healthy = healthy and game.x_ai.wprime[1] >= 0.0 and game.x_ai.wprime[1] <= game.x_ai.wmax[1] + 0.001
	var label := "%s profile=%d seed=%d kick=%.0f sustained=%.0f strength=%.0f" % [venue_id, profile, sample, kick_w, sustained_w, strength]
	check(healthy and game._all_riders_finished(), "Complete escape scenario respects real power, reserve, motion and lane limits: " + label)
	if strength == 100.0 and kick_w <= 1200.0:
		check(reaction_s >= 0.0 and reaction_s <= game.x_ai.reaction_seconds + 0.3, "Attack receives a prompt response after the sampled reaction delay: " + label)
		var capture_limit := 12.0 if profile == 1 and kick_w == 1200.0 else 5.0
		check(capture_s >= 0.0 and capture_s <= capture_limit, "Recapture a stable wheel within the physically feasible %.0f-second window: %s" % [capture_limit, label])
		check(reserve_after_10_s < initial_reserve, "The acceleration spends actual reserve: " + label)
	else:
		check(capture_s < 0.0, "An underpowered or impossible chase is allowed to fail: " + label)
	results.append({"venue":venue_id,"profile":profile,"sample":sample,"kick_w":kick_w,"sustained_w":sustained_w,"strength":strength,
		"reaction_s":reaction_s,"stable_wheel_s":capture_s,"max_gap_first_10s_m":largest_gap_m,"gap_at_10s_m":gap_after_10_s,
		"peak_first_10s_w":peak_w,"reserve_spent_first_10s_j":initial_reserve - reserve_after_10_s,"trace":trace})
	game.free()

func run() -> void:
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		for profile in [1, 2, 3]:
			for sample in range(3):
				escape(venue_id, profile, sample, 1000.0, 600.0)
				escape(venue_id, profile, sample, 1200.0, 700.0)
		# Following must remain physically fallible.
		escape(venue_id, 1, 1, 1000.0, 600.0, 40.0)
		escape(venue_id, 1, 1, 3000.0, 3000.0)
		print("SPRINT_WHEEL_VENUE ", venue_id, " races=", results.size())
	var output := OS.get_environment("VELODROME_SPRINT_WHEEL_REPORT")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		check(file != null, "Wheel chase report can be written")
		if file != null: file.store_string(JSON.stringify(results, "\t"))
	print("SPRINT_WHEEL_CHASE races=", results.size(), " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
