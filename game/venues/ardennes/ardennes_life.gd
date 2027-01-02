extends Node3D
## Everything that moves around Villers Pratte. Places come from ardennes_world.gd; nobody
## here ever touches the race: animals cross well before the first car, Eddy keeps his distance.
const Convoy := preload("res://venues/roubaix/tour/tour_convoy.gd")
const Rider := preload("res://rider_visual.gd")
const Dog := preload("res://boost_dog.gd")
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const FOLDER := "res://assets/ardennes/"
const KITS := "res://assets/roubaix_tour/kits/"
const BOAR_LEGS := [Vector3(0.15, 0.55, 0.36), Vector3(-0.15, 0.55, 0.36), Vector3(0.15, 0.55, -0.42), Vector3(-0.15, 0.55, -0.42)]
const DEER_LEGS := [Vector3(0.075, 0.75, 0.27), Vector3(-0.075, 0.75, 0.27), Vector3(0.075, 0.75, -0.36), Vector3(-0.075, 0.75, -0.36)]
const DOG_RUNS_M := 235.0
const BESIDE := {"max_draft": 0.5, "full_gap": 3.0, "end_gap": 12.0, "min_gap": 1.4}

class Beast extends RefCounted:
	var node: Node3D
	var legs: Array[Node3D] = []
	var s := 0.0
	var lateral := 0.0
	var speed := 0.0
	var delay := 0.0
	var row := 0 ## Of the second family: one place further from the road.
	var phase := 0.0
	var size := 1.0
	var heading := 0.0

class Herd extends RefCounted:
	var kind := ""
	var road := 0
	var s := 0.0
	var side := -1.0 ## Where they come from.
	var state := 0 ## 0 waiting in the wood, 1 on the move, 2 gone.
	var clock := 0.0
	var beasts: Array[Beast] = []
	var until := INF ## Station where the park ends: from there on nobody runs along any more.
	var late := 0.0 ## Seconds between two families.
	var tired := 0.0
	var bolt := 0.0 ## Seconds since they lost patience and dived back over the road.

var world: Node3D
var route: Ardennes
var clock := 0.0
var snow := 0.0
var herds: Array[Herd] = []
var necks: Array[Node3D] = []
var revellers: MultiMesh
var reveller_poses: Array[Transform3D] = []
var square := Vector2.ZERO
var confetti: CPUParticles3D
var lorries: MultiMesh
var cars: MultiMesh
var jam: Transform3D
var steam: CPUParticles3D
var mist: CPUParticles3D
var dog: Node3D
var dog_s := 0.0
var dog_state := 0 ## 0 waiting, 1 on the lead, 2 on its way home.
var dog_from := Transform3D.IDENTITY
var eddy := Convoy.Mover.new()
var eddy_state := 0 ## 0 waiting, 1 with you, 2 waving goodbye.
var eddy_arms := 0.0
var eddy_side := 1.0
var eddy_drift := 0.0 ## Sideways, in m/s.
var eddy_leaves := INF ## The line that the others race you for: he lets you fight it out.
var racer := Convoy.Mover.new()
var racer_state := 0
var wheels: Array[Node3D] = []
var snowmen: Array[Node3D] = []
var way := -1
var honked := false
var events: Array[String] = [] ## Read by the sound and the commentary.

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.ardennes
	name = "ArdennesLife"
	var out := route.span(Ardennes.OUT, "woods")
	var back := route.span(Ardennes.BACK, "woods")
	var loop := route.span(Ardennes.LOOP, "woods")
	_herd("boar", Ardennes.OUT, out.from + 135.0, -1.0)
	_herd("deer", Ardennes.OUT, route.span(Ardennes.OUT, "rosier").from + 470.0, 1.0)
	_herd("boar", Ardennes.BACK, back.from + 120.0, -1.0)
	_herd("deer", Ardennes.LOOP, loop.from + 210.0, 1.0)
	_herd("boar", Ardennes.LOOP, loop.from + 520.0, -1.0)
	_herd("deer", Ardennes.VALLEY, route.span(Ardennes.VALLEY, "woods").from + 260.0, 1.0)
	# Through the safari park: more of them, and they stay on this side of the cattle grid.
	for item in [["deer", 52.0, -1.0, 2], ["boar", 178.0, -1.0, 2]]:
		_herd(item[0], Ardennes.FLAT, route.park.x + item[1], item[2], item[3])
		herds[-1].until = world.safari.hiker_s - 16.0
	eddy.node = _bike("Eddy", {"skinsuit_png": KITS + "cannibal_suit.png", "helmet_png": KITS + "retro_helmet.png", "visor": "donker", "bike_frame_color": "#d8742a", "bike_accent_color": "#17181b", "bike_disc_color": "#e8e4da"}, 2)
	racer.node = Node3D.new()
	racer.node.name = "OldRacer"
	add_child(racer.node)
	var model := (load(FOLDER + "racer.glb") as PackedScene).instantiate() as Node3D
	racer.node.add_child(model)
	var wheel := model.get_node("Wheel") as Node3D
	for place in [Vector3(0.78, 0.335, 1.32), Vector3(-0.78, 0.335, 1.32), Vector3(0.78, 0.335, -1.18), Vector3(-0.78, 0.335, -1.18)]:
		var copy := wheel.duplicate() as Node3D
		copy.position = place
		model.add_child(copy)
		wheels.append(copy)
	wheel.free()
	_warm(model, 260.0)
	for node in [eddy.node, racer.node]: node.hide()
	dog = Dog.new()
	add_child(dog)
	dog.hide()
	for item in [[Ardennes.OUT, route.span(0, "fagnes").from + 62.0, 1.0], [Ardennes.LOOP, 262.0, -1.0], [Ardennes.LOOP, 1560.0, 1.0], [Ardennes.OUT, route.span(0, "plateau").from + 96.0, -1.0], [Ardennes.BACK, route.span(1, "fagnes").from + 95.0, 1.0]]:
		var man := (load(FOLDER + "snowman.glb") as PackedScene).instantiate() as Node3D
		man.name = "Snowman"
		man.transform = world._facing_road(item[0], item[1], item[2] * (route.half_width(item[0], item[1]) + 2.6), 0.55)
		world.dress_model(man, 160.0)
		add_child(man)
		man.hide()
		snowmen.append(man)

