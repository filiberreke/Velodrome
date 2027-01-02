extends Node3D
## The industrial estate of Villers Pratte: everybody who pays for a board in the stadium has a
## factory here, and Wielerprono its headquarters. Built piece by piece by ardennes_world.gd.
## A site looks at the road: +z towards it, x to the right of whoever stands in front.
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const Kit := preload("res://venues/roubaix/tour/tour_kit.gd")
const FOLDER := "res://assets/ardennes/"
const FONT := "res://assets/fonts/Saira-BlackItalic.ttf"
enum {PURSOET, PATATE, KOPWERK, PRAAT, PREDICTOR, BALLS, PAGE, LISTED, DISPLAY, DIRECTORY, NOTE, PARCEL}
enum {RUIN, RUIN_LOW, ARCHED, ROASTERY, YELLOW, TILES, GLASS, STEEL}
const SLOWEST := 38.0 ## Seconds for one sheet of paper.

var world: Node3D
var route: Ardennes
var from := 0.0 ## Station where the estate begins.
var rng := RandomNumberGenerator.new()
var clock := 0.0
var postman: Array[MeshInstance3D] = []
var clerk: Array[MeshInstance3D] = []
var snail: Node3D
var snail_home := Transform3D.IDENTITY
var percent: Label3D
var progress_bar: MeshInstance3D
var question: Label3D
var dishes: Array[Node3D] = []
const TOWER := Vector2(-155.0, -84.0) ## From the gate of the radio station: along the road, and away from it.
var beacon: MeshInstance3D
var smoke: Array[CPUParticles3D] = []
var potatoes: MultiMesh
var belt := [Vector3.ZERO, Vector3.ZERO]
var lift: Node3D
var lift_way := [Vector3.ZERO, Vector3.ZERO]
var passed := false
var pipe := Vector3.ZERO ## Where something orange runs into the river.

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.ardennes
	name = "ArdennesWorks"
	rng.seed = 2003
	from = route.span(Ardennes.FLAT, "works").from
	pipe = site(from + 352.0, 1.0) * Vector3(-4.0, -1.0, -36.0)

## What stands where, for ardennes_world._extras().
func places() -> Array:
	return [[from + 1.0, _entrance], [from + 60.0, _roastery], [from + 170.0, _fries], [from + 300.0, _lemonade], [from + 350.0, _glassworks], [from + 440.0, _street], [from + 480.0, _headquarters], [from + 585.0, _media]]

func site(s: float, side: float) -> Transform3D:
	var z: Vector3 = route.right(Ardennes.FLAT, s) * -side
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), route.at(Ardennes.FLAT, s))

# --- building blocks ----------------------------------------------------------------------------

static func sign_uv(row: int) -> Rect2: return Rect2(0.0008, row * 0.125 + 0.0008, 0.9984, 0.1234)
static func board_uv(index: int) -> Rect2: return Rect2((index % 2) * 0.5 + 0.001, (index / 2) / 6.0 + 0.001, 0.498, 1.0 / 6.0 - 0.002)
static func wall_uv(cell: int) -> Rect2: return Rect2((cell % 4) * 0.25 + 0.001, (cell / 4) * 0.5 + 0.002, 0.248, 0.496)

func _at(x: float, y: float, z: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(x, y, z))

## A flat picture; `pose` holds the middle of its lower edge.
func _flat(key: String, pose: Transform3D, size: Vector2, uv: Rect2, tint := Color.WHITE) -> void:
	var x := pose.basis.x * size.x * 0.5
	var y := pose.basis.y * size.y
	world.batch(key).quad(pose.origin - x, pose.origin + x, pose.origin + x + y, pose.origin - x + y, pose.basis.z, tint, uv)

func _board(pose: Transform3D, width: float, index: int, feet := 0.0) -> void:
	_flat("works_boards", pose, Vector2(width, width / 3.0), board_uv(index))
	var out: Kit.Batch = world.batch("plain")
	out.block(pose * _at(0, -0.12, -0.14), Vector3(width + 0.24, width / 3.0 + 0.24, 0.24), Color("30353a"))
	if feet > 0.0:
		for x in [-0.36, 0.36]: out.bar(pose * Vector3(x * width, -feet - 0.6, -0.2), pose * Vector3(x * width, 0.2, -0.2), 0.18, Color("5d666c"))

## Four walls of eight by eight metres of texture, cut off where the building ends.
func _walls(base: Transform3D, size: Vector3, cell: int, tall := 8.0, tint := Color.WHITE, hole := Vector2.ZERO) -> void:
	var out: Kit.Batch = world.batch("works_walls")
	var uv := wall_uv(cell)
	for turn in 4:
		var side := base * Transform3D(Basis(Vector3.UP, PI * 0.5 * turn), Vector3.ZERO)
		var wide := size.x if turn % 2 == 0 else size.z
		var away := (size.z if turn % 2 == 0 else size.x) * 0.5
		var parts := maxi(1, roundi(wide / 8.0))
		var each := wide / parts
		for i in parts:
			var x0 := -wide * 0.5 + i * each
			var floors := ceili(size.y / tall - 0.01)
			for k in floors:
				var y0 := k * tall
				var y1 := minf(y0 + tall, size.y)
				if turn == 0 and hole != Vector2.ZERO and k == 0 and x0 + each > hole.x + 0.1 and x0 < hole.y - 0.1: continue
				var share := (y1 - y0) / tall
				var piece := Rect2(uv.position.x, uv.end.y - uv.size.y * share, uv.size.x, uv.size.y * share)
				out.quad(side * Vector3(x0, y0, away), side * Vector3(x0 + each, y0, away), side * Vector3(x0 + each, y1, away), side * Vector3(x0, y1, away), side.basis.z, tint.darkened(0.05 * (turn % 2)), piece)
	# Down into the ground, for the land is never quite level.
	world.batch("plain").block(base * _at(0, -2.4, 0), Vector3(size.x + 0.1, 2.42, size.z + 0.1), Color("6d6a63"))

func _flat_roof(base: Transform3D, size: Vector3, tint: Color, rim := 0.5) -> void:
	var out: Kit.Batch = world.batch("plain")
	out.block(base * _at(0, size.y, 0), Vector3(size.x - 0.4, 0.06, size.z - 0.4), Color("6f7275"))
	for item in [[Vector3(0, size.y, size.z * 0.5), Vector3(size.x + 0.4, rim, 0.4)], [Vector3(0, size.y, -size.z * 0.5), Vector3(size.x + 0.4, rim, 0.4)], [Vector3(size.x * 0.5, size.y, 0), Vector3(0.4, rim, size.z + 0.4)], [Vector3(-size.x * 0.5, size.y, 0), Vector3(0.4, rim, size.z + 0.4)]]:
		out.block(base * Transform3D(Basis.IDENTITY, item[0]), item[1], tint)

## North lights: a slope of tiles, a wall of windows, and the next one.
func _saw_roof(base: Transform3D, size: Vector3, tint: Color, teeth: int, high := 3.4, broken := false) -> void:
	var out: Kit.Batch = world.batch("plain")
	var each := size.x / teeth
	for i in teeth:
		var x0 := -size.x * 0.5 + i * each
		var x1 := x0 + each
		var z := size.z * 0.5
		var up := size.y + high
		out.quad(base * Vector3(x0, size.y, z), base * Vector3(x1, up, z), base * Vector3(x1, up, -z), base * Vector3(x0, size.y, -z), base.basis * Vector3(-high, each, 0), tint.lightened(rng.randf() * 0.08))
		for k in roundi(size.z / 2.5):
			var a := z - k * 2.5 - 0.15
			var b := maxf(a - 2.2, -z)
			var pane := Color("8fa4ab") if not broken else (Color("15181a") if rng.randf() < 0.5 else Color("5f6b6c"))
			out.quad(base * Vector3(x1, size.y, a), base * Vector3(x1, size.y, b), base * Vector3(x1, up, b), base * Vector3(x1, up, a), base.basis.x, pane)
		for end in [z, -z]: out.triangle(base * Vector3(x0, size.y, end), base * Vector3(x1, size.y, end), base * Vector3(x1, up, end), base.basis.z * signf(end), tint.darkened(0.25))

