extends Node3D
## Easter egg of free training. On Roubaix the gate stands open: whoever passes it in
## the upper half of the track (above riding line 6) rides out into the city, over the
## last cobbles of Paris-Roubaix, and back in for a finish of one and a half laps.
## Straight on at the signpost leads over the hills of Flanders to the track of Ghent, or past it, through
## the old city, for all the hills again or on to the Ardennes. On that track a hidden tunnel leads out again: hold T (or the look-back button) for 5 seconds.
## Underground you choose: back to Roubaix, or to the Ardennes and the Vélodrome of Villers
## Pratte. That one has a secret of its own: the stairs to the cellar, same button. From there a
## metro leads to Berlin, where the road goes past the Velodrom, and into it; and out again.
## Owned by piste_exercise_environment.gd; that scene keeps time, power and saving.
const Path := preload("res://venues/roubaix/tour/tour_path.gd")
const Route := preload("res://venues/roubaix/tour/tour_route.gd")
const Flanders := preload("res://venues/flanders/flanders_route.gd")
const FlandersWorld := preload("res://venues/flanders/flanders_world.gd")
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const ArdennesWorld := preload("res://venues/ardennes/ardennes_world.gd")
const BerlinCity := preload("res://venues/berlin_city/berlin_city_route.gd")
const BerlinCityWorld := preload("res://venues/berlin_city/berlin_city_world.gd")
const Tunnel := preload("res://venues/gent/gent_tunnel.gd")
const Cellar := preload("res://venues/velodrome/velodrome_tunnel.gd")
const CarPark := preload("res://venues/berlin/berlin_tunnel.gd")
const World := preload("res://venues/roubaix/tour/tour_world.gd")
const Convoy := preload("res://venues/roubaix/tour/tour_convoy.gd")
const Wardrobe := preload("res://venues/roubaix/tour/tour_wardrobe.gd")
const TourHud := preload("res://venues/roubaix/tour/tour_hud.gd")
const TourSound := preload("res://venues/roubaix/tour/tour_sound.gd")
const Ghost := preload("res://venues/roubaix/tour/tour_ghost.gd")
const Air := preload("res://venues/roubaix/tour/tour_air.gd")
const Commentary := preload("res://venues/roubaix/tour/tour_commentary.gd")
const Passage := preload("res://venues/roubaix/tour/tour_passage.gd")
const Session := preload("res://derny_session.gd")
const RIDING_LINE_6 := 4.18 ## game.LANES[5]; the middle of the concrete is at 4.9 m.
const EXIT_ABOVE := RIDING_LINE_6 + 0.3
const LANE_STEP := 0.6
const STEER_MPS := 1.5
const DECIDE_BEFORE_FORK := 34.0 ## The signs hang here.
const BIDON_REACH := 1.5
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
const FOG := {"track": 0.0004, "city": 0.0013, "fields": 0.0017, "arenberg": 0.0060, "tunnel": 0.0013, "hills": 0.0011, "spruce": 0.0024, "fens": 0.0017, "berlin": 0.0012}
const UNDRESS_S := 9.5 ## The result has been read: back to everyday clothes.
const SHOW_AFTER_S := 3.0 ## Only then something shows that this button does anything.
const HOLD_S := 5.0 ## How long the secret button has to be held in Ghent.

var scene: Node ## piste_exercise_environment
var game: Node3D
var route: Path ## Of the place you are in: streets, hills or tunnel.
var world: Node3D
var place := "roubaix" ## "roubaix", "flanders", "gent", "ardennes", "velodrome", "berlin_city" (its streets) or "berlin" (the stadium)
var way := 0 ## Which way through that place; see the WAY_ constants of its route.
var forks_passed := 0
var city: Route
var streets: World
var hills: FlandersWorld
var wallonia: ArdennesWorld
var capital: BerlinCityWorld ## Berlin, an evening round from Villers Pratte.
var snow_there := false ## It was snowing in the Ardennes when you left for Berlin.
var weather_waits := false ## You came from there; whoever comes out of the Velodrom has yet to see it.
var tunnel: Tunnel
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
var hell: bool:
	get: return place == "roubaix" and way == Route.WAY_HELL
	set(value): way = Route.WAY_HELL if value else Route.WAY_CITY
var decided: bool: ## No choice left ahead.
	get: return next_fork().is_empty()
	set(value): forks_passed = 99 if value else 0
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
var laps := 0 ## Complete rounds of the flat road beside the Amblève, without the stadium in between.
var lap_from := Vector2.ZERO ## Clock and energy at the start of this round.
var extra_laps := false ## Rounds on the way: then the clock of the whole ride says nothing.
var street_from := Vector2.ZERO ## The same, at the first metre outside Ghent.
var origin := "" ## You rode past the track of Ghent: this is the stadium where you left. Empty = you were on that track.
var nonstop: bool:
	get: return not origin.is_empty()
var to_city := false ## In the tunnel from the Ardennes: not to the track, but to the old city.
var ronde_from := Vector2(-1, 0) ## Clock and energy at the line in Ghent, where a round of all the Flemish hills begins.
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
var dressed := false ## In the woollen shirt of the road, until the race is over.
var _hall: Array = [] ## What of the track is hidden while you are far away.
var undress_in := INF
var wardrobe: Wardrobe
var _gate_line := 0.0 ## Unwrapped track distance of the exit used last.
var _saved_environment := {}
var replanted := false
var join_distance := 0.0 ## Unwrapped track distance where the road meets the track.
var join_lane := Route.JOIN_LANE
var travelling := "" ## Venue to build as soon as the curtain has fallen.
var passage := Passage.new() ## Waits in the dark until the next landscape can be shown.
var changed_venue := false
var wants_in := false ## Steered below the lowest line, towards the tunnel in Ghent.
var held := 0.0
var force_hold := false ## For tests: as if the button is held.
var climb := 0.0 ## Slope under the wheels, in percent.
var climbed := 0.0
var altitude_shift := 0.0 ## Keeps the recorded height running on between places.
var look_side := 0 ## -1 left, 1 right.
var look_yaw := 0.0
var look_told := false
var look_pitch := 0.0
var came_from := "" ## Landscape that brought you to this stadium.
var came_by := 0 ## ... and the way through it.
var heard: Array[String] = [] ## What happens around you in the Ardennes; for the sound and the commentary.
var outdoor: Environment ## Sky of the ride through Flanders and the Ardennes.
var sunlight: DirectionalLight3D
var lamp: OmniLight3D

static func available(venue_id: String, kind: String, omnium: String) -> bool:
	return venue_id in ["roubaix", "gent", "velodrome", "berlin"] and kind == "free_ride" and omnium.is_empty()

## On a track with a tunnel, or in that tunnel.
func indoors() -> bool: return place in ["gent", "velodrome", "berlin"]

## Roads with a landscape of their own, and that landscape.
func open_land() -> bool: return place in ["flanders", "ardennes", "berlin_city"]

func landscape() -> FlandersWorld: return wallonia if place == "ardennes" else hills

## Called when the training starts, after the empty stadium has been arranged.
func start(owner_scene: Node) -> void:
	scene = owner_scene
	game = scene.game
	name = "RoubaixTour"
	if hud == null: _create()
	open = true
	outside = false
	passage.hud = hud
	passage.viewport = game.get_viewport()
	passage.clear()
	passage.known[game.venue.id] = true
	stadium_full = false
	finale = {}
	bidons = 0
	fresh = false
	rides = 0
	in_sector = ""
	travelling = ""
	changed_venue = false
	altitude_shift = 0.0
	climbed = 0.0
	_laps_seen = 0
	_lap_from = 0.0
	hud.curtain("", 0.0, true)
	show()
	records.refresh()
	dressed = false
	undress_in = INF
	wardrobe.prepare(game.bikes[0].get_child(0))
	_settle()
	convoy.alone = bool(records.data.get("alone", false))
	convoy.reset()
	convoy.duel.reset()
	_set_air()
	hud.show()

## Everything that belongs to the stadium you are in now.
func _settle() -> void:
	wants_in = false
	held = 0.0
	forks_passed = 0
	if game.venue.id != "roubaix":
		if tunnel == null or world_venue != game.arena: _build_tunnel()
		_visit(game.venue.id, Tunnel.WAY_OUT)
	else:
		if streets == null or world_venue != game.arena: _build_streets()
		_visit("roubaix", Route.WAY_CITY)
		_clear_forecourt()
		_show_name()
	_focus()

func stop() -> void:
	if not open: return
	open = false
	outside = false
	passage.clear()
	finale = {}
	hide()
	hud.hide()
	sound.silence()
	air.clear()
	ghost.finish()
	ghost.hide()
	dressed = false
	wardrobe.undress()
	hud.curtain("", 0.0, true)
	if tunnel != null and tunnel.open: tunnel.close(scene)
	if is_instance_valid(game.arena): game.arena.show()
	_show_hall(true)
	_restore_environment()
	game.camera.environment = null
	game.stadium_sun.show()
	game.camera.near = 0.1
	game.arena.crowd.set_excitement(0.15)

