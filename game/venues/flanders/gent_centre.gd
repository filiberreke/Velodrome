extends RefCounted
## The road through the old city of Ghent, past the track: past Saint Nicholas, the
## Belfry and Saint Bavo's, along the Leie with the houses of the Graslei and the castle of the counts,
## and over the Vrijdagmarkt to the road out of town. Built with the tools of flanders_world.gd.
const Flanders := preload("res://venues/flanders/flanders_route.gd")
const Path := preload("res://venues/roubaix/tour/tour_path.gd")
const Kit := preload("res://venues/roubaix/tour/tour_kit.gd")
const SAIRA := "res://assets/fonts/Saira-BlackItalic.ttf"
const HERE := Flanders.CENTRUM
const WATER := 17.02
const SQUARE := Vector2(54.0, 236.0) ## Stations with the open square on the right.
const TOWN := Color("b0a48a") ## Stone of the towers.
const CASTLE := Color("a39c8c")
const DOOR_M := 24.0 ## From the middle of the road to the door of Saint Bavo's.
var world: Node3D
var hills: Flanders
var _out := PackedVector2Array() ## The road to the track, for the edge of the square.
var panels: Array[Label3D] = [] ## How many there are left: for both directions.

func _init(owner_world: Node3D) -> void:
	world = owner_world
	hills = world.hills
	var line := hills.roads[Flanders.OUT].points
	for i in range(int((hills.city_s - 20.0) / Path.STEP), int((hills.city_s + 400.0) / Path.STEP), 8): _out.append(line[i])

## What you need first comes first.
func tasks() -> Array[Callable]:
	var list: Array[Callable] = [towers, signs]
	var length := hills.roads[HERE].length
	var s := 0.0
	while s < length - 0.01:
		var e := minf(s + 60.0, length)
		if length - e < 20.0: e = length
		list.append(stretch.bind(s, e))
		s = e
	list.append_array([round_line, cathedral_square, water, graslei, castle, great_gun, wetteren])
	return list

func at(s: float, lateral: float, up := 0.0) -> Vector3: return world.route.at(HERE, s, lateral) + Vector3.UP * (up - Path.ROAD_Y)

## Stands beside the road with its front (+z) towards it.
func beside(s: float, lateral: float, road := HERE) -> Transform3D:
	var z: Vector3 = world.route.right(road, s) * -signf(lateral)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), world.route.at(road, s, lateral) - Vector3.UP * Path.ROAD_Y)

## Stands on the road and faces the riders; +x is their right.
func across(s: float, lateral := 0.0) -> Transform3D: return world.frame(HERE, s, lateral, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)

# --- ground -------------------------------------------------------------------------------

func stretch(a: float, b: float) -> void:
	world.ribbon(HERE, a, b, -0.012, -1.0, 0.0, 0.0)
	for side in [-1.0, 1.0]: _floor(a, b, side)
	var busy := a < SQUARE.y
	for side in [-1.0, 1.0]:
		if side < 0.0 and a >= hills.quay.x - 40.0 and a < hills.quay.y: pass
		else: world.people(HERE, a, b, side, 0.55, 2 if busy else 1, 0.9 if busy else 0.6, false, 0.1)
		if side > 0.0 and a > SQUARE.x - 20.0 and a < SQUARE.y - 20.0: continue
		world._kerb(HERE, maxf(a, 4.0), b, side, 2.4)
	# Houses, except where there is something to see.
	for span in [[30.0, 52.0, 1.0], [18.0, hills.quay.x - 10.0, -1.0], [SQUARE.y + 4.0, 1150.0, 1.0], [hills.quay.y + 14.0, 590.0, -1.0], [636.0, 1160.0, -1.0]]:
		var from := maxf(a, span[0])
		var to := minf(b, span[1])
		if to - from > 5.0: world._gables(HERE, from, to, span[2], 7.6)
	for s in [a + 14.0, a + 44.0]:
		if s > b: continue
		var side := 1.0 if int(s / 30.0) % 2 else -1.0
		var lit: Transform3D = world.frame(HERE, s, side * 5.7).rotated_local(Vector3.UP, -PI * 0.5 * side)
		if world.is_free(world.p2(lit.origin), 5.4): world.lamp(lit)
	if a > 530.0:
		if int(a / 60.0) % 2 == 0: world._bunting(HERE, lerpf(a, b, 0.4))
		else: world._flag_beside(HERE, lerpf(a, b, 0.6))
	world.commit("Centrum %d" % int(a))

