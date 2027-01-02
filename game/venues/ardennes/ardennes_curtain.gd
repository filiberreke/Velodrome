extends Node
## What the woods hide is not drawn. Along the river road the bends are close together and the trees stand
## thick, so most of what lies ahead cannot be seen yet. Every few metres this looks around from where the
## camera rides: 120 rays over a map of the ground and of every tree that was planted. A thing behind the
## hill or behind enough trees leaves the picture until you come round the bend. Looked at once, remembered
## for the next lap, and done a little at a time.
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const CELL := 8.0
const ROOM := 430.0 ## Map this far on either side of the road, and how far the rays go.
const RAYS := 120
const STEPS := 52
const EVERY := 8.0 ## Metres between two looks around.
const BEHIND := 4.6 ## The camera rides this far behind you...
const EYE := 3.2 ## ...and at most this high above the road.
const SOLID := 1.0 ## So many widths of wood, and nothing shines through.
const CLOSE := 40.0 ## Nearer than this everything is drawn: its shadow may fall on the road.
## Metres of leaves and trunk that one tree puts in the way: below head height, and up to the crown.
const GIRTH := {"spruce": Vector2(3.6, 3.2), "forest": Vector2(0.6, 4.6), "plane": Vector2(0.7, 6.0), "far_spruce": Vector2(4.4, 3.4), "far_beech": Vector2(3.4, 5.2)}
const LOW_TOP := 4.2
const HIGH_TOP := 10.0

var world: Node3D
var route: Ardennes
var on := true
var corner := Vector2.ZERO
var columns := 0
var rows := 0
var low := PackedFloat32Array()
var high := PackedFloat32Array()
var ground := PackedFloat32Array()
var things: Array[GeometryInstance3D] = []
var layers := PackedInt32Array()
var boxes := PackedFloat32Array() ## Of each thing: west, east, north, south, top.
var looks := {} ## Place along the road -> numbers of the things that can be seen from there.
var at := -1 ## Where the last choice was made; -1: everything is drawn.
var hidden := 0
var _children := -1
var _job := -1
var _done := 0
var _horizon := PackedFloat32Array()
var _result := PackedInt32Array()
var _stamps := PackedInt32Array() ## Per thing: the last choice in which it was in the picture.
var _stamp := 0
var _drawn := PackedInt32Array()
var _eye := Vector3.ZERO

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.ardennes
	name = "ArdennesCurtain"
	var box := Rect2(world.p2(route.at(Ardennes.FLAT, 0.0)), Vector2.ZERO)
	var s := 0.0
	while s < route.roads[Ardennes.FLAT].length:
		box = box.expand(world.p2(route.at(Ardennes.FLAT, s)))
		s += 20.0
	box = box.grow(ROOM)
	corner = box.position
	columns = ceili(box.size.x / CELL)
	rows = ceili(box.size.y / CELL)
	low.resize(columns * rows)
	high.resize(columns * rows)
	ground.resize(columns * rows)
	ground.fill(NAN)
	_horizon.resize(RAYS * STEPS)

## Trees stand here from now on.
func grow(kind: String, places: Array) -> void:
	if not GIRTH.has(kind): return
	var share: Vector2 = GIRTH[kind] / CELL
	for place in places:
		var p: Vector3 = place.origin if place is Transform3D else place
		var x := int((p.x - corner.x) / CELL)
		var z := int((p.z - corner.y) / CELL)
		if x < 0 or z < 0 or x >= columns or z >= rows: continue
		low[z * columns + x] += share.x
		high[z * columns + x] += share.y

func open() -> void:
	if at < 0: return
	for i in things.size():
		if is_instance_valid(things[i]): things[i].layers = layers[i]
	at = -1
	hidden = 0

## Everything that stands still and lies near the river road.
func _gather() -> void:
	open()
	things.clear()
	layers.clear()
	boxes.clear()
	looks.clear()
	_job = -1
	var area := Rect2(corner, Vector2(columns, rows) * CELL)
	var moving := [world.life, world.attic, world.nature, world.works, world.safari, world.jump]
	for child in world.get_children():
		if child in moving: continue
		var list: Array = [child] if child is GeometryInstance3D else []
		list.append_array(child.find_children("*", "GeometryInstance3D", true, false))
		for thing: GeometryInstance3D in list:
			if String(thing.name).begins_with("land") or not thing.custom_aabb.size.is_zero_approx(): continue
			var pose := thing.transform
			var up := thing.get_parent()
			while up != world and up is Node3D:
				pose = (up as Node3D).transform * pose
				up = up.get_parent()
			var box := pose * thing.get_aabb()
			if not area.intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)): continue
			things.append(thing)
			layers.append(thing.layers)
			boxes.append_array([box.position.x, box.end.x, box.position.z, box.end.z, box.end.y])
	_stamps.resize(things.size())
	_stamps.fill(0)
	_stamp = 0
	_children = world.get_child_count()

