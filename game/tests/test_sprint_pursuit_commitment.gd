extends "res://tests/test_sprint_simulations.gd"
## Verify the entire chase, not merely its first one-second wheel contact.
var pursuit_results: Array[Dictionary] = []

func race_case(venue_id: String, strength: float, sample: int, rolling_gap: float = -1.0, sustained_attack: bool = false) -> void:
	var game = fixture(venue_id, 1, sample, strength, 4)
	var dt := 0.1
	var attack_clock := -1.0
	if rolling_gap >= 0.0:
		game.distances.assign([game.LAP * 0.5 + rolling_gap, game.LAP * 0.5])
		game.speeds.assign([12.0, 10.0]); game.baseline_speed = 12.0
		game.clock = 20.0; attack_clock = game.clock
	var reserve_at_attack: float = game.x_ai.wprime[1] if rolling_gap >= 0.0 else 0.0
	var reserve_at_finish := 0.0
	var late_peak := 0.0; var early_peak := 0.0
	var gap_at_10s := 0.0; var max_gap := 0.0
	var wasted_chase_seconds := 0.0
	var largest_waste_seconds := 0.0
	var total_waste_seconds := 0.0
	var caught_at := -1.0
	var stable_s := 0.0
	var healthy := true
	var trace: Array[Dictionary] = []
	while not game._all_riders_finished() and game.clock < 350.0:
		if attack_clock < 0.0 and game.distances[0] >= game.LAP * 0.5:
			attack_clock = game.clock
			reserve_at_attack = game.x_ai.wprime[1]
		var elapsed: float = game.clock - attack_clock if attack_clock >= 0.0 else -1.0
		# A genuine standing start and measured watts: no scripted positions,
		# pre-installed draft, artificially matched speeds or forced AI plan.
		game.watts = 200.0 if elapsed < 0.0 else 750.0 if elapsed < 5.0 else 500.0
		if sustained_attack and elapsed >= 0.0: game.watts = 750.0 if game.distances[0] < 2.0 * game.LAP else 400.0
		if rolling_gap >= 0.0: game.watts = 450.0
		var ceiling: float = game.x_ai.power_limit(1, dt)
		game.clock += dt; game._advance_race(dt)
		var gap: float = game.distances[0] - game.distances[1]
		if attack_clock >= 0.0 and game.finish_times[1] < 0.0:
			elapsed = game.clock - attack_clock
			max_gap = maxf(max_gap, gap)
			if elapsed <= 10.0:
				early_peak = maxf(early_peak, game.ai_power_w[1]); gap_at_10s = gap
			if game.distances[1] >= game.LAP * 2.0: late_peak = maxf(late_peak, game.ai_power_w[1])
			var urgent: bool = gap > 9.0 and game.speeds[0] >= game.speeds[1] - 0.2 and game.x_ai.wprime[1] > game.x_ai.wmax[1] * 0.10 and game.x_ai.opponent_visible
			var waste: bool = urgent and game.ai_power_w[1] < ceiling * 0.80
			wasted_chase_seconds = wasted_chase_seconds + dt if waste else 0.0
			if waste: total_waste_seconds += dt
			largest_waste_seconds = maxf(largest_waste_seconds, wasted_chase_seconds)
			var sheltered := gap >= 1.2 and gap <= 4.0 and game._draft_drag_reduction(1) >= 0.3 and absf(game.speeds[0] - game.speeds[1]) <= 0.35
			stable_s = stable_s + dt if sheltered else 0.0
			if caught_at < 0.0 and stable_s >= 1.0: caught_at = elapsed - stable_s
			if roundi(elapsed * 10) % 10 == 0:
				trace.append({"s":elapsed,"gap_m":gap,"ai_w":game.ai_power_w[1],"ceiling_w":ceiling,"reserve_j":game.x_ai.wprime[1],"state":game.x_ai.state})
		for i in range(2): healthy = healthy and is_finite(game.distances[i]) and is_finite(game.speeds[i]) and game.speeds[i] >= 0.0
		if game.finish_times[1] < 0.0: healthy = healthy and game.ai_power_w[1] <= ceiling + 0.001
		healthy = healthy and game.x_ai.wprime[1] >= 0.0 and game.x_ai.wprime[1] <= game.x_ai.wmax[1] + 0.001
		reserve_at_finish = game.x_ai.wprime[1]
	var label := "%s strength=%.0f seed=%d rolling_gap=%.0f" % [venue_id,strength,sample,rolling_gap]
	check(healthy and game._all_riders_finished(), "Complete standing/pursuit race stays within physical limits: " + label)
	check(largest_waste_seconds <= 0.3 + 0.001, "Do not save a late sprint while visibly losing a reachable wheel with usable reserve: " + label)
	pursuit_results.append({"venue":venue_id,"strength":strength,"sample":sample,"rolling_gap_m":rolling_gap,"sustained_attack":sustained_attack,
		"attack_clock":attack_clock,"player_laps":game.lap_times[0],"ai_laps":game.lap_times[1],"finish_gap_s":game.finish_times[1]-game.finish_times[0],
		"reserve_at_attack_j":reserve_at_attack,"reserve_at_finish_j":reserve_at_finish,"early_peak_w":early_peak,"late_peak_w":late_peak,
		"gap_at_10s_m":gap_at_10s,"max_gap_m":max_gap,"waste_seconds":total_waste_seconds,"caught_at_s":caught_at,"trace":trace})
	game.free()

func run() -> void:
	for strength in [60.0, 80.0, 100.0, 120.0]:
		for sample in range(3): race_case("velodrome", strength, sample)
	for gap in [5.0, 15.0, 35.0, 55.0]: race_case("velodrome", 80.0, 1, gap)
	for sample in range(3): race_case("velodrome", 80.0, sample, -1.0, true)
	for venue_id in ["gent", "roubaix"]:
		for strength in [80.0, 100.0]: race_case(venue_id, strength, 1)
	var path := OS.get_environment("VELODROME_PURSUIT_REPORT")
	if not path.is_empty():
		var f := FileAccess.open(path, FileAccess.WRITE)
		check(f != null, "Pursuit report is writable")
		if f != null: f.store_string(JSON.stringify(pursuit_results, "\t"))
	print("SPRINT_PURSUIT_COMMITMENT races=",pursuit_results.size()," checks=",checks," failures=",failures)
	quit(0 if failures == 0 else 1)