## Cobbles from the edge of the road until the houses, the water or the next road.
func _floor(a: float, b: float, side: float) -> void:
	var out: Kit.Batch = world.batch("road")
	var land: Kit.Batch = world.batch("plain")
	var count := ceili((b - a) / 3.0)
	var before := []
	for i in count + 1:
		var s := lerpf(a, b, float(i) / count)
		var half: float = world.route.half_width(HERE, s) - 0.06
		var road_y := hills.roads[HERE].y(s)
		var quay := side < 0.0 and s > hills.quay.x - 0.1 and s < hills.quay.y + 0.1
		var open := side > 0.0 and s > SQUARE.x - 0.1 and s < SQUARE.y + 0.1
		var far := 6.4 if quay else 24.5 if side < 0.0 and s > 587.0 and s < 639.0 else 18.0
		if open:
			while far < 82.0 and _clear_of_out(world.p2(at(s, far + 1.0))): far += 1.0
		var row := []
		if hills.in_wedge(HERE, s, side): # Somebody else's ground, see _wedge().
			before = []
			continue
		for k in 11:
			var away := lerpf(half, far, pow(k / 10.0, 1.3 if open else 1.0))
			var p := at(s, side * away, -0.035)
			if open: p.y = maxf(lerpf(road_y - 0.035, 18.24, smoothstep(DOOR_M + 3.0, 72.0, away)), hills.land(world.p2(p)) + 0.10 if away > 9.0 else -INF)
			row.append([p, Vector2(s, away), Color(1.0, 1.0, 0.0, 0.0)])
		# Down into the land, or the quay wall.
		var end: Vector3 = row[-1][0]
		var foot := Vector3(end.x, WATER - 1.5, end.z) if quay else at(s, side * (far + (0.5 if open else 4.0)))
		if not quay: foot.y = minf(hills.land(world.p2(foot)), end.y) - 0.6
		row.append(foot)
		if not before.is_empty():
			for k in 10: world._patch(out, before[k], before[k + 1], row[k + 1], row[k])
			if quay: world.batch("gent_stone").quad(before[10][0], row[10][0], foot, before[11], world.route.right(HERE, s) * side, CASTLE, Rect2(s / 4.0, 0, 0.75, 0.7))
			else: land.quad(before[10][0], row[10][0], foot, before[11], world.route.right(HERE, s) * side + Vector3.UP, Color("6f6b62"))
		before = row

func _clear_of_out(p: Vector2) -> bool:
	for q in _out: if q.distance_squared_to(p) < 13.0 * 13.0: return false
	return true

# --- stone -----------------------------------------------------------------------------------

## A block of ashlar, every face with stones of the same size. `low` = how far it goes down.
func mass(place: Transform3D, size: Vector3, tint: Color, low := 0.0, key := "gent_stone", tile := 4.0) -> void:
	var out: Kit.Batch = world.batch(key)
	var up := Vector3.UP
	for face in 4:
		var turn := place * Transform3D(Basis(up, face * PI * 0.5), Vector3.ZERO)
		var wide := (size.x if face % 2 == 0 else size.z) * 0.5
		var deep := (size.z if face % 2 == 0 else size.x) * 0.5
		out.quad(turn * Vector3(-wide, -low, deep), turn * Vector3(wide, -low, deep), turn * Vector3(wide, size.y, deep), turn * Vector3(-wide, size.y, deep), turn.basis.z, tint, Rect2(0, 0, wide * 2.0 / tile, (size.y + low) / tile))
	var x := size.x * 0.5
	var z := size.z * 0.5
	out.quad(place * Vector3(-x, size.y, z), place * Vector3(x, size.y, z), place * Vector3(x, size.y, -z), place * Vector3(-x, size.y, -z), up, tint.darkened(0.1), Rect2(0, 0, size.x / tile, size.z / tile))

## A pointed window on the front of `place`: dark glass in a light frame, with bars of stone.
func lancet(place: Transform3D, x: float, low: float, high: float, half: float, bars := 1, glass := Color("2c3944")) -> void:
	var out: Kit.Batch = world.batch("plain")
	var z := place.basis.z
	for layer in [[half + 0.28, 0.28, 0.05, TOWN.lightened(0.28)], [half, 0.0, 0.09, glass]]:
		var w: float = layer[0]
		var top: float = high + layer[1]
		var spring := top - w * 1.5
		var corner := func(u: float, y: float) -> Vector3: return place * Vector3(x + u, y, layer[2])
		out.quad(corner.call(-w, low - layer[1]), corner.call(w, low - layer[1]), corner.call(w, spring), corner.call(-w, spring), z, layer[3])
		for side in [-1.0, 1.0]:
			var last: Vector3 = corner.call(side * w, spring)
			for i in range(1, 5): # Half a pointed arch.
				var t := i / 4.0
				var next: Vector3 = corner.call(side * w * (1.0 - t * t), lerpf(spring, top, sin(t * PI * 0.5)))
				out.triangle(corner.call(0.0, spring), last, next, z, layer[3])
				last = next
	for i in bars:
		var u := x + (float(i + 1) / (bars + 1) * 2.0 - 1.0) * half
		out.block(place * Transform3D(Basis.IDENTITY, Vector3(u, low, 0.10)), Vector3(0.16, high - low - half * 0.9, 0.10), TOWN.lightened(0.2))

## Walls with slate on top; the ridge runs away from the front.
func nave(place: Transform3D, size: Vector3, ridge: float, tint: Color) -> void:
	mass(place, size, tint, 4.0)
	var out: Kit.Batch = world.batch("facades")
	var slate := Kit.cell(Kit.SLATE, Rect2(0.02, 0.02, 0.96, 0.7))
	var x := size.x * 0.5
	var z := size.z * 0.5
	var parts := ceili(size.z / 8.0)
	for i in parts:
		var z0 := lerpf(-z - 0.3, z + 0.3, float(i) / parts)
		var z1 := lerpf(-z - 0.3, z + 0.3, float(i + 1) / parts)
		for side in [-1.0, 1.0]: out.quad(place * Vector3(side * (x + 0.4), size.y - 0.2, z0), place * Vector3(side * (x + 0.4), size.y - 0.2, z1), place * Vector3(0, ridge, z1), place * Vector3(0, ridge, z0), place.basis.x * side + Vector3.UP, Color(0.86, 0.90, 0.96), slate)
	for end in [-1.0, 1.0]: world.batch("gent_stone").triangle(place * Vector3(-x, size.y, z * end), place * Vector3(x, size.y, z * end), place * Vector3(0, ridge - 0.1, z * end), place.basis.z * end, tint, [Vector2(0, ridge - size.y) / 4.0, Vector2(size.x, ridge - size.y) / 4.0, Vector2(x, 0) / 4.0])
	for side in [-1.0, 1.0]: # Windows and buttresses.
		var wall := place * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * x, 0, 0))
		var bays := maxi(1, int(size.z / 7.0))
		for i in bays:
			var u := (float(i) + 0.5) / bays * size.z - z
			lancet(wall, u, size.y * 0.24, size.y * 0.86, 1.25, 2)
			mass(wall * Transform3D(Basis.IDENTITY, Vector3(u + size.z / bays * 0.5, 0, 0.4)), Vector3(0.9, size.y * 0.9, 1.1), tint.lightened(0.06), 4.0)

