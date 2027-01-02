extends Node3D
## Everything that moves in Berlin: Leo, the trains, the clock, the lights. Places come from
## berlin_city_sights.gd. Nobody here ever touches the race, however hungry he looks.
const Berlin := preload("res://venues/berlin_city/berlin_city_route.gd")
const Bears := preload("res://venues/berlin_city/berlin_city_bear.gd")
const Zoo := preload("res://venues/berlin_city/berlin_city_zoo_life.gd")
const Fans := preload("res://venues/berlin_city/berlin_city_fans.gd")
const FOLDER := "res://assets/berlin_city/"
const NECK := Vector3(0, 1.02, 0.66)
const RUMP := Vector3(0, 0.96, -0.92)
const LEGS := [Vector3(0.14, 0.80, 0.44), Vector3(-0.14, 0.80, 0.44), Vector3(0.14, 0.80, -0.60), Vector3(-0.14, 0.80, -0.60)]
const CLOSE := 1.75 ## Never nearer to anybody than this, sideways.
enum {HOME, STROLL, CHASE, DASH, SUPPER}
const TABLE := Vector2(2.9, 5.9) ## Where he eats: metres after the middle of the stand, and from the middle of the road.

const BEATS_PER_S := 140.0 / 60.0 ## Of "See My Back", the song in the club.
const DROP := 6.11 ## Seconds into the file: here the kick comes in, and bars are counted from here.
var club_beat := 0.0 ## Where the music in the club is, 0..32. Once you hear it, the sound sets this: the lights keep time.

class Train extends RefCounted:
	var node: MultiMeshInstance3D
	var path: Callable ## metres -> Transform3D
	var length := 0.0
	var cars := 4
	var speed := 14.0
	var at := 0.0
	var pause := 0.0
	var every := 9.0

var world: Node3D
var route: Berlin
var clock := 0.0
var events: Array[String] = [] ## Read by the sound and the commentary.
var necks: Array[Node3D] = []
var trains: Array[Train] = []
var small_car: Node3D ## For the race director, tonight.
var smoke: CPUParticles3D
var wheels: Array[Node3D] = []

var bears := Bears.new()
var zoo := Zoo.new()
var leo: Node3D
var head: Node3D
var tail: Node3D
var legs: Array[Node3D] = []
var leo_state := HOME
var leo_s := 0.0 ## On the round.
var leo_lateral := 0.0
var leo_speed := 0.0
var leo_heading := 0.0
var leo_side := 1.0
var leo_near := false ## He has been beside you.
var leo_clock := 0.0
var leo_phase := 0.0
var leo_sits := 0.0 ## 0 = on four legs, 1 = on his backside.
var fans := Fans.new() ## Who eats at his favourite kiosk. Until he comes.
var leo_day_off := false ## Every other lap he stays with the sausages.
var home := Transform3D.IDENTITY ## His rock ...
var table := Transform3D.IDENTITY ## ... and his favourite kiosk.

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.berlin
	name = "BerlinLife"
	leo = (load(FOLDER + "lion.glb") as PackedScene).instantiate() as Node3D
	leo.name = "Leo"
	head = leo.get_node("Head")
	head.position = NECK
	tail = leo.get_node("Tail")
	tail.position = RUMP
	var leg := leo.get_node("Leg") as Node3D
	for place in LEGS:
		var copy := leg.duplicate() as Node3D
		copy.position = place
		leo.add_child(copy)
		legs.append(copy)
	leg.free()
	world.dress_model(leo, 220.0)
	add_child(leo)
	leo.hide()
	add_child(bears)
	bears.build(world)
	add_child(zoo)
	zoo.build(world)
	_make_trains()
	_make_car()

# --- places, called by the sights ----------------------------------------------------------------

func den(place: Transform3D) -> void:
	home = place
	if leo_state == HOME: _go_home()

func supper(place: Transform3D) -> void: table = place

