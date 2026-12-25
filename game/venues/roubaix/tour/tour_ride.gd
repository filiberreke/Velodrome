extends Node3D
## Easter egg of free training on Roubaix. The gate stands open: whoever passes it in
## the upper half of the track (above riding line 6) rides out into the city, over the
## last cobbles of Paris-Roubaix, and back in for a finish of one and a half laps.
## Owned by piste_exercise_environment.gd; that scene keeps time, power and saving.
const Route := preload("res://venues/roubaix/tour/tour_route.gd")
const World := preload("res://venues/roubaix/tour/tour_world.gd")
const Convoy := preload("res://venues/roubaix/tour/tour_convoy.gd")
const TourHud := preload("res://venues/roubaix/tour/tour_hud.gd")
const TourSound := preload("res://venues/roubaix/tour/tour_sound.gd")
const Ghost := preload("res://venues/roubaix/tour/tour_ghost.gd")
const Air := preload("res://venues/roubaix/tour/tour_air.gd")
const Commentary := preload("res://venues/roubaix/tour/tour_commentary.gd")
const Session := preload("res://derny_session.gd")
const RIDING_LINE_6 := 4.18 ## game.LANES[5]; the middle of the concrete is at 4.9 m.
const EXIT_ABOVE := RIDING_LINE_6 + 0.3
const LANE_STEP := 0.6
const STEER_MPS := 1.5
const DECIDE_BEFORE_FORK := 34.0 ## The signs hang here.
const BIDON_REACH := 1.5
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
const FOG := {"track": 0.0004, "city": 0.0013, "fields": 0.0017, "arenberg": 0.0060}

var scene: Node ## piste_exercise_environment
var game: Node3D
var route: Route
var world: World
var convoy: Convoy
var hud: TourHud
var sound: TourSound
var ghost: Ghost
var air: Air
var commentary: Commentary
var open := false
var outside := false
var progress := 0.0
var speed := 0.0
var lateral := 0.0
var lane_target := 0
var hell := false
var decided := false
var bidons := 0
var fresh := false ## A bidon halves the bite of the next sector.
var in_sector := ""
var sector_from := 0.0 ## Exact start of the sector, as progress.
var sector_clock := 0.0
var sector_energy := 0.0
var sector_splits: Array = []
var sector_bidon := false
var tour_clock := 0.0
var tour_energy := 0.0
var rides := 0
var finale := {} ## Filled between coming back in and the finish.
var records := Records.new()
var gate_distance := 0.0
var world_venue: Node3D ## The arena these streets were built around.
var lean := 0.0
var rumble := 0.0
var rumble_left := 0.0
var stadium_full := false
var celebrating := 0.0 ## Seconds left with both arms in the air.
var _gate_line := 0.0 ## Unwrapped track distance of the exit used last.
var _saved_environment := {}
var replanted := false

static func available(venue_id: String, kind: String, omnium: String) -> bool:
	return venue_id == "roubaix" and kind == "free_ride" and omnium.is_empty()

## Called when the training starts, after the empty stadium has been arranged.
func start(owner_scene: Node) -> void:
	scene = owner_scene
	game = scene.game
	name = "RoubaixTour"
	if world == null: _create()
	open = true
	outside = false
	stadium_full = false
	finale = {}
	bidons = 0
	fresh = false
	rides = 0
	in_sector = ""
	show()
	_clear_forecourt()
	records.refresh()
	_show_name()
	convoy.reset()
	_focus()
	_set_air()
	hud.show()

func stop() -> void:
	if not open: return
	open = false
	outside = false
	finale = {}
	hide()
	hud.hide()
	sound.silence()
	air.clear()
	ghost.finish()
	ghost.hide()
	if is_instance_valid(game.arena): game.arena.show()
	var environment: Environment = game.stadium_environment
	environment.fog_enabled = false
	for key in _saved_environment: environment.set(key, _saved_environment[key])
	game.camera.near = 0.1
	game.arena.crowd.set_excitement(0.15)

