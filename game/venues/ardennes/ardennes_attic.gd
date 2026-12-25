extends Node3D
## A house on the slope below the Rosier: its attic lies level with the road, and behind the
## big lit window somebody is riding on his own bike. On his screen: this very race, live.
const TIM := preload("res://assets/ardennes/tim.glb")
const FLOOR := 0.30
const RIDGE := 5.9
const HALF := 4.6 ## Half the width of the gable, at the height of the floor.
const SCREEN_LAYER := 1 << 19 ## Not seen by the camera that films for the screen.
const WATCH_FROM := 80.0
const FRAME_S := 0.13 ## The picture on the wall: seven or eight times a second.
var ready_ := false
var world: Node3D
var road_s := 0.0
var tim: Node3D
var body: MeshInstance3D
var head: Node3D
var crank: Node3D
var pedals: Array[Node3D] = []
var keys := PackedInt32Array()
var wave_key := -1
var turn := 0.0
var clock := 0.0
var film: SubViewport
var film_camera: Camera3D
var film_text: Label
var next_frame := 0.0
var light: OmniLight3D
var near := false
var greeted := false

func build(owner_world: Node3D) -> void:
	world = owner_world
	name = "Attic"
	road_s = world.hills.data.marks.attic
	var route = world.route
	var pose: Transform3D = world.frame(0, road_s, -(route.half_width(0, road_s) + 3.0))
	var z: Vector3 = route.right(0, road_s)
	transform = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), pose.origin)
	_house()
	_room()
	_rider()
	_screen()
	light = OmniLight3D.new()
	light.name = "AtticLight"
	light.position = Vector3(0.2, 3.5, -1.4)
	light.light_color = Color("ffd9a0")
	light.light_energy = 1.5
	light.omni_range = 11.0
	light.omni_attenuation = 0.8
	light.light_specular = 0.1
	light.distance_fade_enabled = true
	light.distance_fade_begin = 110.0
	light.distance_fade_length = 30.0
	add_child(light)
	ready_ = true

func _add(out, material: String, title: String, view := 420.0) -> void:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = out.mesh()
	node.material_override = world.paint(material)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = view
	add_child(node)

func _at(x: float, y: float, z: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(x, y, z))

## Half the width of the gable at this height.
func _wide(y: float) -> float: return HALF * (RIDGE - y) / (RIDGE - FLOOR)

