extends SceneTree
## From the Vélodrome through the metro of Villers Pratte to Berlin: two laps of five kilometres
## with a lion behind you, and back to the Vélodrome. One training.
## With `-- quick` only the roads and the signs are checked, without riding.
const Game := preload("res://main.gd")
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const Berlin := preload("res://venues/berlin_city/berlin_city_route.gd")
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
var heard := {}
var closest := {}
var seen := {"step": 0.0}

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
		if i % 60 == 0: await process_frame # Let the engine tidy up, or quitting takes minutes.
	return false

## What is visible of the Vélodrome itself: its track, the camp in the middle, the people who train there.
func hall_parts() -> Array:
	var parts := []
	for node: GeometryInstance3D in game.find_children("*", "GeometryInstance3D", true, false):
		if node.get_viewport() != game.get_viewport() or not node.is_visible_in_tree() or tour.is_ancestor_of(node) or game.bikes[0].is_ancestor_of(node): continue
		if (node.global_transform * node.get_aabb()).get_center().length() < 100.0: parts.append(String(game.get_path_to(node)))
	return parts

func _look_around() -> void:
	for item in tour.heard: heard[item] = int(heard.get(item, 0)) + 1
	var here: Vector3 = game.bikes[0].global_position
	if tour.place == seen.get("place", "") and tour.outside: seen.step = maxf(seen.step, here.distance_to(seen.get("was", here)))
	seen["was"] = here
	seen["place"] = tour.place if tour.outside else ""
	if seen.has("home") and tour.place == "ardennes": # No car or motorbike follows you into the hall.
		var door: Vector3 = tour.route.at(Ardennes.OUT, tour.route.roads[Ardennes.OUT].sections[-1].from)
		for mover in [tour.convoy.car, tour.convoy.lead, tour.convoy.second]:
			if mover.node.visible: _keep("vehicles and the hall", mover.node.global_position.distance_to(door))
	if tour.place != "berlin_city": return
	var life: Node3D = tour.capital.life
	var spot: Dictionary = tour.route.locate(tour.progress, tour.way)
	if spot.road == Berlin.ROUND and absf(spot.s - (tour.route.bridge.x + tour.route.bridge.y) * 0.5) < 130.0: # What the map card says on the Oberbaumbrücke.
		seen["up"] = maxf(float(seen.get("up", 0.0)), tour.climb)
		seen["down"] = minf(float(seen.get("down", 0.0)), tour.climb)
	if spot.road == Berlin.ROUND and tour.laps == 0 and tour.sound.enabled: # The song of the club: swells, drowns everything, and fades.
		var away: float = spot.s - tour.capital.works.club_s
		var level: float = tour.sound.voices.song.volume_db
		if absf(away) < 600.0 and level > -40.0: seen["song"] = float(seen.get("song", 0.0)) + DT
		if absf(away) < 16.0:
			seen["music"] = minf(float(seen.get("music", 0.0)), level)
			seen["others"] = -99.0
			for key in ["crowd", "cobbles", "helicopter", "city"]: seen["others"] = maxf(seen.others, tour.sound.voices[key].volume_db)
		if level > -50.0: # Never a jump.
			seen["jump"] = maxf(float(seen.get("jump", 0.0)), absf(level - float(seen.get("level", level))))
			seen["level"] = level
	var small = life.zoo # The Zoo: the racing pony, and the ducks.
	if not small.herd.is_empty() and here.distance_to(small.meadow.origin) < 40.0:
		_keep("pony and you", here.distance_to(small.meadow * (small.herd[0].at as Vector3)))
		seen["pony"] = maxf(float(seen.get("pony", 0.0)), absf(small.racer_speed))
		seen["far"] = minf(float(seen.get("far", 99.0)), small.racer_x)
	var bears = life.bears
	if bears.state in [bears.DROPS, bears.RUNS, bears.LEAPS]: # The bear crosses right in front of the race.
		var bear: Vector3 = bears.late.top.global_position
		seen["crossing"] = float(seen.get("crossing", 0.0)) + DT
		_keep("bear and you", bear.distance_to(here))
		for mover in tour.convoy.everyone(): if not mover.away: _keep("bear and race", bear.distance_to(mover.node.global_position))
	elif bears.state == bears.STANDS:
		seen["metal"] = maxf(float(seen.get("metal", 0.0)), bears.metal)
		seen["upright"] = bears.late.body.rotation.x
	if not life.leo.is_visible_in_tree(): return
	var leo: Vector3 = life.leo.global_position
	if life.leo_state != life.CHASE and life.leo_state != life.DASH: return
	seen["chase"] = float(seen.get("chase", 0.0)) + DT
	_keep("leo and you", (leo - here).length())
	for fan in life.fans.people: # They run, and in time.
		_keep("leo and the fans", Vector2(life.fans.spot(fan).x - leo.x, life.fans.spot(fan).z - leo.z).length())
		if fan.state == life.fans.RUNS: seen["runners"] = maxf(float(seen.get("runners", 0.0)), fan.speed)
	if seen.has("leo was"): seen["leap"] = maxf(float(seen.get("leap", 0.0)), leo.distance_to(seen["leo was"]))
	seen["leo was"] = leo
	if (leo - here).length() < 4.5: seen["beside"] = float(seen.get("beside", 0.0)) + DT
	if life.leo_state == life.CHASE: # He comes beside you, and does not drop back to do it again.
		var ahead: float = tour.progress - tour.route.lap_start(tour.way) - life.leo_s
		if not seen.get("is beside", false) and ahead < 1.6:
			seen["is beside"] = true
			seen["visits"] = int(seen.get("visits", 0)) + 1
		elif ahead > 4.0: seen["is beside"] = false
	for mover in tour.convoy.everyone():
		if mover.away: continue
		_keep("leo and race", leo.distance_to(mover.node.global_position))

