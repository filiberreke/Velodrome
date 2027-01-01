extends Node3D
## What moves in the Zoo: eight ponies, of which one thinks it is a racehorse; ducks with their young;
## the roundabout; and eyes behind dark windows. Places come from berlin_city_zoo.gd.
const Berlin := preload("res://venues/berlin_city/berlin_city_route.gd")
const FOLDER := "res://assets/berlin_city/"
const NECK := Vector3(0, 0.80, 0.44) ## Hinges of a pony: the same numbers are in build_berlin.py.
const LEGS := [Vector3(0.15, 0.54, 0.33), Vector3(-0.15, 0.54, 0.33), Vector3(0.16, 0.55, -0.42), Vector3(-0.16, 0.55, -0.42)]
const GRAZES := 1.62 ## How far a neck bends to the grass.
const LANE := 6.2 ## The racer runs here, just behind the fence ...
const LAP := 17.5 ## ... from one end of the meadow to the other and back.
const AWAKE := 210.0 ## Beyond this nobody sees them move.
const HORSES := 8

var world: Node3D
var route: Berlin
var clock := 0.0
var meadow := Transform3D.IDENTITY
var herd: Array[Dictionary] = []
var racer_x := LAP
var racer_speed := 0.0
var racer_heading := 0.0
var gait := 0.0
var pond := {}
var flock: Array[Dictionary] = []
var turning: Node3D
var horses: MultiMeshInstance3D
var stare: MultiMeshInstance3D
var _parts := {}

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.berlin
	name = "ZooLife"

func _many(mesh: Mesh, count: int, where: Transform3D, reach: Vector3, view := AWAKE) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.transform = where
	node.custom_aabb = AABB(-reach, reach * 2.0)
	node.visibility_range_end = view
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

# --- ponies ----------------------------------------------------------------------------------------------------

func ponies(place: Transform3D) -> void:
	meadow = place
	# [x, z, looks this way, size, coat]. The first is the racer.
	for item in [[LAP, LANE, 0.0, 1.02, "Fox"], [-3.2, 0.4, 0.9, 1.0, "Patch"], [6.6, 2.4, 2.3, 0.94, "Patch"], [9.8, -1.2, -0.7, 1.05, "Fox"], [-9.4, 1.4, 1.7, 1.0, "Fox"], [-15.2, 2.6, -1.1, 0.96, "Patch"], [0.6, -3.6, 0.2, 1.04, "Patch"], [8.6, -0.1, 2.0, 0.62, "Fox"]]:
		herd.append({"at": Vector3(item[0], 0.05, item[1]), "turn": item[2], "size": item[3], "coat": item[4], "pitch": GRAZES, "yaw": 0.0, "late": herd.size() * 2.37})
	for coat in ["Fox", "Patch"]:
		var count := herd.filter(func(pony: Dictionary) -> bool: return pony.coat == coat).size()
		for part in ["Body", "Neck", "Leg"]: _parts[coat + part] = _many(world.works.zoo._mesh("pony.glb", coat + part), count * (4 if part == "Leg" else 1), place, Vector3(21, 3, 9))
	_draw_ponies()

