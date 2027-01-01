extends SceneTree
## Easter egg: from the track of Roubaix over the hills of Flanders to the track of
## Ghent, through the hidden tunnel and back, in one and the same training.
const Game := preload("res://main.gd")
const Flanders := preload("res://venues/flanders/flanders_route.gd")
class TestGame extends Game:
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
const DT := 1.0 / 30.0
var failures := 0
var game: Node3D
var scene: Node3D
var menu

## The song of the yacht: swells, has the road to itself, and fades. `behind` = metres past it.
var music := {"seconds": 0.0, "full": 0.0, "beside": 0.0, "others": -99.0, "jump": 0.0, "level": -60.0, "file": ""}
func _listen(tour: Node3D, behind: float, full: Vector2) -> void:
	var voice: AudioStreamPlayer = tour.sound.voices.song
	if voice.volume_db > -40.0: music.seconds += DT
	if voice.volume_db > -0.5: music.full += DT
	if behind > full.x and behind < full.y:
		music.beside = minf(music.beside, voice.volume_db)
		music.file = voice.stream.resource_path.get_file() if voice.stream != null else "nothing"
		for key in ["crowd", "cobbles", "helicopter"]: music.others = maxf(music.others, tour.sound.voices[key].volume_db)
	if voice.volume_db > -50.0: music.jump = maxf(music.jump, absf(voice.volume_db - music.level)) # Never a jump.
	music.level = voice.volume_db

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("FAILED: " + message)
	print("FAILED: ", message)

func _initialize() -> void: call_deferred("run")

func ride_until(done: Callable, limit := 1500.0) -> bool:
	for i in ceili(limit / DT):
		if done.call(): return true
		scene.advance(DT)
		if i % 60 == 0: await process_frame # Let the engine tidy up, or quitting takes minutes.
	return false

## The player's own times wait next door until the test is done; also when a test was cut short.
func _set_aside() -> void:
	var folder := DirAccess.open("user://")
	for file in [Records.PATH, Records.PATH + ".bak"]:
		if FileAccess.file_exists(file) and not FileAccess.file_exists(file + ".mine"): folder.rename(file, file + ".mine")

func _bring_back() -> void:
	var folder := DirAccess.open("user://")
	for file in [Records.PATH, Records.PATH + ".bak"]:
		if FileAccess.file_exists(file + ".mine"): folder.rename(file + ".mine", file)

