extends RefCounted
## Unrestricted acceleration before the timed start, using the same solo physics as the race.
const SoloPhysics := preload("res://pursuit_pacer.gd")
var elapsed := 0.0
var distance_offset := 0.0
var length_m := 0.0

func reset() -> void:
	elapsed = 0.0
	distance_offset = 0.0
	length_m = 0.0

static func lap_run_up_length(lap: float) -> float:
	return lap * roundf(500.0 / lap)

func begin(game, run_up_length: float) -> void:
	reset()
	length_m = run_up_length
	game.start_state = "RUN_UP"

func remaining_marker(game) -> int:
	return maxi(50, ceili(maxf(0.0, length_m - game.distances[0]) / 50.0) * 50)

func notice(game) -> String:
	if game.race_mode in [game.FLYING_LAP_MODE, game.FLYING_200_MODE]:
		return TranslationServer.translate("FLYING_LAP_RUN_UP") % roundi(maxf(0.0, length_m - game.distances[0]))
	return "Aanloopronde — nog %d m tot start" % remaining_marker(game)

func step(game, dt: float) -> void:
	if dt <= 0.0: return
	var previous: float = game.distances[0]
	var speed_before: float = game.speeds[0]
	var lane_before: float = game.lane_offsets[0]
	game.draft_strengths.fill(0.0)
	game.draft_leaders.fill(-1)
	if game.race_mode == game.FLYING_LAP_MODE and game.flying_lap_with_leadout:
		game.flying_lap_leadout.step(dt)
	else:
		var height: Array[float] = game._pursuit_move_lanes(dt)
		var result: Dictionary = SoloPhysics.advance(game, previous, speed_before, game.watts, dt, game.lane_offsets[0], game._rider_distance(0, 0.0), height[0], absf(game.lane_offsets[0] - lane_before))
		game.speeds[0] = float(result.speed)
		game.distances[0] = previous + float(result.step)
	if game.distances[0] >= length_m:
		# Keep both clocks and the physical bike continuous across this tick.
		var travelled: float = game.distances[0] - previous
		var fraction: float = clampf((length_m - previous) / maxf(travelled, 0.000001), 0.0, 1.0)
		game.distances[0] = 0.0
		game.speeds[0] = lerpf(speed_before, game.speeds[0], fraction)
		game.lane_offsets[0] = lerpf(lane_before, game.lane_offsets[0], fraction)
		elapsed += dt * fraction
		distance_offset = length_m
		game._finish_flying_start()
		var remaining: float = dt * (1.0 - fraction)
		if remaining > 0.0:
			game.clock += remaining
			game._update_race(remaining)
	else:
		elapsed += dt
		game.baseline_speed = game.speeds[0]
	game._capture_demo_fit_sample()