func _restore_environment() -> void:
	if _saved_environment.is_empty(): return
	var environment: Environment = game.stadium_environment
	environment.fog_enabled = false
	for key in _saved_environment: environment.set(key, _saved_environment[key])
	_saved_environment = {}

func _create() -> void:
	convoy = Convoy.new()
	convoy.name = "RaceConvoy"
	add_child(convoy)
	convoy.build()
	wardrobe = Wardrobe.new()
	add_child(wardrobe)
	wardrobe.build()
	hud = TourHud.new()
	scene.hud.add_child(hud)
	hud.setup(self)
	ghost = Ghost.new()
	add_child(ghost)
	ghost.build()
	air = Air.new()
	add_child(air)
	air.build(game)
	ResourceLoader.load_threaded_request(preload("res://crowd_kit.gd").WEATHER_GLB) # Ready before the first drop.
	commentary = Commentary.new(self)
	sound = TourSound.new()
	add_child(sound)
	lamp = OmniLight3D.new()
	lamp.name = "TunnelLight"
	lamp.light_color = Color("ffe2b0")
	lamp.omni_range = 15.0
	lamp.light_specular = 0.2
	lamp.hide()
	add_child(lamp)

## The streets around the stadium that stands here now.
func _build_streets() -> void:
	if streets != null: streets.queue_free()
	world_venue = game.arena
	replanted = false
	gate_distance = game.arena.road_distance
	var entry: Vector3 = game._at(gate_distance, game.TRACK_OUTER_EDGE)
	var outward: Vector3 = game.arena.track.outward(gate_distance)
	transform = Transform3D(Basis(Vector3.UP.cross(outward), Vector3.UP, outward), Vector3(entry.x, 0.0, entry.z))
	city = Route.new(entry.y, deg_to_rad(game.STRAIGHT_BANK_DEG))
	streets = World.new()
	streets.name = "RoubaixStreets"
	streets.prepare(city, preload("res://crowd_kit.gd").new(), _crowding(), _simple())
	streets.plan()
	streets.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(streets)
	# Straight away what can be seen through the gate; the rest while riding.
	streets.work(12.0)

func _build_tunnel() -> void:
	if tunnel != null: tunnel.queue_free()
	world_venue = game.arena
	transform = Transform3D.IDENTITY
	tunnel = {"velodrome": Cellar, "berlin": CarPark}.get(game.venue.id, Tunnel).new()
	tunnel.name = {"velodrome": "VelodromeTunnel", "berlin": "BerlinTunnel"}.get(game.venue.id, "GentTunnel")
	add_child(tunnel)
	tunnel.build(game)

## The hills between the two tracks. `to_way` = the road that is needed first.
func _build_hills(to_way: int) -> void:
	if hills == null:
		hills = FlandersWorld.new()
		hills.name = "FlandersHills"
		hills.prepare(Flanders.new(), preload("res://crowd_kit.gd").new(), _crowding(), _simple())
		hills.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		hills.hide()
		add_child(hills)
		_open_sky()
	hills.plan(to_way)

func _build_ardennes(to_way: int) -> void:
	if wallonia == null:
		wallonia = ArdennesWorld.new()
		wallonia.name = "ArdennesHills"
		wallonia.prepare(Ardennes.new(), preload("res://crowd_kit.gd").new(), _crowding(), _simple())
		wallonia.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		wallonia.hide()
		add_child(wallonia)
		_open_sky()
	wallonia.plan(to_way)

func _build_berlin(to_way: int) -> void:
	if capital == null:
		capital = BerlinCityWorld.new()
		capital.name = "BerlinCity"
		capital.prepare(BerlinCity.new(), preload("res://crowd_kit.gd").new(), _crowding(), _simple())
		capital.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		capital.hide()
		add_child(capital)
		capital.open_sky()
		add_child(capital.moon)
	capital.plan(to_way)

## Not every arena uses the same names for these two settings.
func _crowding() -> float:
	return float(game.arena.crowd_density if "crowd_density" in game.arena else game.arena.density)

func _simple() -> bool:
	return bool(game.arena.simple_infield if "simple_infield" in game.arena else game.arena.simple)

## One sky and one sun for both landscapes.
func _open_sky() -> void:
	if outdoor == null:
		outdoor = Environment.new()
		outdoor.background_mode = Environment.BG_SKY
		outdoor.sky = Sky.new()
		outdoor.sky.sky_material = ProceduralSkyMaterial.new()
		outdoor.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		outdoor.ambient_light_color = Color("f5eddf")
		outdoor.ambient_light_energy = 0.32
		outdoor.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		sunlight = DirectionalLight3D.new()
		sunlight.name = "FlandersSun"
		sunlight.rotation_degrees = Vector3(-42, -118, 0)
		sunlight.light_color = Color("fff1da")
		sunlight.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY # Behind clouds it would be a dark spot in the sky.
		sunlight.shadow_enabled = true
		sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sunlight.directional_shadow_max_distance = 45.0
		sunlight.hide()
		add_child(sunlight)

## Moves the story to a place: its roads, its scenery and its sky.
func _visit(where: String, to_way: int) -> void:
	place = where
	way = to_way
	forks_passed = 0
	match where:
		"roubaix":
			route = city
			world = streets
		"flanders":
			route = hills.route
			world = hills
		"ardennes":
			route = wallonia.route
			world = wallonia
		"berlin_city":
			route = capital.route
			world = capital
		"gent", "velodrome", "berlin":
			route = tunnel.route
			world = tunnel
	convoy.route = route
	ghost.route = route
	_dress_public()
	if is_instance_valid(world):
		for item in world.sights: item.seen = false
	for item in [streets, hills, wallonia, capital, tunnel]:
		if item != null and is_instance_valid(item) and not item.is_queued_for_deletion(): item.visible = item == world
	var outside_sky := open_land()
	var evening := where == "berlin_city"
	if sunlight != null: sunlight.visible = outside_sky and not evening
	if capital != null: capital.moon.visible = evening
	game.camera.environment = _sky() if outside_sky else null
	convoy.borrow_car(capital.life.small_car if evening else null)
	air.evening = evening
	game.stadium_sun.visible = not outside_sky
	_show_hall(not outside_sky)
	match where:
		"roubaix": air.settle(game.stadium_environment, game.stadium_sun, streets.paint("road"))
		"flanders", "ardennes": air.settle(outdoor, sunlight, world.paint("road"))
		"berlin_city": air.settle(capital.sky, capital.moon, world.paint("road"))
		_: air.settle(null, null, null)
	hud.redraw_map()

## The sky over the roads outside; Berlin has its own, after sunset.
func _sky() -> Environment: return capital.sky if place == "berlin_city" else outdoor

## The public has seen the forecast: coats and umbrellas in the rain, hats and scarves in the snow.
func _dress_public() -> void:
	if world in [streets, hills, wallonia, capital]: world.dress("snow" if air.snowing else "rain" if air.wet else "")

## From the end of one road straight on to the next, inside a tunnel.
func _go(where: String, to_way: int, over := 0.0) -> void:
	var height := altitude()
	if where == "flanders":
		_build_hills(to_way)
		while not hills.work(1000.0): pass
	elif where == "ardennes":
		_build_ardennes(to_way)
		while not wallonia.work(1000.0): pass
		if place == "berlin_city" and weather_waits: air.return_to_ardennes(snow_there) # The weather waited for you.
		else:
			air.enter_ardennes()
			records.data["ardennes"] = int(records.data.get("ardennes", 0)) + 1
	elif where == "berlin_city":
		weather_waits = place == "ardennes"
		snow_there = air.snowing
		air.leave_ardennes()
		_build_berlin(to_way)
		while not capital.work(1000.0): pass
	elif place == "ardennes": air.leave_ardennes()
	for mover in convoy.everyone():
		mover.progress += over - progress
		mover.wait_at = -INF
	progress = over
	convoy.room_ahead = 0.0
	_visit(where, to_way)
	if indoors(): convoy.stay_outside()
	lateral = clampf(lateral, -1.2, 1.2)
	lane_target = roundi(lateral / LANE_STEP)
	in_sector = ""
	ghost.finish()
	altitude_shift += height - altitude()
	_focus()
	if where == "ardennes":
		wallonia.set_snow(air.amount if air.snowing else 0.0)
		wallonia.life.reset(to_way)
		wallonia.nature.reset()
		wallonia.works.reset()
		wallonia.plan_rest()
	elif where == "berlin_city":
		laps = 0
		capital.reset()
		capital.plan_rest()
	_set_air()
	_snap = true

var _moving := false ## Busy swapping stadiums.
var _snap := false ## Put the camera in place at once, instead of gliding there.

func altitude() -> float:
	if not outside: return game._at(scene.distance, scene.player_lane_offset).y + altitude_shift
	var here := route.locate(progress, way)
	return route.at(here.road, here.s, lateral).y + altitude_shift