func _run_ponies(dt: float, camera: Vector3, me: Vector3, speed: float) -> void:
	var rider := meadow.affine_inverse() * me
	var near := absf(rider.x) < 34.0 and absf(rider.z) < 24.0
	# The racer waits at the near end, runs along with you, loses, and walks back as if nothing happened.
	var wish := 0.0
	if near and rider.x < racer_x + 7.0 and racer_x > -LAP: wish = -clampf(speed * 0.94, 3.0, 9.6)
	elif not near and racer_x < LAP - 0.1: wish = 1.3
	racer_speed = move_toward(racer_speed, wish, dt * (9.0 if absf(wish) > 2.0 else 5.0))
	if racer_x + racer_speed * dt < -LAP: racer_speed = 0.0
	racer_x = clampf(racer_x + racer_speed * dt, -LAP, LAP)
	if absf(racer_speed) > 0.2: racer_heading = lerp_angle(racer_heading, signf(racer_speed) * PI * 0.5, 1.0 - exp(-dt * 6.0))
	elif not near: racer_heading = lerp_angle(racer_heading, -PI * 0.5 + 0.4, 1.0 - exp(-dt * 0.8))
	gait = fposmod(gait + racer_speed * dt * 2.9, TAU)
	var eye := meadow.affine_inverse() * camera
	for i in herd.size():
		var pony: Dictionary = herd[i]
		var phase := fposmod(clock * 0.13 + pony.late, 1.0)
		var bend := GRAZES * smoothstep(0.0, 0.12, phase) * (1.0 - smoothstep(0.78, 0.9, phase)) + 0.05 * sin(clock * 5.0 + i * 1.7) * smoothstep(0.12, 0.2, phase)
		var look := 0.0
		if i == 0:
			pony.at = Vector3(racer_x, 0.05, LANE)
			pony.turn = racer_heading
			bend = 0.16 + 0.10 * sin(gait) if absf(racer_speed) > 0.2 else 0.0 if near else bend
		elif near and i != 4: # Number five has seen cyclists before.
			bend = 0.0
			var toward: Vector3 = Vector3(eye.x - pony.at.x, 0, eye.z - pony.at.z).rotated(Vector3.UP, -pony.turn)
			look = clampf(atan2(toward.x, toward.z), -1.0, 1.0)
		pony.pitch = lerpf(pony.pitch, bend, 1.0 - exp(-dt * 3.5))
		pony.yaw = lerpf(pony.yaw, look, 1.0 - exp(-dt * 2.5))
	_draw_ponies()

func _draw_ponies() -> void:
	var next := {"Fox": 0, "Patch": 0}
	for i in herd.size():
		var pony: Dictionary = herd[i]
		var n: int = next[pony.coat]
		next[pony.coat] += 1
		var runs := clampf(absf(racer_speed) / 7.0, 0.0, 1.0) if i == 0 else 0.0
		var body := Transform3D(Basis(Vector3.UP, pony.turn).scaled(Vector3.ONE * pony.size), pony.at + Vector3.UP * 0.09 * runs * absf(sin(gait)))
		body = body.rotated_local(Vector3.RIGHT, 0.06 * runs * sin(gait + 0.6))
		_parts[pony.coat + "Body"].multimesh.set_instance_transform(n, body)
		_parts[pony.coat + "Neck"].multimesh.set_instance_transform(n, body * Transform3D(Basis.from_euler(Vector3(pony.pitch, pony.yaw * 0.9, 0)), NECK))
		for k in 4: # A canter: hind legs first, the front ones a little later.
			var swing := (0.25 + 0.55 * runs) * sin(gait + [2.2, 1.5, 0.5, -0.2][k]) * clampf(absf(racer_speed), 0.0, 1.0) if i == 0 else 0.0
			_parts[pony.coat + "Leg"].multimesh.set_instance_transform(n * 4 + k, body * Transform3D(Basis(Vector3.RIGHT, swing), LEGS[k]))

# --- ducks ---------------------------------------------------------------------------------------------------------

func ducks(centre: Vector3, half: Vector2, isle: Vector3) -> void:
	pond = {"centre": centre, "half": half, "isle": isle}
	for i in 4: flock.append({"kind": "Drake", "angle": i * 1.7, "ring": 0.62 + 0.07 * (i % 3), "pace": 0.34 if i % 2 else -0.28, "size": 1.35})
	for i in 3: flock.append({"kind": "Hen", "angle": 0.9 + i * 2.2, "ring": 0.70 + 0.08 * (i % 2), "pace": 0.30 if i != 1 else -0.33, "size": 1.35})
	for i in 5: flock.append({"kind": "Chick", "angle": 0.9 - 0.062 * (i + 1.2), "ring": 0.70, "pace": 0.30, "size": 1.5}) # All behind the first one.
	for kind in ["Drake", "Hen", "Chick"]: _parts[kind] = _many(world.works.zoo._mesh("duck.glb", kind), flock.filter(func(bird: Dictionary) -> bool: return bird.kind == kind).size(), Transform3D(Basis.IDENTITY, centre), Vector3(half.x, 1.0, half.y))

