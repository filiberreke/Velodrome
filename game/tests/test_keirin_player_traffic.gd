extends SceneTree
class Game extends "res://main.gd":
	func _ready() -> void: set_physics_process(false)
	func _spawn_peloton() -> void: pass
	func _take_finish_photo(_winner: int) -> void: pass
	func _capture_demo_fit_sample() -> void: pass
	func _save_recording(_reason: String) -> void: pass
	func _pc_power(_dt: float) -> float: return 300.0
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run_test")
func fixture():
	var g := Game.new(); root.add_child(g)
	g.race_mode = 3; g.rider_count = 6; g._configure_peloton()
	g.keirin.phase = "FREE"; g.keirin.exit_time = 0.0
	g.distances.assign([900.0, 900.4, 950.0, 960.0, 970.0, 980.0])
	g.speeds.assign([20.0, 5.0, 12.0, 12.0, 12.0, 12.0])
	g.lane_offsets.fill(g.LANES[0]); g.x_ai.lane_targets.fill(g.LANES[0])
	g.player_lane = 0
	return g
func run_test() -> void:
	var g = fixture()
	g.distances[1] = 903.0
	g.keirin._free_step(g, 0.25, 10.25)
	check(g.distances[0] <= g.distances[1] - 2.0 + 0.001, "Human player cannot ride through a slower rider in the same lane")
	check(g.speeds[0] < 15.0, "Slower rider in the same lane caps human speed")
	g.free()
	# A rider in another lane is passed freely.
	g = fixture()
	g.distances[1] = 903.0
	g.lane_offsets[1] = g.LANES[2]; g.x_ai.lane_targets[1] = g.LANES[2]
	g.keirin._free_step(g, 0.25, 10.25)
	check(g.distances[0] > g.distances[1], "Human player passes a slower rider in another lane")
	check(g.speeds[0] > 15.0, "Rider in another lane does not cap human speed")
	g.free()
	# The whole track can be used, not only three corridors.
	g = fixture()
	g.speeds.fill(15.0); g.distances.assign([900.0, 950.0, 960.0, 970.0, 980.0, 990.0])
	g.player_lane = 8
	for i in range(40): g.keirin._free_step(g, 0.1, 10.1 + i * 0.1)
	check(g.lane_offsets[0] > g.LANES[2] + 0.5, "Human can steer beyond the third corridor")
	g.free()
	# Steering into an occupied corridor is refused by the shared lateral constraint.
	g = fixture()
	g.speeds.fill(15.0); g.distances[1] = 900.1
	g.lane_offsets[1] = g.LANES[1]; g.x_ai.lane_targets[1] = g.LANES[1]
	g.player_lane = 1
	g.keirin._free_step(g, 0.1, 10.1)
	check(g.lane_offsets[0] < g.LANES[1] - 0.01, "Human cannot steer into an occupied corridor")
	g.free()
	# A fast AI rider is blocked by the player ahead in the same lane.
	g = fixture()
	g.distances[0] = 903.0; g.distances[1] = 900.0
	g.speeds[0] = 5.0; g.speeds[1] = 20.0
	g.keirin._free_step(g, 0.25, 10.25)
	check(g.distances[1] <= g.distances[0] - 1.99, "AI cannot ride through the player")
	g.free()
	# Between AI riders too, including diagnostic rider zero.
	g = fixture(); g.x_ai.all_ai = true
	g.distances[1] = 903.0
	g.keirin._free_step(g, 0.25, 10.25)
	check(g.distances[0] <= g.distances[1] - 1.99, "AI diagnostic rider cannot ride through slower traffic")
	g.free()
	g = fixture()
	g.distances[1] = 900.0; g.distances[2] = 903.0
	g.speeds[1] = 20.0; g.speeds[2] = 5.0
	g.keirin._free_step(g, 0.25, 10.25)
	check(g.distances[1] <= g.distances[2] - 1.99, "AI cannot ride through another AI rider")
	g.free()
	print("KEIRIN_PLAYER_TRAFFIC failures=", failures)
	quit(1 if failures else 0)