func _create() -> void:
	world_venue = game.arena
	gate_distance = game.arena.road_distance
	var entry: Vector3 = game._at(gate_distance, game.TRACK_OUTER_EDGE)
	var outward: Vector3 = game.arena.track.outward(gate_distance)
	transform = Transform3D(Basis(Vector3.UP.cross(outward), Vector3.UP, outward), Vector3(entry.x, 0.0, entry.z))
	route = Route.new(entry.y, deg_to_rad(game.STRAIGHT_BANK_DEG))
	world = World.new()
	world.name = "RoubaixStreets"
	world.prepare(route, preload("res://crowd_kit.gd").new(), game.arena.density, game.arena.simple)
	world.plan()
	world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(world)
	# Straight away what can be seen through the gate; the rest while riding.
	world.work(12.0)
	convoy = Convoy.new()
	convoy.name = "RaceConvoy"
	add_child(convoy)
	convoy.build(route)
	hud = TourHud.new()
	scene.hud.add_child(hud)
	hud.setup(self)
	ghost = Ghost.new()
	add_child(ghost)
	ghost.build(route)
	air = Air.new()
	add_child(air)
	air.build(game, world)
	commentary = Commentary.new(self)
	sound = TourSound.new()
	add_child(sound)

# --- the rest of the stadium ----------------------------------------------------

## The closed gate, its ramp and the event village make way for the open road.
func _clear_forecourt() -> void:
	var arena: Node3D = game.arena
	scene._hide(arena.get_node("RoadAccess"))
	for part in arena.get_node("RoubaixNeighbourhood").get_children():
		if part is Node3D and part.name != "GrandstandStreet": scene._hide(part)
	# The blocky trees around the track give way to the ones of the streets.
	scene._hide(arena.get_node("TreeCanopies"))
	var places: Array[Vector3] = []
	for part in arena.get_children():
		# Repeated names are replaced by Godot; a trunk is known by its size.
		if part is MeshInstance3D and part.mesh is BoxMesh and is_equal_approx(part.mesh.size.x, 0.33) and is_equal_approx(part.mesh.size.z, 0.35):
			var p: Vector3 = global_transform.affine_inverse() * part.global_position
			places.append(Vector3(p.x, -0.05, p.z))
			scene._hide(part)
	if not replanted: world.replant(places)
	replanted = true

## Word got around: when you come back the stands are full.
func _fill_stadium(on: bool) -> void:
	for item in scene.saved:
		if not is_instance_valid(item.node): continue
		var node: Node3D = item.node
		if node.is_in_group("stadium_people") or String(node.name) in ["RoubaixInfield", "BroadcastDeck", "EuroMaxCyclingCommentaryBox"]:
			if node.get_parent().name == "RoubaixNeighbourhood": continue
			node.visible = on and item.visible
	game.arena.crowd.set_excitement(0.85 if on else 0.15)

## On the track only what shows above the stands is drawn, out on the road all of it.
func _focus() -> void:
	for node in world.get_children():
		if not node is Node3D: continue
		if not node.has_meta("near"):
			var middle: Vector3 = node.position
			if node is MeshInstance3D and node.position == Vector3.ZERO: middle = node.get_aabb().get_center()
			node.set_meta("near", middle.length() < 135.0 or (node is GeometryInstance3D and node.visibility_range_end == 0.0))
		if node == world.own_banner: continue
		node.visible = outside or bool(node.get_meta("near"))

func _set_air(dt := INF) -> void:
	var environment: Environment = game.stadium_environment
	if _saved_environment.is_empty():
		for key in ["ambient_light_energy", "fog_enabled", "fog_density", "fog_light_color", "fog_sky_affect"]: _saved_environment[key] = environment.get(key)
	environment.fog_enabled = true
	environment.fog_sky_affect = 0.0
	var key := "track"
	if outside:
		var here := route.locate(progress, hell)
		key = "city"
		if here.road == Route.HELL: key = "arenberg" if here.s > route.arenberg.x - 30.0 and here.s < route.arenberg.y - 20.0 else "fields"
	var blend := 1.0 if dt == INF else 1.0 - exp(-dt * 0.8)
	environment.fog_density = lerpf(environment.fog_density, FOG[key] + 0.0016 * (air.amount if air != null else 0.0), blend)
	environment.fog_light_color = environment.fog_light_color.lerp((Color("8f9b92") if key == "arenberg" else Color("cfdde0")).lerp(Color("9aa5a9"), air.amount if air != null else 0.0), blend)
	environment.ambient_light_energy = lerpf(environment.ambient_light_energy, 0.24 if key == "arenberg" else 0.32, blend)