func _keep(key: String, metres: float) -> void: closest[key] = minf(closest.get(key, INF), metres)

## The player's own times wait next door until the test is done; also when a test was cut short.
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
	await _test_signs()
	if "quick" in OS.get_cmdline_user_args():
		print("TOUR_BERLIN quick failures=%d" % failures)
		quit(failures)
		return
	_set_aside()
	game = TestGame.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	menu = game.setup_panel
	menu.training_store.folder = "user://test_tour_berlin"
	await _test_ride()
	menu.exercise_page.finish("test")
	menu.exercise_page.show_tab(1)
	var palmares = menu.exercise_page.cobble_ranking
	palmares.refresh()
	palmares.show_region("berlin_city")
	check(palmares.cards.size() == 3, "The palmares lists the three timed streets of Berlin")
	palmares.show_region("rides")
	palmares.select("berlin")
	check(palmares.cards.has("berlin") and palmares.facts.text.begins_with("5"), "And the round of 5 km (%s)" % palmares.facts.text)
	_bring_back()
	print("TOUR_BERLIN failures=%d" % failures)
	quit(failures)

func _test_roads() -> void:
	var town := Berlin.new()
	check(absf(town.round_m - 5000.0) < 1.0, "A lap is five kilometres (%.1f m)" % town.round_m)
	for way in town.ways:
		var before := town.at(town.locate(0.0, way).road, 0.0)
		var worst := 0.0
		var steepest := 0.0
		for i in range(1, int(town.total(way) * 2.0)):
			var spot := town.locate(i * 0.5, way)
			var p := town.at(spot.road, spot.s)
			worst = maxf(worst, p.distance_to(before))
			steepest = maxf(steepest, absf(p.y - before.y) / 0.5)
			before = p
		check(worst < 0.56, "No hop on way %d (%.2f m)" % [way, worst])
		check(steepest < (0.06 if way in [Berlin.WAY_ROUND, Berlin.WAY_OUT] else 0.105), "Berlin is flat, but for the drive of the Velodrom (%.1f %%)" % (steepest * 100.0))
	for item in town.sectors:
		check(item.from > 130.0 and item.to > item.from + 200.0 and item.to < town.round_m, "%s lies within the lap" % item.key)
	var line := town.in_m + town.line_s
	check(line > Berlin.UNDER and line + town.round_m < town.home_fork(), "The lap starts at the mouth of the tunnel and is timed before you turn off again")
	check(town.in_m + town.line_s > 0.0 and town.shared_m > Berlin.UNDER + 10.0, "One street and one tunnel for both directions (%.0f m)" % town.shared_m)
	check(town.velodrom.origin.distance_to(Vector3(Berlin.HALL.x, Berlin.HILL, Berlin.HALL.y)) < Berlin.HALL_R + 1.0 and town.velodrom.basis.z.z < -0.99, "The mouth of the drive lies at the edge of the roof")
	var hills := Ardennes.new()
	check(hills.forks[0].to == Ardennes.WAY_BERLIN and hills.forks[0].s < 200.0, "Berlin is the first way out of town")
	var end := hills.roads[Ardennes.FROM_METRO]
	check(hills.at(Ardennes.FROM_METRO, end.length).distance_to(hills.at(Ardennes.OUT, hills.metro_join_s)) < 0.3, "The way back joins the road to the Vélodrome")
	for s in range(0, 53, 4): # The same door as on the way there.
		var there := hills.at(Ardennes.METRO, hills.roads[Ardennes.METRO].length - s)
		check(there.distance_to(hills.at(Ardennes.FROM_METRO, s)) < 0.05, "There and back through one tunnel (%d m)" % s)
	for s in range(26, 44, 4): # Neither of the two gets in the way of the other roads.
		for other in [Ardennes.OUT, Ardennes.BACK, Ardennes.FLAT, Ardennes.VALLEY]:
			check(hills._distance(Ardennes.METRO, s + 8, other) > 5.0, "The way in keeps clear of road %d at %d m" % [other, s])
	for i in range(1, int(hills.total(Ardennes.WAY_FROM_BERLIN) * 2.0)):
		var a := hills.locate(i * 0.5 - 0.5, Ardennes.WAY_FROM_BERLIN)
		var b := hills.locate(i * 0.5, Ardennes.WAY_FROM_BERLIN)
		check(hills.at(a.road, a.s).distance_to(hills.at(b.road, b.s)) < 0.56, "No hop on the way into the Vélodrome at %.0f m" % (i * 0.5))
	var exit: Dictionary = hills.more_cars[-1]
	check(exit.road == Ardennes.FROM_METRO and exit.to == Ardennes.YARD, "The vehicles leave before the hall")

