extends RefCounted
## What fills the Zoo between its two gates: animals on both sides of the road, paths between and behind
## them, a pond, a roundabout, stalls and a great many flowers. The elephants, flamingos, giraffes and the
## lion are older and live in berlin_city_sights.gd; whatever moves here is in berlin_city_zoo_life.gd.
## In the frame of a place +z points at the road. +x is the riding direction on the left of the road, and
## against it on the right.
const Berlin := preload("res://venues/berlin_city/berlin_city_route.gd")
const World := preload("res://venues/berlin_city/berlin_city_world.gd")
const ROUND := Berlin.ROUND
const POND := Vector2(-459, 369) ## Inside the first bend ...
const POND_R := Vector2(22, 15) ## ... and its half width and depth.
const ISLE := Vector2(-462, 365)
const HEDGE := 26.5 ## The back of the Zoo, from the middle of the road.
const WALK := 23.9 ## The path along it.
const GRAVEL := Color("93805c")
const GRASS := Color("5a7a3e")
const WOOD := Color("7a5635")
const IRON := Color("33403c")
## What is where: station on the round, side of the road, metres from the middle, half its length, half its depth.
## Nothing else grows or stands there.
var spots := {
	"tickets": [222.0, -1.0, 9.6, 3.0, 2.0], "souvenirs": [240.0, -1.0, 10.0, 4.0, 2.0], "playground": [229.0, 1.0, 14.5, 9.0, 6.5],
	"carousel": [300.0, -1.0, 17.0, 7.0, 7.0], "paw": [352.0, 1.0, 13.5, 5.0, 4.0],
	"pretzels": [321.0, 1.0, 10.5, 3.0, 2.0], "roses": [462.0, -1.0, 14.0, 5.5, 5.5],
	"monkeys": [392.0, -1.0, 14.0, 9.0, 7.0], "terrace": [424.0, -1.0, 13.0, 10.0, 5.0], "popcorn": [424.0, 1.0, 9.6, 3.0, 2.0], "balloons": [438.0, 1.0, 9.0, 2.0, 2.0],
	"maze": [465.0, 1.0, 18.5, 7.5, 7.5], "zebras": [504.0, -1.0, 14.0, 10.0, 7.0], "ponies": [516.0, 1.0, 14.2, 20.0, 7.5],
	"penguins": [590.0, -1.0, 14.0, 10.0, 7.0], "ice": [581.0, 1.0, 10.0, 3.0, 2.0], "flowers": [598.0, 1.0, 13.0, 5.0, 4.0],
	"aviary": [627.0, -1.0, 13.0, 5.0, 5.0], "night": [655.0, -1.0, 15.0, 8.5, 5.0], "bears": [664.0, 1.0, 14.0, 10.0, 7.5]}
## Where you can walk from the front to the back.
const PATHS := [[249.0, 1.0], [318.0, -1.0], [375.0, 1.0], [376.0, -1.0], [407.0, -1.0], [414.0, 1.0], [441.0, -1.0], [448.0, 1.0], [489.0, -1.0], [490.0, 1.0], [520.0, -1.0], [541.0, 1.0], [554.0, -1.0], [571.0, 1.0], [608.0, -1.0], [613.0, 1.0], [640.0, -1.0], [649.0, 1.0], [670.0, -1.0], [679.0, 1.0]]
## The back path and its hedge: side, from, to. Not inside the bends, where they would cross themselves.
const BACK := [[-1.0, 208.0, 268.0], [1.0, 208.0, 240.0], [1.0, 372.0, 446.0], [-1.0, 376.0, 442.0], [-1.0, 486.0, 686.0], [1.0, 488.0, 562.0], [1.0, 604.0, 686.0]]
var w: World
var works: RefCounted
var palms := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-669, 0, 334)) ## The Tropenhaus: where the road seems to end.

func _init(world: World, sights: RefCounted) -> void:
	w = world
	works = sights

func at(key: String) -> Transform3D: return w.beside(ROUND, spots[key][0], spots[key][1] * spots[key][2])

func reserve() -> void:
	for key in spots:
		var spot: Array = spots[key]
		var place := at(key)
		for x in range(-ceili(spot[3] / 4.0), ceili(spot[3] / 4.0) + 1):
			for z in range(-ceili(spot[4] / 4.0), ceili(spot[4] / 4.0) + 1):
				var deep := clampf(z * 4.0, -spot[4], spot[4])
				if spot[2] - deep > 7.8: w.keep_free(w.p2(place * Vector3(clampf(x * 4.0, -spot[3], spot[3]), 0, deep))) # The public stands in front of it.
	for k in 24:
		for r in [0.35, 0.95]: w.keep_free(POND + Vector2.from_angle(TAU * k / 24.0) * POND_R * r)
	for x in range(-12, 13, 4):
		for z in range(-6, 15, 4): w.keep_free(w.p2(palms * Vector3(x, 0, z)))
	for item in PATHS: w.keep_free(w.p2(w.route.at(ROUND, item[0], item[1] * 14.0)))
	for item in BACK:
		for k in range(0, int(item[2] - item[1]), 5): w.keep_free(w.p2(w.route.at(ROUND, item[1] + k, item[0] * WALK)))
	for item in [[spots.ponies[0] - 14.0, 1.0], [spots.tickets[0], -1.0]]: # Something to read: do not stand in front of it.
		for x in range(-2, 3): w.reserved.append(w.p2(w.route.at(ROUND, item[0] + x * 1.2, item[1] * 4.1)))
	for item in [["ponies", 1.0, 46.0], ["monkeys", 1.6, 40.0], ["penguins", 0.8, 40.0], ["carousel", 2.4, 44.0]]: w.sight(at(item[0]).origin + Vector3.UP * item[1], item[2])
	w.sight(Vector3(POND.x, 0.5, POND.y), 46.0)

## [station, builder], in small pieces: some of this is built while you ride.
func along() -> Array:
	return [[208.0, tickets], [210.0, souvenirs], [211.0, playground], [212.0, _walks.bind(205.0, 300.0)], [262.0, pond], [263.0, pond_life], [270.0, carousel], [301.0, _walks.bind(300.0, 420.0)], [303.0, pretzels], [330.0, paw], [362.0, monkeys], [363.0, terrace],
		[390.0, stalls], [420.0, palm_house], [422.0, _walks.bind(420.0, 540.0)], [430.0, maze], [431.0, roses], [482.0, zebras], [484.0, ponies], [541.0, _walks.bind(540.0, 692.0)], [560.0, penguins], [562.0, ice], [600.0, aviary], [630.0, night_house], [632.0, empty_bears], [660.0, far_gate]]

# --- small things ----------------------------------------------------------------------------------------------------

## A board on two posts: title, and a second line in yellow. `turn` swings it towards whoever is coming.
func _sign(place: Transform3D, title: String, below := "", wide := 2.4, turn := 0.0) -> void:
	var pose := place * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
	for x in [-0.42, 0.42]: w.box(pose, Vector3(x * wide, 0, -0.06), Vector3(0.09, 1.0, 0.09), WOOD)
	var tall := wide * 0.42
	w._panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 0)), Vector2(wide, tall), World.lit(World.BROWN, 0.42), [[title, tall * (0.66 if below != "" else 0.5), int(wide * 50), w.SAIRA]] + ([] if below == "" else [[below, tall * 0.26, int(wide * 26), w.SAIRA, World.YELLOW]]))

## A lantern of the Zoo, and the light it throws on the ground.
func _lamp(p: Vector3, tall := 2.7, reach := 5.0) -> void:
	w.batch("plain").bar(p, p + Vector3.UP * tall, 0.08, IRON)
	w.box(Transform3D(Basis.IDENTITY, p), Vector3(0, tall, 0), Vector3(0.28, 0.36, 0.28), World.lit(World.LAMP))
	w._cap(p + Vector3.UP * (tall + 0.36), 0.28, 0.2, IRON)
	w.halo(p + Vector3.UP * (tall + 0.15), World.LAMP, 1.9)
	_pool(p, reach, GRASS, 0.42)

## A round patch of ground, lit in the middle and fading out.
func _pool(p: Vector3, radius: float, color: Color, light: float, up := 0.0) -> void:
	var out := w.batch("plain")
	for ring in 2:
		for k in 16:
			var a := Vector3(cos(TAU * k / 16.0), 0, sin(TAU * k / 16.0))
			var b := Vector3(cos(TAU * (k + 1) / 16.0), 0, sin(TAU * (k + 1) / 16.0))
			var low := Vector3(p.x, 0.004 + up, p.z)
			var first := out.colors.size()
			var near := radius * 0.45 * ring
			var far := radius * (0.45 + 0.55 * ring)
			if ring == 0: out.triangle(low, low + a * far, low + b * far, Vector3.UP, color)
			else: out.quad(low + a * near, low + b * near, low + b * far, low + a * far, Vector3.UP, color)
			for i in range(first, out.colors.size()):
				var away := (out.vertices[i] - low).length() / radius
				out.colors[i] = World.lit(color, lerpf(light, 0.03, smoothstep(0.0, 1.0, away)))

func _bench(place: Transform3D, x: float, z: float, turn := 0.0) -> void:
	var seat := place * Transform3D(Basis(Vector3.UP, turn), Vector3(x, 0, z))
	for k in 3: w.box(seat, Vector3(0, 0.42, -0.14 + k * 0.15), Vector3(1.7, 0.05, 0.12), WOOD)
	for k in 2: w.box(seat, Vector3(0, 0.60 + k * 0.17, -0.27), Vector3(1.7, 0.13, 0.04), WOOD)
	for e in [-0.7, 0.7]: w.box(seat, Vector3(e, 0, -0.05), Vector3(0.07, 0.42, 0.42), IRON)

