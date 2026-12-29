extends "res://x_scratch_ai.gd"
## Two-rider tactics; power, fatigue, reserve and movement remain scratch physics.
const SURPLACE_LIMIT_S := 10.0
const SURPLACE_SPEED_MPS := 3.0 / 3.6
const ROLLING_RESET_SPEED_MPS := 2.0
const ROLLING_RESET_SECONDS := 3.0
const ROLLING_RESET_DISTANCE_M := 5.0
const BANKING_SETUP_SECONDS := 7.0
const BANKING_LAUNCH_WINDOW_S := 2.5
const BANKING_MIN_GRADE := 0.34 # About twenty degrees; avoid a detour on a flat straight.
const WHEEL_SETTLE_SECONDS := 3.0
const SPRINT_KICK_SECONDS := 3.5
const PERIPHERAL_SIGHT_M := 1.8
const LOOK_BACK_TURN_S := 0.25
const LOOK_BACK_SIGHT_WEIGHT := 0.60

## A duel opens at walking pace: both riders roll away and watch each other. Only a real attack changes that.
const OPENING_SPEED_MPS := 5.0
const OPENING_LEAD_MPS := 4.4
const OPENING_CLIMB_MPS := 4.3
const OPENING_ACCELERATION := 0.8
const OPENING_ATTACK_POWER := 250.0 ## Watts above steady riding, judged from the visible acceleration.
const OPENING_ATTACK_CLOSING_MPS := 1.5
var opening := true

const SURPLACE_CHANCE := 0.20
var surplace_rng := RandomNumberGenerator.new()
var surplace_offer_speed := -1.0
var surplace_choice_made := false
var surplace_intent := false
var surplace_choices := 0
var surplace_started_clock := -1.0
var surplace_rearm_seconds := 0.0
var surplace_rearm_positions: Array[float] = []
var braking_accel := 0.0
var look_back_duration := 3.0
var decision_clock := 0.0
var sprint_kick_remaining := 0.0
var wheel_burst_until := -1.0
var passing_lane := -1.0
var waits_to_go_round := false
var observed_opponent_lane := -1.0
var opponent_lateral_speed := 0.0
var early_positioning := false
var early_positioning_lane := 3.58
var plan_ready := false
var sprint_bias := 0.0
var launch_seconds := 20.0
var long_attack_progress := 1.0
## Tactiek wordt in meters gerekend, niet in rondes of percenten: een ronde is niet overal 250 m
## (Roubaix 500 m, Gent 166,7 m). Verhoudingen verwijzen naar de klassieke sprint van 3 x 250 m.
const REFERENCE_RACE_M := 750.0
const MOMENTUM_FINISH_M := 500.0
var race_length_m := 750.0
## Hoe ver voor de meet een doorstart uit het wiel nog mag beginnen: twee "klassieke" rondes, nooit meer dan 2/3 van de koers.
var momentum_range_m := 500.0
var track_point: Callable
var banking_setup_lane := -1.0
var advantage_seconds := 0.0
var player_acceleration := 0.0
var previous_closing_speed := 0.0
var wheel_chase_active := false
var wheel_settled_seconds := 0.0
var momentum_finish_active := false
var look_back_weight := 0.0
var look_back_side := 1.0
var next_look_back_clock := -1.0
var look_back_started_clock := -1.0
var opponent_visible := true
var last_seen_player_speed := 0.0
var look_rng := RandomNumberGenerator.new()
var prefers_lead := false
var hold_line_when_approached := false
var patience_seconds := 5.0
var reaction_seconds := 0.5
var state := "START"
var has_rolled := false
var initiative_taken := false
var waiting_seconds := 0.0
var attack_seen_at := -1.0
var react_until := -1.0
var reaction_pending := false
var surplace_seconds := 0.0
var longest_surplace_seconds := 0.0
var surplace_exhausted := false
var rolling_reset_seconds := 0.0
var rolling_reset_positions: Array[float] = []
var sprint_start_clock := -1.0
var sprint_start_remaining_m := -1.0
var sprint_start_estimate_s := -1.0

func reset(profiles: Array[int], forms: Array[float], initial_lanes: Array[float]) -> void:
	super.reset(profiles, forms, initial_lanes)
	surplace_offer_speed = -1.0
	surplace_choice_made = false
	surplace_intent = false
	surplace_choices = 0
	surplace_started_clock = -1.0
	surplace_rearm_seconds = 0.0
	surplace_rearm_positions.clear()
	braking_accel = 0.0
	sprint_kick_remaining = 0.0
	look_back_duration = 3.0
	decision_clock = 0.0
	wheel_burst_until = -1.0
	passing_lane = -1.0
	waits_to_go_round = false
	observed_opponent_lane = -1.0
	opponent_lateral_speed = 0.0
	early_positioning = false
	plan_ready = false
	state = "START"
	has_rolled = false
	initiative_taken = false
	waiting_seconds = 0.0
	attack_seen_at = -1.0
	react_until = -1.0
	reaction_pending = false
	surplace_seconds = 0.0
	longest_surplace_seconds = 0.0
	surplace_exhausted = false
	rolling_reset_seconds = 0.0
	rolling_reset_positions.clear()
	sprint_start_clock = -1.0
	sprint_start_remaining_m = -1.0
	sprint_start_estimate_s = -1.0
	banking_setup_lane = -1.0
	advantage_seconds = 0.0
	player_acceleration = 0.0
	previous_closing_speed = 0.0
	wheel_chase_active = false
	wheel_settled_seconds = 0.0
	momentum_finish_active = false
	look_back_weight = 0.0
	look_back_side = 1.0
	next_look_back_clock = -1.0
	look_back_started_clock = -1.0
	opponent_visible = true
	last_seen_player_speed = 0.0

