extends SceneTree
## Through the old city of Ghent: past the track, along with the thief of the Just Judges.
## Also the other way, from Villers Pratte to Roubaix.
## A whole round of all the hills, home to Roubaix, and from Roubaix to Villers Pratte without a track in
## between. With `-- quick` only the roads are checked.
const Game := preload("res://main.gd")
const Flanders := preload("res://venues/flanders/flanders_route.gd")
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
var thief := {"close": INF, "apart": INF, "out": 0} ## How near he came to you, and to the other riders.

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
	if tour.place == "flanders" and is_instance_valid(tour.hills.heist) and tour.hills.heist.state in [2, 3]:
		var him: Vector3 = tour.hills.heist.him.node.global_position
		thief.close = minf(thief.close, him.distance_to(game.bikes[0].global_position))
		for rival in tour.convoy.rivals: thief.apart = minf(thief.apart, him.distance_to(rival.node.global_position))
	var here: Vector3 = game.bikes[0].global_position
	if last.get("place", "") == tour.place and last.get("arena") == game.arena and not (last.get("way", 0) == Flanders.WAY_AGAIN and tour.way == Flanders.WAY_OUT): # That hop is in the dark.
		var far := here.distance_to(last.at)
		if far > leap:
			leap = far
			last["where"] = "%s, way %d at %.0f m, outside %s" % [tour.place, tour.way, tour.progress, tour.outside]
	last.merge({"place": tour.place, "arena": game.arena, "at": here, "way": tour.way}, true)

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
		print("TOUR_GENT_CENTRE quick failures=%d" % failures)
		quit(failures)
		return
	_set_aside()
	game = TestGame.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	menu = game.setup_panel
	menu.training_store.folder = "user://test_tour_gent_centre"
	menu.select_venue("roubaix")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	scene = game.piste_training
	tour = scene.tour
	scene.demo_power = 380.0
	tour.air.chance = 0.0
	tour.air.snow_chance = 0.0
	await _test_round()
	await _test_home()
	await _test_grand()
	await _test_north()
	menu.exercise_page.finish("test")
	menu.exercise_page.show_tab(1)
	var palmares = menu.exercise_page.cobble_ranking
	palmares.refresh()
	palmares.show_region("rides")
	for item in [["ronde", 10.2], ["grand", 12.9], ["weerom", 12.8], ["retour", 12.0]]:
		palmares.select(item[0])
		check(palmares.cards.has(item[0]) and palmares.facts.text.length() > 4, "The palmares knows " + item[0])
		check(absf(palmares._length(item[0]) / 1000.0 - item[1]) < 0.7, "%s: %.1f km" % [item[0], palmares._length(item[0]) / 1000.0])
		for i in 60: # One line, without steps where the next place begins.
			var s: float = palmares._length(item[0]) * i / 60.0
			if absf(palmares._level(item[0], s + 1.0) - palmares._level(item[0], s)) > 0.6: check(false, "No step in the profile of %s at %.0f m" % [item[0], s])
	_bring_back()
	print("TOUR_GENT_CENTRE failures=%d" % failures)
	quit(failures)

func _test_roads() -> void:
	var land := Flanders.new()
	var road := land.roads[Flanders.CENTRUM]
	check(road.length > 1000.0 and road.length < 1300.0, "About a kilometre through the old city (%.0f m)" % road.length)
	for way in [Flanders.WAY_CENTRUM, Flanders.WAY_AGAIN, Flanders.WAY_GRAND]:
		var total := land.total(way)
		var before := land.at(land.locate(0.0, way).road, 0.0)
		for i in range(1, int(total * 2.0)):
			var spot := land.locate(i * 0.5, way)
			var p := land.at(spot.road, spot.s)
			if p.distance_to(before) > 0.8: check(false, "No gap on way %d at %.1f m: %.2f m" % [way, i * 0.5, p.distance_to(before)])
			before = p
	for i in range(0, int(road.length) - 2):
		var slope := (road.y(i + 2.0) - road.y(float(i))) / 2.0
		if absf(slope) > 0.06: check(false, "Ghent is flat: %.1f %% at %d m" % [slope * 100.0, i])
		for side in [-5.0, 0.0, 5.0]:
			var p := land.at(Flanders.CENTRUM, i, side)
			if land.land(Vector2(p.x, p.z)) > p.y - 0.02: check(false, "The land stays under the street at %d m" % i)
	check(land.city_join_s + 45.0 < land.south_s - 34.0, "Out of the city before you have to choose")
	check(land.again_beside > 8.5, "Room for two tunnels side by side (%.1f m)" % land.again_beside)
	check(land.forks[0].side < 0.0 and land.forks[0].to == Flanders.WAY_CENTRUM, "To the left is the city")