## Saint Nicholas, the Belfry and Saint Bavo's: in one line, as they really do. They look at the old city;
## from the road to the track you see them from behind.
func towers() -> void:
	# Saint Nicholas: blue-grey stone from Tournai, a tower in the middle and round ones on the corners.
	var place := beside(74.0, 33.0)
	var tint := Color("99a0a2")
	nave(place * Transform3D(Basis.IDENTITY, Vector3(0, 0, 4.0)), Vector3(13.0, 17.0, 14.0), 25.0, tint)
	nave(place * Transform3D(Basis.IDENTITY, Vector3(0, 0, -22.0)), Vector3(13.0, 17.0, 26.0), 25.0, tint)
	mass(place * Transform3D(Basis.IDENTITY, Vector3(0, 0, -6.0)), Vector3(11.0, 38.0, 11.0), tint, 4.0)
	world._spire(place * Transform3D(Basis.IDENTITY, Vector3(0, 38.0, -6.0)), 8.6, 13.0, Color("565d66"))
	for x in [-1.0, 1.0]:
		for z in [-11.4, -0.6]:
			mass(place * Transform3D(Basis.IDENTITY, Vector3(x * 5.4, 0, z)), Vector3(2.5, 41.0, 2.5), tint.lightened(0.05), 4.0)
			world._spire(place * Transform3D(Basis.IDENTITY, Vector3(x * 5.4, 41.0, z)), 2.8, 6.0, Color("565d66"))
		_round(place * Vector3(x * 6.9, 0, 11.2), 1.3, 24.0, tint.lightened(0.05), Color("565d66"))
	var front := place * Transform3D(Basis.IDENTITY, Vector3(0, 0, 11.0))
	lancet(front, 0.0, 7.0, 17.5, 2.3, 4)
	_portal(front, 0.0, 1.3, 4.2, Color("4a3527"))
	for facing in 4:
		var turn := place * Transform3D(Basis(Vector3.UP, facing * PI * 0.5), Vector3(0, 0, -6.0)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 5.5))
		for x in [-2.2, 2.2]: lancet(turn, x, 27.0, 36.0, 0.95)
	world.commit("Tower nicholas", 1500.0)
	_belfry()
	_bavo()
	for item in [[74.0, 30.0, 30.0], [150.0, 42.0, 40.0], [hills.bavo_s, 32.0, 34.0]]: world.sight(at(item[0], item[1], item[2]), 85.0)

func _belfry() -> void:
	var out: Kit.Batch = world.batch("plain")
	var up := Vector3.UP
	var place := beside(152.0, 44.0)
	# The Cloth Hall leans against it.
	var hall := place * Transform3D(Basis(up, PI * 0.5), Vector3(13.5, 0, -1.0))
	nave(hall, Vector3(13.0, 12.0, 18.0), 20.0, TOWN.lightened(0.08))
	mass(place, Vector3(10.0, 54.0, 10.0), TOWN, 4.0)
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			mass(place * Transform3D(Basis.IDENTITY, Vector3(x * 4.7, 0, y * 4.7)), Vector3(1.9, 55.0, 1.9), TOWN.lightened(0.06), 4.0)
			world._spire(place * Transform3D(Basis.IDENTITY, Vector3(x * 4.7, 55.0, y * 4.7)), 2.2, 7.0, TOWN)
	for facing in 4:
		var turn := place * Transform3D(Basis(up, facing * PI * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 5.0))
		for band in 4:
			for x in [-2.0, 2.0]: lancet(turn, x, 9.0 + band * 11.0, 16.5 + band * 11.0, 0.85)
			out.block(turn * Transform3D(Basis.IDENTITY, Vector3(0, 18.0 + band * 11.0, 0)), Vector3(10.4, 0.45, 0.5), TOWN.lightened(0.16))
		# The clock.
		var face := turn * Transform3D(Basis.IDENTITY, Vector3(0, 46.6, 0.16))
		_disc(face, 2.3, world.gold_leaf())
		_disc(face * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.03)), 1.95, Color("1d2a44"))
		for hand in [[0.9, 1.2], [3.9, 1.7]]: out.bar(face * Vector3(0, 0, 0.08), face * Vector3(sin(hand[0]) * hand[1], cos(hand[0]) * hand[1], 0.08), 0.16, world.gold_leaf())
	world._spire(place * Transform3D(Basis.IDENTITY, Vector3(0, 54.0, 0)), 8.6, 12.0, Color("4d545d"))
	out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, 62.0, 0)), Vector3(3.4, 5.0, 3.4), TOWN.lightened(0.1))
	world._spire(place * Transform3D(Basis.IDENTITY, Vector3(0, 67.0, 0)), 4.0, 11.0, Color("4d545d"))
	# The gilded dragon keeps watch over the city, and today over the race.
	var perch := place * Vector3(0, 77.6, 0)
	var gold := Color("f0c23c")
	var d := place.basis.x
	out.bar(perch, perch + up * 1.0, 0.3, gold)
	out.bar(perch + up * 1.0 - d * 1.9, perch + up * 1.5 + d * 1.2, 0.75, gold)
	out.bar(perch + up * 1.5 + d * 1.2, perch + up * 2.6 + d * 2.1, 0.45, gold)
	out.bar(perch + up * 1.0 - d * 1.9, perch + up * 2.2 - d * 3.4, 0.28, gold)
	for facing in [place.basis.z, -place.basis.z]: out.triangle(perch + up * 1.5 + d * 0.9, perch + up * 1.4 - d * 1.1, perch + up * 3.6 - d * 1.0, facing, gold)
	world.commit("Tower belfry", 1500.0)