func _gable_roof(base: Transform3D, size: Vector3, tint: Color, high: float) -> void:
	var out: Kit.Batch = world.batch("plain")
	var z := size.z * 0.5
	var x := size.x * 0.5
	for side in [1.0, -1.0]:
		out.quad(base * Vector3(-x - 0.4, size.y - 0.3, z * side * 1.05), base * Vector3(x + 0.4, size.y - 0.3, z * side * 1.05), base * Vector3(x + 0.4, size.y + high, 0), base * Vector3(-x - 0.4, size.y + high, 0), base.basis * Vector3(0, z, high * side), tint)
		out.triangle(base * Vector3(x * side, size.y, z), base * Vector3(x * side, size.y, -z), base * Vector3(x * side, size.y + high, 0), base.basis.x * side, Color("8f5a44"))

## Turned on a lathe: [[radius, height, colour], ...] from bottom to top.
func _lathe(pose: Transform3D, rings: Array, sides := 16, key := "plain") -> void:
	var out: Kit.Batch = world.batch(key)
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		var first := out.normals.size()
		for k in sides:
			var u := TAU * k / sides
			var w := TAU * (k + 1) / sides
			var outward := pose.basis * Vector3(cos((u + w) * 0.5) * (b[1] - a[1]), a[0] - b[0], sin((u + w) * 0.5) * (b[1] - a[1]))
			var p := [Vector3(cos(u) * a[0], a[1], sin(u) * a[0]), Vector3(cos(w) * a[0], a[1], sin(w) * a[0]), Vector3(cos(w) * b[0], b[1], sin(w) * b[0]), Vector3(cos(u) * b[0], b[1], sin(u) * b[0])]
			if b[0] < 0.01: out.triangle(pose * p[0], pose * p[1], pose * p[2], outward, b[2])
			elif a[0] < 0.01: out.triangle(pose * p[1], pose * p[2], pose * p[3], outward, b[2])
			else: out.quad(pose * p[0], pose * p[1], pose * p[2], pose * p[3], outward, b[2])
		# Round, not faceted.
		var slope := Vector2(b[1] - a[1], a[0] - b[0]).normalized()
		for n in range(first, out.normals.size()):
			var v := pose.affine_inverse() * out.vertices[n]
			var flat := Vector3(v.x, 0, v.z)
			if flat.length() > 0.02: out.normals[n] = (pose.basis * (flat.normalized() * slope.x + Vector3.UP * slope.y)).normalized()

func _ring(pose: Transform3D, radius: float, thick: float, tint: Color, sides := 28) -> void:
	var out: Kit.Batch = world.batch("plain")
	for k in sides:
		var a := TAU * k / sides
		var b := TAU * (k + 1) / sides
		out.bar(pose * Vector3(cos(a) * radius, 0, sin(a) * radius), pose * Vector3(cos(b) * radius, 0, sin(b) * radius), thick, tint)

func _chimney(foot: Transform3D, high: float, wide: float, tint: Color, band := Color("ded4bc")) -> void:
	_lathe(foot, [[wide * 1.25, -2.0, tint], [wide * 1.2, 1.2, tint.darkened(0.1)], [wide, 1.6, tint], [wide * 0.72, high - 1.6, tint], [wide * 0.84, high - 1.4, band], [wide * 0.84, high - 0.5, band], [wide * 0.70, high, tint], [wide * 0.5, high - 0.6, Color("1a1817")]], 14)

func _plume(place: Vector3, tint: Color, size: float, rise: Vector3, amount := 16) -> void:
	var cloud: CPUParticles3D = world.life._cloud("Plume", amount, 5.0, tint, size, rise, Vector3(0.4, 0.2, 0.4))
	cloud.position = place
	cloud.visibility_range_end = 420.0
	smoke.append(cloud)

## Concrete between the road and the front door, following the slope of the road.
func _yard(s0: float, s1: float, side: float, depth: float, tone := Color("aaa698")) -> void:
	var out: Kit.Batch = world.batch("plain")
	var s := s0
	while s < s1 - 0.1:
		var e := minf(s + 6.0, s1)
		var near := route.half_width(Ardennes.FLAT, s) + 2.3
		var l := near
		while l < depth - 0.1:
			var m := minf(l + 6.0, depth)
			var p := []
			for item in [[s, l], [e, l], [e, m], [s, m]]:
				var q := route.at(Ardennes.FLAT, item[0], side * item[1])
				q.y = route.roads[Ardennes.FLAT].y(item[0]) + 0.035
				p.append(q)
			out.quad(p[0], p[1], p[2], p[3], Vector3.UP, tone.lightened(rng.randf_range(-0.03, 0.05)))
			l = m
		s = e
	for k in int((s1 - s0) / 5.0) + 1:
		for l in [9.0, depth * 0.5]: world.keep_free(world.p2(route.at(Ardennes.FLAT, s0 + k * 5.0, side * l)))

func _text(pose: Transform3D, text: String, size: int, pixel: float, ink: Color, view := 160.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = load(FONT)
	label.font_size = size
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = ink
	label.double_sided = false
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.transform = pose
	label.visibility_range_end = view
	add_child(label)
	return label

func _staff(place: Transform3D, spots: Array, roles: Array) -> void:
	var group := {}
	for i in spots.size():
		var turn := rng.randf_range(-0.6, 0.6)
		Kit.Crowd.add_to_group(group, roles[i % roles.size()], place * Transform3D(Basis(Vector3.UP, turn), spots[i]), world.crowd.random_look(rng))
	world._emit(group)

func _lorry(pose: Transform3D, tint: Color, index := -1) -> void:
	var out: Kit.Batch = world.batch("plain")
	out.block(pose * _at(0, 1.05, -1.4), Vector3(2.5, 2.75, 7.6), tint)
	out.block(pose * _at(0, 0.55, 3.7), Vector3(2.4, 2.3, 2.0), tint.darkened(0.15))
	out.block(pose * _at(0, 1.75, 4.2), Vector3(2.2, 0.85, 1.06), Color("2c3a46"))
	out.block(pose * _at(0, 0.5, 0), Vector3(2.3, 0.5, 9.4), Color("26292c"))
	for z in [-4.2, -3.1, 3.4]:
		for x in [-1.05, 1.05]: _lathe(pose * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x + 0.16, 0.5, z)), [[0.0, 0.0, Color("15171a")], [0.5, 0.0, Color("15171a")], [0.5, 0.32, Color("1d2023")], [0.0, 0.32, Color("8b9094")]], 10)
	if index >= 0:
		for side in [-1.0, 1.0]: _flat("works_boards", pose * Transform3D(Basis(Vector3.UP, PI * 0.5 * side), Vector3(side * 1.27, 1.35, -1.4)), Vector2(6.0, 2.0), board_uv(index))

# --- the road through it ------------------------------------------------------------------------------

func _entrance() -> void:
	world.arch(Ardennes.FLAT, from + 9.0, 3, 3, 0.0, false, "works_signs")
	var pose := site(from + 31.0, 1.0)
	pose = pose * Transform3D(Basis(Vector3.UP, 0.5), Vector3(0, 2.2, -8.4))
	_board(pose, 5.4, DIRECTORY, 2.2)
	world.commit("Estate gate", 420.0)