# --- on the track ----------------------------------------------------------------

func _next_line(distance: float) -> float:
	var line: float = gate_distance + Route.EXIT_X
	return line + ceilf((distance - line) / game.LAP - 0.000001) * game.LAP

func metres_to_gate() -> float: return _next_line(scene.distance) - scene.distance

## After every step on the track. True when the rider has just turned off.
func watch_track(before: float, dt: float) -> bool:
	if not open: return false
	var line := _next_line(before)
	if before < line and scene.distance >= line and scene.player_lane_offset > EXIT_ABOVE:
		_ride_out(line)
		return true
	if not finale.is_empty(): _advance_finale(before, dt)
	celebrating = maxf(0.0, celebrating - dt)
	return false

func _ride_out(line: float) -> void:
	while not world.work(1000.0): pass
	_gate_line = line
	outside = true
	hell = false
	decided = false
	progress = scene.distance - line
	speed = scene.player_speed
	lateral = clampf(scene.player_lane_offset - Route.EXIT_LANE, -1.6, 1.6)
	lane_target = roundi(lateral / LANE_STEP)
	lean = 0.0
	tour_clock = 0.0
	tour_energy = 0.0
	in_sector = ""
	if finale.is_empty(): convoy.reset()
	else:
		# Riders who are still with you come along for another round.
		convoy.reset(true)
		for i in convoy.rivals.size():
			var rival := convoy.rivals[i]
			rival.progress = progress + clampf(rival.progress - progress_on_track(), -30.0, 40.0)
			rival.wait_at = -INF
			rival.away = false
			rival.node.show()
	finale = {}
	celebrating = 0.0
	for post in world.helpers:
		post.given = false
		post.bottle.show()
	world.figures["coach"]._write("", "")
	scene.session.detour = true
	game.camera.near = 0.22
	_fill_stadium(false)
	_focus()
	for bike in scene.pacer_bikes: bike.hide()
	air.choose(int(records.data.get("rides", 0)) == 0)
	hud.message(tr("TOUR_OUT_WET") if air.wet else tr("TOUR_OUT"), 4.0)
	commentary.start()
	sound.horn()

func steer(direction: int) -> void:
	lane_target = clampi(lane_target + direction, -6, 6)

func shelter() -> float: return convoy.shelter(progress if outside else progress_on_track(), lateral if outside else scene.player_lane_offset - Route.JOIN_LANE)

## One step on the road; same forces as on the track, plus the cobbles.
func step(dt: float, power: float) -> void:
	var before := progress
	var here := route.locate(progress, hell)
	var previous := route.at(here.road, here.s, lateral)
	var room := maxf(0.4, route.half_width(here.road, here.s) - 0.45)
	# Come together before the narrow gate, on the line back onto the track.
	var left := route.total(hell) - progress
	var low := -room
	var high := room
	if left < 60.0:
		low = maxf(low, -1.2)
		high = minf(high, 0.6)
	lateral = move_toward(lateral, clampf(lane_target * LANE_STEP, low, high), STEER_MPS * dt)
	var shield := shelter()
	scene.reduction = shield
	speed = Session.next_speed(speed, power, shield, dt)
	var ahead := route.at(here.road, here.s + maxf(speed * dt, 0.15), lateral)
	speed = game._banked_speed(speed, ahead.y - previous.y, 0.0, 0.0, dt, power)
	var bite := route.crr(here.road, here.s) * route.line_factor(here.road, here.s, lateral) * (0.5 if fresh else 1.0) * (1.0 + 0.2 * air.amount)
	if speed > 1.0: speed = maxf(1.0, speed - game.GRAVITY * bite * dt)
	progress += speed * dt
	tour_clock += dt
	tour_energy += maxf(0.0, power) * dt
	var there := route.locate(progress, hell)
	var current := route.at(there.road, there.s, lateral)
	var slope: float = scene.grade_filter.step(game.TrainerControl.route_grade(previous, current), dt)
	# On the trainer: a little steeper, with a slow tremble of the setts underneath.
	rumble_left -= dt
	if rumble_left <= 0.0:
		rumble_left = randf_range(0.35, 0.6)
		rumble = randf_range(-0.30, 0.30)
	scene.road_grade = slope + 100.0 * bite * (1.0 + rumble)
	scene.player_speed = speed
	scene.total_distance += progress - before
	_decide()
	_sectors(before, dt, power)
	_offer_bidons(before)
	convoy.advance(dt, self)
	if progress >= route.total(hell): _ride_in(dt)

