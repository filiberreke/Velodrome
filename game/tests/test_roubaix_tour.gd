extends SceneTree
## The ride through the city of Roubaix (free training, gate open): turning off above
## riding line 6, the fork, cobbles, vehicles leaving in time, coming back and the finish.
const Tour := preload("res://venues/roubaix/tour/tour_ride.gd")
const Route := preload("res://venues/roubaix/tour/tour_route.gd")
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
var failures := 0
var game: Node3D
var menu
var scene

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void: call_deferred("run_test")

func _forget(path := Records.PATH) -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

func ride(seconds: float) -> void:
	for i in roundi(seconds * 30.0): scene.advance(1.0 / 30.0)

func ride_until(done: Callable, limit := 900.0) -> bool:
	for i in roundi(limit * 30.0):
		if done.call(): return true
		scene.advance(1.0 / 30.0)
	return false

func to_gate(lane: int, metres := 30.0) -> void:
	scene.player_lane_target = lane
	scene.player_lane_offset = game.LANES[lane]
	scene.distance = scene.tour._next_line(scene.distance) - metres
	scene.player_speed = 9.5

func run_test() -> void:
	_test_route()
	_test_ranking()
	game = Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	for i in 3: await process_frame
	menu = game.setup_panel
	menu.training_store.folder = "user://test_roubaix_tour"
	_forget()
	check(Tour.available("roubaix", "free_ride", "") and not Tour.available("roubaix", "take_lap", "") and not Tour.available("gent", "free_ride", "") and not Tour.available("roubaix", "free_ride", "warm-up"), "Only free training on Roubaix opens the gate")
	menu.venue_id = "velodrome"
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	check(game.piste_training.tour == null, "Vélodrome has no road out")
	menu.exercise_page.finish("test")
	menu.venue_id = "roubaix"
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	scene = game.piste_training
	var tour = scene.tour
	check(tour != null and tour.open and not tour.outside, "Free training on Roubaix starts on the track with the gate open")
	check(not game.arena.get_node("RoadAccess").visible, "The closed gate is gone")
	tour.air.chance = 0.0 # Dry weather for repeatable numbers.
	scene.demo_power = 220.0
	# Line 6 and lower: past the gate on the track.
	to_gate(5)
	ride(8.0)
	check(not tour.outside and scene.distance > tour.gate_distance, "On riding line 6 you stay on the track")
	to_gate(6)
	var before: Vector3
	var after: Vector3
	for i in 300:
		before = game.bikes[0].position
		scene.advance(1.0 / 30.0)
		after = game.bikes[0].position
		if tour.outside: break
	check(tour.outside, "Above line 6 you turn off")
	check(before.distance_to(after) < 0.8, "The bike does not jump at the turn-off (%.2f m)" % before.distance_to(after))
	check(tour.world.done == tour.world.tasks.size(), "All streets are built before you ride out")
	check(tour.convoy.car.node.visible and tour.convoy.lead.node.visible and tour.convoy.rivals.size() == 3, "Race car, camera motorbike and three riders wait outside")
	var steepest := 0.0
	var laps: int = scene.session.laps.size()
	var held: float = scene.distance
	check(ride_until(func():
		steepest = maxf(steepest, absf(scene.road_grade))
		return tour.progress > tour.route.strip.x - 20.0), "The city loop reaches Espace Crupelandt")
	check(tour.decided and not tour.hell, "Riding in the middle keeps you in the city")
	check(steepest < 5.0, "No wall on the trainer when leaving the stadium (%.1f %%)" % steepest)
	check(is_equal_approx(scene.distance, held) and scene.session.laps.size() == laps, "The track lap waits at the gate")
	var asphalt: float = scene.road_grade
	var speed: float = tour.speed
	ride(8.0)
	check(tour.in_sector == "crupelandt" and scene.road_grade > asphalt + 0.25 and scene.road_grade < 1.2, "The cobbles add a little resistance (%.2f %%)" % scene.road_grade)
	check(tour.speed < speed, "Cobbles cost speed at the same power")
	ride_until(func(): return not tour.outside or tour.route.total(false) - tour.progress < 30.0)
	for mover in [tour.convoy.car, tour.convoy.lead, tour.convoy.second]:
		check(mover.away, "Vehicles have left the race before the track")
	check(ride_until(func(): return not tour.outside, 30.0), "Back on the track")
	check(scene.player_lane_offset <= Tour.RIDING_LINE_6 + 0.001, "You join below riding line 6")
	check(tour.records.times("trainer", "crupelandt").is_empty(), "Keyboard times stay out of the ranking of the trainer")
	var times: Array = tour.records.times("pc", "crupelandt")
	check(times.size() == 1 and absf(float(times[0].seconds) - 300.0 / (float(times[0].kmh) / 3.6)) < 0.05 and float(times[0].watts) == 220.0, "The sector is timed over exactly 300 m, with its average power")
	check(absf(tour.records.split("pc", "crupelandt", 300.0) - float(times[0].seconds)) < 0.02, "The last split of the best ride is its finish time")
	var public := 0
	for person in get_nodes_in_group("stadium_people"):
		if game.arena.is_ancestor_of(person) and person.is_visible_in_tree(): public += 1
	check(public > 100, "The stands are full on your return (%d)" % public)
	check(not tour.finale.is_empty() and tour.finale.finish - scene.distance > 700.0 and tour.finale.finish - scene.distance < 800.0, "One and a half laps to go")
	check(ride_until(func(): return tour.finale.finish - scene.distance < 180.0, 200.0) and not tour.outside, "Staying low you do not turn off again")
	scene.demo_power = 1000.0
	check(ride_until(func(): return tour.finale.is_empty(), 60.0), "The finish ends the race")
	check(tour.hud.trophy_rank == 1 and tour.world.own_banner.visible, "A winning sprint puts your name on a banner")
	check(scene.session.laps.size() >= 1 and scene.session.laps[laps].get("tour", false) and not scene.session.laps[-1].get("tour", false), "Only the lap through the city is marked")
	# Out again, and into the hell of the north.
	scene.demo_power = 260.0
	to_gate(8)
	check(ride_until(func(): return tour.outside, 10.0), "Every lap you can ride out again")
	ride_until(func(): return tour.progress > tour.route.fork_s - 120.0)
	for i in 6: scene.steer(1)
	check(ride_until(func(): return tour.decided, 60.0) and tour.hell, "Keeping right at the fork leads to L'Enfer du Nord")
	var last: Vector3 = tour.global_transform * tour.route.at(0, tour.progress, tour.lateral)
	var jump := 0.0
	scene.steer(-1); scene.steer(-1)
	check(ride_until(func():
		var here: Dictionary = tour.route.locate(tour.progress, tour.hell)
		var now: Vector3 = tour.global_transform * tour.route.at(here.road, here.s, tour.lateral)
		jump = maxf(jump, now.distance_to(last))
		last = now
		return not tour.outside), "The long loop comes back to the track as well")
	check(jump < 1.2, "The fork and the merge are seamless (%.2f m)" % jump)
	check(tour.records.best("pc", "arbre") > 0.0 and tour.records.best("pc", "arenberg") > 0.0, "Both extra sectors are timed")
	times = tour.records.times("pc", "crupelandt")
	check(times.size() == 2 and float(times[0].seconds) < float(times[1].seconds) and float(times[0].watts) == 260.0, "The faster second ride leads the ranking")
	# Stopping halfway outside restores the stadium.
	to_gate(8)
	ride_until(func(): return tour.outside and tour.progress > 300.0)
	var id: String = scene.activity.id
	var arena: Node3D = game.arena
	menu.exercise_page.finish("test")
	check(not tour.open and arena.visible and arena.get_node("RoadAccess").visible and arena.get_node("TreeCanopies").visible, "Stopping outside closes the gate again")
	check(menu.exercise_page.cobble_ranking.visible, "The training page shows the ranking of the cobbles")
	menu.select_venue("gent")
	menu.show_piste_exercise("free_ride")
	check(not menu.exercise_page.cobble_ranking.visible, "Other tracks do not mention it")
	menu.select_venue("roubaix")
	menu.show_piste_exercise("free_ride")
	check(menu.exercise_page.cobble_ranking.visible, "Neither page nor venue change loses the ranking")
	check(not game.stadium_environment.fog_enabled and is_equal_approx(game.camera.near, 0.1), "Air and camera are restored")
	check(scene.activity.id == id and float(scene.activity.distance_m) > 5000.0, "The ride counts in the training")
	# The world is rebuilt with another arena.
	menu.venue_id = "gent"
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	check(not game.piste_training.touring(), "No tour in Gent")
	menu.exercise_page.finish("test")
	menu.venue_id = "roubaix"
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	check(game.piste_training.tour.open and game.piste_training.tour.world_venue == game.arena, "Back on Roubaix the streets belong to the new arena")
	menu.exercise_page.finish("test")
	_forget()
	game.free()
	print("ROUBAIX_TOUR failures=", failures)
	quit(0 if failures == 0 else 1)