func _bike(title: String, look: Dictionary, index: int) -> Node3D:
	var node := Node3D.new()
	node.name = title
	add_child(node)
	var visual := Rider.new()
	visual.set_meta("rider_index", index)
	visual.set_meta("jersey_config", look)
	node.add_child(visual)
	return node

func _herd(kind: String, road: int, s: float, side: float, families := 1) -> void:
	var herd := Herd.new()
	herd.kind = kind
	herd.road = road
	herd.s = s
	herd.side = side
	var list: Array = [["boar.glb", 1.25, 0.0], ["boar.glb", 1.08, 0.30], ["piglet.glb", 1.35, 0.55], ["piglet.glb", 1.3, 0.72], ["piglet.glb", 1.4, 0.92], ["piglet.glb", 1.25, 1.15], ["piglet.glb", 1.15, 1.75]] if kind == "boar" else [["deer.glb", 1.12, 0.0], ["deer.glb", 1.0, 0.55], ["deer.glb", 0.85, 1.05]]
	var size := list.size()
	herd.late = (families - 1) * (1.2 if kind == "boar" else 0.9)
	for k in families - 1: # The neighbours come along: a moment later, and then beside them, further from the road.
		for item in list.slice(0, size): list.append([item[0], item[1] * 0.95, item[2], k + 1])
	for item in list:
		var beast := Beast.new()
		beast.node = (load(FOLDER + item[0]) as PackedScene).instantiate() as Node3D
		beast.node.name = String(item[0]).get_basename().capitalize()
		beast.size = item[1]
		beast.delay = item[2]
		beast.row = item[3] if item.size() > 3 else 0
		beast.phase = item[2] * 7.0
		var small: float = 0.40 if item[0] == "piglet.glb" else 1.0
		var leg := beast.node.get_node("Leg") as Node3D
		for place in DEER_LEGS if kind == "deer" else BOAR_LEGS:
			var copy := leg.duplicate() as Node3D
			copy.position = place * small
			beast.node.add_child(copy)
			beast.legs.append(copy)
		leg.free()
		_warm(beast.node, 200.0)
		add_child(beast.node)
		beast.node.hide()
		herd.beasts.append(beast)
	herds.append(herd)

## What moves does not turn white.
func _warm(model: Node3D, view: float) -> void:
	world.dress_model(model, view, true)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false): part.material_override = world.paint("indoor")

## Fresh start for every ride through these hills.
func reset(on_way: int) -> void:
	way = on_way
	honked = false
	events.clear()
	for herd in herds:
		herd.state = 0
		for beast in herd.beasts: beast.node.hide()
	racer_state = 0
	racer.node.hide()
	dog_state = 0
	dog.visible = false
	dog_s = 0.0
	eddy_state = 0
	eddy.speed = 0.0
	eddy.away = false
	eddy_arms = 0.0
	eddy_drift = 0.0
	eddy_leaves = INF
	_post_eddy(on_way)
	eddy.node.show()

## Another round: everybody moves back by as much as the riders, the animals are ready again.
func new_lap(metres: float) -> void:
	eddy.progress -= metres
	eddy_leaves = INF
	for herd in herds:
		if herd.state == 2: herd.state = 0
	if eddy_state != 1:
		eddy_state = 0
		eddy.speed = 0.0
		way = -1 # Finds his place again.
	else: way = Ardennes.WAY_VALLEY

func set_snow(value: float) -> void:
	snow = value
	for man in snowmen: man.visible = value > 0.45

# --- places, called by the world ----------------------------------------------------------------