func _bavo() -> void:
	var out: Kit.Batch = world.batch("plain")
	var front := beside(hills.bavo_s, DOOR_M) # The west front, with the door.
	var place := front * Transform3D(Basis.IDENTITY, Vector3(0, 0, -6.6))
	nave(place * Transform3D(Basis.IDENTITY, Vector3(0, 0, -25.0)), Vector3(19.0, 23.0, 38.0), 33.0, TOWN.darkened(0.03))
	mass(place, Vector3(13.2, 52.0, 13.2), TOWN, 4.0)
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			mass(place * Transform3D(Basis.IDENTITY, Vector3(x * 6.3, 0, y * 6.3)), Vector3(2.6, 53.0, 2.6), TOWN.lightened(0.05), 4.0)
			world._spire(place * Transform3D(Basis.IDENTITY, Vector3(x * 6.3, 53.0, y * 6.3)), 2.6, 5.5, TOWN.lightened(0.1))
	for facing in 4:
		var turn := place * Transform3D(Basis(Vector3.UP, facing * PI * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 6.6))
		for band in 3:
			for x in [-2.5, 2.5]: lancet(turn, x, 20.5 + band * 10.5, 28.5 + band * 10.5, 1.25)
			out.block(turn * Transform3D(Basis.IDENTITY, Vector3(0, 19.0 + band * 10.5, 0)), Vector3(13.4, 0.5, 0.5), TOWN.lightened(0.16))
	lancet(front, 0.0, 8.4, 17.6, 2.7, 4, Color("34485c"))
	_portal(front, 0.0, 1.75, 5.6, Color("4b3022"), true)
	# What everybody comes for.
	for x in [-1.0, 1.0]:
		var cloth := front * Transform3D(Basis.IDENTITY, Vector3(x * 4.05, 4.2, 0.10))
		world._panel(cloth, Vector2(2.0, 7.4), Color("7d1f26"), [["HET", 6.3, 190, SAIRA, Color("f4d57a")], ["LAM", 5.1, 250, SAIRA], ["GODS", 3.9, 250, SAIRA], ["1432", 2.4, 190, SAIRA, Color("f4d57a")], ["VAN EYCK", 0.9, 120, SAIRA]])
	world.commit("Tower bavo", 1500.0)

func _disc(place: Transform3D, radius: float, color: Color) -> void:
	for i in 20: world.batch("plain").triangle(place.origin, place * Vector3(cos(TAU * i / 20.0) * radius, sin(TAU * i / 20.0) * radius, 0), place * Vector3(cos(TAU * (i + 1) / 20.0) * radius, sin(TAU * (i + 1) / 20.0) * radius, 0), place.basis.z, color)

## A door under three arches, one behind the other. `open` = in a hurry.
func _portal(front: Transform3D, x: float, half: float, high: float, wood: Color, open := false) -> void:
	var out: Kit.Batch = world.batch("plain")
	for i in 3:
		var grow := 0.95 - i * 0.32
		lancet(front * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.02 + i * 0.03)), x, 0.0, high + grow, half + grow, 0, TOWN.lightened(0.16 - i * 0.14))
	lancet(front * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.13)), x, 0.0, high, half, 0, Color("0d0b0a") if open else wood)
	var leaf_high := high - half * 1.1
	for side in [-1.0, 1.0]:
		var hinge := front * Transform3D(Basis(Vector3.UP, side * (1.32 if open else 0.0)), Vector3(x + side * half, 0, 0.25))
		out.block(hinge * Transform3D(Basis.IDENTITY, Vector3(-side * half * 0.5, 0.03, 0)), Vector3(half * 0.96, leaf_high, 0.12), wood)
		for y in [0.5, leaf_high * 0.5, leaf_high - 0.6]: out.block(hinge * Transform3D(Basis.IDENTITY, Vector3(-side * half * 0.5, y, 0)), Vector3(half * 0.9, 0.14, 0.17), Color("2a2522"))

func _round(foot: Vector3, radius: float, high: float, tint: Color, cap: Color, low := 4.0) -> void:
	var out: Kit.Batch = world.batch("gent_stone")
	for i in 10:
		var a := Vector3(cos(TAU * i / 10.0), 0, sin(TAU * i / 10.0)) * radius
		var b := Vector3(cos(TAU * (i + 1) / 10.0), 0, sin(TAU * (i + 1) / 10.0)) * radius
		out.quad(foot + a - Vector3.UP * low, foot + b - Vector3.UP * low, foot + b + Vector3.UP * high, foot + a + Vector3.UP * high, a + b, tint, Rect2(i * 0.3, 0, radius * 0.157, (high + low) / 4.0))
		if cap.a > 0.0: world.batch("plain").triangle(foot + a * 1.15 + Vector3.UP * high, foot + b * 1.15 + Vector3.UP * high, foot + Vector3.UP * (high + radius * 3.2), a + b + Vector3.UP * radius, cap.darkened(0.03 * (i % 3)))

