extends Node3D
## Woods, rocks and streams of the Ardennes. Beside the road stand two or three rows of real
## trees; behind those everything is simple, for you hardly see it. How the land lies comes
## from ardennes_valleys.py; see also ardennes_route.lie().
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const Kit := preload("res://venues/roubaix/tour/tour_kit.gd")
const Rider := preload("res://rider_visual.gd")
const TILE := 20 ## Cells of the land in one patch of distant woods.
const REACH := 14.5 ## Half the width of the strip that holds a stream.
const PIECE := 40 ## Points of a stream in one mesh.
const KAYAKS := 4
const CAVERS := 3 ## ... and so many who come out of the cave when you ride past it.
const OUT_OF_CAVE := [15.5, 12.8, 10.2] ## Seconds before you are there: then they start, 26 m inside the hill.
const CREWS := [["#e8432e", "#f2c52e"], ["#f2c52e", "#1f5fc4"], ["#2aa06a", "#e8432e"], ["#ec622a", "#f4f1e8"]]

var world: Node3D
var route: Ardennes
var rng := RandomNumberGenerator.new()
var meshes := {}
var rivers: Array[Dictionary] = []
var kayaks: Array[Node3D] = []
var paddles: Array[Node3D] = []
var afloat: Array[Dictionary] = [] ## {river, at, speed}; empty = ashore.
var _loud := {} ## Road and place -> how loud the water is there.
var clock := 0.0
var next_launch := 0.0
var cavers_out := 0
var clear := 0.0 ## Seconds that you have had a paddler in plain view; only then somebody mentions him.

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.ardennes
	name = "ArdennesNature"
	rng.seed = 18920529
	for item in route.data.rivers:
		var river: Dictionary = item.duplicate()
		river.runs = PackedFloat32Array([0.0])
		for i in range(1, item.course.size()): river.runs.append(river.runs[-1] + item.course[i].distance_to(item.course[i - 1]))
		rivers.append(river)
	for i in KAYAKS + CAVERS:
		kayaks.append(_kayak(CREWS[i % CREWS.size()]))
		afloat.append({})

## What still has to be made, a bit at a time: called when the planning starts.
func tasks() -> Array[Callable]:
	var list: Array[Callable] = []
	for river in rivers:
		var i := 0
		while i < river.course.size() - 1:
			list.append(_stream.bind(river, i, mini(i + PIECE, river.course.size() - 1)))
			i += PIECE
	return list

func far_tasks() -> Array[Callable]:
	var list: Array[Callable] = []
	var data := route.data
	var rows := data.land.size() / data.columns
	for z in range(0, rows, TILE):
		for x in range(0, data.columns, TILE): list.append(_far.bind(x, z))
	return list

# --- beside the road ----------------------------------------------------------------------------