func _forget() -> void:
	for file in [Records.PATH, Records.PATH + ".bak", Records.PATH + ".tmp"]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func run() -> void:
	_set_aside()
	_forget()
	_test_roads()
	game = TestGame.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	menu = game.setup_panel
	menu.training_store.folder = "user://test_roubaix_gent"
	menu.select_venue("roubaix")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	scene = game.piste_training
	var tour = scene.tour
	tour.air.chance = 0.0
	scene.demo_power = 330.0
	scene.distance = tour._next_line(scene.distance) - 6.0
	scene.player_lane_target = 8
	scene.player_lane_offset = game.LANES[8]
	scene.player_speed = 9.0
	check(await ride_until(func(): return tour.outside, 20.0), "Out through the gate")
	check(tour.hills == null, "Nothing of Flanders is built before it is needed")
	await ride_until(func(): return tour.progress > tour.city.gent_s - 80.0)
	check(tour.place == "roubaix" and tour.way == 0 and not tour.decided, "The signpost still leaves a choice")
	tour.lane_target = 3
	check(await ride_until(func(): return tour.decided, 60.0) and tour.way == 2, "Keeping right at the signpost is straight on to Ghent")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.place == "flanders", 90.0), "Under the railway lies Flanders")
	check(not game.arena.visible and tour.hills.visible and not tour.streets.visible, "Only the hills are drawn")
	check(game.camera.environment == tour.outdoor, "Under a sky of its own")
	var seen := {"hardest": 0.0, "slowest": 99.0, "fastest": 0.0} # Lambdas copy plain numbers.
	check(await ride_until(func():
		seen.hardest = maxf(seen.hardest, scene.road_grade)
		seen.slowest = minf(seen.slowest, tour.speed)
		return tour.progress > 4000.0), "Three climbs")
	check(seen.hardest > 15.0 and seen.hardest <= 23.0, "The Koppenberg is steep on the trainer (%.1f %%)" % seen.hardest)
	check(seen.slowest > 1.2 and seen.slowest < 3.0, "Steep means slow, but nobody falls over (%.1f km/h)" % (seen.slowest * 3.6))
	for key in ["kwaremont", "paterberg", "koppenberg"]: check(tour.records.best("pc", key) > 20.0, "%s is timed" % key)
	var expected: float = tour.records.best("pc", "paterberg")
	check(absf(float(tour.records.times("pc", "paterberg")[0].kmh) / 3.6 * expected - 360.0) < 0.5, "The Paterberg measures 360 m")
	await ride_until(func():
		seen.fastest = maxf(seen.fastest, tour.speed)
		return tour.place == "gent" or tour.progress > 5700.0)
	check(seen.fastest > 14.0 and seen.fastest < 28.0, "Down the other side (%.0f km/h)" % (seen.fastest * 3.6))
	check(await ride_until(func(): return tour.place == "gent", 60.0), "The tunnel under the hall leads to the track of Ghent")
	check(game.venue.id == "gent" and menu.venue_id == "gent", "Game and menu are in Ghent now")
	check(scene.session.running() and scene.activity.venue_id == "roubaix", "It is still the same training")
	check(tour.convoy.car.away and not tour.convoy.rivals[0].away, "Cars stay outside, riders come along")
	var lap_count: int = scene.session.laps.size()
	# Rider, rivals and road all keep pointing the way you ride, right up to the track.
	seen["backwards"] = 0
	seen["was"] = game.bikes[0].global_position
	check(await ride_until(func():
		var step: Vector3 = game.bikes[0].global_position - seen.was
		seen.was = game.bikes[0].global_position
		if step.length() > 0.02 and step.length() < 1.0:
			for node in [game.bikes[0]] + tour.convoy.rivals.map(func(rival): return rival.node):
				if node.global_basis.z.dot(step.normalized()) < 0.5 and node.global_position.distance_to(seen.was) < 15.0: seen.backwards += 1
		return not tour.outside, 30.0), "Up the ramp onto the track")
	check(seen.backwards == 0, "Nobody comes the other way (%d)" % seen.backwards)
	check(is_equal_approx(scene.session.LAP, 500.0 / 3.0) and scene.session.laps.size() == lap_count + 1 and scene.session.laps[-1].leg == "gent", "The road counts as one lap")
	check(absf(float(scene.session.laps[-1].length_m) - scene.total_distance) < 1.0, "With its real length (%.0f m)" % float(scene.session.laps[-1].get("length_m", 0.0)))
	var there: float = scene.distance
	check(await ride_until(func(): return scene.session.laps.size() == lap_count + 2, 40.0) and absf(scene.distance - there - game.LAP) < 1.0, "After that every lap of 166,67 m counts")
	check(await ride_until(func(): return tour.finale.is_empty(), 90.0) and tour.hud.trophy_rank > 0, "Three laps for the win in Ghent")
	# The way in stays open: back out through the tunnel.
	check(tour.tunnel.open, "The tunnel you came through stays open")
	scene.player_lane_target = 0
	check(await ride_until(func(): return is_equal_approx(scene.player_lane_offset, game.LANES[0]) and tour.metres_to_gate() < 120.0, 60.0), "On the lowest line")
	var line: float = tour._next_line(scene.distance)
	await ride_until(func(): return scene.distance > line + 5.0, 60.0)
	check(not tour.outside, "Riding past does not take you in")
	scene.steer(-1)
	check(tour.wants_in and scene.player_lane_target == 0, "Steering further down does")
	scene.steer(1)
	check(not tour.wants_in, "Until you change your mind")
	scene.steer(-1)
	check(await ride_until(func(): return tour.outside, 60.0) and tour.place == "gent", "Into the infield")
	check(await ride_until(func(): return tour.place == "flanders", 40.0) and tour.way == Flanders.WAY_BACK, "Out on the other side of the hall")
	# The yacht in the canal: the helicopter lands on it while you ride past.
	var pad: Vector3 = tour.hills.yacht * (tour.hills.HELIPAD as Vector3)
	seen["pad"] = INF
	seen["berth"] = INF
	var bridge: Node3D = tour.hills.drawbridge
	seen["open"] = 0.0
	seen["scraped"] = 0
	seen["danger"] = 0
	var watch_bridge := func() -> void:
		seen.open = maxf(seen.open, bridge.lifted)
		if bridge.boat.position.distance_to(bridge.position) < 10.0 and bridge.lifted < 1.0: seen.scraped += 1
		for progress in [tour.progress] + tour.convoy.everyone().filter(func(m): return not m.away and m.node.visible).map(func(m): return m.progress):
			if absf(progress - bridge.middle) < 23.0 and (bridge.lifted > 0.0 or bridge.barred > 0.4): seen.danger += 1
	check(await ride_until(func():
		if tour.place != "flanders": return true
		watch_bridge.call()
		seen.pad = minf(seen.pad, tour.air.helicopter.position.distance_to(pad))
		_listen(tour, tour.progress - tour.hills.yacht_s, Vector2(-45.0, 15.0))
		var bike: Vector3 = tour.hills.yacht.affine_inverse() * tour.route.at(1, tour.progress, tour.lateral)
		if absf(bike.z) < 60.0: seen.berth = minf(seen.berth, absf(bike.x) - 8.5)
		return tour.progress > tour.hills.yacht_s + 160.0), "Past the yacht of the GO")
	check(seen.pad < 0.4, "The helicopter lands on the yacht (%.2f m)" % seen.pad)
	check(tour.air.helicopter.position.distance_to(pad) > 25.0, "And takes off again")
	check(seen.berth > 8.0 and seen.berth < 14.0, "The yacht lies in the canal, not on the towpath (%.1f m)" % seen.berth)
	# Where the towpath ends: a drawbridge that the yacht can pass, closed whenever somebody rides over it.
	check(await ride_until(func():
		watch_bridge.call()
		_listen(tour, tour.progress - tour.hills.yacht_s, Vector2(-45.0, 15.0))
		return tour.progress > bridge.middle + 60.0 or tour.place != "flanders", 60.0), "Over the drawbridge")
	if tour.sound.enabled: check(music.file == "tour_dambiance_nl.mp3" and music.seconds > 22.0 and music.seconds < 60.0 and music.full > 2.0 and music.beside > -0.5 and music.others < -18.0 and music.jump < 2.5 and tour.sound.hush == 1.0 and not tour.sound.voices.song.playing, "The yacht plays its song in Dutch: %s" % music)
	check(seen.open == 1.0 and seen.scraped == 0, "It stood open for the sailing boat (%.2f, %d)" % [seen.open, seen.scraped])
	check(seen.danger == 0, "And lay flat in time for everybody (%d)" % seen.danger)
	check(await ride_until(func(): return bridge.lifted >= 1.0, 60.0) and tour.progress < bridge.middle + 420.0, "Behind the race it opens again")
	check(await ride_until(func(): return tour.place == "roubaix"), "Two more climbs and under the railway again")
	check(tour.records.best("pc", "nokere") > 10.0 and tour.records.best("pc", "tiegem") > 10.0, "Both climbs are timed")
	check(game.venue.id == "roubaix" and tour.world_venue == game.arena and tour.streets.done == tour.streets.tasks.size(), "Roubaix stands again, streets and all")
	check(await ride_until(func(): return not tour.outside, 400.0) and tour.records.best("pc", "crupelandt") > 0.0, "Over Espace Crupelandt onto the track")
	check(await ride_until(func(): return tour.finale.is_empty(), 200.0), "And a finish")
	check(tour.records.best("pc", "gent") > 0.0 and tour.records.best("pc", "home") > 0.0, "Both journeys are timed")
	var worst := 0.0
	for i in range(1, scene.samples.size()): worst = maxf(worst, absf(float(scene.samples[i].height_m) - float(scene.samples[i - 1].height_m)))
	check(worst < 4.0, "The recorded height runs on without a jump (%.1f m)" % worst)
	check(float(scene.activity.get("distance_m", 0.0)) >= 0.0 and scene.total_distance > 12000.0, "Every metre counts")
	menu.exercise_page.finish("test")
	var speeds: Array = preload("res://ride_analysis.gd").laps(scene.activity, scene.samples).map(func(lap): return float(lap.get("game_speed_kmh", 0.0)))
	check(speeds.size() == scene.session.laps.size() and speeds.min() > 14.0 and speeds.max() < 60.0, "The history shows a believable speed for every lap (%s)" % str(speeds))
	menu.exercise_page.show_tab(1)
	var palmares = menu.exercise_page.cobble_ranking
	check(palmares.visible and palmares.regions.get_child_count() == 5, "The palmares lists cobbles, climbs and rides")
	palmares.show_region("flanders")
	check(palmares.cards.size() == 5 and palmares.rows.get_child_count() > 0, "Five climbs in Flanders")
	check(game.camera.environment == null and game.stadium_sun.visible, "The stadium has its own light back")
	await _test_secret()
	_forget()
	_bring_back()
	game.free()
	print("ROUBAIX_GENT failures=", failures)
	quit(0 if failures == 0 else 1)

