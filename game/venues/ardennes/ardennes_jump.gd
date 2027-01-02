extends Node3D
## After the industrial estate: a downhill course on the wooded hill, with a jump at the bottom that goes
## clean over the road. Four riders wait at the top until you are close, and sail over the group just before
## you get there. Two more come down the long way round, all day.
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const Kit := preload("res://venues/roubaix/tour/tour_kit.gd")
const MODEL := "res://assets/ardennes/bmx.glb" ## From build_river.py.
const STEP := 0.02 ## Seconds between two samples of a run.
const GRAVITY := 9.81
const LIP := Vector2(-9.6, 4.2) ## Edge of the ramp: metres beside the road, metres above it.
const LEAP := Vector2(12.5, 6.0) ## Speed there: across the road, and up.
const PASS_M: Array[float] = [18.0, 13.0, 9.0, 5.8] ## How far you still are when each of them is over the road.
## The way down to the edge, [beside the road, height]. The hill under it is 17 m high; see make_ardennes.py.
const RUN: Array[Vector2] = [Vector2(-46, 18.35), Vector2(-43, 18.35), Vector2(-40, 17.35), Vector2(-36, 14.6), Vector2(-32, 11.3), Vector2(-28, 7.9), Vector2(-24, 5.0), Vector2(-20, 2.9), Vector2(-17, 2.0), Vector2(-14.5, 2.15), Vector2(-12, 3.07), LIP]
const LANDING: Array[Vector2] = [Vector2(7.2, 1.95), Vector2(9.0, 1.90), Vector2(10.4, 1.17), Vector2(11.8, 0.55), Vector2(13.2, 0.20)]
const TURN_X := 17.0 ## Where the run-out starts to bend, and how tightly.
const TURN_R := 8.5
const WIDE := 3.2
const DIRT := Color("8d6b47")
const PLANK := Color("a58256")
## The long way round: [beside the road, along the road].
const TRAIL: Array[Vector2] = [Vector2(-45.0, -4.0), Vector2(-42.5, -9.0), Vector2(-37.0, -13.5), Vector2(-32.0, -11.0), Vector2(-28.5, -6.5), Vector2(-24.5, -7.5), Vector2(-22.5, -13.0), Vector2(-20.5, -18.5), Vector2(-15.5, -20.0), Vector2(-12.4, -25.0), Vector2(-12.0, -32.0), Vector2(-12.0, -46.0)]

class Jumper extends RefCounted:
	var node: Node3D
	var tilt: Node3D ## Turns about the middle of bicycle and rider.
	var bike: Node3D
	var wheels: Array[MeshInstance3D] = []
	var arms: Node3D
	var wide: Node3D
	var path: Array[Dictionary] = [] ## {at, ahead, pitch, lean, speed} every STEP seconds
	var at := 0.0 ## Seconds since he let go of the gate.
	var over := 0.0 ## And when he is above the middle of the road.
	var air := Vector2.ZERO ## From take-off to touch-down.
	var late := 0.0

var world: Node3D
var route: Ardennes
var s0 := 0.0
var origin := Vector3.ZERO
var across := Vector3.RIGHT
var along := Vector3.FORWARD
var jumpers: Array[Jumper] = []
var trailers: Array[Jumper] = []
var clock := 0.0
var _heights := {}

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.ardennes
	name = "ArdennesJump"
	s0 = route.data.marks.jump
	origin = route.at(Ardennes.FLAT, s0)
	across = (route.right(Ardennes.FLAT, s0) * Vector3(1, 0, 1)).normalized()
	along = (route.direction(Ardennes.FLAT, s0) * Vector3(1, 0, 1)).normalized()

func places() -> Array: return [[s0 - 50.0, _course], [s0 - 20.0, _ramp], [s0 - 2.0, _landing], [s0 + 4.0, _riders]]

func clear_views() -> void:
	for x in range(-46, 30, 5):
		for z in [-7.0, 0.0, 7.0]: world.keep_free(world.p2(place(x, z)))
	for z in range(0, 26, 6): world.keep_free(world.p2(place(TURN_X + TURN_R, z)))
	for p in _smooth(TRAIL, 4.0): world.keep_free(world.p2(place(p.x, p.y)))
	world.sight(place(-16.0, 0.0, 6.0), 46.0)