## Trees, undergrowth and rocks between the shoulder and the distant woods.
func roadside(road: int, a: float, b: float, near := 0.0) -> void:
	var spruces: Array[Vector3] = []
	var oaks: Array[Vector3] = []
	var bushes: Array[Vector3] = []
	var ferns: Array[Vector3] = []
	var boulders: Array[Transform3D] = []
	# Stretches of spruce and of beech and oak take turns.
	for side in [-1.0, 1.0]:
		var dark := 0.5 + 0.5 * sin(a / 170.0 + road * 2.0 + side)
		var s := a
		while s < b:
			var kind := route.lie(road, s, side)
			var half := route.half_width(road, s)
			match kind:
				Ardennes.LEVEL, Ardennes.BANK, Ardennes.ROCK:
					var first := half + (8.6 if kind == Ardennes.ROCK else 5.0) + near
					for row in 3:
						var away := first + row * 4.6 + rng.randf_range(-1.3, 1.3)
						var p := route.at(road, s + rng.randf_range(-1.8, 1.8), side * away)
						if not world.is_free(world.p2(p), minf(away - 1.4, 11.0)): continue
						p.y -= 0.25
						if rng.randf() < 0.24 + 0.62 * dark: spruces.append(p)
						else: oaks.append(p)
					if rng.randf() < 0.55:
						var p := route.at(road, s + 2.0, side * (half + rng.randf_range(3.6, 8.0) + near * 0.6))
						if world.is_free(world.p2(p), half + 2.6): (ferns if rng.randf() < 0.62 else bushes).append(p - Vector3.UP * 0.1)
					if kind != Ardennes.LEVEL and rng.randf() < 0.16:
						var p := route.at(road, s, side * (half + rng.randf_range(4.0, 9.0)))
						if world.is_free(world.p2(p), half + 2.8): boulders.append(_boulder(p, rng.randf_range(0.5, 1.3)))
				Ardennes.SHADE: # Tall trunks, and the river glitters in between.
					for row in 4:
						if rng.randf() > 0.52: continue
						var p := route.at(road, s + rng.randf_range(-2.4, 2.4), side * (half + 4.6 + row * 6.4 + rng.randf_range(-2.2, 2.2)))
						if world.is_free(world.p2(p), half + 3.4) and dry(p, 6.0): (spruces if rng.randf() < 0.10 else oaks).append(world._ground(p) - Vector3.UP * 0.2)
					if rng.randf() < 0.45:
						var p := route.at(road, s, side * (half + rng.randf_range(2.6, 7.0)))
						if world.is_free(world.p2(p), half + 2.2): ferns.append(p - Vector3.UP * 0.05)
				Ardennes.VALE: # An open view, with an alder now and then.
					if rng.randf() < 0.13:
						var p := route.at(road, s, side * rng.randf_range(12.0, 17.0))
						if world.is_free(world.p2(p), 9.0) and dry(p, 5.5): (oaks if rng.randf() < 0.4 else bushes).append(world._ground(p))
					if rng.randf() < 0.3:
						var p := route.at(road, s, side * rng.randf_range(half + 2.4, 13.0))
						if world.is_free(world.p2(p), half + 2.2): ferns.append(p - Vector3.UP * 0.05)
				Ardennes.HEATH, Ardennes.MEADOW, Ardennes.SLOPE:
					if rng.randf() < (0.10 if kind == Ardennes.HEATH else 0.035):
						var p := route.at(road, s, side * rng.randf_range(15.0, 38.0))
						if world.is_free(world.p2(p), 13.0): (spruces if kind == Ardennes.HEATH and rng.randf() < 0.6 else oaks).append(p - Vector3.UP * 0.1)
			s += 5.4
		_cliff(road, a, b, side)
	world.trees("spruce", spruces, 330.0, true)
	world.trees("forest", oaks, 330.0, true)
	world.trees("bush", bushes, 150.0)
	world.trees("fern", ferns, 110.0)
	world.scatter(boulder_mesh(0), boulders, "Boulders", 240.0)

## Far enough from the water.
func dry(p: Vector3, away: float) -> bool:
	for river in rivers:
		for i in range(0, river.course.size(), 3):
			if Vector2(river.course[i].x - p.x, river.course[i].z - p.z).length_squared() < away * away: return false
	return true

## Bare rock beside the road, in layers that lean over, as along the Ourthe.
func _cliff(road: int, a: float, b: float, side: float) -> void:
	var out: Kit.Batch = world.batch("plain")
	var step := 1.7
	var columns := maxi(1, ceili((b - a) / step))
	var before := []
	for i in columns + 1:
		var s := lerpf(a, b, float(i) / columns)
		var row := []
		if route.lie(road, s, side) == Ardennes.ROCK and not route.in_wedge(road, s, side):
			# The same numbers on both sides of a join between two pieces.
			var h := _wobble(s * 0.021 + road * 7.0 + side) * 0.5 + _wobble(s * 0.09 + 3.0) * 0.32 + _wobble(s * 0.31) * 0.18
			var tall := 2.2 + 6.8 * h * smoothstep(0.0, 1.0, _edge(road, s, side))
			var half := route.half_width(road, s)
			for k in 6:
				var t := k / 5.0
				var ledge := 0.55 * _wobble(s * 0.27 + k * 2.7) + (0.5 if k in [2, 4] else 0.0)
				var p := route.at(road, s, side * (half + 4.6 + t * 1.5 + ledge))
				p.y = route.at(road, s, side * (half + 4.6)).y - 0.5 + t * (tall + 0.5)
				row.append(p)
			row.append(route.at(road, s, side * (half + 10.5)) + Vector3.UP * 0.1)
			row[6].y = maxf(row[6].y, row[5].y - 0.8)
		if not before.is_empty() and not row.is_empty():
			var out_to: Vector3 = route.right(road, s) * -side
			for k in 6:
				var tone := Color("a3a7a4").lerp(Color("787e7e"), _wobble(s * 0.4 + k * 1.9)).lerp(Color("8d8a6c"), 0.5 * _wobble(k * 3.1 + s * 0.05))
				if k == 5: tone = Color("61733f")
				var facing := out_to + Vector3.UP * (0.25 if k < 5 else 2.0)
				out.triangle(before[k], row[k], row[k + 1], facing, tone)
				out.triangle(before[k], row[k + 1], before[k + 1], facing, tone.darkened(0.07))
		before = row

