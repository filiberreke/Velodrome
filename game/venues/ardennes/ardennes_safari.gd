extends Node3D
## Animals along the Amblève. A meadow of ponies, cousins of the ones in the zoo of Berlin, one of which
## would like to race; and a safari park, with the road straight through it: a cattle grid at both ends, deer
## and wild boar in numbers, and two bears. One fishes. The other one wants a lift home.
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const Kit := preload("res://venues/roubaix/tour/tour_kit.gd")
const Ponies := preload("res://venues/berlin_city/berlin_city_zoo_life.gd")
const Bears := preload("res://venues/berlin_city/berlin_city_bear.gd")
const FOLDER := "res://assets/ardennes/"
const BERLIN := "res://assets/berlin_city/"
const AWAKE := 230.0 ## Beyond this nobody sees them move.
const WOOD := Color("7a5d42")
const PALE := Color("b9a98c")
## How every kind is put together: hinges of neck and legs, and how far the neck bends to the grass. The
## numbers are in build_river.py, build_ardennes.py and build_berlin.py.
const KINDS := {
	"Fox": {"file": BERLIN + "pony.glb", "body": "FoxBody", "neck": "FoxNeck", "leg": "FoxLeg", "hinge": Ponies.NECK, "legs": Ponies.LEGS, "graze": Ponies.GRAZES},
	"Patch": {"file": BERLIN + "pony.glb", "body": "PatchBody", "neck": "PatchNeck", "leg": "PatchLeg", "hinge": Ponies.NECK, "legs": Ponies.LEGS, "graze": Ponies.GRAZES},
	"Doe": {"file": FOLDER + "park_deer.glb", "body": "Body", "neck": "Neck", "leg": "Leg", "hinge": Vector3(0, 0.90, 0.40), "legs": [Vector3(0.075, 0.75, 0.27), Vector3(-0.075, 0.75, 0.27), Vector3(0.075, 0.75, -0.36), Vector3(-0.075, 0.75, -0.36)], "graze": 2.05},
	"Stag": {"file": FOLDER + "park_deer.glb", "body": "Body", "neck": "Stag", "leg": "Leg", "hinge": Vector3(0, 0.90, 0.40), "legs": [Vector3(0.075, 0.75, 0.27), Vector3(-0.075, 0.75, 0.27), Vector3(0.075, 0.75, -0.36), Vector3(-0.075, 0.75, -0.36)], "graze": 1.95},
	"Boar": {"file": FOLDER + "boar.glb", "body": "Paint", "leg": "Leg", "legs": [Vector3(0.15, 0.55, 0.36), Vector3(-0.15, 0.55, 0.36), Vector3(0.15, 0.55, -0.42), Vector3(-0.15, 0.55, -0.42)], "graze": 0.10},
	"Piglet": {"file": FOLDER + "piglet.glb", "body": "Paint", "leg": "Leg", "legs": [Vector3(0.06, 0.22, 0.144), Vector3(-0.06, 0.22, 0.144), Vector3(0.06, 0.22, -0.168), Vector3(-0.06, 0.22, -0.168)], "graze": 0.12},
}

## Animals of a few kinds in one place, drawn together: a handful of draw calls for the whole lot.
class Herd extends Node3D:
	var animals: Array[Dictionary] = []
	var parts := {} ## Kind -> {body, neck, leg}
	var middle := Vector3.ZERO
	var still := false ## Drawn for good: nobody is near.

var world: Node3D
var route: Ardennes
var rng := RandomNumberGenerator.new()
var clock := 0.0
var meadow: Herd
var park: Herd
var park_s := Vector2.ZERO ## From the first cattle grid to the last.
var ponies_s := 0.0
var hiker: Bears.Bear ## He has been standing here for a while.
var hiker_place := Transform3D.IDENTITY
var hiker_s := 0.0
var fisher: Bears.Bear
var fisher_place := Transform3D.IDENTITY
var fish: MeshInstance3D
var was := INF ## Where you were a moment ago, for the cattle grids.
var ahead_was := {} ## And the others.

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.ardennes
	name = "ArdennesSafari"
	rng.seed = 742 # Kilometres to Berlin.
	park_s = route.park
	ponies_s = route.data.marks.ponies
	hiker_s = park_s.y - 62.0

## What stands where, for ardennes_world._extras().
func places() -> Array:
	return [[ponies_s - 58.0, _meadow], [park_s.x - 42.0, _gate.bind(0)], [park_s.x + 2.0, _animals], [hiker_s - 40.0, _bears], [park_s.y - 30.0, _gate.bind(1)]]