func place(x: float, z: float, y := 0.0) -> Vector3: return origin + across * x + along * z + Vector3.UP * y

## Height of the ground there, above the road at the jump.
func ground(x: float, z: float) -> float:
	var key := Vector2i(roundi(x * 4.0), roundi(z * 4.0))
	if not _heights.has(key): _heights[key] = world.safari.ground(place(x, z), s0 + z).y - origin.y + 0.02
	return _heights[key]

## A flowing line through points, a sample every `step` metres or so.
func _smooth(list: Array[Vector2], step := 0.5) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for i in list.size() - 1:
		var before := list[maxi(i - 1, 0)]
		var after := list[mini(i + 2, list.size() - 1)]
		var n := maxi(1, int(list[i].distance_to(list[i + 1]) / step))
		for k in n: result.append(list[i].cubic_interpolate(list[i + 1], before, after, float(k) / n))
	result.append(list[-1])
	return result

## The way down as it really lies: nowhere under the grass.
func _way_down() -> Array[Vector2]:
	var line := _smooth(RUN, 0.25)
	for pass_ in 3:
		var old := line.duplicate()
		for i in line.size():
			var x: float = old[i].x
			if x > -15.5 or x < -42.6: continue
			var y: float = (old[i - 1].y + old[i].y * 2.0 + old[i + 1].y) * 0.25
			for z in [-1.9, 0.0, 1.9]: y = maxf(y, ground(x, z) + 0.28 + 0.75 * smoothstep(-43.5, -40.0, x) * (1.0 - smoothstep(-36.0, -31.0, x))) # The crest is rounder than the map.
			line[i] = Vector2(x, y)
	return line

func _height(line: Array[Vector2], x: float) -> float:
	for i in line.size() - 1:
		if x <= line[i + 1].x: return lerpf(line[i].y, line[i + 1].y, clampf((x - line[i].x) / maxf(line[i + 1].x - line[i].x, 0.001), 0.0, 1.0))
	return line[-1].y

# --- earthworks ------------------------------------------------------------------------------------------------

## A body of earth along a line: [beside the road, along it, height of its top, tilt in metres per metre].
func _earth(line: Array, wide: float, tint := DIRT) -> void:
	var out: Kit.Batch = world.batch("plain")
	var last := []
	for i in line.size():
		var p: Vector4 = line[i]
		var q: Vector4 = line[mini(i + 1, line.size() - 1)]
		var o: Vector4 = line[maxi(i - 1, 0)]
		var d := Vector2(q.x - o.x, q.y - o.y).normalized()
		var side := Vector2(-d.y, d.x)
		var row := []
		for k in [-1.0, -0.5, 0.0, 0.5, 1.0]: row.append(place(p.x + side.x * k * wide * 0.5, p.y + side.y * k * wide * 0.5, p.z + p.w * k * wide * 0.5 + (0.10 if absf(k) > 0.9 else 0.0)))
		for k in [-1.0, 1.0]: # Down to the grass at an angle the earth can hold.
			var top: float = row[0 if k < 0.0 else 4].y - origin.y
			var foot: Vector2 = Vector2(p.x, p.y) + side * k * (wide * 0.5 + 0.25)
			foot += side * k * maxf(0.0, top - ground(foot.x, foot.y)) * 1.05
			var spot := place(foot.x, foot.y, ground(foot.x, foot.y) - 0.25)
			if k < 0.0: row.push_front(spot)
			else: row.append(spot)
		if not last.is_empty():
			for k in row.size() - 1:
				var shade := tint.darkened(0.10 + 0.05 * (i % 3)) if k in [0, row.size() - 2] else tint.lightened(0.05 * ((i * 7 + k * 3) % 4))
				if k in [0, row.size() - 2]: shade = shade.lerp(Color("6f8a3c"), 0.75) # Grass has grown over the sides.
				out.quad(last[k], row[k], row[k + 1], last[k + 1], Vector3.UP, shade)
				if k in [0, row.size() - 2]: _round_off(out)
		last = row

