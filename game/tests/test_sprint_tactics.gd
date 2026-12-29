extends SceneTree
const SprintAI := preload("res://sprint_ai.gd")
var failures := 0
var checks := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func make_ai(profile: int, seed_value: int = 1, form: float = 1.0, strength: float = 100.0):
	var ai := SprintAI.new()
	ai.reset([0, profile], [1.0, form], [1.18, 2.38])
	ai.apply_ai_strength(strength)
	ai.rng.seed = seed_value
	ai.prepare_tactics()
	return ai
func tick(ai: SprintAI, clock: float, positions: Array[float] = [100.0, 100.0], speeds: Array[float] = [8.0, 8.0], lanes: Array[float] = [1.18, 2.38], dt: float = 0.1) -> Array[float]:
	return ai.step(dt, clock, positions, speeds, lanes, [0.0, 0.0], [-1.0, -1.0], [0, 1], 3, 100.0, [0, 0])
func banked_point(distance: float, lane: float) -> Vector3:
	return Vector3(distance, lane * 0.65, lane)
func flat_point(distance: float, lane: float) -> Vector3:
	return Vector3(distance, 0.0, lane)
func check_banking() -> void:
	var ai = make_ai(2)
	ai.track_point = Callable(self, "banked_point")
	var distance: float = 325.0
	ai.launch_seconds = (750.0-distance)/12.0-6.0 # Prepare before the mandatory final-lap deadline.
	tick(ai, 40.0, [distance - 9.0, distance], [12.0, 12.0])
	check(ai.state == "SETUP" and ai.lane_targets[1] > 2.38 and not ai.sprint_started[1], "Sprinter prepares a higher line before its launch on banking")
	distance = 750.0 - (ai.launch_seconds + 2.0) * 12.0
	var positions: Array[float] = [distance - 9.0, distance]
	var speeds: Array[float] = [12.0, 12.0]
	tick(ai, 44.0, positions, speeds, [1.18, 4.78])
	check(ai.state == "SPRINT" and ai.lane_targets[1] < 4.78, "Launch uses the prepared height to dive down the bank")
	check(positions == [distance - 9.0, distance] and speeds == [12.0, 12.0], "Banking tactics never set either rider's speed or position")
	check(ai.power_w[1] <= ai.pmax[1] and ai.wprime[1] >= 0.0, "A banking launch still spends the real power reserve")
	tick(ai, 44.1, [distance - 5.0, distance], [16.0, 12.0], [3.58, 4.78])
	check(ai.lane_targets[1] == 4.78, "A fast rider closing from behind blocks the whole descent")
	tick(ai, 44.2, [distance + 2.0, distance], [12.0, 12.0], [2.38, 4.78])
	check(ai.lane_targets[1] >= 3.58, "Dive may use an outer passing lane but cannot cross an occupied inner corridor")
	ai = make_ai(2)
	ai.track_point = Callable(self, "flat_point")
	distance = 325.0
	ai.launch_seconds = (750.0-distance)/12.0-6.0
	tick(ai, 40.0, [distance - 9.0, distance], [12.0, 12.0])
	check(not ai.sprint_started[1] and ai.state != "SETUP" and ai.banking_setup_lane < 0.0, "A flat track never prompts a pointless uphill setup")
func check_opportunistic_attack() -> void:
	for scenario in ["open_lead", "closing", "transient", "depleted"]:
		var ai = make_ai(2)
		ai.track_point = Callable(self, "banked_point")
		if scenario == "depleted": ai.wprime[1] = ai.wmax[1] * 0.1
		for sample in range(25):
			var player_distance := 200.0 if scenario != "transient" or sample < 5 else 223.0
			tick(ai, 30.0 + sample * 0.1, [player_distance, 225.0], [12.0 if scenario == "closing" else 8.0, 8.0])
		check(ai.sprint_started[1] == (scenario == "open_lead"), "Long sprinter effort requires a sustained, unclosed lead and sufficient reserve: " + scenario)
		if scenario == "open_lead":
			check(ai.sprint_start_remaining_m > 2.0 * ai.LAP and ai.power_w[1] > ai.cp[1], "Sprinter exploits an early advantage with sustained attacking power, more than two laps out")