func prepare_tactics() -> void:
	if not initialized or cp.size() != 2: return
	# Peak/CP and the duration supported by W' distinguish an explosive rider
	# from a diesel, including custom riders whose label says something else.
	var peak_ratio := pmax[1] / maxf(cp[1], 1.0)
	var reserve_duration := wmax[1] / maxf(pmax[1] - cp[1], 1.0)
	sprint_bias = clampf(0.65 * clampf((peak_ratio - 3.0) / 4.0, 0.0, 1.0)
		+ 0.35 * clampf((42.0 - reserve_duration) / 24.0, 0.0, 1.0), 0.0, 1.0)
	launch_seconds = clampf(lerpf(29.0, 11.0, sprint_bias) * rng.randf_range(0.85, 1.15), 8.0, 35.0)
	prefers_lead = rng.randf() < lerpf(0.90, 0.15, sprint_bias)
	patience_seconds = clampf(lerpf(2.5, 8.0, sprint_bias) * rng.randf_range(0.8, 1.2), 2.0, 9.5)
	reaction_seconds = rng.randf_range(0.25, 0.80)
	# A diesel cannot afford to save everything for a low-powered final kick.
	# Commit around the first lap; mixed riders go later, pure sprinters wait.
	# Use actual capacity ratios, including custom riders and day form.
	long_attack_progress = clampf(lerpf(0.28, 0.66, sprint_bias) + rng.randf_range(-0.035, 0.035), 0.25, 0.65) if sprint_bias < 0.65 else 1.0
	# Occasional first-lap moves from endurance capacities, including custom riders.
	if sprint_bias < 0.65 and rng.randf() < lerpf(0.35, 0.15, sprint_bias):
		long_attack_progress = minf(long_attack_progress, rng.randf_range(0.25, 0.31))
	look_rng.seed = rng.randi()
	surplace_rng.seed = rng.randi()
	plan_ready = true

## Over which shoulder a leader looks back: the right one (outside), where a chaser can come past.
## Only over the left one (-1) when the chaser really rides lower on the track.
const LOWER_CHASER_M := 0.25
static func look_side(own_lane: float, chaser_lane: float) -> float:
	return -1.0 if chaser_lane < own_lane - LOWER_CHASER_M else 1.0

func _look_duration(speed: float) -> float:
	return lerpf(3.0, 0.8, clampf((speed * 3.6 - 20.0) / 40.0, 0.0, 1.0))

func _look_forward_pause(speed: float) -> float:
	return lerpf(1.0, 4.0, clampf((speed * 3.6 - 20.0) / 40.0, 0.0, 1.0))

func _update_look_back(dt: float, clock: float, positions: Array[float], speeds: Array[float], lanes: Array[float], opponent_finished: bool) -> void:
	var may_look := not sprint_started[1] and not opponent_finished and positions[1] > positions[0] and (has_rolled or speeds[1] > 0.3) and clock >= 4.0
	if not may_look:
		look_back_weight = move_toward(look_back_weight, 0.0, dt / LOOK_BACK_TURN_S)
		look_back_started_clock = -1.0
		next_look_back_clock = -1.0
		return
	if next_look_back_clock < 0.0: next_look_back_clock = clock + _look_forward_pause(speeds[1]) * look_rng.randf_range(0.92, 1.08)
	if look_back_started_clock < 0.0 and clock >= next_look_back_clock:
		look_back_started_clock = clock
		look_back_duration = _look_duration(speeds[1])
		look_back_side = look_side(lanes[1], lanes[0])
	if look_back_started_clock >= 0.0:
		var elapsed := clock - look_back_started_clock
		look_back_weight = smoothstep(0.0, LOOK_BACK_TURN_S, elapsed) * (1.0 - smoothstep(look_back_duration - LOOK_BACK_TURN_S, look_back_duration, elapsed))
		if elapsed >= look_back_duration:
			look_back_weight = 0.0
			look_back_started_clock = -1.0
			next_look_back_clock = clock + _look_forward_pause(speeds[1]) * look_rng.randf_range(0.92, 1.08)