## Earth has no sharp edges: the light comes round it.
func _round_off(out: Kit.Batch, share := 0.55) -> void:
	for i in range(out.normals.size() - 6, out.normals.size()): out.normals[i] = out.normals[i].lerp(Vector3.UP, share).normalized()

## Where the side of that body meets the grass.
func _skirt(p: Vector4, side: float) -> Vector3:
	var z := (WIDE + 0.5) * 0.5 + 0.25
	z = side * (z + maxf(0.0, p.z + 0.10 - ground(p.x, side * z)) * 1.05)
	return place(p.x, z, ground(p.x, z) - 0.25)

func _pennants(line: Array, offset: float) -> void:
	var out: Kit.Batch = world.batch("plain")
	for i in range(3, line.size() - 1, 9):
		var d := Vector2(line[i + 1].x - line[i - 1].x, line[i + 1].y - line[i - 1].y).normalized()
		var foot: Vector3 = place(line[i].x - d.y * offset, line[i].y + d.x * offset, ground(line[i].x - d.y * offset, line[i].y + d.x * offset) - 0.1)
		var top := foot + Vector3.UP * 1.35
		out.bar(foot, top, 0.05, Color("f2efe6"))
		var tint := Color("e8432e") if (i / 9) % 2 else Color("f2c52e")
		for side in [-1.0, 1.0]: out.triangle(top, top - Vector3.UP * 0.36, top - Vector3.UP * 0.18 + (along * d.y + across * d.x) * 0.55, (across * -d.y + along * d.x) * side, tint)

func _trail() -> Array:
	var line := []
	var flat := _smooth(TRAIL, 0.9)
	for i in flat.size():
		var a := flat[maxi(i - 2, 0)]
		var b := flat[mini(i + 2, flat.size() - 1)]
		var bend := (flat[i] - a).angle_to(b - flat[i]) # Banked where it turns.
		var y := ground(flat[i].x, flat[i].y) + 0.16
		for off in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]: y = maxf(y, lerpf(y, ground(flat[i].x + off.x, flat[i].y + off.y) + 0.10, 0.8))
		if flat[i].y < -27.0 and flat[i].y > -45.0: y += 0.55 * maxf(0.0, sin((flat[i].y + 27.0) * 1.15)) # Rollers.
		line.append(Vector4(flat[i].x, flat[i].y, y + absf(bend) * 0.5, clampf(-bend * 1.3, -0.5, 0.5)))
	return line

## The long way down, the hut at its end, and what people should know before they get here.
func _course() -> void:
	var trail := _trail()
	_earth(trail, 2.2)
	_pennants(trail, 1.9)
	_pennants(trail, -1.9)
	var out: Kit.Batch = world.batch("plain")
	# The finish is a tent: in at one end, and up again behind it.
	var foot: Vector2 = TRAIL[-1]
	var y := ground(foot.x, foot.y - 2.5) - 0.1
	for z in [0.0, -5.0]:
		for x in [-2.0, 2.0]: out.bar(place(foot.x + x, foot.y + z, y), place(foot.x + x, foot.y + z, y + 2.6), 0.09, Color("d9dcdd"))
	for side in [-1.0, 1.0]:
		out.quad(place(foot.x + side * 2.15, foot.y + 0.2, y + 2.5), place(foot.x + side * 2.15, foot.y - 5.2, y + 2.5), place(foot.x, foot.y - 5.2, y + 3.5), place(foot.x, foot.y + 0.2, y + 3.5), Vector3.UP, Color("e8432e") if side < 0.0 else Color("f2efe6"))
		for face in [-1.0, 1.0]: out.quad(place(foot.x + side * 2.0, foot.y, y), place(foot.x + side * 2.0, foot.y - 5.0, y), place(foot.x + side * 2.0, foot.y - 5.0, y + 2.5), place(foot.x + side * 2.0, foot.y, y + 2.5), across * face, Color("f2efe6"))
	for face in [-1.0, 1.0]: out.quad(place(foot.x - 2.0, foot.y - 5.0, y), place(foot.x + 2.0, foot.y - 5.0, y), place(foot.x + 2.0, foot.y - 5.0, y + 2.5), place(foot.x - 2.0, foot.y - 5.0, y + 2.5), along * face, Color("3a3f44"))
	world._board(Ardennes.FLAT, s0 - 88.0, -5.6, Vector2(2.9, 1.7), Color("f2c52e"), [["ATTENTION", 1.25, 96, world.SAIRA, Color("17181b")], ["CHUTE DE VÉLOS", 0.60, 92, world.SAIRA, Color("a3182b")]], 1.3)
	world._board(Ardennes.FLAT, s0 - 52.0, -6.4, Vector2(3.1, 1.7), Color("17181b"), [["LE GRAND SAUT", 1.20, 92, world.SAIRA, Color("f2c52e")], ["ne levez pas la tête trop haut", 0.55, 60, world.SAIRA]], 1.3)
	world.commit("BMX course", 300.0)