func _decide() -> void:
	if decided: return
	var to_fork := route.fork_s - progress
	if to_fork < 190.0 and to_fork > DECIDE_BEFORE_FORK: hud.hint(tr("TOUR_FORK_RIGHT") if lateral > 0.3 else tr("TOUR_FORK_LEFT"))
	if to_fork <= DECIDE_BEFORE_FORK:
		decided = true
		hell = lateral > 0.3
		hud.message(tr("TOUR_CHOSE_HELL") if hell else tr("TOUR_CHOSE_CITY"), 4.0)
		hud.redraw_map()

## Where each timed sector lies on the way that was chosen: [key, start, end].
func sectors() -> Array:
	var shift := route.total(hell) - route.total(false)
	var list := [["crupelandt", route.strip.x + shift, route.strip.y + shift]]
	if hell or not decided:
		list.push_front(["arenberg", route.fork_s + route.arenberg.x, route.fork_s + route.arenberg.y])
		list.push_front(["arbre", route.fork_s + route.arbre.x, route.fork_s + route.arbre.y])
	return list

## The keyboard and the virtual trainer have a ranking of their own.
func ranking() -> String: return "pc" if scene.demo or game.trainer_virtual else "trainer"

## Both ends are timed at the line itself, not at the first step past it.
func _sectors(before: float, dt: float, power: float) -> void:
	var moved := maxf(progress - before, 0.000001)
	if not in_sector.is_empty():
		var length := sector_length(in_sector)
		var share := clampf((sector_from + length - before) / moved, 0.0, 1.0)
		sector_clock += dt * share
		sector_energy += maxf(0.0, power) * dt * share
		while sector_splits.size() * Records.SPLIT_M <= minf(progress - sector_from, length) + 0.0001:
			var at := sector_from + sector_splits.size() * Records.SPLIT_M
			sector_splits.append(snappedf(maxf(0.0, sector_clock - dt * share * clampf((minf(progress, sector_from + length) - at) / moved, 0.0, 1.0)), 0.001))
		if progress >= sector_from + length: _sector_done(length)
		elif in_sector == "crupelandt" and progress - sector_from > 60.0: world.crowd.set_excitement(1.0)
		return
	for item in sectors():
		if before < item[1] and progress >= item[1]:
			in_sector = item[0]
			sector_from = item[1]
			sector_clock = dt * clampf((progress - sector_from) / moved, 0.0, 1.0)
			sector_energy = maxf(0.0, power) * sector_clock
			sector_splits = [0.0]
			sector_bidon = fresh
			hud.sector(in_sector)
			ghost.begin(records.data.get("splits", {}).get(ranking(), {}).get(in_sector, []), records.best(ranking(), in_sector), sector_from, sector_length(in_sector))

func sector_length(key: String) -> float:
	var span: Vector2 = {"crupelandt": route.strip, "arbre": route.arbre, "arenberg": route.arenberg}[key]
	return span.y - span.x

## Seconds behind (+) or ahead (-) of your own fastest ride at this very spot.
func sector_gap() -> float:
	if in_sector.is_empty(): return NAN
	var reference := records.split(ranking(), in_sector, progress - sector_from)
	return sector_clock - reference if reference >= 0.0 else NAN

func _sector_done(length: float) -> void:
	var key := in_sector
	in_sector = ""
	fresh = false
	var seconds := snappedf(sector_clock, 0.001)
	var before := records.best(ranking(), key)
	var place := records.add(ranking(), key, {"seconds": seconds, "watts": roundf(sector_energy / maxf(0.001, sector_clock)), "kmh": snappedf(length / maxf(0.001, sector_clock) * 3.6, 0.01),
		"unix": int(Time.get_unix_time_from_system()), "bidon": sector_bidon, "wet": air.amount > 0.5}, sector_splits.duplicate())
	records.save()
	ghost.finish()
	commentary.sector(key, seconds, place)
	# Goes along to the training history and to Strava.
	if not scene.activity.has("tour_sectors"): scene.activity["tour_sectors"] = []
	scene.activity.tour_sectors.append({"key": key, "seconds": seconds, "watts": roundf(sector_energy / maxf(0.001, sector_clock)), "place": place})
	hud.sector_time(key, seconds, before, place)
	world.crowd.set_excitement(0.5)