func _to_the_gate() -> void:
	last.erase("place")
	scene.distance = tour._next_line(scene.distance) - 6.0
	scene.player_lane_target = 8
	scene.player_lane_offset = game.LANES[8]
	scene.player_speed = 9.0

## From Roubaix over the hills, through the city, over the other hills, and all of it again.
func _test_round() -> void:
	_to_the_gate()
	check(await ride_until(func(): return tour.outside, 60.0), "Out of the gate of Roubaix")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.route.forks.any(func(fork): return fork.to == 2 and fork.s - tour.progress < 150.0), 120.0), "To the signpost")
	tour.lane_target = 3
	check(await ride_until(func(): return tour.place == "flanders", 120.0) and tour.nonstop, "Under the railway lies Flanders")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.progress > tour.route.city_s - 120.0, 900.0), "Three climbs to Ghent")
	check(tour.sectors().all(func(item): return item[0] != "nokere"), "Nobody announces the Nokereberg before you choose")
	tour.lane_target = -2
	check(await ride_until(func(): return tour.way == Flanders.WAY_CENTRUM, 30.0), "Left into the old city")
	tour.lane_target = 0
	check(tour.hills.planned.has(Flanders.BACK), "The road behind it is being built")
	var gate: float = tour.route.progress_of(Flanders.CENTRUM, tour.route.round_s, tour.way)
	await ride_until(func(): return tour.progress > gate, 60.0)
	check(tour.ronde_from.x > 0.0 and tour.laps == 0, "The clock of the round starts at the line")
	check(await ride_until(func(): return tour.way == Flanders.WAY_BACK, 200.0), "And out of town on the road from the track")
	check(heard.get("heist", 0) == 1 and heard.get("judges", 0) == 1 and heard.get("wetteren", 0) == 1, "Somebody stole the Just Judges: " + str(heard))
	check(tour.hills.heist.panels == 11 and tour.hills.heist.state == 4, "Eleven panels left, and he is gone")
	check(thief.close > 0.9 and thief.close < 4.5, "He rides beside you, and not through you: %.2f m" % thief.close)
	check(thief.apart > 0.7, "Nor through the others: %.2f m" % thief.apart)
	check(tour.place == "flanders" and not tour.changed_venue and game.venue.id == "roubaix", "Without the track of Ghent")
	check(await ride_until(func(): return tour.progress > tour.route.again_s - 130.0, 900.0), "Nokere and Tiegem")
	tour.lane_target = 2
	check(await ride_until(func(): return tour.way == Flanders.WAY_AGAIN, 30.0), "Right for another round")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.way == Flanders.WAY_OUT, 60.0) and tour.progress < 20.0 and tour.extra_laps, "Back at the start of the hills")
	check(tour.hills.heist.state == 0 and tour.hills.helpers.all(func(post): return not post.given), "Everything is ready for another round")
	await ride_until(func(): return tour.progress > tour.route.city_s - 120.0, 900.0)
	tour.lane_target = -2
	await ride_until(func(): return tour.way == Flanders.WAY_CENTRUM, 30.0)
	tour.lane_target = 0
	check(await ride_until(func(): return tour.laps == 1, 60.0), "A whole round")
	var times: Array = tour.records.times("pc", "ronde")
	check(times.size() == 1 and times[0].seconds > 500.0 and times[0].seconds < 2000.0, "With a time: " + str(times))
	check(tour.hud.trophy_left <= 0.0, "No finish yet")

## On to Roubaix, and into the stadium where it began.
func _test_home() -> void:
	check(await ride_until(func(): return tour.place == "roubaix", 1200.0) and tour.way == tour.Route.WAY_HOME, "To Roubaix")
	check(heard.get("heist_again", 0) == 1, "He came back for the next panel")
	check(await ride_until(func(): return not tour.outside, 400.0), "Onto the track")
	check(tour.finale.leg == "weerom" and tour.records.times("pc", "weerom").is_empty(), "Not timed: there was an extra round in it")
	check(await ride_until(func(): return tour.finale.is_empty(), 200.0), "A finish")