## Cars and lorries on the viaduct; they have been standing there since Sprimont.
func traffic(pose: Transform3D) -> void:
	jam = pose
	var tints := [Color("c9cdd0"), Color("2b3d50"), Color("8e1628"), Color("e6e4dc"), Color("3c5a48"), Color("1d1f21")]
	var car = world.Batch.new()
	car.block(Transform3D(Basis.IDENTITY, Vector3(0, 0.35, 0)), Vector3(4.3, 0.62, 1.75), Color.WHITE)
	car.block(Transform3D(Basis.IDENTITY, Vector3(-0.2, 0.97, 0)), Vector3(2.3, 0.52, 1.55), Color("39454f"))
	for x in [-1.35, 1.35]:
		for z in [-0.8, 0.8]: car.block(Transform3D(Basis.IDENTITY, Vector3(x, 0.05, z)), Vector3(0.62, 0.6, 0.22), Color("17181b"))
	for z in [-0.6, 0.6]: car.block(Transform3D(Basis.IDENTITY, Vector3(-2.14, 0.62, z)), Vector3(0.06, 0.16, 0.34), Color("ff4030"))
	var lorry = world.Batch.new()
	lorry.block(Transform3D(Basis.IDENTITY, Vector3(-1.6, 1.0, 0)), Vector3(12.6, 2.9, 2.5), Color.WHITE)
	lorry.block(Transform3D(Basis.IDENTITY, Vector3(6.2, 0.6, 0)), Vector3(2.2, 2.8, 2.45), Color("0062c5"))
	lorry.block(Transform3D(Basis.IDENTITY, Vector3(7.25, 1.9, 0)), Vector3(0.14, 1.0, 2.2), Color("2c3a46"))
	for x in [-6.4, -5.1, -3.8, 3.6, 6.2]:
		for z in [-1.0, 1.0]: lorry.block(Transform3D(Basis.IDENTITY, Vector3(x, 0, z)), Vector3(1.0, 1.0, 0.35), Color("17181b"))
	cars = _row(car.mesh(null, _tinted()), 26, tints)
	lorries = _row(lorry.mesh(null, _tinted()), 9, [Color("f2f0e6"), Color("ec622a"), Color("f2f0e6"), Color("16785c"), Color("face16")])

func _tinted() -> Material:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.6
	return paint

func _row(mesh: Mesh, count: int, tints: Array) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = count
	for i in count: many.set_instance_color(i, tints[i * 5 % tints.size()])
	var node := MultiMeshInstance3D.new()
	node.name = "Traffic"
	node.multimesh = many
	node.transform = jam
	node.custom_aabb = AABB(Vector3(-260, 0, -12), Vector3(520, 6, 24))
	node.visibility_range_end = 520.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return many

func _drive_jam() -> void:
	if cars == null: return
	# Stop and go: everybody shuffles on a few metres now and then.
	var crawl := floorf(clock / 9.0) * 5.0 + smoothstep(5.5, 9.0, fposmod(clock, 9.0)) * 5.0
	for i in cars.instance_count:
		var lane := [-8.4, -5.0, 4.6][i % 3] as float
		var toward := -1.0 if lane < 0.0 else 1.0
		var x := fposmod(i * 41.0 + crawl * (1.0 if lane < 0.0 else 4.4), 480.0) - 240.0
		cars.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 0.0 if toward < 0.0 else PI), Vector3(x if toward < 0.0 else -x, 0.12, lane)))
	for i in lorries.instance_count:
		lorries.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(fposmod(i * 54.0 + 20.0 + crawl, 480.0) - 240.0, 0.12, -2.0)))

func giraffes(poses: Array) -> void:
	for i in poses.size():
		var animal := (load(FOLDER + "giraffe.glb") as PackedScene).instantiate() as Node3D
		animal.name = "Giraffe"
		var place: Transform3D = poses[i]
		animal.transform = Transform3D(place.basis.scaled(Vector3.ONE * (1.0 if i == 0 else 0.84)), place.origin)
		var neck := animal.get_node("Neck") as Node3D
		neck.position = Vector3(0, 2.95, 0.85)
		world.dress_model(animal, 340.0, true)
		add_child(animal)
		necks.append(neck)

func hot_tub(place: Transform3D) -> void:
	steam = _cloud("Steam", 26, 3.4, Color(1, 1, 1, 0.34), 2.6, Vector3(0, 0.55, 0), Vector3(1.3, 0.1, 1.3))
	steam.position = place.origin + Vector3.UP * 0.3
	# The GO himself, with two guests. He waves; he always waves.
	var guests := {}
	for item in [["stand_m_cheer", 0.0, 0.5], ["stand_m_drink", -0.9, -0.4], ["stand_f_drink", 0.9, -0.3]]:
		world.Crowd.add_to_group(guests, item[0], Transform3D(place.basis, place * Vector3(item[1], -0.95, item[2])), world.crowd.random_look(world.rng))
	world._emit(guests, true)