## How far a cliff is from its own ends: it rises out of the ground.
func _edge(road: int, s: float, side: float) -> float:
	for k in 4:
		if route.lie(road, s - k * 6.0, side) != Ardennes.ROCK or route.lie(road, s + k * 6.0, side) != Ardennes.ROCK: return k / 4.0
	return 1.0

func _wobble(x: float) -> float:
	var i := floorf(x)
	return lerpf(fposmod(sin(i * 91.7) * 4373.1, 1.0), fposmod(sin((i + 1.0) * 91.7) * 4373.1, 1.0), smoothstep(0.0, 1.0, x - i))

func _boulder(p: Vector3, size: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size * rng.randf_range(0.8, 1.5), size * rng.randf_range(0.6, 1.0), size)), p)

func boulder_mesh(variant: int) -> ArrayMesh:
	var key := "boulder%d" % variant
	if meshes.has(key): return meshes[key]
	var r := RandomNumberGenerator.new()
	r.seed = hash(key)
	var out := Kit.Batch.new()
	var rings := [[-0.55, 0.75], [0.0, 1.0], [0.55, 0.72], [0.86, 0.30]]
	var points := []
	for ring in rings:
		var line := []
		for k in 7: line.append(Vector3(cos(TAU * k / 7.0), 0, sin(TAU * k / 7.0)) * ring[1] * r.randf_range(0.82, 1.12) + Vector3.UP * (ring[0] + r.randf_range(-0.08, 0.08)))
		points.append(line)
	for i in 3:
		for k in 7:
			var a: Vector3 = points[i][k]
			var b: Vector3 = points[i][(k + 1) % 7]
			var c: Vector3 = points[i + 1][(k + 1) % 7]
			var d: Vector3 = points[i + 1][k]
			var tone := Color("93928a").lerp(Color("aaa79b"), r.randf()).lerp(Color("5a6340"), 0.45 if i == 2 and r.randf() < 0.6 else 0.0)
			out.triangle(a, b, c, a + c, tone)
			out.triangle(a, c, d, a + c, tone.darkened(0.05))
	for k in 7: out.triangle(points[3][k], points[3][(k + 1) % 7], Vector3(0, 0.95, 0), Vector3.UP, Color("6a7050"))
	meshes[key] = out.mesh(null, world.paint("plain"))
	return meshes[key]

# --- in the distance --------------------------------------------------------------------------------