func _on_infield(spot: Vector2) -> bool:
	var edge := PackedVector2Array()
	for i in 400:
		var p: Vector3 = game.arena.track.at(game.LAP * i / 400.0, 0.0)
		edge.append(Vector2(p.x, p.z))
	return Geometry2D.is_point_in_polygon(spot, edge)

## Starting in Ghent: nothing to see, until the right button is held long enough.
func _test_secret() -> void:
	menu.select_venue("gent")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	scene = game.piste_training
	var tour = scene.tour
	scene.demo_power = 250.0
	check(tour.place == "gent" and not tour.tunnel.open and tour.tunnel.get_child_count() == 0, "Ghent looks like it always did")
	check(game.arena.infield.get_node("GentOwnInfieldFloor").visible, "With its floor closed")
	tour.force_hold = true
	await ride_until(func(): return tour.held > 4.8, 10.0)
	check(not tour.tunnel.open, "Holding for less than five seconds does nothing")
	tour.force_hold = false
	scene.advance(DT)
	check(tour.held == 0.0, "Letting go starts over")
	scene.steer(-1)
	check(not tour.wants_in, "There is no way in yet")
	tour.force_hold = true
	check(await ride_until(func(): return tour.tunnel.open, 6.0), "Five seconds open the floor")
	tour.force_hold = false
	check(not game.arena.infield.get_node("GentOwnInfieldFloor").visible, "The hatches slide away")
	for road in tour.tunnel.route.roads:
		for i in road.directions.size() - 1: check(absf(road.directions[i].angle_to(road.directions[i + 1])) < 0.06, "No kink in the road over the infield")
	for rail in tour.tunnel.rails:
		if not rail is MeshInstance3D: continue
		for corner in 8:
			var spot: Vector3 = rail.mesh.get_aabb().get_endpoint(corner)
			check(_on_infield(Vector2(spot.x, spot.z)), "The railings of the tunnel stand on the infield, not on the track (%s)" % spot)
	menu.exercise_page.finish("test")
	check(not tour.tunnel.open and game.arena.infield.get_node("GentOwnInfieldFloor").visible and game.arena.get_node("GentFloor").visible, "After the training the floor is closed again")
	# Once more, and stop halfway to Roubaix.
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	tour = scene.tour
	scene.demo_power = 300.0
	tour.force_hold = true
	await ride_until(func(): return tour.tunnel.open, 8.0)
	tour.force_hold = false
	await ride_until(func(): return tour.tunnel.opened_for > 4.0, 8.0)
	scene.steer(-1)
	check(await ride_until(func(): return tour.place == "flanders" and tour.progress > 500.0, 200.0), "From Ghent to Roubaix works as well")
	menu.exercise_page.finish("test")
	check(game.arena.visible and not tour.visible and game.camera.environment == null, "Stopping on the road brings back the track")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	check(scene.tour.place == "gent" and not scene.touring() and not scene.tour.tunnel.open, "A new training starts on the closed floor")
	menu.exercise_page.finish("test")

