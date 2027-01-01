extends SceneTree
## Whole races through main.gd, not a second implementation of AI or motion.
const SprintAI := preload("res://sprint_ai.gd")
const Catalog := preload("res://rider_catalog.gd")
class Race extends "res://main.gd":
	func _ready() -> void: set_physics_process(false)
	func _spawn_peloton() -> void: pass
	func _take_finish_photo(_winner: int) -> void: pass
	func _save_recording(_reason: String) -> void: pass
	func _register_performance() -> void: pass
	func _capture_demo_fit_sample() -> void: pass
	func _capture_player_demo_fit_sample(_force: bool = false) -> void: pass
	func _record_ai_performances() -> void: pass

var failures := 0
var checks := 0
var results: Array[Dictionary] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func fixture(venue_id: String, profile: int, sample: int, strength: float = 100.0, slot: int = 1):
	var game := Race.new()
	root.add_child(game)
	game.VenueRuntime.configure(game, game.VenueCatalog.find(venue_id))
	game.race_mode = game.SPRINT_MODE
	game.startlist_mode = game.SPRINT_MODE
	game.selected_startlist.assign([Catalog.entry(ConfigFile.new(), slot, profile)])
	game.ai_difficulty = strength
	game._configure_peloton()
	game.rider_forms[1] = [0.975, 1.0, 1.025][sample % 3]
	game.x_ai.reset(game.rider_profiles, game.rider_forms, game.lane_offsets)
	game.x_ai.configure_riders(game.rider_identities, game.rider_forms)
	game.x_ai.apply_ai_strength(strength)
	game.x_ai.rng.seed = 131 + sample
	game.x_ai.prepare_tactics()
	# Exercise measured-power control. No keyboard boost or unbounded energy.
	game.trainer_seen = true
	game.watts = 300.0
	game._begin_riding()
	return game
func player_power(game, strategy: String) -> float:
	var remaining: float = game._race_length() - game.distances[0]
	if strategy == "late_start" and game.clock < 15.0: return 0.0
	if strategy == "early_attack" and game.clock >= 8.0 and game.clock < 16.0: return 700.0
	if remaining < 150.0: return 850.0
	if strategy == "follow":
		var gap: float = game.distances[1] - game.distances[0]
		var wanted_speed: float = maxf(0.0, game.speeds[1] + clampf((gap - 2.7) * 0.45, -2.0, 2.0))
		var aero: float = 1.0 - 0.69 * game._effective_draft_strength(0)
		var acceleration: float = clampf((wanted_speed - game.speeds[0]) * 0.9, -1.2, 1.2)
		return clampf((SprintAI.road_power(game.speeds[0], aero) + 80.0 * maxf(game.speeds[0], 2.5) * acceleration) / 0.975, 0.0, 850.0)
	return 300.0
func simulate(venue_id: String, profile: int, strategy: String, sample: int, strength: float = 100.0) -> void:
	var game = fixture(venue_id, profile, sample, strength)
	var dt := 0.1
	var healthy := true
	var lead_seconds := 0.0
	var shelter_seconds := 0.0
	var elapsed := 0.0
	var peak := 0.0
	var min_reserve: float = game.x_ai.wprime[1]
	var setup_seconds := 0.0
	var sprint_descent_m := 0.0
	while not game._all_riders_finished() and game.clock < 400.0:
		game.watts = player_power(game, strategy)
		var capacity: float = game.x_ai.power_limit(1, dt)
		game.clock += dt
		var prior_distance: float = game.distances[1]
		var prior_lane: float = game.lane_offsets[1]
		game._advance_race(dt)
		if game.x_ai.state == "SETUP": setup_seconds += dt
		if game.x_ai.sprint_started[1]:
			sprint_descent_m += maxf(0.0, game._at(prior_distance, prior_lane).y - game._at(prior_distance, game.lane_offsets[1]).y)
		if game.finish_times[1] < 0.0:
			elapsed += dt
			if game.distances[1] > game.distances[0] + 1.0: lead_seconds += dt
			if game.draft_strengths[1] > 0.12: shelter_seconds += dt
		peak = maxf(peak, game.ai_power_w[1])
		min_reserve = minf(min_reserve, game.x_ai.wprime[1])
		for i in range(2):
			healthy = healthy and is_finite(game.distances[i]) and is_finite(game.speeds[i]) and game.speeds[i] >= 0.0
			healthy = healthy and game.lane_offsets[i] >= game.LANES[0] - 0.001 and game.lane_offsets[i] <= game.LANES[-1] + 0.001
		# ai_power_w retains the finisher's last value after the finish.
		if game.finish_times[1] < 0.0: healthy = healthy and game.ai_power_w[1] <= capacity + 0.001
		healthy = healthy and game.x_ai.wprime[1] >= -0.001 and game.x_ai.wprime[1] <= game.x_ai.wmax[1] + 0.001
	var label := "%s profile=%d %s seed=%d strength=%.0f" % [venue_id, profile, strategy, sample, strength]
	check(game._all_riders_finished(), "Both riders finish: " + label)
	check(healthy, "Finite movement, legal lane bounds and physical reserve/power limits: " + label)
	check(game.x_ai.longest_surplace_seconds <= 10.0, "Surplace cannot exceed ten seconds: " + label)
	check(game.x_ai.sprint_started[1], "The opponent commits to a final sprint: " + label)
	if profile == 1:
		check(game.x_ai.sprint_start_remaining_m > 1.5 * game.LAP, "Endurance opponent attacks more than one and a half laps out: " + label)
	for rider in range(2):
		check(game.lap_times[rider].size() == 3 and is_equal_approx(game.distances[rider], game._race_length()), "Exactly three venue laps: " + label)
	results.append({"venue":venue_id,"profile":profile,"strategy":strategy,"sample":sample,"strength":strength,
		"form":game.rider_forms[1],"planned_launch_s":game.x_ai.launch_seconds,"prefers_lead":game.x_ai.prefers_lead,
		"launch_remaining_m":game.x_ai.sprint_start_remaining_m,"launch_estimate_s":game.x_ai.sprint_start_estimate_s,
		"sprint_duration_s":game.finish_times[1] - game.x_ai.sprint_start_clock,
		"player_seconds":game.finish_times[0],"ai_seconds":game.finish_times[1],"winner":game._winner_index(),
		"lead_fraction":lead_seconds / maxf(elapsed, dt),"shelter_fraction":shelter_seconds / maxf(elapsed, dt),
		"peak_power_w":peak,"min_reserve_j":min_reserve,"longest_surplace_s":game.x_ai.longest_surplace_seconds})
	results[-1].merge({"setup_seconds":setup_seconds,"sprint_descent_m":sprint_descent_m})
	game.free()