func giraffes(poses: Array) -> void:
	for i in poses.size():
		var animal := (load("res://assets/ardennes/giraffe.glb") as PackedScene).instantiate() as Node3D
		animal.name = "Giraffe"
		var place: Transform3D = poses[i]
		animal.transform = Transform3D(place.basis.scaled(Vector3.ONE * (1.0 if i == 0 else 0.84)), place.origin)
		var neck := animal.get_node("Neck") as Node3D
		neck.position = Vector3(0, 2.95, 0.85)
		world.dress_model(animal, 240.0)
		add_child(animal)
		necks.append(neck)

# --- trains --------------------------------------------------------------------------------------------

func _make_trains() -> void:
	var y := 8.8
	# Along the Tiergarten, into the station and back.
	_train(Color("a8322a"), Color("d8a03a"), 330.0, 13.0, 7.0, func(m: float) -> Transform3D: return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-82.0 - m, y, Berlin.ARCH.y - 5.4)))
	_train(Color("a8322a"), Color("d8a03a"), 330.0, 12.0, 11.0, func(m: float) -> Transform3D: return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-412.0 + m, y, Berlin.ARCH.y - 10.6)))
	# Over the road at Alexanderplatz.
	_train(Color("a8322a"), Color("d8a03a"), 200.0, 11.0, 5.0, func(m: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(516.0, y, -185.0 + m)))
	# Yellow, over the Oberbaumbrücke and through Kreuzberg.
	var from: float = route.bridge.x - 2.0
	var to: float = route.span("mitte").from + 6.0
	for side in [-1.0, 1.0]:
		_train(Color("f2bd1d"), Color("e8e2d2"), to - from, 12.5, 6.0, func(m: float) -> Transform3D:
			var s := from + (m if side > 0.0 else to - from - m)
			var p := route.at(Berlin.ROUND, s, -world.works.U_AWAY + side * 1.7)
			var d := route.direction(Berlin.ROUND, s)
			p.y = world.works._rail(s) + 0.3
			return Transform3D(Basis(Vector3.UP.cross(d), Vector3.UP, d), p), 3)

func _train(low: Color, band: Color, length: float, speed: float, every: float, path: Callable, cars := 4) -> void:
	var out = world.Batch.new()
	var id := Transform3D.IDENTITY
	const LONG := 15.4
	out.block(id, Vector3(2.7, 1.05, LONG), world.lit(low, 0.14))
	out.block(id.translated(Vector3(0, 1.05, 0)), Vector3(2.68, 0.95, LONG - 0.1), world.lit(Color("ffe6b4"), 0.75))
	for k in 9: out.block(id.translated(Vector3(0, 1.05, -LONG * 0.5 + 0.2 + k * (LONG - 0.4) / 8.0)), Vector3(2.72, 0.95, 0.5 if k % 2 else 0.9), world.lit(band, 0.14))
	out.block(id.translated(Vector3(0, 2.0, 0)), Vector3(2.7, 0.55, LONG), world.lit(band, 0.14))
	out.block(id.translated(Vector3(0, 2.55, 0)), Vector3(2.3, 0.25, LONG), Color("6b6d6c"))
	for z in [-LONG * 0.5 - 0.01, LONG * 0.5 + 0.01]: for x in [-0.85, 0.85]: out.block(id.translated(Vector3(x, 0.5, z)), Vector3(0.3, 0.22, 0.06), world.lit(Color("fff4cc")))
	var train := Train.new()
	train.path = path
	train.length = length
	train.speed = speed
	train.every = every
	train.cars = cars
	train.pause = trains.size() * 2.3
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = out.mesh(null, world.paint("plain"))
	many.instance_count = cars
	train.node = MultiMeshInstance3D.new()
	train.node.name = "Train"
	train.node.multimesh = many
	train.node.custom_aabb = AABB(Vector3(-700, 0, -260), Vector3(2100, 30, 760))
	train.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	train.node.hide()
	add_child(train.node)
	trains.append(train)

## A train comes out of one building and goes into the next; only what is on the line is drawn.
func _run_trains(dt: float, me: Vector3) -> void:
	for train in trains:
		var middle: Vector3 = (train.path.call(train.length * 0.5) as Transform3D).origin
		if me.distance_to(middle) > train.length * 0.5 + 300.0:
			train.node.hide()
			continue
		if train.pause > 0.0:
			train.pause -= dt
			if train.pause > 0.0: continue
			train.at = 0.0
		train.at += train.speed * dt
		train.node.show()
		for i in train.cars:
			var m := train.at - i * 15.9
			var pose: Transform3D = train.path.call(clampf(m, 0.0, train.length))
			train.node.multimesh.set_instance_transform(i, pose if m > 0.0 and m < train.length else Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), pose.origin - Vector3.UP * 20.0))
		if train.at > train.length + train.cars * 16.0:
			train.pause = train.every
			train.node.hide()

