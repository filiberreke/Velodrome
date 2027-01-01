extends Node3D
## Weather over the race. One ride in four is a wet edition: grey sky, rain and shining
## setts. The camera helicopter of EuroMax Cycling keeps watch either way.
const HELICOPTER := preload("res://assets/roubaix_tour/tv_helicopter.glb")
const WET_CHANCE := 0.25
const DRY := {"top": Color("77a9c2"), "horizon": Color("e4ede9"), "sun": 0.45}
const SNOW := {"top": Color("8b98a6"), "horizon": Color("cbd4dc"), "sun": 0.17}
const SNOW_CHANCE := 0.25 ## In the Ardennes: one ride in four.
const WET := {"top": Color("5d6d78"), "horizon": Color("b4bdc0"), "sun": 0.12}
## Berlin after sunset: the sky over the lamps, dry and in the rain.
const EVENING := {"top": Color("0b1334"), "horizon": Color("5a4a6e"), "sun": 0.30}
const EVENING_WET := {"top": Color("10131f"), "horizon": Color("3b394a"), "sun": 0.22}
var evening := false ## Set by tour_ride before settle().
var game: Node3D
var environment: Environment ## Sky, sun and road surface of the place you are in; null = indoors.
var sun: DirectionalLight3D
var road: ShaderMaterial
var chance := WET_CHANCE
var wet := false
var amount := 0.0 ## 0 = dry, 1 = pouring, or snowing.
var snowing := false ## Only in the Ardennes.
var snow_chance := SNOW_CHANCE
var rain: CPUParticles3D
var flakes: CPUParticles3D
var helicopter: Node3D
var pace := 31.0 ## Of the rotor, in radians per second.
var blades := 0.0
var rotor: MeshInstance3D
var tail_rotor: MeshInstance3D
var clock := 0.0
var _painted := -1.0

func build(owner_game: Node3D) -> void:
	game = owner_game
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
	_make_snow()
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

## Large soft flakes, drifting.
func _make_snow() -> void:
	flakes = CPUParticles3D.new()
	flakes.name = "Snow"
	flakes.amount = 900
	flakes.lifetime = 4.2
	flakes.preprocess = 4.0
	flakes.local_coords = false
	flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flakes.emission_box_extents = Vector3(15, 4.0, 15)
	flakes.direction = Vector3(0.35, -1, 0.1)
	flakes.spread = 16.0
	flakes.gravity = Vector3.ZERO
	flakes.initial_velocity_min = 1.3
	flakes.initial_velocity_max = 2.6
	flakes.scale_amount_min = 0.5
	flakes.scale_amount_max = 1.5
	var flake := QuadMesh.new()
	flake.size = Vector2(0.055, 0.055)
	var paint := StandardMaterial3D.new()
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_texture = load("res://assets/roubaix_tour/dust.png")
	paint.albedo_color = Color(1, 1, 1, 0.95)
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	paint.distance_fade_min_distance = 1.2
	paint.distance_fade_max_distance = 3.0
	flake.material = paint
	flakes.mesh = flake
	flakes.emitting = false
	add_child(flakes)
	flakes.top_level = true

## Back from Berlin: the same weather as when you left.
func return_to_ardennes(snow: bool) -> void:
	if snow:
		snowing = true
		wet = true
		amount = 1.0
	_painted = -1.0

## The weather of the hills: it is there as soon as you leave the tunnel.
func enter_ardennes() -> void:
	snowing = randf() < snow_chance
	if snowing:
		wet = true
		amount = 1.0
	_painted = -1.0

func leave_ardennes() -> void:
	if snowing:
		wet = false
		amount = 0.0
	snowing = false
	flakes.emitting = false
	_painted = -1.0

func choose(first_ride: bool) -> void:
	snowing = false
	# Your very first ride is dry: dust before mud.
	wet = not first_ride and randf() < chance

func settle(sky: Environment, light: DirectionalLight3D, surface: Material) -> void:
	environment = sky
	sun = light
	road = surface as ShaderMaterial
	_painted = -1.0
	_paint(snappedf(amount, 0.1))

func clear() -> void:
	wet = false
	snowing = false
	amount = 0.0
	rain.emitting = false
	flakes.emitting = false
	helicopter.hide()
	_paint(0.0)