## From the top of the hill to the edge, and everyone who came to see it.
func _ramp() -> void:
	var out: Kit.Batch = world.batch("plain")
	var line := []
	var down := _way_down()
	for i in range(0, down.size(), 3):
		if down[i].x > -43.2: line.append(Vector4(down[i].x, 0.0, down[i].y, 0.0))
	line.append(Vector4(LIP.x, 0.0, LIP.y, 0.0))
	_earth(line.filter(func(p: Vector4) -> bool: return p.x < -15.2), WIDE)
	# The last metres are made of wood.
	var wood := line.filter(func(p: Vector4) -> bool: return p.x > -16.2)
	for i in wood.size() - 1:
		var a: Vector4 = wood[i]
		var b: Vector4 = wood[i + 1]
		var tint := PLANK.darkened(0.08 * (i % 2))
		var half := WIDE * 0.5
		out.quad(place(a.x, -half, a.z), place(a.x, half, a.z), place(b.x, half, b.z), place(b.x, -half, b.z), Vector3.UP, tint.lightened(0.12))
		out.quad(place(a.x, -half, a.z - 0.10), place(a.x, half, a.z - 0.10), place(b.x, half, b.z - 0.10), place(b.x, -half, b.z - 0.10), Vector3.DOWN, tint.darkened(0.35))
		for side in [-1.0, 1.0]:
			out.quad(place(a.x, side * half, a.z - 0.9), place(b.x, side * half, b.z - 0.9), place(b.x, side * half, b.z), place(a.x, side * half, a.z), along * side, Color("e8432e"))
			for z in [-half, half]:
				if i % 3 == 0: out.bar(place(b.x, z, b.z), place(b.x, z, ground(b.x, z) - 0.3), 0.16, PLANK.darkened(0.25))
			if i % 3 == 0 and i + 3 < wood.size(): out.bar(place(b.x, side * half, ground(b.x, side * half) + 0.1), place(wood[i + 4 if i + 4 < wood.size() else wood.size() - 1].x, side * half, b.z - 0.9), 0.10, PLANK.darkened(0.15))
	for z in [-WIDE * 0.5, WIDE * 0.5]: out.bar(place(LIP.x - 0.1, z, LIP.y - 0.05), place(LIP.x - 0.1, z, ground(LIP.x, z) - 0.3), 0.18, PLANK.darkened(0.25))
	out.quad(place(LIP.x, -WIDE * 0.5, LIP.y - 0.9), place(LIP.x, WIDE * 0.5, LIP.y - 0.9), place(LIP.x, WIDE * 0.5, LIP.y), place(LIP.x, -WIDE * 0.5, LIP.y), across, Color("f2c52e"))
	out.bar(place(LIP.x - 0.1, -WIDE * 0.5, 1.0), place(LIP.x - 0.1, WIDE * 0.5, LIP.y - 1.0), 0.12, PLANK.darkened(0.2))
	# The start: a platform on legs, a gate and a roof against the rain that always comes.
	var top: float = RUN[0].y
	for x in [-47.0, -43.3]:
		for z in [-2.6, 2.6]: out.bar(place(x, z, ground(x, z) - 0.4), place(x, z, top + 2.9), 0.18, PLANK.darkened(0.3))
	out.block(Transform3D(Basis(Vector3.UP.cross(along), Vector3.UP, along), place(-45.1, 0.0, top - 0.24)), Vector3(4.2, 0.22, 5.8), PLANK)
	for side in [-1.0, 1.0]: out.quad(place(-47.4, side * 3.1, top + 2.7), place(-42.7, side * 3.1, top + 2.7), place(-42.7, 0.0, top + 3.7), place(-47.4, 0.0, top + 3.7), Vector3.UP, Color("e8432e") if side < 0.0 else Color("c9351f"))
	for face in [-1.0, 1.0]: out.triangle(place(-42.75, -3.1, top + 2.7), place(-42.75, 3.1, top + 2.7), place(-42.75, 0.0, top + 3.7), across * face, Color("f2efe6"))
	world._panel(Transform3D(Basis(Vector3.UP.cross(across), Vector3.UP, across), place(-42.7, 0.0, top + 2.15)), Vector2(4.6, 0.7), Color("17181b"), [["DÉPART", 0.35, 100, world.SAIRA, Color("f2c52e")]])
	# What it is called, where everyone who rides up can read it.
	for face in [-1.0, 1.0]:
		world._panel(Transform3D(Basis(Vector3.UP.cross(along * face), Vector3.UP, along * face), place(-13.4, face * (WIDE * 0.5 + 0.14), 1.05)), Vector2(4.4, 1.0), Color("17181b"), [["SAUT DE L'AMBLÈVE", 0.50, 90, world.SAIRA, Color("f2c52e")]])
	var guests := {}
	for i in 9:
		var z: float = [-7.0, -5.6, -4.4, 4.2, 5.3, 6.9, 8.0, -8.6, 9.4][i]
		var x := -10.6 - 0.9 * (i % 3)
		world._person(guests, place(x, z, ground(x, z)), (across * 0.7 + along * (-0.5 if i % 2 else -0.9)).normalized())
	for z in [-2.0, 2.1]: world._person(guests, place(-46.0, z, top), (across + along * -signf(z) * 0.3).normalized())
	world._emit(guests)
	for side in [-1.0, 1.0]: world.people(Ardennes.FLAT, s0 - 30.0, s0 + 24.0, side, 0.95, 2, 0.75)
	world.commit("BMX ramp", 300.0)