func _observe_attack(dt: float, clock: float, positions: Array[float], speeds: Array[float], opponent_finished: bool) -> bool:
	var gap := positions[0] - positions[1]
	opponent_visible = not opponent_finished and (gap >= -PERIPHERAL_SIGHT_M or look_back_weight >= LOOK_BACK_SIGHT_WEIGHT)
	if not opponent_visible:
		# No rearward speed/acceleration information between glances. Forget
		# unconfirmed threats; a response to an already seen attack may continue.
		previous_player_speed = -1.0
		previous_closing_speed = 0.0
		player_acceleration = 0.0
		attack_seen_at = -1.0
		reaction_pending = false
		return not opponent_finished and clock <= react_until
	last_seen_player_speed = speeds[0]
	var acceleration := (speeds[0] - previous_player_speed) / dt if previous_player_speed >= 0.0 else 0.0
	player_acceleration = clampf(acceleration, -3.0, 3.0)
	previous_player_speed = speeds[0]
	var closing_speed := speeds[0] - speeds[1]
	var opening_acceleration := (closing_speed - previous_closing_speed) / dt
	previous_closing_speed = closing_speed
	var threat := not opponent_finished and (closing_speed > 0.2
		or (maxf(acceleration, opening_acceleration) > 0.25 and speeds[0] > 3.0 and closing_speed > -0.15) or gap > 3.5)
	# A normal matched standing acceleration is not a tactical attack.
	if clock < 4.0 and gap <= 3.5 and closing_speed < 0.7: threat = false
	# Nor is coming back to the wheel, or passing calmly, during the opening lap.
	if opening and speeds[0] < 9.0 and (closing_speed < OPENING_ATTACK_CLOSING_MPS or speeds[0] < 6.0) and MASS * speeds[0] * player_acceleration < OPENING_ATTACK_POWER: threat = false
	if threat:
		if attack_seen_at < 0.0: attack_seen_at = clock
		# The wheel in front and a rearward glance both give direct sight of
		# the acceleration. Respond within roughly one simulation step.
		if clock - attack_seen_at >= clampf(reaction_seconds * 0.15, 0.04, 0.12): react_until = clock + 2.0
	else:
		attack_seen_at = -1.0
	reaction_pending = threat and clock > react_until
	return clock <= react_until

func _can_finish_from_momentum(remaining: float, gap: float, positions: Array[float], speeds: Array[float], lanes: Array[float], finished: Array[float]) -> bool:
	if remaining > momentum_range_m or gap < 0.0 or gap > 25.0 or speeds[1] < 8.0 or speeds[1] - speeds[0] < 0.6: return false
	var seconds_left := remaining / speeds[1]
	var solo_power := road_power(speeds[1], 1.0) / DRIVETRAIN
	var adjusted_cp := cp[1] * (1.0 - 0.10 * fatigue[1])
	# Budget the unsheltered run-in plus a conservative height-change margin.
	var energy_needed := maxf(0.0, solo_power - adjusted_cp) * seconds_left * 1.15 + MASS * G * 2.0
	if wprime[1] < energy_needed or solo_power > pmax[1] * (1.0 - 0.25 * fatigue[1]): return false
	return _inner_corridor_clear(1, _overtaking_lane(lanes[0], lanes[1]), positions, speeds, lanes, finished)

## House rule for virtual riders: whoever wants to pass goes round the outside, unless the leader leaves
## at least one and a half rider widths free underneath. Someone already riding higher stays outside.
## When no bicycle fits above the leader, only the inside remains.
const PASSING_ROOM_M := 1.05
const RIDER_WIDTH_M := 0.85
const INSIDE_ROOM_M := 1.5 * RIDER_WIDTH_M
func _inside_open(leader_lane: float, own_lane: float) -> bool:
	return leader_lane - TRACK_LANE_POSITIONS[0] >= INSIDE_ROOM_M and own_lane <= leader_lane + 0.3

func _overtaking_lane(leader_lane: float, own_lane: float) -> float:
	if leader_lane + PASSING_ROOM_M > TRACK_LANE_POSITIONS[-1] or _inside_open(leader_lane, own_lane): return TRACK_LANE_POSITIONS[0]
	return minf(TRACK_LANE_POSITIONS[-1], leader_lane + 1.2)

## Keep one reserved line instead of following every small movement of the leader.
func _reserve_passing_lane(leader_lane: float, own_lane: float) -> float:
	var wanted := _overtaking_lane(leader_lane, own_lane)
	var fits := passing_lane >= leader_lane + PASSING_ROOM_M if wanted > leader_lane else passing_lane <= leader_lane - PASSING_ROOM_M
	if passing_lane < 0.0 or not fits or (absf(passing_lane - wanted) > 1.0 and absf(opponent_lateral_speed) < 0.1): passing_lane = wanted
	return passing_lane