## A tree of twenty triangles.
func far_mesh(kind: String) -> ArrayMesh:
	if meshes.has(kind): return meshes[kind]
	var r := RandomNumberGenerator.new()
	r.seed = hash(kind)
	var out := Kit.Batch.new()
	var tiers := [[1.0, 2.9, 8.6], [5.6, 2.1, 12.0], [9.0, 1.2, 14.8]] if kind == "far_spruce" else [[0.4, 1.9, 4.0], [4.0, 3.3, 8.2], [8.2, 2.5, 11.4]]
	var tone := Color("2f4c36") if kind == "far_spruce" else Color("55713a")
	for i in tiers.size():
		var tier: Array = tiers[i]
		for k in 6:
			var a := TAU * k / 6.0 + i * 0.5
			var b := TAU * (k + 1) / 6.0 + i * 0.5
			var outwards := Vector3(cos((a + b) * 0.5), 0.5, sin((a + b) * 0.5))
			var shade := tone.lightened(0.06 * i + r.randf() * 0.05)
			var ragged := func(turn: int, ring: int) -> float: return 1.0 + 0.26 * sin((turn % 6) * 2.1 + ring * 1.7)
			var u := Vector3(cos(a) * tier[1] * ragged.call(k, i), tier[0], sin(a) * tier[1] * ragged.call(k, i))
			var w := Vector3(cos(b) * tier[1] * ragged.call(k + 1, i), tier[0], sin(b) * tier[1] * ragged.call(k + 1, i))
			if kind == "far_spruce" or i == 2: out.triangle(u, w, Vector3(0, tier[2], 0), outwards, shade)
			else:
				var next: float = tiers[i + 1][1]
				var c := TAU * k / 6.0 + (i + 1) * 0.5
				var d := TAU * (k + 1) / 6.0 + (i + 1) * 0.5
				var n0: float = next * ragged.call(k, i + 1)
				var n1: float = next * ragged.call(k + 1, i + 1)
				out.quad(u, w, Vector3(cos(d) * n1, tier[2], sin(d) * n1), Vector3(cos(c) * n0, tier[2], sin(c) * n0), outwards, shade.darkened(0.12 if i == 0 else 0.0))
	# Round shading: together they are a wood, not a heap of crystals.
	for n in out.normals.size():
		var v := out.vertices[n]
		out.normals[n] = (Vector3(v.x, 0, v.z).normalized() + Vector3.UP * 0.8).normalized()
	meshes[kind] = out.mesh(null, world.paint("far"))
	return meshes[kind]

func _far(x0: int, z0: int) -> void:
	var data := route.data
	var rows := data.land.size() / data.columns
	var r := RandomNumberGenerator.new()
	r.seed = x0 * 7919 + z0
	var dark: Array[Transform3D] = []
	var light: Array[Transform3D] = []
	for z in range(z0, mini(z0 + TILE, rows - 1)):
		for x in range(x0, mini(x0 + TILE, data.columns - 1)):
			var density := data.forest[z * data.columns + x]
			if density == 0: continue
			var chance := 1.7 if density == 2 else 0.5
			while r.randf() < chance:
				chance -= 1.0
				var p := data.origin + Vector2(x + r.randf_range(-0.5, 0.5), z + r.randf_range(-0.5, 0.5)) * data.grid
				var size := r.randf_range(0.82, 1.28)
				var pose := Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3(size, size * r.randf_range(0.9, 1.15), size)), Vector3(p.x, route.land(p) - 0.4, p.y))
				var stand := sin(p.x / 63.0) + sin(p.y / 81.0 + 1.3) + r.randf_range(-0.8, 0.8)
				(dark if stand > -0.1 else light).append(pose)
	world.scatter(far_mesh("far_spruce"), dark, "Woods far", 640.0)
	world.scatter(far_mesh("far_beech"), light, "Woods far", 640.0)
	world.curtain.grow("far_spruce", dark)
	world.curtain.grow("far_beech", light)

# --- streams ------------------------------------------------------------------------------------------