## The street of Wielerprono: the logo wherever you look.
func _street() -> void:
	var s := from + 452.0
	var k := 0
	while s < from + 690.0:
		for side in [-1.0, 1.0]:
			var pose := site(s + 5.0 * (0.5 + side * 0.5), side)
			var half := route.half_width(Ardennes.FLAT, s)
			pose = pose * _at(0, 0.32, -(half + 0.5))
			if side < 0.0 and s > from + 520.0 and s < from + 575.0: continue # Leave the view free.
			if k % 3 != 2: _flat("works_signs", pose, Vector2(6.4, 0.8), sign_uv(1))
			else: _flat("works_boards", pose, Vector2(2.4, 0.8), board_uv(PAGE))
			var out: Kit.Batch = world.batch("plain")
			for x in ([-2.9, 0.0, 2.9] if k % 3 != 2 else [-1.0, 1.0]): out.bar(pose * Vector3(x, -0.5, -0.05), pose * Vector3(x, 0.86, -0.05), 0.07, Color("71797e"))
		s += 15.0
		k += 1
	world.commit("Boards Wielerprono", 260.0)
	for at in [from + 470.0, from + 676.0]:
		world.overhead(Ardennes.FLAT, at, "works_signs", sign_uv(1), 11.0, 6.4)
	world.commit("Banners Wielerprono", 420.0)

# --- Kopwerk ---------------------------------------------------------------------------------------------

func _roastery() -> void:
	var here := site(from + 100.0, -1.0)
	_yard(from + 68.0, from + 134.0, -1.0, 40.0)
	var hall := here * _at(-4.0, 0.0, -30.0)
	_walls(hall, Vector3(40, 8, 20), ROASTERY)
	_saw_roof(hall, Vector3(40, 8, 20), Color("5a3b30"), 5)
	var tower := here * _at(22.0, 0.0, -28.0)
	_walls(tower, Vector3(9, 16, 9), ROASTERY)
	_flat_roof(tower, Vector3(9, 16, 9), Color("e07a34"), 0.7)
	var brown := Color("8a4f3a")
	_chimney(here * _at(-20.0, 0.0, -36.0), 25.0, 1.5, brown)
	# On the tower a cup in which you could swim, on a saucer with teeth.
	var cup := tower * _at(0, 16.4, 0)
	var cream := Color("f3e8cf")
	var cog := Color("e8792c")
	_lathe(cup, [[0.0, 0.0, cog], [3.9, 0.0, cog], [3.9, 0.55, cog], [0.0, 0.56, cog.lightened(0.1)]], 24)
	for k in 14: world.batch("plain").block(cup * Transform3D(Basis(Vector3.UP, TAU * k / 14.0), Vector3.ZERO) * _at(0, 0, 4.1), Vector3(0.85, 0.55, 0.9), cog)
	_lathe(cup, [[1.5, 0.56, cream], [2.5, 1.5, cream], [3.0, 3.0, cream], [3.1, 4.6, cream], [2.85, 4.6, cream], [2.8, 4.2, Color("3a2116")], [0.0, 4.25, Color("4a2a1a")]], 24)
	for k in 7:
		var a := -PI * 0.5 + PI * k / 7.0
		var b := -PI * 0.5 + PI * (k + 1) / 7.0
		world.batch("plain").bar(cup * Vector3(2.95 + cos(a) * 1.25, 2.9 + sin(a) * 1.2, 0), cup * Vector3(2.95 + cos(b) * 1.25, 2.9 + sin(b) * 1.2, 0), 0.42, cream)
	_plume(cup * Vector3(0, 4.8, 0), Color(1, 1, 1, 0.34), 3.4, Vector3(0.3, 1.0, 0.1))
	_plume(here * Vector3(-20.0, 25.0, -36.0), Color(0.62, 0.56, 0.50, 0.36), 4.5, Vector3(0.8, 1.3, 0.2))
	_board(hall * _at(0.0, 4.6, 10.25), 10.4, KOPWERK)
	for x in [-10.0, 10.0]: # Doors where the sacks go in.
		world.batch("plain").block(hall * _at(x, 0, 10.0), Vector3(4.4, 4.2, 0.24), Color("3b2a22"))
		world.batch("plain").block(hall * _at(x, 4.2, 10.7), Vector3(5.4, 0.18, 1.8), cog)
	for x in [-15.0, -11.6]: _lathe(here * _at(x - 12.0, 0, -16.0), [[1.5, -1.5, Color("b7bcbe")], [1.5, 7.2, Color("b7bcbe")], [0.4, 8.6, Color("9aa0a3")], [0.0, 8.6, Color("9aa0a3")]], 14)
	var sacks: Array[Transform3D] = []
	for row in 3:
		for i in 7 - row * 2: sacks.append(here * _at(-2.0 + i * 1.05 + row * 1.02, 0.25 + row * 0.46, -17.6 + rng.randf_range(-0.1, 0.1)))
	for i in 6: sacks.append(here * _at(9.0 + (i % 3) * 1.05, 0.25 + (i / 3) * 0.46, -16.4))
	world.scatter(_sack(), sacks, "Sacks", 200.0)
	_lorry(here * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-15.0, 0, -11.0)), Color("3a2116"), KOPWERK)
	_staff(here, [Vector3(4.0, 0.04, -10.5), Vector3(5.2, 0.04, -10.0), Vector3(6.1, 0.04, -11.0), Vector3(11.0, 0.04, -9.6), Vector3(12.0, 0.04, -9.2)], ["stand_m_drink", "stand_f_drink", "stand_f_talk"])
	world.commit("Kopwerk", 640.0)

func _sack() -> ArrayMesh:
	var out := Kit.Batch.new()
	var jute := Color("b79a68")
	for i in 5:
		var a := -0.5 + i * 0.2
		var b := a + 0.2
		var r0 := 0.30 * sqrt(maxf(0.05, 1.0 - pow(a / 0.56, 4)))
		var r1 := 0.30 * sqrt(maxf(0.05, 1.0 - pow(b / 0.56, 4)))
		for k in 8:
			var u := TAU * k / 8.0
			var w := TAU * (k + 1) / 8.0
			out.quad(Vector3(a, sin(u) * r0 * 0.8, cos(u) * r0), Vector3(a, sin(w) * r0 * 0.8, cos(w) * r0), Vector3(b, sin(w) * r1 * 0.8, cos(w) * r1), Vector3(b, sin(u) * r1 * 0.8, cos(u) * r1), Vector3(0, sin(u + 0.4), cos(u + 0.4)), jute.darkened(0.25 if i == 2 and k in [0, 1] else 0.05 * (k % 3)))
	return out.mesh(null, world.paint("plain"))

# --- Chasse Patate -------------------------------------------------------------------------------------------

