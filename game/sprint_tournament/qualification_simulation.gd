extends "res://main.gd"
## Runs the normal flying-start and solo race steps with a power-budgeted rider.

const STEP := 1.0 / 60.0
const DEADLINE := 300.0
var budget := preload("res://x_scratch_ai.gd").new()

func _enter_tree() -> void: pass
func _ready() -> void: set_physics_process(false)
func _spawn_peloton() -> void: pass
func _save_recording(_reason: String) -> void: pass
func _take_finish_photo(_winner: int) -> void: pass
func _capture_demo_fit_sample() -> void: pass

func measure(rider: Dictionary, venue_id: String, discipline: String, strength: float = 100.0, form: float = 1.0) -> Dictionary:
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