func clear_views() -> void:
	for s in range(int(ponies_s) - 50, int(ponies_s) + 34, 6):
		for away in [12.0, 20.0, 30.0]: world.keep_free(world.p2(route.at(Ardennes.FLAT, s, away)))
	for s in range(int(park_s.x) - 20, int(park_s.y) + 10, 7): # Trees only here and there, and not beside the road.
		for away in [-9.0, 9.0]: world.keep_free(world.p2(route.at(Ardennes.FLAT, s, away)))
	world.sight(route.at(Ardennes.FLAT, ponies_s, 17.0) + Vector3.UP * 0.8, 42.0)
	for k in 4: world.reserved.append(world.p2(route.at(Ardennes.FLAT, hiker_s - 4.0 + k * 2.0, 4.4)))

## Height of the ground at p, near station s: verge, slope or open land.
func ground(p: Vector3, s: float) -> Vector3:
	var best := INF
	var at := s
	for i in range(-36, 37):
		var q := route.roads[Ardennes.FLAT].at(s + i * 2.0)
		var away := q.distance_squared_to(world.p2(p))
		if away < best:
			best = away
			at = s + i * 2.0
	var lateral: float = (p - route.at(Ardennes.FLAT, at)).dot(route.right(Ardennes.FLAT, at))
	p.y = route.level(Ardennes.FLAT, at, lateral, world.p2(p)) - 0.02
	return p

# --- herds -------------------------------------------------------------------------------------------

func _herd(title: String, middle: Vector3, list: Array) -> Herd:
	var herd := Herd.new()
	herd.name = title
	herd.middle = middle
	herd.position = middle
	add_child(herd)
	for item in list: # [kind, place, turn, size]
		herd.animals.append({"kind": item[0], "at": item[1] - middle, "turn": item[2], "size": item[3], "pitch": 0.0, "yaw": 0.0, "late": herd.animals.size() * 2.37, "deaf": herd.animals.size() % 5 == 4, "pace": 0.0, "gait": 0.0})
	for animal in herd.animals:
		if herd.parts.has(animal.kind): continue
		var kind: Dictionary = KINDS[animal.kind]
		var count: int = herd.animals.filter(func(other: Dictionary) -> bool: return other.kind == animal.kind).size()
		var source := (load(kind.file) as PackedScene).instantiate()
		var made := {}
		for part in ["body", "neck", "leg"]:
			if not kind.has(part): continue
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = (source.get_node(kind[part]) as MeshInstance3D).mesh
			many.instance_count = count * (4 if part == "leg" else 1)
			var node := MultiMeshInstance3D.new()
			node.name = "%s %s" % [animal.kind, part]
			node.multimesh = many
			node.material_override = world.paint("indoor") # What moves does not turn white.
			node.custom_aabb = AABB(Vector3(-190, -25, -190), Vector3(380, 50, 380)) if title == "Park" else AABB(Vector3(-40, -6, -40), Vector3(80, 14, 80))
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			herd.add_child(node)
			made[part] = many
		source.free()
		herd.parts[animal.kind] = made
	_draw(herd)
	return herd

## Heads go down to graze, come up now and then, and turn towards whoever passes.
func _graze(herd: Herd, dt: float, me: Vector3, near_m: float) -> void:
	for i in herd.animals.size():
		var animal: Dictionary = herd.animals[i]
		var most: float = KINDS[animal.kind].graze
		var phase := fposmod(clock * 0.12 + animal.late, 1.0)
		var bend := most * smoothstep(0.0, 0.12, phase) * (1.0 - smoothstep(0.74, 0.88, phase)) + 0.05 * sin(clock * 5.0 + i * 1.7) * smoothstep(0.12, 0.2, phase)
		var look := 0.0
		if absf(animal.pace) > 0.2: bend = 0.16 + 0.10 * sin(animal.gait)
		elif not animal.deaf and me.distance_squared_to(herd.middle + animal.at) < near_m * near_m:
			bend = 0.0
			var to: Vector3 = (me - herd.middle - animal.at).rotated(Vector3.UP, -animal.turn)
			look = clampf(atan2(to.x, to.z), -1.1, 1.1)
		animal.pitch = lerpf(animal.pitch, bend, 1.0 - exp(-dt * 3.2))
		animal.yaw = lerpf(animal.yaw, look, 1.0 - exp(-dt * 2.4))