func _stream(river: Dictionary, from: int, to: int) -> void:
	var course: PackedVector3Array = river.course
	var grass: Kit.Batch = world.batch("land")
	var stones: Kit.Batch = world.batch("plain")
	var water: Kit.Batch = world.batch("stream")
	var rocks: Array[Transform3D] = []
	var before := {}
	for i in range(from, to + 1):
		var o := course[i]
		var ahead := course[mini(i + 1, course.size() - 1)] - course[maxi(i - 1, 0)]
		ahead.y = 0.0
		ahead = ahead.normalized()
		var across := Vector3(-ahead.z, 0, ahead.x)
		var wide: float = river.wide[i]
		var now := {"left": [], "right": [], "y": o.y, "o": o, "x": across, "wide": wide, "white": river.white[i], "run": river.runs[i], "fizz": _fizz(o), "dark": smoothstep(30.0, 14.0, river.runs[i]) if river.open[i] == 3 else 0.0}
		for side in ["left", "right"]:
			var sign := -1.0 if side == "left" else 1.0
			var row := []
			for item in [[wide - 0.5, -0.30], [wide + 0.9, 0.24], [maxf(wide + 3.0, 7.2), 0.62], [10.8, 0.85], [REACH, 0.0]]:
				var p: Vector3 = o + across * sign * item[0]
				var ground := route.land(world.p2(p))
				p.y = ground - 0.35 if item[0] == REACH else (maxf(o.y + item[1], ground + 0.09) if item[0] > wide + 1.0 else o.y + item[1])
				row.append(p)
			now[side] = row
		if not before.is_empty():
			for side in ["left", "right"]:
				var a: Array = before[side]
				var b: Array = now[side]
				if river.open[i] & (1 if side == "left" else 2) or river.open[i - 1] & (1 if side == "left" else 2): continue # Here another stream comes in.
				for k in 4:
					if k < 1:
						var tone := Color("b3aa96").lerp(Color("8c8474"), rng.randf())
						stones.quad(a[k], a[k + 1], b[k + 1], b[k], Vector3.UP, tone)
					else:
						var corner := func(p: Vector3, near: bool) -> Array: return [p, world._uv(p), Color(0.55 if near else 1.0, 1, 1)]
						var quad := [corner.call(a[k], k == 1), corner.call(a[k + 1], false), corner.call(b[k + 1], false), corner.call(b[k], k == 1)]
						if side == "left": quad.reverse()
						world._patch(grass, quad[0], quad[1], quad[2], quad[3])
		# Boulders in the bed, most of them where the water falls.
		if river.open[i] != 3 and rng.randf() < 0.30 + 0.6 * river.white[i]:
			var aside := rng.randf_range(-1.0, 1.0)
			aside = signf(aside) * lerpf(absf(aside), 1.0, 0.45) * (wide + 0.5)
			rocks.append(_boulder(o + across * aside - Vector3.UP * 0.12, rng.randf_range(0.35, 0.95)))
			now.white = maxf(now.white, 0.34)
		if river.open[i] == 3: pass # Inside the hill.
		elif river.white[i] > 0.9 and rng.randf() < 0.7: # The sill it falls over is of rock.
			for side in [-1.0, 1.0]: rocks.append(_boulder(o + across * side * (wide + rng.randf_range(0.2, 1.2)) + Vector3.UP * 0.05, rng.randf_range(0.6, 1.1)))
		elif rng.randf() < 0.07: rocks.append(_boulder(o + across * (wide + rng.randf_range(1.0, 4.0)) * (1.0 if rng.randf() < 0.5 else -1.0) + Vector3.UP * 0.35, rng.randf_range(0.3, 0.8)))
		if not before.is_empty(): _water(water, before, now)
		before = now
	world.commit("Stream", 420.0)
	world.scatter(boulder_mesh(1), rocks, "Rocks in the water", 260.0)

## Behind the lemonade factory the trout have more fun than elsewhere.
func _fizz(p: Vector3) -> float:
	var pipe: Vector3 = world.works.pipe
	if pipe == Vector3.ZERO or p.distance_squared_to(pipe) > 90.0 * 90.0: return 0.0
	var down := (p - pipe).dot(route.direction(Ardennes.FLAT, world.works.from + 352.0))
	return smoothstep(-6.0, 3.0, down) * smoothstep(80.0, 20.0, down)

func _water(out: Kit.Batch, a: Dictionary, b: Dictionary) -> void:
	const PARTS := 4
	var normal := Vector3.UP
	for k in PARTS:
		var u0 := -1.0 + 2.0 * k / PARTS
		var u1 := -1.0 + 2.0 * (k + 1) / PARTS
		var p := [a.o + a.x * a.wide * u0, a.o + a.x * a.wide * u1, b.o + b.x * b.wide * u1, b.o + b.x * b.wide * u0]
		var uv := [Vector2(u0, a.run), Vector2(u1, a.run), Vector2(u1, b.run), Vector2(u0, b.run)]
		var white := [a.white, a.white, b.white, b.white]
		for i in [0, 1, 2, 0, 2, 3]:
			out.vertices.append(p[i])
			out.normals.append(normal)
			out.uvs.append(uv[i])
			out.colors.append(Color(white[i], a.fizz if i < 2 else b.fizz, a.dark if i < 2 else b.dark))

