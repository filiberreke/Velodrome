extends SceneTree
## Easter egg: from the Vélodrome through the cellar into the Ardennes. The loop of Liège
## back to the Vélodrome, the road to Ghent, and from Ghent back again; one training.
const Game := preload("res://main.gd")
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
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
var seen := {}

## The song of the chalet: swells, has the road to itself, and fades. It starts at 0:40.
var music := {"seconds": 0.0, "full": 0.0, "beside": 0.0, "others": -99.0, "jump": 0.0, "level": -60.0, "file": "", "at": 0.0}
func _listen(behind: float) -> void:
	var voice: AudioStreamPlayer = tour.sound.voices.song
	if voice.volume_db > -40.0: music.seconds += DT
	if voice.volume_db > -0.5: music.full += DT
	if behind > -40.0 and behind < 65.0:
		music.beside = minf(music.beside, voice.volume_db)
		music.file = voice.stream.resource_path.get_file() if voice.stream != null else "nothing"
		music.at = voice.get_playback_position()
		for key in ["crowd", "cobbles", "helicopter", "wind"]: music.others = maxf(music.others, tour.sound.voices[key].volume_db)
	if voice.volume_db > -50.0: music.jump = maxf(music.jump, absf(voice.volume_db - music.level)) # Never a jump.
	music.level = voice.volume_db

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("FAILED: " + message)
	print("FAILED: ", message)

func _initialize() -> void: call_deferred("run")

func ride_until(done: Callable, limit := 1800.0) -> bool:
	for i in ceili(limit / DT):
		if done.call(): return true
		scene.advance(DT)
		_look_around()
		if i % 60 == 0: await process_frame # Let the engine tidy up, or quitting takes minutes.
	return false

## Everything that moves keeps clear of the rider.
func _look_around() -> void:
	for item in tour.heard: heard[item] = int(heard.get(item, 0)) + 1
	if tour.place == "ardennes":
		var spot: Dictionary = tour.route.locate(tour.progress, tour.way)
		if spot.road == Ardennes.OUT and not seen.has("sung"): _listen(spot.s - tour.wallonia.chalet_s)
		if tour.heard.has("kayak") and tour.route.roads[spot.road].section(spot.s).key in ["tunnel", "plaza", "town"]: seen["kayak in town"] = true
		if tour.commentary.said.has("ATTACK"): seen["cobbles"] = true
	for mover in [tour.convoy.car, tour.convoy.lead, tour.convoy.second]:
		if mover.node.is_visible_in_tree() and (tour.indoors() or not tour.outside): seen["driven in"] = tour.place
	if tour.place != "ardennes" or not tour.outside: return
	var life: Node3D = tour.wallonia.life
	var me: Vector3 = tour.to_local(game.bikes[0].global_position)
	var ahead: float = tour.convoy.rivals.map(func(rival): return -INF if rival.away else rival.progress).max()
	if tour.heard.has("kannibaal") and life.eddy.progress < maxf(ahead, tour.progress): seen["false winner"] = int(seen.get("false winner", 0)) + 1
	if tour.heard.has("gentleman"): seen["eddy behind"] = tour.progress - life.eddy.progress
	if life.eddy.node.is_visible_in_tree(): # Whoever changes his mind all the time, flickers.
		var moved: float = life.eddy.lateral - float(seen.get("eddy was", 0.0))
		if signf(moved) == seen.get("eddy went", 0.0): seen["eddy was"] = life.eddy.lateral
		elif absf(moved) > 0.06:
			seen["eddy turns"] = int(seen.get("eddy turns", 0)) + 1
			seen["eddy went"] = signf(moved)
			seen["eddy was"] = life.eddy.lateral
	for i in tour.convoy.rivals.size(): # Whoever you follow rides in a straight line.
		var rival = tour.convoy.rivals[i]
		if tour.convoy.follows(rival, tour):
			if seen.has("line %d" % i): seen["wandered"] = float(seen.get("wandered", 0.0)) + absf(rival.lateral - float(seen["line %d" % i]))
			seen["followed"] = float(seen.get("followed", 0.0)) + DT
			seen["line %d" % i] = rival.lateral
		else: seen.erase("line %d" % i)
	for herd in life.herds:
		for beast in herd.beasts:
			if not beast.node.is_visible_in_tree(): continue
			_keep("herd", me.distance_to(beast.node.position))
			for mover in tour.convoy.everyone():
				if not mover.away: _keep("herd and race", beast.node.position.distance_to(tour.to_local(mover.node.global_position)))
	for item in [["eddy", life.eddy.node], ["racer", life.racer.node], ["dog", life.dog], ["car", tour.convoy.car.node], ["lead", tour.convoy.lead.node], ["second", tour.convoy.second.node]]:
		if item[1].is_visible_in_tree(): _keep(item[0], me.distance_to(tour.to_local(item[1].global_position)))
	for jumper in tour.wallonia.jump.jumpers: # Over the heads of everyone.
		if not jumper.node.is_visible_in_tree() or jumper.at <= 0.0: continue
		_keep("bmx", me.distance_to(jumper.node.position))
		for mover in tour.convoy.everyone():
			if not mover.away: _keep("bmx and race", jumper.node.position.distance_to(tour.to_local(mover.node.global_position)))
	if tour.air.helicopter.visible: _keep("pad", tour.air.helicopter.position.distance_to(seen.get("pad", Vector3.INF)))

