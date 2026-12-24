extends SceneTree
## godot --headless --path game --script res://tests/test_pursuit_start_sprint.gd
## Rides the pursuit opponent through the real race loop on every venue and compares the
## finish time with the bundled base time of that rider.

const Catalog := preload("res://rider_catalog.gd")
const Pacer := preload("res://pursuit_pacer.gd")
const Solo := preload("res://sprint_omnium/sprint_omnium_solo.gd")
const Qualification := preload("res://sprint_tournament/sprint_qualification.gd")
const Venues := preload("res://venues/venue_catalog.gd")
class Model extends "res://main.gd":
	func _ready() -> void: set_physics_process(false)
	func _spawn_peloton() -> void: pass
	func _take_finish_photo(_winner: int) -> void: pass
	func _save_recording(_reason: String) -> void: pass
	func _capture_demo_fit_sample() -> void: pass

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var solo := Solo.new()
	check(Pacer.START_SPRINT_S == solo.kilo_start_s and Pacer.START_SPRINT_SHARE == solo.kilo_start_share, "Pursuit and sprint omnium share one start sprint")
	var cfg := ConfigFile.new()
	Catalog.read_config("res://config/riders_config.example.cfg", cfg)
	var times := Qualification.new()
	times.load_times()
	var riders := {}
	for rider in Catalog.entries(cfg):
		if rider.slot in range(100, 201) and not riders.has(rider.profile): riders[rider.profile] = rider
	for venue: String in Venues.available_ids():
		for profile: int in riders:
			for distance in [1000, 4000]:
				_ride(times, riders[profile], venue, distance)
	print("PURSUIT_START_SPRINT failures=%d" % failures)
	quit(1 if failures > 0 else 0)

func _ride(times: Qualification, rider: Dictionary, venue: String, distance: int) -> void:
	var game := Model.new()
	root.add_child(game)
	game.VenueRuntime.configure(game, Venues.find(venue))
	game.race_mode = 4
	game.pursuit_opponent_percent = 100.0
	game.race_laps = roundi(distance / game.LAP)
	game.pursuit_opponent_config = rider
	game._configure_peloton()
	game._prepare_pursuit({}, float(rider.cp_w))
	game.watts = 300.0
	game.running = true
	game.start_state = "RACING"
	var pacer = game.pursuit_pacer
	var opening := 0.0
	var later := 0.0
	while game.finish_times[1] < 0.0 and game.clock < 900.0:
		game.clock += 1.0 / 60.0
		game._update_race(1.0 / 60.0)
		if game.clock < 8.0: opening = game.ai_power_w[1]
		elif game.clock > 10.0 and later == 0.0: later = game.ai_power_w[1]
	var base: float = times.estimate(rider, venue, "standing_%d" % distance, 100.0, Callable()).get("seconds", 0.0)
	var label := "%s profile %d %d m" % [venue, rider.profile, distance]
	print("%s: base %.2f ridden %.2f | %.0f W then %.0f W, reserve left %.1f%%" % [label, base, game.finish_times[1], opening, later, pacer.reserve_j / pacer.capacity_j * 100.0])
	check(absf(game.finish_times[1] - base) < 0.5, "Opponent rides its base time: " + label)
	check(pacer.reserve_j >= 0.0 and is_equal_approx(later, pacer.target_w), "Constant power after the start: " + label)
	check(not pacer.start_sprint or is_equal_approx(opening, maxf(pacer.start_w, pacer.target_w)), "Start sprint power: " + label)
	game.free()
