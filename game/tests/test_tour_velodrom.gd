extends SceneTree
## In and out of the Velodrom in Berlin: the platform sinks, the ramp leads to the streets and the
## drive on the round leads back in. Three rides in one training: around the block and in again;
## home to Villers Pratte; and back to Berlin by metro. With `-- quick` only the roads are checked.
const Game := preload("res://main.gd")
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const Berlin := preload("res://venues/berlin_city/berlin_city_route.gd")
const Stairs := preload("res://venues/berlin/berlin_stairs.gd")
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
class TestGame extends Game:
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
const DT := 1.0 / 30.0
var failures := 0
var game: Node3D
var scene: Node3D
var tour: Node3D
var menu
var leap := 0.0
var last := {}
var heard := {} ## What happened along the road -> how often.
var lowest := INF ## Room above the head of the rider, under the rail and the wood.

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("FAILED: " + message)
	print("FAILED: ", message)

func _initialize() -> void: call_deferred("run")

func ride_until(done: Callable, limit := 900.0) -> bool:
	for i in ceili(limit / DT):
		if done.call(): return true
		scene.advance(DT)
		_look_around()
		if i % 60 == 0: await process_frame
	return false

## No jump anywhere: not on the road, not on the track, and not where the one becomes the other.
func _look_around() -> void:
	for item in tour.heard: heard[item] = int(heard.get(item, 0)) + 1
	var here: Vector3 = game.bikes[0].global_position
	if last.get("place", "") == tour.place and last.get("arena") == game.arena:
		var far := here.distance_to(last.at)
		if far > leap:
			leap = far
			last["where"] = "%s, way %d at %.0f m, outside %s" % [tour.place, tour.way, tour.progress, tour.outside]
	last.merge({"place": tour.place, "arena": game.arena, "at": here}, true)
	if tour.place == "berlin" and tour.outside and here.z < -47.0 and here.z > -60.0: lowest = minf(lowest, Stairs.CEILING - here.y)

func _set_aside() -> void:
	var folder := DirAccess.open("user://")
	for file in [Records.PATH, Records.PATH + ".bak"]:
		if FileAccess.file_exists(file) and not FileAccess.file_exists(file + ".mine"): folder.rename(file, file + ".mine")

func _bring_back() -> void:
	var folder := DirAccess.open("user://")
	for file in [Records.PATH, Records.PATH + ".bak"]:
		if FileAccess.file_exists(file): folder.remove(file)
		if FileAccess.file_exists(file + ".mine"): folder.rename(file + ".mine", file)

func run() -> void:
	_test_roads()
	if "quick" in OS.get_cmdline_user_args():
		print("TOUR_VELODROM quick failures=%d" % failures)
		quit(failures)
		return
	_set_aside()
	game = TestGame.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	menu = game.setup_panel
	menu.training_store.folder = "user://test_tour_velodrom"
	menu.select_venue("berlin")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	scene = game.piste_training
	tour = scene.tour
	scene.demo_power = 330.0
	tour.air.chance = 0.0
	tour.air.snow_chance = 0.0
	await _test_out()
	await _test_around()
	await _test_home()
	await _test_metro()
	await _test_closing()
	menu.exercise_page.finish("test")
	menu.exercise_page.show_tab(1)
	var palmares = menu.exercise_page.cobble_ranking
	palmares.refresh()
	palmares.show_region("rides")
	for key in Records.THROUGH_BERLIN:
		palmares.select(key)
		check(palmares.cards.has(key) and palmares.facts.text.length() > 4, "The palmares knows the ride %s (%s)" % [key, palmares.facts.text])
	check(palmares.doors.get_child_count() == 5, "Four stadiums, four ways out")
	_bring_back()
	print("TOUR_VELODROM failures=%d" % failures)
	quit(failures)