func check_wheel_defence() -> void:
	for profile in [1, 2, 3]:
		var ai = make_ai(profile)
		# Even an already committed long attack must not prevent a short,
		# physically affordable acceleration to preserve the player's wheel.
		ai._start_sprint(10.0, 650.0, 60.0)
		tick(ai, 20.0, [102.7, 100.0], [8.0, 8.0])
		tick(ai, 20.1, [103.0, 100.0], [12.0, 8.0])
		var reserve_before: float = ai.wprime[1]
		var output := tick(ai, 20.1 + ai.reaction_seconds + 0.01, [105.0, 100.0], [12.0, 8.0])
		check(ai.state == "CHASE" and ai.sprint_started[1], "Wheel defence overrides but preserves a committed attack")
		check(output[1] > ai.cp[1] + 0.65 * (ai.pmax[1] - ai.cp[1]), "A wheel-saving burst may exceed sustainable chase and finish pace")
		check(ai.wprime[1] < reserve_before and output[1] <= ai.pmax[1], "Short counter acceleration spends real W' within peak power")
		check(ai.lane_targets[1] == 1.18, "Defending the wheel chooses shelter rather than an outside passing line")
		var clock: float = 21.0 + ai.reaction_seconds
		for sample in range(90):
			var limit: float = ai.power_limit(1, 0.1)
			tick(ai, clock + sample * 0.1, [105.0, 100.0], [12.0, 8.0])
			check(ai.power_w[1] <= limit + 0.001 and ai.wprime[1] >= 0.0, "A prolonged chase cannot create power or reserve")
		check(ai.wheel_chase_active and ai.power_w[1] > ai.cp[1] + 0.65 * (ai.pmax[1] - ai.cp[1]), "An unresolved chase does not fall back to a reserved finish budget after eight seconds")
		for sample in range(1000):
			if ai.wprime[1] <= 0.001: break
			var limit: float = ai.power_limit(1, 0.1)
			tick(ai, clock + 10.0 + sample * 0.1, [105.0, 100.0], [12.0, 8.0])
			check(ai.power_w[1] <= limit + 0.001 and ai.wprime[1] >= 0.0, "Continued full commitment spends finite physical reserve, without refilling it")
		tick(ai, clock + 111.0, [105.0, 100.0], [12.0, 8.0])
		check(ai.wprime[1] <= 0.001 and ai.power_w[1] <= ai.cp[1] + 0.001, "A physically impossible pursuit eventually exhausts W' and falls to sustainable power")
		reserve_before = ai.wprime[1]
		ai.step(0.1, clock + 10.0, [102.7, 100.0], [12.0, 12.0], [1.18, 1.18], [0.0, 0.8], [-1.0, -1.0], [0, profile], 3, 100.0, [0, 0])
		check(ai.power_w[1] < ai.cp[1] and ai.wprime[1] > reserve_before, "Regaining shelter reduces power and permits recovery")
		ai.reset([0, profile], [1.0, 1.0], [1.18, 2.38])
		check(not ai.wheel_chase_active and ai.wheel_settled_seconds == 0.0, "A new race resets wheel response state")
	# A depleted rider may try to follow but never obtains an artificial kick.
	var ai = make_ai(1)
	ai.wprime[1] = 0.0
	tick(ai, 20.0, [105.0, 100.0], [12.0, 8.0])
	var output := tick(ai, 21.0, [105.0, 100.0], [12.0, 8.0])
	check(output[1] <= ai.cp[1] and ai.wprime[1] == 0.0, "No reserve means no free emergency acceleration")