## The boards, their lines, your own tent with coach and mechanic, and the riders who train there are no
## part of the arena. In Flanders and the Ardennes they lie 8 m under the road; in Berlin that very spot is
## the Brandenburger Tor, so they are put away until you come back.
func _show_hall(on: bool) -> void:
	for node in _hall: if is_instance_valid(node): node.show()
	_hall.clear()
	if on: return
	var parts: Array = [scene.camp, scene.coach, scene.mechanic, scene.training_floor]
	parts.append_array(scene.pacer_bikes)
	for node in game.get_children(): if node is MeshInstance3D: parts.append(node)
	for node in parts:
		if not is_instance_valid(node) or not node.visible: continue
		_hall.append(node)
		node.hide()

## The other stadium is built while the screen is black, deep in the tunnel.
func _change_venue() -> void:
	var id := travelling
	travelling = ""
	if game.venue.id == id: # Round and round: this stadium still stands.
		_return_to_tunnel()
		return
	_moving = true
	came_from = place
	came_by = way
	var view: int = game.camera_mode
	var height := altitude()
	_restore_environment()
	get_tree().node_added.connect(_while_building)
	passage.begin_long_call()
	var built: bool = game._use_venue(id)
	passage.end_long_call()
	get_tree().node_added.disconnect(_while_building)
	if not built:
		_moving = false
		return
	scene.change_venue()
	game.camera_mode = view
	game.setup_panel.select_venue(id)
	_settle()
	outside = true
	forks_passed = 0
	changed_venue = true
	_gate_line = 0.0
	if id != "roubaix":
		tunnel.open_now(scene)
		_go(id, Tunnel.WAY_IN)
	else:
		_gate_line = gate_distance + Route.EXIT_X
		while not streets.work(1000.0): pass
		_go("roubaix", Route.WAY_HOME)
	altitude_shift += height - altitude()
	_moving = false
	for bike in scene.pacer_bikes: bike.visible = id != "roubaix"
	_fill_stadium(true)
	stadium_full = true
	game.camera.near = 0.22
	passage.unveil([game.arena, world], id)

## Building a stadium is one long call. Every node that enters the tree is a chance to show that
## something moves, and to tell the bridge we are still there, so the resistance stays.
func _while_building(node: Node) -> void:
	passage.node_added(node)
	game.trainer_control.sign_of_life(game._now_s())

## The loop of Liège ends in the cellar where it began.
func _return_to_tunnel() -> void:
	came_by = way
	came_from = place
	if game.venue.id == "roubaix": # To Ghent and back without ever being on a track.
		_go("roubaix", Route.WAY_HOME)
		_fill_stadium(true)
		stadium_full = true
		hud.curtain("", 0.0)
		return
	_go(game.venue.id, Tunnel.WAY_IN)
	for bike in scene.pacer_bikes: bike.show()
	_fill_stadium(true)
	stadium_full = true
	game.camera.near = 0.22
	hud.curtain("", 0.0)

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
	if not replanted: streets.replant(places)
	replanted = true

## Word got around: when you come back the stands are full.
func _fill_stadium(on: bool) -> void:
	for item in scene.saved:
		if not is_instance_valid(item.node): continue
		var node: Node3D = item.node
		if node.is_in_group("stadium_people") or String(node.name) in ["RoubaixInfield", "BroadcastDeck", "EuroMaxCyclingCommentaryBox", "LevendigMiddenterrein"]:
			if node.get_parent().name == "RoubaixNeighbourhood": continue
			if game.venue.id == "gent" and game.arena.infield.is_ancestor_of(node): continue # There is a road now.
			node.visible = on and (item.visible or node.is_in_group("stadium_people") and node is GeometryInstance3D) # The menu had sent everyone home.
	game.arena.crowd.set_excitement(0.85 if on else 0.15)
	if place == "velodrome" and tunnel.open: tunnel.clear_way()
	elif place == "berlin" and tunnel.open: tunnel.welcome(scene)

## On the track only what shows above the stands is drawn, out on the road all of it.
func _focus() -> void:
	if place != "roubaix": return
	for node in streets.get_children(): _focus_one(node)

func _focus_one(node: Node) -> void:
	if not node is Node3D or node == streets.own_banner: return
	if not node.has_meta("near"):
		var middle: Vector3 = node.position
		if node is MeshInstance3D and node.position == Vector3.ZERO: middle = node.get_aabb().get_center()
		node.set_meta("near", middle.length() < 135.0 or (node is GeometryInstance3D and node.visibility_range_end == 0.0))
	node.visible = outside or bool(node.get_meta("near"))
	if node.has_meta("tube"): node.visible = outside and not hell

func _set_air(dt := INF) -> void:
	if indoors(): return
	var environment: Environment = _sky() if open_land() else game.stadium_environment
	if place == "roubaix" and _saved_environment.is_empty():
		for key in ["ambient_light_energy", "fog_enabled", "fog_density", "fog_light_color", "fog_sky_affect"]: _saved_environment[key] = environment.get(key)
	environment.fog_enabled = true
	environment.fog_sky_affect = 0.0
	var key := "track"
	if outside:
		var here := route.locate(progress, way)
		key = "city"
		if place == "flanders": key = "hills"
		elif place == "berlin_city": key = "berlin"
		elif place == "ardennes": key = {"woods": "spruce", "rosier": "spruce", "fagnes": "fens"}.get(route.roads[here.road].section(here.s).key, "hills")
		elif here.road == Route.HELL: key = "arenberg" if here.s > city.arenberg.x - 30.0 and here.s < city.arenberg.y - 20.0 else "fields"
		if route.roads[here.road].section(here.s).key == "tunnel": key = "tunnel"
	var blend := 1.0 if dt == INF else 1.0 - exp(-dt * (2.5 if key == "tunnel" else 0.8))
	environment.fog_density = lerpf(environment.fog_density, FOG[key] + (0.0042 if air.snowing else 0.0016) * air.amount, blend)
	environment.fog_light_color = environment.fog_light_color.lerp(({"arenberg": Color("8f9b92"), "spruce": Color("9fb0b4")}.get(key, Color("cfdde0"))).lerp((Color("8497ad") if key == "spruce" else Color("b9c6d3")) if air.snowing else Color("9aa5a9"), air.amount), blend)
	if place == "berlin_city": environment.fog_light_color = Color("3a3656").lerp(Color("2c3040"), air.amount)
	environment.ambient_light_energy = lerpf(environment.ambient_light_energy, {"arenberg": 0.24, "berlin": 0.30, "tunnel": 0.13, "spruce": 0.25 - 0.05 * air.amount}.get(key, 0.32), blend)

# --- on the track ----------------------------------------------------------------

func _exit_line() -> float: return tunnel.exit_distance if indoors() else gate_distance + Route.EXIT_X

func _next_line(distance: float) -> float:
	var line: float = _exit_line()
	return line + ceilf((distance - line) / game.LAP - 0.000001) * game.LAP

func metres_to_gate() -> float: return _next_line(scene.distance) - scene.distance

## After every step on the track. True when the rider has just turned off.
func watch_track(before: float, dt: float) -> bool:
	if not open: return false
	_measure_laps()
	var line := _next_line(before)
	var leaves: bool = tunnel.open and wants_in and tunnel.opened_for > 2.5 if indoors() else scene.player_lane_offset > EXIT_ABOVE
	if before < line and scene.distance >= line and leaves:
		_ride_out(line)
		return true
	if not finale.is_empty(): _advance_finale(before, dt)
	celebrating = maxf(0.0, celebrating - dt)
	return false

## A lap over the road is longer than a lap of the track, and Ghent is a short track:
## the training history needs the real length for the speed of each lap.
func _measure_laps() -> void:
	var laps: Array = scene.session.laps
	if laps.size() == _laps_seen: return
	for i in range(_laps_seen, laps.size()): laps[i]["length_m"] = scene.total_distance - _lap_from if laps[i].get("tour", false) else float(scene.session.LAP)
	_laps_seen = laps.size()
	_lap_from = scene.total_distance

var _laps_seen := 0
var _lap_from := 0.0

## In Ghent: once more down from the lowest line is towards the tunnel.
func steer_on_track(direction: int) -> bool:
	if not indoors() or not tunnel.open: return false
	if direction < 0 and scene.player_lane_target == 0:
		wants_in = true
		return true
	if direction > 0 and wants_in:
		wants_in = false
		return true
	return false