func spray(place: Transform3D) -> void:
	mist = _cloud("Mist", 34, 3.0, Color(0.92, 0.96, 1.0, 0.30), 4.2, Vector3(0, 0.9, 0.5), Vector3(3.6, 0.5, 1.6))
	mist.position = place * Vector3(0, 1.0, 1.6)

func _cloud(title: String, amount: int, life_s: float, tint: Color, size: float, rise: Vector3, box: Vector3) -> CPUParticles3D:
	var cloud := CPUParticles3D.new()
	cloud.name = title
	cloud.amount = amount
	cloud.lifetime = life_s
	cloud.preprocess = life_s
	cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	cloud.emission_box_extents = box
	cloud.direction = rise.normalized()
	cloud.spread = 25.0
	cloud.initial_velocity_min = rise.length() * 0.6
	cloud.initial_velocity_max = rise.length() * 1.3
	cloud.gravity = Vector3(0, 0.1, 0)
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
	cloud.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var paint := StandardMaterial3D.new()
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.albedo_texture = load("res://assets/roubaix_tour/dust.png")
	paint.albedo_color = tint
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = paint
	cloud.mesh = quad
	cloud.visibility_range_end = 260.0
	add_child(cloud)
	return cloud

## White revellers with long red noses, as the towns here have had for centuries.
func carnival(poses: Array[Transform3D], span: Vector2) -> void:
	reveller_poses = poses
	square = span
	var model := (load(FOLDER + "reveller.glb") as PackedScene).instantiate() as Node3D
	revellers = MultiMesh.new()
	revellers.transform_format = MultiMesh.TRANSFORM_3D
	revellers.mesh = (model.get_node("Paint") as MeshInstance3D).mesh
	revellers.instance_count = poses.size()
	model.free()
	var node := MultiMeshInstance3D.new()
	node.name = "Carnival"
	node.multimesh = revellers
	node.material_override = world.paint("plain")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 260.0
	for i in poses.size(): revellers.set_instance_transform(i, poses[i])
	add_child(node)
	confetti = CPUParticles3D.new()
	confetti.name = "Confetti"
	confetti.amount = 420
	confetti.lifetime = 5.0
	confetti.local_coords = false
	confetti.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	confetti.emission_box_extents = Vector3(5.5, 0.6, (span.y - span.x) * 0.5)
	confetti.direction = Vector3(0, -1, 0)
	confetti.spread = 60.0
	confetti.initial_velocity_min = 0.3
	confetti.initial_velocity_max = 1.2
	confetti.gravity = Vector3(0.25, -0.75, 0.1)
	confetti.angle_max = 360.0
	confetti.angular_velocity_min = -240.0
	confetti.angular_velocity_max = 240.0
	var mix := Gradient.new()
	mix.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	mix.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	mix.colors = PackedColorArray([Color("e23b4a"), Color("f7c531"), Color("2f86e0"), Color("3bb273"), Color("f6f4ee")])
	confetti.color_initial_ramp = mix
	var quad := QuadMesh.new()
	quad.size = Vector2(0.055, 0.055)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = paint
	confetti.mesh = quad
	confetti.transform = world.frame(Ardennes.OUT, (span.x + span.y) * 0.5, -1.0)
	confetti.position.y += 5.6
	confetti.emitting = false
	add_child(confetti)