# --- the car of the race director ---------------------------------------------------------------------------

func _make_car() -> void:
	small_car = (load(FOLDER + "runabout.glb") as PackedScene).instantiate() as Node3D
	small_car.name = "Runabout"
	small_car.scale = Vector3.ONE * 1.08
	world.dress_model(small_car, 240.0)
	var wheel := small_car.get_node("Wheel") as Node3D
	for place in [Vector3(0.66, 0.265, 1.12), Vector3(-0.66, 0.265, 1.12), Vector3(0.66, 0.265, -1.10), Vector3(-0.66, 0.265, -1.10)]:
		var copy := wheel.duplicate() as Node3D
		copy.position = place
		small_car.add_child(copy)
		wheels.append(copy)
	wheel.free()
	smoke = CPUParticles3D.new() # One of its two cylinders would like to retire.
	smoke.name = "Smoke"
	smoke.amount = 26
	smoke.lifetime = 1.6
	smoke.local_coords = false
	smoke.position = Vector3(0.4, 0.32, -2.0)
	smoke.direction = Vector3(0, 0.3, -1)
	smoke.spread = 16.0
	smoke.initial_velocity_min = 0.4
	smoke.initial_velocity_max = 1.0
	smoke.gravity = Vector3(0, 0.25, 0)
	smoke.scale_amount_min = 0.35
	smoke.scale_amount_max = 0.9
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	smoke.color_ramp = fade
	var quad := QuadMesh.new()
	var paint := StandardMaterial3D.new()
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.albedo_texture = load("res://assets/roubaix_tour/dust.png")
	paint.albedo_color = Color("7f8fae")
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	paint.billboard_keep_scale = true
	quad.material = paint
	smoke.mesh = quad
	smoke.emitting = false
	small_car.add_child(smoke)

# --- Leo -------------------------------------------------------------------------------------------------------

func reset() -> void:
	events.clear()
	leo_day_off = false
	_go_home()
	bears.reset()

## Another lap: he goes home when nobody is looking, or stays where the food is.
func new_lap() -> void:
	bears.reset()
	leo_day_off = not leo_day_off
	if leo_day_off: _sit_down()
	else: _go_home()

func _go_home() -> void:
	leo_state = HOME
	leo_clock = 0.0
	leo_speed = 0.0
	leo_sits = 1.0
	leo.visible = home != Transform3D.IDENTITY
	leo.transform = home * Transform3D(Basis(Vector3.UP, 0.15), Vector3(0.6, 0.06, 3.4))
	fans.back()

func _sit_down() -> void:
	leo_state = SUPPER
	leo_clock = 0.0
	leo_speed = 0.0
	leo_sits = 1.0
	leo.visible = table != Transform3D.IDENTITY
	leo.transform = _at_the_table()
	fans.away(leo.position)

## Beside the counter, half turned to the road: he would not want to miss the next lap.
func _at_the_table() -> Transform3D: return table * Transform3D(Basis(Vector3.UP, 0.9), Vector3(-TABLE.x, 0.015, 3.5))

## The road is his until the pavement beside it is his: nobody rides where he wants to cross.
func _way_off(ride: Node, in_m: float) -> bool:
	var riders := [[ride.progress - in_m, ride.lateral]]
	for rival in ride.convoy.rivals: if not rival.away: riders.append([rival.progress - in_m, rival.lateral])
	return not riders.any(func(rider: Array) -> bool: return rider[0] - leo_s > -5.0 and rider[0] - leo_s < 3.0 and rider[1] > leo_lateral - 0.4)