func _test_ranking() -> void:
	var path := "user://test_roubaix_ranking.json"
	_forget(path)
	var records := Records.new(path)
	check(not records.has_times() and records.split("trainer", "arbre", 50.0) < 0.0 and records.victories().is_empty(), "A new player has no times")
	for seconds in [40.0, 38.5, 41.0]: records.add("trainer", "arbre", {"seconds": seconds}, [0.0, seconds * 0.5, seconds])
	check(records.times("trainer", "arbre").map(func(e): return e.seconds) == [38.5, 40.0, 41.0], "Times are ranked from fast to slow")
	check(is_equal_approx(records.split("trainer", "arbre", 10.0), 19.25), "Splits belong to the fastest ride")
	check(records.add("trainer", "arbre", {"seconds": 40.0}) == 3, "An equal time ranks behind the older one")
	for i in 12: records.add("trainer", "arbre", {"seconds": 50.0 + i})
	check(records.times("trainer", "arbre").size() == Records.KEEP and records.add("trainer", "arbre", {"seconds": 99.0}) == 0, "Only the ten fastest are kept")
	check(records.add("pc", "arbre", {"seconds": 12.0}) == 1 and records.best("trainer", "arbre") == 38.5, "The keyboard has its own ranking")
	records.win("2026"); records.win("2026"); records.win("2027")
	check(records.save() and Records.new(path).victories() == "2026 (2×) · 2027" and Records.new(path).best("trainer", "arbre") == 38.5, "Ranking and victories survive a restart")
	check(records.save(), "Saving again keeps a backup")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	check(Records.new(path).best("trainer", "arbre") == 38.5, "A damaged file falls back to the backup")
	_forget(path)