func _fries() -> void:
	var here := site(from + 222.0, -1.0)
	_yard(from + 180.0, from + 266.0, -1.0, 46.0)
	var hall := here * _at(6.0, 0.0, -33.0)
	var size := Vector3(54, 10, 26)
	_walls(hall, size, YELLOW, 10.0)
	_flat_roof(hall, size, Color("0f4226"), 0.8)
	_board(hall * _at(-8.0, 4.4, 13.3), 15.0, PATATE)
	# On the roof the biggest portion of the country.
	var bag := hall * _at(15.0, 10.6, 4.0)
	var white := Color("f6efdc")
	for x in [-1.2, 1.2]: _ring(bag * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x * 1.4, 1.3, 0.0)), 1.2, 0.26, Color("0f4226"), 18)
	_lathe(bag * _at(0, 0.4, 0), [[0.15, 0.0, white], [2.9, 6.4, white], [2.75, 6.4, white.darkened(0.2)], [2.6, 5.9, Color("c98d1c")], [0.0, 5.9, Color("c98d1c")]], 12)
	var out: Kit.Batch = world.batch("plain")
	for i in 26:
		var turn := TAU * i / 26.0 * 3.7
		var r := 2.2 * sqrt((i + 0.5) / 26.0)
		var lean := Basis(Vector3(sin(turn), 0, -cos(turn)).normalized(), -0.10 - 0.11 * r)
		out.block(bag * Transform3D(lean, Vector3(cos(turn) * r, 5.6, sin(turn) * r)), Vector3(0.62, rng.randf_range(2.4, 4.4), 0.62), Color("f2bd3a").lightened(rng.randf() * 0.16))
	_lathe(bag * _at(1.0, 8.6, 1.0), [[1.5, 0.0, Color("f7f1d8")], [1.7, 0.6, Color("f7f1d8")], [1.0, 1.3, Color("fbf7e6")], [0.0, 1.5, Color("fbf7e6")]], 12) # With mayonnaise.
	for x in [-20.0, -14.0]:
		_lathe(hall * _at(x, 10.0, -4.0), [[0.7, 0.0, Color("9aa0a3")], [0.7, 2.6, Color("9aa0a3")], [0.55, 2.6, Color("1d1f21")]], 12)
		_plume(hall * Vector3(x, 12.8, -4.0), Color(1, 1, 0.96, 0.34), 3.6, Vector3(0.4, 1.4, 0.1))
	# This morning's potatoes, and the belt that takes them inside.
	var heap := here * _at(-26.0, 0.0, -21.0)
	var spuds: Array[Transform3D] = []
	for i in 300:
		var u := sqrt(rng.randf())
		var turn := rng.randf() * TAU
		var p := Vector3(cos(turn) * u * 6.0, 4.0 * pow(1.0 - u, 0.85) + 0.1, sin(turn) * u * 5.0)
		spuds.append(heap * Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)).scaled(Vector3.ONE * rng.randf_range(0.8, 1.35)), p))
	world.scatter(_potato(), spuds, "Potatoes", 300.0)
	_lathe(heap, [[5.6, -1.0, Color("6d4f33")], [5.5, 0.2, Color("6d4f33")], [3.0, 2.1, Color("6d4f33")], [0.6, 3.8, Color("6d4f33")], [0.0, 3.9, Color("6d4f33")]], 14)
	belt = [here * Vector3(-20.5, 1.0, -21.5), here * Vector3(-19.5, 7.2, -30.0)]
	belt[1] = hall * Vector3(-24.0, 7.4, 12.0)
	var along: Vector3 = belt[1] - belt[0]
	var aside := along.cross(Vector3.UP).normalized() * 0.55
	out = world.batch("plain")
	for w in [-1.0, 1.0]: out.bar(belt[0] + aside * w - Vector3.UP * 0.12, belt[1] + aside * w - Vector3.UP * 0.12, 0.22, Color("0f4226"))
	out.quad(belt[0] - aside, belt[0] + aside, belt[1] + aside, belt[1] - aside, Vector3.UP, Color("2a2c2e"))
	out.quad(belt[0] - aside, belt[0] + aside, belt[1] + aside, belt[1] - aside, Vector3.DOWN, Color("3a3d40"))
	for t in [0.35, 0.8]:
		var top: Vector3 = belt[0].lerp(belt[1], t)
		for w in [-1.0, 1.0]: out.bar(Vector3(top.x, here.origin.y - 1.0, top.z) + aside * w, top + aside * w, 0.16, Color("7d8488"))
	out.block(hall * _at(-24.0, 6.6, 13.05), Vector3(2.4, 2.4, 0.2), Color("16181a"))
	potatoes = MultiMesh.new()
	potatoes.transform_format = MultiMesh.TRANSFORM_3D
	potatoes.mesh = _potato()
	potatoes.instance_count = 14
	var line := MultiMeshInstance3D.new()
	line.name = "PotatoesOnTheirWay"
	line.multimesh = potatoes
	line.visibility_range_end = 220.0
	add_child(line)
	_lorry(here * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(18.0, 0, -13.5)), Color("f4c21c"), PATATE)
	_staff(here, [Vector3(-1.0, 0.04, -10.0), Vector3(0.2, 0.04, -9.6), Vector3(-20.0, 0.04, -15.0), Vector3(3.0, 0.04, -11.0)], ["stand_m_drink", "stand_f_talk", "stand_m_relaxed", "stand_f_drink"])
	world.commit("Chasse Patate", 640.0)

func _potato() -> ArrayMesh:
	if world.nature.meshes.has("potato"): return world.nature.meshes["potato"]
	var out := Kit.Batch.new()
	var tone := Color("cdaa70")
	var rings := [[-0.42, 0.0], [-0.30, 0.22], [0.0, 0.31], [0.30, 0.24], [0.44, 0.0]]
	for i in 4:
		for k in 7:
			var u := TAU * k / 7.0
			var w := TAU * (k + 1) / 7.0
			var a: Array = rings[i]
			var b: Array = rings[i + 1]
			var p := [Vector3(a[0], cos(u) * a[1], sin(u) * a[1]), Vector3(a[0], cos(w) * a[1], sin(w) * a[1]), Vector3(b[0], cos(w) * b[1], sin(w) * b[1]), Vector3(b[0], cos(u) * b[1], sin(u) * b[1])]
			var facing := Vector3((a[0] + b[0]) * 0.8, cos((u + w) * 0.5), sin((u + w) * 0.5))
			if a[1] > 0.0: out.triangle(p[0], p[1], p[2], facing, tone.darkened(0.06 * (k % 3)))
			if b[1] > 0.0: out.triangle(p[0], p[2], p[3], facing, tone.darkened(0.06 * (k % 3)))
	world.nature.meshes["potato"] = out.mesh(null, world.paint("plain"))
	return world.nature.meshes["potato"]

# --- Pursoet --------------------------------------------------------------------------------------------------