func _draw(herd: Herd) -> void:
	var next := {}
	for animal in herd.animals:
		var kind: Dictionary = KINDS[animal.kind]
		var made: Dictionary = herd.parts[animal.kind]
		var n: int = next.get(animal.kind, 0)
		next[animal.kind] = n + 1
		var runs := clampf(absf(animal.pace) / 7.0, 0.0, 1.0)
		var body := Transform3D(Basis(Vector3.UP, animal.turn).scaled(Vector3.ONE * animal.size), animal.at + Vector3.UP * 0.09 * runs * absf(sin(animal.gait)))
		if runs > 0.0: body = body.rotated_local(Vector3.RIGHT, 0.06 * runs * sin(animal.gait + 0.6))
		if not kind.has("neck"): body = body.rotated_local(Vector3.UP, animal.yaw * 0.25).rotated_local(Vector3.RIGHT, animal.pitch)
		made.body.set_instance_transform(n, body)
		if made.has("neck"): made.neck.set_instance_transform(n, body * Transform3D(Basis.from_euler(Vector3(animal.pitch, animal.yaw * 0.9, 0)), kind.hinge))
		for k in 4:
			var swing: float = (0.25 + 0.55 * runs) * sin(animal.gait + [2.2, 1.5, 0.5, -0.2][k]) * clampf(absf(animal.pace), 0.0, 1.0)
			made.leg.set_instance_transform(n * 4 + k, body * Transform3D(Basis(Vector3.RIGHT, swing), kind.legs[k]))

# --- the ponies -------------------------------------------------------------------------------------------

const LANE := 10.4 ## The racer runs here, just behind the fence ...
const LAP := 23.0 ## ... from one end of the meadow to the other.

## A rail fence that follows the road in front and the river behind.
func _fence(line: Array, tint: Color, rails := [0.45, 0.85, 1.22]) -> void:
	var out: Kit.Batch = world.batch("plain")
	for i in line.size():
		var p: Vector3 = line[i]
		out.bar(p - Vector3.UP * 0.4, p + Vector3.UP * 1.35, 0.14, tint.darkened(0.1))
		if i == line.size() - 1: break
		for y in rails: out.bar(p + Vector3.UP * y, line[i + 1] + Vector3.UP * y, 0.085, tint)

func _meadow() -> void:
	var road := Ardennes.FLAT
	var front := []
	for k in 21: front.append(route.at(road, ponies_s - 27.0 + k * 2.7, 8.4))
	var middle := route.at(road, ponies_s, 0.0)
	var x := route.direction(road, ponies_s)
	var z := route.right(road, ponies_s)
	var at := func(ahead: float, away: float) -> Vector3: return ground(middle + x * ahead + z * away, ponies_s)
	var corners := [front[-1], at.call(21.0, 27.0), at.call(15.0, 37.0), at.call(-15.0, 37.0), at.call(-21.0, 27.0), front[0]]
	_fence(front, PALE)
	for i in corners.size() - 1:
		var side := []
		var count := maxi(2, roundi((corners[i + 1] - corners[i]).length() / 2.7))
		for k in count + 1: side.append(ground((corners[i] as Vector3).lerp(corners[i + 1], float(k) / count), ponies_s))
		_fence(side, PALE)
	# A stable, hay and a trough.
	var out: Kit.Batch = world.batch("plain")
	var barn_at: Vector3 = at.call(9.0, 32.5)
	var barn := Transform3D(Basis(Vector3.UP.cross(-z), Vector3.UP, -z), barn_at)
	out.block(barn.translated_local(Vector3(0, -0.5, 0)), Vector3(8.0, 3.0, 4.0), Color("8a4a34"))
	for k in 3:
		out.block(barn.translated_local(Vector3(-2.6 + k * 2.6, 0.1, 2.0)), Vector3(1.5, 1.9, 0.06), Color("2c211b"))
		out.block(barn.translated_local(Vector3(-2.6 + k * 2.6, 0.1, 2.05)), Vector3(1.5, 0.95, 0.06), PALE)
	for side in [-1.0, 1.0]:
		out.quad(barn * Vector3(-4.4, 2.3, side * 2.6), barn * Vector3(4.4, 2.3, side * 2.6), barn * Vector3(4.4, 3.9, 0), barn * Vector3(-4.4, 3.9, 0), barn.basis * Vector3(0, 1.4, side), world.SLATE_BLUE)
		out.triangle(barn * Vector3(side * 4.0, 2.5, -2.0), barn * Vector3(side * 4.0, 2.5, 2.0), barn * Vector3(side * 4.0, 3.8, 0), barn.basis.x * side, Color("8a4a34"))
	for item in [[1.0, 29.0], [0.2, 30.2], [-0.8, 29.2]]: out.block(Transform3D(barn.basis, at.call(item[0], item[1])), Vector3(1.1, 0.75, 0.8), Color("d2b25a"))
	world.commit("Pony meadow", 260.0)
	# What the jury of the race wants to have said.
	var sign: Transform3D = world.frame(road, ponies_s - 36.0, 5.9, -Kit.Path.ROAD_Y).rotated_local(Vector3.UP, PI - 0.22)
	out = world.batch("plain")
	for post in [-1.75, 1.75]: out.bar(sign * Vector3(post, -0.8, -0.1), sign * Vector3(post, 3.15, -0.1), 0.16, WOOD)
	out.block(sign.translated_local(Vector3(0, 3.1, -0.05)), Vector3(4.5, 0.12, 0.36), WOOD)
	world._panel(sign * Transform3D(Basis.IDENTITY, Vector3(0, 1.25, 0)), Vector2(4.2, 1.75), Color("f3e6c0"), [["LA COURSE N'EST PAS", 1.20, 92, world.SAIRA, Color("5a2f16")], ["UN CAMP DE PONEYS", 0.56, 100, world.SAIRA, Color("8e1628")]])
	world.commit("Pony sign", 200.0)
	# [ahead, away, looks, size, coat]. The first is the racer.
	var list := [["Fox", ground(route.at(road, ponies_s - LAP, LANE), ponies_s), 0.0, 1.04]]
	for item in [[-3.0, 17.0, 0.9, 1.0, "Patch"], [5.5, 15.2, 2.3, 0.96, "Patch"], [10.5, 19.0, -0.7, 1.05, "Fox"], [-10.0, 18.5, 1.7, 1.0, "Fox"], [-8.0, 26.0, -1.1, 0.98, "Patch"], [1.6, 23.0, 0.2, 1.04, "Patch"], [3.0, 24.2, 2.0, 0.62, "Fox"], [-14.0, 23.0, 2.8, 1.0, "Patch"], [-1.5, 31.0, -2.0, 0.64, "Patch"]]:
		list.append([item[4], at.call(item[0], item[1]), item[2], item[3]])
	meadow = _herd("Ponies", middle + z * 18.0, list)
	meadow.animals[0]["s"] = ponies_s - LAP
	var guests := {}
	for s in [-20.0, -18.6, 6.0, 7.2, 8.1]: # They lean over the fence.
		var p := route.at(road, ponies_s + s, 7.6)
		world._person(guests, p, route.right(road, ponies_s + s))
	world._emit(guests)