func _watch_button(dt: float) -> void:
	if not indoors() or outside or tunnel.open: return
	var pressed: bool = force_hold or game.look_back_held or (DisplayServer.window_is_focused() and Input.is_physical_key_pressed(KEY_T))
	held = held + dt if pressed else 0.0
	hud.secret = clampf((held - SHOW_AFTER_S) / (HOLD_S - SHOW_AFTER_S), 0.0, 1.0) # Not a word before that.
	if held < HOLD_S: return
	hud.secret = 0.0
	tunnel.start_opening(scene)
	if place == "gent":
		_build_hills(Flanders.WAY_BACK)
		_build_ardennes(Ardennes.WAY_OUT)
	elif place == "berlin": _build_berlin(BerlinCity.WAY_FROM_VELODROM)
	else: _build_ardennes(Ardennes.WAY_BACK)
	hud.message(tr({"gent": "TOUR_TUNNEL_OPENS", "berlin": "TOUR_PLATFORM_OPENS"}.get(place, "TOUR_CELLAR_OPENS")), 5.0)
	sound.rumble()

func _ride_out(line: float) -> void:
	if place == "roubaix":
		while not streets.work(1000.0): pass
	_gate_line = line
	outside = true
	look_told = false
	way = Tunnel.WAY_OUT if indoors() else Route.WAY_CITY
	forks_passed = 0
	wants_in = false
	progress = scene.distance - line
	speed = scene.player_speed
	lateral = clampf(scene.player_lane_offset - (route.exit_lane if indoors() else Route.EXIT_LANE), -1.6, 1.6)
	lane_target = roundi(lateral / LANE_STEP)
	lean = 0.0
	tour_clock = 0.0
	tour_energy = 0.0
	laps = 0
	lap_from = Vector2.ZERO
	extra_laps = false
	origin = ""
	to_city = false
	ronde_from = Vector2(-1, 0)
	if hills != null and is_instance_valid(hills.heist): hills.heist.reset()
	in_sector = ""
	if indoors(): convoy.wait_away()
	elif finale.is_empty(): convoy.reset()
	else:
		# Riders who are still with you come along for another round.
		convoy.reset(true)
		for i in convoy.rivals.size():
			var rival := convoy.rivals[i]
			rival.progress = progress + clampf(rival.progress - progress_on_track(), -30.0, 40.0)
			rival.wait_at = -INF
			rival.away = convoy.alone
			rival.node.visible = not convoy.alone
	finale = {}
	celebrating = 0.0
	if not dressed: sound.twinkle()
	dressed = true
	undress_in = INF
	hud.tip_left = 0.0
	for item in [streets, hills, wallonia, capital]:
		if item == null or not is_instance_valid(item): continue
		for post in item.helpers:
			post.given = false
			post.bottle.show()
	scene.session.detour = true
	game.camera.near = 0.22
	air.choose(int(records.data.get("rides", 0)) == 0)
	_dress_public()
	if indoors():
		hud.message(tr({"gent": "TOUR_OUT_GENT", "berlin": "TOUR_OUT_BERLIN"}.get(place, "TOUR_OUT_VELODROME")), 4.0)
		commentary.start()
		return
	streets.figures["coach"]._write("", "")
	streets.rail_crossing.reset()
	_focus()
	for bike in scene.pacer_bikes: bike.hide()
	hud.message(tr("TOUR_OUT_WET") if air.wet else tr("TOUR_OUT"), 4.0)
	commentary.start()
	sound.next_horn = 1.8 # First the twinkle of the new shirt.

func steer(direction: int) -> void:
	lane_target = clampi(lane_target + direction, -6, 6)

func shelter() -> float:
	var best: float = convoy.shelter(progress if outside else progress_on_track(), lateral if outside else scene.player_lane_offset - join_lane, outside)
	return maxf(best, wallonia.life.shelter(progress, lateral)) if place == "ardennes" and outside else best

## The level crossing, for whoever comes from the hell of the north.
func red_light() -> Node3D: return streets.rail_crossing if place == "roubaix" and way == Route.WAY_HELL and is_instance_valid(streets) else null

## For the camera motorbike: no room on the left of the riders, or no use in riding there.
func taken_left(ahead: float) -> bool:
	if game.camera_mode == 3: return true # He would ride through the picture.
	if place == "berlin_city": return capital.life.taken_left(progress, way, ahead) # Leo needs the room.
	return place == "ardennes" and wallonia.life.taken_left(self, ahead)

func next_fork() -> Dictionary:
	if route == null: return {}
	for i in range(forks_passed, route.forks.size()):
		if route.forks[i].way == way: return route.forks[i]
	return {}

## One step on the road; same forces as on the track, plus slopes and cobbles.
func step(dt: float, power: float) -> void:
	if passage.busy() or (not travelling.is_empty() and hud.curtain_level >= 1.0): return # Between two places.
	var before := progress
	var here := route.locate(progress, way)
	var room := maxf(0.4, route.half_width(here.road, here.s) - 0.45)
	# Come together before a narrow gate, on the line back onto the track.
	var left := route.total(way) - progress
	var low := -room
	var high := room
	if left < 60.0 or indoors():
		low = maxf(low, -1.2 if not indoors() else -0.5)
		high = minf(high, 0.6)
	lateral = move_toward(lateral, clampf(lane_target * LANE_STEP, low, high), STEER_MPS * dt)
	if place == "roubaix" and way != Route.WAY_HOME and progress < 40.0: # Through the gate, not through its railing.
		var gate := city.gate_limits(progress)
		lateral = clampf(lateral, gate.x, gate.y)
	var shield := shelter()
	scene.reduction = shield
	var slope := (route.at(here.road, here.s + 0.6, lateral).y - route.at(here.road, here.s - 0.4, lateral).y) / 1.0
	climb = lerpf(climb, slope * 100.0, 1.0 - exp(-dt * 3.0))
	var bite := route.crr(here.road, here.s) * route.line_factor(here.road, here.s, lateral) * (0.5 if fresh else 1.0) * (1.0 + 0.2 * air.amount)
	speed = _next_speed(power, shield, slope, bite, dt)
	speed = minf(speed, maxf(route.roads[here.road].limit(here.s), speed - 4.5 * dt)) # Brakes before a sharp bend.
	var barrier := red_light()
	if barrier != null: speed = minf(speed, barrier.safe_speed(progress))
	progress += speed * dt
	if barrier == null or not barrier.waiting(progress, speed): # Waiting for a train is nobody's fault.
		tour_clock += dt
		tour_energy += maxf(0.0, power) * dt
	climbed += maxf(0.0, slope) * speed * dt
	var felt: float = scene.grade_filter.step(clampf(slope * 100.0, -20.0, 20.0), dt)
	# On the trainer: a little steeper, with a slow tremble of the setts underneath.
	rumble_left -= dt
	if rumble_left <= 0.0:
		rumble_left = randf_range(0.35, 0.6)
		rumble = randf_range(-0.30, 0.30)
	scene.road_grade = felt + 100.0 * bite * (1.0 + rumble)
	scene.player_speed = speed
	scene.total_distance += progress - before
	_decide()
	if place == "ardennes" and Ardennes.IN_TOWN.has(way): _count_laps(before)
	elif place == "berlin_city": _count_berlin(before)
	elif place == "flanders" and way == Flanders.WAY_CENTRUM: _through_ghent(before)
	if place == "ardennes" and way in Ardennes.TO_GENT: _choose_lane(before)
	_teach_looking()
	_sectors(before, dt, power)
	_offer_bidons(before)
	convoy.advance(dt, self)
	if barrier != null: barrier.advance(dt, self)
	_watch_end()

## The track lets the push fade below 9 km/h; on a wall of 20 % every watt has to count.
func _next_speed(power: float, shield: float, slope: float, bite: float, dt: float) -> float:
	var next := Session.next_speed(speed, power, shield, dt)
	if speed < 2.5: next += maxf(0.0, power) * 0.975 * (1.0 / maxf(speed, 0.7) - 1.0 / 2.5) / 80.0 * dt
	next -= game.GRAVITY * (sin(atan(slope)) + (bite if speed > 1.0 else 0.0)) * dt
	return maxf(next, 0.8 if power >= 60.0 else 0.0)

