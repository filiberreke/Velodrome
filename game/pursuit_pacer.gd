extends RefCounted
## A distance-budgeted effort without draft, randomness or final sprint: one constant power, or
## a start sprint followed by a constant power when that is faster (start_sprint_allowed).
const WPRIME_J := 20000.0
const BUDGET_FRACTION := 0.98
## Same start as the kilometre of the sprint omnium (sprint_omnium_solo.gd).
const START_SPRINT_S := 9.0
const START_SPRINT_SHARE := 0.70
var wprime_j := WPRIME_J
var max_power_w := INF
var capacity_j := WPRIME_J
var power_limit_w := INF
var difficulty_percent := 100.0
var cp_w := 250.0
var target_w := 250.0
var reserve_j := WPRIME_J
var predicted_seconds := 0.0
## Individual riders only: a team shares the lead, so its pacer keeps one constant power.
var start_sprint_allowed := false
var start_sprint := false
## Power and time of the start sprint; target_w is the constant power after it.
var start_w := 0.0
var start_left_s := 0.0
## Predicted time of both tactics; INF when a tactic was not calculated or is not feasible.
var constant_seconds := INF
var start_sprint_seconds := INF

static func advance(game: Node3D, progress: float, speed: float, power: float, dt: float, lane: float, origin: float, lateral_height: float = 0.0, lateral_travel: float = 0.0) -> Dictionary:
	var position: float = origin + progress
	var next: float = game._next_speed(speed, power, dt, 0.0)
	var metric: float = game._path_metric(position, lane)
	var estimate: float = next * dt / metric
	var height: float = game._at(position + estimate, lane).y - game._at(position, lane).y
	next = game._banked_speed(next, height, lateral_height, lateral_travel, dt, power)
	return {"speed": next, "step": next * dt / metric}

func prepare(game: Node3D, distance: float, cp: float, origin: float, lane: float) -> void:
	var scale: float = clampf(difficulty_percent / 100.0, 0.4, 1.2)
	cp_w = maxf(cp * scale, 1.0)
	# Keep configured values intact so preparing a new effort cannot compound scaling.
	capacity_j = wprime_j * scale
	power_limit_w = max_power_w * scale if is_finite(max_power_w) else INF
	reserve_j = capacity_j
	var constant := _plan(game, distance, origin, lane, 0.0)
	target_w = constant.power
	predicted_seconds = constant.seconds
	constant_seconds = constant.seconds
	start_sprint_seconds = INF
	start_sprint = false
	start_left_s = 0.0
	start_w = target_w
	# Without a known peak power there is no start sprint to scale.
	if not start_sprint_allowed or not is_finite(power_limit_w): return
	start_w = maxf(cp_w, power_limit_w) * START_SPRINT_SHARE
	var sprint := _plan(game, distance, origin, lane, START_SPRINT_S)
	start_sprint_seconds = sprint.seconds
	if sprint.seconds < constant.seconds:
		start_sprint = true
		start_left_s = START_SPRINT_S
		target_w = sprint.power
		predicted_seconds = sprint.seconds
	else:
		start_w = target_w

## Finds the constant power that uses the W' budget over the distance, after an optional start sprint.
## The spent W' is almost linear in the power, so a bracketed secant needs only a few rides.
func _plan(game: Node3D, distance: float, origin: float, lane: float, burst_s: float) -> Dictionary:
	var budget := capacity_j * BUDGET_FRACTION
	var low := cp_w
	var high := minf(cp_w + 550.0, maxf(cp_w, power_limit_w))
	var effort := _effort(game, distance, low, origin, lane, burst_s)
	var low_left: float = budget - effort.spent
	if low_left < 0.0: return {"power": low, "seconds": INF}
	var best := {"power": low, "seconds": effort.seconds}
	effort = _effort(game, distance, high, origin, lane, burst_s)
	var high_over: float = effort.spent - budget
	if high_over <= 0.0: return {"power": high, "seconds": effort.seconds}
	for iteration in range(12):
		var candidate := low + (high - low) * low_left / (low_left + high_over)
		effort = _effort(game, distance, candidate, origin, lane, burst_s)
		var left: float = budget - effort.spent
		if left >= 0.0:
			low = candidate
			low_left = left
			best = {"power": candidate, "seconds": effort.seconds}
			high_over *= 0.5
		else:
			high = candidate
			high_over = -left
			low_left *= 0.5
		if absf(left) < budget * 0.0002: return {"power": candidate, "seconds": effort.seconds}
	return best

## Time and W' spent above CP from a standstill.
func _effort(game: Node3D, distance: float, constant_w: float, origin: float, lane: float, burst_s: float) -> Dictionary:
	var progress := 0.0
	var speed := 0.0
	var clock := 0.0
	var spent := 0.0
	var dt := 0.1
	while progress < distance and clock < 3600.0:
		var watts := maxf(constant_w, start_w) if clock < burst_s - 0.000001 else constant_w
		spent += maxf(0.0, watts - cp_w) * dt
		var result: Dictionary = advance(game, progress, speed, watts, dt, lane, origin)
		speed = result["speed"]
		var step: float = result["step"]
		if progress + step >= distance:
			return {"seconds": clock + dt * (distance - progress) / maxf(step, 0.000001), "spent": spent}
		progress += step
		clock += dt
	return {"seconds": INF, "spent": spent}

func power(dt: float) -> float:
	# The target already uses scaled capacities; deliver it without a second factor.
	var demand := minf(power_limit_w, target_w)
	if start_left_s > 0.0:
		# Blend within the last step, so the sprint costs the same at every time step.
		var share := 1.0 if dt <= 0.0 else minf(1.0, start_left_s / dt)
		demand = lerpf(demand, maxf(demand, start_w), share)
		start_left_s = maxf(0.0, start_left_s - maxf(0.0, dt))
		if start_left_s < 0.000001: start_left_s = 0.0
	if dt <= 0.0: return demand
	if demand <= cp_w: return demand
	var expenditure: float = minf(reserve_j, (demand - cp_w) * dt)
	reserve_j -= expenditure
	return cp_w + expenditure / dt