## Between the thief and the crowd: how many panels are left, and a lane without people.
func cathedral_square() -> void:
	var s := hills.bavo_s
	for item in [[HERE, s + 9.5, 6.3], [Flanders.NORTH, hills.north_c - s + 9.5, -6.3]]: # Past the door, whichever way you come.
		world._board(item[0], item[1], item[2], Vector2(2.5, 1.55), Color("7d1f26"), [["HET LAM GODS", 1.12, 82, SAIRA, Color("f4d57a")]], 1.1)
		var label := Label3D.new()
		label.font = load(SAIRA)
		label.font_size = 96
		label.pixel_size = 0.005
		label.outline_size = 0
		label.double_sided = false
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.modulate = Color("f4d57a")
		label.transform = world.frame(item[0], item[1], item[2], -Path.ROAD_Y).rotated_local(Vector3.UP, PI) * Transform3D(Basis.IDENTITY, Vector3(0, 1.58, 0.06))
		label.visibility_range_end = 150.0
		world.add_child(label)
		panels.append(label)
	show_panels(12)
	# What is painted on the side walls, where a row of houses ends.
	for item in [[SQUARE.y + 4.0, 12.6, "frites"], [hills.quay.y + 14.0, -12.6, "coffee"], [636.0, -12.6, "sjampanje"]]:
		world.sponsor(at(item[0] - 0.12, item[1], 2.6), -world.route.direction(HERE, item[0]), 8.2, item[2])
	for item in [[52.0, 12.6, "tour"], [hills.quay.x - 10.0, -12.6, "euromax"], [590.0, -12.6, "frites"]]:
		world.sponsor(at(item[0] + 0.12, item[1], 2.6), world.route.direction(HERE, item[0]), 8.2, item[2])
	# Three rows of trees on the far side of the square.
	var green: Array[Vector3] = []
	for item in [[104.0, 40.0], [116.0, 52.0], [128.0, 60.0], [178.0, 46.0], [182.0, 62.0], [60.0, 62.0], [229.0, 34.0], [231.0, 48.0]]:
		var p := at(item[0], item[1])
		p.y = maxf(lerpf(hills.roads[HERE].y(item[0]), 18.24, smoothstep(DOOR_M + 3.0, 72.0, item[1])), hills.land(world.p2(p)))
		if world.is_free(world.p2(p), 9.0): green.append(p)
	world.trees("plane", green, 420.0, true)
	world.commit("Sint-Baafsplein")

func show_panels(count: int) -> void:
	for label in panels: if is_instance_valid(label): label.text = "%d PANELEN" % count

## Here a round over all the hills begins and ends.
func round_line() -> void:
	var line := across(hills.round_s)
	var out: Kit.Batch = world.batch("plain")
	for i in 14:
		for k in 3:
			var x := -3.5 + i * 0.5
			out.quad(line * Vector3(x, 0.022, k * 0.5), line * Vector3(x + 0.5, 0.022, k * 0.5), line * Vector3(x + 0.5, 0.022, k * 0.5 + 0.5), line * Vector3(x, 0.022, k * 0.5 + 0.5), Vector3.UP, Color("f2f0e8") if (i + k) % 2 else Color("17181b"))
	for x in [-4.3, 4.3]: out.bar(line * Vector3(x, -0.6, 0), line * Vector3(x, 5.9, 0), 0.22, Color("3a3d40"))
	for y in [4.72, 5.8]: out.bar(line * Vector3(-4.3, y, 0), line * Vector3(4.3, y, 0), 0.10, Color("3a3d40"))
	world._panel(line * Transform3D(Basis.IDENTITY, Vector3(0, 4.75, 0.08)), Vector2(7.6, 1.02), world.YELLOW, [["RONDE VAN DE HELLINGEN", 0.66, 104, SAIRA, world.INK], ["START   ·   AANKOMST", 0.24, 64, SAIRA, world.INK]])
	world._panel(line * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 4.75, -0.08)), Vector2(7.6, 1.02), world.YELLOW, [["TOT IN GENT !", 0.52, 130, SAIRA, world.INK]])
	world.commit("Round line", 420.0)

# --- along the Leie ----------------------------------------------------------------------------

func water() -> void:
	var out: Kit.Batch = world.batch("water")
	# Below the quay and as far as the land is low; where it rises, it covers the water.
	var from := hills.quay.x - 46.0
	var to := hills.quay.y + 34.0
	for i in 24:
		var s0 := lerpf(from, to, i / 24.0)
		var s1 := lerpf(from, to, (i + 1) / 24.0)
		var row := [at(s0, -5.0), at(s1, -5.0), at(s1, -128.0), at(s0, -128.0)]
		for p in row.size(): row[p].y = WATER
		out.quad(row[0], row[1], row[2], row[3], Vector3.UP)
	# Iron railing with geraniums, as on every picture of the Graslei.
	var plain: Kit.Batch = world.batch("plain")
	var s := hills.quay.x
	while s < hills.quay.y - 1.0:
		var a := at(s, -6.2)
		var b := at(s + 2.0, -6.2)
		plain.bar(a, a + Vector3.UP * 1.05, 0.07, Color("23302b"))
		for y in [0.55, 1.02]: plain.bar(a + Vector3.UP * y, b + Vector3.UP * y, 0.05, Color("23302b"))
		var index := int(s / 2.0)
		if index % 2 == 0:
			var pot := (a + b) * 0.5 + Vector3.UP * 0.72
			plain.bar(pot.lerp(a + Vector3.UP * 0.72, 0.7), pot.lerp(b + Vector3.UP * 0.72, 0.7), 0.26, Color("5d4430"))
			for k in 4: plain.bar(pot.lerp(a + Vector3.UP * 0.72, 0.6 - k * 0.4) + Vector3.UP * 0.16, pot.lerp(a + Vector3.UP * 0.72, 0.3 - k * 0.4) + Vector3.UP * 0.30, 0.24, [Color("d4262f"), Color("3f6b34"), Color("e2466a"), Color("4b7a3a")][k])
		s += 2.0
	world.commit("Leie", 700.0)
	# Somebody always takes the boat.
	for item in [[402.0, -14.5, 0.0], [492.0, -17.0, 0.1]]:
		var boat: Transform3D = world.frame(HERE, item[0], item[1]).rotated_local(Vector3.UP, item[2])
		boat.origin.y = WATER - 0.25
		_boat(boat)
	world.commit("Boats", 300.0)