func _offer_bidons(before: float) -> void:
	var here := route.locate(progress, hell)
	for post in world.helpers:
		if post.given or post.road != here.road or absf(here.s - post.s) > 1.4: continue
		var hand: float = post.side * (route.half_width(post.road, post.s) - 0.15)
		if absf(lateral - hand) > BIDON_REACH: continue
		post.given = true
		post.bottle.hide()
		bidons += 1
		fresh = true
		hud.message(tr("TOUR_BIDON"), 3.5)
		commentary.say("BIDON")

# --- back in ------------------------------------------------------------------------

func progress_on_track() -> float: return scene.distance

func _ride_in(_dt: float) -> void:
	var over := progress - route.total(hell)
	outside = false
	rides += 1
	scene.distance = _gate_line + Route.JOIN_X - Route.EXIT_X + over
	scene.player_lane_offset = clampf(Route.JOIN_LANE + lateral, game.LANES[0], RIDING_LINE_6)
	var nearest := 0
	for i in game.LANES.size():
		if absf(game.LANES[i] - scene.player_lane_offset) < absf(game.LANES[nearest] - scene.player_lane_offset): nearest = i
	scene.player_lane_target = nearest
	scene.player_speed = speed
	records.data["rides"] = int(records.data.get("rides", 0)) + 1
	records.add(ranking(), "hell" if hell else "city", {"seconds": snappedf(tour_clock, 0.001), "watts": roundf(tour_energy / maxf(0.001, tour_clock)), "unix": int(Time.get_unix_time_from_system())})
	records.save()
	# The finish is the white line: 267 m from the gate, then one full lap.
	var first: float = ceilf(scene.distance / game.LAP) * game.LAP
	finale = {"bell": first, "finish": first + game.LAP, "rung": false, "time": tour_clock, "sprint": false, "power": tour_energy / maxf(1.0, tour_clock)}
	for i in convoy.rivals.size():
		var rival := convoy.rivals[i]
		rival.progress = scene.distance + (rival.progress - route.total(hell) - over)
		rival.away = false
	for bike in scene.pacer_bikes: bike.show()
	game.camera.near = 0.1
	_fill_stadium(true)
	stadium_full = true
	_focus()
	_set_air()
	hud.message(tr("TOUR_BACK"), 4.5)

func _advance_finale(_before: float, dt: float) -> void:
	var here: float = scene.distance
	var length: float = finale.finish - here
	finale.time += dt
	convoy.pace = lerpf(convoy.pace, scene.player_speed, 1.0 - exp(-dt / 2.0))
	if length < 230.0: finale.sprint = true
	for i in convoy.rivals.size():
		var rival := convoy.rivals[i]
		var metric: float = game._path_metric(rival.progress, clampf(Route.JOIN_LANE + rival.lateral, 1.18, 6.5))
		if rival.progress > finale.finish: # Rolls out after the line.
			rival.speed = move_toward(rival.speed, 7.0, 1.2 * dt)
			rival.progress += rival.speed * dt / metric
			continue
		if finale.sprint:
			var strength: float = Convoy.RIVALS[i].sprint
			var gap := here - rival.progress
			var shield := 0.35 if gap > 1.5 and gap < 9.0 else 0.0
			rival.speed = Session.next_speed(rival.speed, maxf(150.0, finale.power) * strength, shield, dt)
			rival.aim = [-0.4, 0.8, 1.7][i]
		else:
			rival.gap = [4.6, 8.0, -3.8][convoy.order.find(i)]
			rival.aim = [-0.6, -0.9, 0.1][convoy.order.find(i)]
			var wish := maxf(convoy.pace, 5.5) + clampf((here + rival.gap - rival.progress) * 0.35, -3.0, 3.0)
			rival.speed = move_toward(rival.speed, wish, 1.8 * dt)
		rival.progress += rival.speed * dt / metric
		rival.lateral = move_toward(rival.lateral, rival.aim, 0.7 * dt)
	if not finale.rung and here >= finale.bell:
		finale.rung = true
		sound.bell()
		hud.message(tr("TOUR_LAST_LAP"), 3.0)
	if here >= finale.finish: _finish()