func _swim(_dt: float) -> void:
	var next := {"Drake": 0, "Hen": 0, "Chick": 0}
	for i in flock.size():
		var bird: Dictionary = flock[i]
		var angle: float = bird.angle + bird.pace * clock * 0.11
		var r: Vector2 = pond.half * (bird.ring + 0.06 * sin(angle * 3.0))
		var p := Vector3(cos(angle) * r.x, 0, sin(angle) * r.y)
		var d := Vector3(-sin(angle) * r.x, 0, cos(angle) * r.y) * signf(bird.pace)
		var pose := Transform3D(Basis(Vector3.UP, atan2(d.x, d.z) + 0.10 * sin(clock * 1.9 + i)).scaled(Vector3.ONE * bird.size), p + Vector3.UP * 0.012 * sin(clock * 2.3 + i * 1.3))
		var dive := fposmod(clock * 0.09 + i * 0.31, 1.0) # Heads down, tails up.
		if bird.kind != "Chick" and dive < 0.14: pose = pose.rotated_local(Vector3.RIGHT, 1.25 * sin(PI * dive / 0.14))
		_parts[bird.kind].multimesh.set_instance_transform(next[bird.kind], pose)
		next[bird.kind] += 1

# --- the roundabout ---------------------------------------------------------------------------------------------------

func roundabout(place: Transform3D) -> void:
	turning = Node3D.new()
	turning.name = "Roundabout"
	turning.transform = place
	add_child(turning)
	var out = world.Batch.new()
	var lit: Callable = world.lit
	const R := 5.5
	const SIDES := 16
	for k in SIDES:
		var a := Vector3(cos(TAU * k / SIDES), 0, sin(TAU * k / SIDES))
		var b := Vector3(cos(TAU * (k + 1) / SIDES), 0, sin(TAU * (k + 1) / SIDES))
		var stripe: Color = Color("d2352c") if k % 2 else Color("f6efdf")
		var up := Vector3.UP
		out.triangle(Vector3.ZERO + up * 0.18, a * R + up * 0.18, b * R + up * 0.18, up, lit.call(Color("d8b47a"), 0.34))
		out.quad(a * R, b * R, b * R + up * 0.18, a * R + up * 0.18, a + b, lit.call(Color("e0a526"), 0.4))
		out.quad(a * (R + 0.3) + up * 3.5, b * (R + 0.3) + up * 3.5, b * 0.5 + up * 5.4, a * 0.5 + up * 5.4, a + b + up, lit.call(stripe, 0.36))
		out.quad(a * (R + 0.3) + up * 3.5, b * (R + 0.3) + up * 3.5, b * 0.9 + up * 3.7, a * 0.9 + up * 3.7, -up, lit.call(Color("ffe3b0"), 0.5))
		out.quad(a * (R + 0.32) + up * 2.95, b * (R + 0.32) + up * 2.95, b * (R + 0.32) + up * 3.55, a * (R + 0.32) + up * 3.55, a + b, lit.call(Color("1d5b9e") if k % 2 else Color("e0a526"), 0.42))
		for t in [0.0, 0.5]: out.block(Transform3D(Basis.IDENTITY, a.lerp(b, t) * (R + 0.38) + up * 2.86), Vector3.ONE * 0.13, lit.call(Color("fff0c8"), 1.0))
		for y in [0.18, 1.9]: out.quad(a * 0.9 + up * y, b * 0.9 + up * y, b * 0.9 + up * (y + 1.72), a * 0.9 + up * (y + 1.72), a + b, lit.call(Color("7fb8e0") if (k + int(y)) % 2 else Color("f4e2b0"), 0.55))
	out.block(Transform3D(Basis.IDENTITY, Vector3.UP * 5.3), Vector3(0.1, 1.2, 0.1), Color("e0a526"))
	out.block(Transform3D(Basis.IDENTITY, Vector3(0.45, 6.1, 0)), Vector3(0.8, 0.4, 0.04), lit.call(Color("d2352c"), 0.4))
	for k in HORSES:
		var p := Vector3(cos(TAU * k / HORSES), 0, sin(TAU * k / HORSES)) * 4.1
		out.bar(p + Vector3.UP * 0.18, p + Vector3.UP * 3.6, 0.07, lit.call(Color("f0c860"), 0.5))
	var node := MeshInstance3D.new()
	node.mesh = out.mesh(null, world.paint("plain"))
	node.visibility_range_end = 320.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turning.add_child(node)
	horses = _many(world.works.zoo._mesh("pony.glb", "Whole"), HORSES, Transform3D.IDENTITY, Vector3(6, 4, 6), 260.0)
	horses.reparent(turning, false)
	_ride_round()