func _keep(key: String, metres: float) -> void: closest[key] = minf(closest.get(key, INF), metres)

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

func _begin(venue: String) -> void:
	menu.select_venue(venue)
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	scene = game.piste_training
	tour = scene.tour
	scene.demo_power = 330.0

func _open_tunnel() -> void:
	tour.force_hold = true
	check(await ride_until(func(): return tour.tunnel.open, 6.0), "Five seconds open the tunnel in %s" % tour.place)
	tour.force_hold = false
	await ride_until(func(): return tour.tunnel.opened_for > 4.0, 8.0)
	var lights: MeshInstance3D = tour.tunnel.get_node_or_null("Passage lamps") # Only the Vélodrome has these.
	if lights != null: check((lights.global_transform * lights.get_aabb()).position.z > tour.tunnel.LONGER, "No lamp hangs in the air in front of the passage")

func _ride_into_tunnel() -> void:
	scene.player_lane_target = 0
	await ride_until(func(): return is_equal_approx(scene.player_lane_offset, game.LANES[0]), 60.0)
	scene.steer(-1)
	check(await ride_until(func(): return tour.outside, 60.0), "Down into the tunnel")

func run() -> void:
	_set_aside()
	_forget()
	_test_roads()
	game = TestGame.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	menu = game.setup_panel
	menu.training_store.folder = "user://test_roubaix_ardennes"
	await _test_loop()
	await _test_flat()
	await _test_to_ghent()
	await _test_to_villers()
	await _test_valley()
	menu.exercise_page.finish("test")
	var speeds: Array = preload("res://ride_analysis.gd").laps(scene.activity, scene.samples).map(func(lap): return float(lap.get("game_speed_kmh", 0.0)))
	check(speeds.size() == scene.session.laps.size() and speeds.min() > 14.0 and speeds.max() < 60.0, "The history shows a believable speed for every lap (%s)" % str(speeds))
	menu.exercise_page.show_tab(1)
	var palmares = menu.exercise_page.cobble_ranking
	check(palmares.visible and palmares.regions.get_child_count() == 5 and palmares.region == "ardennes" and palmares.cards.size() == 6, "The palmares lists the climbs of the Ardennes")
	palmares.show_region("rides")
	check(palmares.cards.has("luik") and palmares.cards.has("valley") and palmares.cards.has("flat"), "And the whole rides")
	var worst := 0.0
	for i in range(1, scene.samples.size()): worst = maxf(worst, absf(float(scene.samples[i].height_m) - float(scene.samples[i - 1].height_m)))
	check(worst < 4.0, "The recorded height runs on without a jump (%.1f m)" % worst)
	await _test_closed()
	print("HEARD ", heard)
	print("CLOSEST ", closest)
	_forget()
	_bring_back()
	game.free()
	print("ROUBAIX_ARDENNES failures=", failures)
	quit(0 if failures == 0 else 1)

