extends RefCounted
## Deterministic pacing and wake geometry. No race state or trainer commands.
signal speed_changed(kmh: int)
signal gesture_requested(action: String)
var LAP := 250.0
const DEFAULT_START_KMH := 30
const MIN_START_KMH := 10
const MAX_START_KMH := 60
const STEP_SECONDS := 60.0
const MAX_DRAFT := 0.60
## Pacer vehicles; gaps are origin to origin. The stayer motor's roller ends 1.50 m behind
## its origin and the rider's front tyre is 0.92 m ahead of the rider origin, so following at
## 2.55 m leaves 13 cm between tyre and roller, as stayers ride.
const MOTORS := {
	"derny": {"max_draft": 0.60, "full_gap": 4.0, "end_gap": 14.0, "min_gap": 1.5, "follow_gap": 2.8, "tail": 0.77, "max_start_kmh": 60},
	"stayer": {"max_draft": 0.75, "full_gap": 4.5, "end_gap": 16.0, "min_gap": 1.3, "follow_gap": 2.55, "tail": 1.50, "max_start_kmh": 80},
}
const FRONT_TYRE := 0.92
const MAX_SHELTER := 0.75
var motor_kind := "derny"
var max_draft := MAX_DRAFT
const LOSS_GAP_M := 15.0
const LOSS_SECONDS := 5.0
const REJOIN_GAP_M := 5.0
## How the motor sets the pace: 1 km/h faster every minute, always the same, or faster blocks with recovery.
const TEMPOS := ["steps", "steady", "blocks"]
var tempo := "steps"
var block_count := 4
var block_minutes := 3
var rest_minutes := 2
var block_rise_kmh := 5
var waits := true ## Chosen before the start. Otherwise the training ends when you lose the wheel.
var part := 0 ## Blocks: even is the starting speed, odd is a faster block.
var held_seconds := 0.0 ## In the wheel at the present speed.
var start_speed_kmh := DEFAULT_START_KMH
var runup_start_kmh := 20.0
var phase := "IDLE"
var derny_distance := 0.0
var runup_distance := 0.0
var elapsed := 0.0
var step_elapsed := 0.0
var target_kmh := 20.0
var completed_kmh := 0
var loss_seconds := 0.0
var reason := ""
var automatic_pacing := true
var announced_step := false
var look_cooldown := 10.0
var waiting := false ## You lost the wheel: the derny slows down until you are back.
var rejoining := false ## Back in the wheel: gently up to the old speed again.
var pace_kmh := 0.0 ## What the motor rides while waiting or rejoining.

func running() -> bool: return phase in ["RUNUP", "PACE"]
func configure_motor(kind: String) -> void:
	if running(): return
	motor_kind = kind if MOTORS.has(kind) else "derny"
	max_draft = MOTORS[motor_kind].max_draft
func motor() -> Dictionary: return MOTORS[motor_kind]
func follow_gap() -> float: return MOTORS[motor_kind].follow_gap
func max_start_kmh() -> int: return MOTORS[motor_kind].max_start_kmh
func shelter(gap: float, lateral: float) -> float: return draft_reduction(gap, lateral, MOTORS[motor_kind])
func start(at: float, chosen_start_kmh: float = DEFAULT_START_KMH) -> void:
	start_speed_kmh = clampi(roundi(chosen_start_kmh),MIN_START_KMH,max_start_kmh())
	runup_start_kmh = minf(20.0,start_speed_kmh*2.0/3.0)
	phase = "RUNUP"
	derny_distance = at + 3.0
	runup_distance = 0.0
	elapsed = 0.0
	step_elapsed = 0.0
	held_seconds = 0.0
	part = 0
	target_kmh = runup_start_kmh
	completed_kmh = 0
	loss_seconds = 0.0
	reason = ""
	automatic_pacing = true
	announced_step = false
	look_cooldown = 10.0
	waiting = false
	rejoining = false

func stop(message: String) -> void:
	if not running(): return
	phase = "RESULT"
	reason = message

static func draft_reduction(gap: float, lateral: float, spec: Dictionary = {}) -> float:
	# Origin-to-origin spacing; no shelter beside or ahead of the motorbike.
	if spec.is_empty(): spec = MOTORS.derny
	var end_gap: float = spec.end_gap
	if gap <= spec.min_gap or gap >= end_gap or absf(lateral) >= 1.0: return 0.0
	var longitudinal := minf(1.0, (end_gap - gap) / (end_gap - float(spec.full_gap)))
	return float(spec.max_draft) * longitudinal * pow(1.0 - absf(lateral), 2.0)

static func next_speed(speed: float, power: float, reduction: float, dt: float) -> float:
	var drag := .5 * 1.20 * .334 * speed * speed * (1.0 - clampf(reduction, 0, MAX_SHELTER))
	var rolling := .004 * 80.0 * 9.81
	var drive := maxf(0.0, power) * .975 / maxf(speed, 2.5)
	return maxf(0.0, speed + (drive - drag - rolling) / 80.0 * dt)