func _run_out() -> Array:
	var line := []
	for p in _smooth(LANDING, 0.7): line.append(Vector4(p.x, 0.0, maxf(p.y, ground(p.x, 0.0) + 0.12), 0.0))
	var x := LANDING[-1].x + 0.8
	while x < TURN_X:
		line.append(Vector4(x, 0.0, ground(x, 0.0) + 0.14, 0.0))
		x += 0.8
	for k in 17:
		var turn := PI * 0.5 * k / 16.0
		var p := Vector2(TURN_X + sin(turn) * TURN_R, TURN_R - cos(turn) * TURN_R)
		line.append(Vector4(p.x, p.y, ground(p.x, p.y) + 0.16 + 0.35 * sin(PI * k / 16.0), -0.42 * sin(PI * k / 16.0)))
	for k in 16: line.append(Vector4(TURN_X + TURN_R, TURN_R + (k + 1) * 0.9, ground(TURN_X + TURN_R, TURN_R + (k + 1) * 0.9) + 0.14, 0.0))
	return line

## On the other side: a mound to come down on, and a bend that leads them away from the river.
func _landing() -> void:
	var line := _run_out()
	_earth(line, WIDE + 0.5)
	var out: Kit.Batch = world.batch("plain")
	var first: Vector4 = line[0] # Its face, towards the road.
	var foot := first.x - 1.5
	out.quad(place(foot, -2.0, ground(foot, -2.0) - 0.2), place(foot, 2.0, ground(foot, 2.0) - 0.2), place(first.x, 1.85, first.z + 0.1), place(first.x, -1.85, first.z + 0.1), -across, DIRT)
	_round_off(out)
	for side in [-1.0, 1.0]: out.triangle(place(foot, side * 2.0, ground(foot, side * 2.0) - 0.2), place(first.x, side * 1.85, first.z + 0.1), _skirt(first, side), (along * side - across * 0.6).normalized(), DIRT.darkened(0.1).lerp(Color("6f8a3c"), 0.5))
	_pennants(line.slice(8), 2.6)
	var guests := {}
	for i in 8:
		var z: float = [-4.4, -5.3, -6.6, 4.5, 5.7, 6.8, -7.8, 8.2][i]
		var x := 11.0 + 1.1 * (i % 3)
		world._person(guests, place(x, z, ground(x, z)), (-across * 0.8 - along * signf(z) * 0.5).normalized())
	world._emit(guests)
	world.commit("BMX landing", 260.0)