## One of them thinks it is a racehorse. It waits at the near end, runs along with you, loses, and walks back.
func _race(dt: float, here: Dictionary, speed: float) -> void:
	var pony: Dictionary = meadow.animals[0]
	var first := ponies_s - LAP
	var last := ponies_s + LAP
	var near: bool = here.road == Ardennes.FLAT and here.s > first - 16.0 and here.s < last + 20.0
	var wish := 0.0
	if near and here.s > pony.s - 7.0 and pony.s < last: wish = clampf(speed * 0.94, 3.0, 9.6)
	elif not near and pony.s > first + 0.1: wish = -1.3
	pony.pace = move_toward(pony.pace, wish, dt * (9.0 if absf(wish) > 2.0 else 5.0))
	if pony.s + pony.pace * dt > last: pony.pace = 0.0
	pony.s = clampf(pony.s + pony.pace * dt, first, last)
	pony.gait = fposmod(pony.gait + pony.pace * dt * 2.9, TAU)
	var d := route.direction(Ardennes.FLAT, pony.s) * (-1.0 if pony.pace < -0.1 else 1.0)
	if absf(pony.pace) > 0.2: pony.turn = lerp_angle(pony.turn, atan2(d.x, d.z), 1.0 - exp(-dt * 6.0))
	var p := route.at(Ardennes.FLAT, pony.s, LANE)
	pony.at = p - meadow.middle

# --- the park ------------------------------------------------------------------------------------------------

