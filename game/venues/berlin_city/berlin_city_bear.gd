extends Node3D
## Two plinths in Kreuzberg, and two bears. One does his job. The other one stands at the snack bar
## across the street, and has to run for it when the race comes: between the first motorbike and the
## first rider, up on his plinth, and freeze. Fur becomes bronze, but the sandwich is still in his paw.

const Berlin := preload("res://venues/berlin_city/berlin_city_route.gd")
enum { EATS, DROPS, RUNS, LEAPS, STANDS, PEEKS, CAUGHT }
const HIP := 0.92
const PLINTH := 0.95 ## Height of the stone.
const PACE := 9.5
const SIZE := 1.18 ## Well fed.
# How he holds himself: body, head (x, y), jaw, upper arms (x, inwards), fore arms, legs. Upright is a quarter turn.
const POSES := {
	"walk": [-0.06, 0.10, 0.0, 0.0, 0.06, 0.0, 0.0, 0.0],
	"eat": [-1.40, 1.32, 0.0, 0.1, 0.12, -0.42, -1.50, 0.0],
	"statue": [-1.50, 1.42, 0.0, 0.0, 0.56, -0.10, -0.62, 0.0]}

class Bear extends RefCounted:
	var top := Node3D.new()
	var body: Node3D
	var head: Node3D
	var jaw: Node3D
	var arms: Array[Node3D] = []
	var paws: Array[Node3D] = []
	var legs: Array[Node3D] = []
	var snack: Node3D
	var skin: ShaderMaterial
	var pose: Array = POSES.walk.duplicate()

	func _init(source: Node3D, paint: ShaderMaterial) -> void:
		skin = paint
		top.scale = Vector3.ONE * SIZE
		body = _joint(source, "Body", Vector3(0, HIP, 0), top)
		head = _joint(source, "Head", Vector3(0, 0.16, 1.20), body)
		jaw = _joint(source, "Jaw", Vector3(0, -0.075, 0.28), head)
		for side in [1.0, -1.0]:
			arms.append(_joint(source, "Arm", Vector3(0.29 * side, -0.02, 0.92), body))
			paws.append(_joint(source, "Paw", Vector3(0, -0.46, 0), arms[-1]))
			legs.append(_joint(source, "Leg", Vector3(0.25 * side, 0.86, 0), top))
		snack = _joint(source, "Snack", Vector3(0, -0.50, 0.05), paws[0])
		for part: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
			part.material_override = skin
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.visibility_range_end = 260.0

	func _joint(source: Node3D, part: String, at: Vector3, parent: Node3D) -> Node3D:
		var node := source.get_node(part).duplicate() as Node3D
		parent.add_child(node)
		node.position = at
		return node

	## Towards another pose; share 1 = at once.
	func hold(name: String, share: float) -> void:
		for i in pose.size(): pose[i] = lerpf(pose[i], POSES[name][i], share)

	func stand(where: Transform3D) -> void: top.transform = where.scaled_local(Vector3.ONE * SIZE)

	func bronze(value: float) -> void: skin.set_shader_parameter("bronze", value)

	## Puts every joint where the pose wants it. `stride` 0..1 with its phase; `bite` 0..1.
	func draw(stride: float, phase: float, bite: float, look: float) -> void:
		body.rotation.x = pose[0] + 0.10 * cos(phase) * stride
		body.position.y = HIP + 0.10 * absf(sin(phase)) * stride
		var upright := clampf(-pose[0] / 1.4, 0.0, 1.0)
		head.rotation = Vector3(pose[1] + 0.10 * bite, 0, look * upright) # Upright his neck turns around the other axis.
		if upright < 0.5: head.rotation = Vector3(pose[1], look, 0)
		jaw.rotation.x = pose[3] + 0.30 * bite
		for k in 2:
			var side := 1.0 if k == 0 else -1.0
			var swing := 0.85 * stride
			arms[k].rotation = Vector3(pose[4] + swing * sin(phase + 0.4 * k) - (0.10 * side if upright > 0.9 else 0.0), 0, pose[5] * side)
			paws[k].rotation.x = pose[6] - stride * 0.7 * maxf(0.0, cos(phase + 0.4 * k)) - 0.10 * bite
			legs[k].rotation.x = pose[7] + swing * sin(phase + 2.5 + 0.4 * k)
			legs[k].position.y = 0.86 + body.position.y - HIP