## What waits at the end of this road.
func _watch_end() -> void:
	var left := route.total(way) - progress
	var next_venue := ""
	if place == "flanders": next_venue = {Flanders.WAY_OUT: "gent", Flanders.WAY_BACK: "roubaix", Flanders.WAY_NORTH: "roubaix"}.get(way, "")
	elif place == "ardennes" and way != Ardennes.WAY_BERLIN: next_venue = ("" if to_city else "gent") if way in Ardennes.TO_GENT else "velodrome"
	elif place == "berlin_city" and way == BerlinCity.WAY_VELODROM: next_venue = "berlin"
	if not next_venue.is_empty() and left < maxf(8.0, speed * 0.9): hud.curtain(tr("TOUR_ARRIVE_" + next_venue.to_upper()), 1.0)
	if left > 0.0: return
	if not next_venue.is_empty(): travelling = next_venue # present() builds it.
	elif place == "ardennes" and to_city:
		_pass_to("flanders", Flanders.WAY_NORTH, -left, func():
			origin = "velodrome"
			to_city = false
			convoy.reset(true, 12.0) # Riders stay with you; engines had to go around.
			hud.message(tr("TOUR_IN_CENTRUM"), 4.0))
	elif place == "ardennes" and way == Ardennes.WAY_BERLIN: _take_metro("berlin_city", BerlinCity.WAY_ROUND, -left, "TOUR_IN_BERLIN")
	elif place == "berlin_city": _take_metro("ardennes", Ardennes.WAY_FROM_BERLIN, -left, "TOUR_FROM_BERLIN")
	elif place == "roubaix" and way == Route.WAY_GENT:
		_pass_to("flanders", Flanders.WAY_OUT, -left, func():
			origin = "roubaix"
			hud.message(tr("TOUR_IN_FLANDERS"), 4.0))
	elif place == "flanders" and way == Flanders.WAY_AGAIN:
		_pass_to("flanders", Flanders.WAY_OUT, -left, func():
			extra_laps = true
			hills.new_round()
			hud.message(tr("TOUR_AGAIN_IN"), 4.0), hills.get_instance_id() if nonstop else "hills again")
	elif place == "gent" and way == Tunnel.WAY_OUT:
		_pass_to("flanders", Flanders.WAY_BACK, -left, func():
			convoy.reset(false, 12.0)
			street_from = Vector2(tour_clock, tour_energy))
	elif place == "flanders" and way == Flanders.WAY_SOUTH:
		_pass_to("ardennes", Ardennes.WAY_OUT, -left, func():
			# The ride to Villers Pratte is timed from tunnel to tunnel, as before the bridge was found.
			# Whoever comes all the way from Roubaix has a clock that never stopped.
			if not nonstop:
				tour_clock = street_from.x
				tour_energy = street_from.y
			laps = 0
			hud.message(tr("TOUR_IN_ARDENNES"), 4.0))
	elif place == "velodrome" and way == Tunnel.WAY_OUT:
		_pass_to("ardennes", Ardennes.WAY_BACK, -left, func(): convoy.reset(false, 12.0))
	elif place == "berlin" and way == Tunnel.WAY_OUT:
		_pass_to("berlin_city", BerlinCity.WAY_FROM_VELODROM, -left, func():
			convoy.reset(false, 12.0)
			hud.message(tr("TOUR_IN_BERLIN"), 4.0))
	else: _ride_in()

## Out of the tunnel into a landscape. Whatever is not ready yet is finished in the dark, while
## the clock of the ride stands still.
func _pass_to(where: String, to_way: int, over: float, then: Callable, drawn: Variant = null) -> void:
	if where == "flanders": _build_hills(to_way)
	elif where == "berlin_city": _build_berlin(to_way)
	else: _build_ardennes(to_way)
	var land: Node3D = {"flanders": hills, "berlin_city": capital}.get(where, wallonia)
	passage.wait_for(land, tr("TOUR_ARRIVE_" + where.to_upper()), func():
		_go(where, to_way, over)
		then.call()
		passage.unveil([land], drawn if drawn != null else land.get_instance_id()))

## Two lanes in the tunnel to Ghent: left to the track, right through the old city and on to Roubaix.
func _choose_lane(before: float) -> void:
	var land := route as Ardennes
	var line := land.progress_of(Ardennes.BACK, land.roads[Ardennes.BACK].sections[-1].from - Ardennes.CHOOSE_M, way)
	var right := lateral > 0.3
	if progress < line and line - progress < 156.0: hud.hint(tr("TOUR_LANE_RIGHT" if right else "TOUR_LANE_LEFT"))
	if before >= line or progress < line: return
	to_city = right
	hud.message(tr("TOUR_LANE_TOOK_CITY" if right else "TOUR_LANE_TOOK_TRACK"), 4.0)
	if right: _build_hills(Flanders.WAY_NORTH)

## Past the track of Ghent. At the line on the square a round of all the hills begins, and the last one ends; and
## once you are on the road out of town you ride on as if you came out of the tunnel there.
func _through_ghent(before: float) -> void:
	var land := route as Flanders
	var line := land.progress_of(Flanders.CENTRUM, land.round_s, way)
	if before < line and progress >= line:
		if ronde_from.x >= 0.0:
			var time := tour_clock - ronde_from.x
			var rank := records.add(ranking(), "ronde", {"seconds": snappedf(time, 0.001), "watts": roundf((tour_energy - ronde_from.y) / maxf(0.001, time)), "unix": int(Time.get_unix_time_from_system()), "wet": air.wet})
			records.save()
			laps += 1
			hud.message(tr("TOUR_ROUND_BEST" if rank == 1 else "TOUR_ROUND_TIME") % [laps, Records.clock(time)], 5.0)
		ronde_from = Vector2(tour_clock, tour_energy)
	var metres := land.progress_of(Flanders.BACK, land.city_join_s, way) - land.city_join_s
	if progress - metres < land.city_join_s + 45.0: return
	for mover in convoy.everyone():
		mover.progress -= metres
		mover.wait_at = -INF
	progress -= metres
	way = Flanders.WAY_BACK
	forks_passed = 2 # The signpost for Roubaix and the Ardennes is just ahead.
	hud.redraw_map()

## Around the flat road and around again: a time for every round, taken at the sign before the
## east gate. Whoever rides on is put back to the start of the way, where nobody notices.
func _count_laps(before: float) -> void:
	var land := route as Ardennes
	var gate := land.progress_of(Ardennes.FLAT, land.gate_s, way)
	if before < gate and progress >= gate:
		var time := tour_clock - lap_from.x
		var key := "hills" if way in [Ardennes.WAY_HILLS, Ardennes.WAY_HILLS_GATE] else "flat"
		var rank := records.add(ranking(), key, {"seconds": snappedf(time, 0.001), "watts": roundf((tour_energy - lap_from.y) / maxf(0.001, time)), "unix": int(Time.get_unix_time_from_system()), "wet": air.wet})
		records.save()
		laps += 1
		lap_from = Vector2(tour_clock, tour_energy)
		hud.message(tr("TOUR_ROUND_BEST" if rank == 1 else "TOUR_ROUND_TIME") % [laps, Records.clock(time)], 5.0)
	var round_m := land.lap(way)
	if round_m <= 0.0 or progress < round_m + land.valley_s + 130.0: return
	for mover in convoy.everyone():
		mover.progress -= round_m
		mover.wait_at = -INF
	progress -= round_m
	way = Ardennes.WAY_VALLEY
	forks_passed = 3 # The turn-offs to Berlin, the Stockeu and the Rosier lie behind you.
	wallonia.new_lap(round_m)
	hud.redraw_map()

## Between Villers Pratte and Berlin. What is not ready yet is finished in the dark, where the game
## has somebody who waits there (tour_passage.gd); otherwise at once.
func _take_metro(where: String, to_way: int, over: float, text: String) -> void:
	if where == "berlin_city": _build_berlin(to_way)
	else: _build_ardennes(to_way)
	var land: Node3D = capital if where == "berlin_city" else wallonia
	var arrive := func():
		laps = 0
		_go(where, to_way, over)
		hud.message(tr(text), 4.0)
	var waiting: Variant = get("passage")
	if waiting == null: arrive.call()
	else: waiting.wait_for(land, tr("TOUR_ARRIVE_" + where.to_upper()), func():
		arrive.call()
		waiting.unveil([land], land.get_instance_id()))

## Around Berlin. The line lies just past the place where the tunnel comes in, so that a lap is five
## kilometres; the way back to Villers Pratte only turns off after it. Whoever rides on is put back a lap.
func _count_berlin(before: float) -> void:
	if way in [BerlinCity.WAY_FROM_VELODROM, BerlinCity.WAY_FROM_HOME]:
		_count_from_hall(before)
		return
	var town := route as BerlinCity
	var line := town.in_m + town.line_s
	if before < line and progress >= line: lap_from = Vector2(tour_clock, tour_energy)
	line += town.round_m
	if before < line and progress >= line:
		var time := tour_clock - lap_from.x
		var rank := records.add(ranking(), "berlin", {"seconds": snappedf(time, 0.001), "watts": roundf((tour_energy - lap_from.y) / maxf(0.001, time)), "unix": int(Time.get_unix_time_from_system()), "wet": air.wet})
		records.save()
		laps += 1
		extra_laps = true
		lap_from = Vector2(tour_clock, tour_energy)
		hud.message(tr("TOUR_ROUND_BEST" if rank == 1 else "TOUR_ROUND_TIME") % [laps, Records.clock(time)], 5.0)
	if way != BerlinCity.WAY_ROUND or progress < town.in_m + town.round_m + 130.0: return
	_back_to_round(town.round_m)
	capital.new_lap()

## Out of the Velodrom you come onto the round halfway: the first lap that counts starts at the line.
func _count_from_hall(before: float) -> void:
	var town := route as BerlinCity
	var line := town.progress_of(BerlinCity.ROUND, town.fork_s - BerlinCity.LINE_M, way)
	if before < line and progress >= line: lap_from = Vector2(tour_clock, tour_energy)
	var start := town.lap_start(way) + town.round_m
	if way != BerlinCity.WAY_FROM_VELODROM or progress < start + 130.0: return
	_back_to_round(start - town.in_m)
	capital.life.bears.reset() # He is hungry again; Leo has yet to come out.