func _run_leo(dt: float, ride: Node) -> void:
	leo_clock += dt
	var in_m: float = route.lap_start(ride.way)
	var me: float = ride.progress - in_m # On the first lap; tour_ride brings you back there.
	var ends: Vector2 = ride.convoy.bunch(ride.progress) - Vector2(in_m, in_m)
	var door: float = world.works.lion_s
	var stand: float = world.works.stand_s
	ride.convoy.room_behind = 0.0
	match leo_state:
		HOME:
			if leo_day_off or home == Transform3D.IDENTITY: return
			if me > door - 52.0 and me < door + 5.0:
				leo_state = STROLL
				leo_clock = 0.0
				leo_s = door
				leo_lateral = 11.4
				leo_heading = -PI * 0.5
				events.append("leo")
		STROLL: # Through the open door, to the edge of the path: what is this then?
			leo_sits = move_toward(leo_sits, 0.0, dt * 2.0)
			var edge := route.half_width(Berlin.ROUND, door) + 1.7
			leo_speed = lerpf(leo_speed, 2.4 if leo_lateral > edge else 0.0, 1.0 - exp(-dt * 4.0))
			leo_lateral = maxf(edge, leo_lateral - leo_speed * dt)
			leo_heading = lerp_angle(leo_heading, PI * 0.5 if leo_lateral > edge + 0.1 else PI * 0.5 + 0.9 * clampf((door - me) / 12.0, -1.0, 1.0), 1.0 - exp(-dt * 4.0))
			if ends.x > door + 3.5: # The last one has passed. Now.
				leo_state = CHASE
				leo_clock = 0.0
				leo_side = 1.0
				leo_near = false
				events.append("roar")
			elif me < door - 80.0: _go_home()
		CHASE:
			ride.convoy.room_behind = 13.0 # The second motorbike suddenly keeps its distance.
			# Behind everybody as long as the path of the Zoo is narrow; on the avenue he comes beside you, once, and
			# stays there until he smells the sausages. On the right: that is where they are.
			var beside := smoothstep(3.1, 4.2, route.half_width(Berlin.ROUND, leo_s + 12.0))
			var gap := lerpf(-7.6, 0.4 + 0.5 * sin(leo_clock * 1.7), beside)
			if not leo_near and me - leo_s < 3.0:
				leo_near = true
				events.append("near")
			leo_speed = lerpf(leo_speed, clampf(ride.speed + (me + gap - leo_s) * 0.9, 1.2, maxf(20.0, ride.speed + 7.0)), 1.0 - exp(-dt * 4.0))
			_keep_apart(ride, dt, in_m, minf(ride.lateral + CLOSE + 0.3, route.half_width(Berlin.ROUND, leo_s) - 0.45))
			leo_s += leo_speed * dt
			leo_heading = lerp_angle(leo_heading, 0.0, 1.0 - exp(-dt * 6.0))
			if leo_s > stand - 9.0 - maxf(14.0, ride.speed * ride.speed / 9.0): # Time to brake.
				leo_state = DASH
				leo_clock = 0.0
				events.append("sausage")
			elif me - leo_s > 60.0 or ride.speed < 0.4 and leo_clock > 25.0: _sit_down() # You are no fun.
		DASH: # Past everybody on the right, nose in the air.
			ride.convoy.room_behind = 9.0
			var half := route.half_width(Berlin.ROUND, leo_s)
			var left := maxf(0.0, stand + TABLE.x - leo_s)
			var was := Vector2(leo_s, leo_lateral)
			var pace := minf(clampf(ride.speed + 3.5, 6.0, 17.0), sqrt(9.0 * left) + 0.5) # So that he can still stop.
			if leo_lateral > half or left < 17.0 and _way_off(ride, in_m): # Along the pavement, and then up to the counter.
				leo_lateral = move_toward(leo_lateral, half + 0.85 if left > 2.4 else TABLE.y, dt * clampf(leo_speed * 0.6, 1.5, 3.2))
			else: _keep_apart(ride, dt, in_m, half)
			leo_speed = lerpf(leo_speed, pace, 1.0 - exp(-dt * 6.0))
			leo_s = minf(leo_s + leo_speed * dt, stand + TABLE.x)
			var step := Vector2(leo_s, leo_lateral) - was
			if step.length() > 0.2 * dt: leo_heading = lerp_angle(leo_heading, atan2(-step.y, step.x), 1.0 - exp(-dt * 8.0))
			elif left < 0.01 and absf(leo_lateral - TABLE.y) < 0.01: # There. Now turn around, or he will miss the race.
				var road := route.direction(Berlin.ROUND, leo_s)
				var turn := wrapf(_at_the_table().basis.get_euler().y - atan2(road.x, road.z) - leo_heading, -PI, PI)
				leo_heading += clampf(turn, -dt * 3.4, dt * 3.4)
				leo_speed = 1.2 # For his legs.
				if absf(turn) < 0.03:
					leo_state = SUPPER
					leo_clock = 0.0
					leo_speed = 0.0
					leo_sits = 0.0
					events.append("supper")
			if leo_clock > 30.0: _sit_down()
		SUPPER: leo_sits = move_toward(leo_sits, 1.0, dt * 1.2)
	_draw_leo(dt, ride)