## From Roubaix to Villers Pratte without a track in between.
func _test_grand() -> void:
	_to_the_gate()
	check(await ride_until(func(): return tour.outside, 60.0) and not tour.nonstop and tour.ronde_from.x < 0.0, "Out again, with everything at zero")
	tour.lane_target = 0
	await ride_until(func(): return tour.route.forks.any(func(fork): return fork.to == 2 and fork.s - tour.progress < 150.0), 120.0)
	tour.lane_target = 3
	await ride_until(func(): return tour.place == "flanders", 120.0)
	tour.lane_target = 0
	await ride_until(func(): return tour.progress > tour.route.city_s - 120.0, 900.0)
	tour.lane_target = -2
	await ride_until(func(): return tour.way == Flanders.WAY_CENTRUM, 30.0)
	tour.lane_target = 0
	await ride_until(func(): return tour.way == Flanders.WAY_BACK, 200.0)
	tour.lane_target = 2
	check(await ride_until(func(): return tour.way == Flanders.WAY_SOUTH, 30.0), "Straight on for the Ardennes")
	tour.lane_target = 0
	check(tour.hud.LEGS.has("grand"), "It has a name")
	var clock: float = tour.tour_clock
	check(await ride_until(func(): return tour.place == "ardennes", 60.0) and tour.tour_clock >= clock, "The clock never stops")
	check(await ride_until(func(): return not tour.outside, 1500.0) and tour.place == "velodrome", "Into the Vélodrome of Villers Pratte")
	check(tour.finale.leg == "grand", "From Roubaix to Villers Pratte: " + str(tour.finale.leg))
	var times: Array = tour.records.times("pc", "grand")
	check(times.size() == 1 and times[0].seconds > 700.0 and tour.records.times("pc", "ardennes").is_empty(), "With a time of its own: " + str(times))

## And back: one tunnel with two lanes, the city from the other side, and the hills from behind.
func _test_north() -> void:
	await ride_until(func(): return tour.finale.is_empty(), 200.0)
	heard.clear()
	check(tour.tunnel.open, "The way in stays open")
	scene.player_lane_target = 0
	await ride_until(func(): return is_equal_approx(scene.player_lane_offset, game.LANES[0]) and tour.metres_to_gate() < 120.0, 90.0)
	scene.steer(-1)
	check(await ride_until(func(): return tour.place == "ardennes", 90.0) and tour.origin.is_empty(), "Out of the cellar of Villers Pratte")
	tour.lane_target = 0
	var mouth: float = tour.route.total(tour.way) - 49.5
	check(await ride_until(func(): return tour.progress > mouth - 180.0, 1200.0), "To the tunnel under Ghent")
	tour.lane_target = 2
	check(await ride_until(func(): return tour.to_city, 60.0), "Right lane: the old city")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.place == "flanders", 60.0) and tour.way == Flanders.WAY_NORTH and tour.nonstop, "Out of the tunnel in Ghent")
	check(game.venue.id == "velodrome" and not tour.to_city, "Past the track")
	check(await ride_until(func(): return tour.progress > tour.route.north_c, 300.0), "Through the city")
	check(heard.get("heist_back", 0) == 1 and heard.get("baptist", 0) == 1 and heard.get("returned", 0) == 1, "Saint John comes home: " + str(heard))
	check(tour.hills.heist.panels == 12 and tour.hills.heist.state == 4, "Twelve panels again")
	check(thief.close > 0.9 and thief.apart > 0.7, "And nobody was touched: %.2f m, %.2f m" % [thief.close, thief.apart])
	var fastest := [0.0]
	check(await ride_until(func():
		fastest[0] = maxf(fastest[0], tour.speed)
		return tour.place == "roubaix", 1200.0), "Over the hills from behind")
	check(fastest[0] > 13.0 and fastest[0] < 26.0, "Down again: %.0f km/h" % (fastest[0] * 3.6))
	check(await ride_until(func(): return not tour.outside, 400.0) and game.venue.id == "roubaix" and tour.finale.leg == "retour", "On the track of Roubaix")
	var times: Array = tour.records.times("pc", "retour")
	check(times.size() == 1 and times[0].seconds > 700.0 and tour.records.times("pc", "home").is_empty(), "With a time of its own: " + str(times))
	check(await ride_until(func(): return tour.finale.is_empty(), 200.0) and tour.hud.trophy_left > 0.0, "And a finish")
	check(leap < 1.6, "No jump anywhere: %.2f m, %s" % [leap, str(last.get("where", ""))])