func _house() -> void:
	var out = world.Batch.new()
	var stone := Color("9d9588")
	var wood := Color("6b4a32")
	var slate := Color("454c56")
	var back := -9.0
	# Two floors of stone go down along the slope, with lit windows.
	out.block(_at(0, -9.0, back * 0.5), Vector3(HALF * 2.0, 9.0 + FLOOR - 0.12, -back), stone)
	for row in 5:
		for i in 9: if (row + i) % 2: out.block(_at(-4.1 + i * 1.02, -3.4 + row * 0.72, 0.0), Vector3(0.92, 0.62, 0.05), stone.darkened(0.05 + 0.03 * (i % 3)))
	for x in [-2.9, 0.0, 2.9]:
		out.block(_at(x, -2.35, 0.02), Vector3(1.3, 1.65, 0.08), Color("d9d0bc"))
		out.quad(Vector3(x - 0.5, -2.2, 0.08), Vector3(x + 0.5, -2.2, 0.08), Vector3(x + 0.5, -0.85, 0.08), Vector3(x - 0.5, -0.85, 0.08), Vector3.BACK, Color("f0ce82"))
	# Roof with a wide overhang.
	for side in [-1.0, 1.0]:
		var foot := Vector3(side * (HALF + 0.75), FLOOR - 0.62, 0.95)
		var top := Vector3(0, RIDGE + 0.30, 0.95)
		var deep := Vector3(0, 0, back - 1.6)
		out.quad(foot, top, top + deep, foot + deep, Vector3(side, 0.8, 0), slate)
		out.quad(foot - Vector3(0, 0.16, 0), top - Vector3(0, 0.2, 0), top - Vector3(0, 0.2, 0) + deep, foot - Vector3(0, 0.16, 0) + deep, Vector3(-side, -0.8, 0), wood)
		out.bar(foot - Vector3(0, 0.08, 0), top - Vector3(0, 0.1, 0), 0.26, wood)
		# What is left of the wall around the window.
		var a := Vector3(side * HALF, FLOOR, 0)
		var b := Vector3(0, RIDGE, 0)
		out.quad(a, b, b - Vector3(0, 0.55, 0), a - Vector3(side * 0.44, 0, 0), Vector3.BACK, Color("e9e2d2"))
		out.quad(a - Vector3(side * 0.44, 0, 0), b - Vector3(0, 0.55, 0), b - Vector3(0, 0.55, 0.3), a - Vector3(side * 0.44, 0, 0.3), Vector3(-side, -0.6, 0), Color("d4ccba"))
	out.triangle(Vector3(-HALF, FLOOR, back), Vector3(HALF, FLOOR, back), Vector3(0, RIDGE, back), Vector3.FORWARD, stone)
	out.block(_at(1.7, 3.4, -5.6), Vector3(0.9, 3.8, 0.9), Color("7d5a4a"))
	# Timber of the window; nothing in front of the man.
	for x in [-2.55, 2.75]: out.bar(Vector3(x, FLOOR, 0.02), Vector3(x, RIDGE - (absf(x) / HALF) * (RIDGE - FLOOR) - 0.5, 0.02), 0.11, wood)
	out.bar(Vector3(-_wide(3.55) + 0.4, 3.55, 0.02), Vector3(_wide(3.55) - 0.4, 3.55, 0.02), 0.11, wood)
	out.block(_at(0, FLOOR - 0.16, 0.08), Vector3(HALF * 2.0 - 0.6, 0.18, 0.34), Color("d9d0bc"))
	# A fence, for whoever would rather look than steer.
	for i in 10:
		var u := -11.0 + i * 2.44
		var foot := Vector3(u, 0, 1.9)
		out.bar(foot - Vector3(0, 0.6, 0), foot + Vector3(0, 0.62, 0), 0.10, wood)
		if i < 9: out.bar(foot + Vector3(0, 0.5, 0), foot + Vector3(2.44, 0.5, 0), 0.07, wood.lightened(0.1))
	_add(out, "plain", "House")
	for line in [["CHEZ TIM", Vector3(-3.55, -0.62, 0.12), 60, 0.0050], ["2e étage · la porte est ouverte", Vector3(-3.55, -0.87, 0.12), 30, 0.0036]]:
		_label(line[0], line[1], line[2], line[3], Color("3a2c22"))