func _test_roads() -> void:
	var town := Berlin.new()
	check(town.velodrom_s + 60.0 < town.join_s and town.join_s < town.fork_s, "First the drive in, then the way out, then Villers Pratte")
	for i in 30: # Below the level of the lawn both share one lane between the walls.
		var s := i * 2.0
		var there := town.at(Berlin.FROM_VELODROM, s)
		var back := town.at(Berlin.VELODROM, town.roads[Berlin.VELODROM].length - s)
		check(there.distance_to(back) < 0.6, "In and out through one tunnel (%.0f m)" % s)
	check(town.velodrom.origin.y < Berlin.HILL - 1.2, "It goes down, under the edge of the roof")
	var join := town.at(Berlin.FROM_VELODROM, town.roads[Berlin.FROM_VELODROM].length)
	check(join.distance_to(town.at(Berlin.ROUND, town.join_s)) < 0.6, "The way out joins the round")
	for way in town.ways: # What a rider passes lies in the right place on every way.
		var s: float = town.lap_start(way) + town.fork_s
		if way in [Berlin.WAY_VELODROM, Berlin.WAY_CIRCLE]: continue
		var spot := town.locate(s - 1.0, way)
		check(spot.road == Berlin.ROUND and absf(spot.s - town.fork_s + 1.0) < 0.6, "The round is found back on way %d" % way)
	var firsts := []
	for fork in town.forks: if fork.way == Berlin.WAY_ROUND: firsts.append(fork.to)
	check(firsts == [Berlin.WAY_VELODROM, Berlin.WAY_OUT], "First the Velodrom, then home")
	check(town.cars.to == Berlin.AHEAD and town.progress_of(town.cars.road, town.cars.s, Berlin.WAY_ROUND) == INF, "The vehicles only leave you when you turn in")

func _open_up() -> void:
	tour.force_hold = true
	check(await ride_until(func(): return tour.tunnel.open, 6.0), "The platform sinks after five seconds")
	tour.force_hold = false
	await ride_until(func(): return tour.tunnel.opened_for > 4.0, 8.0)

func _ride_out() -> void:
	scene.player_lane_target = 0
	await ride_until(func(): return is_equal_approx(scene.player_lane_offset, game.LANES[0]), 60.0)
	scene.steer(-1)
	check(await ride_until(func(): return tour.outside, 60.0), "Down from the lowest lane, before the finish")

func _test_out() -> void:
	check(tour.place == "berlin" and not tour.tunnel.open, "Nothing gives the way out away")
	var stairs: Node3D = game.arena.stairs
	var floor_before: Mesh = game.arena.get_node("BerlinFloorPolished").mesh
	check(stairs.get_node("BerlinPlatform").position.y == 0.0 and stairs.get_node("BerlinShutter").position.y == 0.0, "The platform is up and the shutter down")
	await _open_up()
	check(stairs.get_node("BerlinPlatform").position.y < -4.0 and stairs.get_node("BerlinShutter").position.y > 2.5, "Now the other way around")
	check(game.arena.get_node("BerlinFloorPolished").mesh != floor_before, "And there is a hole in the floor")
	for road in tour.tunnel.route.roads: # Nothing solid stands on the lines, and nobody stays on them.
		for p in road.points:
			if p.y < -26.0 or absf(p.x) > 12.0: continue
			for item in game.arena.infield.blockers: if item[1] >= 0.6: check(p.distance_to(item[0]) > item[1] + 0.35, "The line of the riders keeps clear of %s" % [item[0]])
	await _ride_out()
	check(await ride_until(func(): return tour.place == "berlin_city", 60.0), "Through the car park into the city")
	check(tour.way == Berlin.WAY_FROM_VELODROM and tour.air.evening and not game.arena.visible, "On the drive of the Velodrom, in the evening")
	check(tour.capital.get_children().any(func(node): return String(node.name).begins_with("Velodrom tunnel")), "Its tunnel and its roof are there from the first metre")
	check(lowest > 1.75, "Nobody bumps his head under the track (%.2f m)" % lowest)