## Starting in the Vélodrome: the cellar, the Stockeu, right at the signpost, and home.
func _test_loop() -> void:
	_begin("velodrome")
	var arena: Node3D = game.arena
	var white := 0
	for i in 600:
		tour.air.enter_ardennes()
		white += int(tour.air.snowing)
		tour.air.leave_ardennes()
	check(white > 100 and white < 200, "It snows one time in four (%d of 600)" % white)
	tour.air.snow_chance = 1.0
	check(tour.place == "velodrome" and not tour.tunnel.open and tour.tunnel.get_child_count() == 0, "The Vélodrome looks like it always did")
	var boarding: Mesh = arena.get_node("Glazen binnenboarding").mesh
	scene.steer(-1)
	check(not tour.wants_in, "There is no way in yet")
	await _open_tunnel()
	check(arena.get_node("Glazen binnenboarding").mesh != boarding, "The boarding opens")
	await _ride_into_tunnel()
	check(tour.place == "velodrome", "Between the boxes")
	seen["was"] = game.bikes[0].global_position
	seen["step"] = 0.0
	check(await ride_until(func():
		if tour.place == "velodrome":
			seen.step = maxf(seen.step, game.bikes[0].global_position.distance_to(seen.was))
			seen.was = game.bikes[0].global_position
		return tour.place == "ardennes", 60.0) and tour.way == Ardennes.WAY_BACK, "The cellar comes out in Villers Pratte")
	check(seen.step < 0.8, "Without a jump (%.2f m)" % seen.step)
	check(tour.air.snowing, "It snows")
	check(tour.wallonia.crowd.wear == "snow", "And the public has dressed for it")
	tour.air.snow_chance = 0.0
	check(not game.arena.visible and tour.wallonia.visible, "Only the Ardennes are drawn")
	check(await ride_until(func(): return tour.progress > 1090.0), "Up the Stockeu")
	check(tour.records.best("pc", "stockeu") > 30.0, "The Stockeu is timed")
	tour.lane_target = 3
	check(await ride_until(func(): return tour.way == Ardennes.WAY_LOOP, 60.0), "Right is the loop of Liège")
	tour.lane_target = 0
	var pad: Vector3 = tour.wallonia.chalet * (tour.wallonia.helipad as Vector3)
	seen["pad"] = pad
	check(await ride_until(func(): return not tour.travelling.is_empty() or not tour.outside), "All the way round")
	check(await ride_until(func(): return tour.place == "velodrome", 20.0) and game.arena == arena, "The Vélodrome still stands")
	check(closest.get("pad", INF) < 0.5, "The helicopter lands behind the house of the GO (%.2f m)" % closest.get("pad", INF))
	seen["sung"] = true
	if tour.sound.enabled: check(music.file == "tour_dambiance_omloop.mp3" and music.at >= 40.0 and music.at < 90.0 and music.seconds > 20.0 and music.seconds < 60.0 and music.full > 2.0 and music.beside > -0.5 and music.others < -18.0 and music.jump < 2.5 and tour.sound.hush == 1.0 and not tour.sound.voices.song.playing, "The chalet plays its Christmas song from 0:40: %s" % music)
	check(tour.stadium_full, "With full stands")
	check(await ride_until(func(): return not tour.outside, 40.0), "Up the ramp and onto the track")
	check(await ride_until(func(): return tour.finale.is_empty(), 90.0) and tour.hud.trophy_rank > 0, "Two laps for the Golden Boar")
	check(tour.records.best("pc", "luik") > 0.0, "The loop is timed")
	check(tour.records.best("pc", "rosier_top") > 10.0 and tour.records.best("pc", "rosier") == 0.0, "So is its part of the Rosier")

