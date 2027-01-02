extends SceneTree
## The road along the Amblève: bends, winners, water, cave, ponies, a jump over the road and a safari park; and
## nothing is drawn that the woods hide. Also the names on La Redoute, which have to stay on the road.
const Game := preload("res://main.gd")
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
class TestGame extends Game:
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
const FLAT := Ardennes.FLAT
const DT := 1.0 / 30.0
var failures := 0
var game: Node3D
var scene: Node3D
var tour: Node3D
var world: Node3D
var route: Ardennes

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("FAILED: " + message)
	print("FAILED: ", message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	game = TestGame.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	var menu = game.setup_panel
	menu.training_store.folder = "user://test_tour_river"
	menu.select_venue("velodrome")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	scene = game.piste_training
	tour = scene.tour
	scene.demo_power = 260.0
	tour.tunnel.open_now(scene)
	tour.outside = true
	for way in [Ardennes.WAY_OUT, Ardennes.WAY_FLAT]:
		tour._build_ardennes(way)
		while not tour.wallonia.work(1000.0): await process_frame
	tour._go("ardennes", Ardennes.WAY_FLAT)
	while not tour.wallonia.work(1000.0): await process_frame
	tour.forks_passed = 99
	world = tour.wallonia
	route = world.ardennes
	_test_road()
	_test_winners()
	_test_water()
	_test_animals()
	_test_jump()
	_test_tower()
	_test_paint()
	_test_words()
	await _test_curtain()
	menu.exercise_page.finish("test")
	game.free()
	print("TOUR_RIVER_OK" if failures == 0 else "TOUR_RIVER_FAILED: %d" % failures)
	quit(0 if failures == 0 else 1)

## Outside the industrial estate the road never runs straight for long, and it bends gently enough to ride.
func _test_road() -> void:
	var road: Object = route.roads[FLAT]
	var works := route.span(FLAT, "works")
	var straight := 0.0
	var longest := 0.0
	var tightest := INF
	for s in range(20, int(road.length) - 20, 5):
		var turn := absf(route.direction(FLAT, s - 5.0).signed_angle_to(route.direction(FLAT, s + 5.0), Vector3.UP))
		tightest = minf(tightest, 10.0 / maxf(turn, 0.0001))
		straight = straight + 5.0 if turn < 10.0 / 400.0 and not (s > works.from - 30.0 and s < works.to + 30.0) else 0.0
		longest = maxf(longest, straight)
	check(longest < 150.0, "No long straight along the river (%.0f m)" % longest)
	check(tightest > 24.0, "No hairpin either (%.0f m)" % tightest)
	var slopes := 0
	var places := 0
	for s in range(100, int(road.length) - 320, 10):
		if s > works.from - 60.0 and s < works.to + 60.0 or absf(s - route.data.marks.bridge) < 90.0: continue
		places += 1
		for side in [-1.0, 1.0]:
			if route.lie(FLAT, s, side) in [Ardennes.SLOPE, Ardennes.SHADE, Ardennes.ROCK, Ardennes.BANK]:
				slopes += 1
				break
	check(slopes > places * 0.85, "A slope nearly everywhere on one side (%d of %d)" % [slopes, places])
	for p in [route.park.x + 1.0, route.park.y + 1.0]: check(route.rattle(FLAT, p) > 0.0, "The cattle grid shakes the handlebars")
	for p in [route.park.x - 4.0, route.park.x + 60.0, 800.0]: check(route.rattle(FLAT, p) == 0.0, "And nothing else does")

func _test_winners() -> void:
	var river: Node3D = world.river
	check(river.banners.size() == river.WINNERS, "All winners hang along the road (%d)" % river.banners.size())
	var seen := {}
	var before := -INF
	for item in river.banners:
		seen[item.index] = true
		check(item.s > before + 7.0, "Room between two banners at %.0f m" % item.s)
		before = item.s
	check(seen.size() == river.WINNERS, "Every one of them once")
	check(before < route.gate_s, "The last one hangs before the gate")

func _nearest(river: Dictionary, p: Vector3) -> Array:
	var best := INF
	var at := 0
	for i in river.course.size():
		var away := Vector2(river.course[i].x - p.x, river.course[i].z - p.z).length()
		if away < best:
			best = away
			at = i
	return [best, at]

func _test_water() -> void:
	var main: Dictionary = world.nature.rivers.filter(func(item: Dictionary) -> bool: return item.road == FLAT)[0]
	var fall: Array = route.data.marks.fall_at
	var spot := _nearest(main, Vector3(fall[0], fall[1], fall[2]))
	check(spot[0] < main.wide[spot[1]] + 9.0, "The waterfall comes down in the river (%.1f m from its middle)" % spot[0])
	check(main.white[spot[1]] > 0.5, "And the river foams there")
	var cave: Dictionary = world.nature.rivers[-1]
	check(cave.open.has(3), "A stream under the ground")
	check(_nearest(main, cave.course[cave.course.size() - 1])[0] < 9.0, "That runs out into the river")
	var nature: Node3D = world.nature
	var sound := func(s: float) -> Vector2: return nature.water({"road": FLAT, "s": s})
	var falls: float = route.data.marks.falls
	check(sound.call(falls).y > 0.5 and sound.call(falls + 300.0).y < sound.call(falls).y * 0.5, "The waterfall is loudest beside it (%.2f, %.2f)" % [sound.call(falls).y, sound.call(falls + 300.0).y])
	check(sound.call(route.data.marks.bridge).x > 0.9, "On the bridge you hear the stream")
	var quiet := INF
	for s in range(100, 4500, 100): quiet = minf(quiet, sound.call(float(s)).x)
	check(quiet < 0.35, "Further from the water it is softer (%.2f)" % quiet)

func _test_animals() -> void:
	var safari: Node3D = world.safari
	check(route.park.y - route.park.x > 295.0 and route.park.y - route.park.x < 405.0, "A park of three to four hundred metres (%.0f m)" % (route.park.y - route.park.x))
	var count := {}
	for animal in safari.park.animals: count[animal.kind] = int(count.get(animal.kind, 0)) + 1
	check(count.get("Doe", 0) + count.get("Stag", 0) >= 45 and count.get("Boar", 0) + count.get("Piglet", 0) >= 30, "Deer and boar in numbers (%s)" % str(count))
	for animal in safari.park.animals + safari.meadow.animals:
		var herd: Node3D = safari.park if animal in safari.park.animals else safari.meadow
		var p: Vector3 = herd.middle + animal.at
		var road := INF
		for s in range(1700, 3700, 4): road = minf(road, Vector2(p.x - route.at(FLAT, s).x, p.z - route.at(FLAT, s).z).length())
		check(road > 5.5, "Nobody grazes on the road (%s, %.1f m)" % [animal.kind, road])
	check(safari.meadow.animals.size() >= 8, "A meadow full of ponies")
	check(safari.hiker_s > route.park.x and safari.hiker_s < route.park.y, "The hitchhiker stands in the park")
	var away: float = safari.hiker_place.origin.distance_to(route.at(FLAT, safari.hiker_s))
	check(away > route.half_width(FLAT, safari.hiker_s) + 1.0 and away < 7.0, "Beside the road, not on it (%.1f m)" % away)
	var words: Array = []
	for label in world.find_children("*", "Label3D", true, false): words.append(label.text)
	for text in ["BERLIN", "LA COURSE N'EST PAS", "PARC SAFARI", "LA GROTTE", "CASCADE"]: check(words.has(text), "You can read: %s" % text)
	check(not words.any(func(text: String) -> bool: return text.to_upper().contains("HAN")), "No cave is called by its name")
	for herd in world.life.herds:
		if herd.road == FLAT: check(herd.beasts.size() >= 5 and herd.until < route.park.y, "The herds that cross in the park are larger (%d) and stay there" % herd.beasts.size())

func _test_jump() -> void:
	var jump: Node3D = world.jump
	check(jump.jumpers.size() == 4, "Four who jump")
	for jumper in jump.jumpers:
		var lowest := INF
		var before: Vector3 = jumper.path[0].at
		var step := 0.0
		var side := 0.0
		for i in jumper.path.size():
			var p: Vector3 = jumper.path[i].at
			step = maxf(step, p.distance_to(before))
			before = p
			side = (p - jump.origin).dot(jump.across)
			if absf(side) < 3.5: lowest = minf(lowest, p.y - jump.origin.y)
			elif side > 11.0 or side < -10.0:
				var q: Vector3 = p - jump.origin
				check(q.y > jump.ground(side, q.dot(jump.along)) - 0.05, "Nobody rides under the grass (%.1f m beside the road)" % side)
		check(lowest > 4.8, "High over the road (%.1f m)" % lowest)
		check(step < 0.45, "In one movement (%.2f m)" % step)
		check((jumper.path[0].at - jump.origin).dot(jump.across) < -40.0 and side > 15.0, "From one side to the other")
		check(jumper.path[0].at.y - jump.origin.y > 15.0, "From high up")

func _test_tower() -> void:
	var top: Vector3 = world.works.beacon.position
	var seen := 0.0
	for s in range(2850, 3010, 5):
		var eye := route.at(FLAT, s - 4.6) + Vector3.UP * 2.7
		var to := top - eye
		var aside := rad_to_deg(absf(Vector3(to.x, 0, to.z).signed_angle_to(route.direction(FLAT, s), Vector3.UP)))
		var up := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
		if aside < 34.0 and up < 21.0: seen += 5.0
	check(seen >= 90.0, "The top of the radio tower is in the picture for a while (%.0f m)" % seen)

## All that is painted on La Redoute lies on the road, also a long name.
func _test_paint() -> void:
	var label: Label3D = world.hut_name
	label.text = "ALLEZ WWWWWWWWWWW"
	world._fit(label)
	var painted: Array = world.find_children("*", "Label3D", true, false).filter(func(item: Node) -> bool: return item.has_meta("room"))
	check(painted.size() == world.PAINTED.size() + 1, "All names found (%d)" % painted.size())
	for item: Label3D in painted:
		var box: AABB = item.get_aabb()
		var s := 0.0
		var best := INF
		for k in range(500, 1400):
			var away := route.at(0, k).distance_to(item.position)
			if away < best:
				best = away
				s = k
		for x in [box.position.x, box.end.x]:
			for y in [box.position.y, box.end.y]:
				var p := item.transform * Vector3(x, y, 0)
				var off := INF
				for k in range(-8, 9): off = minf(off, Vector2(p.x - route.at(0, s + k * 0.5).x, p.z - route.at(0, s + k * 0.5).z).length())
				check(off < route.half_width(0, s), "%s stays on the road (%.2f of %.2f m)" % [item.text, off, route.half_width(0, s)])

## Whatever EuroMax has to say fits in his bar, in both languages.
func _test_words() -> void:
	var font: Font = tour.hud.EuroMax.font("sb")
	var file := FileAccess.open("res://translations/translations.csv", FileAccess.READ)
	while not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() < 3 or not line[0].begins_with("TOUR_TV_"): continue
		for text in [line[1], line[2]]:
			var said: String = text.replace("{name}", "Maximilian").replace("{rival}", "Nederland")
			check(font.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x < tour.hud.voice.size.x - 240.0, "Too long for the bar: %s" % said)

## What the woods hide is not drawn, and comes back in time.
func _test_curtain() -> void:
	tour.progress = tour.route.progress_of(FLAT, 1150.0, tour.way)
	tour.speed = 10.0
	for i in 300: scene.advance(DT)
	var curtain: Node = world.curtain
	check(curtain.at >= 0 and curtain.hidden > 500, "Much is hidden (%d of %d)" % [curtain.hidden, curtain.things.size()])
	var here: Dictionary = tour.route.locate(tour.progress, tour.way)
	for i in curtain.things.size():
		var thing: GeometryInstance3D = curtain.things[i]
		var box: int = i * 5
		var near := Vector2(maxf(maxf(curtain.boxes[box] - route.at(FLAT, here.s).x, route.at(FLAT, here.s).x - curtain.boxes[box + 1]), 0.0), maxf(maxf(curtain.boxes[box + 2] - route.at(FLAT, here.s).z, route.at(FLAT, here.s).z - curtain.boxes[box + 3]), 0.0)).length()
		if near < 25.0: check(thing.layers == curtain.layers[i], "What is near is always there: %s" % thing.name)
	game.camera.global_position += Vector3.UP * 30.0
	curtain.animate(here, game.camera)
	check(curtain.at < 0 and curtain.things.all(func(thing: GeometryInstance3D) -> bool: return thing.layers != 0), "From the air everything is there")
	await process_frame