func _lemonade() -> void:
	var here := site(from + 352.0, 1.0)
	_yard(from + 306.0, from + 398.0, 1.0, 14.0, Color("b8b3a6"))
	var hall := here * _at(6.0, 0.0, -20.5)
	var size := Vector3(56, 8, 13)
	_walls(hall, size, TILES)
	_flat_roof(hall, size, Color("ff6a0e"), 0.7)
	_board(hall * _at(4.0, 8.4, 6.2), 13.5, PURSOET)
	# The water tower is a bottle, freshly opened.
	var foot := here * _at(-31.0, 0.0, -19.0)
	var glass := Color("ff8a24")
	var teal := Color("06484a")
	_lathe(foot, [[3.4, -2.0, Color("d8d4c6")], [3.4, 1.0, Color("e8e4d6")], [2.5, 1.0, Color("e8e4d6")]], 20)
	_lathe(foot * _at(0, 1.0, 0), [[2.0, 0.0, glass], [2.3, 0.4, glass], [2.3, 3.0, glass], [2.05, 4.0, glass], [2.05, 4.1, teal], [2.05, 7.2, teal], [2.05, 7.3, glass], [2.3, 8.4, glass], [2.2, 9.8, glass], [1.3, 12.6, Color("ffc27a")], [0.85, 14.6, Color("ffe2bc")], [0.85, 16.4, Color("ffe2bc")], [1.0, 16.5, Color("f4f1e4")], [1.0, 17.1, Color("f4f1e4")], [0.8, 17.2, Color("ffe2bc")], [0.0, 17.0, Color("fff4e4")]], 22)
	for turn in [0.0, -1.1, 1.1]:
		var face := foot * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO) * _at(0, 5.75, 2.09)
		_flat("works_boards", face * _at(0, 0.0, 0.0), Vector2(2.1, 1.9), Rect2(0.008, 0.006, 0.150, 0.155))
	for k in 4: _lathe(foot * Transform3D(Basis(Vector3.BACK, 0.12), Vector3(1.0, 17.0, 0)) , [[0.16, k * 1.1, Color("ffffff") if k % 2 else Color("ff6a0e")], [0.16, k * 1.1 + 1.1, Color("ffffff") if k % 2 else Color("ff6a0e")]], 8)
	_plume(foot * Vector3(0, 17.6, 0), Color(1.0, 0.80, 0.52, 0.30), 1.7, Vector3(0.1, 1.2, 0.0), 14)
	# Crates by the hundred, and somebody who drives them up and down.
	var crates: Array[Transform3D] = []
	for i in 9:
		for k in 2 + (i * 7) % 4:
			for z in 2: crates.append(hall * _at(-23.0 + i * 1.5 + (6.0 if i > 4 else 0.0), k * 0.62, 8.2 + z * 1.15))
	world.scatter(_crate(), crates, "Crates", 260.0)
	for x in [4.0, 12.0, 20.0]:
		world.batch("plain").block(hall * _at(x, 0.0, 6.45), Vector3(4.2, 4.4, 0.2), Color("dfe4e2"))
		for y in 7: world.batch("plain").block(hall * _at(x, 0.1 + y * 0.6, 6.55), Vector3(4.1, 0.05, 0.06), Color("a9b0ae"))
	_lorry(hall * Transform3D(Basis(Vector3.UP, 0.0), Vector3(20.0, 0, 12.6)) * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), Color("ff6a0e"), PURSOET)
	lift = _forklift()
	lift_way = [hall * Vector3(-8.0, 0.04, 10.6), hall * Vector3(9.0, 0.04, 9.4)]
	# At the back a pipe. The trout do not complain.
	var spout := hall * _at(-10.0, -0.5, -6.5)
	_lathe(spout * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO), [[0.55, 0.0, Color("7f868a")], [0.55, 3.2, Color("7f868a")], [0.66, 3.2, Color("6d7478")], [0.66, 3.6, Color("6d7478")], [0.42, 3.6, Color("ff8a24")], [0.0, 3.5, Color("ff8a24")]], 12)
	_staff(hall, [Vector3(-2.0, 0.04, 9.0), Vector3(-1.0, 0.04, 9.6), Vector3(15.8, 0.04, 9.0)], ["stand_f_drink", "stand_m_drink"])
	world.commit("Pursoet", 640.0)

func _crate() -> ArrayMesh:
	var out := Kit.Batch.new()
	out.block(Transform3D.IDENTITY, Vector3(1.2, 0.42, 0.95), Color("ff6a0e"))
	for x in [-0.45, -0.15, 0.15, 0.45]:
		for z in [-0.3, 0.0, 0.3]: out.block(_at(x, 0.3, z), Vector3(0.15, 0.28, 0.15), Color("06484a") if int(x * 10 + z * 10) % 2 else Color("ffb060"))
	return out.mesh(null, world.paint("plain"))

func _forklift() -> Node3D:
	var node := Node3D.new()
	node.name = "Forklift"
	var out := Kit.Batch.new()
	var teal := Color("0a6466")
	out.block(_at(0, 0.28, -0.35), Vector3(1.1, 0.75, 1.7), teal)
	out.block(_at(0, 1.0, -0.85), Vector3(1.0, 0.35, 0.5), Color("22262a"))
	for x in [-0.5, 0.5]:
		for z in [0.35, -1.0]: out.bar(Vector3(x, 1.0, z), Vector3(x, 2.05, z * 0.8), 0.07, Color("26292c"))
		out.bar(Vector3(x * 0.7, 0.1, 0.62), Vector3(x * 0.7, 2.5, 0.62), 0.09, Color("3a3f44"))
		out.block(_at(x * 0.6, 0.12, 1.2), Vector3(0.14, 0.06, 1.2), Color("5d646a"))
		for z in [0.25, -0.95]: out.block(_at(x, 0.0, z), Vector3(0.2, 0.46, 0.46), Color("15171a"))
	out.block(_at(0, 2.05, -0.25), Vector3(1.1, 0.08, 1.4), teal)
	for y in 2: out.block(_at(0, 0.2 + y * 0.45, 1.25), Vector3(1.15, 0.42, 0.95), Color("ff6a0e"))
	out.block(_at(0, 1.0, -0.35), Vector3(0.38, 0.52, 0.26), Color("e8e04a")) # The driver.
	out.block(_at(0, 1.56, -0.33), Vector3(0.2, 0.24, 0.2), Color("d9a483"))
	out.block(_at(0, 1.74, -0.33), Vector3(0.26, 0.12, 0.28), Color("ff6a0e"))
	var body := MeshInstance3D.new()
	body.mesh = out.mesh(null, world.paint("plain"))
	body.visibility_range_end = 220.0
	node.add_child(body)
	add_child(node)
	return node

# --- Val-Saint-Gilbert ----------------------------------------------------------------------------------------------

func _glassworks() -> void:
	var here := site(from + 392.0, -1.0)
	_yard(from + 350.0, from + 434.0, -1.0, 46.0, Color("b3ab9a"))
	var hall := here * _at(8.0, 0.0, -36.0)
	var size := Vector3(48, 9, 22)
	_walls(hall, size, ARCHED, 9.0)
	_gable_roof(hall, size, Color("4b525c"), 6.0)
	_flat("works_signs", hall * _at(0, 9.4, 11.5), Vector2(25.6, 3.2), sign_uv(4))
	world.batch("plain").block(hall * _at(0, 9.2, 11.25), Vector3(26.2, 3.6, 0.3), Color("d6b260"))
	# The old cone: under it the fire has been burning since 1826.
	var cone := here * _at(-26.0, 0.0, -32.0)
	var brick := Color("9c5c43")
	_lathe(cone, [[8.0, -2.0, brick], [7.8, 1.0, brick.darkened(0.1)], [7.3, 4.0, brick], [5.6, 10.0, brick], [3.7, 17.0, brick.lightened(0.05)], [2.7, 24.0, brick], [2.9, 24.2, Color("ded4bc")], [2.9, 25.0, Color("ded4bc")], [2.3, 25.0, Color("241c18")], [0.0, 23.0, Color("120e0c")]], 22)
	for turn in [-0.5, 0.25, 1.0]:
		var gate := cone * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO) * _at(0, 0, 7.35)
		var out: Kit.Batch = world.batch("plain")
		out.block(gate * _at(0, 0, -0.2), Vector3(3.4, 3.7, 0.9), Color("6d4433"))
		world.batch("lamps").quad(gate * Vector3(-1.2, 0.1, 0.27), gate * Vector3(1.2, 0.1, 0.27), gate * Vector3(1.2, 3.0, 0.27), gate * Vector3(-1.2, 3.0, 0.27), gate.basis.z, Color("ffb04a"))
	_plume(cone * Vector3(0, 25.4, 0), Color(0.85, 0.82, 0.80, 0.34), 4.6, Vector3(0.7, 1.6, 0.2))
	# The masterpiece, and in it the answer.
	var stand := here * _at(-7.0, 0.0, -13.5)
	var orange := Color("ee7e24")
	_lathe(stand, [[3.4, -1.0, Color("3a3f58")], [3.4, 0.5, Color("3a3f58")], [3.2, 0.7, Color("4a5070")], [0.0, 0.7, Color("4a5070")]], 24)
	_ring(stand * _at(0, 1.15, 0), 2.9, 0.24, orange, 30)
	_ring(stand * _at(0, 1.15, 0), 1.0, 0.16, orange, 16)
	for k in 18: world.batch("plain").bar(stand * Vector3(0, 1.15, 0), stand * Vector3(cos(TAU * k / 18.0) * 2.9, 1.15, sin(TAU * k / 18.0) * 2.9), 0.05, Color("f4d8b8"))
	_ball(stand * Vector3(0, 4.35, 0), 3.1)
	question = _text(stand * _at(0, 4.4, 0), "?", 200, 0.0062, Color("ffd27a"), 220.0)
	question.double_sided = true
	_board(here * Transform3D(Basis(Vector3.UP, 0.42), Vector3(-17.0, 1.9, -8.6)), 5.4, BALLS, 1.9)
	_board(here * _at(24.0, 1.5, -12.0), 6.6, PREDICTOR, 1.5)
	# Outside, on racks, next season's.
	var balls: Array[Transform3D] = []
	for rack in 3:
		var r := here * _at(6.0 + rack * 5.2, 0.0, -18.0)
		for y in 3:
			world.batch("plain").block(r * _at(0, 0.35 + y * 0.95, 0), Vector3(4.4, 0.08, 1.0), Color("7a5a3c"))
			for i in 5: balls.append(r * _at(-1.7 + i * 0.85, 0.80 + y * 0.95, 0))
		for x in [-2.2, 2.2]: world.batch("plain").bar(r * Vector3(x, -0.3, 0), r * Vector3(x, 3.1, 0), 0.12, Color("5d4a37"))
	balls.append(here * _at(12.0, 0.40, -11.2)) # One got away.
	var small := SphereMesh.new()
	small.radius = 0.36
	small.height = 0.72
	small.radial_segments = 14
	small.rings = 7
	small.material = _crystal(false)
	world.scatter(small, balls, "Crystal balls", 160.0)
	_staff(here, [Vector3(-2.4, 0.04, -10.2), Vector3(-11.6, 0.04, -10.4), Vector3(13.2, 0.04, -11.0), Vector3(-3.4, 0.04, -9.8)], ["stand_m_relaxed", "stand_f_phone", "stand_m_cheer"])
	world.commit("Val-Saint-Gilbert", 640.0)