func _boat(place: Transform3D) -> void:
	var out: Kit.Batch = world.batch("plain")
	out.block(place, Vector3(3.0, 0.85, 11.0), Color("21452f"))
	out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, 0.85, 0)), Vector3(3.1, 0.10, 11.1), Color("e8e2d0"))
	for end in [-1.0, 1.0]:
		out.triangle(place * Vector3(-1.5, 0.9, end * 5.5), place * Vector3(1.5, 0.9, end * 5.5), place * Vector3(0, 1.1, end * 7.6), Vector3.UP, Color("e8e2d0"))
		for side in [-1.0, 1.0]: out.triangle(place * Vector3(side * 1.5, 0.9, end * 5.5), place * Vector3(side * 1.5, 0, end * 5.5), place * Vector3(0, 1.1, end * 7.6), place.basis.x * side + place.basis.z * end, Color("21452f"))
	for row in 5:
		for side in [-0.75, 0.75]:
			var seat := place * Vector3(side, 0.62, -3.6 + row * 1.7)
			if world.rng.randf() < 0.82: world._person(world._public, seat, (place.basis.z + place.basis.x * world.rng.randf_range(-0.5, 0.5)).normalized())

## Houses in a row between two points, looking to the left of a to b.
func _row(a: Vector3, b: Vector3, tall := 0.0) -> void:
	var along := (b - a).normalized()
	var z := Vector3.UP.cross(along)
	var s := 0.0
	var length := a.distance_to(b)
	while s < length - 4.0:
		var wide := minf(world.rng.randf_range(5.6, 7.0), length - s)
		world._gable(a + along * (s + wide * 0.5), -along * wide * 0.5, z, Kit.tenant(floori((s + wide * 0.5) / Kit.PLOT_M), 0.25, world.GABLE_SHOPS, 8, roundi(a.x)), tall)
		s += wide

## Across the water: the Graslei, where the corn came in. And behind it, on its own island, the castle.
func graslei() -> void:
	var a := at(354.0, -35.0)
	var b := at(430.0, -35.0)
	a.y = 18.35
	b.y = a.y
	var along := (b - a).normalized()
	var z := Vector3.UP.cross(along)
	if z.dot(at(392.0, 0.0) - a) < 0.0: z = -z
	var middle := (a + b) * 0.5
	var quay := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(middle.x, WATER - 1.5, middle.z))
	var size := a.distance_to(b)
	mass(quay * Transform3D(Basis.IDENTITY, Vector3(0, 0, -5.0)), Vector3(size + 6.0, a.y - WATER + 1.5, 19.0), CASTLE.lightened(0.05))
	if z.dot(Vector3.UP.cross(along)) > 0.0: _row(a, b, 2.2)
	else: _row(b, a, 2.2)
	for i in 30: # Terrace on the quay.
		var p: Vector3 = a + along * world.rng.randf_range(1.0, size - 1.0) + z * world.rng.randf_range(1.0, 3.8)
		world._person(world._public, p, (z + along * world.rng.randf_range(-0.5, 0.5)).normalized())
	for i in 7:
		var p: Vector3 = a + along * (5.0 + i * (size - 10.0) / 6.0) + z * 2.4
		var out: Kit.Batch = world.batch("plain")
		out.bar(p, p + Vector3.UP * 2.5, 0.06, Color("d8d4c8"))
		for k in 8:
			var u := Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0)) * 1.5
			var v := Vector3(cos(TAU * (k + 1) / 8.0), 0, sin(TAU * (k + 1) / 8.0)) * 1.5
			for facing in [Vector3.UP, Vector3.DOWN]: out.triangle(p + u + Vector3.UP * 2.2, p + v + Vector3.UP * 2.2, p + Vector3.UP * 2.75, facing, [Color("b3342c"), Color("f2efe6")][k % 2])
	world.commit("Graslei", 700.0)