## The same spot on the first lap of the ordinary round, for everybody in the race.
func _back_to_round(metres: float) -> void:
	for mover in convoy.everyone():
		mover.progress -= metres
		mover.wait_at = -INF
	progress -= metres
	way = BerlinCity.WAY_ROUND
	forks_passed = 0
	hud.redraw_map()

func _decide() -> void:
	var fork := next_fork()
	if fork.is_empty(): return
	var ahead: float = fork.s - progress
	var decide: float = fork.get("decide", DECIDE_BEFORE_FORK)
	var side: float = fork.get("side", 1.0) # Which way the other road leaves; without steering you stay on this one.
	var turns := lateral * side > 0.3
	var right := turns == (side > 0.0)
	if ahead < 190.0 and ahead > decide: hud.hint(tr(fork.ahead_right) if right else tr(fork.ahead_left))
	if ahead <= decide:
		forks_passed = route.forks.find(fork) + 1
		if turns: way = fork.to
		hud.message(tr(fork.took_right) if right else tr(fork.took_left), 4.0)
		if place == "roubaix" and way == Route.WAY_GENT: _build_hills(Flanders.WAY_OUT)
		if place == "flanders" and way in [Flanders.WAY_CENTRUM, Flanders.WAY_AGAIN]: _build_hills(way) # Both roads.
		if place == "ardennes" and way == Ardennes.WAY_BERLIN: _build_berlin(BerlinCity.WAY_ROUND)
		hud.redraw_map()
		_focus()

## Where each timed sector lies on the way that was chosen: [key, start, end].
func sectors() -> Array:
	var list := []
	for item in route.sectors:
		var ways := [way]
		if not decided:
			for fork in route.forks:
				if fork.way == way and not fork.get("quiet", false): ways.append(fork.to) # Nobody announces what lies that far behind it.
		for candidate in ways:
			if item.has("ways") and candidate not in item.ways: continue
			var from := route.progress_of(item.road, item.from, candidate)
			if from < INF:
				list.append([item.key, from, from + item.to - item.from])
				break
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
		if progress >= sector_from + length: _sector_done(length, sector_clock - dt * share)
		elif in_sector != "arbre" and in_sector != "arenberg" and progress - sector_from > 60.0: world.crowd.set_excitement(1.0)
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
			_start_duel()
			ghost.begin(records.data.get("splits", {}).get(ranking(), {}).get(in_sector, []), records.best(ranking(), in_sector), sector_from, sector_length(in_sector))

func sector_length(key: String) -> float:
	for item in route.sectors:
		if item.key == key: return item.to - item.from
	return 1.0

## Seconds behind (+) or ahead (-) of your own fastest ride at this very spot.
func sector_gap() -> float:
	if in_sector.is_empty(): return NAN
	var reference := records.split(ranking(), in_sector, progress - sector_from)
	return sector_clock - reference if reference >= 0.0 else NAN

## The three riders want this sector as well.
func _start_duel() -> void:
	var there := range(convoy.rivals.size()).filter(func(index): return not convoy.rivals[index].away)
	if there.is_empty(): return
	convoy.duel.begin(in_sector, sector_from, sector_length(in_sector), self, convoy.names(), there)
	var who := convoy.duel.watts.keys().map(func(index): return Convoy.RIVALS[index].name)
	hud.hint(tr("TOUR_DUEL_START") % " + ".join(who))
	hud.tip_left = 4.0

## Who was first? Before the clock of your own times, and apart from it.
func _end_duel(seconds: float, before: float) -> void:
	var result := convoy.duel.decide(seconds, before, convoy.rivals, convoy.names())
	if result.is_empty(): return
	var standing := convoy.duel.standing(tr("RECORDS_YOU"))
	if result.rival < 0:
		hud.message(tr("TOUR_DUEL_WON") + "  ·  " + standing, 5.0)
		sound.cheer()
	else: hud.message(tr("TOUR_DUEL_LOST") % [Convoy.RIVALS[result.rival].name, result.gap] + "  ·  " + standing, 5.0)
	commentary.duel(result)

func _sector_done(length: float, step_from: float) -> void:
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
	_end_duel(sector_clock, step_from)
	# Goes along to the training history and to Strava.
	if not scene.activity.has("tour_sectors"): scene.activity["tour_sectors"] = []
	scene.activity.tour_sectors.append({"key": key, "seconds": seconds, "watts": roundf(sector_energy / maxf(0.001, sector_clock)), "place": place})
	hud.sector_time(key, seconds, before, place)
	world.crowd.set_excitement(0.5)

func _offer_bidons(before: float) -> void:
	if indoors(): return
	var here := route.locate(progress, way)
	for post in world.helpers:
		if post.given or post.road != here.road or absf(here.s - post.s) > 1.4: continue
		var hand: float = post.side * (route.half_width(post.road, post.s) - 0.15)
		if absf(lateral - hand) > BIDON_REACH: continue
		post.given = true
		post.bottle.hide()
		bidons += 1
		fresh = true
		var choco: bool = air.snowing and air.amount > 0.5
		hud.message(tr("TOUR_CHOCO" if choco else {"Champagne": "TOUR_CHAMPAGNE", "Waffles": "TOUR_WAFFLE", "Currywurst": "TOUR_CURRYWURST", "Bollen": "TOUR_BOLLEN"}.get(String(post.node.name), "TOUR_BIDON")), 3.5)
		commentary.say("CHOCO" if choco else "BIDON")

# --- back in ------------------------------------------------------------------------

func progress_on_track() -> float: return scene.distance

func _join_line() -> float:
	if indoors(): return tunnel.join_distance if changed_venue else _gate_line + fposmod(tunnel.join_distance - tunnel.exit_distance, game.LAP)
	return _gate_line + Route.JOIN_X - Route.EXIT_X

## Past the end of the road, where the track begins.
func beyond_road(at: float) -> bool: return at >= route.total(way) and ((place == "roubaix" and way != Route.WAY_GENT) or (indoors() and way == Tunnel.WAY_IN))

## A rival who is already on the track while you are still on the way in.
func place_on_track(rival: Convoy.Mover, dt: float) -> void:
	_rival_on_track(rival, _join_line() + rival.progress - route.total(way), Route.JOIN_LANE if place == "roubaix" else tunnel.route.join_lane)
	rival.node.get_child(0).pedal(dt, clampf(rival.speed * 8.2, 0.0, 122.0), 200.0)

func _rival_on_track(rival: Convoy.Mover, distance: float, from_lane: float) -> void:
	var lane := clampf(from_lane + rival.lateral, 1.18, _top_lane())
	var p: Vector3 = game._at(distance, lane)
	var d: Vector3 = game._direction(distance, lane)
	rival.node.global_position = p + Vector3.UP * 0.1
	rival.node.global_rotation = Vector3(0, atan2(d.x, d.z), -game._bank_angle(game._track_s(distance)))

func _ride_in() -> void:
	var over := progress - route.total(way)
	outside = false
	rides += 1
	var in_gent := indoors()
	join_distance = _join_line()
	join_lane = route.join_lane if in_gent else Route.JOIN_LANE
	scene.distance = join_distance + over
	scene.player_lane_offset = clampf(join_lane + lateral, game.LANES[0], RIDING_LINE_6)
	var nearest := 0
	for i in game.LANES.size():
		if absf(game.LANES[i] - scene.player_lane_offset) < absf(game.LANES[nearest] - scene.player_lane_offset): nearest = i
	scene.player_lane_target = nearest
	scene.player_speed = speed
	var leg := "hell" if hell else "city"
	if changed_venue:
		leg = {"gent": ("valley" if came_by == Ardennes.WAY_VALLEY else "doyenne") if came_from == "ardennes" else "gent",
			"velodrome": "heimweg" if came_by == Ardennes.WAY_FROM_BERLIN else "grand" if origin == "roubaix" else "ardennes", "berlin": "velodrom", "roubaix": "retour" if origin == "velodrome" else "home"}.get(place, "home")
		scene.session.relocate(scene.distance, game.LAP, leg)
		_measure_laps()
	elif place == "berlin": leg = "kiez"
	elif in_gent: leg = "weerom" if nonstop else "ronde" if came_from == "flanders" else Ardennes.LEG_HOME.get(came_by, "luik")
	elif way == Route.WAY_HOME: leg = "weerom"
	if (in_gent or leg == "weerom") and not changed_venue: scene.session.detour_leg = leg # "1 · along the Amblève" in the list of laps.
	records.data["rides"] = int(records.data.get("rides", 0)) + 1
	if leg != "ronde" and not (leg == "weerom" and in_gent) and not leg in Ardennes.LEG_HOME.values() and not (extra_laps and leg in Records.THROUGH_BERLIN + Records.THROUGH_FLANDERS) and not (nonstop and leg in ["valley", "doyenne"]): records.add(ranking(), leg, {"seconds": snappedf(tour_clock, 0.001), "watts": roundf(tour_energy / maxf(0.001, tour_clock)), "unix": int(Time.get_unix_time_from_system())})
	records.save()
	# Roubaix: 267 m to the white line, then one full lap. Ghent is short: three laps.
	var first: float = ceilf(scene.distance / game.LAP) * game.LAP
	var laps: int = {"gent": 3, "velodrome": 2, "berlin": 2}.get(place, 1)
	finale = {"bell": first + (laps - 1) * game.LAP, "finish": first + laps * game.LAP, "rung": false, "time": tour_clock, "sprint": false, "power": tour_energy / maxf(1.0, tour_clock), "leg": leg}
	for i in convoy.rivals.size():
		var rival := convoy.rivals[i]
		rival.progress = scene.distance + (rival.progress - route.total(way) - over)
		rival.away = convoy.alone
	for bike in scene.pacer_bikes: bike.show()
	game.camera.near = 0.1
	_fill_stadium(true)
	stadium_full = true
	_focus()
	changed_venue = false
	if convoy.alone: # Nobody to sprint against: no bell, no prize, only your time.
		finale = {}
		undress_in = UNDRESS_S
		hud.message(tr("TOUR_BACK_ALONE") % Records.clock(tour_clock), 6.0)
		return
	hud.message(tr({"gent": "TOUR_BACK_GENT", "velodrome": "TOUR_BACK_VELODROME", "berlin": "TOUR_BACK_BERLIN"}.get(place, "TOUR_BACK")), 4.5)