func _cast(ray: int) -> void:
	var turn := TAU * ray / RAYS
	var dx := cos(turn) * CELL
	var dz := sin(turn) * CELL
	var x := (_eye.x - corner.x) / CELL
	var z := (_eye.z - corner.y) / CELL
	var top := -9.0
	var sum := 0.0
	var least := INF
	var tall_sum := 0.0
	var tall_least := INF
	var base := ray * STEPS
	for i in STEPS:
		x += dx / CELL
		z += dz / CELL
		var d := (i + 1) * CELL
		if x < 0.0 or z < 0.0 or x >= columns or z >= rows:
			_horizon[base + i] = top
			continue
		var cell := int(z) * columns + int(x)
		var y := ground[cell]
		if is_nan(y):
			y = route.land(corner + Vector2(int(x) + 0.5, int(z) + 0.5) * CELL)
			ground[cell] = y
		y -= _eye.y
		top = maxf(top, (y - 0.8) / d)
		var thick := low[cell]
		if thick > 0.0:
			var rise := (y + LOW_TOP) / d
			if rise > top:
				sum += thick
				least = minf(least, rise)
				if sum > SOLID:
					top = maxf(top, least)
					sum = 0.0
					least = INF
			rise = (y + HIGH_TOP) / d
			if rise > top:
				tall_sum += minf(thick, high[cell])
				tall_least = minf(tall_least, rise)
				if tall_sum > SOLID:
					top = maxf(top, tall_least)
					tall_sum = 0.0
					tall_least = INF
		_horizon[base + i] = top

func _sees(index: int) -> bool:
	var i := index * 5
	var west := boxes[i] - _eye.x
	var east := boxes[i + 1] - _eye.x
	var north := boxes[i + 2] - _eye.z
	var south := boxes[i + 3] - _eye.z
	var near := Vector2(maxf(maxf(west, -east), 0.0), maxf(maxf(north, -south), 0.0)).length()
	if near < CLOSE: return true
	var far := Vector2(maxf(absf(west), absf(east)), maxf(absf(north), absf(south))).length()
	var rise := boxes[i + 4] + 0.8 - _eye.y
	rise /= near if rise > 0.0 else far
	var step := mini(int(near / CELL) - 2, STEPS - 1)
	var middle := atan2(north + south, west + east)
	var left := 0.0
	var right := 0.0
	for p: Vector2 in [Vector2(west, north), Vector2(east, north), Vector2(west, south), Vector2(east, south)]:
		var off := angle_difference(middle, p.angle())
		left = minf(left, off)
		right = maxf(right, off)
	for ray in range(floori((middle + left) / TAU * RAYS), ceili((middle + right) / TAU * RAYS) + 1):
		if _horizon[posmod(ray, RAYS) * STEPS + step] < rise: return true
	return false

## Looks around from place `job`, until the time is up. True when there is nothing left to do.
func _look(until: int) -> bool:
	while Time.get_ticks_usec() < until:
		if _done < RAYS:
			_cast(_done)
			_done += 1
		elif _done < RAYS + things.size():
			if _sees(_done - RAYS): _result.append(_done - RAYS)
			_done += 1
		else:
			looks[_job] = _result.duplicate()
			_job = -1
			return true
	return false

func _begin(job: int) -> void:
	_job = job
	_done = 0
	_eye = route.at(Ardennes.FLAT, maxf(job * EVERY - BEHIND, 0.0)) + Vector3.UP * EYE
	_result.clear()

func animate(here: Dictionary, camera: Camera3D) -> void:
	if not on or here.road != Ardennes.FLAT or world.done < world.tasks.size():
		open()
		return
	if _children != world.get_child_count(): _gather()
	var k := int(here.s / EVERY)
	# From somewhere else, such as the helicopter, you see over the trees.
	var eye: Vector3 = world.to_local(camera.global_position)
	var usual := route.at(Ardennes.FLAT, maxf(here.s - BEHIND, 0.0))
	if world.p2(eye).distance_to(world.p2(usual)) > 8.0 or eye.y > usual.y + EYE + 1.2:
		open()
		return
	var wanted := -1
	for i in range(k - 1, k + 7):
		if i >= 0 and not looks.has(i):
			wanted = i
			break
	if _job >= 0 and _job < k - 1: _job = -1
	if _job < 0 and wanted >= 0: _begin(wanted)
	if _job >= 0: _look(Time.get_ticks_usec() + (2200 if wanted < k + 3 else 700))
	if k != at: _choose(k)

func _choose(k: int) -> void:
	for i in range(maxi(k - 1, 0), k + 3):
		if looks.has(i): continue
		open()
		return
	if at < 0: # Close it.
		for i in things.size():
			if is_instance_valid(things[i]): things[i].layers = 0
		_drawn.clear()
	at = k
	_stamp += 1
	var now := PackedInt32Array()
	for i in range(maxi(k - 1, 0), k + 3):
		for n: int in looks[i]:
			if _stamps[n] == _stamp: continue
			if (_stamps[n] != _stamp - 1 or _drawn.is_empty()) and is_instance_valid(things[n]): things[n].layers = layers[n]
			_stamps[n] = _stamp
			now.append(n)
	for n in _drawn:
		if _stamps[n] != _stamp and is_instance_valid(things[n]): things[n].layers = 0
	_drawn = now
	hidden = things.size() - now.size()
