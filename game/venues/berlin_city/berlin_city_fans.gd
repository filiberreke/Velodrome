extends RefCounted
## The people at the sausage stand. They see a lion coming, throw their hands up and make way, just before he
## is there: into the grass on both sides of the stand. From a safe distance they watch him eat.
## They wear the clothes of crowd_kit.gd and its shader, with legs that can run.

const Berlin := preload("res://venues/berlin_city/berlin_city_route.gd")
const Crowd := preload("res://crowd_kit.gd")
enum {STANDS, JUMPS, RUNS, WATCHES}
const POSES := ["stand_f_drink", "stand_m_drink", "stand_m_clap", "stand_m_cheer"]
const PANIC := "stand_m_cheer" ## His arms hang down until he sees the lion. The others hold on to their drinks.
const DETAIL := [12.0, 40.0] ## Metres from the camera at which a person gets simpler, as in tour_kit.gd.
const FAST := 5.4
const SEEN := 260.0
const TREES_M := 12.0 ## The row of trees along this street, see _juni() in berlin_city_world.gd.
## Around the stand, in metres after it and metres from the middle of the road; and where they look, 0 = at the road.
const GUESTS := [[6.5, 7.3, 1.5], [5.6, 6.3, -2.6], [-6.5, 7.4, -1.5], [-5.6, 6.3, 2.6], [1.2, 7.0, PI], [-0.3, 6.9, PI]]
## Goes into crowd.gdshader: alpha 2 = stands with his arms down, 1 = stands, 0.6 = runs. Arms from the
## shoulder, legs from the hip, shins from the knee.
const ANCHOR := "	VERTEX.y += idle + b"
const RUN := """	float calm = clamp(COLOR.a - 1.0, 0.0, 1.0);
	if (calm > 0.01) {
		float arm = -2.78 * calm * sign(VERTEX.x) * smoothstep(0.155, 0.185, abs(VERTEX.x)) * smoothstep(1.34, 1.44, VERTEX.y);
		vec2 from = vec2(0.20 * sign(VERTEX.x), 1.41);
		vec2 to = VERTEX.xy - from;
		VERTEX.xy = from + vec2(to.x * cos(arm) - to.y * sin(arm), to.x * sin(arm) + to.y * cos(arm));
		NORMAL.xy = vec2(NORMAL.x * cos(arm) - NORMAL.y * sin(arm), NORMAL.x * sin(arm) + NORMAL.y * cos(arm));
	}
	float run = COLOR.a > 0.5 ? clamp((1.0 - COLOR.a) * 2.5, 0.0, 1.0) : 0.0;
	if (run > 0.01) {
		float at = TIME * (14.0 + 2.0 * v_custom.g) + 40.0 * v_custom.r;
		float side = clamp(VERTEX.x / 0.05, -1.0, 1.0);
		float mine = int(UV.x * 16.0) == 2 ? 0.0 : run * (1.0 - smoothstep(0.22, 0.28, abs(VERTEX.x))); // Not the shirt.
		float knee = 1.2 * mine * max(0.0, -cos(at) * side) * smoothstep(0.54, 0.42, VERTEX.y);
		float hip = 0.85 * mine * sin(at) * side * smoothstep(0.91, 0.78, VERTEX.y);
		vec2 leg = vec2(VERTEX.y - 0.48, VERTEX.z);
		leg = vec2(leg.x * cos(knee) - leg.y * sin(knee) + 0.48 - 0.92, leg.x * sin(knee) + leg.y * cos(knee));
		VERTEX.yz = vec2(leg.x * cos(hip) - leg.y * sin(hip) + 0.92, leg.x * sin(hip) + leg.y * cos(hip));
		VERTEX.z += 0.16 * run * max(0.0, VERTEX.y - 0.5);
		VERTEX.y += 0.07 * run * abs(cos(at));
	}
"""

class Person extends RefCounted:
	var pose := ""
	var look: Array
	var home := Vector2.ZERO ## (Metres after the stand, lateral.)
	var gaze := 0.0
	var way: Array[Vector2] = [] ## Where he runs to, with a corner on the way if the stand is in between.
	var nerve := 0.0 ## 0..1: who jumps first.
	var at := Vector2.ZERO
	var yaw := 0.0
	var state := STANDS
	var clock := 0.0
	var speed := 0.0
	var leg := 0
	var calm := 1.0 ## 0 = hands in the air.