## Every sign in Berlin is in German, and the town is built without a single error.
func _test_signs() -> void:
	var town = load("res://venues/berlin_city/berlin_city_world.gd").new()
	root.add_child(town)
	town.prepare(Berlin.new(), preload("res://crowd_kit.gd").new(), 0.5, false)
	town.open_sky()
	town.plan(0)
	while not town.work(1000.0): pass
	town.plan_rest()
	while not town.work(1000.0): pass
	var words := 0
	for label in town.find_children("*", "Label3D", true, false):
		words += 1
		for word in label.text.split(" ", false):
			check(word not in ["RONDE", "NAAR", "RECHTS HOUDEN", "TOUT", "SORTIE", "GAND", "TUNNEL", "LEEUW", "BERLIJN", "LAP"], "Signs in Berlin are in German: " + label.text)
	check(words > 80, "There is plenty to read (%d)" % words)
	for post in town.helpers: check(post.road == Berlin.ROUND, "The snacks stand beside the round")
	check(town.helpers.size() == 2, "Currywurst and Pfannkuchen")
	town.moon.free()
	town.queue_free()
	await process_frame

func _test_ride() -> void:
	menu.select_venue("velodrome")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	scene = game.piste_training
	tour = scene.tour
	scene.demo_power = 330.0
	tour.air.chance = 0.0
	tour.air.snow_chance = 1.0
	tour.force_hold = true
	check(await ride_until(func(): return tour.tunnel.open, 6.0), "The cellar opens")
	tour.force_hold = false
	await ride_until(func(): return tour.tunnel.opened_for > 4.0, 8.0)
	scene.player_lane_target = 0
	await ride_until(func(): return is_equal_approx(scene.player_lane_offset, game.LANES[0]), 60.0)
	scene.steer(-1)
	check(await ride_until(func(): return tour.outside, 60.0), "Down into the tunnel")
	check(await ride_until(func(): return tour.place == "ardennes", 60.0) and tour.air.snowing, "Out in Villers Pratte, in the snow")
	check(absf(tour.lateral) < 0.25, "Who does not steer does not end up in Berlin (%.2f m)" % tour.lateral)
	tour.lane_target = 2
	check(await ride_until(func(): return tour.way == Ardennes.WAY_BERLIN, 30.0), "Right is the metro")
	tour.lane_target = 0
	var red: Node3D = tour.convoy.car.node.get_child(0)
	check(red.visible, "The red car in the Ardennes")
	check(await ride_until(func(): return tour.place == "berlin_city", 40.0), "Next stop Berlin")
	check(not tour.air.snowing and tour.air.evening and game.camera.environment == tour.capital.sky, "It is evening, and dry")
	check(tour.capital.visible and not tour.wallonia.visible and not game.arena.visible, "Only Berlin is drawn")
	check(not red.visible and tour.capital.life.small_car.is_visible_in_tree(), "The race director drives something smaller")
	var town: Berlin = tour.route
	check(await ride_until(func(): return tour.progress > town.in_m + tour.capital.works.stand_s + 60.0), "Through the Zoo")
	var small = tour.capital.life.zoo
	check(float(seen.get("pony", 0.0)) > 6.0 and float(seen.get("far", 99.0)) < 0.0 and closest.get("pony and you", 0.0) > 2.5, "A pony runs along behind its fence (%.1f m/s, as far as %.1f m, %.1f m away)" % [seen.get("pony", 0.0), seen.get("far", 99.0), closest.get("pony and you", 0.0)])
	check(tour.capital.find_children("*", "Label3D", true, false).any(func(label: Label3D) -> bool: return label.text == "Kein Ponyhof"), "Kein Ponyhof")
	for kind in ["Drake", "Hen", "Chick"]:
		var birds: MultiMesh = small._parts[kind].multimesh
		for i in birds.instance_count:
			var spot := birds.get_instance_transform(i).origin / Vector3(small.pond.half.x, 1.0, small.pond.half.y)
			check(Vector2(spot.x, spot.z).length() < 0.97 and absf(spot.y) < 0.1, "The ducks are on the pond")
	for item in ["leo", "roar", "near", "sausage", "supper"]: check(heard.has(item), "Leo: %s" % item)
	check(float(seen.get("chase", 0.0)) > 7.0, "He runs along for a while (%.0f s)" % seen.get("chase", 0.0))
	check(int(seen.get("visits", 0)) == 1, "Once beside you, and then to the sausages (%d times)" % int(seen.get("visits", 0)))
	check(float(seen.get("beside", 0.0)) > 3.0, "And comes beside you (%.0f s)" % seen.get("beside", 0.0))
	check(closest.get("leo and the fans", 0.0) > 2.0 and seen.get("runners", 0.0) > 4.0 and seen.get("leap", 9.0) < 0.8, "They make way at the sausage stand, and he runs there without a jump (%.1f m, %.1f m/s, %.2f m)" % [closest.get("leo and the fans", 0.0), seen.get("runners", 0.0), seen.get("leap", 9.0)])
	check(tour.capital.life.fans.material.shader.code.contains("float calm"), "Their legs are in the shader of the crowd")
	check(closest.get("leo and you", 0.0) > 1.2 and closest.get("leo and race", 0.0) > 1.0, "But he bites nobody (%.2f m, %.2f m)" % [closest.get("leo and you", 0.0), closest.get("leo and race", 0.0)])
	check(await ride_until(func(): return tour.progress > town.in_m + town.tor_s + 30.0), "Through the Brandenburger Tor")
	check(hall_parts().is_empty(), "Without a cycling track or a team tent in the way (%s)" % [hall_parts().slice(0, 6)])
	check(tour.records.best("pc", "juni") > 15.0, "The sprint to the Tor is timed")
	check(await ride_until(func(): return tour.progress > town.in_m + town.velodrom_s + 20.0) and tour.way == Berlin.WAY_ROUND, "Who does not steer rides past the Velodrom")
	tour.lane_target = 4
	check(await ride_until(func(): return tour.progress > town.in_m + tour.capital.works.bollen_s + 30.0), "On to the Spree")
	check(tour.bidons > 0 and tour.records.best("pc", "allee") > 15.0, "With a Pfannkuchen on the way")
	tour.lane_target = 0
	var town_bears = tour.capital.life.bears
	check(town_bears.state == town_bears.EATS, "The bear is still at the snack bar")
	check(await ride_until(func(): return tour.progress > town.in_m + town_bears.stone.x), "Past the two bears")
	check(heard.get("bear", 0) == 1 and heard.get("bronze", 0) == 1 and not heard.has("bear_caught"), "The bear runs for it, and is a statue in time (%s)" % heard)
	check(town_bears.late.top.global_position.distance_to(town_bears._on_stone(town_bears.stone).origin) < 0.1 and seen.get("metal", 0.0) == 1.0 and seen.get("upright", 0.0) < -1.3, "Upright on his own stone, and of bronze (%.2f, %.2f)" % [seen.get("metal", 0.0), seen.get("upright", 0.0)])
	check(closest.get("bear and you", 0.0) > 12.0 and closest.get("bear and race", 0.0) > 5.0, "Nobody has to brake for a bear (%.1f m, %.1f m)" % [closest.get("bear and you", 0.0), closest.get("bear and race", 0.0)])
	check(await ride_until(func(): return tour.laps == 1), "Once around")
	if tour.sound.enabled: check(seen.song > 22.0 and seen.music > -0.5 and seen.others < -18.0 and seen.jump < 2.5 and tour.sound.hush == 1.0 and not tour.sound.voices.song.playing, "The song of the club: %.0f s, %.1f dB beside it and all the rest below %.0f dB, no jumps (%.1f dB)" % [seen.song, seen.music, seen.others, seen.jump])
	check(seen.up > 4.5 and seen.up < 5.0 and seen.down < -4.0 and seen.down > -4.5, "The slope of the Oberbaumbrücke in figures: %+.1f %% and %+.1f %%" % [seen.up, seen.down])
	check(tour.records.times("pc", "berlin").size() == 1 and tour.records.best("pc", "charlie") > 12.0, "The round is timed, and so is the way to Checkpoint Charlie")
	var progress: float = tour.progress
	check(await ride_until(func(): return tour.progress < progress, 60.0) and tour.way == Berlin.WAY_ROUND, "Who does not steer rides another lap")
	check(tour.capital.life.leo_state == tour.capital.life.SUPPER, "Leo is still with the sausages")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.progress > town.home_fork() - 90.0), "Almost twice around")
	tour.lane_target = 3
	check(await ride_until(func(): return tour.way == Berlin.WAY_OUT, 40.0), "Right is the way home")
	check(heard.get("bear", 0) == 2 and heard.get("bronze", 0) == 2, "And the bear was hungry again (%s)" % heard)
	check(await ride_until(func(): return tour.laps == 2, 20.0) and tour.records.times("pc", "berlin").size() == 2, "Over the line first: two rounds, two times")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.place == "ardennes", 40.0) and tour.way == Ardennes.WAY_FROM_BERLIN, "Back in Villers Pratte")
	seen["home"] = true
	check(tour.air.snowing and not tour.air.evening and red.visible, "Where it still snows, and the red car waits")
	check(await ride_until(func(): return tour.place == "velodrome", 90.0), "Over the forecourt to the Vélodrome")
	check(hall_parts().size() > 20 and scene.camp.visible and scene.coach.visible, "Where the track and your tent are waiting (%d)" % hall_parts().size())
	check(await ride_until(func(): return not tour.outside, 40.0) and tour.finale.leg == "berlin", "And in")
	check(await ride_until(func(): return tour.finale.is_empty(), 90.0) and tour.hud.trophy_rank > 0, "Two laps to the finish")
	check(closest.get("vehicles and the hall", INF) > 12.0, "The vehicles go past the hall (%.0f m)" % closest.get("vehicles and the hall", INF))
	check(seen.step < 0.95, "Nowhere a jump (%.2f m)" % seen.step)
	var in_the_way := [] # Signs at the height of a rider, above any road of Villers Pratte.
	for label: Label3D in tour.wallonia.find_children("*", "Label3D", true, false):
		for index in tour.wallonia.ardennes.roads.size():
			var s := 0.0
			while s < minf(tour.wallonia.ardennes.roads[index].length, 320.0):
				var gap: Vector3 = label.global_position - tour.wallonia.ardennes.at(index, s)
				var wide: float = tour.wallonia.ardennes.half_width(index, s)
				if gap.y > 0.5 and gap.y < 3.9 and Vector2(gap.x, gap.z).length() < wide: in_the_way.append(label.text)
				s += maxf(1.5, Vector2(gap.x, gap.z).length() - wide - 1.0)
	check(tour.wallonia.find_children("*", "Label3D", true, false).any(func(label: Label3D) -> bool: return label.text == "PROCHAIN MÉTRO"), "The next metro is announced")
	check(in_the_way.is_empty(), "No sign stands on a road in Villers Pratte: %s" % str(in_the_way))