func run() -> void:
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		for profile in [1, 2, 3]:
			for strategy in ["steady", "early_attack", "follow", "late_start"]:
				for sample in range(3): simulate(venue_id, profile, strategy, sample)
		print("SPRINT_SIMULATED venue=", venue_id, " races=", results.size())
	# Difficulty extremes must keep both tactics and physical budgets functional.
	for strength in [40.0, 120.0]:
		for profile in [1, 2, 3]: simulate("velodrome", profile, "steady", 1, strength)
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		var venue_rows: Array = results.filter(func(row): return row.venue == venue_id)
		check(venue_rows.any(func(row): return row.setup_seconds > 0.0 and row.sprint_descent_m > 0.5), "Real venue geometry produces a high approach and descent in " + venue_id)
		var leader = fixture(venue_id, 2, 1)
		var position: float = leader._race_length() * 0.30
		leader.distances.assign([position - 30.0, position]); leader.speeds.fill(14.0); leader.baseline_speed = 14.0
		leader.clock = 30.0
		for sample in range(25):
			leader.watts = 0.0; leader.clock += 0.1; leader._advance_race(0.1)
		check(leader.x_ai.sprint_started[1] and leader.x_ai.sprint_start_remaining_m > 1.5 * leader.LAP, "Sprinter exploits an unclosed lead well before the final lap in " + venue_id)
		leader.free()
	# Real near-stop physics: the AI must leave a stationary player after 10 s.
	var game = fixture("velodrome", 2, 1)
	game.distances.assign([102.7, 100.0]); game.speeds.fill(0.2); game.baseline_speed = 0.2
	game.clock = 30.0; game.x_ai.has_rolled = true; game.x_ai.prefers_lead = false
	for sample in range(130):
		game.watts = 0.0; game.clock += 0.1; game._advance_race(0.1)
	check(game.x_ai.surplace_exhausted and game.x_ai.longest_surplace_seconds <= 10.0, "Physical near-stop reaches the ten-second limit")
	check(game.speeds[1] > 1.0 and game.distances[1] > 102.7 and game.speeds[0] == 0.0, "AI accelerates away after the limit without moving the stationary human")
	game.free()
	var summary := {}
	for profile in [1, 2, 3]:
		var subset: Array = results.filter(func(row): return row.profile == profile and row.strength == 100.0)
		var mean := {"races":subset.size(),"launch_estimate_s":0.0,"sprint_duration_s":0.0,"lead_fraction":0.0,"shelter_fraction":0.0,"ai_wins":0}
		for row in subset:
			for key in ["launch_estimate_s", "sprint_duration_s", "lead_fraction", "shelter_fraction"]: mean[key] += float(row[key]) / subset.size()
			if row.winner == 1: mean.ai_wins += 1
		summary[profile] = mean
	print("SPRINT_SIMULATION_SUMMARY ", JSON.stringify(summary))
	# Real races must show different finish choices, not merely different plan labels.
	check(summary[2].launch_estimate_s + 4.0 < summary[1].launch_estimate_s, "Sprinters launch materially later than endurance riders in actual races")
	check(summary[2].sprint_duration_s + 4.0 < summary[1].sprint_duration_s, "Sprinters sustain a shorter actual final effort")
	var output := OS.get_environment("VELODROME_SPRINT_REPORT")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		check(file != null, "Simulation report can be written")
		if file != null: file.store_string(JSON.stringify({"summary":summary,"races":results},"\t"))
	print("SPRINT_SIMULATIONS races=", results.size(), " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