func _bin(p: Vector3) -> void: w.column(p, 0.20, 0.24, 0.75, World.lit(Color("d9782d"), 0.10), 8)

## Flowers in a bed: a low green mound with a hundred specks of colour.
func _bed(p: Vector3, half: Vector2, colors: Array, count: int, turn := Basis.IDENTITY) -> void:
	w.ball(p - Vector3.UP * 0.05, Vector3(half.x, 0.36, half.y), World.lit(Color("3d5c2c"), 0.05), 14, 3, 0.0, 0.5)
	var out := w.batch("plain")
	for i in int(count * 2.2):
		var spot := Vector2.from_angle(w.rng.randf() * TAU) * sqrt(w.rng.randf()) * 0.94
		var q := p + turn * Vector3(spot.x * half.x, 0.34 * sqrt(1.0 - spot.length_squared()) + 0.02, spot.y * half.y)
		_flower(out, q, colors[int(spot.length() * colors.size()) % colors.size()])

func _flower(out: RefCounted, p: Vector3, color: Color) -> void:
	var x := Vector3.RIGHT.rotated(Vector3.UP, w.rng.randf() * TAU) * w.rng.randf_range(0.045, 0.07)
	var z := x.cross(Vector3.UP)
	out.quad(p - x, p - z + Vector3.UP * 0.05, p + x + Vector3.UP * 0.09, p + z + Vector3.UP * 0.05, Vector3.UP, World.lit(color, 0.16))

## A strip of flowers along the front path.
func _border(from: float, to: float, side: float) -> void:
	var out := w.batch("plain")
	var tones: Array = [[Color("e8473f"), Color("f4c62f")], [Color("e0609a"), Color("f4efe4")], [Color("f08a2c"), Color("7d4fb0")]][int(from) % 3]
	var s := from
	while s < to:
		var e := minf(s + 2.0, to)
		var pose := w.beside(ROUND, (s + e) * 0.5, side * 6.0)
		out.block(pose, Vector3((e - s) + 0.04, 0.22, 0.7), World.lit(Color("36522a"), 0.05))
		for k in 18: _flower(out, pose * Vector3(-1.0 + k / 9.0 + w.rng.randf_range(-0.04, 0.04), 0.23 + 0.03 * (k % 3), [0.24, -0.02, -0.25][k % 3] + w.rng.randf_range(-0.05, 0.05)), tones[(k / 3) % 2])
		s = e

func _ribbon(points: Array, width: float, color := GRAVEL, up := 0.0) -> void:
	var out := w.batch("plain")
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var before: Vector3 = points[maxi(i - 1, 0)]
		var after: Vector3 = points[mini(i + 2, points.size() - 1)]
		var x0 := (b - before).cross(Vector3.UP).normalized() * width * 0.5
		var x1 := (after - a).cross(Vector3.UP).normalized() * width * 0.5
		var y := Vector3.UP * (0.008 + up)
		out.quad(a - x0 + y, a + x0 + y, b + x1 + y, b - x1 + y, Vector3.UP, World.lit(color, 0.11))

## People who came for the animals; the cyclists are an extra.
func _visitors(place: Transform3D, list: Array, kinds := ["stand_f_talk", "stand_m_relaxed"], up := 0.0) -> void:
	var group := {}
	for i in list.size(): w.Crowd.add_to_group(group, kinds[i % kinds.size()], place * Transform3D(Basis(Vector3.UP, list[i].y), Vector3(list[i].x, up, list[i].z)), w.crowd.random_look(w.rng))
	w._emit(group)

func _rocks(place: Transform3D, list: Array, color: Color, light := 0.13) -> void:
	for item in list: w.ball(place * Vector3(item[0], 0, item[1]), Vector3(item[2], item[3], item[2] * 0.8), func(t: float, u: float) -> Color: return World.flood(color.darkened(0.12 * absf(sin(u * 40.0 + t * 9.0))), 1.0, light), 9, 5, 0.0, 0.5)

func _balloons(p: Vector3, count: int, up := 2.4) -> void:
	var out := w.batch("plain")
	for i in count:
		var top := p + Vector3(w.rng.randf_range(-0.55, 0.55), up + 0.34 * (i % 3) + w.rng.randf() * 0.2, w.rng.randf_range(-0.55, 0.55))
		out.bar(p + Vector3.UP * 1.1, top, 0.012, Color("d8d4c8"))
		w.ball(top + Vector3.UP * 0.22, Vector3(0.19, 0.24, 0.19), World.lit([Color("e8473f"), Color("f4c62f"), Color("3a86d8"), Color("3fa05a"), Color("e0609a"), Color("f4efe4")][i % 6], 0.26), 8, 5)

## Palm tree: a bent trunk and nine leaves.
func _palm(p: Vector3, tall: float) -> void:
	var out := w.batch("plain")
	var lean := Vector3(w.rng.randf_range(-0.5, 0.5), 0, w.rng.randf_range(-0.5, 0.5))
	var top := p + Vector3.UP * tall + lean
	out.bar(p, p.lerp(top, 0.5) + lean * 0.3, 0.26, World.lit(Color("8a7350"), 0.10))
	out.bar(p.lerp(top, 0.5) + lean * 0.3, top, 0.20, World.lit(Color("8a7350"), 0.10))
	for k in 9:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 9.0 + lean.x)
		var side := d.cross(Vector3.UP) * 0.34
		var middle := top + d * 1.25 + Vector3.UP * 0.42
		var tip := top + d * 2.5 - Vector3.UP * (0.5 + 0.35 * (k % 2))
		for face in [Vector3.UP, Vector3.DOWN]:
			out.quad(top, middle - side, middle + Vector3.UP * 0.1, top + Vector3.UP * 0.06, face, World.lit(Color("4f8a3c"), 0.13))
			out.quad(top, middle + side, middle + Vector3.UP * 0.1, top + Vector3.UP * 0.06, face, World.lit(Color("477d36"), 0.13))
			out.triangle(middle - side, tip, middle + side, face, World.lit(Color("42742f"), 0.13))

# --- paths, hedges, benches, trees -----------------------------------------------------------------------------------------

func _walks(a: float, b: float) -> void:
	var trees: Array[Vector3] = []
	var bushes: Array[Vector3] = []
	for item in BACK:
		var from := maxf(a, item[1])
		var to := minf(b, item[2])
		if to - from < 4.0: continue
		var line := []
		for k in int((to - from) / 4.0) + 1: line.append(w.route.at(ROUND, minf(from + k * 4.0, to), item[0] * WALK) * Vector3(1, 0, 1))
		line.append(w.route.at(ROUND, to, item[0] * WALK) * Vector3(1, 0, 1))
		_ribbon(line, 2.0)
		w.hedge(ROUND, from, to, item[0] * HEDGE, 1.1, 2.1)
		for k in int((to - from) / 7.0): bushes.append(w.route.at(ROUND, from + 3.0 + k * 7.0 + w.rng.randf() * 3.0, item[0] * (HEDGE + 1.4)) * Vector3(1, 0, 1))
		for k in int((to - from) / 26.0) + 1:
			var s := from + 8.0 + k * 26.0
			if s < to - 2.0: _lamp(w.route.at(ROUND, s, item[0] * (WALK + 1.3)) * Vector3(1, 0, 1))
	for i in PATHS.size():
		var item: Array = PATHS[i]
		if item[0] < a or item[0] >= b: continue
		var place := w.beside(ROUND, item[0], item[1] * 14.0)
		_ribbon([place * Vector3(0, 0, 9.0), place * Vector3(0.3, 0, 3.0), place * Vector3(-0.3, 0, -3.5), place * Vector3(0, 0, -WALK + 14.0)], 2.1)
		_lamp(place * Vector3(-1.5, 0, 5.2), 2.7, 3.4)
		_bench(place, 1.7, 2.6, -PI * 0.5)
		_bin(place * Vector3(1.6, 0, 4.3))
		_bed(place * Vector3(-2.0, 0, 2.2), Vector2(0.8, 1.9), [Color("f4efe4"), Color("e0609a"), Color("7d4fb0")] if i % 2 else [Color("f4c62f"), Color("e8473f"), Color("f08a2c")], 46, place.basis)
		trees.append(place * Vector3(-2.1, 0, -3.2))
		bushes.append(place * Vector3(1.9, 0, -0.6))
		bushes.append(place * Vector3(2.0, 0, -5.0))
		if i % 3 == 0: _visitors(place, [Vector3(-0.5, 0.6, -2.0), Vector3(0.5, -0.9, -2.3), Vector3(0.1, 2.4, -6.0)], ["stand_f_relaxed", "stand_m_relaxed", "stand_f_relaxed"])
		if i % 4 == 1: _finger_post(place * Transform3D(Basis.IDENTITY, Vector3(0.9, 0, 7.0)), i)
	for item in [[252.0, 272.0, -1.0], [256.0, 268.0, 1.0], [279.0, 288.0, -1.0], [312.0, 330.0, -1.0], [330.0, 345.0, 1.0], [360.0, 372.0, 1.0], [364.0, 372.0, -1.0], [444.0, 462.0, -1.0], [466.0, 486.0, -1.0], [548.0, 568.0, 1.0], [558.0, 576.0, -1.0], [604.0, 620.0, 1.0], [612.0, 619.0, -1.0], [635.0, 644.0, -1.0], [674.0, 684.0, -1.0]]:
		if item[0] >= a and item[0] < b: _border(item[0], item[1], item[2])
	for item in [[262.0, 10.5, -1.0], [276.0, 11.0, -1.0], [325.0, 10.5, -1.0], [338.0, 11.0, 1.0], [366.0, 11.0, 1.0], [449.0, 12.0, -1.0], [561.0, 10.5, 1.0], [566.0, 11.5, -1.0], [618.0, 11.0, 1.0], [676.0, 11.0, -1.0]]:
		if item[0] >= a and item[0] < b: trees.append(w.route.at(ROUND, item[0], item[2] * item[1]) * Vector3(1, 0, 1))
	# Whatever is still open: shrubs, and here and there a small bed.
	for side in [-1.0, 1.0]:
		for k in int((b - a) / 1.1):
			var p := w.route.at(ROUND, w.rng.randf_range(a, b), side * w.rng.randf_range(8.2, 21.5)) * Vector3(1, 0, 1)
			if not w.is_free(w.p2(p), 5.4): continue
			w.keep_free(w.p2(p))
			if k % 4 == 0: _bed(p, Vector2(1.5, 1.1), [[Color("f4efe4"), Color("e0609a")], [Color("f4c62f"), Color("f08a2c")], [Color("7d4fb0"), Color("f4efe4")]][k % 3], 40)
			else: bushes.append(p)
	w.trees("plane", trees, 300.0)
	w.trees("bush", bushes, 200.0)
	w.commit("Zoo paths %d" % int(a), 260.0)