## Twice around the flat road beside the river, and in by the east gate.
func _test_flat() -> void:
	await _ride_into_tunnel()
	check(await ride_until(func(): return tour.place == "ardennes", 60.0) and not tour.air.snowing, "Out of the cellar, and no snow this time")
	check(tour.wallonia.crowd.wear == ("rain" if tour.air.wet else ""), "No hats and scarves without snow")
	tour.lane_target = -1
	check(await ride_until(func(): return tour.way == Ardennes.WAY_VALLEY, 90.0), "Around the Stockeu")
	check(await ride_until(func(): return tour.way == Ardennes.WAY_FLAT), "Before the Roche-aux-Faucons left, along the river")
	tour.lane_target = 0
	var river: float = tour.route.progress_of(Ardennes.FLAT, 60.0, tour.way)
	check(await ride_until(func(): return tour.progress > river), "On the river road")
	check(await ride_until(func(): return tour.laps == 1), "Past the sign before the gate")
	check(tour.way == Ardennes.WAY_FLAT and tour.records.times("pc", "flat").size() == 1, "Who stays on the road rides another round, and has a time")
	check(tour.records.best("pc", "ambleve") > 60.0, "The time trial along the Amblève is timed")
	seen["was"] = game.bikes[0].global_position
	seen["step"] = 0.0
	check(await ride_until(func():
		seen.step = maxf(seen.step, game.bikes[0].global_position.distance_to(seen.was))
		seen.was = game.bikes[0].global_position
		return tour.way == Ardennes.WAY_VALLEY, 200.0) and tour.progress < 700.0, "The next round starts in town")
	await ride_until(func():
		seen.step = maxf(seen.step, game.bikes[0].global_position.distance_to(seen.was))
		seen.was = game.bikes[0].global_position
		return false, 1.0)
	check(seen.step < 0.9, "Without a jump (%.2f m)" % seen.step)
	tour.lane_target = -1
	check(await ride_until(func(): return tour.way == Ardennes.WAY_FLAT), "Along the river once more")
	tour.lane_target = 0
	await ride_until(func(): return tour.progress > river)
	tour.lane_target = 1
	check(await ride_until(func(): return tour.way == Ardennes.WAY_GATE), "Right at the sign")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.place == "velodrome", 60.0), "Through the east gate")
	check(tour.laps == 2 and tour.records.times("pc", "flat").size() == 2, "Two rounds, two times")
	check(await ride_until(func(): return not tour.outside, 40.0) and tour.finale.leg == "flat", "Up into the Vélodrome")
	check(await ride_until(func(): return tour.finale.is_empty(), 90.0), "And a finish after two rounds")
	for item in ["kayak", "prono", "boar", "deer", "bmx", "grid", "hiker"]: check(heard.has(item), "Along the river you meet: %s" % item)
	check(int(heard.grid) == 4 and int(heard.hiker) == 2 and int(heard.bmx) == 8, "Two cattle grids, one hitchhiker and four jumps in every round (%d, %d, %d)" % [heard.grid, heard.hiker, heard.bmx])
	for item in ["DOYENNE", "WATERFALL", "CAVE", "PONY_MEADOW", "BMX", "SAFARI", "HITCHHIKER"]: check(tour.commentary.said.has(item), "They talk about it: %s" % item)
	for item in [["bmx", 3.4], ["bmx and race", 3.4], ["herd", 1.6], ["herd and race", 1.5]]: check(closest.get(item[0], 0.0) > item[1], "%s keeps clear along the river (%.2f m)" % [item[0], closest.get(item[0], 0.0)])
	check(not seen.has("kayak in town"), "Nobody announces a kayak between the houses")
	check(not seen.has("cobbles"), "No talk of cobbles on the asphalt of the Ardennes")
	for label in tour.wallonia.find_children("*", "Label3D", true, false):
		var words: PackedStringArray = label.text.split(" ", false)
		for word in ["GENT", "VLAK", "RONDE", "RONDJE", "VALLEI", "AUTO'S", "OOSTPOORT", "ARDENNEN"]:
			check(not words.has(word), "Signs in Villers Pratte are in French: " + label.text)
	check(float(seen.get("followed", 0.0)) > 120.0 and seen.wandered / seen.followed * 60.0 < 1.5, "The wheel you follow stays in line (%.1f m sideways in %.0f s)" % [seen.wandered, seen.followed])

