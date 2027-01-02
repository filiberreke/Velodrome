extends SceneTree
## godot --headless --path game -s res://assets/source_blender/ardennes/pack_ardennes.gd -- <flanders.json>
func _initialize() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var data := preload("res://venues/flanders/flanders_data.gd").new()
	data.origin = Vector2(raw.x0, raw.z0)
	data.columns = int(raw.nx)
	data.grid = raw.grid
	data.land = PackedFloat32Array(raw.land)
	data.size = Vector2(raw.size[0], raw.size[1])
	data.water_y = raw.water_y
	data.bridge = Vector3(raw.bridge[0], raw.bridge[1], raw.bridge[2])
	data.timed = PackedStringArray(raw.timed)
	data.marks = raw.marks
	for i in raw.tree_road.size():
		data.trees.append_array(PackedFloat32Array([raw.trees[i * 3], raw.trees[i * 3 + 1], raw.trees[i * 3 + 2], raw.tree_road[i], raw.tree_s[i]]))
	data.forest = PackedByteArray(raw.forest)
	for river in raw.rivers:
		var course := PackedVector3Array()
		for i in river.x.size(): course.append(Vector3(river.x[i], river.y[i], river.z[i]))
		data.rivers.append({"road": int(river.road), "course": course, "white": PackedFloat32Array(river.white), "wide": PackedFloat32Array(river.wide), "open": PackedByteArray(river.open)})
	for road in raw.roads:
		var points := PackedVector2Array()
		for i in road.x.size(): points.append(Vector2(road.x[i], road.z[i]))
		data.roads.append({"points": points, "heights": PackedFloat32Array(road.y), "limits": PackedFloat32Array(road.limit), "sections": road.sections, "left": PackedFloat32Array(road.left), "right": PackedFloat32Array(road.right), "lie": [PackedByteArray(road.lie[0]), PackedByteArray(road.lie[1])]})
	print("saved ", error_string(ResourceSaver.save(data, "res://assets/ardennes/ardennes.res", ResourceSaver.FLAG_COMPRESS)))
	quit()