## Arrows to everywhere. Two of them are right.
func _finger_post(place: Transform3D, index: int) -> void:
	w.batch("plain").bar(place.origin, place * Vector3(0, 2.7, 0), 0.09, WOOD)
	var names := ["AUSGANG", "LÖWE  (WAR HIER)", "TOILETTEN", "BÄREN", "PINGUINE", "PONYS", "KARUSSELL", "AFFEN", "ENTEN", "CURRYWURST"]
	for k in 3: w._panel(place * Transform3D(Basis(Vector3.UP, [0.5, -0.45, 0.15][k]), Vector3([0.45, -0.4, 0.4][k], 2.3 - k * 0.38, 0.07)), Vector2(1.35, 0.30), World.lit(World.BROWN, 0.42), [[names[(index * 3 + k) % names.size()], 0.15, 46, w.SAIRA, Color.WHITE if k != 1 else World.YELLOW]])

# --- from the gate to the first bend ------------------------------------------------------------------------------------------

func tickets() -> void:
	var place := at("tickets")
	works._kiosk(place, 4.2, World.lit(Color("2f7a55"), 0.08), Color("2f7a55"))
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 1.3)), Vector2(4.0, 0.95), World.lit(Color("1d5b3e"), 0.45), [["KASSE", 0.47, 150, w.SAIRA, World.YELLOW]])
	w._panel(place * Transform3D(Basis(Vector3.UP, -0.35), Vector3(-3.3, 0.5, 1.6)), Vector2(1.9, 1.5), World.lit(Color("23262a"), 0.12), [["ERWACHSENE  18 €", 1.18, 40, w.SAIRA], ["KINDER  9 €", 0.78, 40, w.SAIRA], ["LÖWEN: HAUSVERBOT", 0.34, 40, w.SAIRA, World.YELLOW]])
	w.commit("Zoo tickets", 260.0)
	_visitors(place, [Vector3(-0.8, PI, 2.6), Vector3(0.3, PI, 3.0), Vector3(1.1, 2.6, 2.7)])

func souvenirs() -> void:
	var place := at("souvenirs")
	works._kiosk(place, 5.4, World.lit(Color("2f5f9a"), 0.08), Color("3a86d8"))
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 1.3)), Vector2(5.2, 0.95), World.lit(Color("2f5f9a"), 0.45), [["ANDENKEN", 0.47, 150, w.SAIRA]])
	for i in 9: # Cuddly lions. They are not allowed out either.
		var p := place * Vector3(-2.1 + i * 0.52, 1.13, 1.3)
		w.ball(p + Vector3.UP * 0.12, Vector3(0.13, 0.13, 0.11), World.lit([Color("d9a45a"), Color("9a9a98"), Color("f2b6c6")][i % 3], 0.24), 7, 5)
		w.ball(p + Vector3.UP * 0.31, Vector3(0.11, 0.10, 0.10), World.lit([Color("a8642c"), Color("9a9a98"), Color("f2b6c6")][i % 3], 0.24), 7, 5)
	_balloons(place * Vector3(3.4, 0, 1.4), 9)
	w.commit("Zoo souvenirs", 260.0)
	_visitors(place, [Vector3(-1.4, PI, 2.6), Vector3(1.2, PI, 2.5)])

## Sand, a tower with a slide, swings and a giraffe to climb on.
func playground() -> void:
	var place := at("playground")
	var out := w.batch("plain")
	w.box(place, Vector3(0, -0.1, 0), Vector3(18, 0.14, 13), World.lit(Color("b59a66"), 0.10))
	for item in [[0.0, 6.5, 18.2, 0.25], [0.0, -6.5, 18.2, 0.25], [9.0, 0.0, 0.25, 13.2], [-9.0, 0.0, 0.25, 13.2]]: w.box(place, Vector3(item[0], 0, item[1]), Vector3(item[2], 0.24, item[3]), WOOD)
	for x in [-5.4, -3.4]: # The tower ...
		for z in [-2.6, -0.6]: out.bar(place * Vector3(x, 0, z), place * Vector3(x, 3.1, z), 0.14, WOOD)
	w.box(place, Vector3(-4.4, 1.6, -1.6), Vector3(2.2, 0.12, 2.2), WOOD)
	for k in 4: out.triangle(place * Vector3(-4.4, 4.3, -1.6), place * (Vector3(-4.4, 3.1, -1.6) + Vector3(1.4, 0, 1.4).rotated(Vector3.UP, k * PI * 0.5)), place * (Vector3(-4.4, 3.1, -1.6) + Vector3(1.4, 0, 1.4).rotated(Vector3.UP, (k + 1) * PI * 0.5)), Vector3.UP + place.basis * Vector3(0, 0, 1).rotated(Vector3.UP, (k + 1) * PI * 0.5), World.lit(Color("d2352c") if k % 2 else Color("e8b52e"), 0.16))
	out.quad(place * Vector3(-3.3, 1.7, -1.2), place * Vector3(-3.3, 1.7, -2.0), place * Vector3(0.1, 0.25, -2.0), place * Vector3(0.1, 0.25, -1.2), Vector3.UP, World.lit(Color("e8b52e"), 0.22))
	for z in [-1.2, -2.0]: out.bar(place * Vector3(-3.3, 1.85, z), place * Vector3(0.1, 0.4, z), 0.12, World.lit(Color("d2352c"), 0.2))
	for k in 5: out.bar(place * Vector3(-5.5, 0.3 + k * 0.32, -2.3), place * Vector3(-5.5, 0.3 + k * 0.32, -0.9), 0.07, WOOD)
	for x in [2.0, 6.6]: # ... the swings ...
		for z in [-1.1, 1.1]: out.bar(place * Vector3(x, 0, z), place * Vector3(x, 2.6, 0), 0.10, World.lit(Color("3a86d8"), 0.14))
	out.bar(place * Vector3(2.0, 2.6, 0), place * Vector3(6.6, 2.6, 0), 0.10, World.lit(Color("3a86d8"), 0.14))
	for k in 3:
		var swing: float = [0.5, -0.35, 0.1][k]
		var seat := Vector3(3.0 + k * 1.3, 2.6 - 2.05 * cos(swing), 2.05 * sin(swing))
		for e in [-0.2, 0.2]: out.bar(place * Vector3(seat.x + e, 2.6, 0), place * (seat + Vector3(e, 0, 0)), 0.025, Color("9aa0a4"))
		w.box(place, seat, Vector3(0.46, 0.05, 0.2), World.lit(Color("d2352c"), 0.2))
	var tan := World.lit(Color("e8b04a"), 0.18) # ... and the giraffe: rungs all the way up.
	w.box(place, Vector3(-1.2, 1.0, 3.2), Vector3(1.9, 0.75, 0.6), tan)
	for x in [-2.0, -0.4]: for z in [3.0, 3.4]: out.bar(place * Vector3(x, 0, z), place * Vector3(x, 1.1, z), 0.14, tan)
	for z in [3.0, 3.4]: out.bar(place * Vector3(-0.5, 1.5, z), place * Vector3(0.5, 3.4, z), 0.14, tan)
	for k in 6: out.bar(place * Vector3(-0.38 + k * 0.17, 1.72 + k * 0.32, 2.95), place * Vector3(-0.38 + k * 0.17, 1.72 + k * 0.32, 3.45), 0.07, WOOD)
	w.box(place, Vector3(0.75, 3.35, 3.2), Vector3(0.8, 0.36, 0.42), tan)
	_lamp(place * Vector3(8.2, 0, 5.4))
	_lamp(place * Vector3(-8.2, 0, 5.4))
	w.commit("Playground", 240.0)
	_visitors(place, [Vector3(1.2, 0.4, 5.2), Vector3(2.0, -0.5, 5.4), Vector3(-6.6, 1.2, 3.0)], ["stand_f_phone", "stand_m_relaxed"])

# --- the pond -------------------------------------------------------------------------------------------------------------

func _on_pond(angle: float, r: float, up := 0.0) -> Vector3: return Vector3(POND.x + cos(angle) * POND_R.x * r, up, POND.y + sin(angle) * POND_R.y * r)