func _defend_wheel(dt: float, reacting: bool, gap: float, speeds: Array[float], draft: float, remaining: float, opponent_finished: bool) -> bool:
	if gap < 0.0 and (speeds[0] < speeds[1] - 0.2 or (speeds[0] <= speeds[1] + 0.2 and player_acceleration <= 0.2) or not reacting):
		wheel_chase_active = false
		return false
	# Never slow down together to a standstill behind a wheel: at walking pace the chase is over.
	if opening and not reacting and gap <= 6.0 and speeds[0] < OPENING_LEAD_MPS:
		wheel_chase_active = false
		return false
	# Commit to the pursuit until capture, rather than saving a final kick
	# while the opponent is escaping. Actual CP/W' and peak power limit it.
	var final_pass := remaining <= maxf(35.0, speeds[1] * 4.0) and gap <= 3.5
	if opponent_finished or gap < -30.0 or final_pass or momentum_finish_active:
		wheel_chase_active = false
		return false
	if not wheel_chase_active:
		if not reacting or (gap <= 3.5 and speeds[0] <= speeds[1] + 0.2 and player_acceleration <= 0.2): return false
		wheel_chase_active = true
		wheel_burst_until = decision_clock + SPRINT_KICK_SECONDS
		wheel_settled_seconds = 0.0
	var settled := gap <= 3.5 and absf(speeds[0] - speeds[1]) <= 0.35 and draft > 0.2 and player_acceleration < 0.15
	wheel_settled_seconds = wheel_settled_seconds + dt if settled else 0.0
	var shelter_power := road_power(speeds[1], clampf(1.0 - 0.69 * draft, 0.31, 1.0)) / DRIVETRAIN
	# A time-based launch window is not a reason to abandon shelter during
	# an ongoing hard attack. Release only after a genuinely easier phase.
	if wheel_settled_seconds >= WHEEL_SETTLE_SECONDS and shelter_power < cp[1] * 0.95:
		wheel_chase_active = false
		return false
	return true

func _wheel_power(gap: float, speeds: Array[float], aero: float) -> float:
	# Acceleration feed-forward and gap/closing-speed feedback keep the wheel
	# through an attack, then naturally ease off when shelter is regained.
	var gap_error := maxf(0.0, gap - 2.7) if gap < 1.2 else gap - 2.7
	var speed_error := maxf(0.0, speeds[0] - speeds[1]) if gap < 1.2 else speeds[0] - speeds[1]
	var acceleration := clampf(player_acceleration + 1.6 * speed_error + 0.6 * gap_error, -1.5, 3.0)
	var demand := maxf(0.0, (road_power(speeds[1], aero) + MASS * maxf(speeds[1], 2.5) * acceleration) / DRIVETRAIN)
	# No eight-second cutoff or protected final-sprint reserve: an opening
	# gap justifies spending whatever is physically available now. Feedback
	# eases power as we close, and _phys_power charges every joule of W'.
	if decision_clock < wheel_burst_until and (speeds[0] > speeds[1] + 0.35 or player_acceleration > 0.25) and gap > -PERIPHERAL_SIGHT_M:
		demand = maxf(demand, pmax[1])
	return demand

func _consider_surplace(dt: float, clock: float, positions: Array[float], speeds: Array[float], race_progress: float, opponent_finished: bool) -> void:
	braking_accel = 0.0
	var gap := positions[0]-positions[1]
	if surplace_intent:
		# Let a willing opponent take the lead; never ignore an observed attack.
		if sprint_started[1] or surplace_exhausted or opponent_finished or gap >= 0.0 or race_progress >= 1.0/3.0 or clock-surplace_started_clock >= 15.0 or (opponent_visible and player_acceleration > 0.25 and speeds[0] > 3.0):
			surplace_intent = false
			initiative_taken = true
		else:
			braking_accel = 2.5
			return
	var eligible := sprint_bias >= 0.65 and has_rolled and clock >= 4.0 and race_progress < 1.0/3.0 and not sprint_started[1] and not surplace_exhausted and not opponent_finished and opponent_visible and gap < 0.0 and gap >= -8.0 and speeds[1] <= 8.0 and speeds[0] <= 5.5 and (player_acceleration < -0.15 or (player_acceleration <= 0.05 and speeds[0] < speeds[1]-0.5))
	if eligible and not surplace_choice_made:
		surplace_choice_made = true
		surplace_offer_speed = speeds[0]
		surplace_choices += 1
		surplace_intent = surplace_rng.randf() < SURPLACE_CHANCE
		surplace_started_clock = clock
		if surplace_intent: braking_accel = 2.5
	# No per-frame rerolls or new offer after a mere pedal tap. Both riders
	# must regroup and genuinely ride on before a new slowing episode can count.
	var regrouped := not eligible and not surplace_intent and minf(speeds[0],speeds[1]) > 2.0 and absf(gap) <= 6.0 and (gap >= 0.0 or (opponent_visible and speeds[0] > surplace_offer_speed + 1.0))
	if surplace_choice_made and regrouped:
		if surplace_rearm_positions.is_empty(): surplace_rearm_positions.assign(positions)
		surplace_rearm_seconds += dt
		if surplace_rearm_seconds >= 3.0 and minf(positions[0]-surplace_rearm_positions[0],positions[1]-surplace_rearm_positions[1]) >= 5.0:
			surplace_choice_made = false
			surplace_rearm_seconds = 0.0
			surplace_rearm_positions.clear()
	else:
		surplace_rearm_seconds = 0.0
		surplace_rearm_positions.clear()

