extends RefCounted
const Style := preload("res://menu_theme.gd")

static func derny(owner_node: Node) -> Texture2D:
	return _render(owner_node, preload("res://derny_visual.gd").new(), 3.2, Vector3(4.8, 2.0, 3.5), Vector3(0, .9, 0))

## Heavy stayer motorbike with roller: longer, so a wider frame centred behind the origin.
static func stayer(owner_node: Node) -> Texture2D:
	return _render(owner_node, preload("res://stayer_visual.gd").new(), 3.9, Vector3(4.8, 2.1, 3.2), Vector3(0, .85, -.3))

static func _render(owner_node: Node, visual: Node3D, frame: float, eye: Vector3, target: Vector3) -> Texture2D:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(480, 300)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.msaa_3d = Viewport.MSAA_2X
	owner_node.add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Style.PALE
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_energy = .8
	world.add_child(sky)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -25, 0)
	world.add_child(light)
	world.add_child(visual)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = frame
	camera.position = eye
	camera.look_at(target)
	camera.current = true
	return viewport.get_texture()
