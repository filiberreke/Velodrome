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

## The first motorbike drops back beside you now and then. Watched during every ride.
var visits := {"times": 0, "beside": 0.0, "near": INF, "filmed": false, "was": ""}
func _watch_motorbike(dt: float) -> void:
	var convoy = game.piste_training.tour.convoy
	if convoy.visit == "beside" and visits.was != "beside": visits.times += 1
	visits.was = convoy.visit
	if convoy.visit.is_empty() or convoy.lead.away: return
	var tour = game.piste_training.tour
	var ahead: float = convoy.lead.progress - tour.progress
	if absf(ahead) > 2.4: return
	visits.beside += dt
	visits.near = minf(visits.near, absf(convoy.lead.shown - tour.lateral))
	for rival in convoy.rivals:
		if absf(rival.progress - convoy.lead.progress) < 2.0: visits.near = minf(visits.near, absf(rival.shown - convoy.lead.shown))
	var lens: Vector3 = convoy.operator.camera.global_basis.z
	var to_me: Vector3 = game.bikes[0].global_position + Vector3.UP - convoy.operator.camera.global_position
	if convoy.operator.raised >= 1.0 and lens.angle_to(to_me) < 0.35: visits.filmed = true

func _own_name_shown() -> bool:
	return game.bikes[0].get_children().any(func(part: Node) -> bool: return part is Label3D and part.visible)

## The song of the château: swells, has the road to itself, and fades. `behind` = metres past it.
var music := {"seconds": 0.0, "full": 0.0, "beside": 0.0, "others": -99.0, "jump": 0.0, "level": -60.0, "file": ""}
func _listen(tour: Node3D, behind: float, full: Vector2) -> void:
	var voice: AudioStreamPlayer = tour.sound.voices.song
	if voice.volume_db > -40.0: music.seconds += 1.0 / 30.0
	if voice.volume_db > -0.5: music.full += 1.0 / 30.0
	if behind > full.x and behind < full.y:
		music.beside = minf(music.beside, voice.volume_db)
		music.file = voice.stream.resource_path.get_file() if voice.stream != null else "nothing"
		for key in ["crowd", "cobbles", "helicopter"]: music.others = maxf(music.others, tour.sound.voices[key].volume_db)
	if voice.volume_db > -50.0: music.jump = maxf(music.jump, absf(voice.volume_db - music.level)) # Never a jump.
	music.level = voice.volume_db

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void: call_deferred("run_test")

## The player's own times wait next door until the test is done; also when a test was cut short.
func _set_aside() -> void:
	var folder := DirAccess.open("user://")
	for file in [Records.PATH, Records.PATH + ".bak"]:
		if FileAccess.file_exists(file) and not FileAccess.file_exists(file + ".mine"): folder.rename(file, file + ".mine")

func _bring_back() -> void:
	var folder := DirAccess.open("user://")
	for file in [Records.PATH, Records.PATH + ".bak"]:
		if FileAccess.file_exists(file + ".mine"): folder.rename(file + ".mine", file)

func _forget(path := Records.PATH) -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))

func ride(seconds: float) -> void:
	for i in roundi(seconds * 30.0): scene.advance(1.0 / 30.0)