func _test_around() -> void:
	var town: Berlin = tour.route
	check(await ride_until(func(): return tour.route.locate(tour.progress, tour.way).road == Berlin.ROUND, 30.0), "Right, onto the round")
	check(not tour.convoy.car.away and tour.convoy.car.node.visible, "Where the vehicles wait")
	check(tour.capital.life.leo_state == tour.capital.life.HOME, "Leo is still at home")
	check(await ride_until(func(): return tour.way == Berlin.WAY_ROUND, 400.0), "Past the turn-off to Villers Pratte, and around")
	check(absf(tour.progress - town.in_m - 130.0) < 3.0 and tour.laps == 0, "Now on the ordinary round, at the same spot (%.1f m)" % (tour.progress - town.in_m))
	check(tour.records.times("pc", "berlin").is_empty(), "Half a round is no round")
	var bears = tour.capital.life.bears
	check(heard.get("bear", 0) == 1 and heard.get("bronze", 0) == 1 and not heard.has("bear_caught"), "The bear runs for who comes out of the Velodrom as well (%s)" % heard)
	check(bears.ready_ and bears.state == bears.EATS, "And he is back at the snack bar for the next round")
	check(await ride_until(func(): return tour.capital.life.leo_state == tour.capital.life.CHASE, 200.0), "Leo comes along")
	check(await ride_until(func(): return tour.progress > town.forks[0].s - 90.0), "Up to Prenzlauer Berg")
	tour.lane_target = 3
	check(await ride_until(func(): return tour.way == Berlin.WAY_VELODROM, 40.0), "Right is the Velodrom")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.convoy.car.away, 30.0), "The car goes straight on")
	check(await ride_until(func(): return tour.place == "berlin", 60.0), "Under the roof")
	check(tour.tunnel.open and not tour.changed_venue, "The same stadium, the ramp still open")
	var public: Array = game.arena.infield.find_children("BerlinInfieldPublic*", "MultiMeshInstance3D", true, false)
	check(not public.is_empty() and public.all(func(node): return node.is_visible_in_tree()), "The infield is full (%d groups)" % public.size())
	check(not scene.camp.visible, "The tent of the training made way for the boxes")
	for node in public:
		for i in node.multimesh.instance_count:
			var p: Vector3 = node.global_transform * node.multimesh.get_instance_transform(i).origin
			if p.y < -1.0: continue
			for road in tour.tunnel.route.roads:
				if absf(p.x) < 20.0: check(road.points[road.points.size() / 2].distance_to(Vector2(p.x, p.z)) > 1.2, "Nobody stands on the line")
	check(await ride_until(func(): return not tour.outside, 60.0) and tour.finale.leg == "kiez", "Through the gate between the boxes, onto the track")
	check(absf(scene.player_lane_offset - game.LANES[0]) < 0.7, "On the lowest lane (%.2f m)" % scene.player_lane_offset)
	check(tour.records.times("pc", "kiez").size() == 1, "From the Velodrom to the Velodrom, with a time")
	check(await ride_until(func(): return tour.finale.is_empty(), 120.0) and tour.hud.trophy_rank > 0 and tour.hud.prize == "bun", "Two laps to the finish, for a golden bun")
	var road: Array = scene.session.laps.filter(func(lap): return lap.get("tour", false))
	check(road.size() == 1 and road[0].leg == "kiez", "The list of laps knows where that long one went")
	check(leap < 1.0, "Nowhere a jump (%.2f m: %s)" % [leap, last.get("where", "")])

func _test_home() -> void:
	await _ride_out()
	check(await ride_until(func(): return tour.place == "berlin_city", 60.0), "Out once more, across the party")
	check(await ride_until(func(): return tour.progress > tour.route.home_fork(tour.way) - 90.0), "Along the Spree")
	tour.lane_target = 3
	check(await ride_until(func(): return tour.way == Berlin.WAY_FROM_HOME, 40.0), "Right is the way to Villers Pratte")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.place == "ardennes", 60.0) and tour.way == Ardennes.WAY_FROM_BERLIN, "By metro")
	check(not tour.air.snowing, "With weather of its own")
	check(await ride_until(func(): return tour.place == "velodrome" and not tour._moving, 90.0) and game.venue.id == "velodrome", "Into another stadium")
	check(await ride_until(func(): return not tour.outside, 60.0) and tour.finale.leg == "heimweg", "Home")
	check(tour.records.times("pc", "heimweg").size() == 1 and tour.records.times("pc", "ardennes").is_empty(), "With a time of its own")
	await ride_until(func(): return tour.finale.is_empty(), 120.0)

func _test_metro() -> void:
	await _ride_out()
	check(await ride_until(func(): return tour.place == "ardennes", 60.0), "Out of the Vélodrome")
	tour.lane_target = 2
	check(await ride_until(func(): return tour.way == Ardennes.WAY_BERLIN, 30.0), "To the metro")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.place == "berlin_city", 40.0), "Berlin")
	var town: Berlin = tour.route
	check(await ride_until(func(): return tour.progress > town.forks[0].s - 90.0), "Half around")
	tour.lane_target = 3
	check(await ride_until(func(): return tour.way == Berlin.WAY_VELODROM, 40.0), "Right")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.place == "berlin" and not tour._moving, 90.0) and game.venue.id == "berlin", "The Velodrom is built while the curtain is down")
	check(tour.tunnel.open and game.arena.stairs.get_node("BerlinPlatform").position.y < -4.0, "And its ramp lies open")
	check(await ride_until(func(): return not tour.outside, 60.0) and tour.finale.leg == "velodrom" and tour.records.times("pc", "velodrom").size() == 1, "From Villers Pratte to Berlin, with a time")
	check(scene.session.LAP == game.LAP and is_equal_approx(game.LAP, 250.0), "The laps of the training fit the track")

func _test_closing() -> void:
	var arena: Node3D = game.arena
	tour.stop()
	check(arena.stairs.get_node("BerlinPlatform").position.y == 0.0 and arena.stairs.get_node("BerlinShutter").position.y == 0.0 and not tour.tunnel.open, "Everything closes behind you")
