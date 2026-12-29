extends SceneTree
## The banners of the winners hang in the street, not in a house and not over the road.
const Route := preload("res://venues/roubaix/tour/tour_route.gd")
const World := preload("res://venues/roubaix/tour/tour_world.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	for density in [0.2, 0.6, 1.0]: await _town(density) # Another crowd, other houses.
	print("TOUR_BANNERS failures=%d" % failures)
	quit(1 if failures else 0)

func _town(density: float) -> void:
	var town = World.new()
	town.prepare(Route.new(0.0, deg_to_rad(13.0)), preload("res://crowd_kit.gd").new(), density, true)
	town.plan()
	root.add_child(town)
	while not town.work(20.0): await process_frame
	var riders: Array[Vector3] = [] # The side street of the cars may pass below a cloth.
	for i in int(town.route.roads[Route.CITY].length / 2.0): riders.append(town.route.at(Route.CITY, i * 2.0, 0.0))
	var walls := {} # Cells of 16 m, so that every cloth only meets the walls around it.
	for node in town.get_children():
		if not node is MeshInstance3D or not node.name.ends_with(" facades"): continue
		var faces: PackedVector3Array = node.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var middle := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0
			var key := Vector2i(floori(middle.x / 16.0), floori(middle.z / 16.0))
			if not walls.has(key): walls[key] = []
			walls[key].append([node.transform * faces[i], node.transform * faces[i + 1], node.transform * faces[i + 2]])
	var clothes := 0
	for node in town.get_children():
		if not node is MeshInstance3D or not node.name.begins_with("Winner ") or not node.name.ends_with(" winners"): continue
		clothes += 1
		var hidden := false
		var over := false
		var faces: PackedVector3Array = node.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			for edge in 3:
				var a: Vector3 = faces[i + edge]
				var b: Vector3 = faces[i + (edge + 1) % 3]
				var key := Vector2i(floori(a.x / 16.0), floori(a.z / 16.0))
				for x in range(-1, 2):
					for y in range(-1, 2):
						for wall in walls.get(key + Vector2i(x, y), []):
							if not hidden and Geometry3D.segment_intersects_triangle(a, b, wall[0], wall[1], wall[2]) != null: hidden = true
			var p: Vector3 = faces[i]
			if p.y < 4.5 and riders.any(func(q: Vector3) -> bool: return Vector2(q.x - p.x, q.z - p.z).length() < 2.6): over = true
		check(not over, "%s hangs over the road" % node.name)
		check(not hidden, "%s disappears into a house (crowd %.1f)" % [node.name, density])
	check(clothes == World.WINNER_COUNT, "Every winner has a banner (%d)" % clothes)
	check(town.winner_place(World.LATEST).x < town.route.roads[Route.CITY].corners[16] - 10.0, "You ride under the last winner before the bend to the track")
	town.queue_free()
	await process_frame