func standings() -> Array:
	var rows := [{"name": String(game.player_display_name), "progress": float(scene.distance), "player": true}]
	for i in convoy.rivals.size(): rows.append({"name": Convoy.RIVALS[i].name, "progress": convoy.rivals[i].progress, "player": false})
	rows.sort_custom(func(a, b): return a.progress > b.progress)
	return rows

func _finish() -> void:
	var rank := 1
	var rows := standings()
	var winner: String = rows[0].name
	for row in rows:
		if row.player: break
		rank += 1
	var seconds: float = finale.time
	finale = {}
	if rank == 1:
		records.win(str(Time.get_date_dict_from_system().year))
		_show_name()
		celebrating = 5.0
	records.save()
	hud.result(rank, seconds, hell)
	commentary.finish(rank, winner)
	sound.cheer()

## Winners get a banner on the way in, next to the great names.
func _show_name() -> void:
	var years := records.victories()
	if world.own_banner != null and not years.is_empty(): world.show_own_banner(String(game.player_display_name), years)

# --- picture ------------------------------------------------------------------------

func present(dt: float) -> void:
	if not open: return
	var finished: bool = world.done >= world.tasks.size()
	if not finished and world.work(3.0):
		_show_name()
		_focus()
	elif not finished: _focus_new()
	_set_air(dt)
	# The stadium itself is out of sight in the city.
	game.arena.visible = not outside or progress < 190.0 or route.total(hell) - progress < 430.0
	convoy.present(dt, self)
	ghost.follow(dt, self)
	air.follow(dt, self)
	commentary.follow(dt)
	if outside: _present_rider(dt)
	else: _present_track(dt)
	hud.refresh(dt)
	sound.follow(self, dt)

func _focus_new() -> void:
	for i in range(maxi(0, world.get_child_count() - 60), world.get_child_count()):
		var node := world.get_child(i)
		if node is Node3D and not node.has_meta("near"):
			var middle: Vector3 = node.position
			if node is MeshInstance3D and node.position == Vector3.ZERO: middle = node.get_aabb().get_center()
			node.set_meta("near", middle.length() < 135.0 or (node is GeometryInstance3D and node.visibility_range_end == 0.0))
			node.visible = outside or bool(node.get_meta("near"))

func _present_rider(dt: float) -> void:
	var here := route.locate(progress, hell)
	var p := route.at(here.road, here.s, lateral)
	var forward := (route.at(here.road, here.s + 0.9, lateral) - route.at(here.road, here.s - 0.9, lateral)).normalized()
	var rough := route.crr(here.road, here.s) / 0.006 * clampf(speed / 9.0, 0.0, 1.0)
	var shake := (0.006 * sin(progress * 8.1) + 0.004 * sin(progress * 14.7)) * minf(rough, 2.4)
	lean = lerpf(lean, clampf(atan(speed * speed * route.curvature(here.road, here.s) / 9.81), -0.62, 0.62), 1.0 - exp(-6.0 * dt))
	if progress < 14.0: lean = lerpf(-route.bank, lean, smoothstep(2.0, 14.0, progress))
	var left := route.total(hell) - progress
	if left < 18.0: lean = lerpf(-route.bank, lean, smoothstep(0.0, 18.0, left))
	var bike: Node3D = game.bikes[0]
	var heading := global_basis * forward
	bike.position = to_global(p + Vector3.UP * (0.02 + shake + 0.08 * (1.0 - smoothstep(6.0, 24.0, minf(progress, left)))))
	bike.rotation = Vector3(-asin(clampf(forward.y, -0.4, 0.4)), atan2(heading.x, heading.z), lean + 0.006 * rough * sin(progress * 5.3))
	var visual := bike.get_child(0)
	visual.call("set_victory", false)
	visual.call("pedal", dt, 85.0 if scene.demo else maxf(0.0, game.cadence), scene.demo_power if scene.demo else game.setup_panel.ftp_page.measured)
	game.visual_rolls[0] = bike.rotation.z
	_follow_camera(dt, here, bike, rough)
	bike.visible = game.look_back_held or game.camera_mode != 2

func _spot(offset: float, across: float) -> Vector3:
	var at := clampf(progress + offset, 0.0, route.total(hell) - 0.01)
	var here := route.locate(at, hell)
	var p := route.at(here.road, here.s, across)
	# Before the first and after the last metre: straight on.
	p += route.direction(here.road, here.s) * (progress + offset - at)
	return to_global(p)