func castle() -> void:
	var s := hills.castle_s + 14.0
	var centre := at(s, -70.0)
	centre.y = WATER - 2.0
	var toward: Vector3 = world.route.right(HERE, s)
	var base := Transform3D(Basis(Vector3.UP.cross(toward), Vector3.UP, toward), centre)
	var wall: Kit.Batch = world.batch("gent_stone")
	var plain: Kit.Batch = world.batch("plain")
	const SIDES := 22
	const HIGH := 13.5
	var ring := func(i: float) -> Vector3: return Vector3(cos(TAU * i / SIDES) * 37.0, 0, sin(TAU * i / SIDES) * 29.0)
	for i in SIDES:
		var a: Vector3 = base * (ring.call(float(i)) as Vector3)
		var b: Vector3 = base * (ring.call(i + 1.0) as Vector3)
		var out := ((a + b) * 0.5 - centre).normalized()
		var wide := a.distance_to(b)
		for face in [out, -out]: wall.quad(a + face * 0.6, b + face * 0.6, b + face * 0.6 + Vector3.UP * HIGH, a + face * 0.6 + Vector3.UP * HIGH, face, CASTLE, Rect2(i * 0.37, 0, wide / 4.0, HIGH / 4.0))
		plain.quad(a - out * 0.6 + Vector3.UP * HIGH, b - out * 0.6 + Vector3.UP * HIGH, b + out * 0.6 + Vector3.UP * HIGH, a + out * 0.6 + Vector3.UP * HIGH, Vector3.UP, CASTLE.darkened(0.2))
		var x := (b - a).normalized()
		for k in 4: # Battlements.
			var foot := a.lerp(b, (k + 0.5) / 4.0) + Vector3.UP * HIGH + out * 0.35
			mass(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), foot), Vector3(wide / 7.0, 1.3, 0.6), CASTLE.lightened(0.05))
		# The round turrets that hang on the wall.
		var turret := a + out * 1.3
		mass(Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), a + out * 0.9), Vector3(1.9, 6.6, 1.9), CASTLE.darkened(0.05))
		_round(turret + Vector3.UP * 6.4, 2.1, HIGH - 4.6, CASTLE.lightened(0.04), Color(0, 0, 0, 0), 0.0)
		for k in 6:
			var turn := Vector3(cos(TAU * k / 6.0), 0, sin(TAU * k / 6.0))
			if turn.dot(out) > -0.6: mass(Transform3D(Basis(Vector3.UP.cross(turn), Vector3.UP, turn), turret + turn * 1.85 + Vector3.UP * (HIGH + 1.8)), Vector3(1.1, 1.2, 0.5), CASTLE.lightened(0.05))
		plain.quad(turret + out * 2.13 - x * 0.16 + Vector3.UP * 9.0, turret + out * 2.13 + x * 0.16 + Vector3.UP * 9.0, turret + out * 2.13 + x * 0.16 + Vector3.UP * 11.0, turret + out * 2.13 - x * 0.16 + Vector3.UP * 11.0, out, Color("23262a"))
	world.commit("Gravensteen wall", 1100.0)
	# The keep, with the house of the count against it.
	for item in [[Vector3(-2, 0, -2), Vector3(23, 31, 15), 0.0], [Vector3(15, 0, 3), Vector3(13, 20, 13), 0.03], [Vector3(-17, 0, 5), Vector3(9, 17, 11), 0.02]]:
		var place := base * Transform3D(Basis.IDENTITY, item[0])
		var size: Vector3 = item[1]
		mass(place, size, CASTLE.lightened(item[2]))
		for x in [-1.0, 1.0]:
			for z in [-1.0, 1.0]: mass(place * Transform3D(Basis.IDENTITY, Vector3(x * size.x * 0.5, 0, z * size.z * 0.5)), Vector3(2.4, size.y + 2.6, 2.4), CASTLE.lightened(0.07))
		for facing in 4:
			var turn := place * Transform3D(Basis(Vector3.UP, facing * PI * 0.5), Vector3.ZERO)
			var wide := size.x if facing % 2 == 0 else size.z
			var deep := (size.z if facing % 2 == 0 else size.x) * 0.5
			var teeth := int(wide / 2.6)
			for k in teeth: mass(turn * Transform3D(Basis.IDENTITY, Vector3((float(k) + 0.5) / teeth * wide - wide * 0.5, size.y, deep - 0.3)), Vector3(1.3, 1.3, 0.6), CASTLE.lightened(0.05))
			for k in maxi(1, int(wide / 5.0)):
				var x := (float(k) + 0.5) / maxi(1, int(wide / 5.0)) * wide - wide * 0.5
				mass(turn * Transform3D(Basis.IDENTITY, Vector3(x + 2.4, 0, deep)), Vector3(0.9, size.y - 1.5, 0.9), CASTLE.lightened(0.03))
				lancet(turn * Transform3D(Basis.IDENTITY, Vector3(0, 0, deep)), x, size.y * 0.60, size.y * 0.60 + 3.4, 0.6, 0, Color("24272b"))
	var mast := base * Vector3(-2, 31.0, -2)
	world.batch("plain").bar(mast, mast + Vector3.UP * 7.0, 0.14, Color("d4d8cf"))
	world.flag(mast + Vector3.UP * 3.0, "flanders", 4.0, 5.0)
	for node in world.get_children().slice(-1): if node is GeometryInstance3D: node.visibility_range_end = 700.0
	world.commit("Gravensteen", 1100.0)
	world.sight(centre + Vector3.UP * 17.0, 125.0)

# --- further on -----------------------------------------------------------------------------------

## Dulle Griet, the big red cannon near the Vrijdagmarkt: a bore of 64 centimetres.
func great_gun() -> void:
	var place := beside(613.0, -13.0)
	var out: Kit.Batch = world.batch("plain")
	var red := Color("a3271f")
	var axis := place.basis.x
	var o := place.origin + Vector3.UP * 1.75
	for part in [[-2.9, -1.5, 0.52, 0.52], [-1.5, -1.3, 0.66, 0.66], [-1.3, 1.9, 0.80, 0.72], [1.9, 2.3, 0.86, 0.86]]: world._limb(out, o + axis * part[0], o + axis * part[1], part[2], part[3], red)
	for end in [[-2.9, 0.52, red.darkened(0.15)], [2.3, 0.86, red.lightened(0.05)], [2.32, 0.42, Color("120c0b")]]:
		for face in [1.0, -1.0]: _disc(Transform3D(Basis(Vector3.UP.cross(axis * face), Vector3.UP, axis * face), o + axis * end[0]), end[1], end[2])
	for x in [-2.2, 0.0, 1.7]: mass(place * Transform3D(Basis.IDENTITY, Vector3(x, 0, 0)), Vector3(0.7, 1.05, 1.9), Color("b9b2a2"))
	_row(at(590.0, -24.0), at(636.0, -24.0), 0.6) if Vector3.UP.cross(at(636.0, -24.0) - at(590.0, -24.0)).dot(place.basis.z) > 0.0 else _row(at(636.0, -24.0), at(590.0, -24.0), 0.6)
	world._board(HERE, 606.0, -6.4, Vector2(2.7, 1.25), Color("6b4a2c"), [["DULLE GRIET", 0.84, 104, SAIRA], ["KALIBER 64 CM. NIET INKRUIPEN.", 0.34, 50, SAIRA, world.YELLOW]])
	world.commit("Dulle Griet", 420.0)
	world.sight(o, 42.0)