## Once more, and left at the signpost.
func _test_to_ghent() -> void:
	check(tour.tunnel.open, "The cellar stays open")
	await _ride_into_tunnel()
	check(await ride_until(func(): return tour.place == "ardennes", 60.0), "Out again")
	check(await ride_until(func(): return tour.progress > 420.0) and tour.way == Ardennes.WAY_BACK, "Who does not choose rides up the Stockeu")
	tour.lane_target = -1
	check(await ride_until(func(): return tour.progress > 1200.0) and tour.way == Ardennes.WAY_BACK, "Left goes to Ghent")
	tour.lane_target = 0
	check(await ride_until(func(): return tour.place == "gent"), "Over the Roche-aux-Faucons to Ghent")
	check(tour.records.best("pc", "faucons") > 20.0, "The Roche-aux-Faucons is timed")
	var camp: Dictionary = tour.wallonia.hills.span(Ardennes.BACK, "plateau")
	var slope := 0.0
	for step in int((camp.to - camp.from) / 5.0):
		for side in [-1.0, 1.0]:
			if tour.wallonia.ardennes.lie(Ardennes.BACK, camp.from + step * 5.0, side) == Ardennes.ROCK: continue
			var low: float = tour.route.at(Ardennes.BACK, camp.from + step * 5.0, side * 6.0).y
			slope = maxf(slope, absf(tour.route.at(Ardennes.BACK, camp.from + step * 5.0, side * 9.0).y - low))
	check(slope < 0.4, "The tents above the drop stand on the ground (%.2f m)" % slope)
	check(game.venue.id == "gent" and menu.venue_id == "gent", "Game and menu are in Ghent now")
	check(await ride_until(func(): return not tour.outside, 40.0), "Onto the track of Ghent")
	check(scene.session.laps[-1].leg == "doyenne", "The road counts as one lap")
	check(await ride_until(func(): return tour.finale.is_empty(), 90.0), "A finish there too")

## Out of Ghent: straight on under the railway lies Villers Pratte.
func _test_to_villers() -> void:
	await _ride_into_tunnel()
	check(tour.place == "gent", "Into the tunnel of Ghent")
	check(tour.route.forks.is_empty(), "No choices under the ground")
	check(await ride_until(func(): return tour.place == "flanders", 60.0), "Out into the streets of Ghent")
	check(tour.next_fork().s > 350.0 and tour.route.at(3, tour.route.UNDER_M).distance_to(tour.route.at(1, 330.0)) < 135.0, "The bridge stands at the end of the street, in full view")
	tour.lane_target = 1
	check(await ride_until(func(): return tour.place == "ardennes", 120.0) and tour.way == Ardennes.WAY_OUT, "Straight on, under the bridge, lie the Ardennes")
	tour.lane_target = 0
	seen["slowest"] = 99.0
	seen["fastest"] = 0.0
	check(await ride_until(func():
		if tour.place == "ardennes":
			seen.slowest = minf(seen.slowest, tour.speed)
			seen.fastest = maxf(seen.fastest, tour.speed)
		return tour.place == "velodrome"), "Over La Redoute and the Rosier to the Vélodrome")
	check(seen.slowest > 1.2 and seen.slowest < 3.5, "La Redoute is steep (%.1f km/h)" % (seen.slowest * 3.6))
	check(seen.fastest > 14.0 and seen.fastest < 28.0, "Down the other side (%.0f km/h)" % (seen.fastest * 3.6))
	for key in ["redoute", "rosier"]: check(tour.records.best("pc", key) > 60.0, "%s is timed" % key)
	check(game.venue.id == "velodrome", "A new Vélodrome stands there")
	check(await ride_until(func(): return not tour.outside, 40.0), "Up out of the cellar")
	check(scene.session.laps[-1].leg == "ardennes" and is_equal_approx(scene.session.LAP, 250.0), "Laps of 250 m again")
	check(await ride_until(func(): return tour.finale.is_empty(), 90.0), "And a finish")
	for item in ["truck", "boar", "deer", "bark", "bark_home", "eddy", "kannibaal", "adieu", "racer"]: check(heard.has(item), "On the way you meet: %s" % item)
	check(heard.has("gentleman") and float(seen.get("eddy behind", 0.0)) > 1.0, "Eddy leaves the climbs to those who race for them (%.1f m behind)" % float(seen.get("eddy behind", 0.0)))
	check(not seen.has("false winner"), "He only wins when he is first")
	for item in [["herd", 1.6], ["herd and race", 1.5], ["eddy", 0.6], ["racer", 1.7], ["dog", 0.7], ["car", 4.0], ["lead", 1.5], ["second", 2.5]]:
		check(closest.get(item[0], INF) > item[1], "%s keeps clear of you (%.2f m)" % [item[0], closest.get(item[0], INF)])