## A cattle grid: steel tubes over a pit, a gate that stands open, and a fence that runs off into the woods.
func _gate(which: int) -> void:
	var road := Ardennes.FLAT
	var s := park_s.x if which == 0 else park_s.y
	var out: Kit.Batch = world.batch("plain")
	var steel := Color("a9b0b3")
	var half := route.half_width(road, s)
	var long := Ardennes.GRID_M
	for side in [-1.0, 1.0]: # The concrete edge.
		for end in [0.0, 1.0]:
			var p := route.at(road, s + end * long, 0.0)
			out.block(Transform3D(world.frame(road, s + end * long, 0.0).basis, p - Vector3.UP * 0.08), Vector3(half * 2.0 + 0.5, 0.094, 0.28), Color("b6b1a4"))
		out.block(Transform3D(world.frame(road, s + long * 0.5, 0.0).basis, route.at(road, s + long * 0.5, side * (half + 0.12)) - Vector3.UP * 0.08), Vector3(0.24, 0.13, long), Color("b6b1a4"))
	var a := route.at(road, s, -half) + Vector3.UP * 0.008
	var b := route.at(road, s, half) + Vector3.UP * 0.008
	var c := route.at(road, s + long, half) + Vector3.UP * 0.008
	var d := route.at(road, s + long, -half) + Vector3.UP * 0.008
	out.quad(a, b, c, d, Vector3.UP, Color("15171a"))
	for k in 17:
		var at: float = s + 0.14 + k * (long - 0.28) / 16.0
		out.block(Transform3D(world.frame(road, at, 0.0).basis, route.at(road, at, 0.0) + Vector3.UP * 0.004), Vector3(half * 2.0, 0.022, 0.085), steel.darkened(0.05 * (k % 2)))
	for side in [-1.0, 1.0]:
		var foot := route.at(road, s + long * 0.5, side * (half + 0.55))
		var aside: Vector3 = route.right(road, s) * side
		var ahead := route.direction(road, s)
		out.bar(foot - Vector3.UP * 0.5, foot + Vector3.UP * 2.1, 0.24, WOOD)
		out.block(Transform3D(Basis.IDENTITY, foot + Vector3.UP * 2.1), Vector3(0.34, 0.10, 0.34), WOOD.lightened(0.2))
		# The gate itself stands open, back along the road.
		var away: Vector3 = ahead * (-1.0 if which == 0 else 1.0)
		for y in [0.35, 0.7, 1.05, 1.4]: out.bar(foot + Vector3.UP * y, foot + away * 2.9 + aside * 0.35 + Vector3.UP * y, 0.07, steel)
		for t in [0.0, 1.0]: out.bar(foot + (away * 2.9 + aside * 0.35) * t + Vector3.UP * 0.3, foot + (away * 2.9 + aside * 0.35) * t + Vector3.UP * 1.45, 0.07, steel)
		out.bar(foot + Vector3.UP * 0.35, foot + away * 2.9 + aside * 0.35 + Vector3.UP * 1.4, 0.05, steel)
		var line := []
		for k in 11: line.append(ground(foot + aside * k * 2.6, s))
		_fence(line, WOOD, [0.4, 0.8, 1.2, 1.6])
	world.commit("Cattle grid %d" % which, 220.0)
	if which == 0:
		world._board(road, s - 36.0, 5.4, Vector2(2.4, 1.5), Color("f2efe6"), [["PASSAGE CANADIEN", 1.10, 62, world.SAIRA, Kit_INK], ["tenez votre guidon", 0.76, 54, world.SAIRA, world.WINE], ["et vos dents", 0.36, 54, world.SAIRA, world.WINE]])
		world._board(road, s - 9.0, 5.6, Vector2(3.5, 1.9), Color("1f6b3c"), [["PARC SAFARI", 1.38, 118, world.SAIRA], ["RESTEZ SUR VOTRE VÉLO", 0.82, 64, world.SAIRA, world.YELLOW], ["cerfs  ·  sangliers  ·  2 ours", 0.36, 48, world.SAIRA]], 1.5)
	else: world._board(road, s - 12.0, 5.6, Vector2(3.0, 1.4), Color("1f6b3c"), [["AU REVOIR", 0.90, 100, world.SAIRA], ["comptez vos coureurs", 0.36, 58, world.SAIRA, world.YELLOW]], 1.5)

const Kit_INK := Color("17181b")