# --- riders -----------------------------------------------------------------------------------------------------------

func _jumper(index: int, source: Node3D) -> Jumper:
	var jumper := Jumper.new()
	jumper.node = Node3D.new()
	jumper.node.name = "BMX %d" % index
	add_child(jumper.node)
	jumper.tilt = Node3D.new()
	jumper.tilt.position = Vector3(0, 0.8, 0)
	jumper.node.add_child(jumper.tilt)
	jumper.bike = Node3D.new()
	jumper.bike.position = Vector3(0, -0.8, 0.28) # Hinge: where the fork turns.
	jumper.tilt.add_child(jumper.bike)
	var kind := index % 4
	var add := func(part: String, parent: Node3D, at: Vector3) -> MeshInstance3D:
		var node := MeshInstance3D.new()
		node.mesh = (source.get_node(part) as MeshInstance3D).mesh
		node.material_override = world.paint("indoor")
		node.position = at
		node.visibility_range_end = 210.0
		parent.add_child(node)
		return node
	add.call("Bike%d" % kind, jumper.bike, Vector3(0, 0, -0.28))
	for z in [-0.44, 0.48]: jumper.wheels.append(add.call("Wheel", jumper.bike, Vector3(0, 0.262, z - 0.28)))
	add.call("Rider%d" % kind, jumper.tilt, Vector3(0, -0.8, 0))
	jumper.arms = add.call("Arms%d" % kind, jumper.tilt, Vector3(0, -0.8, 0))
	jumper.wide = add.call("Wide%d" % kind, jumper.tilt, Vector3(0, -0.8, 0))
	jumper.wide.hide()
	return jumper

func _riders() -> void:
	var source := (load(MODEL) as PackedScene).instantiate() as Node3D
	for i in PASS_M.size():
		var jumper := _jumper(i, source)
		_plan_jump(jumper, [9.5, 7.2, 4.9, 2.6][i])
		jumper.late = i * 1.3
		jumpers.append(jumper)
		_show(jumper, i)
	var trail := _trail()
	for i in 2:
		var jumper := _jumper(i + 1, source)
		_plan_trail(jumper, trail)
		jumper.late = jumper.path.size() * STEP * 0.5 * i
		trailers.append(jumper)
	source.free()

func _sample(p: Vector3, ahead: Vector3, pitch: float, lean: float, speed: float) -> Dictionary: return {"at": p, "ahead": ahead, "pitch": pitch, "lean": lean, "speed": speed}