## The flat way around the Stockeu, and looking about on the way.
func _test_valley() -> void:
	var stockeu: float = tour.records.best("pc", "stockeu")
	await _ride_into_tunnel()
	check(await ride_until(func(): return tour.place == "ardennes", 60.0), "Out of the cellar once more")
	check(await ride_until(func(): return tour.progress > 200.0) and tour.next_fork().s < 360.0, "The first signpost stands in town")
	tour.lane_target = -1
	check(await ride_until(func(): return tour.progress > 380.0) and tour.way == Ardennes.WAY_VALLEY, "Left is the way around the Stockeu")
	tour.lane_target = 0
	await _test_looking()
	seen["eddy turns"] = 0
	var hall := 342.0 + float(tour.route.roads[Ardennes.VALLEY].length)
	check(await ride_until(func(): return tour.progress > hall), "Along the old railway")
	check(tour.records.best("pc", "stockeu") == stockeu, "Without the Stockeu")
	check(await ride_until(func(): return tour.place == "gent"), "And so to Ghent")
	check(heard.has("eddy") and int(seen["eddy turns"]) < 60, "Eddy rides a steady line (%d turns)" % int(seen["eddy turns"]))
	check(await ride_until(func(): return not tour.outside, 40.0), "Onto the track of Ghent again")
	check(scene.session.laps[-1].leg == "valley", "The history knows which way you came")
	check(await ride_until(func(): return tour.finale.is_empty(), 90.0), "A finish for this road as well")
	check(not seen.has("driven in"), "No car or motorbike ever drives into a hall (%s)" % str(seen.get("driven in", "")))

## Hold a key or an arrow and you look aside through your own eyes. The arrows do not steer out here.
func _test_looking() -> void:
	var lane: float = tour.lane_target
	var front := func() -> Vector3: return tour.global_basis * tour.route.direction(tour.route.locate(tour.progress, tour.way).road, tour.route.locate(tour.progress, tour.way).s)
	for item in [["key", KEY_L, -1], ["key", KEY_M, 1], ["ride", "LEFT", -1], ["ride", "RIGHT", 1]]:
		for down in [true, false]:
			if item[0] == "key":
				var event := InputEventKey.new()
				event.keycode = item[1]
				event.pressed = down
				game._input(event)
			else: game._ride_raw_button({"source_button": item[1], "pressed": down}, false)
			if not down: game._refresh_look_back()
			for i in 30: scene.advance(DT)
			var ahead: Vector3 = front.call()
			var look: Vector3 = -game.camera.global_basis.z
			var aside := rad_to_deg(ahead.signed_angle_to(Vector3(look.x, 0, look.z), Vector3.UP))
			if down:
				check(game.look_side == item[2] and signf(aside) == -item[2] and absf(aside) > 12.0 and absf(aside) < 128.0, "%s looks aside (%.0f degrees)" % [str(item[1]), aside])
				check(game.camera.global_position.distance_to(game.bikes[0].global_position) < 2.2 and not game.bikes[0].visible, "Through the eyes of the rider")
			else: check(game.look_side == 0 and absf(aside) < 25.0 and game.bikes[0].visible, "%s released: eyes on the road (%.0f degrees)" % [str(item[1]), aside])
	check(tour.lane_target == lane, "Looking is not steering")