## He runs where there is room: never through a rider, never through you, and on the road, because
## the pavement is full of people. `wish` = where he would like to run.
func _keep_apart(ride: Node, dt: float, in_m: float, wish: float) -> void:
	var half := route.half_width(Berlin.ROUND, leo_s)
	var others := [[ride.progress - in_m, ride.lateral]]
	for rival in ride.convoy.rivals: if not rival.away: others.append([rival.progress - in_m, rival.lateral])
	var aim: float = leo_lateral
	var best := -INF
	for k in 15:
		var spot := lerpf(-half + 0.45, half - 0.45, k / 14.0)
		var room := INF
		var inside := 0.0 # With somebody between him and the sausages.
		for other in others:
			if other[0] - leo_s > 4.6 or other[0] - leo_s < -2.4: continue
			room = minf(room, absf(spot - other[1]))
			if other[1] > spot: inside = 2.5
		var worth := minf(room, CLOSE + 0.3) * 2.0 - absf(spot - wish) * 0.35 - absf(spot - leo_lateral) * 0.12 - inside
		if worth > best:
			best = worth
			aim = spot
	leo_lateral = move_toward(leo_lateral, aim, dt * 3.2)
	# Whoever is too close decides: he drops back, they do not notice.
	for other in others:
		var ahead: float = other[0] - leo_s
		if absf(ahead) < 2.7 and absf(leo_lateral - float(other[1])) < CLOSE - 0.35:
			leo_speed = minf(leo_speed, maxf(1.0, ride.speed - 2.5)) if ahead > -0.6 else leo_speed + 2.0 * dt
			leo_lateral = move_toward(leo_lateral, float(other[1]) + (CLOSE if leo_lateral >= float(other[1]) else -CLOSE), dt * 4.0)

func _draw_leo(dt: float, ride: Node) -> void:
	if leo_state in [STROLL, CHASE, DASH]:
		var p := route.at(Berlin.ROUND, leo_s, leo_lateral)
		var d := route.direction(Berlin.ROUND, leo_s)
		var leap := maxf(0.0, sin(leo_phase)) * 0.22 * clampf(leo_speed / 9.0, 0.0, 1.0)
		if leo_state == DASH: p.y += fans.kerb(Vector2(leo_s - world.works.stand_s, leo_lateral)) * smoothstep(0.0, 0.5, leo_lateral - route.half_width(Berlin.ROUND, leo_s)) # Up the kerb, and down again into the grass.
		leo.position = p + Vector3.UP * leap
		leo.rotation = Vector3(0.10 * cos(leo_phase) * clampf(leo_speed / 9.0, 0.0, 1.0), atan2(d.x, d.z) + leo_heading, 0)
		leo.show()
	leo_phase = fposmod(leo_phase + leo_speed * dt * 1.75, TAU * 20.0)
	var stride := clampf(leo_speed / 6.0, 0.0, 1.0)
	for k in 4:
		var swing := sin(leo_phase + (0.0 if k < 2 else 2.3) + (0.35 if k % 2 else 0.0)) * lerpf(0.42, 0.95, clampf(leo_speed / 9.0, 0.0, 1.0)) * stride
		legs[k].rotation.x = lerpf(swing, 0.32 if k < 2 else -1.25, leo_sits)
		legs[k].position.y = LEGS[k].y - (0.10 * leo_sits if k >= 2 else 0.0)
	if leo_sits > 0.0 and leo_state in [HOME, SUPPER]:
		var pose := (home * Transform3D(Basis(Vector3.UP, 0.15), Vector3(0.6, 0.06, 3.4))) if leo_state == HOME else _at_the_table()
		leo.transform = pose * Transform3D(Basis(Vector3.RIGHT, -0.52 * leo_sits), Vector3(0, -0.34 * leo_sits, 0))
	# He looks at you when you are near; with his mouth full he does not.
	var to: Vector3 = leo.transform.affine_inverse() * to_local(ride.game.bikes[0].global_position)
	var turn := clampf(atan2(to.x, to.z), -1.15, 1.15) if to.length() < 40.0 else 0.0
	if leo_state == SUPPER and fposmod(leo_clock, 6.0) < 3.4: turn = -0.8
	head.rotation = Vector3(0.52 * leo_sits + (0.28 * absf(sin(leo_clock * 5.0)) if leo_state == SUPPER and fposmod(leo_clock, 6.0) < 3.4 else 0.06 * sin(leo_phase)), lerp_angle(head.rotation.y, turn, 1.0 - exp(-dt * 5.0)), 0)
	tail.rotation = Vector3(-0.5 * stride + 0.35 * leo_sits, 0.5 * sin(clock * 2.2), 0)