var world: Node3D
var route: Berlin
var late: Bear ## The hungry one ...
var good: Bear ## ... and his colleague.
var state := EATS
var clock := 0.0
var s := 0.0
var lateral := 0.0
var heading := 0.0
var speed := 0.0
var phase := 0.0
var metal := 0.0
var from := Transform3D.IDENTITY ## Where his leap began.
var bar := Vector2.ZERO ## (station, lateral) of his place at the snack bar ...
var stone := Vector2.ZERO ## ... of his plinth ...
var second := Vector2.ZERO ## ... and of the other one.
var note: Node3D ## "Back in a minute", while he is away.
var ready_ := false

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.berlin
	name = "BerlinBears"
	var source := (load("res://assets/berlin_city/bear.glb") as PackedScene).instantiate() as Node3D
	late = Bear.new(source, _paint())
	good = Bear.new(source, _paint())
	source.free()
	for bear in [late, good]: add_child(bear.top)
	good.snack.hide()
	good.hold("statue", 1.0)
	good.bronze(1.0)
	good.draw(0.0, 0.0, 0.0, 0.0)
	hide()

func _paint() -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://venues/berlin_city/berlin_city_bear.gdshader")
	paint.set_shader_parameter("grain", world.paint("plain").get_shader_parameter("grain"))
	return paint

## Called by the sights, when the snack bar and the plinths stand.
func place(at_bar: Vector2, at_stone: Vector2, at_second: Vector2, paper: Node3D) -> void:
	bar = at_bar
	stone = at_stone
	second = at_second
	note = paper
	good.stand(_on_stone(second))
	ready_ = true
	show()
	reset()

func reset() -> void:
	if not ready_: return
	state = EATS
	clock = 0.0
	speed = 0.0
	metal = 0.0
	note.show()
	s = bar.x
	lateral = bar.y
	late.hold("eat", 1.0)
	late.bronze(0.0)
	late.stand(_at_bar())
	heading = _at_bar().basis.get_euler().y

## Both face the road, half turned to whoever comes.
func _on_stone(spot: Vector2) -> Transform3D:
	var towards := -route.right(Berlin.ROUND, spot.x) * 0.62 - route.direction(Berlin.ROUND, spot.x) * 0.78
	return Transform3D(Basis(Vector3.UP, atan2(towards.x, towards.z)), _ground(spot.x, spot.y) + Vector3.UP * PLINTH)

func _at_bar() -> Transform3D:
	var towards := route.right(Berlin.ROUND, bar.x) * 0.75 - route.direction(Berlin.ROUND, bar.x) * 0.66
	return Transform3D(Basis(Vector3.UP, atan2(towards.x, towards.z)), _ground(bar.x, bar.y))

func _ground(station: float, side: float) -> Vector3:
	var half := route.half_width(Berlin.ROUND, station)
	return route.at(Berlin.ROUND, station, side) + Vector3.UP * (0.12 * smoothstep(half, half + 0.5, absf(side)))

## Is there a gap in the race that is wide enough for a bear? He is on the road from 0.6 to 1.7 s
## and on his stone after 2.4 s. He goes behind the car and the motorbike, right in front of the riders.
## 1 = now, 0 = wait, -1 = too late.
func _gap(ride: Node) -> int:
	var crossing := (bar.x + stone.x) * 0.5 + route.lap_start(ride.way)
	var front: float = ride.convoy.bunch(ride.progress).y
	var riders := (crossing - front) / maxf(ride.speed, 5.0)
	if riders < 2.25: return -1
	for mover in [ride.convoy.lead, ride.convoy.car]:
		if mover.away or mover.progress < front + 1.0: continue # Beside you he comes with the riders.
		if (crossing - mover.progress) / maxf(mover.speed, 5.0) > 0.5: return 0
	return 1 if riders < 2.7 else 0

