extends SceneTree
## The public along the roads dresses for the weather: coats and umbrellas, hats and scarves.
const Crowd := preload("res://crowd_kit.gd")
const Kit := preload("res://venues/roubaix/tour/tour_kit.gd")
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", what)

func _initialize() -> void: call_deferred("run")

func marked(mesh: Mesh) -> bool:
	return Array(mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]).any(func(uv: Vector2) -> bool: return uv.y > 0.7)

func meshes(root: Node) -> Array:
	return root.get_children().filter(func(n: Node) -> bool: return n is MultiMeshInstance3D).map(func(n: MultiMeshInstance3D) -> Mesh: return n.multimesh.mesh)

func run() -> void:
	var crowd := Crowd.new()
	for pose in Crowd.STANDING + Crowd.RAIL:
		for lod in 2:
			var dry := crowd.mesh(pose, lod)
			for weather in ["rain", "snow"]:
				var mesh := crowd.wrap_mesh("%s_%s_lod%d" % [pose, weather, lod])
				check(mesh != null, "%s has clothes for %s" % [pose, weather])
				check(absf(mesh.get_aabb().position.y - dry.get_aabb().position.y) < 0.03, "%s stands on the ground in %s" % [pose, weather])
				check(marked(mesh) == (weather == "rain" and pose in Crowd.UMBRELLAS), "%s: umbrella only in the rain, and the distance knows about it" % pose)

	var world := Kit.new()
	root.add_child(world)
	world.crowd = crowd
	crowd.outdoors = true
	var group := {}
	for i in Crowd.STANDING.size(): Crowd.add_to_group(group, Crowd.STANDING[i], Transform3D(Basis.IDENTITY, Vector3(i, 0, 1)), crowd.random_look(world.rng))
	world._emit(group)
	var summer := meshes(world)
	world.dress("snow")
	var winter := meshes(world)
	check(range(summer.size()).all(func(i: int) -> bool: return summer[i] != winter[i]), "Everybody changes for the snow, near and far")
	check(float(crowd.material.get_shader_parameter("snowfall")) == 1.0, "Snow on hats and shoulders")
	world._emit(group)
	check(meshes(world).slice(winter.size()) == winter, "Whoever comes later is dressed for the snow as well")
	var before := meshes(world).size()
	world._emit(group, true)
	check(meshes(world).slice(before) == summer, "Under a roof nobody changes")
	world.dress("rain")
	check(meshes(world)[0] != winter[0] and meshes(world).slice(before) == summer, "Coats in the rain, but not inside")
	world.dress("")
	check(meshes(world).slice(0, summer.size()) == summer, "Dry again: back to summer clothes")

	for item in [["res://assets/people/journaliste_regenboog.glb", 1], ["res://assets/roubaix_tour/lotte_fan.glb", 1], ["res://assets/people/pizza_vrienden_statafel.glb", 2], ["res://assets/people/supporter_wout.glb", 2], ["res://assets/people/journalist_grijs.glb", 1]]:
		var figure := world._figure("Test", load(item[0]), Transform3D.IDENTITY, 90.0)
		var pieces := func() -> int: return figure.find_children("*", "MultiMeshInstance3D", true, false).size()
		check(pieces.call() == 0, "%s: summer clothes when it is dry" % item[0])
		for weather in ["rain", "snow"]:
			world.dress(weather)
			check(pieces.call() >= item[1] and pieces.call() <= item[1] * 2, "%s is dressed for %s" % [item[0], weather])
		world.dress("")
		check(pieces.call() == 0, "%s: back to summer clothes" % item[0])
	world.free()
	print("Tour weather tests failures=", failures)
	quit(1 if failures else 0)