func run() -> void:
	check_wheel_defence()
	check_banking()
	check_opportunistic_attack()
	# A low-peak endurance rider must try to escape before the last lap,
	# even when the player rides steadily and the sampled plan prefers a wheel.
	for lap in [166.6666667, 250.0, 500.0]:
		for sample in range(16):
			var early = make_ai(1, sample)
			early.LAP = lap
			early.prefers_lead = false
			# Tactics count back from the finish: 42% of the final 750 m, also in a 1500 m race.
			var distance: float = lap * 3.0 - 0.58 * minf(lap * 3.0, 750.0)
			tick(early, 30.0, [distance + 2.7, distance], [8.0, 8.0])
			check(early.sprint_started[1] and early.power_w[1] > early.cp[1], "Endurance rider commits to a real distant attack on every venue and seed")
	var stats := {}
	for profile in [1, 2, 3]:
		var launch_sum := 0.0
		var lead_plans := 0
		var earliest := INF
		var latest := 0.0
		for sample in range(128):
			var ai = make_ai(profile, 1000 + sample)
			launch_sum += ai.launch_seconds
			lead_plans += int(ai.prefers_lead)
			earliest = minf(earliest, ai.launch_seconds)
			latest = maxf(latest, ai.launch_seconds)
		stats[profile] = {"launch_mean_s":launch_sum / 128.0,"lead_fraction":lead_plans / 128.0,"earliest_s":earliest,"latest_s":latest}
		check(latest - earliest > 2.0, "Launch varies across races for profile %d" % profile)
	check(stats[2].launch_mean_s < stats[3].launch_mean_s and stats[3].launch_mean_s < stats[1].launch_mean_s, "Explosive, mixed and endurance capacities choose progressively longer efforts")
	check(stats[2].launch_mean_s >= 8.0 and stats[2].launch_mean_s <= 14.0, "Pure sprinter prefers an 8-14 second finish")
	check(stats[1].launch_mean_s >= 20.0 and stats[1].launch_mean_s <= 35.0, "Endurance rider prefers a 20-35 second finish")
	check(stats[1].lead_fraction - stats[2].lead_fraction > 0.45, "Rider characteristics strongly affect willingness to lead")
	print("SPRINT_PLAN_SAMPLES ", JSON.stringify(stats))
	var custom = make_ai(1)
	custom.cp[1] = 240.0; custom.pmax[1] = 1661.88; custom.wmax[1] = 30638.0; custom.wprime[1] = custom.wmax[1]
	custom.rng.seed = 1; custom.prepare_tactics()
	check(custom.sprint_bias > 0.9 and custom.launch_seconds < 15.0, "Custom physiology wins over a time-trialist label")
	check(custom.long_attack_progress == 1.0, "Explosive custom rider keeps sprinter preferences despite its label")
	var fresh = make_ai(2, 77)
	var tired_day = make_ai(2, 77, 0.975)
	check(is_equal_approx(tired_day.pmax[1], fresh.pmax[1] * 0.975), "Day form affects real power")
	check(is_equal_approx(tired_day.wprime[1], fresh.wprime[1] * 0.975), "Day form affects real reserve")
	var repeated = make_ai(2, 77)
	check(fresh.launch_seconds == repeated.launch_seconds and fresh.long_attack_progress == repeated.long_attack_progress and fresh.prefers_lead == repeated.prefers_lead and fresh.reaction_seconds == repeated.reaction_seconds, "A seed reproduces the complete race plan")
	var low_strength = make_ai(2, 77, 1.0, 40.0)
	check(is_equal_approx(low_strength.launch_seconds, fresh.launch_seconds) and is_equal_approx(low_strength.cp[1], fresh.cp[1] * 0.4), "Difficulty scales capacity once without changing the tactical identity")
	for profile in [1, 2, 3]:
		var ai = make_ai(profile)
		var output := tick(ai, 0.1, [0.0, 0.0], [0.0, 0.0])
		check(output[1] > 0.0 and ai.state == "START" and not ai.surplace_exhausted, "Standing start sets off normally for every type")
		for sample in range(400):
			var ceiling: float = ai.power_limit(1, 0.1)
			output = tick(ai, 50.0 + sample * 0.1, [622.7, 620.0], [14.0, 14.0])
			check(output[0] == 0.0 and output[1] >= 0.0 and output[1] <= ceiling + 0.001, "AI power respects the physical ceiling and never controls the human")
			check(ai.wprime[1] >= -0.001 and ai.wprime[1] <= ai.wmax[1] + 0.001, "Reserve remains finite and bounded")
	# All waiting, including a follower waiting behind the human, expires.
	for gap in [0.0, 2.7]:
		for dt in [0.05, 0.1, 0.25]:
			var ai = make_ai(2)
			ai.prefers_lead = false; ai.has_rolled = true
			var clock := 20.0
			for sample in range(roundi(9.0 / dt)):
				tick(ai, clock, [100.0 + gap, 100.0], [0.2, 0.2], [1.18, 2.38], dt)
				clock += dt
			check(ai.state == "SURPLACE" and not ai.surplace_exhausted, "AI may wait within the limit")
			# Brief speed rise does not reset the accumulated waiting time.
			tick(ai, clock, [100.0 + gap, 100.0], [0.9, 0.9], [1.18, 2.38], dt)
			clock += dt
			for sample in range(roundi(1.0 / dt)):
				tick(ai, clock, [100.0 + gap, 100.0], [0.2, 0.2], [1.18, 2.38], dt)
				clock += dt
			check(ai.surplace_exhausted and ai.longest_surplace_seconds <= 10.0, "Surplace ends by ten seconds at every tested timestep")
			var output := tick(ai, clock, [100.0 + gap, 100.0], [0.2, 0.2], [1.18, 2.38], dt)
			check(output[1] > 0.0 and ai.state == "LEAD", "AI resumes even if the player keeps waiting ahead")
			for sample in range(20): tick(ai, clock + sample * dt, [100.0 + gap, 100.0], [0.2, 0.2], [1.18, 2.38], dt)
			check(ai.surplace_exhausted and ai.state != "SURPLACE", "No immediate second waiting episode")
	# A genuine, sustained restart can rearm the ten-second timer.
	var ai = make_ai(2)
	ai.has_rolled = true; ai.prefers_lead = false
	for sample in range(101): tick(ai, 20.0 + sample * 0.1, [100.0, 100.0], [0.2, 0.2])
	for sample in range(35): tick(ai, 31.0 + sample * 0.1, [100.0 + sample * 0.3, 100.0 + sample * 0.3], [3.0, 3.0])
	check(not ai.surplace_exhausted and ai.surplace_seconds == 0.0, "Three seconds of real forward riding rearms surplace")
	# Reaction delay applies to early attacks, while a visible escape is chased.
	ai = make_ai(2)
	ai.prefers_lead = false
	tick(ai, 20.0, [102.7, 100.0], [8.0, 8.0])
	var before := tick(ai, 20.1, [103.0, 100.0], [12.0, 8.0])
	check(ai.state == "FOLLOW" and ai.reaction_pending, "AI does not instantly counter a new player acceleration")
	var after := tick(ai, 20.1 + ai.reaction_seconds + 0.01, [105.0, 100.0], [12.0, 8.0])
	check(ai.state == "CHASE" and after[1] > before[1], "AI responds to a player acceleration after its reaction delay")
	ai = make_ai(2)
	ai.prefers_lead = false
	tick(ai, 20.0, [105.0, 100.0], [10.0, 8.0])
	tick(ai, 21.0, [107.0, 102.0], [10.0, 8.0])
	check(ai.state == "CHASE", "Sprinter reacts to an early attack before its preferred final launch")
	# Passing, safe departures and full-path crossing checks.
	ai = make_ai(2)
	tick(ai, 60.0, [702.7, 700.0], [14.0, 14.0], [1.18, 1.18])
	check(ai.lane_targets[1] > 1.18, "Sprint seeks a free passing line before trying to pass a wheel")
	ai = make_ai(2)
	tick(ai, 60.0, [702.0, 700.0], [14.0, 14.0], [1.18, 1.18])
	check(ai.lane_targets[1] > 1.18, "Close wheel does not trap the sprinter when departing outwards is safe")
	ai = make_ai(2)
	tick(ai, 60.0, [695.0, 700.0], [16.0, 14.0], [2.38, 3.58])
	check(ai.lane_targets[1] == 3.58, "AI cannot cross a player approaching from behind to claim the inside")
	# Own lead remains worth keeping when the human voluntarily stays behind.
	ai = make_ai(2)
	ai.prefers_lead = false
	tick(ai, 20.0, [80.0, 100.0], [0.0, 8.0])
	check(ai.state in ["LEAD", "SETUP"] and ai.power_w[1] > 0.0, "Sprinter keeps an established advantage while preparing first-lap height")
	print("SPRINT_TACTICS checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
