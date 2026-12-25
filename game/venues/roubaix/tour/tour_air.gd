extends Node3D
## Weather over the race. One ride in four is a wet edition: grey sky, rain and shining
## setts. The camera helicopter of EuroMax Cycling keeps watch either way.
const HELICOPTER := preload("res://assets/roubaix_tour/tv_helicopter.glb")
const WET_CHANCE := 0.25
const DRY := {"top": Color("77a9c2"), "horizon": Color("e4ede9"), "sun": 0.45}
const WET := {"top": Color("5d6d78"), "horizon": Color("b4bdc0"), "sun": 0.12}
var game: Node3D
var world: Node3D
var chance := WET_CHANCE
var wet := false
var amount := 0.0 ## 0 = dry, 1 = pouring.
var rain: CPUParticles3D
var helicopter: Node3D
var rotor: MeshInstance3D
var tail_rotor: MeshInstance3D
var clock := 0.0
var _painted := -1.0

func build(owner_game: Node3D, streets: Node3D) -> void:
	game = owner_game
	world = streets
	name = "TourAir"
	rain = CPUParticles3D.new()
	rain.name = "Rain"
	rain.amount = 520
	rain.lifetime = 0.75
	rain.preprocess = 0.7
	rain.local_coords = false
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(12, 1.5, 12)
	rain.direction = Vector3(0.14, -1, 0.05)
	rain.spread = 2.0
	rain.gravity = Vector3.ZERO
	rain.initial_velocity_min = 14.0
	rain.initial_velocity_max = 18.0
	var drop := QuadMesh.new()
	drop.size = Vector2(0.013, 0.62)
	var paint := StandardMaterial3D.new()
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(0.86, 0.92, 0.97, 0.42)
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Nothing right in front of the lens.
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	paint.distance_fade_min_distance = 2.0
	paint.distance_fade_max_distance = 5.0
	drop.material = paint
	rain.mesh = drop
	rain.emitting = false
	add_child(rain)
	rain.top_level = true
	helicopter = Node3D.new()
	helicopter.name = "Helicopter"
	helicopter.add_child(HELICOPTER.instantiate())
	add_child(helicopter)
	rotor = _disc(5.4, 0.42, Vector3(0, 3.08, 0.2), Vector3.ZERO)
	tail_rotor = _disc(0.75, 0.12, Vector3(0.14, 2.95, -5.35), Vector3(0, 0, PI * 0.5))
	for part: GeometryInstance3D in helicopter.find_children("*", "GeometryInstance3D", true, false): part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	helicopter.hide()

func _disc(radius: float, blade: float, at: Vector3, turn: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(radius * 2.0, 0.03, blade)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("24272b")
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint
	node.position = at
	node.rotation = turn
	helicopter.add_child(node)
	return node

func choose(first_ride: bool) -> void:
	# Your very first ride is dry: dust before mud.
	wet = not first_ride and randf() < chance

func clear() -> void:
	wet = false
	amount = 0.0
	rain.emitting = false
	helicopter.hide()
	_paint(0.0)

func _paint(value: float) -> void:
	if is_equal_approx(value, _painted): return
	_painted = value
	var sky: ProceduralSkyMaterial = game.stadium_environment.sky.sky_material
	sky.sky_top_color = DRY.top.lerp(WET.top, value)
	sky.sky_horizon_color = DRY.horizon.lerp(WET.horizon, value)
	sky.ground_horizon_color = sky.sky_horizon_color
	game.stadium_sun.light_energy = lerpf(DRY.sun, WET.sun, value)
	(world.paint("road") as ShaderMaterial).set_shader_parameter("wet", value)

func follow(dt: float, ride: Node) -> void:
	clock += dt
	amount = move_toward(amount, 1.0 if wet and ride.outside else 0.0, dt / 7.0)
	# The sky is repainted in steps: every change renews its reflections.
	_paint(snappedf(amount, 0.1))
	rain.emitting = amount > 0.15
	if rain.emitting:
		var camera: Camera3D = game.camera
		rain.global_position = camera.global_position + Vector3.UP * 8.0 - camera.global_basis.z * Vector3(1, 0, 1) * 7.0
	helicopter.visible = ride.outside
	if not ride.outside: return
	var ahead: Dictionary = ride.route.locate(clampf(ride.progress + 84.0, 0.0, ride.route.total(ride.hell)), ride.hell)
	var p: Vector3 = ride.route.at(ahead.road, ahead.s, -15.0 + 9.0 * sin(clock * 0.23))
	var wanted := Vector3(p.x, 19.5 + 2.0 * sin(clock * 0.31), p.z)
	var near := helicopter.position.distance_to(wanted) < 160.0 and dt > 0.0
	helicopter.position = helicopter.position.lerp(wanted, 1.0 - exp(-dt * 0.8)) if near else wanted
	var rider: Vector3 = ride.route.at(ride.route.locate(ride.progress, ride.hell).road, ride.route.locate(ride.progress, ride.hell).s)
	var look := Vector3(rider.x - helicopter.position.x, 0, rider.z - helicopter.position.z)
	if look.length() > 1.0:
		# Flies sideways, camera door towards the race.
		var heading := look.normalized().rotated(Vector3.UP, 1.1)
		helicopter.basis = helicopter.basis.slerp(Basis.looking_at(-heading) * Basis(Vector3.RIGHT, 0.10), 1.0 - exp(-dt * 1.5)).orthonormalized() if near else Basis.looking_at(-heading)
	rotor.rotation.y = fposmod(clock * 31.0, TAU)
	tail_rotor.rotation = Vector3(fposmod(clock * 47.0, TAU), 0, PI * 0.5)
