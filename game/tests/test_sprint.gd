extends SceneTree
## Production scratch AI and race physics, with fixed head-to-head race settings.
class Race extends "res://main.gd":
	var photos: Array[int] = []
	func _ready() -> void: set_physics_process(false)
	func _spawn_peloton() -> void: pass
	func _take_finish_photo(winner: int) -> void: photos.append(winner)
	func _save_recording(_reason: String) -> void: pass
	func _register_performance() -> void: pass
	func _capture_demo_fit_sample() -> void: pass
	func _record_ai_performances() -> void: pass

const Ride := preload("res://atproto_ride.gd")
const Catalog := preload("res://performance_catalog.gd")
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func fixture(venue_id: String = "velodrome"):
	var game := Race.new()
	root.add_child(game)
	game.VenueRuntime.configure(game, game.VenueCatalog.find(venue_id))
	game.race_mode = game.SPRINT_MODE
	# Values left behind by a previous race must never alter sprint settings.
	game.rider_count = 16
	game.race_laps = 40
	game._configure_peloton()
	return game

func run() -> void:
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		var game = fixture(venue_id)
		check(game.rider_count == 2 and game.race_laps == 3, "Sprint always has two riders and three laps")
		check(is_equal_approx(game._race_length(), 3.0 * game.LAP), "Distance follows the selected venue")
		check(game.distances == [0.0, 0.0] and game.lane_offsets[0] != game.lane_offsets[1], "Both riders start side by side at the finish line")
		check(game.x_ai.get_script() == preload("res://sprint_ai.gd"), "Sprint uses its own tactics over scratch physiology")
		check(game.x_ai.initialized and game.x_ai.cp.size() == 2, "Scratch physiology is configured for the selected opponent")
		game.demo_launch_watts = 300.0
		game._begin_riding()
		check(game.start_state == "RACING" and game.neutral_start.elapsed == 0.0, "Three racing laps start without a neutral lap")
		var dt := 0.1
		while not game._all_riders_finished() and game.clock < 300.0:
			game.clock += dt
			game._advance_race(dt)
		check(game._all_riders_finished(), "Player and AI complete the sprint at " + venue_id)
		for rider in range(2):
			check(game.lap_times[rider].size() == 3, "Each rider completes exactly three laps")
			check(is_equal_approx(game.distances[rider], game._race_length()), "Finish is at the third crossing")
		check(game._winner_index() == (0 if game.finish_times[0] < game.finish_times[1] else 1), "First finish time wins")
		check(game._hud_race_lap() == 3, "HUD stays within the fixed lap count")
		check(game.x_ai.sprint_started[1], "Existing scratch AI performs its final sprint")
		print("SPRINT_RACE venue=%s distance=%.3f times=%s" % [venue_id, game._race_length(), game.finish_times])
		game.free()
	# Both riders cross within one tick; interpolation, rather than iteration order, picks the winner.
	for player_wins in [true, false]:
		var game = fixture()
		game.start_state = "RACING"
		game.running = true
		game.clock = 60.0
		game.distances.assign([749.9 if player_wins else 749.0, 749.0 if player_wins else 749.9])
		game.speeds.fill(15.0)
		game.baseline_speed = 15.0
		game.watts = 300.0
		game.clock += 0.1
		game._advance_race(0.1)
		check(game._all_riders_finished(), "Both close finishes are registered in the same step")
		check(game._winner_index() == (0 if player_wins else 1), "Physical crossing order decides either winner")
		check(game.photos == [0 if player_wins else 1], "Finish photo follows the actual winner")
		game.free()
	# Results continue the real AI simulation when the player finishes first.
	var game = fixture()
	game.start_state = "RACING"
	game.finished = true
	game.finish_times[0] = 60.0
	game.distances.assign([750.0, 700.0])
	game.speeds.assign([14.0, 14.0])
	game.clock = 60.0
	game.finish_overlay = ColorRect.new()
	game.add_child(game.finish_overlay)
	game._refresh_fullscreen_results()
	check(game.results_completion.active, "Visible sprint results complete the remaining opponent")
	for frame in range(1000):
		await process_frame
		if not game.results_completion.active: break
	check(game._all_riders_finished() and game.finish_times[0] == 60.0, "AI completion preserves the player's result")
	game.free()
	var entry := {"id":"sprint-test", "kind":"race", "race_mode":11, "power_source":"physical", "result_final":true,
		"started_unix":1800000000, "ended_unix":1800000060, "duration_s":60.0, "distance_m":750.0,
		"event_distance_m":750, "participants":2, "difficulty":80, "result":{"rank":1,"finish_seconds":60.0}}
	check(Ride.eligible(entry), "Completed measured sprint can sync")
	var encoded := Ride.encode(entry)
	check(encoded.race.category.discipline == "h2hSprint", "Sync uses a distinct sprint discipline")
	check(Ride.decode(encoded).race_mode == 11, "Sprint sync round trip keeps its mode")
	entry.race_mode = 10
	check(not Ride.eligible(entry), "Omnium aggregate remains excluded from individual ride sync")
	check(Catalog.MODES[11] == "SPRINT_TITLE" and Catalog.RULES[11] == ["rank"], "Sprint appears in ride history and performance records")
	print("SPRINT failures=", failures)
	quit(0 if failures == 0 else 1)