func pond() -> void:
	var water := w.batch("water")
	var out := w.batch("plain")
	const N := 40
	for k in N:
		var a := TAU * k / N
		var b := TAU * (k + 1) / N
		water.triangle(_on_pond(0, 0, 0.03), _on_pond(a, 0.97, 0.03), _on_pond(b, 0.97, 0.03), Vector3.UP, Color(0.94, 0.86, 0.80)) # See the shader: what is missing from white, glows.
		out.quad(_on_pond(a, 0.95, 0.02), _on_pond(b, 0.95, 0.02), _on_pond(b, 1.0, 0.16), _on_pond(a, 1.0, 0.16), Vector3.UP, Color("8a8272"))
		out.quad(_on_pond(a, 1.0, 0.16), _on_pond(b, 1.0, 0.16), _on_pond(b, 1.05, 0.0), _on_pond(a, 1.05, 0.0), Vector3.UP, Color("6f6a5c"))
	var walk := []
	for k in 41: walk.append(_on_pond(TAU * k / 40.0, 1.0) + (_on_pond(TAU * k / 40.0, 1.0) - _on_pond(0, 0)).normalized() * 2.6)
	_ribbon(walk, 1.9)
	for k in 46: # Reeds, in clumps.
		var angle: float = [0.5, 2.5, 3.5, 5.6][k % 4] + w.rng.randf_range(-0.22, 0.22)
		var p := _on_pond(angle, w.rng.randf_range(0.86, 0.96))
		var tip := p + Vector3(w.rng.randf_range(-0.25, 0.25), w.rng.randf_range(1.0, 1.7), w.rng.randf_range(-0.25, 0.25))
		out.bar(p, tip, 0.035, World.lit(Color("6f8a3c"), 0.12))
		if k % 2: out.bar(p.lerp(tip, 0.78), tip, 0.09, Color("5a3a20"))
	for k in 14: # Water lilies.
		var p := _on_pond(float([1.3, 4.4][k % 2]) + w.rng.randf_range(-0.4, 0.4), w.rng.randf_range(0.55, 0.85), 0.05)
		w.disc(p, w.rng.randf_range(0.28, 0.46), World.lit(Color("4f8a46"), 0.14), 9)
		if k % 3 == 0: w.ball(p + Vector3.UP * 0.05, Vector3(0.12, 0.10, 0.12), World.lit(Color("f4d8e4"), 0.4), 7, 4)
	# The island belongs to the ducks. Their house has a house number.
	var isle := Transform3D(Basis.IDENTITY, Vector3(ISLE.x, 0, ISLE.y))
	w.ball(isle.origin - Vector3.UP * 0.1, Vector3(4.4, 0.7, 3.2), World.lit(Color("52703a"), 0.08), 16, 4, 0.0, 0.5)
	w.box(isle, Vector3(-1.2, 0.45, 1.2), Vector3(1.5, 0.95, 1.1), World.lit(Color("b5432f"), 0.16))
	for side in [-1.0, 1.0]: out.quad(isle * Vector3(-2.15, 1.35, 1.2 + side * 0.75), isle * Vector3(-0.25, 1.35, 1.2 + side * 0.75), isle * Vector3(-0.25, 1.95, 1.2), isle * Vector3(-2.15, 1.95, 1.2), Vector3(0, 1, side), Color("4a3a30"))
	for x in [-1.95, -0.45]: out.triangle(isle * Vector3(x, 1.4, 0.65), isle * Vector3(x, 1.4, 1.75), isle * Vector3(x, 1.9, 1.2), Vector3(signf(x + 1.2), 0, 0), World.lit(Color("b5432f"), 0.16))
	w.box(isle, Vector3(-1.2, 0.45, 1.77), Vector3(0.45, 0.6, 0.03), World.lit(Color("ffd894"), 0.8))
	for k in 5: _lamp(_on_pond(0.9 + k * 1.25, 1.0) + (_on_pond(0.9 + k * 1.25, 1.0) - _on_pond(0, 0)).normalized() * 4.2)
	w.commit("Duck pond", 260.0)

func pond_life() -> void:
	w.trees("plane", [Vector3(ISLE.x + 1.6, 0.3, ISLE.y - 0.8)] as Array[Vector3], 300.0)
	var bushes: Array[Vector3] = []
	for k in 9:
		var p := _on_pond(0.2 + k * 0.7, 1.0)
		bushes.append(p + (p - _on_pond(0, 0)).normalized() * 5.6)
	w.trees("bush", bushes, 200.0)
	var s := w.by(-478.0, 391.0)
	var place := w.beside(ROUND, s, 7.6)
	_sign(place, "ENTEN HABEN", "VORFAHRT", 2.6, 0.45)
	for k in 3:
		var angle := 1.1 + k * 0.75
		var p := _on_pond(angle, 1.0)
		var out_to := (p - _on_pond(0, 0)).normalized()
		_bench(World.stand(p.x + out_to.x * 4.1, 0, p.z + out_to.z * 4.1, -out_to), 0, 0)
	w.commit("Pond signs", 200.0)
	var bread := _on_pond(1.75, 1.0)
	var to_water := (_on_pond(0, 0) - bread).normalized()
	_visitors(World.stand(bread.x - to_water.x * 1.3, 0, bread.z - to_water.z * 1.3, to_water), [Vector3(-1.6, 0.3, 0), Vector3(-0.8, -0.2, 0.1), Vector3(1.9, 0.1, 0.0)], ["stand_f_drink", "stand_m_drink"])
	w.life.zoo.ducks(Vector3(POND.x, 0.03, POND.y), POND_R, Vector3(ISLE.x, 0, ISLE.y))

# --- outside the first bend: the roundabout ------------------------------------------------------------------------------------

func carousel() -> void:
	var place := at("carousel")
	_pool(place.origin, 13.0, GRAVEL, 0.55)
	w.column(place.origin, 6.0, 6.0, 0.34, World.lit(Color("b5432f"), 0.25), 24)
	w.disc(place.origin + Vector3.UP * 0.34, 6.0, World.lit(Color("caa56a"), 0.22), 24)
	w.halo(place * Vector3(0, 3.4, 0), World.LAMP, 8.0)
	_sign(place * Transform3D(Basis.IDENTITY, Vector3(6.8, 0, 7.4)), "KARUSSELL", "OHNE WINDSCHATTEN", 2.5, 0.3)
	_bench(place, -7.6, 3.4, 1.2)
	w.commit("Roundabout", 320.0)
	_visitors(place, [Vector3(-4.6, 2.5, 6.0), Vector3(-3.8, 2.9, 6.3), Vector3(3.2, -2.7, 6.6), Vector3(4.0, -2.4, 6.2)], ["stand_f_phone", "stand_m_relaxed"])
	w.life.zoo.roundabout(place * Transform3D(Basis.IDENTITY, Vector3.UP * 0.34))

## Somebody heavy walked through the flower bed.
func paw() -> void:
	var place := at("paw")
	var slope := place * Transform3D(Basis(Vector3.RIGHT, 0.34), Vector3(0, 1.25, 0))
	var out := w.batch("plain")
	var patch := func(x: float, z: float, rx: float, rz: float, up: float, color: Color) -> void:
		for k in 20:
			var spot := func(a: float) -> Vector3: return slope * Vector3(x + cos(a) * rx, up, z + sin(a) * rz)
			out.triangle(slope * Vector3(x, up, z), spot.call(TAU * k / 20.0), spot.call(TAU * (k + 1) / 20.0), slope.basis.y, color)
	patch.call(0.0, 0.0, 5.0, 3.9, 0.0, World.lit(Color("56783c"), 0.10))
	for k in 20:
		var rim := func(a: float) -> Vector3: return slope * Vector3(cos(a) * 5.0, 0.0, sin(a) * 3.9)
		var a: Vector3 = rim.call(TAU * k / 20.0)
		var b: Vector3 = rim.call(TAU * (k + 1) / 20.0)
		out.quad(a, b, Vector3(b.x, -0.1, b.z), Vector3(a.x, -0.1, a.z), a - place.origin, Color("445f30"))
	for item in [[0.0, 0.95, 1.9, 1.35], [-2.35, -0.55, 0.62, 0.80], [-0.85, -1.65, 0.66, 0.90], [0.85, -1.65, 0.66, 0.90], [2.35, -0.55, 0.62, 0.80]]:
		patch.call(item[0], item[1], item[2], item[3], 0.03, World.lit(Color("7a2f22"), 0.14))
		for k in int(item[2] * item[3] * 120.0):
			var spot := Vector2.from_angle(w.rng.randf() * TAU) * sqrt(w.rng.randf()) * 0.95
			_flower(out, slope * Vector3(item[0] + spot.x * item[2], 0.07, item[1] + spot.y * item[3]), [Color("f0503f"), Color("f4c62f"), Color("f08a2c")][k % 3])
	for x in [-4.0, 4.0]: _lamp(place * Vector3(x, 0, 4.6), 0.6)
	w.commit("Paw print", 240.0)

# --- past the elephants ----------------------------------------------------------------------------------------------------------