## The whole ride, once and for all: down, over, and round to where he stops, `to` metres after the bend.
func _plan_jump(jumper: Jumper, to: float) -> void:
	var run := _way_down()
	var full := LEAP.length()
	var grip := full * full / (2.0 * GRAVITY * (run[0].y - LIP.y)) # What is left of the height, as speed.
	var x := -45.0
	var t := 0.0
	while x < LIP.x:
		var y := _height(run, x)
		var slope := (_height(run, x + 0.3) - _height(run, x - 0.3)) / 0.6
		if x > LIP.x - 0.35: slope = LEAP.y / LEAP.x
		var speed := maxf(2.2, sqrt(maxf(0.0, 2.0 * GRAVITY * grip * (run[0].y - y))))
		jumper.path.append(_sample(place(x, 0.0, y), across, atan(slope), 0.0, speed))
		x += speed * cos(atan(slope)) * STEP
		t += STEP
	jumper.air.x = t
	jumper.over = t - LIP.x / LEAP.x
	var ground_line := _run_out()
	var flat: Array[Vector2] = []
	for p in ground_line:
		if p.y < 0.01: flat.append(Vector2(p.x, p.z))
	var fly := 0.0
	while true:
		fly += STEP
		x = LIP.x + LEAP.x * fly
		var y := LIP.y + LEAP.y * fly - 0.5 * GRAVITY * fly * fly
		if x > 7.5 and y <= _height(flat, x): break
		jumper.path.append(_sample(place(x, 0.0, y), across, lerpf(atan(LEAP.y / LEAP.x), -0.50, smoothstep(0.15, 1.0, fly / 1.6)), 0.0, LEAP.x))
	t += fly
	jumper.air.y = t
	# Along the earth, slowing down all the way.
	var rest: Array[Vector3] = [place(x, 0.0, _height(flat, x))]
	for p in ground_line:
		if p.x > x + 0.2 or p.y > 0.01: rest.append(place(p.x, p.y, p.z))
	var length := 0.0
	var goal := (TURN_X - x) + PI * 0.5 * TURN_R + to
	var speed := LEAP.x + 0.8
	var brake := speed * speed / (2.0 * goal)
	var i := 0
	var into := 0.0
	while speed > 0.12 and i < rest.size() - 1:
		var leg := rest[i + 1] - rest[i]
		var d := leg.normalized()
		var flat_d := (d * Vector3(1, 0, 1)).normalized()
		var turning := length > TURN_X - x and length < TURN_X - x + PI * 0.5 * TURN_R
		var lean := atan(speed * speed / (TURN_R * GRAVITY)) * 0.8 if turning else 0.0
		jumper.path.append(_sample(rest[i] + d * into, flat_d, asin(clampf(d.y, -0.9, 0.9)), lean, speed))
		length += speed * STEP
		into += speed * STEP
		while i < rest.size() - 1 and into > rest[i].distance_to(rest[i + 1]):
			into -= rest[i].distance_to(rest[i + 1])
			i += 1
		speed = maxf(0.1, speed - brake * STEP)
	_soften(jumper.path, int(jumper.air.y / STEP))

func _plan_trail(jumper: Jumper, trail: Array) -> void:
	var i := 0
	var into := 0.0
	var speed := 2.0
	while i < trail.size() - 1:
		var a := place(trail[i].x, trail[i].y, trail[i].z)
		var b := place(trail[i + 1].x, trail[i + 1].y, trail[i + 1].z)
		var d := (b - a).normalized()
		jumper.path.append(_sample(a + d * into, (d * Vector3(1, 0, 1)).normalized(), asin(clampf(d.y, -0.9, 0.9)), atan(trail[i].w) * -1.5, speed))
		speed = clampf(speed + (-d.y * GRAVITY * 0.55 - speed * 0.16 + 0.6) * STEP, 2.0, 8.5)
		into += speed * STEP
		while i < trail.size() - 1 and into > place(trail[i].x, trail[i].y, trail[i].z).distance_to(place(trail[mini(i + 1, trail.size() - 1)].x, trail[mini(i + 1, trail.size() - 1)].y, trail[mini(i + 1, trail.size() - 1)].z)):
			into -= place(trail[i].x, trail[i].y, trail[i].z).distance_to(place(trail[i + 1].x, trail[i + 1].y, trail[i + 1].z))
			i += 1
	_soften(jumper.path, 0)

## Nobody turns or tilts in jerks.
func _soften(path: Array[Dictionary], from: int) -> void:
	for key in ["ahead", "pitch", "lean"]:
		var old := path.map(func(item: Dictionary) -> Variant: return item[key])
		for i in range(from, path.size()):
			var total: Variant = old[i]
			var n := 1
			for k in range(1, 9):
				if i - k < from or i + k >= path.size(): break
				total += old[i - k] + old[i + k]
				n += 2
			path[i][key] = (total as Vector3).normalized() if key == "ahead" else total / n