var people: Array[Person] = []
var world: Node3D
var route: Berlin
var stand := 0.0
var material: ShaderMaterial
var nodes := {} ## Pose -> a MultiMeshInstance3D for each level of detail.
var busy := false ## Somebody is on his way.
var far := false ## Drawn for the last time from far away.

## Called by the sights, when the stand is there.
func place(owner_world: Node3D, stand_s: float) -> void:
	world = owner_world
	route = world.berlin
	stand = stand_s
	var rng := RandomNumberGenerator.new() # His own: nothing else in the city moves because of them.
	rng.seed = 2902
	for spot in GUESTS: _add(rng, Vector2(spot[0], spot[1]), spot[2], POSES[[0, 3, 2, 3, 1, 3][people.size()]])
	var edge := route.half_width(Berlin.ROUND, stand)
	for from in [-22.0, 8.6]:
		var s: float = from
		while s < (-8.0 if from < 0.0 else 14.0):
			_add(rng, Vector2(s, edge + 0.6 + rng.randf_range(-0.1, 0.2)), rng.randf_range(0.0, 0.7), POSES[[0, 3, 1, 3, 2][people.size() % 5]])
			s += rng.randf_range(1.3, 2.3)
	material = ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = Crowd.CROWD_SHADER.code.replace(ANCHOR, RUN + ANCHOR)
	var middle := route.at(Berlin.ROUND, stand - 4.0, 8.0)
	for pose: String in POSES:
		nodes[pose] = []
		for lod in 3:
			var key: String = Crowd.FarMesh.posture(pose) if lod == Crowd.FAR_LOD else pose
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_colors = true
			many.use_custom_data = true
			many.mesh = world.crowd._outfit(key, lod)
			many.instance_count = people.size()
			many.visible_instance_count = 0
			var node := MultiMeshInstance3D.new()
			node.name = "Fans %s L%d" % [pose, lod]
			node.multimesh = many
			node.material_override = material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.position = middle
			node.custom_aabb = AABB(Vector3(-24, -1, -24), Vector3(48, 5, 48))
			node.visibility_range_end = SEEN
			node.set_meta("crowd_role", [key, lod]) # So they dress for the weather with everybody else.
			world.add_child(node)
			nodes[pose].append(node)
	back()

func _add(rng: RandomNumberGenerator, home: Vector2, gaze: float, pose: String) -> void:
	var person := Person.new()
	person.home = home
	person.gaze = gaze
	person.pose = pose
	person.look = world.crowd.random_look(rng)
	person.nerve = rng.randf()
	if absf(home.x) < 4.0: person.way.append(Vector2(4.3, 8.0)) # Around the corner of the stand.
	var side := -1.0 if home.x < -4.0 else 1.0
	var best := Vector2(home.x, 9.5)
	for i in 80:
		var x := home.x + rng.randf_range(-1.5, 2.5) if absf(home.x) > 7.0 else side * rng.randf_range(7.5, 13.0)
		var spot := Vector2(side * clampf(x * side, 7.5, 24.0), rng.randf_range(9.2, 13.0))
		var tree := Vector2((roundf((stand + spot.x) / TREES_M - 0.5) + 0.5) * TREES_M - stand, 11.0)
		if spot.distance_to(tree) < 1.3 or people.any(func(other: Person) -> bool: return other.way[-1].distance_to(spot) < 1.2): continue
		best = spot
		break
	person.way.append(best)
	people.append(person)

## As if nothing ever happened.
func back() -> void:
	for person in people:
		person.at = person.home
		person.state = STANDS
		person.calm = 1.0
		person.speed = 0.0
		person.yaw = _road_yaw() + person.gaze
	busy = false
	far = false

## He is at the table already: nobody is waiting for him there.
func away(lion: Vector3) -> void:
	for person in people:
		person.at = person.way[-1]
		person.state = WATCHES
		person.speed = 0.0
		person.clock = 9.0
		person.calm = 1.0
		person.yaw = _yaw_to(person, lion)
	busy = false
	far = false

func _road_yaw() -> float:
	var toward := -route.right(Berlin.ROUND, stand)
	return atan2(toward.x, toward.z)