func monkeys() -> void:
	var place: Transform3D = works._pen(spots.monkeys[0], -1.0, 18.0, Color("8a7a58"), 14.0)
	_rocks(place, [[-3.6, -2.4, 3.2, 2.0], [0.4, -2.8, 3.8, 3.6], [4.2, -2.2, 3.0, 2.2], [1.8, 0.4, 2.2, 1.2], [-1.6, 0.6, 1.8, 0.9]], Color("a89878"), 0.17)
	var out := w.batch("plain")
	out.bar(place * Vector3(-6.6, 0, -1.0), place * Vector3(-6.2, 5.2, -1.0), 0.26, WOOD) # Trees without leaves, and a rope with a tyre.
	out.bar(place * Vector3(6.9, 0, -1.6), place * Vector3(6.4, 5.0, -1.4), 0.26, WOOD)
	out.bar(place * Vector3(-6.3, 3.6, -1.0), place * Vector3(-4.6, 4.6, -0.6), 0.14, WOOD)
	out.bar(place * Vector3(6.6, 3.4, -1.5), place * Vector3(5.0, 4.3, -0.9), 0.14, WOOD)
	for k in 10:
		var hang := func(t: float) -> Vector3: return place * Vector3(lerpf(-6.2, 6.4, t), 5.0 - 1.1 * sin(PI * t), lerpf(-1.0, -1.4, t))
		out.bar(hang.call(k / 10.0), hang.call((k + 1) / 10.0), 0.06, Color("b59a66"))
	out.bar(place * Vector3(-4.6, 4.6, -0.6), place * Vector3(-4.6, 2.0, -0.6), 0.05, Color("b59a66"))
	for k in 10:
		var tyre := func(a: float) -> Vector3: return place * Vector3(-4.6 + cos(a) * 0.42, 1.6 + sin(a) * 0.42, -0.6)
		out.bar(tyre.call(TAU * k / 10.0), tyre.call(TAU * (k + 1) / 10.0), 0.18, Color("26282a"))
	_sign(place * Transform3D(Basis.IDENTITY, Vector3(-7.2, 0, 8.1)), "AFFEN", "BITTE NICHT NACHMACHEN", 2.4, -0.35)
	w.commit("Monkey rock", 260.0)
	var apes: Array[Transform3D] = []
	for item in [[0.4, 3.52, -2.6, 0.1], [-0.9, 2.75, -1.3, 0.5], [2.2, 2.55, -1.5, -0.5], [-3.6, 1.95, -2.2, 0.3], [4.2, 2.15, -2.0, -0.3], [1.9, 1.16, 0.5, 0.0], [-1.6, 0.86, 0.7, 0.8], [-4.6, 1.95, -0.6, 0.4]]:
		apes.append(place * Transform3D(Basis(Vector3.UP, item[3]).scaled(Vector3.ONE * (1.25 if apes.size() != 6 else 0.8)), Vector3(item[0], item[1], item[2])))
	w.scatter(_mesh("monkey.glb"), apes, "Monkeys", 200.0)
	_visitors(place, [Vector3(1.0, PI, 8.6), Vector3(1.8, PI - 0.3, 8.7)], ["stand_f_phone", "stand_m_relaxed"])

func _mesh(file: String, part := "Paint") -> Mesh:
	var source := (load(w.FOLDER + file) as PackedScene).instantiate()
	var mesh: Mesh = (source.get_node(part) as MeshInstance3D).mesh.duplicate()
	mesh.surface_set_material(0, w.paint("plain"))
	source.free()
	return mesh

## Tables under strings of lamps.
func terrace() -> void:
	var place := at("terrace")
	w.box(place, Vector3(0, -0.1, 0.4), Vector3(20, 0.13, 10.4), World.lit(Color("8d7a60"), 0.14))
	var bar := place * Transform3D(Basis.IDENTITY, Vector3(0, 0, -3.2))
	works._kiosk(bar, 7.4, World.lit(Color("7a3b22"), 0.06), Color("e0a526"))
	w._panel(bar * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 1.3)), Vector2(7.2, 1.15), World.lit(Color("7a3b22"), 0.45), [["ZUM DURSTIGEN KAMEL", 0.66, 150, w.SAIRA, World.YELLOW], ["EIN BUCKEL HELLES, BITTE", 0.22, 60, w.SAIRA]])
	var out := w.batch("plain")
	var posts := [Vector3(-9.4, 0, 5.0), Vector3(-3.1, 0, 5.2), Vector3(3.1, 0, 5.2), Vector3(9.4, 0, 5.0)]
	for p in posts: out.bar(place * p, place * (p + Vector3.UP * 3.4), 0.10, WOOD)
	for i in posts.size():
		for to in [posts[i] + Vector3.UP * 3.35] if i == 0 else [posts[i - 1] + Vector3.UP * 3.35, Vector3([-3.6, -1.2, 1.2, 3.6][i], 2.9, -3.2)]:
			for k in 8:
				var wire := func(t: float) -> Vector3: return place * ((posts[i] + Vector3.UP * 3.35).lerp(to, t) - Vector3.UP * 0.5 * sin(PI * t))
				if (posts[i] + Vector3.UP * 3.35).distance_to(to) < 0.1: continue
				out.bar(wire.call(k / 8.0), wire.call((k + 1) / 8.0), 0.02, Color("20242a"))
				w.box(Transform3D(Basis.IDENTITY, wire.call((k + 0.5) / 8.0)), Vector3(0, -0.14, 0), Vector3(0.11, 0.13, 0.11), World.lit([Color("ffd27a"), Color("ff9a5a"), Color("ffe9b8")][k % 3]))
	for i in 5:
		var x := -7.4 + i * 3.7
		works._table(place, x, 1.6 + 0.9 * (i % 2))
		if i % 2 == 0: # A parasol at night: habit.
			w.column(place * Vector3(x, 0.1, 1.6), 0.03, 0.03, 2.3, Color("c9ccce"), 5)
			for k in 8: out.triangle(place * Vector3(x, 2.75, 1.6), place * (Vector3(x, 2.25, 1.6) + Vector3(1.35, 0, 0).rotated(Vector3.UP, TAU * k / 8.0)), place * (Vector3(x, 2.25, 1.6) + Vector3(1.35, 0, 0).rotated(Vector3.UP, TAU * (k + 1) / 8.0)), Vector3.UP, World.lit(Color("e0a526") if k % 2 else Color("f6efdf"), 0.2))
	w.commit("Camel terrace", 260.0)
	_visitors(place, [Vector3(-8.0, 0.9, 1.9), Vector3(-6.9, -1.2, 2.2), Vector3(-4.2, 1.4, 2.6), Vector3(-0.6, 0.8, 1.9), Vector3(0.6, -0.9, 1.3), Vector3(4.2, -1.3, 2.8), Vector3(7.9, -0.8, 2.0), Vector3(1.4, PI, -0.4)], ["stand_f_drink", "stand_m_drink"])

func stalls() -> void:
	var place := at("popcorn")
	works._kiosk(place, 4.6, World.lit(Color("d2352c"), 0.08), Color("d2352c"))
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 1.3)), Vector2(4.6, 1.1), World.lit(Color("e0609a"), 0.45), [["ZUCKERWATTE", 0.66, 120, w.SAIRA], ["UND POPCORN", 0.24, 62, w.SAIRA, Color("5a1030")]])
	for k in 7: # Candy floss in a rack.
		var p := place * Vector3(-1.8 + k * 0.6, 1.14, 1.35)
		w.batch("plain").bar(p, p + Vector3.UP * 0.35, 0.02, Color("f4efe4"))
		w.ball(p + Vector3.UP * 0.5, Vector3(0.17, 0.22, 0.17), World.lit(Color("f7a8cc") if k % 2 else Color("bfe2f4"), 0.35), 8, 5)
	var cart := at("balloons")
	w.box(cart, Vector3(0, 0.45, 0), Vector3(1.5, 0.6, 0.8), World.lit(Color("e8b52e"), 0.16))
	for x in [-0.5, 0.5]: w.column(cart * Vector3(x, 0.02, 0.45), 0.28, 0.28, 0.05, Color("2b2d33"), 10)
	_balloons(cart.origin, 18, 2.0)
	_lamp(cart * Vector3(1.5, 0, 0.6))
	w.commit("Zoo stalls", 260.0)
	_visitors(place, [Vector3(-1.0, PI, 2.6), Vector3(0.4, PI, 2.7)], ["stand_f_talk", "stand_m_relaxed"])
	_visitors(cart, [Vector3(-1.1, 0.2, 0.3), Vector3(0.5, 2.9, 1.7)], ["stand_m_relaxed", "stand_f_phone"])

# --- the second bend --------------------------------------------------------------------------------------------------------------

## A glass house full of palms, at the end of the straight. It is warm in there.
func palm_house() -> void:
	var out := w.batch("plain")
	const LONG := 22.0
	const R := 5.6
	w.box(palms, Vector3(0, -0.1, 0), Vector3(LONG + 2.0, 0.5, R * 2.0 + 1.4), World.lit(Color("a89878"), 0.12))
	for i in 11:
		var x0 := -LONG * 0.5 + i * LONG / 11.0
		var x1 := x0 + LONG / 11.0
		for k in 8:
			var p := func(x: float, a: float) -> Vector3: return palms * Vector3(x, 0.4 + 2.0 * minf(1.0, sin(a) * 4.0) + sin(a) * R * 0.85, cos(a) * R)
			var a0 := PI * k / 8.0
			var a1 := PI * (k + 1) / 8.0
			var shade := 0.34 + 0.16 * absf(sin(i * 2.7 + k * 1.9))
			out.quad(p.call(x0, a0), p.call(x1, a0), p.call(x1, a1), p.call(x0, a1), palms.basis * Vector3(0, sin((a0 + a1) * 0.5), cos((a0 + a1) * 0.5)), World.lit(Color("8fc08a").lerp(Color("f4e0a0"), 0.35 + 0.3 * sin(i * 1.3 + k)), shade))
			out.bar(p.call(x0, a0), p.call(x0, a1), 0.13, Color("e8e6da"))
			if i == 10: out.bar(p.call(x1, a0), p.call(x1, a1), 0.13, Color("e8e6da"))
			if k > 0: out.bar(p.call(x0, a0) + Vector3.UP * 0.02, p.call(x1, a0) + Vector3.UP * 0.02, 0.08, Color("e8e6da"))
	for side in [-1.0, 1.0]: # The ends: a fan of glass.
		for k in 8:
			var rim := func(a: float) -> Vector3: return palms * Vector3(side * LONG * 0.5, 0.4 + 2.0 * minf(1.0, sin(a) * 4.0) + sin(a) * R * 0.85, cos(a) * R)
			out.triangle(palms * Vector3(side * LONG * 0.5, 0.4, 0), rim.call(PI * k / 8.0), rim.call(PI * (k + 1) / 8.0), palms.basis.x * side, World.lit(Color("a8d09a"), 0.34))
	w.box(palms, Vector3(0, 0, R + 0.5), Vector3(4.6, 4.2, 1.6), World.lit(Color("e8e6da"), 0.16)) # A porch in the middle.
	w.box(palms, Vector3(0, 0.1, R + 1.32), Vector3(2.4, 2.7, 0.06), World.lit(Color("ffe2a4"), 0.7))
	w._panel(palms * Transform3D(Basis.IDENTITY, Vector3(0, 3.1, R + 1.36)), Vector2(4.4, 0.95), World.lit(Color("1d5b3e"), 0.5), [["TROPENHAUS", 0.47, 130, w.SAIRA]])
	for x in [-9.0, -5.4, 5.2, 8.8]: _palm(palms * Vector3(x, 0, R + 2.6 + absf(x) * 0.1), 4.4 + absf(x) * 0.12)
	for x in [-7.0, 7.0]: _bed(palms * Vector3(x, 0, R + 4.6), Vector2(1.2, 3.0), [Color("f4c62f"), Color("e8473f"), Color("f4efe4")], 70)
	w.halo(palms * Vector3(0, 3.2, R + 1.8), Color("d8f0b0"), 8.0)
	_ribbon([palms * Vector3(0, 0, R + 1.4), palms * Vector3(0, 0, R + 9.0), palms * Vector3(2.0, 0, R + 16.0)], 2.6)
	w.commit("Tropenhaus", 420.0)