func ride_until(done: Callable, limit := 900.0) -> bool:
	for i in roundi(limit * 30.0):
		if done.call(): return true
		scene.advance(1.0 / 30.0)
		_watch_motorbike(1.0 / 30.0)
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
	_set_aside()
	_forget()
	check(Tour.available("roubaix", "free_ride", "") and not Tour.available("roubaix", "take_lap", "") and Tour.available("velodrome", "free_ride", "") and not Tour.available("velodrome", "take_lap", "") and not Tour.available("gent", "take_lap", "") and not Tour.available("roubaix", "free_ride", "warm-up"), "Only free training has a way out")
	menu.venue_id = "velodrome"
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	check(not game.piste_training.touring() and not game.piste_training.tour.tunnel.open and not game.piste_training.tour.convoy.visible, "The Vélodrome keeps its secret")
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
	# The road outside stays a secret until the last seconds, and only for those who ride high.
	to_gate(5, 12.0)
	tour.hud.tip_left = 0.0
	ride(0.4)
	check(tour.hud.tip_left <= 0.0 and not tour.convoy.visible, "Low on the track nothing tells about the open gate")
	to_gate(6, 90.0)
	ride(0.4)
	check(tour.hud.tip_left <= 0.0, "Riding high, but still far away: nothing either")
	var kit: String = game.bikes[0].get_child(0).country_kit + game.bikes[0].get_child(0).skinsuit_png
	check(not tour.dressed and not tour.wardrobe.worn, "On the track you wear your own shirt")
	to_gate(6)
	ride(0.1)
	check(tour.hud.tip_left > 0.0, "Three seconds before the gate it is given away")
	to_gate(6)
	var before: Vector3
	var after: Vector3
	for i in 300:
		before = game.bikes[0].position
		scene.advance(1.0 / 30.0)
		after = game.bikes[0].position
		if tour.outside: break
	check(tour.outside, "Above line 6 you turn off")
	check(not _own_name_shown(), "No name above your own head")
	check(before.distance_to(after) < 0.8, "The bike does not jump at the turn-off (%.2f m)" % before.distance_to(after))
	check(tour.world.done == tour.world.tasks.size(), "All streets are built before you ride out")
	check(tour.convoy.car.node.visible and tour.convoy.lead.node.visible and tour.convoy.rivals.size() == 3, "Race car, camera motorbike and three riders wait outside")
	ride(0.7)
	check(game.bikes[0].get_child(0).skinsuit_png.ends_with("retro_suit.png") and game.bikes[0].get_child(0).helmet_png.ends_with("retro_helmet.png"), "Off the track you wear the retro shirt")
	for i in 3: check(tour.convoy.rivals[i].node.get_child(0).skinsuit_png.ends_with(["yellow", "blue", "rainbow"][i] + "_suit.png"), "Rival %d wears his own colours" % i)
	var seen := {"steepest": 0.0, "jump": 0.0, "hits": 0, "draft": 0.0, "swerve": 1.0, "empty": 0} # Lambdas copy plain numbers.
	var laps: int = scene.session.laps.size()
	var held: float = scene.distance
	check(ride_until(func():
		seen.steepest = maxf(seen.steepest, absf(scene.road_grade))
		seen.hits += _vehicle_contacts(tour)
		return tour.progress > tour.route.strip.x - 20.0), "The city loop reaches Espace Crupelandt")
	check(tour.decided and not tour.hell, "Riding in the middle keeps you in the city")
	check(seen.steepest > 0.5 and seen.steepest < 5.0, "No wall on the trainer when leaving the stadium (%.1f %%)" % seen.steepest)
	check(is_equal_approx(scene.distance, held) and scene.session.laps.size() == laps, "The track lap waits at the gate")
	var asphalt: float = scene.road_grade
	var speed: float = tour.speed
	ride(8.0)
	check(tour.in_sector == "crupelandt" and scene.road_grade > asphalt + 0.25 and scene.road_grade < 1.2, "The cobbles add a little resistance (%.2f %%)" % scene.road_grade)
	check(tour.speed < speed, "Cobbles cost speed at the same power")
	# Right behind the camera motorbike you are out of the wind.
	var lead = tour.convoy.lead
	check(tour.convoy.shelter(lead.progress - 4.0, lead.lateral) > 0.3 and tour.convoy.shelter(lead.progress - 60.0, lead.lateral + 3.0) < 0.05, "The motorbikes give a draft")
	ride_until(func():
		seen.hits += _vehicle_contacts(tour)
		return not tour.outside or tour.route.total(false) - tour.progress < 30.0)
	check(seen.hits == 0, "Cars and motorbikes never ride into the group (%d)" % seen.hits)
	check(tour.stadium_full, "The stands filled up while you were away")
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
	check(tour.wardrobe.worn, "The retro shirt stays on for the winner's salute")
	ride(Tour.UNDRESS_S + 1.0)
	check(not tour.wardrobe.worn and kit == game.bikes[0].get_child(0).country_kit + game.bikes[0].get_child(0).skinsuit_png, "After the race you wear your own shirt again")
	check(scene.session.laps.size() >= 1 and scene.session.laps[laps].get("tour", false) and not scene.session.laps[-1].get("tour", false), "Only the lap through the city is marked")
	# Out again, and into the hell of the north.
	scene.demo_power = 300.0
	to_gate(8)
	check(ride_until(func(): return tour.outside, 10.0), "Every lap you can ride out again")
	ride_until(func(): return tour.progress > tour.route.fork_s - 120.0)
	for i in 6: scene.steer(1)
	check(ride_until(func(): return tour.decided, 60.0) and tour.hell, "Keeping right at the fork leads to L'Enfer du Nord")
	# The level crossing: everybody stops, nobody is on the rails when the train is, waiting is free.
	var barrier = tour.streets.rail_crossing
	barrier.chance = 1.0
	seen.merge({"waited": 0.0, "under": 0, "through": 0, "trains": 0, "clock": 0.0})
	var trains: int = int(tour.records.data.get("trains", 0))
	seen["last"] = tour.global_transform * tour.route.at(0, tour.progress, tour.lateral)
	scene.steer(-1); scene.steer(-1)
	check(ride_until(func():
		var here: Dictionary = tour.route.locate(tour.progress, tour.hell)
		var now: Vector3 = tour.global_transform * tour.route.at(here.road, here.s, tour.lateral)
		if tour.outside: seen.jump = maxf(seen.jump, now.distance_to(seen.last))
		if here.road == Route.HELL: _listen(tour, here.s - tour.route.castle_s, Vector2(-15.0, 95.0))
		if barrier.waiting(tour.progress, tour.speed):
			seen.waited += 1.0 / 30.0
			if seen.clock == 0.0: seen.clock = tour.tour_clock
			elif tour.tour_clock > seen.clock + 0.1: seen.under += 1000
		var on_rails: bool = barrier.rolling and barrier.train_at < 14.0 and barrier.train_at + barrier.length() > -14.0
		if on_rails: seen.trains += 1
		for mover in tour.convoy.everyone():
			if mover.node.visible and not mover.away and on_rails and absf(mover.progress - barrier.middle) < 3.0: seen.under += 1
		if on_rails and absf(tour.progress - barrier.middle) < 3.0: seen.under += 1
		if barrier.shut > 0.6 and absf(tour.progress - barrier.middle) < barrier.ARM_AT + 0.8: seen.through += 1
		seen.last = now
		return not tour.outside), "The long loop comes back to the track as well")
	if tour.sound.enabled: check(music.file == "tour_dambiance_fr.mp3" and music.seconds > 22.0 and music.seconds < 60.0 and music.full > 2.0 and music.beside > -0.5 and music.others < -18.0 and music.jump < 2.5 and tour.sound.hush == 1.0 and not tour.sound.voices.song.playing, "The château plays its song in French: %s" % music)
	check(seen.trains > 60 and seen.waited > 4.0 and seen.waited < 30.0, "The race waits for the train (%.1f s)" % seen.waited)
	check(seen.under == 0 and seen.through == 0, "Nobody on the rails, nobody through the barrier, and the clock stands still (%d, %d)" % [seen.under, seen.through])
	check(int(tour.records.data.get("trains", 0)) == trains + 1 and barrier.state == barrier.OPEN and barrier.shut == 0.0, "Afterwards the road is open again")
	check(seen.jump > 0.2 and seen.jump < 1.2, "The fork and the merge are seamless (%.2f m)" % seen.jump)
	check(tour.records.best("pc", "arbre") > 0.0 and tour.records.best("pc", "arenberg") > 0.0, "Both extra sectors are timed")
	times = tour.records.times("pc", "crupelandt")
	check(times.size() == 2 and float(times[0].seconds) < float(times[1].seconds) and float(times[0].watts) == 300.0, "The faster second ride leads the ranking")
	# Stopping halfway outside restores the stadium.
	to_gate(8)
	ride_until(func(): return tour.outside and tour.progress > 300.0)
	var id: String = scene.activity.id
	var arena: Node3D = game.arena
	menu.exercise_page.finish("test")
	check(not tour.wardrobe.worn and kit == game.bikes[0].get_child(0).country_kit + game.bikes[0].get_child(0).skinsuit_png, "Stopping outside gives you your own shirt back")
	check(not tour.open and arena.visible and arena.get_node("RoadAccess").visible and arena.get_node("TreeCanopies").visible, "Stopping outside closes the gate again")
	var page = menu.exercise_page
	page._refresh()
	check(page.tabs.visible and page.tab == 0 and not page.cobble_ranking.visible, "The training page has a tab for the palmares now")
	page.show_tab(1)
	check(page.cobble_ranking.visible and not page.start_button.visible and page.cobble_ranking.rows.get_child_count() > 0, "Which shows the fastest times on the cobbles")
	menu.show_piste_exercise("flying_start")
	check(not page.tabs.visible and not page.cobble_ranking.visible and page.start_button.visible, "Other trainings do not mention it")
	menu.select_venue("roubaix")
	menu.show_piste_exercise("free_ride")
	check(page.tabs.visible and page.tab == 0 and page.start_button.visible, "Neither page nor venue change loses the tab")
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
	_bring_back()
	game.free()
	check(visits.times >= 2 and visits.beside > 8.0 and visits.filmed, "The camera motorbike comes alongside to film you (%d times, %.0f s)" % [visits.times, visits.beside])
	check(visits.near > 1.0, "And keeps his distance (%.2f m)" % visits.near)
	print("ROUBAIX_TOUR failures=", failures)
	quit(0 if failures == 0 else 1)

