extends Node3D
## The road along the Amblève: a banner for everybody who ever won Liège-Bastogne-Liège, the waterfall that
## comes down in the river, the cave with its underground stream and the kayaks that come out of it, and the
## curtain: what hides behind the woods or the next bend is not drawn.
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const Kit := preload("res://venues/roubaix/tour/tour_kit.gd")
const WINNERS := 88 ## On doyenne_winners.png, see make_winners.py: in the order of their last victory.
const GREAT := [0, 18, 34, 46, 56, 76, 86, 87] ## Three times or more: across the whole road.
const CLOTH := Vector2(5.0, 0.625)
const FACE := -5.5 ## The rock of the cave begins this far behind the middle of the river; see build_river.py.

var world: Node3D
var route: Ardennes
var rng := RandomNumberGenerator.new()
var fall: Transform3D ## Foot of the waterfall, at the edge of the river, +z towards the road.
var cave: Transform3D ## Middle of the river in front of the cave, +z towards the road.
var falls_s := 0.0
var cave_s := 0.0
var banners: Array[Dictionary] = [] ## {s, side, index}; side 0 = across the road.

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.ardennes
	name = "ArdennesRiver"
	rng.seed = 1892
	var marks: Dictionary = route.data.marks
	falls_s = marks.falls
	cave_s = marks.cave
	fall = _mark(marks.fall_at).translated_local(Vector3(0, 0, -6.6))
	cave = _mark(marks.cave_at)
	_hang()

func _mark(item: Array) -> Transform3D: return Transform3D(Basis(Vector3.UP, item[3]), Vector3(item[0], item[1], item[2]))

## What stands where, for ardennes_world._extras().
func places() -> Array: return [[falls_s - 60.0, _waterfall], [cave_s - 60.0, _cave]]

## Before anything is planted or built: these views stay open.
func clear_views() -> void:
	world.sight(fall.origin + Vector3.UP * 7.0, 80.0)
	world.sight(cave * Vector3(0, 2.5, -8.0), 70.0)
	for place in [fall, cave]:
		for x in range(-20, 21, 4):
			for z in [6, 13, 20]: world.keep_free(world.p2(place * Vector3(x, 0, z)))
	for s in [falls_s, cave_s]: # And no tree between you and the rock.
		for k in 9:
			for away in [9.0, 15.0, 22.0]: world.keep_free(world.p2(route.at(Ardennes.FLAT, s - 76.0 + k * 9.0, -away)))

# --- the winners ----------------------------------------------------------------------------------

## Spread over the whole road, except where there is something else to look at. In a bend they hang on the
## outside: you ride straight towards them.
func _hang() -> void:
	var marks: Dictionary = route.data.marks
	var works := route.span(Ardennes.FLAT, "works")
	var free: Array[Vector2] = []
	var from := 74.0
	for gap in [[falls_s - 74.0, falls_s + 26.0], [cave_s - 74.0, cave_s + 26.0], [marks.bridge - 44.0, marks.bridge + 44.0], [marks.ponies - 36.0, marks.ponies + 36.0], [works.from - 12.0, works.to + 14.0],
			[marks.jump - 52.0, marks.jump + 46.0], [marks.safari - 26.0, marks.safari_end + 26.0], [route.gate_s - 74.0, INF]]:
		if gap[0] > from + 20.0: free.append(Vector2(from, gap[0]))
		from = gap[1]
	var total := 0.0
	for part in free: total += part.y - part.x
	var side := 1.0
	for index in WINNERS:
		var at := (index + 0.5) * total / WINNERS
		for part in free:
			if at > part.y - part.x:
				at -= part.y - part.x
				continue
			var s := part.x + at
			var bend := route.curvature(Ardennes.FLAT, s - 6.0)
			side = -signf(bend) if absf(bend) > 0.011 else -side
			if route.lie(Ardennes.FLAT, s, side) == Ardennes.ROCK: side = -side
			banners.append({"s": s, "side": 0.0 if index in GREAT else side, "index": index})
			break

static func winner_uv(index: int) -> Rect2: return Rect2((index % 4) * 0.25 + 0.0004, (index / 4) / 22.0 + 0.0004, 0.2492, 1.0 / 22.0 - 0.0008)

## Everybody who hangs between these two stations; they go into the meshes of that stretch.
func winners(a: float, b: float) -> void:
	for item in banners:
		if item.s < a or item.s >= b: continue
		if item.side == 0.0: world.overhead(Ardennes.FLAT, item.s, "doyenne_winners", winner_uv(item.index), 7.0, 4.3)
		else: world.banner(Ardennes.FLAT, item.s, item.side * (route.half_width(Ardennes.FLAT, item.s) + 2.2), "doyenne_winners", winner_uv(item.index), CLOTH, 2.5, 52.0)

# --- the waterfall ------------------------------------------------------------------------------------