func _label(text: String, place: Vector3, size: int, pixel: float, ink: Color, yaw := 0.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
	label.font_size = size
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = ink
	label.double_sided = false
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.position = place
	label.rotation.y = yaw
	label.visibility_range_end = 70.0
	add_child(label)
	return label

func _room() -> void:
	var out = world.Batch.new()
	var deep := -5.4
	var plaster := Color("efe4cd")
	for i in 9: out.quad(Vector3(-HALF, FLOOR, -i * 0.6), Vector3(HALF, FLOOR, -i * 0.6), Vector3(HALF, FLOOR, -(i + 1) * 0.6), Vector3(-HALF, FLOOR, -(i + 1) * 0.6), Vector3.UP, Color("b98a58").darkened(0.07 * (i % 3)))
	out.triangle(Vector3(-HALF, FLOOR, deep), Vector3(HALF, FLOOR, deep), Vector3(0, RIDGE, deep), Vector3.BACK, plaster)
	for side in [-1.0, 1.0]:
		out.quad(Vector3(side * HALF, FLOOR, -0.1), Vector3(0, RIDGE, -0.1), Vector3(0, RIDGE, deep), Vector3(side * HALF, FLOOR, deep), Vector3(-side, -0.8, 0), Color("d9b98a"))
		for k in 3: # Rafters.
			var z := -0.9 - k * 1.8
			out.bar(Vector3(side * (HALF - 0.1), FLOOR, z), Vector3(side * 0.06, RIDGE - 0.12, z), 0.16, Color("8a5f3a"))
	for z in [-0.9, -2.7, -4.5]: out.bar(Vector3(-1.75, 3.75, z), Vector3(1.75, 3.75, z), 0.14, Color("8a5f3a"))
	# Desk with a second screen full of code, and what keeps a developer alive.
	out.block(_at(-2.7, FLOOR + 0.70, -4.7), Vector3(1.9, 0.06, 0.8), Color("8a5f3a"))
	for x in [-3.55, -1.85]: out.block(_at(x, FLOOR, -4.7), Vector3(0.07, 0.70, 0.7), Color("8a5f3a"))
	out.block(_at(-2.7, FLOOR + 0.98, -4.95), Vector3(1.05, 0.62, 0.05), Color("17181b"))
	out.block(_at(-2.7, FLOOR + 0.76, -4.95), Vector3(0.1, 0.24, 0.05), Color("17181b"))
	out.block(_at(-2.05, FLOOR + 0.76, -4.55), Vector3(0.09, 0.11, 0.09), Color("0062c5"))
	# Fan, plant, shelf with a cup of his own.
	out.block(_at(2.0, FLOOR, -0.75), Vector3(0.34, 0.05, 0.34), Color("2c3036"))
	out.bar(Vector3(2.0, FLOOR, -0.75), Vector3(2.0, FLOOR + 0.62, -0.75), 0.04, Color("2c3036"))
	out.block(Transform3D(Basis(Vector3.UP, -0.9), Vector3(2.0, FLOOR + 0.56, -0.75)), Vector3(0.10, 0.44, 0.44), Color("7d868c"))
	out.block(_at(-3.6, FLOOR, -1.0), Vector3(0.36, 0.36, 0.36), Color("c26a42"))
	for k in 9: out.triangle(Vector3(-3.6, FLOOR + 0.34, -1.0), Vector3(-3.6 + cos(k * 0.7) * 0.34, FLOOR + 0.85 + 0.12 * (k % 3), -1.0 + sin(k * 0.7) * 0.34), Vector3(-3.6 + cos(k * 0.7 + 0.5) * 0.42, FLOOR + 0.62, -1.0 + sin(k * 0.7 + 0.5) * 0.42), Vector3(0, 0.3, 1), Color("3f8a4a").lightened(0.05 * (k % 3)))
	out.block(_at(1.15, FLOOR + 2.25, -5.25), Vector3(1.5, 0.05, 0.26), Color("8a5f3a"))
	for k in 3: out.block(_at(0.7 + k * 0.42, FLOOR + 2.30, -5.22), Vector3(0.12, 0.20 + 0.07 * k, 0.12), Color("e8b53a"))
	_add(out, "indoor", "Room", 260.0)
	var code := ""
	for line in ["func _process(delta):", "    if stadium.open:", "        ride(watts * 1.02)", "    # nog 1 klein dingske", "    if snow: add(boar)"]: code += line + "\n"
	var text := _label(code, Vector3(-3.17, FLOOR + 1.30, -4.90), 32, 0.0021, Color("8fe0a8"))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	text.font = ThemeDB.fallback_font
	for item in [["res://assets/branding/tour_d_ambiance.png", Vector3(-0.75, FLOOR + 2.75, deep + 0.03), 1.25], ["res://assets/branding/velodrome_wordmark.png", Vector3(0.05, FLOOR + 1.62, deep + 0.03), 2.3]]:
		var art: Texture2D = load(item[0])
		var poster := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(item[2], item[2] * art.get_height() / art.get_width())
		var skin := StandardMaterial3D.new()
		skin.albedo_texture = art
		skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		skin.alpha_scissor_threshold = 0.4
		quad.material = skin
		poster.mesh = quad
		poster.position = item[1]
		poster.visibility_range_end = 120.0
		add_child(poster)

func _rider() -> void:
	tim = TIM.instantiate() as Node3D
	tim.name = "Tim"
	tim.position = Vector3(-0.55, FLOOR, -1.75)
	tim.rotation.y = PI * 0.5 # In the direction of the race; his waving hand is on your side.
	add_child(tim)
	body = tim.find_child("Tim", true, false) as MeshInstance3D
	head = tim.find_child("TimHoofd", true, false) as Node3D
	crank = tim.find_child("Crank", true, false) as Node3D
	for title in ["PedaalL", "PedaalR"]: pedals.append(tim.find_child(title, true, false) as Node3D)
	for k in range(1, 8): keys.append(body.find_blend_shape_by_name("Trap%d" % k))
	wave_key = body.find_blend_shape_by_name("Zwaai")
	for part: GeometryInstance3D in tim.find_children("*", "GeometryInstance3D", true, false):
		part.visibility_range_end = 150.0
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _screen() -> void:
	film = SubViewport.new()
	film.name = "Film"
	film.size = Vector2i(384, 216)
	film.render_target_update_mode = SubViewport.UPDATE_DISABLED
	film.msaa_3d = Viewport.MSAA_DISABLED
	film_camera = Camera3D.new()
	film_camera.fov = 52.0
	film_camera.near = 0.15
	film_camera.far = 220.0
	film_camera.cull_mask = 0xFFFFF & ~SCREEN_LAYER & ~2 # Without itself, and without name tags.
	film.add_child(film_camera)
	var bar := ColorRect.new()
	bar.color = Color(0.05, 0.13, 0.26, 0.86)
	bar.position = Vector2(0, 178)
	bar.size = Vector2(384, 38)
	film.add_child(bar)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/branding/velodrome_wordmark.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.position = Vector2(8, 8)
	logo.size = Vector2(120, 40)
	film.add_child(logo)
	film_text = Label.new()
	film_text.position = Vector2(12, 181)
	film_text.add_theme_font_size_override("font_size", 22)
	film_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	film.add_child(film_text)
	add_child(film)
	var facing := Vector3(-0.72, 0, 0.69).normalized() # Towards him, and a little towards you.
	var stand := Transform3D(Basis(Vector3.UP.cross(facing), Vector3.UP, facing), Vector3(1.95, FLOOR, -2.75))
	var out = world.Batch.new()
	out.block(stand * _at(0, 0.62, -0.06), Vector3(2.42, 1.44, 0.07), Color("121417"))
	for x in [-0.7, 0.7]: out.bar(stand * Vector3(x, 0, -0.06), stand * Vector3(x, 0.7, -0.06), 0.07, Color("121417"))
	out.block(stand * _at(0, 0, -0.06), Vector3(1.7, 0.05, 0.5), Color("121417"))
	_add(out, "indoor", "Television", 200.0)
	var picture := MeshInstance3D.new()
	picture.name = "Picture"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.32, 1.305)
	picture.mesh = quad
	picture.layers = SCREEN_LAYER
	picture.transform = stand * _at(0, 1.34, -0.015)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_texture = film.get_texture()
	picture.material_override = glow
	picture.visibility_range_end = 140.0
	picture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(picture)

