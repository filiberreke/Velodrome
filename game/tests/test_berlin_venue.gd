extends SceneTree
## Berlin: measurements of the hall, the open stairs, who stands where, and the real game in it.
const Venues := preload("res://venues/venue_catalog.gd")
const Stairs := preload("res://venues/berlin/berlin_stairs.gd")
const Roof := preload("res://venues/berlin/berlin_roof.gd")
const Tour := preload("res://venues/roubaix/tour/tour_ride.gd")

class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
	func _ready() -> void:
		super._ready()
		set_physics_process(false)
		bridge_devices.set_process(false)
		bridge_devices.socket.close()
		bridge_devices.panel_root.hide()

var failures := 0

func check(value: bool, message: String) -> void:
	if value: return
	failures += 1
	push_error(message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	await process_frame
	check(game._use_venue("berlin"), "Berlin loads")
	var arena: Node3D = game.arena
	_track(arena)
	_hall(arena)
	_stairs(arena)
	_people(arena)
	_boxes(game, arena)
	_advertising(arena)
	_race(game)
	check(Tour.available("berlin", "free_ride", "") and not Tour.available("berlin", "take_lap", ""), "Only free training has a way out, see test_tour_velodrom.gd")
	game._reset()
	check(game._use_venue("velodrome") and game.find_children("BerlinArena", "Node3D", true, false).is_empty(), "Berlin is taken down again")
	game.free()
	await process_frame
	print("BERLIN_VENUE_OK" if failures == 0 else "BERLIN_VENUE_FAILED %d" % failures)
	quit(0 if failures == 0 else 1)

func _track(arena: Node3D) -> void:
	var widest := 0.0
	for i in 500: widest = maxf(widest, absf(arena.track.at(i * 0.5, 0.0).x))
	check(absf(widest * 2.0 - 44.0) < 1.0, "Inside of the track is as wide as in the fact sheet of the hall: 44 m")
	check(absf(rad_to_deg(arena.track.bank(Stairs.MIDDLE)) - 45.0) < 0.01, "The stairs lie in the middle of the steep bend")

func _hall(arena: Node3D) -> void:
	check(arena.seat_count > 5500 and arena.seat_count < 7500, "Seats: %d" % arena.seat_count)
	check(arena.official != null and arena.suite.voices.size() == 2, "Official and both presenters are there")
	var countries := {}
	for flag in arena.roof.get_children().filter(func(node): return node.has_meta("country")):
		countries[flag.get_meta("country")] = countries.get(flag.get_meta("country"), 0) + 1
		var bottom: float = flag.position.y - (flag.mesh as QuadMesh).size.y * 0.5
		check(bottom > 11.5 and flag.position.y < Roof.LOW, "Flags hang between the roof and the camera")
		check(absf(flag.position.x) < 19.0 and absf(flag.position.z) < 32.0, "Flags hang above the infield")
		check(is_equal_approx(flag.basis.determinant(), 1.0), "No flag is mirrored")
	check(countries.size() == Roof.Countries.size() and countries.values().all(func(count): return count == 2), "Every nation, readable from both sides")

func _stairs(arena: Node3D) -> void:
	var stairs: Node3D = arena.stairs
	check(stairs.PASSAGE_HALF * 2.0 >= 4.5 and stairs.CEILING - stairs.DEEP >= 2.7, "Passage is wide and high enough for riders and the race car")
	check(stairs.RAMP_TOP - stairs.edge(Stairs.MIDDLE, stairs.RAIL).z >= 20.0, "Room for a ramp in line with the passage")
	for node: Node3D in arena.infield.get_children(): # Bars, tents and the container stay beside it.
		if String(node.name) in ["Kurvenwurst", "ChassePatate", "Kopwerk", "BerlinRaceCar", "BerlinInterviews"]:
			check(absf(node.position.x) > 4.0 or node.position.z > stairs.RAMP_TOP + 10.0, "Free strip for the ramp: " + node.name)
	# The floor leaves the opening free, and nothing else covers it.
	var over := [Vector2(-3.0, stairs.top_z - 2.0), Vector2(3.0, stairs.top_z - 2.0)]
	for side in [-1.0, 1.0]:
		var p: Vector3 = stairs.edge(Stairs.MIDDLE + side * 15.0, -8.0)
		over.append(Vector2(p.x, p.z))
	for node: MeshInstance3D in arena.find_children("BerlinFloor*", "MeshInstance3D", true, false):
		var points: PackedVector3Array = node.mesh.get_faces()
		for i in range(0, points.size(), 3):
			for p: Vector2 in over:
				check(not Geometry2D.point_is_inside_triangle(p, Vector2(points[i].x, points[i].z), Vector2(points[i + 1].x, points[i + 1].z), Vector2(points[i + 2].x, points[i + 2].z)), "Open stairs under the floor")
	for p: Vector2 in over: check(stairs.covers(p), "The opening is known to the public")

func _people(arena: Node3D) -> void:
	var count := 0
	var crowds: Array = arena.infield.get_children().filter(func(node): return node.is_in_group("stadium_people") and node is MultiMeshInstance3D)
	for node: MultiMeshInstance3D in crowds:
		for i in node.multimesh.instance_count:
			var p: Vector3 = node.position + node.multimesh.get_instance_transform(i).origin
			count += 1
			if absf(p.y) > 0.02: check(p.z > 34.0 and p.y < 1.0, "Everybody but the DJ stands on the floor")
			var on_platform: bool = absf(p.x) < Stairs.PLATFORM_HALF and p.z > arena.stairs.top_z - Stairs.PLATFORM_LENGTH
			if arena.stairs.covers(Vector2(p.x, p.z), -0.5) and not on_platform: check(false, "Nobody floats above the stairs: %s" % p)
	check(count > 500 and arena.infield.spectator_count > 500, "A full infield: %d" % arena.infield.spectator_count)
	crowds = arena.get_children().filter(func(node): return node.is_in_group("stadium_people") and node is MultiMeshInstance3D)
	check(crowds.size() > 100, "Public in the stands, in small groups")
	for node: MultiMeshInstance3D in crowds:
		for i in node.multimesh.instance_count:
			var p: Vector3 = node.position + node.multimesh.get_instance_transform(i).origin
			if Vector2(p.x, p.z).length() > arena.WALL_R - 0.5 or p.y > 12.5: check(false, "Public sits inside the hall: %s" % p)

func _boxes(game: Game, arena: Node3D) -> void:
	check(arena.infield.cabins.size() == 12, "Twelve boxes")
	for rider in 24:
		var target: Vector3 = game._elimination_box_target(rider)
		var from: Vector3 = game._at(game._race_exit_distance(), 0.0)
		for corner: Vector3 in game._venue_exit_waypoints(rider, target):
			for k in 20: # Not through a box, a bench or a mechanic.
				var p := from.lerp(corner, k / 19.0)
				for box in arena.infield.cabins:
					var local: Vector3 = box.to_local(p)
					check(absf(local.x) > 1.3 or absf(local.z) > 1.25, "Way to the box is free")
				check(not (p.x < -17.4 and absf(p.z) > 1.7), "Way to the box keeps clear of the benches")
			from = corner
		check(from.is_equal_approx(target), "The way ends at the box")

func _advertising(arena: Node3D) -> void:
	var seen := {}
	for node: GeometryInstance3D in arena.find_children("*", "GeometryInstance3D", true, false):
		var paint := node.material_override
		var texture: Texture2D = null
		if paint is ShaderMaterial: texture = paint.get_shader_parameter("poster") as Texture2D
		elif paint is StandardMaterial3D: texture = paint.albedo_texture
		if texture != null: seen[texture.resource_path.get_file()] = true
	check(seen.keys().all(func(title: String) -> bool: return not title.begins_with("eerlijke-stefs")), "Chosen by Tim: no Eerlijke Stef's in Berlin")
	for title in ["wielerprono-boarding.png", "sechs-tage-berlin-magenta.png", "velodrome-boarding-rood.png"]: check(seen.has(title), "On the boards: " + title)

func _race(game: Game) -> void:
	var menu = game.setup_panel
	menu.select_mode(0)
	menu.select_venue("berlin")
	game._confirm_start()
	check(game.venue.id == "berlin" and is_equal_approx(game.LAP, 250.0), "A race starts in Berlin")
	var intro = game.broadcast_intro
	var last := Vector3.INF
	for i in 520: # The flight stays in the air and never jumps, apart from the cut after the presenter.
		var time: float = intro.WELCOME_END + 0.05 + i * (intro.duration - intro.WELCOME_END - 0.1) / 519.0
		var pose: Dictionary = intro._berlin_sample(time)
		var p: Vector3 = pose.position
		check(p.y > 2.0 and p.y < 13.0 and Vector2(p.x, p.z).length() < 60.0, "Flight stays in the hall: %s" % p)
		check(last == Vector3.INF or last.distance_to(p) < 1.2, "Smooth flight at %.1f s" % time)
		check(p.distance_to(pose.target) > 1.0, "Looking somewhere")
		last = p
	intro.finish()
	game._begin_riding()
	game.arena.set_ranking(game.distances)
	check(game.arena._standings[0].text.begins_with("1   "), "The big screen shows the standing")
	game.setup_panel.hide()
	game._reset()