func _paint(value: float) -> void:
	if environment == null or not is_instance_valid(sun) or is_equal_approx(value, _painted): return
	_painted = value
	var sky: ProceduralSkyMaterial = environment.sky.sky_material
	var dry: Dictionary = EVENING if evening else DRY
	var grey: Dictionary = SNOW if snowing else EVENING_WET if evening else WET
	sky.sky_top_color = dry.top.lerp(grey.top, value)
	sky.sky_horizon_color = dry.horizon.lerp(grey.horizon, value)
	sky.ground_horizon_color = sky.sky_horizon_color
	if environment != game.stadium_environment: sky.ground_bottom_color = sky.sky_horizon_color.darkened(0.06 if not evening else 0.7) # Seen over the edge of the hills.
	sun.light_energy = lerpf(dry.sun, grey.sun, value)
	road.set_shader_parameter("wet", value * (0.45 if snowing else 1.0))
	road.set_shader_parameter("snow", value if snowing else 0.0)

func follow(dt: float, ride: Node) -> void:
	clock += dt
	amount = move_toward(amount, 1.0 if wet and ride.outside else 0.0, dt / 7.0)
	# The sky is repainted in steps: every change renews its reflections.
	_paint(snappedf(amount, 0.1))
	rain.emitting = amount > 0.15 and not snowing
	flakes.emitting = amount > 0.15 and snowing
	if flakes.emitting:
		var eye: Camera3D = game.camera
		flakes.global_position = eye.global_position + Vector3.UP * 4.5 - eye.global_basis.z * Vector3(1, 0, 1) * (9.0 + ride.speed * 1.2)
	if rain.emitting:
		var camera: Camera3D = game.camera
		rain.global_position = camera.global_position + Vector3.UP * 8.0 - camera.global_basis.z * Vector3(1, 0, 1) * 7.0
	var here: Dictionary = ride.route.locate(ride.progress, ride.way)
	var covered: bool = ride.indoors() or ride.route.roads[here.road].section(here.s).key == "tunnel"
	if covered: rain.emitting = false
	rain.visible = not covered
	flakes.visible = not covered
	var appears := not helicopter.visible
	helicopter.visible = ride.outside and not covered
	if not helicopter.visible: return
	var ahead: Dictionary = ride.route.locate(clampf(ride.progress + 84.0, 0.0, ride.route.total(ride.way)), ride.way)
	var rider: Vector3 = ride.route.at(here.road, here.s)
	var p: Vector3 = ride.route.at(ahead.road, ahead.s, -15.0 + 9.0 * sin(clock * 0.23))
	var wanted := Vector3(p.x, maxf(p.y, rider.y) + (19.5 if not evening else 44.0) + 55.0 * exp(-ride.tour_clock / 2.2) + 2.0 * sin(clock * 0.31), p.z)
	# On the way back from Ghent it calls at the yacht of the GO, and in the Ardennes at his chalet.
	var visit := 0.0
	var grounded := 0.0
	var landing := Transform3D.IDENTITY
	var spot := Vector3.ZERO
	var passed := INF
	if ride.place == "flanders" and ride.way == 1:
		passed = ride.progress - ride.hills.yacht_s
		landing = ride.hills.yacht
		spot = ride.hills.HELIPAD
	elif ride.place == "ardennes" and ride.way not in [1, 3]:
		passed = ride.progress - ride.route.progress_of(0, ride.wallonia.chalet_s, ride.way) - 60.0
		landing = ride.wallonia.chalet
		spot = ride.wallonia.helipad
	if passed < 400.0:
		visit = smoothstep(-360.0, -265.0, passed) * (1.0 - smoothstep(-2.0, 75.0, passed))
		var height := 26.0 * (1.0 - smoothstep(-275.0, -165.0, passed) * (1.0 - smoothstep(-26.0, 40.0, passed)))
		grounded = 1.0 - smoothstep(0.0, 3.0, height)
		wanted = wanted.lerp(landing * spot + Vector3.UP * (height + 0.02), visit)
	pace = lerpf(pace, lerpf(31.0, 5.0, grounded), 1.0 - exp(-dt * 0.7))
	var near := helicopter.position.distance_to(wanted) < 160.0 and dt > 0.0 and not appears
	helicopter.position = helicopter.position.lerp(wanted, 1.0 - exp(-dt * lerpf(0.8, 2.6, visit))) if near else wanted
	var look := Vector3(rider.x - helicopter.position.x, 0, rider.z - helicopter.position.z)
	if look.length() > 1.0:
		# Flies sideways, camera door towards the race.
		var heading := look.normalized().rotated(Vector3.UP, 1.1)
		var pose := Basis.looking_at(-heading) * Basis(Vector3.RIGHT, 0.10)
		if visit > 0.0: pose = pose.slerp(landing.basis.orthonormalized(), smoothstep(0.5, 1.0, visit)).orthonormalized()
		helicopter.basis = helicopter.basis.slerp(pose, 1.0 - exp(-dt * 1.5)).orthonormalized() if near else pose
	blades = fposmod(blades + pace * dt, TAU * 10.0)
	rotor.rotation.y = blades
	tail_rotor.rotation = Vector3(blades * 1.5, 0, PI * 0.5)