## In the dark weeks around New Year: a tree with lights and three wooden stalls.
func market(place: Transform3D) -> void:
	var today := Time.get_date_dict_from_system()
	if not (today.month == 12 or (today.month == 1 and today.day < 9)): return
	var places: Array[Vector3] = [place.origin]
	var tree := MeshInstance3D.new()
	tree.name = "ChristmasTree"
	tree.mesh = world.tree_mesh("spruce", 2)
	tree.position = place.origin - Vector3.UP * 0.6
	tree.scale = Vector3.ONE * 1.12
	tree.visibility_range_end = 600.0
	add_child(tree)
	var bulbs = world.Batch.new()
	for i in 150:
		var t := i / 150.0
		var turn := t * TAU * 9.0
		var wide := lerpf(2.95, 0.35, t)
		var p := places[0] + Vector3(cos(turn) * wide, 1.7 + t * 16.4, sin(turn) * wide)
		bulbs.block(Transform3D(Basis.IDENTITY, p), Vector3(0.15, 0.15, 0.15), [Color("ffd98a"), Color("ff6a5a"), Color("8ad0ff"), Color("ffe9b8")][i % 4])
	var top := places[0] + Vector3.UP * 19.0
	for k in 5: for facing in [place.basis.z, -place.basis.z]: bulbs.triangle(top + place.basis.x.rotated(place.basis.z, TAU * k / 5.0 + PI * 0.5) * 0.95, top + place.basis.x.rotated(place.basis.z, TAU * k / 5.0 + PI * 0.5 + 0.7) * 0.36, top + place.basis.x.rotated(place.basis.z, TAU * k / 5.0 + PI * 0.5 - 0.7) * 0.36, facing, Color("ffe07a"))
	var lit := MeshInstance3D.new()
	lit.name = "Lights"
	lit.mesh = bulbs.mesh(null, world.paint("lamps"))
	lit.visibility_range_end = 700.0
	add_child(lit)
	for i in 3:
		var stall := place * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(5.0, 0, -9.0 + i * 8.0))
		var out = world.batch("plain")
		out.block(stall * Transform3D(Basis.IDENTITY, Vector3(0, -0.4, -1.0)), Vector3(4.2, 1.45, 2.2), Color("8a5a36"))
		out.block(stall * Transform3D(Basis.IDENTITY, Vector3(0, 1.0, -1.9)), Vector3(4.2, 1.6, 0.2), Color("6b4022"))
		for x in [-2.0, 2.0]: out.block(stall * Transform3D(Basis.IDENTITY, Vector3(x, 1.0, -1.0)), Vector3(0.2, 1.6, 2.0), Color("6b4022"))
		for side in [-1.0, 1.0]: out.quad(stall * Vector3(-2.5, 2.5, -1.0 + side * 1.6), stall * Vector3(2.5, 2.5, -1.0 + side * 1.6), stall * Vector3(2.5, 3.6, -1.0), stall * Vector3(-2.5, 3.6, -1.0), stall.basis.z * side + Vector3.UP, Color("4b525c"))
		world._panel(stall * Transform3D(Basis.IDENTITY, Vector3(0, 2.42, 0.25)), Vector2(3.4, 0.5), Color("f0ce82"), [[["VIN CHAUD", "GAUFRES", "PÉKET"][i], 0.25, 74, world.SAIRA, Color("6b2020")]])
	world.commit("Christmas market", 400.0)

func home(place: Transform3D) -> void:
	dog_from = place

# --- every frame ------------------------------------------------------------------------------------

func animate(dt: float, ride: Node) -> void:
	clock += dt
	if ride.way != way: _change_way(ride.way)
	var here: Dictionary = route.locate(ride.progress, ride.way)
	if jam != Transform3D() and here.road == Ardennes.OUT and here.s < 900.0:
		_drive_jam()
		if not honked and here.s > world.hills.data.marks.viaduct - 45.0:
			honked = true
			events.append("truck")
	var camera: Vector3 = to_local(ride.game.camera.global_position)
	for i in necks.size():
		var animal := necks[i].get_parent() as Node3D
		var toward := animal.transform.affine_inverse() * camera
		var turn := clampf(atan2(toward.x, toward.z), -0.9, 0.9)
		necks[i].rotation = Vector3(0.10 + 0.07 * sin(clock * 0.8 + i * 2.0), lerp_angle(necks[i].rotation.y, turn * 0.8, 1.0 - exp(-dt * 1.4)), 0.05 * sin(clock * 0.6 + i))
	ride.convoy.room_ahead = 0.0
	for herd in herds: _run_herd(herd, dt, ride)
	_run_dog(dt, ride, here)
	_run_eddy(dt, ride)
	_run_racer(dt, ride)
	if revellers != null:
		var near: float = square.x - here.s if here.road == Ardennes.OUT else INF
		confetti.emitting = near < 60.0 and here.s < square.y + 5.0
		if near < 170.0 and here.s < square.y + 60.0:
			for i in reveller_poses.size():
				var hop := absf(sin(clock * 5.2 + i * 1.7)) * (0.16 if i % 3 else 0.30)
				revellers.set_instance_transform(i, reveller_poses[i] * Transform3D(Basis(Vector3.BACK, 0.10 * sin(clock * 2.6 + i)) * Basis(Vector3.UP, 0.35 * sin(clock * 1.3 + i * 2.0)), Vector3(0, hop, 0)))

## He waits beside his own monument, or where the road from the Stockeu comes in. Go around the
## Stockeu and he has done it without you: he stands at the foot of the next one.
func _post_eddy(on_way: int) -> void:
	match on_way:
		Ardennes.WAY_OUT: eddy.progress = route.progress_of(Ardennes.OUT, route.join_s + 16.0, on_way)
		Ardennes.WAY_VALLEY, Ardennes.WAY_FLAT, Ardennes.WAY_GATE: eddy.progress = route.progress_of(Ardennes.BACK, route.valley_join_s + 24.0, on_way)
		_: eddy.progress = route.progress_of(Ardennes.BACK, world.monument_s + 14.0, on_way)
	eddy.lateral = 2.0 if on_way not in [Ardennes.WAY_BACK, Ardennes.WAY_LOOP, Ardennes.WAY_HILLS, Ardennes.WAY_HILLS_GATE] else -2.1
	eddy_side = signf(eddy.lateral)

## Which way was chosen at the fork: distances count from the same start.
func _change_way(to: int) -> void:
	way = to
	if eddy_state == 0: _post_eddy(to)