func _surplace(dt: float, positions: Array[float], speeds: Array[float], may_wait: bool) -> bool:
	# Only genuine sustained forward riding rearms a new episode. A pedal tap
	# or creeping over the detection threshold cannot reset the ten seconds.
	if minf(speeds[0], speeds[1]) > ROLLING_RESET_SPEED_MPS:
		if rolling_reset_positions.is_empty(): rolling_reset_positions.assign(positions)
		rolling_reset_seconds += dt
		if rolling_reset_seconds >= ROLLING_RESET_SECONDS and minf(positions[0] - rolling_reset_positions[0], positions[1] - rolling_reset_positions[1]) >= ROLLING_RESET_DISTANCE_M:
			surplace_seconds = 0.0
			surplace_exhausted = false
	else:
		rolling_reset_seconds = 0.0
		rolling_reset_positions.clear()
	var together := absf(positions[0] - positions[1]) < 6.0 or (surplace_intent and positions[1] > positions[0])
	var stopped := maxf(speeds[0], speeds[1]) < SURPLACE_SPEED_MPS
	if not has_rolled or not may_wait or not together or not stopped or surplace_exhausted: return false
	surplace_seconds = minf(SURPLACE_LIMIT_S, surplace_seconds + dt)
	longest_surplace_seconds = maxf(longest_surplace_seconds, surplace_seconds)
	if surplace_seconds >= SURPLACE_LIMIT_S - 0.000001:
		surplace_exhausted = true
		initiative_taken = true
		return false
	return true

func _speed_power(target_speed: float, speed: float, aero: float, acceleration_limit: float = 1.2) -> float:
	var acceleration := clampf((target_speed - speed) * 0.9, -1.2, acceleration_limit)
	return maxf(0.0, (road_power(speed, aero) + MASS * maxf(speed, 2.5) * acceleration) / DRIVETRAIN)

func _start_sprint(clock: float, remaining: float, estimate: float) -> void:
	if sprint_started[1]: return
	sprint_started[1] = true
	sprint_kick_remaining = SPRINT_KICK_SECONDS
	look_back_weight = 0.0
	look_back_started_clock = -1.0
	next_look_back_clock = -1.0
	sprint_start_clock = clock
	sprint_start_remaining_m = remaining
	sprint_start_estimate_s = estimate

func _banking_grade(distance: float) -> float:
	if not track_point.is_valid(): return 0.0
	var low: Vector3 = track_point.call(distance, TRACK_LANE_POSITIONS[0])
	var high: Vector3 = track_point.call(distance, TRACK_LANE_POSITIONS[2])
	return (high.y - low.y) / (TRACK_LANE_POSITIONS[2] - TRACK_LANE_POSITIONS[0])

func _prepare_banking(seconds_to_attack: float, distance: float, speed: float, lane: float) -> bool:
	if not track_point.is_valid() or seconds_to_attack < 0.0 or seconds_to_attack > BANKING_SETUP_SECONDS: return false
	if banking_setup_lane >= 0.0: return true
	# Include the approach to the planned launch. Climb before the bend,
	# then spend that height on the attack, using the existing gravity model.
	var useful_bend := false
	for fraction in [0.0, 0.5, 1.0]:
		if _banking_grade(distance + maxf(speed, 6.0) * seconds_to_attack * fraction) >= BANKING_MIN_GRADE:
			useful_bend = true
	if not useful_bend: return false
	if banking_setup_lane < 0.0:
		banking_setup_lane = maxf(lane, minf(TRACK_LANE_POSITIONS[3], lane + 2.4))
	return banking_setup_lane > TRACK_LANE_POSITIONS[0] + 0.5

func _dive_line(positions: Array[float], speeds: Array[float], lanes: Array[float], finished: Array[float]) -> float:
	# Recheck the whole crossing every tick, including riders closing from
	# behind. If the inside is blocked, sprint in the available outer corridor.
	for candidate in TRACK_LANE_POSITIONS:
		if candidate > lanes[1] - 0.05: break
		if _inner_corridor_clear(1, candidate, positions, speeds, lanes, finished): return candidate
	return lanes[1]