## Point of a stream and its direction, `at` metres from its start.
func on_stream(river: Dictionary, at: float) -> Transform3D:
	var i := clampi(river.runs.bsearch(at) - 1, 0, river.course.size() - 2)
	var t := clampf((at - river.runs[i]) / maxf(river.runs[i + 1] - river.runs[i], 0.01), 0.0, 1.0)
	var p: Vector3 = river.course[i].lerp(river.course[i + 1], t)
	var d: Vector3 = (river.course[mini(i + 3, river.course.size() - 1)] - river.course[maxi(i - 2, 0)]).normalized()
	return Transform3D(Basis(Vector3.UP.cross(d).normalized(), d.cross(Vector3.UP.cross(d).normalized()), d), p)

## How well you hear the water from the road: 0 to 1.
## What you hear of the water, 0..1 each: how it babbles, and how it rushes. By the distance to the stream, and
## by how white it is there; the waterfall along the river road you hear from around the bend.
func water(here: Dictionary) -> Vector2:
	var key := Vector2i(here.road, int(here.s / 10.0))
	if not _loud.has(key):
		var me := route.at(here.road, key.y * 10.0 + 5.0)
		var calm := 0.0
		var wild := 0.0
		for river in rivers:
			for i in range(0, river.course.size(), 4):
				if river.open[i] == 3: continue
				var away: float = Vector2(river.course[i].x - me.x, river.course[i].z - me.z).length() - river.wide[i]
				if away > 75.0: continue
				var near := pow(clampf(1.0 - away / 75.0, 0.0, 1.0), 1.6)
				calm = maxf(calm, near)
				wild = maxf(wild, 0.4 * near * smoothstep(0.25, 1.0, river.white[i]))
		if here.road == Ardennes.FLAT:
			var falls: Array = route.data.marks.fall_at
			wild = maxf(wild, 1.5 * pow(clampf(1.0 - Vector2(falls[0] - me.x, falls[2] - me.z).length() / 150.0, 0.0, 1.0), 1.3))
		_loud[key] = Vector2(maxf(calm, murmur(here)), minf(wild, 1.0))
	return _loud[key]

func murmur(here: Dictionary) -> float:
	if route.roads[here.road].section(here.s).key == "bridge": return 1.0
	return 0.55 if route.lie(here.road, here.s, 1.0) == Ardennes.VALE or route.lie(here.road, here.s, -1.0) == Ardennes.VALE else 0.0

# --- kayaks -------------------------------------------------------------------------------------------------