func _advance_finale(_before: float, dt: float) -> void:
	var here: float = scene.distance
	var length: float = finale.finish - here
	finale.time += dt
	convoy.pace = lerpf(convoy.pace, scene.player_speed, 1.0 - exp(-dt / 2.0))
	if length < 230.0: finale.sprint = true
	for i in convoy.rivals.size():
		var rival := convoy.rivals[i]
		var metric: float = game._path_metric(rival.progress, clampf(join_lane + rival.lateral, 1.18, _top_lane()))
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

func _top_lane() -> float: return minf(6.5, float(game.LANES[-1]))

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
	var leg: String = finale.leg
	finale = {}
	undress_in = UNDRESS_S
	if rank == 1:
		records.win(str(Time.get_date_dict_from_system().year), {"gent": "wins_gent", "doyenne": "wins_gent", "valley": "wins_gent", "ardennes": "wins_velodrome", "luik": "wins_velodrome", "flat": "wins_velodrome", "hills": "wins_velodrome", "berlin": "wins_velodrome", "heimweg": "wins_velodrome", "velodrom": "wins_berlin", "kiez": "wins_berlin", "ronde": "wins_gent", "grand": "wins_velodrome", "weerom": "wins_velodrome" if place == "velodrome" else "wins"}.get(leg, "wins"))
		_show_name()
		celebrating = 5.0
	records.save()
	hud.result(rank, seconds, leg, convoy.duel.standing(tr("RECORDS_YOU")))
	convoy.duel.reset()
	commentary.finish(rank, winner)
	sound.cheer()

## Winners get a banner on the way in, next to the great names.
func _show_name() -> void:
	var years := records.victories()
	if streets != null and is_instance_valid(streets) and streets.own_banner != null and not years.is_empty(): streets.show_own_banner(String(game.player_display_name), years)

# --- picture ------------------------------------------------------------------------

func present(dt: float) -> void:
	if not open or _moving: return
	if not travelling.is_empty() and hud.curtain_level >= 1.0:
		_change_venue()
		dt = 0.0
	if passage.busy():
		passage.advance()
		dt = 0.0
	_build_on()
	_watch_button(dt)
	if tunnel != null and is_instance_valid(tunnel) and indoors(): tunnel.animate(dt, scene)
	_set_air(dt)
	# The stadium itself is out of sight in the city.
	match place:
		"gent", "velodrome", "berlin": game.arena.visible = true
		"flanders", "ardennes", "berlin_city": game.arena.visible = false
		_: game.arena.visible = not outside or (progress < 190.0 and way != Route.WAY_HOME) or (way != Route.WAY_GENT and route.total(way) - progress < 430.0)
	# Word gets around while you are out of sight: you come back to full stands.
	if outside and not stadium_full and not game.arena.visible:
		_fill_stadium(true)
		stadium_full = true
	# Nothing gives the road away to those who stay on the track.
	if indoors() and not outside and not tunnel.open: # An ordinary training, as far as anyone knows.
		convoy.hide()
		hud.refresh(dt)
		return
	convoy.visible = outside or rides > 0 or (scene.player_lane_offset > EXIT_ABOVE and metres_to_gate() < 90.0)
	convoy.present(dt, self)
	undress_in -= dt
	if undress_in <= 0.0 and dressed:
		dressed = false
		sound.twinkle()
	ghost.follow(dt, self)
	air.follow(dt, self)
	heard.clear()
	if place == "ardennes":
		heard.append_array(wallonia.life.events)
		wallonia.life.events.clear()
	elif place == "flanders" and is_instance_valid(hills.heist):
		heard.append_array(hills.heist.events)
		hills.heist.events.clear()
	elif place == "berlin_city":
		heard.append_array(capital.life.events)
		capital.life.events.clear()
	commentary.follow(dt)
	if outside:
		_present_rider(0.0 if _snap else dt)
		_snap = false
	else: _present_track(dt)
	wardrobe.follow(game.bikes[0], dressed, dt)
	if not indoors(): world.animate(dt, self)
	if place == "ardennes": wallonia.set_snow(snappedf(air.amount, 0.1) if air.snowing else 0.0)
	_light_tunnel()
	hud.refresh(dt)
	sound.follow(self, dt)

## Scenery grows a few milliseconds per frame, what you need first comes first.
func _build_on() -> void:
	if place == "roubaix" and streets.done < streets.tasks.size():
		var known := streets.get_child_count()
		if streets.work(3.0): _show_name()
		for i in range(known, streets.get_child_count()): _focus_one(streets.get_child(i))
	else: # The one that is needed first comes first; deep in a tunnel nobody minds a slower frame.
		var south := place == "flanders" and way == Flanders.WAY_SOUTH
		var to_berlin := place in ["berlin_city", "berlin"] or place == "ardennes" and way == Ardennes.WAY_BERLIN
		var budget := 9.0 if indoors() and outside or south or to_city or to_berlin and place == "ardennes" else 3.0
		for item in [capital, wallonia, hills] if to_berlin else [wallonia, hills, capital] if place == "velodrome" or south else [hills, wallonia, capital]:
			if item != null and item.done < item.tasks.size():
				item.work(budget)
				break

## Lamps slide by overhead.
func _light_tunnel() -> void:
	lamp.visible = false
	if not outside: return
	var here := route.locate(progress, way)
	if route.roads[here.road].section(here.s).key != "tunnel":
		if place != "berlin_city": return
		# The only real lamp of the city: it goes with you from lantern to lantern.
		lamp.visible = true
		lamp.position = route.at(here.road, here.s, 0.8) + Vector3.UP * 4.6
		lamp.light_energy = 0.55 + 1.15 * BerlinCityWorld.pool(here.s)
		return
	lamp.visible = true
	lamp.position = route.at(here.road, here.s, 0.6) + Vector3.UP * 2.6
	lamp.light_energy = 0.75 + 0.55 * cos(here.s / 8.0 * TAU)

func _present_rider(dt: float) -> void:
	var here := route.locate(progress, way)
	var p := route.at(here.road, here.s, lateral)
	var forward := (route.at(here.road, here.s + 0.9, lateral) - route.at(here.road, here.s - 0.9, lateral)).normalized()
	var rough := route.crr(here.road, here.s) / 0.006 * clampf(speed / 9.0, 0.0, 1.0)
	var shake := (0.006 * sin(progress * 8.1) + 0.004 * sin(progress * 14.7)) * minf(rough, 2.4)
	var bars := route.rattle(here.road, here.s) * clampf(speed / 7.0, 0.0, 1.0)
	shake += bars * (0.012 * sin(progress * 23.0) + 0.007 * sin(progress * 41.0))
	rough = maxf(rough, bars * 2.0)
	lean = lerpf(lean, clampf(atan(speed * speed * route.curvature(here.road, here.s) / 9.81), -0.62, 0.62), 1.0 - exp(-6.0 * dt))
	var left := route.total(way) - progress
	var banked := place == "roubaix" or (indoors() and way != Tunnel.WAY_IN)
	var bank := deg_to_rad(game.STRAIGHT_BANK_DEG)
	if progress < 14.0 and banked and way != Route.WAY_HOME: lean = lerpf(-bank, lean, smoothstep(2.0, 14.0, progress))
	banked = (place == "roubaix" and way != Route.WAY_GENT) or (indoors() and way == Tunnel.WAY_IN)
	if left < 18.0 and banked: lean = lerpf(-bank, lean, smoothstep(0.0, 18.0, left))
	var bike: Node3D = game.bikes[0]
	var heading := global_basis * forward
	bike.position = to_global(p + Vector3.UP * (0.02 + shake + 0.08 * (1.0 - smoothstep(6.0, 24.0, minf(progress, left)) if not open_land() else 0.0)))
	bike.rotation = Vector3(-asin(clampf(forward.y, -0.4, 0.4)), atan2(heading.x, heading.z), lean + 0.006 * rough * sin(progress * 5.3))
	var visual := bike.get_child(0)
	visual.call("set_victory", false)
	visual.call("pedal", dt, 0.0 if speed < 0.3 else (85.0 if scene.demo else maxf(0.0, game.cadence)), scene.demo_power if scene.demo else game.setup_panel.ftp_page.measured)
	game.visual_rolls[0] = bike.rotation.z
	_follow_camera(dt, here, bike, rough)
	bike.visible = game.look_back_held or (game.camera_mode != 2 and look_side == 0)

