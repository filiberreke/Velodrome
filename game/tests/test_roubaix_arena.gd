extends SceneTree
## Roubaix stays light and closed: no hidden crowds, no gaps between detail levels.
var failures := 0

func check(ok: bool, label: String) -> void:
	if ok: return
	failures += 1
	push_error(label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await process_frame
	check(game._use_venue("roubaix"), "Roubaix loads")
	await process_frame
	var arena: Node3D = game.arena
	check(arena.find_children("BendSpectators*", "", true, false).is_empty(), "No crowd behind the bends")
	check(arena.find_child("TrackRimWall", true, false) != null, "Track has an outer wall")
	var levels := {}
	for node: MultiMeshInstance3D in arena.find_children("*", "MultiMeshInstance3D", true, false):
		if node.visibility_range_begin <= 0.0 and node.visibility_range_end <= 0.0: continue
		check(node.visibility_range_begin_margin == 0.0 and node.visibility_range_end_margin == 0.0, "Camera cuts never leave a cell empty")
		var middle: Vector3 = (node.global_transform * node.custom_aabb).get_center().snapped(Vector3.ONE * 0.05)
		if not levels.has(middle): levels[middle] = {}
		var span := Vector2(node.visibility_range_begin, node.visibility_range_end)
		levels[middle][span] = int(levels[middle].get(span, 0)) + node.multimesh.instance_count
	check(levels.size() > 30, "Crowd is split into cells")
	for middle in levels:
		var spans: Array = levels[middle].keys()
		spans.sort()
		var reach := 0.0
		for span: Vector2 in spans:
			check(span.x == reach, "Detail levels connect")
			reach = span.y
			check(levels[middle][span] == levels[middle][spans[0]], "Every level shows the same number of people")
		check(reach == 0.0, "Farthest level has no limit")
	print("test_roubaix_arena: %d cells, %d failures" % [levels.size(), failures])
	quit(1 if failures else 0)