func _crystal(clear: bool) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.70, 0.84, 1.0, 0.30) if clear else Color(0.78, 0.88, 1.0)
	if clear: paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.roughness = 0.04
	paint.metallic_specular = 0.9
	paint.rim_enabled = true
	paint.rim = 0.9
	paint.emission_enabled = true
	paint.emission = Color("4a6fb0")
	paint.emission_energy_multiplier = 0.16
	return paint

func _ball(middle: Vector3, radius: float) -> void:
	var node := MeshInstance3D.new()
	node.name = "TheBall"
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 40
	sphere.rings = 20
	sphere.material = _crystal(true)
	node.mesh = sphere
	node.position = middle
	node.visibility_range_end = 640.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

# --- Wielerprono ---------------------------------------------------------------------------------------------------------

## Nothing here has been touched since 2003. The results are being worked on.
func _headquarters() -> void:
	var here := site(from + 565.0, -1.0)
	var out: Kit.Batch = world.batch("plain")
	_yard(from + 505.0, from + 628.0, -1.0, 15.0, Color("9a9484"))
	var hall := here * _at(0.0, 0.0, -28.0)
	var size := Vector3(88, 7, 26)
	_walls(hall, size, RUIN_LOW, 7.0, Color.WHITE, Vector2(-4.0, 4.0))
	_walls(hall * _at(-12.0, 7.0, 0.0), Vector3(64, 9, 25.8), RUIN, 9.0)
	_saw_roof(hall * _at(-12.0, 7.0, 0.0), Vector3(64, 9, 25.8), Color("5b4a42"), 8, 3.2, true)
	_flat_roof(hall * _at(32.0, 0.0, 0.0), Vector3(24, 7.0, 26), Color("6a5a50"), 0.5)
	# A chimney that has been leaning for years, with a birch on top.
	_chimney(hall * Transform3D(Basis(Vector3.BACK, 0.055), Vector3(34.0, 6.0, -8.0)), 27.0, 1.9, Color("7a4a3a"), Color("7a4a3a"))
	world.trees("bush", [hall * Vector3(32.4, 33.0, -8.0), hall * Vector3(-30.0, 16.6, 10.0), hall * Vector3(6.0, 17.6, 6.0), hall * Vector3(26.0, 7.2, 9.0)] as Array[Vector3], 300.0)
	var weeds: Array[Vector3] = []
	for i in 60:
		var x := rng.randf_range(-44.0, 44.0)
		if absf(x) > 7.5 and absf(x + 29.0) > 5.0: weeds.append(here * Vector3(x, 0.02, -rng.randf_range(9.0, 14.4)))
	world.trees("fern", weeds.slice(0, 32) as Array[Vector3], 130.0)
	world.trees("bush", weeds.slice(32) as Array[Vector3], 200.0)
	# The name on the front.
	_flat("works_signs", hall * Transform3D(Basis(Vector3.BACK, -0.014), Vector3(-12.0, 11.1, 13.35)), Vector2(32.0, 4.0), sign_uv(2))
	out.block(hall * Transform3D(Basis(Vector3.BACK, -0.014), Vector3(-12.0, 10.9, 13.12)), Vector3(32.6, 4.4, 0.3), Color("3a3230"))
	_flat("works_signs", hall * _at(33.0, 4.4, 13.12), Vector2(12.0, 1.5), sign_uv(6))
	# The gate stands open: there he sits.
	var bay := hall * _at(0.0, 0.0, 13.0)
	for wall in [[Vector3(-4.0, 0, -9.0), Vector3(-4.0, 0, 0), Vector3.RIGHT], [Vector3(4.0, 0, 0), Vector3(4.0, 0, -9.0), Vector3.LEFT], [Vector3(-4.0, 0, -9.0), Vector3(4.0, 0, -9.0), Vector3.BACK]]:
		out.quad(bay * wall[0], bay * wall[1], bay * (wall[1] + Vector3.UP * 7.0), bay * (wall[0] + Vector3.UP * 7.0), bay.basis * wall[2], Color("8a7f6c"))
	out.quad(bay * Vector3(-4, 0.03, -9), bay * Vector3(4, 0.03, -9), bay * Vector3(4, 0.03, 0), bay * Vector3(-4, 0.03, 0), Vector3.UP, Color("6a6458"))
	out.quad(bay * Vector3(-4, 6.9, -9), bay * Vector3(4, 6.9, -9), bay * Vector3(4, 6.9, 0), bay * Vector3(-4, 6.9, 0), Vector3.DOWN, Color("5a5348"))
	out.block(bay * _at(0, 5.0, 0.05), Vector3(8.0, 2.0, 0.24), Color("6e4a34")) # The shutter jammed halfway.
	for x in [-4.1, 4.1]: out.block(bay * _at(x, 0, 0.05), Vector3(0.5, 7.0, 0.5), Color("5b4a3c"))
	out.bar(bay * Vector3(0, 6.9, -3.0), bay * Vector3(0, 3.6, -3.0), 0.03, Color("1c1c1c"))
	_lathe(bay * _at(0, 3.3, -3.0), [[0.55, 0.0, Color("3f5a4a")], [0.12, 0.32, Color("3f5a4a")]], 12)
	world.batch("lamps").block(bay * _at(0, 3.18, -3.0), Vector3(0.24, 0.16, 0.24), Color("ffe2a0"))
	var glow := OmniLight3D.new()
	glow.position = bay * Vector3(0, 3.1, -2.6)
	glow.light_color = Color("ffd99a")
	glow.light_energy = 1.7
	glow.omni_range = 7.5
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = 90.0
	glow.distance_fade_length = 30.0
	add_child(glow)
	var desk: Node3D = world._figure("Clerk", load(FOLDER + "clerk.glb"), bay * Transform3D(Basis(Vector3.UP, 0.12).scaled(Vector3.ONE * 1.25), Vector3(0, 0.05, -3.0)), 170.0)
	clerk.assign(desk.find_children("*", "MeshInstance3D", true, false).filter(func(part): return part.mesh.get_blend_shape_count() > 0))
	# Over it the display. Three per cent already.
	var display := bay * _at(0, 5.05, 0.42)
	_board(display, 7.8, DISPLAY)
	percent = _text(display * _at(2.55, 0.52, 0.03), "3 %", 120, 0.0046, Color("ffb028"), 200.0)
	progress_bar = MeshInstance3D.new()
	var bar := QuadMesh.new()
	bar.size = Vector2(1.0, 0.34)
	bar.center_offset = Vector3(0.5, 0, 0)
	var amber := StandardMaterial3D.new()
	amber.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	amber.albedo_color = Color("ffb028")
	bar.material = amber
	progress_bar.mesh = bar
	progress_bar.transform = display * _at(-3.28, 1.228, 0.02)
	progress_bar.visibility_range_end = 220.0
	add_child(progress_bar)
	_flat("works_boards", bay * _at(6.3, 1.5, 0.2), Vector2(2.7, 0.9), board_uv(NOTE))
	_board(here * Transform3D(Basis(Vector3.UP, 0.40), Vector3(-24.0, 2.6, -10.6)), 9.6, PAGE, 2.6)
	_board(here * Transform3D(Basis(Vector3.UP, 0.45), Vector3(15.0, 1.4, -8.2)), 3.9, LISTED, 1.4)
	# A fence that gave up.
	for i in 14:
		if i in [5, 6, 7]: continue
		var a := here * Vector3(-43.0 + i * 6.2, 0, -7.3)
		var lean := Vector3(rng.randf_range(-0.5, 0.5), 1.9, rng.randf_range(-0.7, 0.7))
		out.bar(a - Vector3.UP * 0.4, a + here.basis * lean, 0.09, Color("7a5a42"))
		if i % 3: for y in [0.6, 1.25]: out.bar(a + here.basis * lean * (y / 1.9), here * Vector3(-37.0 + i * 6.2, y * rng.randf_range(0.6, 1.0), -7.3), 0.03, Color("6f6a62"))
	world.commit("Wielerprono", 720.0)
	# The results are on their way. By post.
	var spot := here * Transform3D(Basis(Vector3.UP, -0.35), Vector3(-30.0, 0.12, -5.6))
	var man: Node3D = world._figure("Postman", load(FOLDER + "postman.glb"), spot, 170.0)
	postman.assign(man.find_children("*", "MeshInstance3D", true, false).filter(func(part): return part.mesh.get_blend_shape_count() > 0))
	for part: MeshInstance3D in man.find_children("Post*", "MeshInstance3D", true, false): part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	world.sight(spot.origin + Vector3.UP * 1.0, 40.0)
	world.sight(bay * Vector3(0, 2.0, -2.0), 46.0)
	# And by express mail.
	snail_home = here * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-16.0, 0.05, -(route.half_width(Ardennes.FLAT, from + 565.0) - 0.30)))
	snail = world._figure("Snail", load(FOLDER + "snail.glb"), snail_home, 90.0)