## The four views of the track, lower and closer: a street has trees and banners.
func _follow_camera(dt: float, here: Dictionary, bike: Node3D, rough: float) -> void:
	var camera: Camera3D = game.camera
	var wanted: Vector3
	var target: Vector3
	var fov := 72.0
	var along := global_basis * route.direction(here.road, here.s)
	var jitter := Vector3.UP * 0.004 * rough * sin(progress * 11.0)
	if game.look_back_held:
		wanted = _spot(3.2, lateral) + Vector3.UP * 2.3
		target = _spot(-13.0, lateral * 0.6) + Vector3.UP * 1.1
		fov = 77.0
	elif game.camera_mode == 2:
		var up := bike.global_basis.y.normalized()
		wanted = bike.position + up * 1.60 + along * 0.35 + jitter * 1.6
		target = wanted + (global_basis * route.direction(here.road, here.s + 6.0)) * 18.0 - up * 0.13
		fov = 78.0
	elif game.camera_mode == 3:
		wanted = _spot(-0.4, lateral - 4.6) + Vector3.UP * 1.9
		target = bike.position + Vector3.UP * 1.05 + along * 0.5
		fov = 66.0
	else:
		var close: bool = game.camera_mode == 0
		wanted = _spot(-4.4 if close else -7.6, lateral * 0.75) + Vector3.UP * (2.2 if close else 3.1) + jitter
		target = _spot(6.5 if close else 8.5, lateral * 0.85) + Vector3.UP * 1.15
		fov = 69.0 if close else 71.0
	var rate := 11.0 if game.look_back_held else (22.0 if game.camera_mode == 2 else 6.5)
	camera.global_position = camera.global_position.lerp(wanted, clampf(dt * rate, 0.0, 1.0)) if dt > 0.0 else wanted
	camera.fov = lerpf(camera.fov, fov, clampf(dt * 3.0, 0.0, 1.0))
	camera.look_at(target)
	var share := 0.08 if game.look_back_held else (0.75 if game.camera_mode == 2 else (0.0 if game.camera_mode == 3 else 0.2))
	game.camera_roll = lerp_angle(game.camera_roll, -game.visual_rolls[0] * share, clampf(dt * 8.0, 0.0, 1.0))
	camera.rotate_object_local(Vector3.BACK, game.camera_roll)

## Rivals on the concrete, during the last lap and a half and while rolling out.
func _present_track(dt: float) -> void:
	for mover in [convoy.car, convoy.lead, convoy.second]:
		if rides > 0 and mover.node.visible: mover.progress += mover.speed * dt
	for i in convoy.rivals.size():
		var rival := convoy.rivals[i]
		if rides == 0: # Still waiting outside for the first exit.
			continue
		if rival.away: continue
		if finale.is_empty():
			var metric: float = game._path_metric(rival.progress, 2.4)
			rival.speed = move_toward(rival.speed, 8.0, 1.0 * dt)
			rival.progress += rival.speed * dt / metric
			rival.lateral = move_toward(rival.lateral, -1.8 + i * 0.9, 0.6 * dt)
			if rival.progress > _next_line(_gate_line + 1.0) + game.LAP: # One lap later they turn off as well.
				rival.away = true
				rival.node.hide()
		var back := rival.progress - (_gate_line + Route.JOIN_X - Route.EXIT_X)
		if back < 0.0: # Coming through the gate behind you.
			var length := route.total(hell)
			convoy._place(rival, Route.CITY, clampf(route.roads[Route.CITY].length + back, 0.0, length), dt, 1.0)
		else:
			var lane := clampf(Route.JOIN_LANE + rival.lateral, 1.18, 6.58)
			var p: Vector3 = game._at(rival.progress, lane)
			var d: Vector3 = game._direction(rival.progress, lane)
			rival.node.global_position = p + Vector3.UP * 0.1
			rival.node.global_rotation = Vector3(0, atan2(d.x, d.z), -game._bank_angle(game._track_s(rival.progress)))
		rival.node.get_child(0).pedal(dt, clampf(rival.speed * 8.2, 0.0, 122.0), 620.0 if finale.get("sprint", false) else 200.0)