func _pose(jumper: Jumper, t: float) -> Dictionary:
	var at := clampf(t / STEP, 0.0, jumper.path.size() - 1.001)
	var a := jumper.path[int(at)]
	var b := jumper.path[mini(int(at) + 1, jumper.path.size() - 1)]
	var f := at - int(at)
	return _sample(a.at.lerp(b.at, f), a.ahead.lerp(b.ahead, f).normalized(), lerpf(a.pitch, b.pitch, f), lerpf(a.lean, b.lean, f), lerpf(a.speed, b.speed, f))

func _show(jumper: Jumper, trick: int) -> void:
	var now := _pose(jumper, jumper.at)
	var basis := Basis(Vector3.UP.cross(now.ahead), Vector3.UP, now.ahead)
	jumper.node.transform = Transform3D(basis, now.at)
	# Wheels stay on the ground whatever the angle; in the air he turns about his own middle.
	jumper.node.basis = basis * Basis(Vector3.RIGHT, -now.pitch) * Basis(Vector3.BACK, now.lean)
	var u := clampf((jumper.at - jumper.air.x) / maxf(jumper.air.y - jumper.air.x, 0.01), 0.0, 1.0) if jumper.air.y > 0.0 else 0.0
	var turn := Vector3.ZERO
	var spin := 0.0
	var loose := false
	if u > 0.0 and u < 1.0:
		var bell := smoothstep(0.08, 0.42, u) * (1.0 - smoothstep(0.55, 0.90, u))
		match trick:
			0: turn = Vector3(-0.25 * bell, 0.55 * bell, 1.15 * bell) # Table top: the bicycle lies flat.
			1: loose = u > 0.24 and u < 0.74 # Look, no hands.
			2: turn.x = -TAU * smoothstep(0.04, 0.90, u) # Backflip.
			3: spin = TAU * smoothstep(0.18, 0.72, u) # Tail whip: the bicycle goes round, he does not.
	elif jumper.air.y > 0.0 and now.speed < 0.6 and jumper.at > jumper.air.y: loose = sin(clock * 4.0 + jumper.late) > -0.4 # Safe and well, and everyone may know.
	jumper.tilt.rotation = turn
	jumper.bike.rotation.y = spin
	jumper.arms.visible = not loose
	jumper.wide.visible = loose

func _roll(jumper: Jumper, metres: float) -> void:
	for wheel in jumper.wheels: wheel.rotation.x = fposmod(wheel.rotation.x + metres / 0.262, TAU)

func reset() -> void:
	for jumper in jumpers: jumper.at = 0.0

func animate(dt: float, ride: Node, here: Dictionary) -> void:
	if jumpers.is_empty(): return
	clock += dt
	var far: float = s0 - here.s if here.road == Ardennes.FLAT else INF
	var near := far < 260.0 and far > -120.0
	visible = near
	if not near:
		if jumpers[0].at > 0.0: reset()
		return
	var pace := maxf(ride.speed, 2.5)
	for i in jumpers.size():
		var jumper := jumpers[i]
		var left: float = jumper.over - jumper.at
		var wait: float = (far - PASS_M[i]) / pace
		var rate := 1.0
		if jumper.at <= 0.0:
			rate = 0.0
			if wait <= left and far > 4.0: rate = 1.0 # Now.
		elif far > 90.0 and wait > left + 4.0: # Here you come again.
			jumper.at = 0.0
			rate = 0.0
		elif jumper.at < jumper.air.x: rate = clampf(left / maxf(wait, 0.05), 0.75, 1.3) # You sped up, or stopped.
		var before := jumper.at
		jumper.at = minf(jumper.at + dt * rate, jumper.path.size() * STEP)
		if before < jumper.air.x and jumper.at >= jumper.air.x: world.life.events.append("bmx")
		_show(jumper, i)
		if jumper.at > before: _roll(jumper, _pose(jumper, jumper.at).speed * dt)
	for jumper in trailers:
		jumper.at = fposmod(clock + jumper.late, jumper.path.size() * STEP)
		_show(jumper, -1)
		_roll(jumper, _pose(jumper, jumper.at).speed * dt)