## Roses in rings, and benches to sit and smell them.
func roses() -> void:
	var place := at("roses")
	_pool(place.origin, 6.2, GRAVEL, 0.30)
	for k in 8:
		var turn := place * Transform3D(Basis(Vector3.UP, TAU * (k + 0.5) / 8.0), Vector3.ZERO)
		_bed(turn * Vector3(0, 0, 3.6), Vector2(1.15, 0.75), [[Color("d9304a"), Color("f2b0c0")], [Color("f4efe4"), Color("f4d070")]][k % 2], 30, turn.basis)
		if k % 2: _bench(place * Transform3D(Basis(Vector3.UP, TAU * k / 8.0), Vector3.ZERO), 0, 5.6, PI)
	var out := w.batch("plain")
	for k in 6: # A small pavilion of trellis in the middle.
		var a := place.origin + Vector3(cos(TAU * k / 6.0), 0, sin(TAU * k / 6.0)) * 1.4
		var b := place.origin + Vector3(cos(TAU * (k + 1) / 6.0), 0, sin(TAU * (k + 1) / 6.0)) * 1.4
		out.bar(a, a + Vector3.UP * 2.3, 0.10, World.lit(Color("f4efe4"), 0.16))
		out.bar(a + Vector3.UP * 2.3, b + Vector3.UP * 2.3, 0.10, World.lit(Color("f4efe4"), 0.16))
		out.bar(a + Vector3.UP * 2.3, place.origin + Vector3.UP * 3.3, 0.08, World.lit(Color("f4efe4"), 0.16))
		for j in 5: _flower(out, (a + Vector3.UP * 2.35).lerp(place.origin + Vector3.UP * 3.35, j / 5.0), Color("d9304a"))
	w.halo(place.origin + Vector3.UP * 2.2, World.LAMP, 4.0)
	w.commit("Roses", 220.0)
	_visitors(place, [Vector3(-2.0, 0.6, 2.0), Vector3(-1.3, -0.9, 2.2)], ["stand_f_talk", "stand_m_relaxed"])

func pretzels() -> void:
	var place := at("pretzels")
	works._kiosk(place, 4.4, World.lit(Color("2f5f9a"), 0.07), Color("2f5f9a"))
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 1.3)), Vector2(4.2, 0.95), World.lit(Color("f3e6c0"), 0.45), [["BREZELN", 0.47, 150, w.SAIRA, Color("5a2f16")]])
	var out := w.batch("plain")
	var loop := func(t: float) -> Vector3: return place * Vector3((3.3 - 0.4 * t * t) * sin(t) * 0.42, 4.75 + (2.5 - 0.3 * t * t) * cos(t) * 0.36, 0.6 + 0.10 * sin(t * 2.0)) # One line, as the baker does it.
	for k in 36: out.bar(loop.call(-4.0 + k * 8.0 / 36.0), loop.call(-4.0 + (k + 1) * 8.0 / 36.0), 0.24, World.lit(Color("a8602a").darkened(0.08 * (k % 2)), 0.3))
	w.commit("Pretzels", 260.0)
	_visitors(place, [Vector3(-0.7, PI, 2.6), Vector3(0.5, PI, 2.8)], ["stand_f_relaxed", "stand_m_relaxed"])

## Nobody has found the way out yet.
func maze() -> void:
	var place := at("maze")
	var out := w.batch("plain")
	w.box(place, Vector3(0, -0.1, 0), Vector3(16.4, 0.12, 16.4), World.lit(GRAVEL, 0.10))
	var green := func() -> Color: return World.lit(Color("46682f").darkened(w.rng.randf() * 0.16), 0.07)
	for item in [[7.6, 0], [5.2, 2], [2.8, 1]]:
		var r: float = item[0]
		for side in 4:
			var wall := place * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.ZERO)
			if side == item[1]: # The opening.
				for e in [-1.0, 1.0]: out.block(wall * Transform3D(Basis.IDENTITY, Vector3(e * (r * 0.5 + 0.55), 0, r)), Vector3(r - 1.1, 1.35, 0.7), green.call())
			else: out.block(wall * Transform3D(Basis.IDENTITY, Vector3(0, 0, r)), Vector3(r * 2.0 + 0.7, 1.35, 0.7), green.call())
	for item in [[-4.0, 6.4, 0.0], [6.4, -3.4, 1.0], [1.6, -6.4, 0.0], [-4.0, 1.0, 1.0]]: out.block(place * Transform3D(Basis(Vector3.UP, item[2] * PI * 0.5), Vector3(item[0], 0, item[1])), Vector3(1.9, 1.3, 0.6), green.call())
	w.box(place, Vector3.ZERO, Vector3(1.0, 1.0, 1.0), World.lit(Color("b8ae98"), 0.14))
	w.ball(place * Vector3(0, 1.45, 0), Vector3.ONE * 0.45, World.lit(World.YELLOW, 0.5), 12, 8)
	w.halo(place * Vector3(0, 1.6, 0), World.LAMP, 3.0)
	_sign(place * Transform3D(Basis.IDENTITY, Vector3(5.6, 0, 9.4)), "IRRGARTEN", "AUSGANG: VIEL GLÜCK", 2.5, 0.3)
	w.commit("Maze", 240.0)
	_visitors(place, [Vector3(-6.2, 2.0, 3.0), Vector3(3.9, -1.0, -3.6), Vector3(4.2, 2.6, 4.1), Vector3(-1.6, 0.4, -4.0)], ["stand_f_phone", "stand_m_relaxed"])

# --- the long straight: zebras, ponies ------------------------------------------------------------------------------------------------

func zebras() -> void:
	var place: Transform3D = works._pen(spots.zebras[0], -1.0, 20.0, Color("8d7c4c"), 14.0)
	_rocks(place, [[7.4, -4.6, 1.8, 1.1], [8.6, -3.2, 1.2, 0.7]], Color("a89878"))
	var out := w.batch("plain")
	out.bar(place * Vector3(-7.6, 0, -4.2), place * Vector3(-7.2, 3.0, -4.0), 0.24, WOOD) # An acacia, flat on top.
	w.ball(place * Vector3(-7.1, 3.5, -4.0), Vector3(3.0, 0.7, 2.4), World.lit(Color("5f7a3a"), 0.07), 12, 5)
	w.box(place, Vector3(1.0, 0.0, -6.0), Vector3(3.6, 1.0, 0.9), WOOD) # Hay.
	w.ball(place * Vector3(1.0, 1.0, -6.0), Vector3(1.8, 0.45, 0.5), World.lit(Color("d2b25a"), 0.10), 10, 4, 0.0, 0.5)
	_sign(place * Transform3D(Basis.IDENTITY, Vector3(-8.4, 0, 8.1)), "ZEBRASTREIFEN", "NUR IM TRAB ÜBERQUEREN", 2.7, -0.35)
	w.commit("Zebras", 240.0)
	var herd: Array[Transform3D] = []
	for item in [[-4.2, 1.2, 1.2, 1.28], [-1.4, -1.6, 2.1, 1.22], [2.6, 0.8, 0.6, 1.30], [4.8, -2.4, -0.9, 1.24], [6.0, 2.2, 1.9, 0.92]]: herd.append(place * Transform3D(Basis(Vector3.UP, item[2]).scaled(Vector3.ONE * item[3]), Vector3(item[0], 0.06, item[1])))
	w.scatter(_mesh("zebra.glb"), herd, "Zebras", 220.0)

func _pony_sign() -> Transform3D: return at("ponies") * Transform3D(Basis(Vector3.UP, 0.62), Vector3(13.4, 0, 8.3))