# --- WielerPraat ------------------------------------------------------------------------------------------------------------

func _media() -> void:
	var here := site(from + 655.0, 1.0)
	_yard(from + 612.0, from + 700.0, 1.0, 13.0, Color("bdbab0"))
	var blue := Color("0058c6")
	var hall := here * _at(8.0, 0.0, -23.0)
	var size := Vector3(42, 12, 16)
	_walls(hall, size, GLASS, 12.0)
	_flat_roof(hall, size, blue, 1.0)
	_board(hall * _at(6.0, 13.3, 7.4), 15.0, PRAAT)
	_flat("works_signs", hall * _at(-6.0, 3.0, 8.14), Vector2(16.0, 2.0), sign_uv(5))
	world.batch("plain").block(hall * _at(10.0, 0, 8.6), Vector3(7.0, 3.6, 1.4), Color("e9ecee"))
	world.batch("plain").block(hall * _at(10.0, 0, 9.32), Vector3(4.4, 2.9, 0.06), Color("22303c"))
	# The tower stands across the river and is no taller than it must be, so that you see its top when you ride by.
	var foot := here * _at(TOWER.x, -0.6, TOWER.y) * Transform3D(Basis.from_scale(Vector3.ONE * 0.62), Vector3.ZERO)
	var grey := Color("c3bfb4")
	_lathe(foot, [[5.6, -2.0, grey], [5.2, 0.5, grey], [3.0, 3.5, grey], [2.5, 14.0, grey], [2.1, 40.0, grey]], 20)
	_lathe(foot * _at(0, 40.0, 0), [[2.1, 0.0, grey], [8.4, 4.2, grey.lightened(0.08)], [8.8, 4.8, blue], [8.8, 5.6, blue], [8.5, 5.7, Color("2a3f52")], [8.5, 7.6, Color("3a566e")], [8.9, 7.7, grey.lightened(0.1)], [8.6, 8.4, grey.lightened(0.1)], [4.0, 9.6, grey], [3.2, 9.7, grey], [3.0, 13.0, grey], [1.0, 13.4, grey]], 26)
	for k in 7: _lathe(foot * _at(0, 53.4 + k * 4.0, 0), [[0.62 - k * 0.06, 0.0, Color("d8302c") if k % 2 == 0 else Color("f4f1e8")], [0.62 - (k + 1) * 0.06, 4.0, Color("d8302c") if k % 2 == 0 else Color("f4f1e8")]], 10)
	beacon = MeshInstance3D.new()
	var bulb := SphereMesh.new()
	bulb.radius = 0.6
	bulb.height = 1.2
	bulb.radial_segments = 10
	bulb.rings = 5
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color("ff2a20")
	red.disable_fog = true
	bulb.material = red
	beacon.mesh = bulb
	beacon.position = foot * Vector3(0, 81.8, 0)
	add_child(beacon)
	world.commit("WielerPraat", 1900.0)
	# Dishes: who listens to the whole world hears every breakaway.
	for item in [[Vector3(-10.5, 0, -13.6), 2.7, 0.5], [Vector3(-17.5, 0, -15.5), 3.6, -0.7], [Vector3(-33.0, 0, -15.0), 2.4, 1.1]]: _dish(here * _at(item[0].x, item[0].y, item[0].z), item[1], item[2])
	for x in [-14.0, -8.5]: _dish(hall * _at(x, 12.1, -2.0), 1.7, x)
	# The microphone of the house, in bronze would have been dearer.
	var mic := here * _at(31.5, 0.0, -10.5)
	var orange := Color("f47a1e")
	_lathe(mic, [[1.6, -0.6, Color("d9d5c8")], [1.6, 0.4, Color("e6e2d6")], [0.0, 0.42, Color("e6e2d6")]], 18)
	_lathe(mic, [[0.9, 0.42, orange], [0.9, 0.7, orange], [0.18, 0.8, orange], [0.18, 2.4, orange]], 14)
	_lathe(mic, [[0.0, 2.5, orange], [0.7, 2.7, orange], [1.0, 3.2, orange], [1.0, 3.7, Color("2a2d30")], [1.0, 3.8, orange], [1.0, 4.3, orange], [1.0, 4.4, Color("2a2d30")], [1.0, 4.5, orange], [1.0, 5.2, orange], [0.7, 5.8, orange], [0.0, 6.1, orange]], 18)
	for k in 9:
		var a := PI + PI * k / 9.0
		var b := PI + PI * (k + 1) / 9.0
		world.batch("plain").bar(mic * Vector3(cos(a) * 1.35, 3.7 + sin(a) * 1.4, 0), mic * Vector3(cos(b) * 1.35, 3.7 + sin(b) * 1.4, 0), 0.2, orange)
	_van(here * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(18.0, 0, -9.6)), blue)
	_staff(here, [Vector3(25.0, 0.04, -9.0), Vector3(26.0, 0.04, -8.7), Vector3(9.0, 0.04, -10.4)], ["stand_m_drink", "stand_f_talk", "stand_f_phone"])
	world._figure("Reporter of the estate", load("res://assets/people/journalist_grijs.glb"), here * Transform3D(Basis(Vector3.UP, 0.4), Vector3(28.6, 0.04, -7.0)), 90.0)
	world.commit("WielerPraat yard", 420.0)
	var post := here * _at(-39.0, 0, -7.6)
	_board(post * Transform3D(Basis(Vector3.UP, -0.4), Vector3(0, 1.8, 0)), 5.0, PRAAT, 1.8)
	world.commit("WielerPraat board", 300.0)

