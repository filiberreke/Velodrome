extends "res://main.gd"
## Runs the normal flying-start and solo race steps with a power-budgeted rider.

const STEP := 1.0 / 60.0
const DEADLINE := 300.0
## Standing-start disciplines use the individual-pursuit pacer of the game.
const SprintSolo := preload("res://sprint_omnium/sprint_omnium_solo.gd")
const STANDING_DISTANCES := {"standing_1000": 1000.0, "standing_4000": 4000.0}
var budget := preload("res://x_scratch_ai.gd").new()

func _enter_tree() -> void: pass
func _ready() -> void: set_physics_process(false)
func _spawn_peloton() -> void: pass
func _save_recording(_reason: String) -> void: pass
func _take_finish_photo(_winner: int) -> void: pass
func _capture_demo_fit_sample() -> void: pass

func measure(rider: Dictionary, venue_id: String, discipline: String, strength: float = 100.0, form: float = 1.0) -> Dictionary:
	if STANDING_DISTANCES.has(discipline):
		return _measure_standing(rider, venue_id, STANDING_DISTANCES[discipline], strength, form)
	if track_geometry == null or venue.id != venue_id:
		VenueRuntime.configure(self, VenueCatalog.find(venue_id))
	race_mode = FLYING_200_MODE if discipline == "flying_200" else FLYING_LAP_MODE
	race_laps = ceili(FLYING_200_M / LAP) if race_mode == FLYING_200_MODE else 1
	sprint_event.clear()
	_configure_peloton()
	sprint_event = {"ai_only": true, "no_visuals": true, "riders": [rider]}
	_prepare_flying_lap()
	finished = false
	clock = 0.0
	# Pass scripted measured power through the normal solo physics without
	# opening a trainer bridge or beginning an activity.
	trainer_seen = true
	var scale := strength / 100.0 * form
	var profiles: Array[int] = [int(rider.profile)]
	var forms: Array[float] = [1.0]
	budget.reset(profiles, forms, lane_offsets)
	budget.cp[0] = float(rider.cp_w) * scale
	budget.pmax[0] = float(rider.max_power_w) * scale
	budget.wmax[0] = float(rider.w_prime_j) * scale
	budget.wprime[0] = budget.wmax[0]
	flying_start.begin(self, _flying_run_up_length())
	while finish_times[0] < 0.0 and _training_seconds() < DEADLINE:
		watts = budget._phys_power(0, _target(), STEP)
		if start_state == "RUN_UP":
			flying_start.step(self, STEP)
		else:
			clock += STEP
			_advance_race(STEP)
	if finish_times[0] <= 0.0:
		return {}
	return {
		"ms": roundi(finish_times[0] * 1000.0),
		"split_ms": roundi((finish_times[0] - flying_closing_crossing) * 1000.0) if flying_closing_crossing >= 0.0 else 0,
		"reserve": snappedf(budget.wprime[0] / maxf(1.0, budget.wmax[0]), 0.000001),
	}

## From a standstill the faster of two tactics counts: one constant, distance-budgeted pursuit effort
## (as the pursuit AI rides it), or a start sprint (the kilometre tactic of the sprint omnium) after
## which the remaining W' is spread evenly. Both use the pacer's physics.
func _measure_standing(rider: Dictionary, venue_id: String, distance: float, strength: float, form: float) -> Dictionary:
	if track_geometry == null or venue.id != venue_id:
		VenueRuntime.configure(self, VenueCatalog.find(venue_id))
	race_mode = 4
	var scale := strength * form / 100.0
	var origin := _rider_distance(1, 0.0)
	var constant := _standing_time(rider, distance, scale, origin, false)
	var sprint := _standing_time(rider, distance, scale, origin, true)
	var seconds := minf(constant, sprint)
	if not is_finite(seconds) or seconds <= 0.0:
		return {}
	# Both times are kept so the tactic per rider, venue and distance can be analysed
	# (tools/analyze_standing_tactics.gd). 0 means the tactic was not feasible.
	return {
		"ms": roundi(seconds * 1000.0),
		"split_ms": 0,
		"reserve": snappedf(1.0 - PursuitPacer.BUDGET_FRACTION, 0.000001),
		"tactic": "start_sprint" if sprint < constant else "constant",
		"constant_ms": roundi(constant * 1000.0) if is_finite(constant) else 0,
		"start_sprint_ms": roundi(sprint * 1000.0) if is_finite(sprint) else 0,
	}

## Finds the constant power that uses the W' budget over the distance, within PursuitPacer's limits.
## The spent W' is almost linear in the power, so a bracketed secant needs only a few rides.
func _standing_time(rider: Dictionary, distance: float, scale: float, origin: float, start_sprint: bool) -> float:
	scale = clampf(scale, 0.4, 1.2)
	var solo := SprintSolo.new()
	var cp := maxf(1.0, float(rider.cp_w) * scale)
	var capacity := float(rider.w_prime_j) * scale * PursuitPacer.BUDGET_FRACTION
	var peak := maxf(cp, float(rider.max_power_w) * scale)
	var burst := peak * solo.kilo_start_share
	var burst_s := solo.kilo_start_s if start_sprint else 0.0
	var low := cp
	var high := minf(cp + 550.0, peak)
	var effort := _start_effort(distance, cp, burst, burst_s, low, origin)
	var low_left: float = capacity - effort.spent
	if low_left < 0.0: return INF
	var best: float = effort.seconds
	effort = _start_effort(distance, cp, burst, burst_s, high, origin)
	var high_over: float = effort.spent - capacity
	if high_over <= 0.0: return effort.seconds
	for iteration in range(12):
		var candidate := low + (high - low) * low_left / (low_left + high_over)
		effort = _start_effort(distance, cp, burst, burst_s, candidate, origin)
		var left: float = capacity - effort.spent
		if left >= 0.0:
			low = candidate
			low_left = left
			best = effort.seconds
			high_over *= 0.5
		else:
			high = candidate
			high_over = -left
			low_left *= 0.5
		if absf(left) < capacity * 0.0002: return effort.seconds
	return best

## Time and W' spent above CP for a burst followed by a constant power, from a standstill.
func _start_effort(distance: float, cp: float, burst: float, burst_s: float, power: float, origin: float) -> Dictionary:
	var progress := 0.0
	var speed := 0.0
	var clock := 0.0
	var spent := 0.0
	var dt := 0.1
	while progress < distance and clock < 3600.0:
		var watts := maxf(power, burst) if clock < burst_s else power
		spent += maxf(0.0, watts - cp) * dt
		var result: Dictionary = PursuitPacer.advance(self, progress, speed, watts, dt, LANES[0], origin)
		speed = result["speed"]
		var step: float = result["step"]
		if progress + step >= distance:
			return {"seconds": clock + dt * (distance - progress) / maxf(step, 0.000001), "spent": spent}
		progress += step
		clock += dt
	return {"seconds": INF, "spent": spent}

func _target() -> float:
	var cp := float(budget.cp[0])
	if start_state == "RUN_UP":
		var fraction: float = distances[0] / flying_start.length_m
		if fraction < 0.70:
			return cp * (1.45 if flying_start.elapsed < 6.0 else 1.0)
	var left := _race_length() - distances[0]
	if start_state == "RUN_UP":
		left = _race_length() + flying_start.length_m - distances[0]
	var seconds := maxf(2.0, left / (maxf(speeds[0], 10.0) * 1.12))
	return cp + maxf(0.0, budget.wprime[0] - budget.wmax[0] * 0.10) / seconds