## A meadow with eight ponies, a stable and a sign to prevent misunderstandings.
func ponies() -> void:
	var place := at("ponies")
	var out := w.batch("plain")
	w.box(place, Vector3(0, -0.1, 0), Vector3(40, 0.15, 15), World.lit(Color("66843e"), 0.10))
	for k in 21: # A fence of planks, all around.
		for z in [-7.5, 7.5]: w.box(place, Vector3(-20.0 + k * 2.0, 0, z), Vector3(0.14, 1.15, 0.14), World.lit(Color("d8cbb0"), 0.10))
	for k in range(1, 8):
		for x in [-20.0, 20.0]: w.box(place, Vector3(x, 0, -7.5 + k * 1.875), Vector3(0.14, 1.15, 0.14), World.lit(Color("d8cbb0"), 0.10))
	for y in [0.45, 0.90]:
		for z in [-7.5, 7.5]: w.box(place, Vector3(0, y, z), Vector3(40, 0.14, 0.06), World.lit(Color("d8cbb0"), 0.10))
		for x in [-20.0, 20.0]: w.box(place, Vector3(x, y, 0), Vector3(0.06, 0.14, 15), World.lit(Color("d8cbb0"), 0.10))
	var barn := place * Transform3D(Basis.IDENTITY, Vector3(-11.0, 0, -4.8)) # The stable, with the light on.
	w.box(barn, Vector3.ZERO, Vector3(8.0, 2.5, 4.0), World.lit(Color("8a3a2a"), 0.12))
	for k in 3:
		w.box(barn, Vector3(-2.6 + k * 2.6, 0.1, 2.0), Vector3(1.5, 1.9, 0.06), World.lit(Color("ffd894"), 0.62))
		w.box(barn, Vector3(-2.6 + k * 2.6, 0.1, 2.05), Vector3(1.5, 0.95, 0.06), World.lit(Color("d8cbb0"), 0.14))
	for side in [-1.0, 1.0]: out.quad(barn * Vector3(-4.4, 2.3, side * 2.6), barn * Vector3(4.4, 2.3, side * 2.6), barn * Vector3(4.4, 3.9, 0), barn * Vector3(-4.4, 3.9, 0), barn.basis * Vector3(0, 1.4, side), Color("5a463a"))
	for x in [-4.0, 4.0]: out.triangle(barn * Vector3(x, 2.5, -2.0), barn * Vector3(x, 2.5, 2.0), barn * Vector3(x, 3.8, 0), barn.basis.x * signf(x), World.lit(Color("8a3a2a"), 0.12))
	w.halo(barn * Vector3(0, 2.2, 2.8), World.LAMP, 4.0)
	_pool(barn * Vector3(0, 0, 4.0), 6.0, Color("66843e"), 0.45, 0.06)
	for item in [[6.0, -5.4], [7.3, -5.0], [6.7, -6.2]]: # Bales and a trough.
		w.box(place, Vector3(item[0], 0.05, item[1]), Vector3(1.1, 0.75, 0.8), World.lit(Color("d2b25a"), 0.10))
	w.box(place, Vector3(13.0, 0.05, -5.6), Vector3(2.6, 0.55, 0.8), Color("7d8488"))
	w.box(place, Vector3(13.0, 0.56, -5.6), Vector3(2.4, 0.03, 0.6), World.lit(Color("5a86a8"), 0.15))
	for item in [[3.2, 1.6], [-4.0, 3.2]]: # Two small jumps. Nobody has ever seen them used.
		for e in [-1.1, 1.1]: w.box(place, Vector3(item[0], 0.05, item[1] + e), Vector3(0.14, 0.8, 0.14), World.lit(Color("f4efe4"), 0.16))
		for k in 5: w.box(place, Vector3(item[0], 0.42, item[1] - 0.88 + k * 0.44), Vector3(0.09, 0.09, 0.44), World.lit(Color("d2352c") if k % 2 else Color("f4efe4"), 0.2))
	for x in [-15.0, 2.0, 17.0]:
		w.box(place, Vector3(x, 0, 6.9), Vector3(0.3, 0.35, 0.3), World.lit(World.LAMP))
		w.halo(place * Vector3(x, 0.6, 6.7), World.LAMP, 2.6)
		_pool(place * Vector3(x, 0, 3.4), 4.0, Color("66843e"), 0.40, 0.055)
	var board := _pony_sign()
	for x in [-1.35, 1.35]: w.box(board, Vector3(x, 0, -0.1), Vector3(0.16, 2.75, 0.16), WOOD)
	w._panel(board * Transform3D(Basis.IDENTITY, Vector3(0, 1.45, 0)), Vector2(3.5, 1.25), World.lit(Color("f3e6c0"), 0.46), [["Kein Ponyhof", 0.62, 130, w.SAIRA, Color("5a2f16")]])
	w.box(board, Vector3(0, 2.7, -0.02), Vector3(3.8, 0.12, 0.3), WOOD)
	w.box(board, Vector3(0, 0, 0.9), Vector3(0.3, 0.3, 0.3), World.lit(World.LAMP))
	w.halo(board * Vector3(0, 0.5, 0.9), World.LAMP, 2.4)
	w.commit("Pony meadow", 300.0)
	_visitors(place, [Vector3(4.2, PI, 8.5), Vector3(5.0, PI + 0.3, 8.6), Vector3(-9.0, PI, 8.5)], ["stand_f_talk", "stand_m_relaxed"])
	w.life.zoo.ponies(place)

# --- the last bend, and north ---------------------------------------------------------------------------------------------------------

func penguins() -> void:
	var place: Transform3D = works._pen(spots.penguins[0], -1.0, 20.0, Color("b8cad2"), 14.0)
	var water := w.batch("water")
	water.quad(place * Vector3(-9.2, 0.09, 1.2), place * Vector3(9.2, 0.09, 1.2), place * Vector3(9.2, 0.09, 6.4), place * Vector3(-9.2, 0.09, 6.4), Vector3.UP, Color(0.92, 0.55, 0.40))
	w.box(place, Vector3(0, 0, 1.1), Vector3(18.6, 0.28, 0.3), World.lit(Color("dfeef4"), 0.2))
	_rocks(place, [[-5.6, -3.4, 3.4, 2.2], [-1.4, -4.4, 3.6, 3.2], [3.4, -3.8, 3.2, 2.1], [7.0, -3.2, 2.4, 1.3], [-8.0, -1.4, 1.5, 0.8]], Color("dcecf4"), 0.30)
	for x in [-6.0, 0.0, 6.0]: w.halo(place * Vector3(x, 0.5, 3.8), Color("9adcf4"), 4.4)
	_sign(place * Transform3D(Basis.IDENTITY, Vector3(-8.2, 0, 8.1)), "PINGUINE", "ABENDGARDEROBE ERWÜNSCHT", 2.6, -0.4)
	w.commit("Penguins pool", 260.0)
	var birds: Array[Transform3D] = []
	for i in 9: birds.append(place * Transform3D(Basis(Vector3.UP, w.rng.randf_range(-0.5, 0.5)).scaled(Vector3.ONE * w.rng.randf_range(1.15, 1.4)), Vector3(-7.4 + i * 1.5 + w.rng.randf_range(-0.3, 0.3), 0.07, w.rng.randf_range(-0.3, 0.6)))) # In a row: who goes first?
	for item in [[-1.4, 3.15, -4.2, 0.1], [-5.4, 2.15, -3.2, 0.5], [3.4, 2.05, -3.6, -0.4], [-3.4, 1.3, -2.0, 0.2], [7.0, 1.25, -3.0, -0.6]]: birds.append(place * Transform3D(Basis(Vector3.UP, item[3]).scaled(Vector3.ONE * 1.3), Vector3(item[0], item[1], item[2])))
	w.scatter(_mesh("penguin.glb"), birds, "Penguins", 200.0)
	_visitors(place, [Vector3(3.0, PI, 8.5), Vector3(3.9, PI + 0.2, 8.6)], ["stand_f_phone", "stand_m_relaxed"])

func ice() -> void:
	var place := at("ice")
	works._kiosk(place, 4.4, World.lit(Color("bfe2f4"), 0.08), Color("3a86d8"))
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 1.3)), Vector2(3.4, 0.95), World.lit(Color("3a86d8"), 0.45), [["EIS", 0.47, 170, w.SAIRA]])
	for item in [[0.0, 0.0, Color("f7a8cc")], [-0.42, -0.2, Color("f4efe4")], [0.42, -0.2, Color("8a5a3a")]]: w.ball(place * Vector3(2.6 + item[0], 4.25 + item[1], 1.0), Vector3.ONE * 0.46, World.lit(item[2], 0.34), 10, 7) # A cornet of two metres.
	w.column(place * Vector3(2.6, 2.3, 1.0), 0.05, 0.62, 1.75, World.lit(Color("d9a45a"), 0.26), 10)
	works._table(place, -3.4, 1.8)
	var spot: Transform3D = at("flowers")
	_pool(spot.origin, 6.0, GRAVEL, 0.3)
	w.column(spot.origin, 2.6, 2.6, 0.45, World.lit(Color("b8ae98"), 0.12), 18) # A fountain with a seal of stone.
	w.batch("water").quad(spot * Vector3(-1.7, 0.42, -1.7), spot * Vector3(1.7, 0.42, -1.7), spot * Vector3(1.7, 0.42, 1.7), spot * Vector3(-1.7, 0.42, 1.7), Vector3.UP, Color(0.85, 0.72, 0.66))
	w.column(spot.origin, 0.5, 0.35, 1.3, World.lit(Color("b8ae98"), 0.2), 10)
	w.ball(spot * Vector3(0, 1.7, 0), Vector3(0.34, 0.62, 0.40), World.lit(Color("8f9498"), 0.2), 11, 7)
	w.ball(spot * Vector3(0, 2.35, 0.12), Vector3(0.24, 0.24, 0.30), World.lit(Color("8f9498"), 0.2), 10, 6)
	w.ball(spot * Vector3(0, 2.86, 0.22), Vector3.ONE * 0.27, func(_t: float, u: float) -> Color: return World.lit(Color("d2352c") if int(u * 10.0) % 2 else Color("f4efe4"), 0.4), 10, 7)
	for k in 6: _bed(spot * (Vector3(4.2, 0, 0).rotated(Vector3.UP, TAU * k / 6.0)), Vector2(1.0, 1.0), [[Color("e0609a"), Color("f4efe4")], [Color("f4c62f"), Color("f08a2c")]][k % 2], 34)
	w.halo(spot * Vector3(0, 2.4, 0.8), World.LAMP, 3.6)
	w.commit("Ice and a seal", 240.0)
	_visitors(place, [Vector3(-0.8, PI, 2.5), Vector3(-2.9, -0.8, 2.4), Vector3(0.5, PI, 2.7)], ["stand_f_drink", "stand_m_relaxed"])