func _put(node: Node3D, road: int, s: float, lateral: float, heading: float, up := 0.0) -> void:
	var p := route.at(road, s, lateral)
	var d := route.direction(road, s)
	node.position = p + Vector3.UP * up
	node.rotation = Vector3(0, atan2(d.x, d.z) + heading, 0)

## They come out of the wood ahead of the cars, run along beside you for a while, and then dive
## back over the road right in front of you: between the riders and the motorbike.
func _run_herd(herd: Herd, dt: float, ride: Node) -> void:
	if herd.state == 2: return
	var at := route.progress_of(herd.road, herd.s, ride.way)
	if at == INF: return
	if herd.state == 0:
		var first: float = ride.convoy.car.progress if not ride.convoy.car.away else ride.convoy.bunch(ride.progress).y
		var ahead: float = at - first
		if ahead < 0.0 or ahead > maxf(26.0, ride.speed * (4.6 + herd.late)) or ride.speed < 1.0: return
		herd.state = 1
		herd.clock = 0.0
		herd.tired = 0.0
		herd.bolt = 0.0
		events.append(herd.kind)
		for beast in herd.beasts:
			beast.s = herd.s - beast.delay * 1.4
			beast.lateral = herd.side * 13.5
			beast.speed = 0.0
			beast.node.scale = Vector3.ONE * beast.size
	herd.clock += dt
	var gone := true
	var player: Dictionary = route.locate(ride.progress, ride.way)
	var my_s: float = player.s if player.road == herd.road else herd.s - 60.0
	# Between the first rider and the motorbike, which makes some room.
	var riders: float = ride.convoy.bunch(ride.progress).y - ride.progress
	if eddy_state == 1: riders = maxf(riders, eddy.progress - ride.progress)
	var motorbike: float = ride.convoy.lead.progress - ride.progress if not ride.convoy.lead.away else riders + 18.0
	var middle := clampf((riders + motorbike) * 0.5, riders + 4.4, riders + 4.8)
	if herd.tired > 0.0 and herd.bolt < 2.0 + herd.late * 0.5: ride.convoy.room_ahead = 9.0
	if herd.bolt > 0.0: herd.bolt += dt
	elif herd.tired > 9.0 or my_s + middle > herd.until: # No room, or no park left: back into the wood on this side.
		herd.side = -herd.side
		herd.bolt = 10.0
	elif herd.tired > 3.5 and motorbike - riders > 12.0 and herd.beasts.all(func(beast: Beast) -> bool: return absf(beast.s - my_s - middle) < 2.6): herd.bolt = dt
	for beast in herd.beasts:
		var t := herd.clock - beast.delay - beast.row * herd.late
		if t < 0.0:
			gone = false
			continue
		var forward := 1.6
		var across := 0.0
		var verge := -herd.side * (6.3 + beast.row * 1.9)
		var deer := herd.kind == "deer"
		var reached := beast.lateral * -herd.side >= 6.2 + beast.row * 1.5
		if herd.bolt > beast.delay * 0.5 + beast.row * 0.1: # Back over the road, one after the other.
			across = herd.side * (9.5 if deer else 7.5)
			forward = clampf(ride.speed + (my_s + middle - beast.s) * 0.6, ride.speed * 0.9, 22.0) if beast.lateral * herd.side < 4.6 else maxf(5.0, ride.speed * 0.8)
		elif not reached: across = -herd.side * (9.0 if deer else 7.2)
		elif my_s < beast.s - (17.0 if deer else 11.0) and herd.tired <= 0.0: forward = 0.9 # Wait and see who is coming.
		else: # ... and then along with you, between the trees.
			var gap := lerpf(9.0, middle, smoothstep(1.5, 3.0, herd.tired)) + (0.9 - beast.delay) * (1.8 if deer else 1.0)
			forward = clampf(ride.speed + (my_s + gap - beast.s) * 1.2, 1.5, 21.0)
			across = (verge - beast.lateral) * 0.8
			herd.tired += dt / herd.beasts.size()
		beast.speed = lerpf(beast.speed, forward, 1.0 - exp(-dt * 4.0))
		beast.s += beast.speed * dt
		beast.lateral += across * dt
		if absf(beast.lateral) > 17.0 and signf(beast.lateral) == (herd.side if herd.bolt > 0.0 else -herd.side):
			beast.node.hide()
			continue
		gone = false
		beast.node.show()
		var pace := Vector2(across, beast.speed).length()
		beast.phase += pace * dt * (2.6 if herd.kind == "deer" else 4.2 / lerpf(0.55, 1.0, beast.size if beast.legs[0].position.y > 0.4 else 0.2))
		var stride := clampf(pace / 5.0, 0.0, 1.0)
		var leap := 0.0
		if herd.kind == "deer": leap = maxf(0.0, sin(beast.phase * 0.5)) * 0.75 * stride
		else: leap = absf(sin(beast.phase)) * 0.10 * beast.size * stride
		beast.heading = lerp_angle(beast.heading, atan2(-across, beast.speed) if pace > 0.4 else beast.heading, 1.0 - exp(-dt * 7.0))
		_put(beast.node, herd.road, beast.s, beast.lateral, beast.heading, leap)
		beast.node.rotation.x = (0.16 if herd.kind == "deer" else 0.10) * cos(beast.phase * (0.5 if herd.kind == "deer" else 1.0)) * stride
		for k in 4: beast.legs[k].rotation.x = sin(beast.phase + (0.0 if k < 2 else 2.1) + (0.45 if k % 2 else 0.0)) * 0.85 * stride
	if gone and herd.clock > 4.0: herd.state = 2