## Fifteen metres down in three leaps, and right into the river.
func _waterfall() -> void:
	world.landmark_here("falls.glb", fall, 420.0)
	var water: Kit.Batch = world.batch("falling")
	# [height, depth, half width]: where it jumps and where it lands.
	for run in [[[14.9, -6.5, 2.0], [14.4, -5.0, 2.3], [13.0, -4.1, 2.5], [10.2, -3.6, 2.8]], [[10.3, -3.4, 2.9], [9.9, -2.4, 3.3], [8.0, -1.7, 3.5], [5.2, -1.3, 3.8]], [[5.3, -1.1, 3.9], [4.9, -0.1, 4.3], [3.0, 0.7, 4.5], [-0.2, 1.2, 4.9]]]:
		for k in 3:
			var u: Array = run[k]
			var w: Array = run[k + 1]
			water.quad(fall * Vector3(-w[2], w[0], w[1]), fall * Vector3(w[2], w[0], w[1]), fall * Vector3(u[2], u[0], u[1]), fall * Vector3(-u[2], u[0], u[1]), fall.basis.z, Color.WHITE, Rect2(0.0, 1.0 - u[0] / 15.0, 1.0, (u[0] - w[0]) / 15.0))
	# A thin one beside it, that missed the notch.
	water.quad(fall * Vector3(7.2, -0.2, 1.0), fall * Vector3(8.7, -0.2, 1.0), fall * Vector3(8.2, 13.6, -3.6), fall * Vector3(7.6, 13.6, -3.6), fall.basis.z, Color.WHITE, Rect2(0.3, 0.0, 0.4, 1.0))
	world.commit("Waterfall", 420.0)
	var ledges: Array[Transform3D] = []
	for item in [[-3.1, 10.0, -3.5, 0.9], [0.4, 9.9, -3.6, 1.1], [3.2, 10.0, -3.4, 0.8], [-4.2, 5.0, -1.3, 1.0], [-1.0, 4.9, -1.5, 1.2], [2.0, 5.0, -1.3, 1.1], [4.5, 5.0, -1.2, 0.8], [-5.6, 0.0, 1.6, 1.3], [5.8, 0.0, 1.8, 1.5], [-7.4, -0.1, 3.0, 1.0], [8.8, -0.1, 2.6, 0.9]]:
		ledges.append(world.nature._boulder(fall * Vector3(item[0], item[1], item[2]), item[3]))
	world.scatter(world.nature.boulder_mesh(1), ledges, "Ledges", 300.0)
	world.life.spray(fall)
	_flanks(fall, 21.0)
	world._board(Ardennes.FLAT, falls_s - 52.0, 5.2, Vector2(2.8, 1.2), Color("5b3a26"), [["CASCADE", 0.72, 104, world.SAIRA], ["vue de face : 0,8 s", 0.28, 52, world.SAIRA, world.YELLOW]])

# --- the cave --------------------------------------------------------------------------------------------

func _cave() -> void:
	var rock: Node3D = world.landmark_here("cave.glb", cave, 420.0)
	var inside := rock.get_node("Glow") as MeshInstance3D
	inside.material_override = world.paint("lamps") # It has its own light: lamps, not the sun.
	_roof()
	_flanks(cave, 28.0)
	world._board(Ardennes.FLAT, cave_s - 50.0, 5.2, Vector2(2.9, 1.3), Color("5b3a26"), [["LA GROTTE", 0.80, 100, world.SAIRA], ["sortie des kayaks", 0.34, 62, world.SAIRA, world.YELLOW]])
	world.commit("Cave", 420.0)

## Left and right of such a rock the woods go on, down to the water.
func _flanks(place: Transform3D, from: float) -> void:
	var woods: Array[Vector3] = []
	var bushes: Array[Vector3] = []
	for side in [-1.0, 1.0]:
		for i in 46:
			var p := place * Vector3(side * (from + rng.randf_range(0.0, 30.0)), 0, -rng.randf_range(0.0, 46.0))
			if route.data.forest[_cell(p)] != 0 or not world.nature.dry(p, 7.0): continue
			p.y = route.land(world.p2(p)) - 0.3
			(woods if i % 3 else bushes).append(p)
	world.trees("spruce", woods.slice(0, woods.size() / 2) as Array[Vector3], 330.0)
	world.trees("forest", woods.slice(woods.size() / 2) as Array[Vector3], 330.0)
	world.trees("bush", bushes, 200.0)

func _cell(p: Vector3) -> int:
	var at: Vector2 = (world.p2(p) - route.data.origin) / route.data.grid
	return roundi(at.y) * route.data.columns + roundi(at.x)

## The hill over the passage. The land itself has a hole there, or you would see it from inside.
func _roof() -> void:
	var out: Kit.Batch = world.batch("land")
	const STEP := 5.5
	var river := cave.origin.y
	var rows := []
	for i in 11:
		var back := 10.6 + i * STEP
		var row := []
		for k in 11:
			var x := (k - 5) * STEP
			var p := cave * Vector3(x, 0, -back)
			var left: float = route.land(world.p2(cave * Vector3(-30.0, 0, -back)))
			var right: float = route.land(world.p2(cave * Vector3(30.0, 0, -back)))
			p.y = maxf(lerpf(left, right, k / 10.0), river + 17.2 - 0.010 * x * x + 0.35 * i) + 0.5 * sin(x * 0.4 + i) # As high as the hills beside it.
			if i == 10 or absi(k - 5) == 5: p.y = minf(p.y, maxf(route.land(world.p2(p)) - 0.3, river + 6.0 + i * 1.2))
			row.append([p, world._uv(p), Color.WHITE])
		rows.append(row)
	for i in 10:
		for k in 10: world._patch(out, rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k])
	var woods: Array[Vector3] = []
	for i in range(1, 9):
		for k in range(1, 10):
			if rng.randf() > 0.62: continue
			var p: Vector3 = (rows[i][k][0] as Vector3).lerp(rows[i + 1][k][0], rng.randf() * 0.8)
			woods.append(p - Vector3.UP * 0.5)
	world.trees("spruce", woods.slice(0, woods.size() / 2) as Array[Vector3], 330.0)
	world.trees("forest", woods.slice(woods.size() / 2) as Array[Vector3], 330.0)