## A cage like a crown, of around 1870.
func aviary() -> void:
	var place := at("aviary")
	var out := w.batch("plain")
	const R := 4.3
	w.column(place.origin, R + 0.3, R + 0.3, 0.7, World.lit(Color("b8ae98"), 0.12), 20)
	w.disc(place.origin + Vector3.UP * 0.7, R + 0.3, World.lit(Color("8a7a58"), 0.12), 20)
	for k in 40:
		var d := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 40.0)
		var foot := place.origin + d * R
		out.bar(foot + Vector3.UP * 0.7, foot + Vector3.UP * 4.0, 0.10 if k % 5 == 0 else 0.045, World.lit(Color("3f6b58"), 0.12))
		if k % 2 == 0:
			var last := foot + Vector3.UP * 4.0
			for j in range(1, 5):
				var t := j / 4.0
				var next := place.origin + d * R * (1.0 - t * t) + Vector3.UP * (4.0 + 2.6 * sin(t * PI * 0.5) + 0.5 * t)
				out.bar(last, next, 0.06, World.lit(Color("3f6b58"), 0.12))
				last = next
	for y in [2.3, 4.0]:
		for k in 20: out.bar(place.origin + Vector3(cos(TAU * k / 20.0), 0, sin(TAU * k / 20.0)) * R + Vector3.UP * y, place.origin + Vector3(cos(TAU * (k + 1) / 20.0), 0, sin(TAU * (k + 1) / 20.0)) * R + Vector3.UP * y, 0.11, World.lit(Color("c9a24a"), 0.25))
	w.ball(place * Vector3(0, 7.4, 0), Vector3.ONE * 0.3, World.lit(Color("e8c04a"), 0.6), 10, 7)
	out.bar(place * Vector3(0.3, 0.7, 0), place * Vector3(-0.2, 4.6, 0.2), 0.34, WOOD) # A dead tree, full of gossip.
	var birds := 0
	for item in [[1.4, 2.0, 2.6], [3.4, -2.3, 3.2], [2.5, -1.9, 2.3], [2.9, 1.2, 3.9], [3.9, 0.6, 5.0], [1.8, -0.4, 2.8]]:
		var from := place * Vector3(0.1, item[0], 0.1)
		var to := place * Vector3(item[1], item[2], 0.9 if birds % 2 else 1.9)
		out.bar(from, to, 0.12, WOOD)
		for t in [0.72, 0.98]:
			var p := from.lerp(to, t) + Vector3.UP * 0.2
			var tone: Color = [Color("e8382f"), Color("2f8fe0"), Color("3fb04e"), Color("f4c62f"), Color("f4efe4")][birds % 5]
			w.ball(p, Vector3(0.12, 0.20, 0.13), World.lit(tone, 0.34), 8, 5)
			w.ball(p + Vector3.UP * 0.24 + place.basis.z * 0.04, Vector3.ONE * 0.10, World.lit(tone, 0.34), 7, 5)
			out.bar(p + Vector3.UP * 0.25 + place.basis.z * 0.12, p + Vector3.UP * 0.16 + place.basis.z * 0.2, 0.06, World.lit(Color("2b2d33") if birds % 2 else Color("f08a2c"), 0.2))
			out.bar(p - Vector3.UP * 0.1, p - Vector3.UP * 0.55 - place.basis.z * 0.12, 0.08, World.lit(tone.darkened(0.25), 0.3))
			birds += 1
	w.halo(place * Vector3(0, 2.0, 0), World.LAMP, 6.0)
	_sign(place * Transform3D(Basis.IDENTITY, Vector3(-4.6, 0, 6.6)), "PAPAGEIEN", "HABEN ALLES GEHÖRT", 2.4, -0.35)
	w.commit("Aviary", 260.0)

## Animals that only come out at night. It is night, and they stay in.
func night_house() -> void:
	var place := at("night")
	w.box(place, Vector3(0, 0, -0.6), Vector3(16, 4.4, 7.0), World.lit(Color("4a4f5c"), 0.05))
	w.box(place, Vector3(0, 4.4, -0.6), Vector3(16.8, 0.4, 7.8), Color("2c3038"))
	var out := w.batch("plain")
	for k in 6:
		var x := -6.5 + k * 2.6
		if k == 3: # The door.
			w.box(place, Vector3(x, 0, 2.94), Vector3(1.5, 2.5, 0.06), World.lit(Color("5a6ad0"), 0.35))
			continue
		w.box(place, Vector3(x, 0.9, 2.92), Vector3(2.0, 2.0, 0.08), Color("8a8f9a"))
		w.box(place, Vector3(x, 1.0, 2.97), Vector3(1.8, 1.8, 0.05), World.lit(Color("0a0d1e"), 0.3))
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(0, 3.25, 2.98)), Vector2(7.4, 1.0), World.lit(Color("232a52"), 0.5), [["NACHTTIERHAUS", 0.60, 130, w.SAIRA, Color("cfd8ff")], ["BITTE LEISE SCHALTEN", 0.20, 52, w.SAIRA, World.YELLOW]])
	out.quad(place * Vector3(-8, 0.01, 7.6), place * Vector3(8, 0.01, 7.6), place * Vector3(8, 0.01, 2.9), place * Vector3(-8, 0.01, 2.9), Vector3.UP, World.lit(GRAVEL, 0.10))
	for x in [-5.2, 5.2]: _bench(place, x, 4.4)
	for x in [-8.4, 8.4]: _lamp(place * Vector3(x, 0, 6.0), 1.0)
	w.commit("Night house", 260.0)
	_visitors(place, [Vector3(-2.2, PI, 4.6), Vector3(3.6, PI, 4.9)], ["stand_m_relaxed", "stand_f_phone"])
	w.life.zoo.eyes(place)

## Rocks, a cave, a tyre and a ball, but nobody home. See berlin_city_bear.gd for where they are.
func empty_bears() -> void:
	var place: Transform3D = works._pen(spots.bears[0], 1.0, 20.0, Color("7a6a4a"), 14.0)
	_rocks(place, [[-5.4, -3.8, 3.6, 2.3], [0.0, -4.2, 4.2, 3.1], [5.4, -3.8, 3.4, 2.2]], Color("9a8a6c"))
	w.ball(place * Vector3(0.2, 0.2, -1.2), Vector3(1.3, 1.5, 0.6), Color("0c0a08"), 12, 6, 0.0, 0.5)
	w.ball(place * Vector3(4.4, 0.55, 2.4), Vector3.ONE * 0.5, func(_t: float, u: float) -> Color: return World.lit(Color("d2352c") if int(u * 12.0) % 2 else Color("3a86d8"), 0.16), 12, 8)
	w.batch("plain").bar(place * Vector3(-7.4, 0.2, 1.6), place * Vector3(-3.0, 0.45, 0.4), 0.5, WOOD)
	w.box(place, Vector3(-1.6, 0.05, 2.6), Vector3(1.6, 0.24, 0.8), Color("8d9498"))
	_sign(place * Transform3D(Basis.IDENTITY, Vector3(6.4, 0, 8.1)), "BÄREN", "ZURZEIT IN KREUZBERG", 3.0, 0.4)
	w._panel(place * Transform3D(Basis(Vector3.UP, 0.1), Vector3(-1.0, 0.45, 7.7)), Vector2(1.5, 0.6), World.lit(Color("f6f0d8"), 0.3), [["BIN ESSEN", 0.30, 60, w.SAIRA, Color("b3202c")]])
	w.commit("Empty bears", 240.0)
	_visitors(place, [Vector3(1.6, PI, 8.6), Vector3(2.4, PI - 0.2, 8.5)], ["stand_f_talk", "stand_m_relaxed"])

## The way out.
func far_gate() -> void:
	var pose := w.frame(ROUND, 689.0, 0.0, -w.Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	for side in [-1.0, 1.0]:
		w.box(pose, Vector3(side * 5.0, 0, 0), Vector3(1.3, 5.4, 1.3), World.flood(Color("9a5a40"), 1.0, 0.16))
		w.box(pose, Vector3(side * 5.0, 5.4, 0), Vector3(1.6, 0.3, 1.6), World.lit(SANDSTONE, 0.14))
		w.ball(pose * Vector3(side * 5.0, 6.1, 0), Vector3.ONE * 0.42, World.lit(World.LAMP, 0.85), 10, 7)
		w.halo(pose * Vector3(side * 5.0, 6.1, 0), World.LAMP, 3.0)
		for k in 9: w.batch("plain").bar(pose * Vector3(side * (5.9 + k * 0.4), 0, 0), pose * Vector3(side * (5.9 + k * 0.4), 2.0 + 0.5 * sin(PI * k / 8.0), 0), 0.07, IRON)
	w.box(pose, Vector3(0, 5.15, 0), Vector3(9.0, 0.3, 0.4), IRON)
	w._panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 5.3, 0.26)), Vector2(6.8, 1.35), World.lit(Color("1d5b3e"), 0.4), [["AUF WIEDERSEHEN", 0.84, 150, w.SAIRA, World.YELLOW], ["LÖWE GESEHEN? BITTE MELDEN", 0.28, 62, w.SAIRA]])
	w.commit("Far gate", 420.0)

const SANDSTONE := Color("cdb98e")