## The dog of the Vélodrome comes along until the foot of the Stockeu.
func _run_dog(dt: float, ride: Node, here: Dictionary) -> void:
	if ride.way == Ardennes.WAY_OUT or dog_state == 3:
		dog.visible = false
		return
	if dog_state == 0:
		if here.road != Ardennes.BACK or here.s < 34.0: return
		dog_state = 1
		dog_s = here.s + 4.5
		events.append("bark")
	var along: Vector3
	if dog_state == 1:
		if here.road == Ardennes.BACK: dog_s = lerpf(dog_s + ride.speed * dt, here.s + 4.3, 1.0 - exp(-dt * 2.0))
		if here.road != Ardennes.BACK or here.s > 60.0 + DOG_RUNS_M:
			dog_state = 2
			events.append("bark_home")
	else: # He turns around and trots home, tail up.
		dog_s -= 4.6 * dt
		if dog_s < ride.progress - 45.0: # Until there BACK is counted from the same start.
			dog_state = 3
			dog.visible = false
			return
	var lateral: float = ride.lateral + 0.75 if dog_state == 1 else 2.9
	var p := global_transform * route.at(Ardennes.BACK, dog_s, lateral)
	along = global_basis * route.direction(Ardennes.BACK, dog_s) * (1.0 if dog_state == 1 else -1.0)
	var bars: Vector3 = ride.game.bikes[0].to_global(Vector3(0.0, 1.02, 0.53))
	dog.set_boost_visual(true, dt, p, along, bars, 0.0)
	dog.leash.visible = dog_state == 1
	if dog.anim != null: dog.anim.speed_scale = clampf(ride.speed / 9.0, 0.35, 1.5) if dog_state == 1 else 0.65

## Somebody in orange joins in. He is friendly, he shelters you from the wind, and he takes every line first.
func _run_eddy(dt: float, ride: Node) -> void:
	var total := route.total(ride.way)
	if eddy_state == 0:
		if eddy.progress == INF: # Not on this road.
			eddy.node.hide()
			return
		if ride.progress > eddy.progress - 26.0:
			eddy_state = 1
			eddy.speed = 2.0
			events.append("eddy")
	elif eddy_state == 1:
		var line := INF
		for item in ride.sectors(): if item[2] > ride.progress - 4.0: line = minf(line, item[2])
		var arch := route.progress_of(Ardennes.OUT, route.span(0, "town").from + 4.0, ride.way)
		if arch > ride.progress - 4.0: line = minf(line, arch)
		var left: float = line - ride.progress
		var gap := 1.5
		# On a climb the others race you for the line. He stays out of that, and comes over it behind you.
		if line < INF and not ride.convoy.duel.watts.is_empty(): eddy_leaves = line
		var fair := absf(line - eddy_leaves) < 1.0
		if fair:
			if left < 130.0: gap = -3.4
		elif left < 85.0 and left > -4.0: gap = 13.5 # Otherwise the Cannibal leaves nothing for anybody.
		# He keeps to his side of you as long as there is road; otherwise he changes over, in front of you.
		if ride.lateral * eddy_side > 1.25: eddy_side = -eddy_side
		var beside: float = eddy.lateral - ride.lateral
		var crossing := beside * eddy_side < 0.6
		if crossing: gap = maxf(gap, 3.8)
		var aim: float = clampf(ride.lateral + eddy_side * (1.35 if gap < 5.0 else 1.5), -2.4, 2.4)
		var rate := 1.3
		if crossing and absf(eddy.progress - ride.progress) < 2.9: # Not through you: wait for the gap.
			aim = ride.lateral + (1.15 if beside >= 0.0 else -1.15)
			if absf(beside) < 1.0: rate = 2.2
		for rival in ride.convoy.rivals: # Nobody touches a wheel.
			if rival.away: continue
			var apart: float = rival.progress - eddy.progress
			if absf(apart) < 2.3 and absf(rival.lateral - aim) < 0.85: aim = clampf(rival.lateral + (0.95 if eddy.lateral >= rival.lateral else -0.95), -2.6, 2.6)
		aim = clampf(aim, -2.6, 2.6)
		var before := eddy.progress
		var error: float = ride.progress + gap - eddy.progress
		eddy.speed = move_toward(eddy.speed, maxf(0.0, ride.speed + clampf(error * 0.55, -3.0, 6.0)), dt * 5.0)
		eddy.progress += eddy.speed * dt
		# Smoothly: a rider who hops from side to side seems to flicker.
		eddy_drift = lerpf(eddy_drift, clampf((aim - eddy.lateral) * 2.4, -rate, rate), 1.0 - exp(-dt * 7.0))
		eddy.lateral += eddy_drift * dt
		if before < line and eddy.progress >= line and line < INF:
			if not fair and ride.progress < line and ride.convoy.rivals.all(func(rival): return rival.away or rival.progress < line): # Only who is really first.
				eddy_arms = 2.6
				events.append("kannibaal")
			elif fair: events.append("gentleman")
		if ride.progress > total - (118.0 if ride.way not in Ardennes.TO_GENT else 95.0):
			eddy_state = 2
			events.append("adieu")
	else: # Pulls over and waves you in.
		eddy.speed = move_toward(eddy.speed, 0.0, dt * 3.0)
		eddy.progress += eddy.speed * dt
		eddy.lateral = move_toward(eddy.lateral, 2.3 if eddy.lateral >= ride.lateral else -2.3, dt * 1.6)
		eddy_arms = 1.0
	eddy_arms = maxf(0.0, eddy_arms - dt)
	var spot := route.locate(minf(eddy.progress, total - 1.0), ride.way)
	eddy.node.visible = eddy_state > 0 or absf(eddy.progress - ride.progress) < 220.0
	if not eddy.node.visible: return
	ride.convoy._place(eddy, spot.road, spot.s, dt, 1.0)
	var visual := eddy.node.get_child(0)
	visual.set_victory(eddy_arms > 0.0)
	visual.pedal(dt, clampf(eddy.speed * 8.0, 0.0, 98.0), 320.0 if eddy.speed > 1.0 else 0.0)