func _ride_round() -> void:
	for k in HORSES:
		var a := TAU * k / HORSES
		horses.multimesh.set_instance_transform(k, Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 4.1, 0.62 + 0.28 * sin(clock * 1.7 + k * PI * 0.75), sin(a) * 4.1)))

# --- eyes --------------------------------------------------------------------------------------------------------------

const WINDOWS := [-6.5, -3.9, -1.3, 3.9, 6.5]
func eyes(place: Transform3D) -> void:
	var out = world.Batch.new()
	for x in [-0.11, 0.11]:
		for k in 10: out.triangle(Vector3(x, 0, 0), Vector3(x + cos(TAU * k / 10.0) * 0.085, sin(TAU * k / 10.0) * 0.085, 0), Vector3(x + cos(TAU * (k + 1) / 10.0) * 0.085, sin(TAU * (k + 1) / 10.0) * 0.085, 0), Vector3.BACK, Color("ffe65a"))
		out.quad(Vector3(x - 0.018, -0.065, 0.004), Vector3(x + 0.018, -0.065, 0.004), Vector3(x + 0.018, 0.065, 0.004), Vector3(x - 0.018, 0.065, 0.004), Vector3.BACK, Color("0a0d1e"))
	stare = _many(out.mesh(null, world.glow_paint()), WINDOWS.size() * 2, place, Vector3(8, 4, 4), 150.0)

func _blink() -> void:
	for i in WINDOWS.size() * 2:
		var beat := fposmod(clock * (0.21 + 0.017 * i) + i * 0.43, 1.0)
		var open := 0.04 if beat < 0.045 or (i % 3 == 0 and beat > 0.09 and beat < 0.13) else 1.0
		var hop := floorf(clock * (0.21 + 0.017 * i) + i * 0.43) # After each blink they are somewhere else.
		var x: float = WINDOWS[i / 2] + 0.55 * sin(hop * 2.1 + i * 1.9)
		stare.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1, open, 1) * (1.0 + 0.5 * (i % 3) * 0.5)), Vector3(x, 1.9 + 0.55 * sin(hop * 3.3 + i), 3.04)))

# --- every frame ---------------------------------------------------------------------------------------------------------

func advance(dt: float, me: Vector3, camera: Vector3, speed: float) -> void:
	clock += dt
	if not herd.is_empty() and me.distance_to(meadow.origin) < AWAKE: _run_ponies(dt, camera, me, speed)
	if not pond.is_empty() and me.distance_to(pond.centre) < AWAKE: _swim(dt)
	if turning != null and me.distance_to(turning.position) < 260.0:
		turning.rotation.y = fposmod(turning.rotation.y - dt * 0.42, TAU)
		_ride_round()
	if stare != null and me.distance_to(stare.position) < 150.0: _blink()