func advance(dt: float, ride: Node, events: Array[String]) -> void:
	if not ready_: return
	var me: float = ride.progress - route.lap_start(ride.way)
	if not ride.way in [Berlin.WAY_ROUND, Berlin.WAY_FROM_VELODROM] or absf(me - bar.x) > 420.0: return
	clock += dt
	# The camera and the car see him coming and make room, from some way off.
	if state < STANDS and me < stone.x and me > bar.x - 330.0: ride.convoy.room_ahead = clampf(ride.speed * 2.3, 20.0, 42.0)
	var stride := 0.0
	var bite := 0.0
	var look := 0.0
	match state:
		EATS:
			var chew := fposmod(clock, 5.2)
			bite = maxf(0.0, sin(chew * 7.0)) if chew < 3.4 else 0.0
			look = 0.0 if chew < 3.4 else 0.5 * sin((chew - 3.4) * 1.7)
			late.hold("eat", 1.0 - exp(-dt * 6.0))
			if me > bar.x - 110.0 and me < bar.x:
				var gap := _gap(ride)
				if gap > 0:
					state = DROPS
					clock = 0.0
					events.append("bear")
				elif gap < 0: # Not a chance. Then he was always a statue, just here.
					state = CAUGHT
					clock = 0.0
					events.append("bear_caught")
		DROPS: # Down on all fours, nose towards his work.
			late.hold("walk", 1.0 - exp(-dt * 13.0))
			heading = lerp_angle(heading, _towards(stone), 1.0 - exp(-dt * 12.0))
			late.stand(Transform3D(Basis(Vector3.UP, heading), _ground(s, lateral)))
			if clock > 0.30: state = RUNS
		RUNS:
			late.hold("walk", 1.0 - exp(-dt * 14.0))
			speed = minf(PACE, speed + 26.0 * dt)
			stride = clampf(speed / 6.0, 0.0, 1.0)
			var to := stone - Vector2(s, lateral)
			var step := minf(speed * dt, to.length())
			s += to.normalized().x * step
			lateral += to.normalized().y * step
			heading = lerp_angle(heading, _towards(stone), 1.0 - exp(-dt * 14.0))
			late.stand(Transform3D(Basis(Vector3.UP, heading), _ground(s, lateral)))
			if to.length() < 2.3:
				state = LEAPS
				clock = 0.0
				from = Transform3D(Basis(Vector3.UP, heading), _ground(s, lateral))
				note.hide()
		LEAPS:
			var share := clampf(clock / 0.42, 0.0, 1.0)
			var goal := _on_stone(stone)
			late.hold("statue", 1.0 - exp(-dt * 9.0))
			late.stand(Transform3D(Basis(Vector3.UP, lerp_angle(heading, goal.basis.get_euler().y, smoothstep(0.1, 1.0, share))), from.origin.lerp(goal.origin, share) + Vector3.UP * 1.1 * sin(PI * share) * (1.0 - 0.45 * share)))
			if share >= 1.0:
				state = STANDS
				clock = 0.0
				events.append("bronze")
		STANDS:
			late.hold("statue", 1.0 - exp(-dt * 16.0))
			late.stand(_on_stone(stone).rotated_local(Vector3.BACK, 0.05 * sin(clock * 21.0) * exp(-clock * 5.0))) # He still wobbles a little.
			if me > stone.x + 22.0 and clock > 2.0:
				state = PEEKS
				clock = 0.0
		PEEKS: # Are they gone? One bite, then. For whoever looks over his shoulder.
			late.hold("eat" if clock > 0.8 else "statue", 1.0 - exp(-dt * 5.0))
			bite = maxf(0.0, sin(clock * 7.0)) if clock > 1.6 else 0.0
			look = -0.7 * smoothstep(0.0, 0.6, clock) * (1.0 - smoothstep(1.0, 1.5, clock))
		CAUGHT: late.hold("eat", 1.0)
	phase = fposmod(phase + speed * dt * 1.55, TAU * 20.0) if state == RUNS else 0.9
	metal = move_toward(metal, 1.0 if state in [STANDS, CAUGHT] else 0.0, dt * 4.5)
	late.bronze(metal)
	late.draw(stride, phase, bite, look)
	# His colleague says nothing. But he does look.
	var glance := smoothstep(0.15, 0.5, clock) * (1.0 - smoothstep(1.5, 2.2, clock)) if state == STANDS else 0.0
	good.draw(0.0, 0.0, 0.0, 1.0 * glance)

func _towards(goal: Vector2) -> float:
	var d := _ground(goal.x, goal.y) - _ground(s, lateral)
	return atan2(d.x, d.z)