## Riding behind his back is easier; the same rule as behind the others.
func shelter(progress: float, lateral: float) -> float:
	if eddy_state != 1: return 0.0
	var gap := eddy.progress - progress
	var aside := absf(lateral - eddy.lateral)
	return 0.5 * minf(1.0, (14.0 - gap) / 10.0) * pow(1.0 - aside, 2.0) if aside < 1.0 and gap > 1.5 and gap < 14.0 else 0.0

## A single-seater that never heard the old circuit was closed.
func _run_racer(dt: float, ride: Node) -> void:
	if racer_state == 2: return
	var circuit := route.span(Ardennes.OUT, "circuit")
	var from := route.progress_of(Ardennes.OUT, circuit.from + 250.0, ride.way)
	if from == INF: return
	if racer_state == 0:
		if ride.progress < from or ride.progress > from + 60.0: return
		racer_state = 1
		racer.progress = ride.progress - 105.0
		racer.speed = 27.0
		racer.lateral = 2.9 if ride.lateral < -1.0 else -2.9
		racer.node.show()
		events.append("racer")
	var spot := route.locate(racer.progress, ride.way)
	var wanted := clampf(sqrt(16.0 / maxf(absf(route.curvature(spot.road, spot.s + 14.0)), 0.0005)), 19.0, 40.0)
	racer.speed = move_toward(racer.speed, wanted, dt * 9.0)
	racer.progress += racer.speed * dt
	if racer.progress > route.progress_of(Ardennes.OUT, circuit.to - 60.0, ride.way) or racer.progress > ride.progress + 330.0:
		racer.node.hide()
		racer_state = 2
		return
	ride.convoy._place(racer, spot.road, spot.s, dt, 0.0)
	var half := route.half_width(spot.road, spot.s) - 0.85
	racer.node.position = route.at(spot.road, spot.s, clampf(racer.lateral, -half, half))
	for wheel in wheels: wheel.rotation.x = fposmod(wheel.rotation.x + racer.speed / 0.335 * dt, TAU)

## The camera motorbike wants to ride on the left of the riders: is somebody else there, or coming?
func taken_left(ride: Node, ahead: float) -> bool:
	if eddy_state == 1 and eddy.lateral < ride.lateral + 0.4 and absf(eddy.progress - ride.progress) < 16.0:
		if ride.lateral < 0.9: eddy_side = 1.0 # He knows how it goes, and changes over.
		return true
	for herd in herds:
		var at := route.progress_of(herd.road, herd.s, ride.way)
		if herd.state == 1 or (herd.state == 0 and at < INF and at > ride.progress - 10.0 and at < ride.progress + ahead + 60.0): return true
	if racer_state == 1: return true
	if racer_state == 0 and ride.way != Ardennes.WAY_BACK:
		var from := route.progress_of(Ardennes.OUT, route.span(Ardennes.OUT, "circuit").from + 190.0, ride.way)
		if from < INF and ride.progress > from - ahead - 60.0 and ride.progress < from + 60.0: return true
	return false

func distance_to_racer(ride: Node) -> float: return racer.progress - ride.progress if racer_state == 1 else INF