## Deer on the slope, boar in the mud; on the other side a few more, between the road and the river.
func _animals() -> void:
	var road := Ardennes.FLAT
	var list := []
	var spots: Array[Vector3] = []
	var put := func(kind: String, s: float, lateral: float, size: float) -> void:
		var p := ground(route.at(road, s, lateral), s)
		if not world.nature.dry(p, 7.5) or spots.any(func(q: Vector3) -> bool: return q.distance_squared_to(p) < 2.2 * size): return
		spots.append(p)
		list.append([kind, p, rng.randf() * TAU, size])
	for group in [[24.0, -13.0, 8], [30.0, 13.0, 4], [70.0, 12.0, 6], [84.0, -25.0, 6], [124.0, -13.0, 9], [132.0, 13.5, 5], [176.0, 14.0, 5], [188.0, -24.0, 6], [232.0, -13.5, 9], [250.0, 15.0, 4], [292.0, -15.0, 7]]: # Deer keep together; one of them has the antlers.
		for i in group[2]: put.call("Stag" if i == 0 else "Doe", park_s.x + group[0] + rng.randf_range(-11.0, 11.0), group[1] + rng.randf_range(-5.5, 6.5), rng.randf_range(1.34, 1.46) if i == 0 else rng.randf_range(0.72, 0.8) if i % 4 == 3 else rng.randf_range(1.08, 1.22))
	var wallows: Array[Vector2] = []
	for group in [[50.0, 11.5, 2, 5], [92.0, -11.5, 4, 8], [156.0, 11.5, 3, 7], [204.0, -11.5, 4, 9], [268.0, -11.5, 4, 8]]:
		wallows.append(Vector2(park_s.x + group[0], group[1]))
		for i in group[2] + group[3]:
			var old: bool = i < group[2]
			put.call("Boar" if old else "Piglet", park_s.x + group[0] + rng.randf_range(-4.5, 4.5), group[1] + rng.randf_range(-2.6, 2.6), rng.randf_range(1.05, 1.25) if old else rng.randf_range(1.2, 1.5))
	# The mud they stand in, feeding racks, a few stones and dead trunks.
	var out: Kit.Batch = world.batch("plain")
	for spot in wallows:
		var o := ground(route.at(road, spot.x, spot.y), spot.x)
		var edge := func(k: int, share: float) -> Vector3:
			var turn := TAU * (k % 14) / 14.0
			return ground(o + Vector3(cos(turn), 0, sin(turn)) * (3.9 + 0.9 * sin((k % 14) * 2.3)) * share, spot.x) + Vector3.UP * (0.055 if share < 1.0 else 0.02)
		for k in 14:
			var tint := Color("5d4630").lightened(0.04 * (k % 3))
			out.triangle(o + Vector3.UP * 0.055, edge.call(k, 0.55), edge.call(k + 1, 0.55), Vector3.UP, tint)
			out.quad(edge.call(k, 0.55), edge.call(k, 1.0), edge.call(k + 1, 1.0), edge.call(k + 1, 0.55), Vector3.UP, tint.lerp(Color("5f7a35"), 0.25))
	for spot in [Vector2(park_s.x + 36.0, -24.0), Vector2(park_s.x + 122.0, -26.0), Vector2(park_s.x + 236.0, -25.0)]:
		var rack := Transform3D(world.frame(road, spot.x, 0.0).basis.rotated(Vector3.UP, 0.5), ground(route.at(road, spot.x, spot.y), spot.x))
		for z in [-1.4, 1.4]:
			for x in [-0.6, 0.6]: out.bar(rack * Vector3(x, -0.3, z), rack * Vector3(-x * 0.2, 2.1, z), 0.12, WOOD)
		for side in [-1.0, 1.0]:
			out.quad(rack * Vector3(side * 1.2, 1.9, -1.9), rack * Vector3(side * 1.2, 1.9, 1.9), rack * Vector3(0, 2.7, 1.9), rack * Vector3(0, 2.7, -1.9), rack.basis * Vector3(side, 1, 0), world.SLATE_BLUE)
			out.quad(rack * Vector3(side * 1.2, 1.88, -1.9), rack * Vector3(side * 1.2, 1.88, 1.9), rack * Vector3(0, 2.68, 1.9), rack * Vector3(0, 2.68, -1.9), rack.basis * Vector3(-side, -1, 0), WOOD.darkened(0.3))
		out.block(rack.translated_local(Vector3(0, 0.75, 0)), Vector3(0.9, 0.75, 2.7), Color("c9b060"))
	world.commit("Park", 260.0)
	var stones: Array[Transform3D] = []
	for i in 16:
		var s := park_s.x + rng.randf_range(8.0, 300.0)
		var p := ground(route.at(road, s, (-1.0 if i % 3 else 1.0) * rng.randf_range(10.0, 34.0)), s)
		if world.nature.dry(p, 6.0): stones.append(world.nature._boulder(p, rng.randf_range(0.5, 1.5)))
	world.scatter(world.nature.boulder_mesh(0), stones, "Park stones", 240.0)
	var oaks: Array[Vector3] = []
	for i in 26: # A few old trees to stand under.
		var s := park_s.x + 10.0 + i * 11.6
		var p := ground(route.at(road, s, (-1.0 if i % 3 else 1.0) * rng.randf_range(20.0, 44.0)), s)
		if world.is_free(world.p2(p), 15.0) and world.nature.dry(p, 7.0): oaks.append(p - Vector3.UP * 0.2)
	world.trees("plane", oaks, 300.0)
	park = _herd("Park", route.at(road, (park_s.x + park_s.y) * 0.5), list)

# --- the bears ---------------------------------------------------------------------------------------------------

func _paint() -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://venues/berlin_city/berlin_city_bear.gdshader")
	paint.set_shader_parameter("grain", world.paint("plain").get_shader_parameter("grain"))
	paint.set_shader_parameter("power", 0.0) # No street lamps here.
	return paint