func _dish(place: Transform3D, radius: float, turn: float) -> void:
	var white := Color("eef0ee")
	var out: Kit.Batch = world.batch("plain")
	_lathe(place, [[radius * 0.34, -1.0, Color("a7a49b")], [radius * 0.30, 0.3, Color("a7a49b")], [radius * 0.12, 0.4, Color("8d9498")], [radius * 0.10, radius * 0.75, Color("8d9498")]], 10)
	world.commit("Dish foot", 420.0)
	var node := Node3D.new()
	node.name = "Dish"
	node.transform = place * _at(0, radius * 0.85, 0)
	var keep := place.basis
	node.set_meta("turn", turn)
	add_child(node)
	var tilt := Transform3D(Basis(Vector3.RIGHT, 0.95), Vector3.ZERO)
	_lathe(tilt, [[radius * 0.10, -0.22 * radius, white], [radius * 0.55, 0.0, white], [radius, 0.42 * radius, white], [radius * 0.97, 0.45 * radius, Color("0058c6")], [radius * 0.52, 0.06 * radius, white.darkened(0.06)], [0.0, -0.05 * radius, white.darkened(0.10)]], 22)
	out = world.batch("plain")
	for k in 3: out.bar(tilt * Vector3(cos(TAU * k / 3.0) * radius * 0.92, 0.42 * radius, sin(TAU * k / 3.0) * radius * 0.92), tilt * Vector3(0, radius * 0.95, 0), 0.07, Color("8d9498"))
	out.block(tilt * _at(0, radius * 0.86, 0), Vector3(0.36, 0.34, 0.36), Color("f47a1e"))
	var shell := MeshInstance3D.new()
	shell.mesh = out.mesh(null, world.paint("plain"))
	shell.visibility_range_end = 480.0
	world._batches.erase("plain")
	node.add_child(shell)
	dishes.append(node)

func _van(pose: Transform3D, blue: Color) -> void:
	var out: Kit.Batch = world.batch("plain")
	out.block(pose * _at(0, 0.45, -0.4), Vector3(2.0, 1.95, 4.6), Color("f1f2ee"))
	out.block(pose * _at(0, 0.45, 2.3), Vector3(1.95, 1.0, 1.0), Color("f1f2ee"))
	out.quad(pose * Vector3(-0.9, 1.45, 2.78), pose * Vector3(0.9, 1.45, 2.78), pose * Vector3(0.88, 2.3, 1.92), pose * Vector3(-0.88, 2.3, 1.92), pose.basis * Vector3(0, 0.5, 1), Color("2c3a46"))
	out.block(pose * _at(0, 1.0, -0.4), Vector3(2.03, 0.34, 4.63), blue)
	for z in [-1.9, 1.7]:
		for x in [-0.95, 0.95]: out.block(pose * _at(x, 0.02, z), Vector3(0.26, 0.7, 0.7), Color("15171a"))
	out.bar(pose * Vector3(0, 2.4, -1.6), pose * Vector3(0, 3.0, -1.6), 0.14, Color("8d9498"))
	_lathe(pose * Transform3D(Basis(Vector3.RIGHT, 1.0), Vector3(0, 3.1, -1.6)), [[0.1, -0.2, Color("eef0ee")], [0.95, 0.3, Color("eef0ee")], [0.9, 0.34, blue], [0.0, -0.05, Color("dfe2e0")]], 16)

# --- what moves ----------------------------------------------------------------------------------------------------------------

func reset() -> void: passed = false

func animate(dt: float, ride: Node, here: Dictionary) -> void:
	clock += dt
	if beacon != null: beacon.visible = fposmod(clock, 1.6) < 0.9
	var near: bool = here.road == Ardennes.FLAT and here.s > from - 420.0 and here.s < from + 1150.0
	for cloud in smoke: cloud.emitting = near
	if not near: return
	for dish in dishes: dish.rotation.y = dish.get_meta("turn") + 0.5 * sin(clock * 0.11 + dish.get_meta("turn") * 3.0)
	if potatoes != null:
		for i in potatoes.instance_count:
			var t := fposmod(i / float(potatoes.instance_count) + clock * 0.055, 1.0)
			potatoes.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(i * 1.3, i * 2.1, clock * 0.8 + i)), belt[0].lerp(belt[1], t) + Vector3.UP * 0.18))
	if lift != null:
		var t := fposmod(clock / 16.0, 2.0) # There, and back again.
		var going := t < 1.0
		var u := smoothstep(0.08, 0.92, t if going else 2.0 - t)
		var d: Vector3 = (lift_way[1] - lift_way[0]).normalized()
		lift.transform = Transform3D(Basis(Vector3.UP.cross(d), Vector3.UP, d), lift_way[0].lerp(lift_way[1], u))
	if question != null:
		question.rotation.y += dt * 0.7
		if question.text == "?" and fposmod(clock, 9.0) > 5.0: question.text = _winner(ride)
		elif fposmod(clock, 9.0) <= 5.0: question.text = "?"
	for part in postman:
		if is_instance_valid(part): part.set_blend_shape_value(0, 0.5 - 0.5 * cos(clock * 4.6) if fposmod(clock, 11.0) < 8.0 else 0.0)
	for part in clerk:
		if is_instance_valid(part): part.set_blend_shape_value(0, smoothstep(0.15, 0.62, fposmod(clock / SLOWEST, 1.0)) * (1.0 - smoothstep(0.86, 0.97, fposmod(clock / SLOWEST, 1.0))))
	if snail != null: snail.position = snail_home * Vector3(0, 0, fposmod(clock * 0.03, 9.0))
	if percent != null:
		# Almost there, whenever you come close; and then something goes wrong again.
		var way := clampf((here.s - from - 380.0) / 190.0, 0.0, 1.0)
		var done := lerpf(3.0, 99.0, pow(way, 0.7)) if here.s < from + 566.0 else 3.0
		percent.text = "%d %%" % int(done)
		progress_bar.scale.x = maxf(0.02, 6.55 * done / 100.0)
		if not passed and here.s > from + 566.0 and here.s < from + 640.0:
			passed = true
			world.life.events.append("prono")

func _winner(ride: Node) -> String:
	var known := String(ride.game.player_display_name).strip_edges().to_upper()
	return (known if known not in ["", "YOU"] and known.length() < 11 else "JIJ") + " ?"