## One boat, one paddler, one paddle.
func _kayak(crew: Array) -> Node3D:
	var node := Node3D.new()
	node.name = "Kayak"
	var out := Kit.Batch.new()
	var hull := Color(crew[0])
	var ring := func(z: float) -> Array:
		var t := absf(z) / 1.9
		var w := 0.31 * sqrt(maxf(0.0, 1.0 - t * t))
		var lift := 0.16 * t * t
		return [Vector3(-w, 0.20 + lift, z), Vector3(0, 0.27 + lift, z), Vector3(w, 0.20 + lift, z), Vector3(w * 0.6, -0.06 + lift, z), Vector3(-w * 0.6, -0.06 + lift, z)]
	for i in 12:
		var a: Array = ring.call(-1.9 + i * 3.8 / 12.0)
		var b: Array = ring.call(-1.9 + (i + 1) * 3.8 / 12.0)
		for k in 5:
			var n: int = (k + 1) % 5
			out.quad(a[k], a[n], b[n], b[k], (a[k] + a[n]) * Vector3(1, 1, 0) - Vector3.UP * 0.24, hull if k < 2 else hull.darkened(0.25))
	for k in 10: # The cockpit.
		var a := TAU * k / 10.0
		var b := TAU * (k + 1) / 10.0
		out.triangle(Vector3(0, 0.29, -0.1), Vector3(cos(a) * 0.21, 0.29, -0.1 + sin(a) * 0.38), Vector3(cos(b) * 0.21, 0.29, -0.1 + sin(b) * 0.38), Vector3.UP, Color("17181b"))
	# The paddler: life jacket, arms, head, helmet.
	var vest := Color(crew[1])
	var skin := Color("d9a483")
	out.block(Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 0.27, -0.12)), Vector3(0.40, 0.50, 0.26), vest)
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 0.46, -0.10)), Vector3(0.42, 0.06, 0.28), Color("17181b"))
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 0.78, -0.08)), Vector3(0.12, 0.08, 0.12), skin)
	for part in [[0.84, 0.95, 0.105, skin], [0.95, 1.06, 0.115, skin], [1.02, 1.12, 0.145, hull], [1.12, 1.19, 0.105, hull]]:
		for k in 8:
			var a := TAU * k / 8.0
			var b := TAU * (k + 1) / 8.0
			var c := Vector3(0, 0, -0.06)
			var r: float = part[2]
			out.quad(c + Vector3(cos(a) * r, part[0], sin(a) * r), c + Vector3(cos(b) * r, part[0], sin(b) * r), c + Vector3(cos(b) * r, part[1], sin(b) * r), c + Vector3(cos(a) * r, part[1], sin(a) * r), Vector3(cos(a), 0.1, sin(a)), part[3])
			if part[0] > 1.1: out.triangle(c + Vector3(cos(a) * r, part[1], sin(a) * r), c + Vector3(cos(b) * r, part[1], sin(b) * r), c + Vector3(0, part[1] + 0.03, 0), Vector3.UP, part[3])
	for x in [-0.035, 0.035]: out.block(Transform3D(Basis.IDENTITY, Vector3(x, 0.93, 0.045)), Vector3(0.022, 0.026, 0.012), Color("1c1a18"))
	var hull_mesh := MeshInstance3D.new()
	hull_mesh.mesh = out.mesh(null, world.paint("indoor"))
	node.add_child(hull_mesh)
	var swing := Node3D.new()
	swing.position = Vector3(0, 0.62, 0.26)
	var tool := Kit.Batch.new()
	tool.bar(Vector3(-0.98, 0, 0), Vector3(0.98, 0, 0), 0.035, Color("22252a"))
	for x in [-1.0, 1.0]:
		tool.block(Transform3D(Basis.IDENTITY, Vector3(x * 1.05, -0.09, 0)), Vector3(0.36, 0.18, 0.03), Color("f2c52e"))
		tool.bar(Vector3(x * 0.30, 0, 0), Vector3(x * 0.20, 0.10, -0.34), 0.085, vest.darkened(0.1)) # The arms hold it.
	var tool_mesh := MeshInstance3D.new()
	tool_mesh.mesh = tool.mesh(null, world.paint("indoor"))
	swing.add_child(tool_mesh)
	node.add_child(swing)
	for part in [hull_mesh, tool_mesh]: part.visibility_range_end = 260.0
	node.hide()
	add_child(node)
	paddles.append(swing)
	return node

func reset() -> void:
	cavers_out = 0
	for i in kayaks.size():
		afloat[i] = {}
		kayaks[i].hide()
	next_launch = 0.0
	clear = 0.0

## Now and then somebody comes down the stream beside you: never a parade.
func animate(dt: float, ride: Node) -> void:
	clock += dt
	var here: Dictionary = route.locate(ride.progress, ride.way)
	if clock > next_launch:
		next_launch = clock + 3.0
		_launch(here)
	_explore(here, ride.speed)
	var in_view := false
	for i in kayaks.size():
		if afloat[i].is_empty(): continue
		var boat: Dictionary = afloat[i]
		boat.at += boat.speed * dt
		if is_same(boat.river, rivers[-1]) and boat.at > boat.river.runs[-1] - 3.0: _into_the_light(boat)
		var pose := on_stream(boat.river, boat.at)
		var falls: float = pose.basis.z.y
		boat.speed = move_toward(boat.speed, 2.3 - falls * 6.0, dt * 1.5)
		boat.pitch = lerpf(boat.pitch, falls, 1.0 - exp(-dt * 5.0))
		boat.y = lerpf(boat.y, pose.origin.y, 1.0 - exp(-dt * 7.0))
		var d := Vector3(pose.basis.z.x, boat.pitch, pose.basis.z.z).normalized()
		boat.heading = d if boat.heading == Vector3.ZERO else boat.heading.slerp(d, 1.0 - exp(-dt * 2.5)).normalized()
		var x: Vector3 = Vector3.UP.cross(boat.heading).normalized()
		var stroke: float = clock * 4.2 + i * 1.7
		kayaks[i].transform = Transform3D(Basis(x, boat.heading.cross(x), boat.heading) * Basis(Vector3.BACK, 0.07 * sin(stroke)), Vector3(pose.origin.x, boat.y + 0.02 + 0.03 * sin(clock * 2.1 + i), pose.origin.z))
		paddles[i].rotation = Vector3(0.0, 0.42 * cos(stroke), 0.52 * sin(stroke))
		var gone: float = kayaks[i].position.distance_to(route.at(here.road, here.s))
		in_view = in_view or _in_view(kayaks[i], here, ride.game.camera)
		if gone > 330.0 or boat.at > boat.river.runs[-1] - 60.0 and not is_same(boat.river, rivers[-1]):
			afloat[i] = {}
			kayaks[i].hide()
	var before := clear
	clear = clear + dt if in_view else 0.0
	if floorf(clear + 0.5) > floorf(before + 0.5): world.life.events.append("kayak") # Once a second, for as long as you see him.