func _test_roads() -> void:
	var route := Flanders.new()
	for item in [["kwaremont", 0, 700.0, 5.5, 11.5], ["paterberg", 0, 360.0, 12.9, 20.5], ["koppenberg", 0, 600.0, 11.3, 22.5], ["nokere", 1, 350.0, 5.7, 7.5], ["tiegem", 1, 560.0, 5.8, 9.5]]:
		var span := route.span(item[1], item[0])
		var rise := route.roads[item[1]].y(span.to) - route.roads[item[1]].y(span.from)
		check(is_equal_approx(span.to - span.from, item[2]) and absf(rise / item[2] * 100.0 - item[3]) < 0.7, "%s: %.0f m at %.1f %%" % [item[0], span.to - span.from, rise / item[2] * 100.0])
		var steepest := 0.0
		for s in range(int(span.from), int(span.to)): steepest = maxf(steepest, (route.roads[item[1]].y(s + 1.0) - route.roads[item[1]].y(s)) * 100.0)
		check(steepest <= item[4] and steepest > item[4] - 2.5, "%s peaks at %.1f %%" % [item[0], steepest])
	for road in 2:
		var length := route.roads[road].length
		for s in range(1, int(length)):
			var a := route.at(road, s - 1.0)
			var b := route.at(road, s)
			if a.distance_to(b) > 1.1: check(false, "Gap in road %d at %d m" % [road, s])
			# The open land never comes through the road.
			for x in [-1.5, 0.0, 1.5]:
				var p := route.at(road, s, x)
				if route.land(Vector2(p.x, p.z)) > p.y - 0.1: check(false, "Land above road %d at %d m" % [road, s])
	check(route.at(0, -20.0).distance_to(route.at(0, 0.0)) > 19.0, "Roads run on straight beyond their ends")