func _choose_line(positions: Array[float], speeds: Array[float], lanes: Array[float], finished: Array[float]) -> void:
	var gap := positions[0] - positions[1]
	var target := lanes[1]
	if surplace_intent:
		target = lanes[1]
	elif state == "SETUP":
		target = early_positioning_lane if early_positioning else banking_setup_lane
	elif state == "SPRINT" and gap > 1.0 and gap < 25.0 and not momentum_finish_active and not _passing_affordable(positions, speeds):
		target = lanes[0]
	elif state == "LEAD" and gap < 0.0:
		target = TRACK_LANE_POSITIONS[0]
	elif state in ["SPRINT", "LEAD"] and gap >= 0.0 and gap < 25.0 and finished[0] < 0.0:
		# Second: round the outside, or underneath when there is ample room. Already side by side below the leader (who
		# moved up in the meantime): finish that pass, there is no way across.
		var beside_inside := gap < 2.0 and lanes[0] - lanes[1] >= 0.85
		target = lanes[1] if beside_inside else _reserve_passing_lane(lanes[0], lanes[1])
	elif state == "SPRINT" and gap < 0.0 and finished[0] < 0.0:
		# First: a sprint from the front always takes the inside, as low as is free.
		target = _dive_line(positions, speeds, lanes, finished)
	elif state == "CHASE" and gap >= 30.0:
		target = TRACK_LANE_POSITIONS[0]
	elif state == "SPRINT" and track_point.is_valid():
		target = _dive_line(positions, speeds, lanes, finished)
	elif finished[0] >= 0.0 or gap < -3.0:
		target = TRACK_LANE_POSITIONS[0]
	elif state in ["FOLLOW", "CHASE", "START"] and gap > 2.0 and gap < 30.0:
		target = lanes[0]
	elif state in ["WAIT", "SURPLACE"]:
		# Invite the opponent to lead without occupying the inside corridor.
		target = minf(TRACK_LANE_POSITIONS[-1], lanes[0] + 1.2)
	# In a tournament duel the trailing rider chooses how to pass. Keep
	# the inside corridor occupied while they approach from behind.
	var rider_behind := finished[0] < 0.0 and gap <= 0.0
	var approaching := gap >= -8.0 or (gap >= -15.0 and speeds[0] > speeds[1] + 0.35)
	var waiting_to_be_passed := state in ["WAIT", "SURPLACE"]
	if hold_line_when_approached and rider_behind and (waiting_to_be_passed or (approaching and target > lanes[1])):
		target = lanes[1]
	target = clampf(target, TRACK_LANE_POSITIONS[0], TRACK_LANE_POSITIONS[-1])
	# Moving away from an already shared corridor is a safe way to pass;
	# the inherited merge check deliberately rejects such close departures.
	var leaving_wheel := absf(lanes[1] - lanes[0]) < 0.85 and absf(target - lanes[0]) >= 1.05 and (lanes[1] - lanes[0]) * (target - lanes[0]) >= 0.0
	var clear_time := 0.85 / INSIDE_LANE_CHANGE_MPS
	var gap_after_clear := gap + (speeds[0] - speeds[1]) * clear_time
	var safe_departure := leaving_wheel and absf(gap) >= 1.99999 and signf(gap) * gap_after_clear >= 1.99999
	var matched_crossing := gap >= 1.99999 and speeds[1] <= speeds[0] + 0.35
	# Passing only needs the leader's own corridor to be behind us before we reach
	# that wheel, not the whole way to the passing line.
	var to_clear := 0.88 + (lanes[0] - lanes[1]) * signf(target - lanes[0])
	var rounding := finished[0] < 0.0 and state in ["SPRINT", "LEAD"] and gap >= 1.99999 and absf(target - lanes[0]) >= 0.88 and to_clear > 0.0
	var rounding_time := maxf(0.0, to_clear) / INSIDE_LANE_CHANGE_MPS
	var safe_rounding := rounding and gap - maxf(0.0, speeds[1] - speeds[0]) * rounding_time >= 2.2
	waits_to_go_round = rounding and not safe_rounding and gap < 6.0
	if safe_departure or matched_crossing or safe_rounding or _inner_corridor_clear(1, target, positions, speeds, lanes, finished):
		lane_targets[1] = target
	else:
		lane_targets[1] = lanes[1]

func _passing_affordable(positions: Array[float], speeds: Array[float]) -> bool:
	var remaining := maxf(0.0, race_length_m - positions[1])
	var speed := maxf(speeds[1], speeds[0] + 0.7)
	var power := road_power(speed, 1.0) / DRIVETRAIN
	var energy := maxf(0.0, power - cp[1] * (1.0 - 0.10 * fatigue[1])) * remaining / maxf(speed, 4.0) * 1.15 + MASS * G * 2.0
	return wprime[1] >= energy and power <= power_limit(1, 0.1)

