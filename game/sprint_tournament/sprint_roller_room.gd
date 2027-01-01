extends Node3D
## A controlled one-frame set built from the same rider, box and roller assets.

const Build := preload("res://venues/gent/gent_build.gd")
const CAMERA_HEIGHT := 1.98
const SCREEN_CENTER := Vector3(0, 2.71, 2.68)
const SCREEN_SIZE := Vector2(3.30, 3.30 * 9.0 / 16.0)
const SCREEN_FRONT := -0.07

var camera: Camera3D

func build(venue_id: String, snapshot: Dictionary) -> void:
	var kit := Build.new()
	var colours: Array = {
		"gent": ["556863", "a5a393", "3e4845"],
		"velodrome": ["315979", "a5b2b7", "384a55"],
		"roubaix": ["496472", "b6ad98", "575c57"],
		"berlin": ["8a1550", "a9acab", "3a3d40"],
	}.get(venue_id, ["315979", "a5b2b7", "384a55"])
	kit.box("Floor", Vector3(0, -0.05, 2.5), Vector3(14, 0.10, 11), kit.mat(colours[2]), self)
	kit.box("BackWall", Vector3(0, 2.2, 5.75), Vector3(14, 4.4, 0.16), kit.mat(colours[1]), self)
	kit.box("WallSkirting", Vector3(0, 0.52, 5.64), Vector3(14, 1.04, 0.09), kit.mat(colours[0]), self)
	for x in [-5.0, -2.0, 2.0, 5.0]:
		kit.box("WallUpright", Vector3(x, 2.2, 5.60), Vector3(0.10, 4.4, 0.14), kit.mat("495761", 0.5), self)
	kit.box("LightRail", Vector3(0, 4.04, 4.6), Vector3(9.0, 0.11, 0.26), kit.mat("d9e8e9", 0.5, 0.35), self)
	_build_box(venue_id, snapshot.country, -3.50)
	_build_box(venue_id, snapshot.country, 3.50)

	kit.box("RollerBase", Vector3(0, 0.07, 0), Vector3(0.9, 0.10, 1.95), kit.mat("263845"), self)
	for z in [-0.62, -0.37, 0.64]:
		kit.box("Roller", Vector3(0, 0.13, z), Vector3(0.76, 0.12, 0.13), kit.mat("798c95"), self)
	var avatar := preload("res://rider_visual.gd").new()
	avatar.set_meta("jersey_config", snapshot.jersey)
	avatar.set_meta("body_shapes", snapshot.morphs)
	avatar.set_meta("category", snapshot.category)
	avatar.position.y = 0.12
	add_child(avatar)
	avatar.pedal(0.1, 50.0, 70.0)

	kit.box("EuromaxFrame", SCREEN_CENTER, Vector3(SCREEN_SIZE.x + 0.15, SCREEN_SIZE.y + 0.15, 0.13), kit.mat("182533", 0.42), self)
	for x in [-0.88, 0.88]:
		kit.box("TVStand", Vector3(x, 0.94, SCREEN_CENTER.z + 0.12), Vector3(0.10, 1.88, 0.13), kit.mat("293844"), self)
		kit.box("TVFoot", Vector3(x, 0.055, SCREEN_CENTER.z + 0.12), Vector3(0.22, 0.11, 0.85), kit.mat("293844"), self)
	kit.free()

	var ambient := WorldEnvironment.new()
	ambient.environment = Environment.new()
	ambient.environment.background_mode = Environment.BG_COLOR
	ambient.environment.background_color = Color("101829")
	ambient.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambient.environment.ambient_light_color = Color("e1e9f2")
	ambient.environment.ambient_light_energy = 0.80
	add_child(ambient)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, -32, 0)
	light.light_energy = 0.9
	add_child(light)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 3.9, 1.65)
	fill.omni_range = 7.0
	fill.light_energy = 1.25
	add_child(fill)

	camera = Camera3D.new()
	add_child(camera)
	camera.fov = 43.0
	camera.position = Vector3(0, CAMERA_HEIGHT, -2.42)
	# Straight onto the screen so the viewport fits the bezel as a rectangle.
	camera.look_at(Vector3(0, CAMERA_HEIGHT, SCREEN_CENTER.z))
	camera.make_current()

func _build_box(venue_id: String, country: String, x: float) -> void:
	var box: Node3D
	if venue_id == "gent":
		box = preload("res://venues/gent/gent_rider_box.gd").new()
	else:
		box = preload("res://rennersboxen/rider_box.gd").new()
	box.country = country
	box.visual_seed = 31 if x < 0.0 else 47
	box.include_barriers = false
	box.position = Vector3(x, 0, 4.10)
	box.rotation.y = PI
	add_child(box)

func screen_rect(dimensions: Vector2) -> Rect2:
	var upper_left := SCREEN_CENTER + Vector3(SCREEN_SIZE.x * 0.5, SCREEN_SIZE.y * 0.5, SCREEN_FRONT)
	var lower_right := SCREEN_CENTER + Vector3(-SCREEN_SIZE.x * 0.5, -SCREEN_SIZE.y * 0.5, SCREEN_FRONT)
	var first := camera.unproject_position(to_global(upper_left)) / dimensions
	var last := camera.unproject_position(to_global(lower_right)) / dimensions
	return Rect2(first, last - first).abs()
