extends SceneTree
## Vehicles wait before a fork to see where you go. Nobody may ride through them there, also
## not while the camera motorbike has dropped back beside you.
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass

var failures := 0

func check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		push_error("FAILED: " + text)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	for i in 3: await process_frame
	var menu: Node = game.setup_panel
	menu.training_store.folder = "user://test_tour_convoy"
	menu.select_venue("velodrome")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	var tour: Node3D = game.piste_training.tour
	tour.records = Records.new("user://test_tour_convoy.json")
	tour.tunnel.open_now(game.piste_training)
	tour.outside = true
	tour.dressed = true
	tour._build_ardennes(1)
	tour._go("ardennes", 1)
	while not tour.wallonia.work(1000.0): pass
	# Over the Stockeu, and down to the turn-off along the river; the same by the valley.
	for item in [[1, 6, 330.0], [1, 6, 410.0], [3, 4, 380.0]]:
		for watts in [200.0, 450.0]: await _through(game, tour, item[0], item[1], item[2], watts)
	print("TOUR_CONVOY failures=%d" % failures)
	quit(failures)

## Rides from 500 m before the fork onto the other road; the motorbike comes beside you `visit` metres before it.
func _through(game: Node3D, tour: Node3D, way: int, onto: int, visit: float, watts: float) -> void:
	var convoy: Node3D = tour.convoy
	var at := 0.0
	for i in tour.route.forks.size():
		if tour.route.forks[i].way == way and tour.route.forks[i].to == onto:
			at = tour.route.forks[i].s
			tour.forks_passed = i
	tour.way = way
	tour.progress = at - 500.0
	tour.speed = 12.0
	tour.lateral = 0.0
	convoy.reset(false, 12.0)
	convoy.clock = 60.0
	convoy.next_visit = INF
	convoy.pace = 12.0
	for mover in convoy.everyone():
		mover.wait_at = -INF
		mover.speed = 12.0
	convoy.car.progress = tour.progress + 34.0
	convoy.lead.progress = tour.progress + 16.0
	convoy.second.progress = tour.progress - 14.0
	for i in 3: convoy.rivals[i].progress = tour.progress + [7.6, 4.4, -3.4][i]
	var visits: int = convoy.visits
	var nearest := INF
	var steps := 0
	while tour.progress < at + 150.0 and steps < 3000:
		steps += 1
		if convoy.next_visit == INF and tour.progress > at - visit: convoy.next_visit = convoy.clock
		if convoy.visits > visits and tour.progress > at - 150.0: convoy.next_visit = INF # One is enough.
		tour.lane_target = -2 if tour.way == way and at - tour.progress < 120.0 else 0
		tour.step(1.0 / 30.0, watts)
		tour.present(1.0 / 30.0)
		var riders := [game.bikes[0].global_position]
		for rival in convoy.rivals: riders.append(rival.node.global_position)
		var car: Transform3D = convoy.car.node.global_transform.affine_inverse()
		for rider: Vector3 in riders: nearest = minf(nearest, (car * rider).length())
		if steps % 600 == 0: await process_frame
	var name := "way %d to %d, visit at %.0f m, %.0f W" % [way, onto, visit, watts]
	check(tour.way == onto, "The turn is taken: " + name)
	check(convoy.visits > visits, "The motorbike came beside you: " + name)
	check(nearest > 5.0, "The red car stays in front of the riders (%.1f m): %s" % [nearest, name])
