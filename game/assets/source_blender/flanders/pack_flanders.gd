extends SceneTree
## godot --headless --path game -s res://assets/source_blender/flanders/pack_flanders.gd -- <flanders.json>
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
	for i in range(0, raw.canal.size(), 2): data.canal.append(Vector2(raw.canal[i], raw.canal[i + 1]))
	data.canal_y = raw.canal_y
	data.timed = PackedStringArray(raw.timed)
	for i in raw.tree_road.size():
		data.trees.append_array(PackedFloat32Array([raw.trees[i * 3], raw.trees[i * 3 + 1], raw.trees[i * 3 + 2], raw.tree_road[i], raw.tree_s[i]]))
	for road in raw.roads:
		var points := PackedVector2Array()
		for i in road.x.size(): points.append(Vector2(road.x[i], road.z[i]))
		data.roads.append({"points": points, "heights": PackedFloat32Array(road.y), "limits": PackedFloat32Array(road.limit), "sections": road.sections})
	print("saved ", error_string(ResourceSaver.save(data, "res://assets/flanders/flanders.res", ResourceSaver.FLAG_COMPRESS)))
	quit()