func advance(dt: float, metric: float, player_distance: float, player_metric: float, actual_speed_mps: float = -1.0, lateral: float = 0.0, player_kmh: float = 0.0) -> void:
	if not running() or dt <= 0.0: return
	var travel := (actual_speed_mps if actual_speed_mps >= 0 else target_kmh/3.6) * dt
	derny_distance += travel / maxf(.5, metric)
	var gap := (derny_distance - player_distance) * maxf(.5, player_metric)
	look_cooldown -= dt
	if phase == "RUNUP":
		runup_distance += travel / maxf(.5, metric)
		target_kmh = lerpf(runup_start_kmh, float(start_speed_kmh), clampf(runup_distance / LAP, 0, 1))
		if runup_distance >= LAP:
			phase = "PACE"
			elapsed = 0.0
			step_elapsed = 0.0
			target_kmh = start_speed_kmh
			gesture_requested.emit("speed_up")
			speed_changed.emit(start_speed_kmh)
	else:
		elapsed += dt
		_follow(dt, gap, player_kmh, actual_speed_mps*3.6)
		# A step is a minute in the wheel, not a minute on the clock.
		if in_wheel(gap, lateral) and not waiting and not rejoining:
			step_elapsed += dt
			held_seconds += dt
		if held_seconds + .000001 >= STEP_SECONDS:
			completed_kmh = maxi(completed_kmh,roundi(target_kmh))
			held_seconds = maxf(0,held_seconds-STEP_SECONDS)
		var remaining := next_change()
		if remaining >= 0 and remaining <= .000001: _next_part()
		elif remaining >= 0 and remaining <= 1.5 and not announced_step:
			announced_step = true
			gesture_requested.emit("speed_up" if tempo == "steps" or part%2 == 0 else "slow_down")
			look_cooldown = maxf(look_cooldown,3)
	if running() and look_cooldown <= 0.0:
		gesture_requested.emit("look_back")
		look_cooldown = 5.0 if gap > 5.0 else 16.0

func step_seconds() -> float:
	return STEP_SECONDS if tempo != "blocks" else 60.0*(rest_minutes if part%2 == 0 else block_minutes)

## The first part at the starting speed is the warm-up, after the last block it is the cool-down.
func blocks_done() -> bool: return part >= block_count*2

## Seconds in the wheel until the motor changes speed by itself, or -1 when it does not.
func next_change() -> float:
	if phase != "PACE" or not automatic_pacing or tempo == "steady" or (tempo == "blocks" and blocks_done()): return -1.0
	return maxf(0.0,step_seconds()-step_elapsed)

func _next_part() -> void:
	step_elapsed = maxf(0,step_elapsed-step_seconds())
	part += 1
	_set_target(target_kmh+1 if tempo == "steps" else _block_kmh())

func _block_kmh() -> float: return start_speed_kmh+(block_rise_kmh if part%2 == 1 else 0)

func _set_target(kmh: float) -> void:
	announced_step = false
	held_seconds = 0.0
	target_kmh = kmh
	speed_changed.emit(roundi(kmh))

func can_resume_automatic() -> bool: return phase == "PACE" and not automatic_pacing and tempo != "steady"

## Back from your own pace to the plan: a new minute, or the start of the present block.
func resume_automatic() -> void:
	if not can_resume_automatic(): return
	automatic_pacing = true
	step_elapsed = 0.0
	if tempo == "blocks" and target_kmh != _block_kmh():
		gesture_requested.emit("speed_up" if _block_kmh() > target_kmh else "slow_down")
		_set_target(_block_kmh())

## Half of the shelter or more.
func in_wheel(gap: float, lateral: float) -> bool: return shelter(gap, lateral) >= max_draft*.5

func _follow(dt: float, gap: float, player_kmh: float, motor_kmh: float) -> void:
	loss_seconds = loss_seconds + dt if gap > LOSS_GAP_M else 0.0
	if waiting and gap <= REJOIN_GAP_M:
		waiting = false
		rejoining = true
	elif not waiting and loss_seconds >= LOSS_SECONDS:
		if not waits:
			stop(String(TranslationServer.translate("DERNY_LOST")))
			return
		waiting = true
		rejoining = false
		gesture_requested.emit("look_back")
	if waiting: pace_kmh = clampf(player_kmh-clampf(gap/3.0,5.0,20.0),0.0,target_kmh)
	elif rejoining:
		pace_kmh = target_kmh
		if motor_kmh >= target_kmh-.5: rejoining = false

static func required_power(speed_mps: float, reduction: float, grade_pct: float = 0.0) -> float:
	var v := maxf(0, speed_mps)
	var aero := .5 * 1.20 * .334 * v * v * (1-clampf(reduction,0,MAX_SHELTER))
	return maxf(0, (aero + .004 * 80 * 9.81 + 80 * 9.81 * grade_pct / 100) * v / .975)

func take_manual_control() -> void:
	if phase != "PACE" or not automatic_pacing: return
	automatic_pacing = false
	step_elapsed = 0
	announced_step = false

func change_tempo(direction: int) -> bool:
	if phase != "PACE" or direction == 0: return false
	take_manual_control()
	var changed := maxf(MIN_START_KMH,target_kmh+(1 if direction > 0 else -1))
	if changed == target_kmh: return false
	step_elapsed = 0
	gesture_requested.emit("speed_up" if direction > 0 else "slow_down")
	_set_target(changed)
	return true

static func lane_at_speed(speed_kmh: float, initial_kmh: float) -> float:
	# Existing track: lowest riding corridor 1.18 m; blue line painted 3.53–3.58 m.
	var steps := floori(maxf(0,speed_kmh-initial_kmh)/5.0)
	return minf(3.55,1.18 + steps*.60)