func step(dt: float, clock: float, positions: Array[float], speeds: Array[float], lanes: Array[float], drafts: Array[float], finished: Array[float], _profiles: Array[int], laps: int, _difficulty: float, _credits: Array[int]) -> Array[float]:
	var output: Array[float] = [0.0, 0.0]
	if dt <= 0.0 or not initialized or positions.size() != 2 or finished[1] >= 0.0: return output
	if not plan_ready: prepare_tactics()
	if not plan_ready: return output
	decision_clock = clock
	early_positioning = false
	race_length_m = maxf(1.0, float(laps) * LAP)
	var reference_m := minf(race_length_m, REFERENCE_RACE_M)
	momentum_range_m = minf(MOMENTUM_FINISH_M, race_length_m * 2.0 / 3.0)
	var remaining := maxf(0.0, race_length_m - positions[1])
	var estimate := remaining / maxf(speeds[1], 6.0)
	# Alles telt vanaf de meet terug: de laatste 750 m zijn "de koers". Wat daarvoor komt hoort bij het afwachten en
	# positie kiezen, dat dus overal duurt tot 500 m voor de meet (Gent, 500 m lang: tot 333 m).
	var progress := clampf(1.0 - remaining / reference_m, 0.0, 1.0)
	var race_progress := clampf(1.0 - maxf(0.0, race_length_m - maxf(positions[0], positions[1])) / reference_m, 0.0, 1.0)
	var gap := positions[0] - positions[1]
	var opponent_finished := finished[0] >= 0.0
	opening = race_progress < 1.0 / 3.0 and not opponent_finished
	_update_look_back(dt, clock, positions, speeds, lanes, opponent_finished)
	var reacting := _observe_attack(dt, clock, positions, speeds, opponent_finished)
	if opponent_visible:
		opponent_lateral_speed = (lanes[0]-observed_opponent_lane)/dt if observed_opponent_lane >= 0.0 else 0.0
		observed_opponent_lane = lanes[0]
	var perceived_speeds: Array[float] = speeds
	if not opponent_visible:
		perceived_speeds = speeds.duplicate()
		perceived_speeds[0] = last_seen_player_speed
	if opponent_visible and not opponent_finished and _can_finish_from_momentum(remaining, gap, positions, speeds, lanes, finished):
		momentum_finish_active = true
		_start_sprint(clock, remaining, estimate)
	# On the wheel of a leader who leaves the inside wide open: attack there.
	if race_progress >= 1.0 / 3.0 and opponent_visible and not opponent_finished and gap >= 1.8 and gap <= 4.0 and _inside_open(lanes[0], lanes[1]) and _passing_affordable(positions, speeds):
		momentum_finish_active = true
		_start_sprint(clock, remaining, estimate)
	has_rolled = has_rolled or speeds[1] > ROLLING_RESET_SPEED_MPS
	_consider_surplace(dt,clock,positions,speeds,race_progress,opponent_finished)
	var defend_wheel := false if surplace_intent else _defend_wheel(dt, reacting, gap, perceived_speeds, drafts[1], remaining, opponent_finished)
	has_rolled = has_rolled or speeds[1] > ROLLING_RESET_SPEED_MPS
	var speed_estimate := maxf(speeds[1], 6.0)
	var seconds_to_attack := minf(estimate - launch_seconds, (race_length_m - (1.0 - long_attack_progress) * reference_m - positions[1]) / speed_estimate)
	# Any profile can turn a lasting, unclosed lead into a long winning effort.
	# Ignore momentary gaps, a closing opponent and an already depleted reserve.
	var lasting_advantage := not surplace_intent and progress >= 0.20 and -gap > (20.0 if opening and speeds[1] < 8.0 else 8.0) and perceived_speeds[0] <= speeds[1] + 0.2 and wprime[1] >= 0.30 * wmax[1]
	advantage_seconds = advantage_seconds + dt if lasting_advantage else 0.0
	if advantage_seconds >= 2.0 - 0.000001: seconds_to_attack = minf(seconds_to_attack, 0.0)
	var banking_setup := false
	if not sprint_started[1] and has_rolled and clock >= 4.0 and not reacting and not reaction_pending and not defend_wheel:
		banking_setup = _prepare_banking(seconds_to_attack, positions[1], speeds[1], lanes[1])
	# Advance a nearby launch into a banked bend, without delaying a planned
	# attack or climbing again after the effort has begun.
	var launch_from_bend := banking_setup and seconds_to_attack <= BANKING_LAUNCH_WINDOW_S and _banking_grade(positions[1]) >= BANKING_MIN_GRADE and lanes[1] >= banking_setup_lane - 0.3
	var attack_position := gap > 1.0 or gap < -8.0
	var launch_deadline := race_progress >= lerpf(0.46, 0.64, sprint_bias)
	if opponent_finished or (not surplace_intent and has_rolled and clock >= 4.0 and ((attack_position and (seconds_to_attack <= 0.0 or launch_from_bend)) or launch_deadline)):
		_start_sprint(clock, remaining, estimate)
	elif not surplace_intent and reacting and gap > -3.0 and estimate <= launch_seconds * 1.65:
		_start_sprint(clock, remaining, estimate)
	var may_wait := not prefers_lead and not initiative_taken and not reacting and not defend_wheel and not sprint_started[1] and clock >= 4.0 and race_progress < 1.0 / 3.0
	var waiting_in_surplace := _surplace(dt, positions, speeds, may_wait or surplace_intent)
	if surplace_exhausted:
		surplace_intent = false
		braking_accel = 0.0
	early_positioning = not sprint_started[1] and has_rolled and clock >= 4.0 and race_progress < 1.0 / 3.0 and not reacting and not reaction_pending and not defend_wheel and not waiting_in_surplace and not surplace_exhausted
	# Climbing the banking right after the start would bring the bicycle to a halt.
	early_positioning_lane = maxf(lanes[1], minf(TRACK_LANE_POSITIONS[3], lanes[0] + 2.4)) if speeds[1] >= OPENING_CLIMB_MPS else lanes[1]
	var aero := clampf(1.0 - 0.69 * drafts[1], 0.31, 1.0)
	var wanted := 0.0
	if surplace_intent:
		state = "SURPLACE" if waiting_in_surplace else "BRAKE"
		wanted = 0.0
	elif defend_wheel:
		state = "LEAD" if gap < 0.0 else "FOLLOW" if wheel_settled_seconds >= WHEEL_SETTLE_SECONDS else "CHASE"
		wanted = _wheel_power(gap, perceived_speeds, aero)
	elif sprint_started[1]:
		state = "SPRINT"
		var seconds_left := maxf(1.5, remaining / maxf(speeds[1] + 1.0, 4.0))
		var curve := pcurve(seconds_left, cp[1], wmax[1], pmax[1])
		var budget := cp[1] + 0.94 * wprime[1] / seconds_left
		wanted = curve * 0.98
		if sprint_kick_remaining > 0.0:
			wanted = maxf(wanted, pmax[1])
		if momentum_finish_active: wanted = maxf(wanted, road_power(speeds[1], 1.0) / DRIVETRAIN)
		if sprint_kick_remaining <= 0.0: wanted = minf(wanted, budget)
		sprint_kick_remaining = maxf(0.0, sprint_kick_remaining - dt)
	elif early_positioning:
		state = "SETUP"
		var target_speed := clampf(speeds[1] - 0.4, OPENING_LEAD_MPS, OPENING_SPEED_MPS) if gap < 1.0 else maxf(OPENING_SPEED_MPS, perceived_speeds[0])
		wanted = minf(cp[1] * 0.6 if gap < 1.0 else cp[1] + 0.12 * (pmax[1] - cp[1]), _speed_power(target_speed, speeds[1], aero, OPENING_ACCELERATION if perceived_speeds[0] < 6.0 else 1.2))
		if gap < -15.0: wanted = maxf(wanted, cp[1] * 0.35)
		if speeds[1] < 3.0: wanted = maxf(wanted, minf(cp[1] * 0.9, _speed_power(4.0, speeds[1], aero, OPENING_ACCELERATION)))
	elif banking_setup:
		state = "SETUP"
		wanted = minf(_speed_power(maxf(8.0, perceived_speeds[0] + 0.3), speeds[1], aero), cp[1] + 0.12 * (pmax[1] - cp[1]))
	elif clock < 4.0 or not has_rolled:
		state = "START"
		var start_speed := clampf(perceived_speeds[0] + 0.4, 3.0, OPENING_SPEED_MPS)
		wanted = minf(cp[1] * 0.9, _speed_power(start_speed, speeds[1], aero, OPENING_ACCELERATION))
	elif surplace_exhausted:
		state = "LEAD"
		wanted = maxf(cp[1] * 0.95, _speed_power(5.5, speeds[1], aero, 0.8))
	elif waiting_in_surplace:
		state = "SURPLACE"
	elif reacting and gap > -3.0:
		state = "CHASE"
		wanted = minf(_speed_power(perceived_speeds[0] + clampf((gap - 2.5) * 0.40, -0.5, 2.5), speeds[1], aero), cp[1] + 0.35 * (pmax[1] - cp[1]))
	elif prefers_lead and gap >= -3.0 and gap < 6.0 and not reaction_pending:
		state = "LEAD"
		wanted = cp[1] * lerpf(0.88, 1.08, progress)
		if opponent_visible: wanted = maxf(wanted, minf(_speed_power(maxf(8.0, speeds[0] + 0.7), speeds[1], aero), cp[1] + 0.18 * (pmax[1] - cp[1])))
	elif gap > 1.0 and not opponent_finished:
		state = "FOLLOW"
		var wheel_speed := minf(speeds[0], speeds[1] + 0.2) if reaction_pending else speeds[0]
		var target_speed := wheel_speed + clampf((gap - 2.7) * 0.35, -1.0, 2.0)
		wanted = minf(_speed_power(target_speed, speeds[1], aero), cp[1] + 0.20 * (pmax[1] - cp[1]))
	elif may_wait and gap > -8.0 and waiting_seconds < patience_seconds and not surplace_exhausted:
		state = "WAIT"
		waiting_seconds += dt
		wanted = minf(cp[1] * 0.60, _speed_power(minf(6.0, speeds[0] + 0.3), speeds[1], aero))
	else:
		state = "LEAD"
		initiative_taken = true
		wanted = cp[1] * lerpf(0.88, 1.08, progress)
		if surplace_exhausted: wanted = maxf(wanted, _speed_power(5.5, speeds[1], aero, 0.8))
	_choose_line(positions, speeds, lanes, finished)
	modes[1] = MODE_ATTACK if state == "SPRINT" else MODE_CHASE if state == "CHASE" else MODE_PULL if state in ["LEAD", "SETUP"] else MODE_DRAFT
	# The shared physical ceiling and reserve model apply to every phase,
	# including a response to the player. Tactics never set speed or distance.
	if waits_to_go_round:
		# Too fast to cross behind the leader: ease to that speed first.
		var crossing_speed := maxf(2.0, speeds[0] + 0.30 * (gap - 2.0))
		if speeds[1] > crossing_speed: wanted = minf(wanted, road_power(crossing_speed, aero) / DRIVETRAIN)
	wanted = _traffic_power(1, wanted, positions, speeds, lanes, finished, aero)
	output[1] = _phys_power(1, wanted, dt)
	power_w[1] = output[1]
	return output