func _spot(offset: float, across: float) -> Vector3:
	var at := clampf(progress + offset, 0.0, route.total(way) - 0.01)
	var here := route.locate(at, way)
	var p := route.at(here.road, here.s, across)
	# Before the first and after the last metre: straight on.
	p += route.direction(here.road, here.s) * (progress + offset - at)
	return to_global(p)

## What there is to see on this side of the road right now; {} when there is only landscape.
func _sight(side: int, here: Dictionary) -> Dictionary:
	if not is_instance_valid(world) or indoors(): return {}
	var me := route.at(here.road, here.s, lateral)
	var ahead := route.direction(here.road, here.s)
	var best := {}
	var nearest := INF
	for item in world.sights:
		var to: Vector3 = (item.at - me) * Vector3(1, 0, 1)
		if to.length() > minf(item.reach, nearest) or signf(route.right(here.road, here.s).dot(to)) != side: continue
		if absf(ahead.signed_angle_to(to, Vector3.UP)) > deg_to_rad(118.0): continue
		nearest = to.length()
		best = item
	return best

## Something to see on a side where you have not looked yet: the HUD points at it.
func glance(side: int) -> bool:
	if not outside or indoors() or game.look_back_held or look_side != 0 or not travelling.is_empty(): return false
	var found := _sight(side, route.locate(progress, way))
	return not found.is_empty() and not found.seen

## The first few rides: which buttons turn your head.
func _teach_looking() -> void:
	if look_side != 0 and look_told: records.data["looked"] = 3
	var quiet: float = 45.0 if not (place == "ardennes" and way in [Ardennes.WAY_BACK, Ardennes.WAY_VALLEY]) else route.valley_s + 60.0 # Out of the Vélodrome there are two signposts first.
	if int(records.data.get("looked", 0)) >= 3 or indoors() or progress < quiet or progress > quiet + maxf(speed, 4.0) * 6.0: return
	var fork := next_fork()
	if not fork.is_empty() and fork.s - progress < 200.0: return
	if not look_told: records.data["looked"] = int(records.data.get("looked", 0)) + 1
	look_told = true
	hud.hint(tr("TOUR_LOOK") % [look_button(-1), look_button(1)])

## Through your own eyes, to the left or to the right, for as long as the button is held.
## When there is something to see your head follows it.
func _look_aside(dt: float, here: Dictionary, bike: Node3D) -> void:
	var camera: Camera3D = game.camera
	var eye := bike.position + bike.global_basis.y.normalized() * 1.62 + global_basis * route.direction(here.road, here.s) * 0.28
	var yaw := deg_to_rad(76.0)
	var pitch := deg_to_rad(-2.0)
	var fov := 74.0
	var found := _sight(look_side, here)
	if not found.is_empty():
		found.seen = true
		var to: Vector3 = to_global(found.at) - eye
		var flat := Vector3(to.x, 0, to.z)
		yaw = clampf(absf((global_basis * route.direction(here.road, here.s)).signed_angle_to(flat, Vector3.UP)), deg_to_rad(14.0), deg_to_rad(125.0))
		pitch = clampf(atan2(to.y, flat.length()), deg_to_rad(-20.0), deg_to_rad(24.0))
		fov = remap(clampf(flat.length(), 9.0, 95.0), 9.0, 95.0, 66.0, 42.0)
	var ease := 1.0 - exp(-dt * 8.0)
	look_yaw = lerpf(look_yaw, yaw, ease)
	look_pitch = lerpf(look_pitch, pitch, ease)
	camera.fov = lerpf(camera.fov, fov, 1.0 - exp(-dt * 4.0))
	camera.global_position = eye
	var ahead := global_basis * route.direction(here.road, here.s)
	var flat_ahead := Vector3(ahead.x, 0, ahead.z).normalized()
	var toward := flat_ahead.rotated(Vector3.UP, -look_side * look_yaw)
	camera.look_at(eye + toward * cos(look_pitch) + Vector3.UP * sin(look_pitch))
	game.camera_roll = lerp_angle(game.camera_roll, 0.0, clampf(dt * 8.0, 0.0, 1.0))
	camera.rotate_object_local(Vector3.BACK, game.camera_roll)

## Which button turns your head; arrows on the handlebar, letters on the keyboard.
func look_button(side: int) -> String:
	if not scene.demo: return "←" if side < 0 else "→"
	return game.keyboard_mapping.caption(game._keyboard_profile(), "look_left" if side < 0 else "look_right")

## The four views of the track, lower and closer: a street has trees and banners.
func _follow_camera(dt: float, here: Dictionary, bike: Node3D, rough: float) -> void:
	var camera: Camera3D = game.camera
	var side: int = 0 if game.look_back_held else game.look_side
	if side != 0:
		if side != look_side: look_yaw = deg_to_rad(24.0) # A cut to your own eyes, and then the turn of your head.
		look_side = side
		_look_aside(dt, here, bike)
		return
	if look_side != 0: # Eyes back on the road.
		look_side = 0
		dt = 0.0
		camera.fov = 71.0
	var wanted: Vector3
	var target: Vector3
	var fov := 72.0
	var along := global_basis * route.direction(here.road, here.s)
	var jitter := Vector3.UP * 0.004 * rough * sin(progress * 11.0)
	# The passage under the track in Ghent is low.
	var low: float = tunnel.lowness(progress, way) if indoors() else 0.0
	if game.look_back_held:
		wanted = _spot(3.2, lateral) + Vector3.UP * lerpf(2.3, 1.85, low)
		target = _spot(-13.0, lateral * 0.6) + Vector3.UP * 1.1
		fov = 77.0
	elif game.camera_mode == 2:
		var up := bike.global_basis.y.normalized()
		wanted = bike.position + up * 1.60 + along * 0.35 + jitter * 1.6
		target = wanted + (global_basis * route.direction(here.road, here.s + 6.0)) * 18.0 - up * 0.13
		fov = 78.0
	elif game.camera_mode == 3:
		# On a narrow lane the crowd stands where this camera would be: closer and higher.
		var room := route.half_width(here.road, here.s) + 0.25
		var narrow := smoothstep(3.3, 2.5, room)
		wanted = _spot(lerpf(-0.4, -3.0, maxf(low, narrow * 0.7)), maxf(lateral - lerpf(4.6, 1.0, low), -maxf(room, 2.4) if narrow > 0.0 else -INF)) + Vector3.UP * (lerpf(1.9, 1.6, low) + 0.75 * narrow)
		target = bike.position + Vector3.UP * 1.05 + along * 0.5
		fov = 66.0
	else:
		var close: bool = game.camera_mode == 0
		wanted = _spot(-4.4 if close else lerpf(-7.6, -5.2, low), lateral * 0.75) + Vector3.UP * lerpf(2.2 if close else 3.1, 1.85, low) + jitter
		target = _spot(6.5 if close else 8.5, lateral * 0.85) + Vector3.UP * 1.15
		fov = 69.0 if close else 71.0
	var rate := 11.0 if game.look_back_held else (22.0 if game.camera_mode == 2 else 6.5)
	camera.global_position = camera.global_position.lerp(wanted, clampf(dt * rate, 0.0, 1.0)) if dt > 0.0 else wanted
	if indoors(): camera.global_position.y = minf(camera.global_position.y, tunnel.ceiling(camera.global_position))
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
			if place == "roubaix" and rival.progress > _next_line(_gate_line + 1.0) + game.LAP: # One lap later they turn off as well.
				rival.away = true
				rival.node.hide()
		var back := rival.progress - join_distance
		if back < 0.0: # Coming through the gate behind you.
			var spot := route.locate(maxf(0.0, route.total(way) + back), way)
			convoy._place(rival, spot.road, spot.s, dt, 1.0)
		else:
			_rival_on_track(rival, rival.progress, join_lane)
		rival.node.get_child(0).pedal(dt, clampf(rival.speed * 8.2, 0.0, 122.0), 620.0 if finale.get("sprint", false) else 200.0)