func spot(person: Person) -> Vector3: return route.at(Berlin.ROUND, stand + person.at.x, person.at.y)

func _yaw_to(person: Person, target: Vector3) -> float:
	var toward := target - spot(person)
	return atan2(toward.x, toward.z)

## `lion`: where he is, and `pace` his speed when he is on his way to the sausages; 0 = no danger.
func advance(dt: float, lion: Vector3, lion_s: float, pace: float, me: float, camera: Vector3) -> void:
	if people.is_empty() or absf(me - stand) > SEEN + 30.0 and far and not busy: return
	busy = false
	for person in people:
		person.clock += dt
		person.calm = move_toward(person.calm, 1.0 if person.state == STANDS or person.state == WATCHES and person.clock > 0.8 + 1.6 * person.nerve else 0.0, dt * (7.0 if person.state == JUMPS else 2.5))
		match person.state:
			STANDS: # One second before he is there. Whoever has to go around the stand, looks up earlier.
				var left := stand + person.home.x - lion_s
				if pace > 0.0 and left < pace * (0.95 + 0.3 * person.nerve + 0.7 * (person.way.size() - 1)) + 2.5:
					person.state = JUMPS
					person.clock = 0.0
					person.leg = 0
			JUMPS:
				busy = true
				person.yaw = lerp_angle(person.yaw, _yaw_to(person, lion), 1.0 - exp(-dt * 14.0))
				if person.clock > 0.16 + 0.10 * (1.0 - person.nerve): person.state = RUNS
			RUNS:
				busy = true
				person.speed = minf(FAST, person.speed + 17.0 * dt)
				var gap: Vector2 = person.way[person.leg] - person.at
				var last := person.leg == person.way.size() - 1
				if last: person.speed = minf(person.speed, 1.2 + gap.length() * 3.0)
				if gap.length() < (0.12 if last else 0.6):
					if last:
						person.state = WATCHES
						person.clock = 0.0
					else: person.leg += 1
				else:
					person.at += gap.normalized() * minf(person.speed * dt, gap.length())
					var ahead := route.direction(Berlin.ROUND, stand) * gap.x + route.right(Berlin.ROUND, stand) * gap.y
					person.yaw = lerp_angle(person.yaw, atan2(ahead.x, ahead.z), 1.0 - exp(-dt * 12.0))
			WATCHES: # And is he not coming after us?
				person.speed = move_toward(person.speed, 0.0, dt * 9.0)
				person.yaw = lerp_angle(person.yaw, _yaw_to(person, lion), 1.0 - exp(-dt * 5.0))
	_draw(camera)

## The pavement stops on both sides of the stand, and behind it grass begins.
func kerb(at: Vector2) -> float: return 0.095 * smoothstep(8.4, 9.2, absf(at.x)) * (1.0 - smoothstep(7.2, 7.8, at.y))

func _draw(camera: Vector3) -> void:
	var kit: Crowd = world.crowd
	for key in ["excitement", "snowfall"]: # Cheers and snow are for everybody.
		var value = kit.material.get_shader_parameter(key)
		if value != null: material.set_shader_parameter(key, value)
	var count := {}
	for pose in POSES: count[pose] = [0, 0, 0]
	far = true
	for person in people:
		var p := spot(person)
		var away_m := camera.distance_to(p)
		var lod := 0 if away_m < DETAIL[0] else 1 if away_m < DETAIL[1] else 2
		if away_m < SEEN: far = false
		p.y += kerb(person.at)
		if person.state == JUMPS: p.y += 0.22 * sin(PI * clampf(person.clock / 0.18, 0.0, 1.0))
		var node: MultiMeshInstance3D = nodes[person.pose][lod]
		var index: int = count[person.pose][lod]
		count[person.pose][lod] += 1
		node.multimesh.set_instance_transform(index, Transform3D(Basis(Vector3.UP, person.yaw), p - node.position))
		node.multimesh.set_instance_color(index, Color(person.look[0], 1.0 + (person.calm if person.pose == PANIC else 0.0) - 0.4 * clampf(person.speed / FAST, 0.0, 1.0) * (1.0 - person.calm if person.pose == PANIC else 1.0)))
		node.multimesh.set_instance_custom_data(index, person.look[1])
	for pose in POSES:
		for lod in 3: nodes[pose][lod].multimesh.visible_instance_count = count[pose][lod]