func _bears() -> void:
	var road := Ardennes.FLAT
	var source := (load(BERLIN + "bear.glb") as PackedScene).instantiate() as Node3D
	hiker = Bears.Bear.new(source, _paint())
	fisher = Bears.Bear.new(source, _paint())
	source.free()
	for bear in [hiker, fisher]:
		bear.snack.hide()
		add_child(bear.top)
	# He stands on the right, half turned to whoever comes, with a cardboard sign and all he owns in one suitcase.
	var toward := -route.direction(road, hiker_s) - route.right(road, hiker_s) * 0.35
	hiker_place = Transform3D(Basis(Vector3.UP, atan2(toward.x, toward.z)), route.at(road, hiker_s, route.half_width(road, hiker_s) + 1.55))
	hiker.stand(hiker_place)
	hiker.hold("statue", 1.0)
	var card := Node3D.new()
	card.name = "Cardboard"
	card.position = Vector3(0.10, 1.42, 0.86)
	card.rotation = Vector3(-0.10, 0.0, 0.05)
	hiker.top.add_child(card)
	var out := Kit.Batch.new()
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, -0.27, 0)), Vector3(1.24, 0.54, 0.025), Color("b98d5a"))
	out.block(Transform3D(Basis(Vector3.BACK, 0.02), Vector3(0.30, 0.20, 0.014)), Vector3(0.30, 0.06, 0.006), Color("d8c49a")) # Tape.
	_solid(card, out)
	var word := Label3D.new()
	word.text = "BERLIN"
	word.font = load(world.SAIRA)
	word.font_size = 120
	word.pixel_size = 0.0028
	word.outline_size = 0
	word.modulate = Color("1b1613")
	word.double_sided = false
	word.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	word.position = Vector3(0, -0.02, 0.018)
	word.visibility_range_end = 160.0
	card.add_child(word)
	# A thumb, for a paw with claws does not say enough.
	out = Kit.Batch.new()
	out.bar(Vector3(0, -0.42, 0.02), Vector3(0.0, -0.44, 0.27), 0.095, Color("735a44"))
	out.bar(Vector3(0, -0.44, 0.27), Vector3(0.0, -0.44, 0.31), 0.06, Color("2a211b"))
	_solid(hiker.paws[1], out)
	out = world.batch("plain")
	var bag := hiker_place * Transform3D(Basis(Vector3.UP, 0.5), Vector3(1.25, 0.0, -0.1))
	out.block(bag, Vector3(0.95, 0.62, 0.30), Color("8a5a34"))
	for x in [-0.28, 0.28]: out.block(bag.translated_local(Vector3(x, 0.0, 0.0)), Vector3(0.07, 0.64, 0.32), Color("4a2f1c"))
	out.bar(bag * Vector3(-0.14, 0.62, 0), bag * Vector3(-0.10, 0.74, 0), 0.04, Color("2a1c12"))
	out.bar(bag * Vector3(0.14, 0.62, 0), bag * Vector3(0.10, 0.74, 0), 0.04, Color("2a1c12"))
	out.bar(bag * Vector3(-0.11, 0.73, 0), bag * Vector3(0.11, 0.73, 0), 0.04, Color("2a1c12"))
	out.block(bag.translated_local(Vector3(0.05, 0.20, 0.153)), Vector3(0.26, 0.18, 0.008), Color("f2c52e")) # A sticker of a town he knows.
	world.commit("Suitcase", 120.0)
	world.sight(hiker_place.origin + Vector3.UP * 1.9, 40.0)
	# The other one has found his dinner where the river comes closest.
	var spot := _closest_water(park_s.x + 60.0, hiker_s - 30.0)
	fisher_place = spot
	fisher.stand(spot)
	fisher.hold("walk", 1.0)
	world.sight(spot.origin + Vector3.UP * 1.0, 46.0)
	fish = MeshInstance3D.new()
	fish.name = "Trout"
	out = Kit.Batch.new()
	for side in [-1.0, 1.0]:
		out.quad(Vector3(-0.24, 0, 0), Vector3(0, -0.09, 0.035 * side), Vector3(0.26, 0, 0), Vector3(0, 0.09, 0.035 * side), Vector3(0, 0, side), Color("c4ccd0"))
		out.triangle(Vector3(-0.20, 0, 0), Vector3(-0.38, 0.11, 0), Vector3(-0.38, -0.11, 0), Vector3(0, 0, side), Color("93a0a6"))
	fish.mesh = out.mesh(null, world.paint("indoor"))
	fish.visibility_range_end = 120.0
	fish.hide()
	add_child(fish)

func _solid(parent: Node3D, out: Kit.Batch) -> void:
	var node := MeshInstance3D.new()
	node.mesh = out.mesh(null, world.paint("indoor"))
	node.visibility_range_end = 200.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)