## The side street of somebody in a hurry.
func wetteren() -> void:
	var road := Flanders.WETTEREN
	var length := hills.roads[road].length
	world.ribbon(road, 0.5, length, -0.02, -1.0, 0.0, 0.0)
	world._wedge(3, true)
	world._verges(road, 0.0, length, 0.0, true)
	for side in [-1.0, 1.0]:
		world._kerb(road, 3.0, length - 1.0, side, 1.6)
		world._gables(road, 14.0, length - 2.0, side, 5.6)
	world.commit("Wetteren", 300.0)
	# The street bends away; whoever looks after him sees a wall.
	var end: Transform3D = world.frame(road, length, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	_row(end * Vector3(-10, 0, 0), end * Vector3(10, 0, 0))
	var s: float = hills.beside(road, 0.0, HERE)
	world._board(HERE, s - 7.0, 5.9, Vector2(2.9, 1.1), Color("123a7c"), [["WETTEREN  →", 0.72, 112, SAIRA], ["14 km", 0.27, 66, SAIRA]], 2.1)
	world.commit("Wetteren sign", 300.0)

## Which way: the track, or the city. And later: to the hills or to the Ardennes.
func signs() -> void:
	var blue := Color("123a7c")
	world._gantry(Flanders.OUT, hills.city_s - 36.0, [blue, "↖  CENTRUM", "VLAAMSE HELLINGEN  ·  ARDENNEN", 112], [Color("243b55"), "PISTE  ↑", "'T KUIPKE"])
	world._board(Flanders.OUT, hills.city_s - 118.0, -5.8, Vector2(2.9, 1.25), blue, [["CENTRUM", 0.80, 110, SAIRA], ["links: voorbij de piste", 0.34, 54, SAIRA, world.YELLOW]])
	world._wedge(1, true)
	var length := hills.roads[HERE].length
	world._board(HERE, length - 190.0, 5.8, Vector2(2.9, 1.5), blue, [["ROUBAIX  ↖", 1.12, 92, SAIRA], ["VLAAMSE HELLINGEN", 0.76, 54, SAIRA, world.YELLOW], ["ARDENNEN  ↑", 0.34, 78, SAIRA]])
	world.commit("Centrum signs", 420.0)
	# From the Ardennes: through the old city and over the hills to Roubaix.
	world._board(Flanders.NORTH, 58.0, -5.6, Vector2(3.1, 1.5), blue, [["GENT CENTRUM  ↑", 1.10, 94, SAIRA], ["ROUBAIX", 0.72, 70, SAIRA], ["via KOPPENBERG", 0.32, 62, SAIRA, world.YELLOW]])
	world._board(Flanders.NORTH, hills.north_c - 62.0, 5.9, Vector2(3.0, 1.5), blue, [["ROUBAIX  ↗", 1.10, 104, SAIRA], ["KOPPENBERG  ·  PATERBERG", 0.72, 54, SAIRA, world.YELLOW], ["KWAREMONT  ·  LANGS ACHTER", 0.34, 54, SAIRA, world.YELLOW]])
	world.commit("Centrum signs north", 420.0)

## Where the road out of the city comes in; you also see this on your way from the track.
func junction() -> void:
	world._wedge(2, true)
	world.commit("Centrum junction", 420.0)

# --- before the border ------------------------------------------------------------------------------

## The second tunnel, back to the start of the hills.
func another_round() -> void:
	var road := Flanders.AGAIN
	var length := hills.roads[road].length
	var under: float = hills.roads[road].sections[1].from
	world.ribbon(road, 0.5, under, -0.012, -1.0, 0.0, 0.0)
	world._wedge(4, true)
	world._verges(road, 0.0, under - 0.5, 0.0, true)
	for side in [-1.0, 1.0]:
		world._kerb(road, 4.0, under - 0.6, side, 1.9)
		world.people(road, 14.0, under - 4.0, side, 0.6, 1, 0.7, false, 0.1)
	world.commit("Again", 420.0)
	world.tube(road, under, length + 44.0, 3.9, 4.1, true, length + Kit.BLACK_AFTER)
	world.ribbon(road, under, length + Kit.BLACK_AFTER)
	world.commit("Again tunnel", 260.0)
	var yellow: Color = world.YELLOW
	world._gantry(Flanders.BACK, hills.again_s - 36.0, [Color("173f95"), "↑  ROUBAIX", "VÉLODROME"], [Color("2b2c30"), "NOG EEN RONDE  ↗", "ALLE 5 HELLINGEN", 84])
	var door: Transform3D = world.frame(road, under, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	world._panel(door * Transform3D(Basis.IDENTITY, Vector3(0, 4.95, 0.35)), Vector2(7.6, 1.55), yellow, [["NOG EEN RONDE", 0.95, 170, SAIRA, world.INK], ["KWAREMONT  ·  PATERBERG  ·  KOPPENBERG", 0.32, 66, SAIRA, world.INK]])
	world.commit("Again name", 420.0)