## After the training everything is as it was.
func _test_closed() -> void:
	check(game.arena.visible and not tour.visible and game.camera.environment == null, "The stadium has its own light back")
	check(not tour.tunnel.open and game.venue.id == "gent", "The floor of Ghent is closed again")
	for i in 5: scene.advance(DT)
	menu.select_venue("velodrome")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	check(scene.tour.place == "velodrome" and not scene.touring() and not scene.tour.tunnel.open and game.arena.get_node("LevendigMiddenterrein/Keldertrap").visible, "A new training starts with a closed cellar")
	menu.exercise_page.finish("test")

func _test_roads() -> void:
	var route := Ardennes.new()
	for item in [["redoute", 0, 920.0, 9.0, 20.0], ["rosier", 0, 1100.0, 5.9, 10.0], ["stockeu", 1, 560.0, 12.0, 19.0], ["faucons", 1, 440.0, 9.5, 13.5]]:
		var span := route.span(item[1], item[0])
		var rise := route.roads[item[1]].y(span.to) - route.roads[item[1]].y(span.from)
		var steepest := 0.0
		for s in range(int(span.from), int(span.to)): steepest = maxf(steepest, (route.roads[item[1]].y(s + 1.0) - route.roads[item[1]].y(s)) * 100.0)
		check(is_equal_approx(span.to - span.from, item[2]) and absf(rise / item[2] * 100.0 - item[3]) < 1.2 and steepest <= item[4], "%s: %.0f m at %.1f %%, at most %.1f %%" % [item[0], span.to - span.from, rise / item[2] * 100.0, steepest])
	var road: Object = route.roads[Ardennes.VALLEY]
	var climbed := 0.0
	for s in int(road.length) - 1:
		var up: float = road.y(s + 1.0) - road.y(float(s))
		climbed += maxf(0.0, up)
		if up > 0.024: check(false, "The valley is flat (%.1f %% at %d m)" % [up * 100.0, s])
	check(climbed < 32.0, "The valley hardly climbs (%.0f m)" % climbed)
	road = route.roads[Ardennes.FLAT]
	climbed = 0.0
	for s in int(road.length) - 1:
		var up: float = road.y(s + 1.0) - road.y(float(s))
		climbed += maxf(0.0, up)
		if up > (0.075 if absf(s - route.data.marks.bridge) < 80.0 else 0.015): check(false, "The river road is flat (%.1f %% at %d m)" % [up * 100.0, s])
	check(climbed < 6.0, "Only the bridge is a hill (%.0f m)" % climbed)
	check(absf(route.total(Ardennes.WAY_GATE) - 7100.0) < 150.0 and absf(route.lap(Ardennes.WAY_FLAT) - 7000.0) < 50.0, "A round is about seven kilometres (%.0f and %.0f m)" % [route.total(Ardennes.WAY_GATE), route.lap(Ardennes.WAY_FLAT)])
	for way in route.ways:
		var before := Vector3.INF
		for s in range(0, int(route.total(way))):
			var here: Dictionary = route.locate(float(s), way)
			var b := route.at(here.road, here.s)
			if before != Vector3.INF and before.distance_to(b) > 1.15: check(false, "Gap in way %d at %d m (%.2f)" % [way, s, before.distance_to(b)])
			before = b
			for x in [-1.5, 0.0, 1.5]:
				var p := route.at(here.road, here.s, x)
				if route.land(Vector2(p.x, p.z)) > p.y - 0.1: check(false, "Land above way %d at %d m" % [way, s])