## Car or motorbike right on top of a rider?
func _vehicle_contacts(tour) -> int:
	var hits := 0
	var riders := [Vector2(tour.progress, tour.lateral)]
	for rival in tour.convoy.rivals:
		if not rival.away: riders.append(Vector2(rival.progress, rival.lateral))
	for mover in [tour.convoy.car, tour.convoy.lead, tour.convoy.second]:
		if mover.away or not mover.node.visible: continue
		for rider in riders:
			if absf(mover.progress - rider.x) < 2.1 and absf(mover.lateral - rider.y) < 0.75: hits += 1
	return hits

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
	# Through the gate: whatever line you ride, you keep clear of the end of the railing.
	for lateral in [-1.6, 0.0, 1.6]:
		for s in range(0, 40):
			var limits: Vector2 = route.gate_limits(s)
			check(limits.x < limits.y, "There is a way through the gate at %d m" % s)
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
	check(route.crossing_s > route.arenberg.y + 60.0 and route.crossing_s < route.roads[Route.HELL].length - 60.0, "The level crossing lies between the forest and the city")
	check(route.crr(Route.HELL, route.arenberg.x + 5.0) > route.crr(Route.HELL, route.arbre.x + 5.0) and route.crr(Route.HELL, route.arbre.x + 5.0) > route.crr(Route.CITY, route.strip.x + 5.0), "Five stars hurt more than one")
	check(route.line_factor(Route.CITY, route.strip.x + 5.0, 0.0) < route.line_factor(Route.CITY, route.strip.x + 5.0, 1.5), "The crown rides easier")