## The camera motorbike wants the place beside you. It can have it when he is done.
func taken_left(progress: float, way: int, ahead: float) -> bool:
	var me: float = progress - route.lap_start(way)
	return leo_state in [STROLL, CHASE, DASH] or (not leo_day_off and me < world.works.stand_s and me > world.works.lion_s - ahead - 80.0)

func distance_to_leo(ride: Node) -> float: return leo.global_position.distance_to(ride.game.bikes[0].global_position) if leo.visible else INF

# --- every frame --------------------------------------------------------------------------------------------------

func follow_song(seconds: float) -> void: club_beat = fposmod((seconds - DROP) * BEATS_PER_S, 32.0)

func animate(dt: float, ride: Node) -> void:
	clock += dt
	club_beat = fposmod(club_beat + dt * BEATS_PER_S, 32.0)
	for key in ["club", "spill", "beam"]: if world.materials.has(key): world.materials[key].set_shader_parameter("beat", club_beat)
	var here: Dictionary = route.locate(ride.progress, ride.way)
	var me := route.at(here.road, here.s)
	ride.convoy.room_ahead = 0.0
	_run_leo(dt, ride)
	bears.advance(dt, ride, events)
	_run_trains(dt, me)
	var camera: Vector3 = to_local(ride.game.camera.global_position)
	zoo.advance(dt, me, camera, ride.speed)
	if here.road == Berlin.ROUND: fans.advance(dt, leo.position, leo_s, leo_speed if leo_state == DASH or leo_state == CHASE and leo_s > world.works.stand_s - 70.0 else 0.0, here.s, camera)
	for i in necks.size():
		var animal := necks[i].get_parent() as Node3D
		var toward := animal.transform.affine_inverse() * camera
		necks[i].rotation = Vector3(0.10 + 0.07 * sin(clock * 0.8 + i * 2.0), lerp_angle(necks[i].rotation.y, clampf(atan2(toward.x, toward.z), -0.9, 0.9) * 0.8, 1.0 - exp(-dt * 1.4)), 0.05 * sin(clock * 0.6 + i))
	var works = world.works
	var on := fposmod(clock, 2.4) < 1.3
	for lamp in works.beacons: lamp.visible = on
	if is_instance_valid(works.clock_ring): works.clock_ring.rotation.y = clock * 0.12
	if works.roof_paint != null: works.roof_paint.albedo_color = Color.from_hsv(0.62 + 0.16 * sin(clock * 0.11) + 0.05 * sin(clock * 0.31), 0.62, 0.82)
	for wheel in wheels: wheel.rotation.x = fposmod(wheel.rotation.x + ride.convoy.car.speed / 0.286 * dt, TAU)
	smoke.emitting = small_car.is_visible_in_tree() and ride.convoy.car.speed > 1.0