func animate(dt: float, ride: Node) -> void:
	var here: Dictionary = ride.route.locate(ride.progress, ride.way)
	var ahead: float = road_s - here.s if here.road == 0 else (road_s - ride.route.join_s + ride.route.roads[2].length - here.s if here.road == 2 else INF)
	near = ahead < WATCH_FROM and ahead > -22.0
	light.visible = ahead < 170.0 and ahead > -60.0
	if not near:
		film.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	clock += dt
	# 88 turns a minute, a little faster when somebody is watching.
	turn = fposmod(turn + dt * TAU * (1.62 if ahead < 25.0 else 1.42), TAU)
	var step := turn / (PI * 0.25)
	for k in 7: body.set_blend_shape_value(keys[k], clampf(1.0 - absf(fposmod(step - (k + 1) + 4.0, 8.0) - 4.0), 0.0, 1.0))
	crank.rotation.x = turn
	for i in 2:
		var a := turn + PI * i
		pedals[i].position = Vector3(0.17 if i == 0 else -0.17, 0.30 + cos(a) * 0.168, 0.02 + sin(a) * 0.168)
	var greeting := smoothstep(44.0, 30.0, ahead)
	body.set_blend_shape_value(wave_key, greeting * (0.5 + 0.5 * sin(clock * 8.5)))
	# From his screen to you, and after you when you have passed.
	var eye: Vector3 = tim.to_local(ride.game.camera.global_position) - head.position
	var yaw := clampf(atan2(eye.x, eye.z), -1.45, 0.5)
	head.rotation = Vector3(0.03 * sin(clock * 5.0), lerp_angle(head.rotation.y, lerpf(0.25, yaw, greeting), 1.0 - exp(-dt * 5.0)), 0.05 * sin(clock * 2.4) * greeting)
	next_frame -= dt
	if next_frame <= 0.0:
		next_frame = FRAME_S
		_film(ride)

## The camera motorbike's view of you, for the screen on the wall.
func _film(ride: Node) -> void:
	var from: Dictionary = ride.route.locate(minf(ride.progress + 6.4, ride.route.total(ride.way) - 1.0), ride.way)
	var side := 1.9 if ride.lateral < 0.6 else -1.9
	film_camera.global_position = ride.to_global(ride.route.at(from.road, from.s, clampf(ride.lateral + side, -2.6, 2.6)) + Vector3.UP * 1.45)
	film_camera.look_at(ride.game.bikes[0].global_position + Vector3.UP * 1.0)
	film_camera.environment = ride.game.camera.environment
	film_text.text = "● LIVE    %d W    %.1f km/h" % [roundi(ride.scene.demo_power if ride.scene.demo else ride.game.setup_panel.ftp_page.measured), ride.speed * 3.6]
	film.render_target_update_mode = SubViewport.UPDATE_ONCE