## Out of the houses, the water beside the road, and the boat on screen: between the panels, and near enough to be more than a dot.
func _in_view(boat: Node3D, here: Dictionary, camera: Camera3D) -> bool:
	if not _by_the_water(here.road, here.s, boat.position): return false
	var at := camera.global_transform.affine_inverse() * boat.global_position
	if at.z > -20.0 or at.length() > 110.0: return false
	var frame := camera.get_viewport().get_visible_rect().size
	return absf(at.x) < -at.z * tan(deg_to_rad(camera.fov) * 0.5) * frame.aspect() * 0.45

func _by_the_water(road: int, s: float, water: Vector3) -> bool:
	if route.roads[road].section(s).key in ["tunnel", "plaza", "town"]: return false
	var side := signf((water - route.at(road, s)).dot(route.at(road, s, 1.0) - route.at(road, s)))
	return route.lie(road, s, side) == Ardennes.VALE

## A guided tour under the ground: three of them paddle out of the cave, one after the other, and go down the river.
func _explore(here: Dictionary, speed: float) -> void:
	if here.road != Ardennes.FLAT or world.snow > 0.3: return
	var ahead: float = (world.river.cave_s - here.s) / maxf(speed, 4.0)
	if here.s > world.river.cave_s + 400.0 or ahead > 60.0: cavers_out = 0
	if cavers_out >= CAVERS or ahead < 2.0 or ahead > OUT_OF_CAVE[cavers_out]: return
	var i := KAYAKS + cavers_out
	cavers_out += 1
	var start := 16.0
	afloat[i] = {"river": rivers[-1], "at": start, "speed": 2.4, "pitch": 0.0, "y": on_stream(rivers[-1], start).origin.y, "heading": Vector3.ZERO}
	kayaks[i].show()
	if cavers_out == 1: world.life.events.append("cave")

## Where the underground stream ends: on along the river itself.
func _into_the_light(boat: Dictionary) -> void:
	var p := on_stream(boat.river, boat.at).origin
	for river in rivers:
		if river.road != Ardennes.FLAT or is_same(river, rivers[-1]): continue
		var best := INF
		for k in river.course.size():
			var away: float = river.course[k].distance_squared_to(p)
			if away < best:
				best = away
				boat.at = river.runs[k]
		boat.river = river

func _launch(here: Dictionary) -> void:
	if world.snow > 0.3: return # Even they stay at home.
	for river in rivers:
		if river.road != here.road: continue
		if afloat.any(func(boat): return not boat.is_empty() and boat.river == river): return
		# Somewhere ahead of the riders, within sight of the road.
		var there: float = here.s + rng.randf_range(120.0, 210.0)
		if there > route.roads[here.road].length: continue
		var spot: Vector3 = route.at(here.road, there)
		var best := INF
		var found := 0
		for i in range(0, river.course.size(), 4):
			var away: float = river.course[i].distance_squared_to(spot)
			if away < best:
				best = away
				found = i
		if best > 80.0 * 80.0 or river.runs[found] < 40.0 or river.runs[found] > river.runs[-1] - 160.0: continue
		if not _by_the_water(here.road, there, river.course[found]): continue
		for i in KAYAKS:
			if not afloat[i].is_empty(): continue
			afloat[i] = {"river": river, "at": river.runs[found], "speed": 2.2, "pitch": 0.0, "y": river.course[found].y, "heading": Vector3.ZERO}
			kayaks[i].show()
			next_launch = clock + rng.randf_range(22.0, 48.0)
			return