## Where the river runs closest to the road between these stations: a place in the shallows, looking upstream.
func _closest_water(from: float, to: float) -> Transform3D:
	var river: Dictionary = world.nature.rivers.filter(func(item: Dictionary) -> bool: return item.road == Ardennes.FLAT)[0]
	var best := INF
	var found := Transform3D.IDENTITY
	var s := from
	while s < to:
		var me := route.at(Ardennes.FLAT, s)
		for i in range(3, river.course.size() - 3, 2):
			var p: Vector3 = river.course[i]
			var away := Vector2(p.x - me.x, p.z - me.z).length_squared()
			if away >= best: continue
			best = away
			var back: Vector3 = ((me - p) * Vector3(1, 0, 1)).normalized()
			var up: Vector3 = ((river.course[i - 2] - river.course[i + 2]) * Vector3(1, 0, 1)).normalized()
			var look := (up + back * 0.35).normalized()
			found = Transform3D(Basis(Vector3.UP, atan2(look.x, look.z)), p + back * (river.wide[i] - 1.5) - Vector3.UP * 0.42)
		s += 6.0
	return found

func _run_hiker(_dt: float, me: Vector3) -> void:
	var to := hiker_place.affine_inverse() * me
	var near := me.distance_to(hiker_place.origin)
	var behind := to.z < -1.0 # You have ridden past. He is used to it.
	var hope := 1.0 - smoothstep(30.0, 75.0, near) if not behind else 0.0
	hiker.hold("statue", 1.0)
	hiker.draw(0.0, 0.0, 0.12 * hope * maxf(0.0, sin(clock * 3.0)), clampf(atan2(to.x, to.z), -1.2, 1.2) * smoothstep(90.0, 50.0, near))
	hiker.body.rotation.z = 0.04 * sin(clock * 1.3)
	# Left paw on the cardboard, right paw out over the road, and the thumb goes up and down.
	hiker.arms[0].rotation = Vector3(-0.15, 0, -0.10)
	hiker.paws[0].rotation = Vector3(-0.35, 0, -0.30)
	var wave := 0.16 * hope * sin(clock * 5.2)
	hiker.arms[1].rotation = Vector3(-0.20 + 0.35 * (1.0 if behind else 0.0), 0, -1.18 + wave)
	hiker.paws[1].rotation = Vector3(-0.10 + wave, 0, 0.18)

func _run_fisher(dt: float) -> void:
	var turn := fposmod(clock, 7.0) # He waits, strikes, chews, and waits again.
	var strike := smoothstep(3.4, 3.7, turn) * (1.0 - smoothstep(4.0, 4.5, turn))
	fisher.hold("walk", 1.0 - exp(-dt * 6.0))
	fisher.draw(0.0, 0.9, maxf(0.0, sin(turn * 9.0)) * smoothstep(4.4, 4.7, turn) * (1.0 - smoothstep(6.3, 6.6, turn)), 0.25 * sin(clock * 0.9) * (1.0 - strike))
	fisher.head.rotation.x = 0.42 + 0.75 * strike - 0.45 * smoothstep(4.3, 4.8, turn) * (1.0 - smoothstep(6.5, 7.0, turn))
	fisher.body.rotation.x += 0.10 + 0.16 * strike
	fisher.arms[0].rotation.x -= 0.9 * strike
	fish.visible = turn > 4.1 and turn < 6.0
	if fish.visible: fish.global_transform = Transform3D(fisher.head.global_basis.orthonormalized() * Basis(Vector3.BACK, 0.5 * sin(clock * 22.0)), fisher.head.global_transform * Vector3(0, -0.10, 0.60))

# --- every frame ----------------------------------------------------------------------------------------------------

func animate(dt: float, ride: Node, here: Dictionary) -> void:
	clock += dt
	if here.road != Ardennes.FLAT:
		was = INF
		return
	var me := route.at(here.road, here.s)
	if meadow != null and absf(here.s - ponies_s) < AWAKE:
		_graze(meadow, dt, me, 40.0)
		_race(dt, here, ride.speed)
		_draw(meadow)
	if park != null and here.s > park_s.x - 150.0 and here.s < park_s.y + 60.0:
		_graze(park, dt, me, 34.0)
		_draw(park)
	if hiker != null and absf(here.s - hiker_s) < 200.0:
		_run_hiker(dt, me)
		_run_fisher(dt)
	# Under your wheels: front, and a moment later back. You hear it once.
	for grid in [park_s.x, park_s.y]:
		if was < grid and here.s >= grid and here.s < grid + 30.0: world.life.events.append("grid")
	if was < hiker_s - 26.0 and here.s >= hiker_s - 26.0 and here.s < hiker_s: world.life.events.append("hiker")
	for mover in ride.convoy.everyone(): # And under those in front of you, a little softer.
		var s: float = here.s + mover.progress - ride.progress
		for grid in [park_s.x, park_s.y]:
			if s > here.s + 2.0 and s < here.s + 45.0 and s >= grid and ahead_was.get(mover, INF) < grid and not "grid_ahead" in world.life.events: world.life.events.append("grid_ahead")
		ahead_was[mover] = s
	was = here.s