func _test_route() -> void:
	var route := Route.new(1.9, deg_to_rad(12.0))
	check(route.strip.y - route.strip.x == 300.0, "Espace Crupelandt measures 300 m")
	for road in route.roads.size():
		var tightest := 0.0
		for s in range(4, int(route.roads[road].length) - 4): tightest = maxf(tightest, absf(route.curvature(road, s)))
		check(tightest < 1.0 / 11.0, "Road %d has no bend tighter than 11 m" % road)
	for hell in [false, true]:
		var previous := route.locate(0.0, hell)
		var p := route.at(previous.road, previous.s)
		var progress := 0.0
		while progress < route.total(hell):
			progress += 0.5
			var here := route.locate(progress, hell)
			var q := route.at(here.road, here.s)
			check(p.distance_to(q) < 0.75, "Continuous road at %.0f m" % progress)
			p = q
	check(route.crr(Route.HELL, route.arenberg.x + 5.0) > route.crr(Route.HELL, route.arbre.x + 5.0) and route.crr(Route.HELL, route.arbre.x + 5.0) > route.crr(Route.CITY, route.strip.x + 5.0), "Five stars hurt more than one")
	check(route.line_factor(Route.CITY, route.strip.x + 5.0, 0.0) < route.line_factor(Route.CITY, route.strip.x + 5.0, 1.5), "The crown rides easier")
