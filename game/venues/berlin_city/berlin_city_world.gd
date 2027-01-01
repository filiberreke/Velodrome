extends "res://venues/roubaix/tour/tour_kit.gd"
## Berlin after dark: streets, houses, lamps and trees. The famous places are in
## berlin_city_sights.gd, everything that moves in berlin_city_life.gd (the lion too).
## Light comes from the materials, not from lamps: every street lamp is drawn, none of them
## costs a light. See the shaders in this folder.
const Berlin := preload("res://venues/berlin_city/berlin_city_route.gd")
const Sights := preload("res://venues/berlin_city/berlin_city_sights.gd")
const Life := preload("res://venues/berlin_city/berlin_city_life.gd")
const FOLDER := "res://assets/berlin_city/"
const HERE := "res://venues/berlin_city/"
const SAIRA := "res://assets/fonts/Saira-BlackItalic.ttf"
const CHUNK := 60.0
const BAY := 3.2 ## Width of a window with its piece of wall in fronts.png ...
const FLOOR := 3.4 ## ... the height of a storey ...
const SHOP := 4.3 ## ... and of a ground floor.
const BLUE := Color("1f4f9e") ## German road signs: motorway blue, city yellow, sights brown.
const YELLOW := Color("f2c419")
const BROWN := Color("6b3f22")
const INK := Color("17181b")
const LAMP := Color("ffd9a0")
## Rows of fronts.png with a ground floor, and how many bays they are wide.
enum {ALTBAU, BALCONIES, GREY, ALLEE, SLABS, GLASS, BRICK, STONE}
const VERGE := 26.0 ## Paved or grass strip on both sides, at the height of the road.
const GREEN := ["zoo", "juni", "stern"]
const HERE_FLAGS := ["germany", "germany", "germany", "belgium", "netherlands", "denmark", "france", "italy", "great_britain", "switzerland"]

var berlin: Berlin
var works: Sights
var life: Life
var later: Array[Callable] = [] ## The rest of the city: built while you ride.
var sky: Environment
var moon: DirectionalLight3D
var _laid := false
var _corner := Vector2i(0, 1) ## Number of the first window of a house, and whether they count up or down.

func plan(way: int) -> void:
	if _laid: return
	_laid = true
	berlin = route as Berlin
	works = Sights.new(self)
	life = Life.new()
	add_child(life)
	_keep_places_free()
	tasks.append_array([_ground, life.build.bind(self)])
	# What you see first is built first: the street of the tunnel, or the drive of the Velodrom.
	var from_hall := way in [Berlin.WAY_FROM_VELODROM, Berlin.WAY_FROM_HOME]
	var hall := Vector2(by(944, -200) - CHUNK, berlin.join_s + 330.0) # Sights.velodrom is built at the first of these two.
	var first := later if from_hall else tasks
	if from_hall: _plan(tasks, Berlin.ROUND, hall.x, hall.y)
	_plan(first, Berlin.IN, 0.0, INF)
	_plan(first, Berlin.OUT, 0.0, INF)
	_plan(first, Berlin.ROUND, 0.0, 420.0)
	first.append_array([works.stadtbahn, works.tunnels])
	for road in [Berlin.VELODROM, Berlin.FROM_VELODROM]: _plan(tasks if from_hall else later, road, 0.0, INF)
	tasks.append(works.tower)
	_plan(later, Berlin.ROUND, 420.0, hall.x if from_hall else INF)
	if from_hall: _plan(later, Berlin.ROUND, hall.y, INF)
	for i in DISTRICTS.size(): later.append(_district.bind(i)) # Last: they fill what is left.

## Whatever may still be needed goes to the end of the queue.
func plan_rest() -> void:
	tasks.append_array(later)
	later.clear()

func _plan(list: Array[Callable], road: int, from: float, to: float) -> void:
	for section in route.roads[road].sections:
		var s: float = section.from
		while s < section.to - 0.01:
			var e := minf((floorf(s / CHUNK) + 1.0) * CHUNK, section.to)
			if section.to - e < 12.0: e = section.to
			if e > from and s >= from and s < to: # Whole pieces only.
				if section.key in ["tunnel", "cut"]: pass # See Sights.tunnels and Sights.velodrom.
				else: list.append(_stretch.bind(road, s, e, section.key))
				for extra in works.along(road):
					if extra[0] >= s and extra[0] < e: list.append(extra[1])
			s = e

## Station on the round closest to this place.
func by(x: float, z: float) -> float: return berlin._nearest(route.roads[Berlin.ROUND], Vector2(x, z))

func span_from(key: String, nth := 0) -> float: return berlin.span(key, nth).from

func _keep_places_free() -> void:
	for x in range(int(Berlin.RIVER.x) - 3, int(Berlin.RIVER.y) + 4, 8): # The Spree.
		for z in range(50, 720, 8): keep_free(Vector2(x, z))
	for k in 60: # The Velodrom and its lawn.
		for r in [HALL_KEEP, HALL_KEEP - 8.0, HALL_KEEP - 16.0]: keep_free(Berlin.HALL + Vector2.from_angle(TAU * k / 60.0) * r)
	for k in 14: # The foot of the tower.
		keep_free(Berlin.TOWER + Vector2.from_angle(TAU * k / 14.0) * 20.0)
	works.reserve()

const HALL_KEEP := Berlin.HALL_R + 4.0

# --- paint ----------------------------------------------------------------------------------

func paint(key: String) -> Material:
	if materials.has(key): return materials[key]
	var shader := ShaderMaterial.new()
	match key:
		"road":
			shader.shader = load(HERE + "berlin_city_road.gdshader")
			shader.set_shader_parameter("cobbles", load(ART + "cobbles_albedo.png"))
			shader.set_shader_parameter("cobbles_normal", load(ART + "cobbles_normal.png"))
			shader.set_shader_parameter("asphalt", load(ART + "asphalt.png"))
		"plain", "facades":
			shader.shader = load(HERE + "berlin_city_solid.gdshader")
			shader.set_shader_parameter("grain", load(ART + "asphalt.png"))
		"fronts":
			shader.shader = load(HERE + "berlin_city_fronts.gdshader")
			shader.set_shader_parameter("fronts", load(FOLDER + "fronts.png"))
		"shops":
			shader.shader = load(HERE + "berlin_city_fronts.gdshader")
			shader.set_shader_parameter("fronts", load(FOLDER + "shops.png"))
		"halo": shader.shader = load(HERE + "berlin_city_halo.gdshader")
		"club", "spill", "beam": shader.shader = load(HERE + "berlin_city_%s.gdshader" % key) # All on the beat, see berlin_city_life.
		"water":
			shader.shader = load(HERE + "berlin_city_water.gdshader")
			shader.set_shader_parameter("grain", load(ART + "asphalt.png"))
		"murals", "posters":
			var wall := StandardMaterial3D.new()
			wall.albedo_texture = load(FOLDER + key + ".jpg")
			wall.vertex_color_use_as_albedo = true
			wall.vertex_color_is_srgb = true
			wall.roughness = 0.9
			wall.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			wall.emission_enabled = true # Under the lanterns, or behind glass.
			wall.emission_texture = wall.albedo_texture
			wall.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			wall.emission = Color(1.0, 0.93, 0.82)
			wall.emission_energy_multiplier = 0.55 if key == "murals" else 0.9
			materials[key] = wall
			return wall
		"glass": # Lit from the inside; the glass of cars and trains.
			var pane := StandardMaterial3D.new()
			pane.albedo_color = Color("20262c")
			pane.roughness = 0.1
			pane.emission_enabled = true
			pane.emission = Color("ffd394")
			pane.emission_energy_multiplier = 0.9
			materials[key] = pane
			return pane
		_: return super.paint(key)
	materials[key] = shader
	return shader

## A colour that gives light of its own: 0 = a wall, 1 = a lamp.
static func lit(color: Color, amount := 1.0) -> Color: return Color(color.r, color.g, color.b, 1.0 - clampf(amount, 0.0, 1.0))

## Stone with a floodlight at its foot.
static func flood(color: Color, y: float, amount := 0.42, reach := 26.0) -> Color: return lit(color, amount * exp(-maxf(y, 0.0) / reach))

func halo(at: Vector3, color: Color, radius: float) -> void:
	var out := batch("halo")
	var tint := Color(color.r, color.g, color.b, clampf(radius / 8.0, 0.02, 1.0))
	for uv in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		out.vertices.append(at)
		out.normals.append(Vector3.UP)
		out.uvs.append(uv)
		out.colors.append(tint)

## Models of build_berlin.py have a part Lit as well.
func dress_model(model: Node3D, view: float, shadows := false) -> void:
	super.dress_model(model, view, shadows)
	for part: MeshInstance3D in model.find_children("Lit*", "MeshInstance3D", true, false): part.material_override = glow_paint()

func glow_paint() -> Material:
	if materials.has("lit"): return materials.lit
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.vertex_color_is_srgb = true
	materials["lit"] = glow
	return glow

func glow_red() -> Material:
	if materials.has("beacon"): return materials.beacon
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color("ff2a1a")
	red.disable_fog = true
	materials["beacon"] = red
	return red

func model(file: String, place: Transform3D, view: float) -> Node3D:
	var node := (load(FOLDER + file) as PackedScene).instantiate() as Node3D
	node.name = file.get_basename().capitalize()
	node.transform = place
	dress_model(node, view)
	add_child(node)
	return node

# --- round shapes ----------------------------------------------------------------------------------------

## Upright tube from `foot`; the colour may be a function of (share of the height, share of the turn).
func column(foot: Vector3, low: float, high: float, tall: float, color: Variant, sides := 14, steps := 1, key := "plain") -> void:
	var out := batch(key)
	for step in steps:
		var t0 := float(step) / steps
		var t1 := float(step + 1) / steps
		for k in sides:
			var a := TAU * k / sides
			var b := TAU * (k + 1) / sides
			var u := Vector3(cos(a), 0, sin(a))
			var w := Vector3(cos(b), 0, sin(b))
			var up0 := Vector3.UP * tall * t0
			var up1 := Vector3.UP * tall * t1
			var c: Color = color.call((t0 + t1) * 0.5, (k + 0.5) / sides) if color is Callable else color
			var first := out.normals.size()
			out.quad(foot + u * lerpf(low, high, t0) + up0, foot + w * lerpf(low, high, t0) + up0, foot + w * lerpf(low, high, t1) + up1, foot + u * lerpf(low, high, t1) + up1, u + w, c)
			for n in range(first, out.normals.size()): out.normals[n] = ((out.vertices[n] - foot) * Vector3(1, 0, 1)).normalized()

func ball(centre: Vector3, radius: Vector3, color: Variant, sides := 16, rows := 9, from := 0.0, to := 1.0) -> void:
	var out := batch("plain")
	var spot := func(i: int, k: int) -> Vector3:
		var t := PI * lerpf(from, to, float(i) / rows)
		return centre + Vector3(sin(t) * cos(TAU * k / sides), cos(t), sin(t) * sin(TAU * k / sides)) * radius
	for i in rows:
		for k in sides:
			var a: Vector3 = spot.call(i, k)
			var b: Vector3 = spot.call(i, k + 1)
			var c: Vector3 = spot.call(i + 1, k + 1)
			var d: Vector3 = spot.call(i + 1, k)
			var tint: Color = color.call((i + 0.5) / rows, (k + 0.5) / sides) if color is Callable else color
			var first := out.normals.size()
			var facing := (a + b + c + d) * 0.25 - centre
			if a.distance_squared_to(b) < 0.000001: out.triangle(a, c, d, facing, tint)
			elif c.distance_squared_to(d) < 0.000001: out.triangle(a, b, c, facing, tint)
			else: out.quad(a, b, c, d, facing, tint)
			for n in range(first, out.normals.size()): out.normals[n] = ((out.vertices[n] - centre) / radius).normalized()

func disc(centre: Vector3, radius: float, color: Color, sides := 28) -> void:
	for k in sides: batch("plain").triangle(centre, centre + Vector3(cos(TAU * k / sides), 0, sin(TAU * k / sides)) * radius, centre + Vector3(cos(TAU * (k + 1) / sides), 0, sin(TAU * (k + 1) / sides)) * radius, Vector3.UP, color)

func box(place: Transform3D, at: Vector3, size: Vector3, color: Color) -> void: batch("plain").block(place * Transform3D(Basis.IDENTITY, at), size, color)

## A place beside the road that looks at it; origin on the ground, +z towards the riders.
func beside(road: int, s: float, lateral: float) -> Transform3D:
	var z: Vector3 = route.right(road, s) * -signf(lateral)
	var o := route.at(road, s, lateral)
	o.y -= Path.ROAD_Y
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), o)

## A place anywhere; `toward` is what it looks at.
static func stand(x: float, y: float, z: float, toward: Vector3) -> Transform3D:
	var d := toward.normalized()
	return Transform3D(Basis(Vector3.UP.cross(d), Vector3.UP, d), Vector3(x, y, z))

# --- ground -------------------------------------------------------------------------------------------------

## What lies under everything: paving, the park in the west, and a gap for the river.
func _ground() -> void:
	var out := batch("plain")
	var paved := Color("5c5953")
	var grass := Color("46602f")
	for item in [[-1000, -60, -420, 720, paved], [-60, Berlin.RIVER.x, -620, 1000, paved], [Berlin.RIVER.y, 1700, -620, 1000, paved], [Berlin.RIVER.x, Berlin.RIVER.y, -620, 60, paved]]:
		var x0: float = item[0]
		while x0 < item[1]:
			var x1 := minf(x0 + 90.0, item[1])
			var z0: float = item[2]
			while z0 < item[3]:
				var z1 := minf(z0 + 90.0, item[3])
				var park := x1 < -30.0 and z1 < 330.0 or x1 < -450.0 and z1 < 490.0
				out.quad(Vector3(x0, -0.14, z0), Vector3(x1, -0.14, z0), Vector3(x1, -0.14, z1), Vector3(x0, -0.14, z1), Vector3.UP, grass if park else item[4])
				z0 = z1
			x0 = x1
	commit("BerlinGround", 1600.0)
	var water := batch("water")
	for k in 16: water.quad(Vector3(Berlin.RIVER.x - 2, -2.6, 60 + k * 60), Vector3(Berlin.RIVER.y + 2, -2.6, 60 + k * 60), Vector3(Berlin.RIVER.y + 2, -2.6, 120 + k * 60), Vector3(Berlin.RIVER.x - 2, -2.6, 120 + k * 60), Vector3.UP)
	var stone := batch("plain")
	for k in 32:
		var z0 := 60.0 + k * 30.0
		for item in [[Berlin.RIVER.x, 1.0], [Berlin.RIVER.y, -1.0]]:
			stone.quad(Vector3(item[0], -3.2, z0), Vector3(item[0], -3.2, z0 + 30.0), Vector3(item[0], -0.12, z0 + 30.0), Vector3(item[0], -0.12, z0), Vector3(item[1], 0, 0), lit(Color("7d766a"), 0.05))
			stone.block(Transform3D(Basis.IDENTITY, Vector3(item[0] - item[1] * 0.3, -0.14, z0 + 15.0)), Vector3(0.7, 0.42, 30.0), Color("9a9284"))
	stone.quad(Vector3(Berlin.RIVER.x, -3.2, 60), Vector3(Berlin.RIVER.y, -3.2, 60), Vector3(Berlin.RIVER.y, -0.12, 60), Vector3(Berlin.RIVER.x, -0.12, 60), Vector3.BACK, Color("6d675c"))
	commit("Spree", 1200.0)

## How bright it is beside the road here: lanterns stand at every multiple of 30 m.
static func pool(s: float) -> float:
	var away := absf(fposmod(s / Berlin.LANTERN_M + 0.5, 1.0) - 0.5) * Berlin.LANTERN_M
	return exp(-away * away / 60.0)

## A strip beside the road, brighter under the lanterns. inner and outer are metres from the edge.
func _strip(road: int, a: float, b: float, side: float, inner: float, outer: float, height: float, color: Color, lamps := 0.16, clear := 0.0) -> void:
	var out := batch("plain")
	var count := maxi(1, ceili((b - a) / 3.0))
	var row := func(i: int) -> Array:
		var s := lerpf(a, b, float(i) / count)
		var edge := route.half_width(road, s)
		return [route.at(road, s, side * (edge + inner)) + Vector3.UP * (height - Path.ROAD_Y), route.at(road, s, side * (edge + outer)) + Vector3.UP * (height - Path.ROAD_Y), s]
	var before: Array = row.call(0)
	for i in range(1, count + 1):
		var after: Array = row.call(i)
		var middle: Vector3 = (before[0] + before[1] + after[0] + after[1]) * 0.25
		if clear <= 0.0 or is_free(p2(middle), clear):
			out.quad(before[0], after[0], after[1], before[1], Vector3.UP, lit(color, lamps * pool((before[2] + after[2]) * 0.5)))
			if height > 0.05: out.quad(before[0], after[0], after[0] - Vector3.UP * height, before[0] - Vector3.UP * height, before[0] - before[1], color.darkened(0.25))
		before = after

func _pavement(road: int, a: float, b: float, side: float, width: float) -> void:
	var clear := route.half_width(road, (a + b) * 0.5) + width * 0.5 - 0.15 # Not over the edge of another road.
	_strip(road, a, b, side, 0.0, 0.18, 0.12, Color("a39c8d"), 0.2, clear)
	_strip(road, a, b, side, 0.18, width, 0.11, Color("77716a"), 0.2, clear)

# --- lamps ------------------------------------------------------------------------------------------------------

## Street lamps at every multiple of 30 m. kind: "whip" (modern), "gas", "allee" (two globes), "cable" (over the road).
func _lanterns(road: int, a: float, b: float, kind: String, away := 1.15, sides := [-1.0, 1.0]) -> void:
	var out := batch("plain")
	var s := ceilf(a / Berlin.LANTERN_M) * Berlin.LANTERN_M
	while s < b - 0.01:
		for side in sides:
			var place := beside(road, s, side * (route.half_width(road, s) + away))
			if not is_free(p2(place.origin), route.half_width(road, s) + away - 0.4): continue
			var o := place.origin
			var up := Vector3.UP
			match kind:
				"whip":
					out.bar(o, o + up * 7.4, 0.13, Color("4a5054"))
					out.bar(o + up * 7.35, o + up * 7.7 + place.basis.z * 1.7, 0.09, Color("4a5054"))
					box(place, Vector3(0, 7.58, 1.75), Vector3(0.30, 0.12, 0.95), Color("30353a"))
					box(place, Vector3(0, 7.52, 1.75), Vector3(0.26, 0.07, 0.85), lit(LAMP))
					halo(place * Vector3(0, 7.45, 1.75), LAMP, 2.3)
				"gas":
					out.bar(o, o + up * 3.7, 0.10, Color("27352e"))
					box(place, Vector3(0, 0, 0), Vector3(0.3, 0.7, 0.3), Color("27352e"))
					box(place, Vector3(0, 3.7, 0), Vector3(0.34, 0.46, 0.34), lit(Color("ffcf86")))
					_cap(o + up * 4.16, 0.32, 0.26, Color("27352e"))
					halo(o + up * 3.9, Color("ffc06a"), 1.9)
				"allee":
					out.bar(o, o + up * 7.6, 0.20, Color("6d6555"))
					box(place, Vector3.ZERO, Vector3(0.7, 1.2, 0.7), Color("8d836d"))
					for x in [-0.95, 0.95]:
						out.bar(o + up * 7.0, place * Vector3(x, 7.5, 0), 0.09, Color("6d6555"))
						ball(place * Vector3(x, 7.95, 0), Vector3.ONE * 0.42, lit(Color("ffe7bd")), 9, 5)
						halo(place * Vector3(x, 7.95, 0), LAMP, 2.1)
				"cable":
					if side < 0.0: continue
					var middle := route.at(road, s) + up * 7.2
					for e in [-1.0, 1.0]: out.bar(middle, route.at(road, s, e * (route.half_width(road, s) + 5.4)) + up * 8.4, 0.03, Color("20242a"))
					box(Transform3D(place.basis, middle - up * 0.3), Vector3.ZERO, Vector3(0.7, 0.16, 0.36), Color("30353a"))
					box(Transform3D(place.basis, middle - up * 0.36), Vector3.ZERO, Vector3(0.62, 0.07, 0.30), lit(LAMP))
					halo(middle - up * 0.4, LAMP, 2.4)
		s += Berlin.LANTERN_M

func _cap(at: Vector3, half: float, tall: float, color: Color) -> void:
	for k in 4:
		var x := Vector3.RIGHT.rotated(Vector3.UP, k * PI * 0.5)
		var z := x.cross(Vector3.UP)
		batch("plain").triangle(at + x * half + z * half, at + x * half - z * half, at + Vector3.UP * tall, x + Vector3.UP * 0.4, color)

# --- trees ------------------------------------------------------------------------------------------------------

## Trees that stay clear of roads and of everything that is planned.
func _wood(road: int, a: float, b: float, from: float, to: float, count: int, kinds := ["forest", "plane", "bush"]) -> void:
	var spots := {}
	for i in count:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var kind: String = kinds[rng.randi_range(0, kinds.size() - 1)]
		var p := route.at(road, rng.randf_range(a, b), side * rng.randf_range(from if kind != "bush" else from - 2.5, to))
		if not is_free(p2(p), 7.4 if kind != "bush" else 5.2): continue
		p.y -= 0.1
		if not spots.has(kind): spots[kind] = [] as Array[Vector3]
		spots[kind].append(p)
	for kind in spots: trees(kind, spots[kind], 300.0)

## A row at even distances; `fairy` = with lights in the crown, as on Unter den Linden in the cold months.
func _row_of_trees(road: int, a: float, b: float, every: float, away: float, fairy := false, sides := [-1.0, 1.0]) -> void:
	var places: Array[Vector3] = []
	var s := ceilf(a / every) * every + every * 0.5
	while s < b:
		for side in sides:
			var p := route.at(road, s, side * away)
			if is_free(p2(p), away - 1.0): places.append(p)
		s += every
	trees("plane", places, 420.0)
	if not fairy: return
	var poses: Array[Transform3D] = []
	for p in places: poses.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
	scatter(_fairy_lights(), poses, "Fairy lights", 700.0)

## Some 150 bulbs on the outside of a crown of tree_mesh("plane"), and a string around the trunk.
func _fairy_lights() -> ArrayMesh:
	if tree_meshes.has("fairy"): return tree_meshes.fairy
	var r := RandomNumberGenerator.new()
	r.seed = 1647 # The year the first limes were planted.
	var out := Batch.new()
	for i in 150:
		var d := Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
		var p := Vector3(0, 8.3, 0) + d * Vector3(4.7, 3.8, 4.7) * r.randf_range(0.82, 1.0)
		if i < 34: p = Vector3(cos(i * 0.9) * 0.36, 0.3 + i * 0.12, sin(i * 0.9) * 0.36)
		out.block(Transform3D(Basis.IDENTITY, p), Vector3.ONE * (0.075 if i >= 34 else 0.05), Color("ffc766") if i % 5 else Color("ffe3a4"))
	tree_meshes["fairy"] = out.mesh(null, super.paint("lamps"))
	return tree_meshes.fairy

# --- houses ----------------------------------------------------------------------------------------------------------

static func bays(column: float, row: float, wide: float, tall: float) -> Rect2: return Rect2(column / 16.0 + 0.0003, row / 16.0 + 0.0003, wide / 16.0 - 0.0006, tall / 16.0 - 0.0006)

## One house. `place` = middle of its front on the ground, +z to the street. `ground`: -1 like the floors
## above, 0 shops, 8 doors, 9 the arcade of the Allee, 10 shutters. Storeys do not count the ground floor.
func house_front(place: Transform3D, across: int, storeys: int, style: int, ground: int, tint := Color.WHITE, deep := 12.0, roof := true) -> float:
	var out := batch("fronts")
	var x := place.basis.x
	var z := place.basis.z
	var o := place.origin
	var up := Vector3.UP
	var wide := across * BAY
	var number := rng.randf_range(0.02, 0.98)
	tint.a = number
	var y := 0.0
	if ground == 0:
		_shops(o - x * wide * 0.5, x, z, across, tint)
		y = SHOP
	elif ground > 0:
		var column := 0
		while column < across:
			var n := mini(2 if ground == 10 else 8, across - column)
			var from := 0.0
			var row := 8.0
			if ground == 8: row = 10.0
			elif ground == 9:
				from = 8.0
				row = 10.0
			else:
				from = float((int(number * 40.0) + column / 2) % 8) * 2.0
				row = 11.0
			var a := o + x * (column * BAY - wide * 0.5)
			var tone := tint if ground != 9 else Color(1, 1, 1, number)
			out.quad(a, a + x * n * BAY, a + x * n * BAY + up * SHOP, a + up * SHOP, z, tone, bays(from, row, n, 1))
			column += n
		y = SHOP
	var level := 0
	var base := Vector2((style % 4) * 4.0, (style / 4) * 4.0)
	while level < storeys:
		var h := mini(4, storeys - level)
		var column := 0
		while column < across:
			var n := mini(4, across - column)
			var a := o + x * (column * BAY - wide * 0.5) + up * (y + level * FLOOR)
			var tone := tint
			tone.a = fposmod(number + column * 0.137 + level * 0.071, 0.96) + 0.02
			out.quad(a, a + x * n * BAY, a + x * n * BAY + up * h * FLOOR, a + up * h * FLOOR, z, tone, bays(base.x, base.y + 4 - h, n, h))
			column += n
		level += h
	var tall := y + storeys * FLOOR
	var solid := batch("plain")
	var wall: Color = [Color("8d7f66"), Color("86684c"), Color("6b6962"), Color("a89f88"), Color("7c7a72"), Color("33414e"), Color("5a3226"), Color("918a7c")][style]
	wall = wall * Color(tint.r, tint.g, tint.b, 1.0)
	var back := o - z * deep
	var half := x * wide * 0.5
	for e in [-1.0, 1.0]: solid.quad(o + half * e, back + half * e, back + half * e + up * tall, o + half * e + up * tall, x * e, lit(wall, 0.045))
	solid.quad(back - half, back + half, back + half + up * tall, back - half + up * tall, -z, lit(wall, 0.03))
	if style in [ALTBAU, BALCONIES, GREY] and roof: # A cornice, and tiles behind it.
		solid.block(Transform3D(place.basis, o + up * (tall - 0.05) + z * 0.05), Vector3(wide + 0.1, 0.45, 0.8), wall.lightened(0.18))
		var eave := up * (tall + 0.4)
		var ridge := up * (tall + 3.0)
		var tiles := Color("5e3227") if rng.randf() < 0.6 else Color("3c3e44")
		solid.quad(o - half + eave, o + half + eave, o + half + ridge - z * 2.4, o - half + ridge - z * 2.4, z + up * 0.6, tiles)
		solid.quad(back - half + eave, back + half + eave, back + half + ridge + z * 2.4, back - half + ridge + z * 2.4, -z + up * 0.6, tiles)
		solid.quad(o - half + ridge - z * 2.4, o + half + ridge - z * 2.4, back + half + ridge + z * 2.4, back - half + ridge + z * 2.4, up, Color("2c2c2e"))
		for e in [-1.0, 1.0]: solid.quad(o + half * e + eave, back + half * e + eave, back + half * e + ridge + z * 2.4, o + half * e + ridge - z * 2.4, x * e, wall.darkened(0.2))
		for k in rng.randi_range(1, across / 2): # Somebody under the roof is still awake.
			var d := Transform3D(place.basis, o - z * 1.0 + up * (tall + 0.9) + x * (rng.randi_range(0, across - 1) + 0.5 - across * 0.5) * BAY)
			solid.block(d, Vector3(1.2, 1.25, 1.4), tiles.darkened(0.2))
			solid.quad(d * Vector3(-0.42, 0.2, 0.72), d * Vector3(0.42, 0.2, 0.72), d * Vector3(0.42, 1.05, 0.72), d * Vector3(-0.42, 1.05, 0.72), z, lit(Color("ffcf86"), 0.6) if rng.randf() < 0.5 else Color("14181f"))
	else:
		solid.block(Transform3D(place.basis, (o + back) * 0.5 + up * tall), Vector3(wide + 0.3, 0.7, deep + 0.3), wall.lightened(0.1))
	return tall

## A ground floor full of shops. Each is 4, 3 or 2 windows wide and drawn for that width (SHOP_AT in
## make_art.py), so that no name is ever cut off at the corner of a house.
func _shops(from: Vector3, x: Vector3, z: Vector3, across: int, tint: Color) -> void:
	var left := across
	while left > 0:
		var n := 4 if left == 4 or left > 5 else 3 if left != 2 else 2
		n = mini(n, left) if left > 1 else 2
		# Who lives here follows from the place in the street: never two bakers side by side.
		var number := _corner.x + _corner.y * (across - left)
		var kind := posmod(number + floori(number / 8.0), 8)
		var tile := Vector2(kind % 4 * 4, kind / 4)
		if n == 3: tile = Vector2(kind % 5 * 3, 2 + kind / 5)
		elif n == 2: tile = Vector2(9 + kind * 2, 3) if kind < 3 else Vector2((kind - 3) * 2, 4)
		var a := from + x * (across - left) * BAY
		var b := a + x * minf(n, left) * BAY
		batch("shops").quad(a, b, b + Vector3.UP * SHOP, a + Vector3.UP * SHOP, z, tint, Rect2(tile.x / 16.0 + 0.0003, tile.y * 0.1875 + 0.0006, n / 16.0 - 0.0006, 0.1875 - 0.0012))
		left -= n

## A row of houses. shops = share of them with a shop below.
func _row(road: int, a: float, b: float, side: float, away: float, styles: Array, low: int, high: int, shops := 0.5, gap := 0.0, deep := 12.0) -> void:
	rng.seed = hash([road, roundi(a), side]) # The same houses, whatever else is built or left out.
	var s := a
	while s < b - BAY * 2.0:
		var across := mini(rng.randi_range(4, 7), int((b - s) / BAY))
		if b - s - across * BAY < BAY * 3.0: across = int((b - s) / BAY)
		var wide := across * BAY
		var middle := s + wide * 0.5
		s += wide + (rng.randf_range(3.0, 7.0) if rng.randf() < gap else 0.0)
		var place := beside(road, middle, side * away)
		var ok := true
		for corner in [Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(-0.5, 0, -1), Vector3(0.5, 0, -1), Vector3(0, 0, -0.5)]: ok = ok and is_free(p2(place * Vector3(corner.x * wide, 0, corner.z * deep)), minf(away - 0.7, 20.0) if corner.z == 0.0 else minf(away - 0.7, 9.0))
		if not ok: continue
		var ground := 0 if rng.randf() < shops else (8 if rng.randf() < 0.8 else 10)
		_corner = Vector2i(roundi((middle + side * wide * 0.5) / BAY) + (3 if side > 0.0 else 0), -1 if side > 0.0 else 1)
		house_front(place, across, rng.randi_range(low, high), styles[rng.randi_range(0, styles.size() - 1)], ground, Color.WHITE.lerp([Color("e8d2b4"), Color("c9d4cc"), Color("e2c4b4"), Color("d8d8d8")][rng.randi_range(0, 3)], 0.8).darkened(rng.randf() * 0.12), deep)

## The rest of the city, seen between the houses: blocks with lit windows and nobody in the street.
const DISTRICTS := [[90, 330, -190, -62, 16], [300, 900, -230, -132, 26], [120, 440, 70, 330, 26], [560, 1040, 0, 350, 48], [960, 1060, 40, 350, 6], [960, 1140, -480, -372, 10],
	[1205, 1330, -430, 700, 60], [-400, 1040, 470, 620, 64], [1150, 1200, 450, 700, 6], [880, 1060, 450, 700, 14], [-1000, -760, 380, 620, 14], [-740, -420, 450, 620, 16]]
func _district(index: int) -> void:
	var zone: Array = DISTRICTS[index]
	for i in zone[4]:
		var p := Vector2(rng.randf_range(zone[0], zone[1]), rng.randf_range(zone[2], zone[3]))
		var across := rng.randi_range(5, 9)
		var deep := rng.randi_range(4, 6)
		var storeys := rng.randi_range(4, 7) if rng.randf() < 0.85 else rng.randi_range(9, 13)
		var margin := across * BAY * 0.5 + 9.0
		if not is_free(p, minf(margin + 6.0, 24.0)) or p.distance_to(Berlin.TOWER) < 64.0 or p.distance_to(Berlin.HALL) < 130.0: continue
		for x in [-0.5, 0.0, 0.5]: for z in [-0.5, 0.5]: keep_free(p + Vector2(x * across, z * deep) * BAY)
		var turn := 0.0 if rng.randf() < 0.8 else rng.randf_range(-0.5, 0.5)
		var style: int = [ALTBAU, GREY, SLABS, STONE, GLASS, SLABS, BALCONIES][rng.randi_range(0, 6)]
		var tone := Color(0.72, 0.72, 0.78)
		for facing in 4:
			var half := (deep if facing % 2 == 0 else across) * BAY * 0.5
			var pose := Transform3D(Basis(Vector3.UP, turn + facing * PI * 0.5), Vector3(p.x, -0.1, p.y))
			_curtain(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0, half)), across if facing % 2 == 0 else deep, storeys, style, tone)
		batch("plain").block(Transform3D(Basis(Vector3.UP, turn), Vector3(p.x, storeys * FLOOR - 0.1, p.y)), Vector3(across * BAY + 0.3, 0.8, deep * BAY + 0.3), Color("4a4846"))
	commit("District %d" % index, 850.0)

## Only a front, without a ground floor of its own.
func _curtain(place: Transform3D, across: int, storeys: int, style: int, tint: Color) -> void:
	var x := place.basis.x
	var level := 0
	while level < storeys:
		var h := mini(4, storeys - level)
		var column := 0
		while column < across:
			var n := mini(4, across - column)
			var a := place.origin + x * (column - across * 0.5) * BAY + Vector3.UP * level * FLOOR
			tint.a = rng.randf_range(0.02, 0.98)
			batch("fronts").quad(a, a + x * n * BAY, a + x * n * BAY + Vector3.UP * h * FLOOR, a + Vector3.UP * h * FLOOR, place.basis.z, tint, bays((style % 4) * 4.0, (style / 4) * 4.0 + 4 - h, n, h))
			column += n
		level += h

# --- signs -------------------------------------------------------------------------------------------------------------

## A road sign, lit by its own lamp. Everything here is in German; the hints on screen are not.
func _board(road: int, s: float, lateral: float, size: Vector2, back: Color, lines: Array, foot := 1.4) -> void:
	var pose := frame(road, s, lateral, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, foot, 0)), size, lit(back, 0.42), lines)
	for x in [-size.x * 0.4, size.x * 0.4]: batch("plain").bar(pose * Vector3(x, -0.1, -0.06), pose * Vector3(x, foot + size.y, -0.06), 0.09, Color("6b7376"))
	commit("Board %d %d" % [road, int(s)], 240.0)

func _gantry(road: int, s: float, left: Array, right: Array, view := 400.0) -> void:
	var pose := frame(road, s, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	var out := batch("plain")
	for x in [-5.4, 5.4]: out.bar(pose * Vector3(x, 0, -0.05), pose * Vector3(x, 6.5, -0.05), 0.20, Color("6b7376"))
	out.bar(pose * Vector3(-5.4, 6.3, -0.05), pose * Vector3(5.4, 6.3, -0.05), 0.18, Color("6b7376"))
	for item in [[-2.65, left], [2.65, right]]:
		_panel(pose * Transform3D(Basis.IDENTITY, Vector3(item[0], 4.8, 0)), Vector2(4.9, 1.4), lit(item[1][0], 0.45), [[item[1][1], 0.88, item[1][3] if item[1].size() > 3 else 118, SAIRA, item[1][4] if item[1].size() > 4 else Color.WHITE], [item[1][2], 0.32, 60, SAIRA, item[1][4] if item[1].size() > 4 else Color.WHITE]])
	commit("Gantry %d" % int(s), view)

## Letters on a wall or a roof, without a board.
func letters(pose: Transform3D, text: String, metres: float, color: Color, view := 420.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = load(SAIRA)
	label.font_size = 128
	label.pixel_size = metres / 128.0
	label.outline_size = 0
	label.modulate = color
	label.double_sided = false
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.transform = pose
	label.visibility_range_end = view
	add_child(label)
	return label

## A column with posters around it.
func poster_column(place: Transform3D, first: int) -> void:
	var o := place.origin
	column(o, 0.78, 0.78, 0.7, Color("3d4a44"), 14)
	var out := batch("posters")
	for k in 12:
		var a := TAU * k / 12.0
		var b := TAU * (k + 1) / 12.0
		var u := Vector3(sin(a), 0, cos(a)) * 0.72
		var w := Vector3(sin(b), 0, cos(b)) * 0.72
		var n := (first + k / 4) % 8
		var part := (k % 4) / 4.0
		out.quad(o + u + Vector3.UP * 0.7, o + w + Vector3.UP * 0.7, o + w + Vector3.UP * 2.9, o + u + Vector3.UP * 2.9, u + w, Color.WHITE, Rect2(((n % 4) + part) * 0.25, (n / 4) * 0.5, 0.0625, 0.5))
	column(o + Vector3.UP * 2.9, 0.92, 0.92, 0.24, Color("3d4a44"), 14)
	ball(o + Vector3.UP * 3.14, Vector3(0.86, 0.45, 0.86), Color("3d4a44"), 14, 4, 0.0, 0.5)

func poster(pose: Transform3D, width: float, index: int) -> void:
	var x := pose.basis.x * width * 0.5
	batch("posters").quad(pose.origin - x, pose.origin + x, pose.origin + x + Vector3.UP * width * 1.5, pose.origin - x + Vector3.UP * width * 1.5, pose.basis.z, Color.WHITE, Rect2((index % 4) * 0.25 + 0.001, (index / 4) * 0.5 + 0.001, 0.248, 0.498))

func _flag_beside(road: int, s: float) -> void:
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var p := route.at(road, s, side * (route.half_width(road, s) + rng.randf_range(1.9, 3.2)))
	if is_free(p2(p), 5.0): flag(p, HERE_FLAGS[rng.randi_range(0, HERE_FLAGS.size() - 1)], rng.randf_range(3.0, 4.2), rng.randf_range(1.3, 1.9))

## A sett in the colour of the Wall, two in a row: this is where it stood, across the road.
func wall_line(road: int, s: float) -> void:
	var half := route.half_width(road, s) + 9.0
	var out := batch("plain")
	var pose := frame(road, s, 0.0)
	var x := -half
	while x < half:
		for z in [-0.14, 0.14]: box(pose, Vector3(x, -0.004, z), Vector3(0.24, 0.012, 0.24), lit(Color("a39a8c"), 0.10))
		x += 0.29
	out.quad(pose * Vector3(-3.2, 0.012, -0.9), pose * Vector3(-1.6, 0.012, -0.9), pose * Vector3(-1.6, 0.012, -0.5), pose * Vector3(-3.2, 0.012, -0.5), Vector3.UP, lit(Color("8a6a3a"), 0.1))

# --- stretches --------------------------------------------------------------------------------------------------------------

func _stretch(road: int, a: float, b: float, key: String) -> void:
	var cobbled := key == "berg"
	if key != "bridge": # See Sights.oberbaum.
		if road == Berlin.OUT: # Only its corner: the rest is the street that IN has laid already.
			b = minf(b, route.roads[road].length - berlin.shared_m)
			if b - a < 1.0: return
		var second := road in [Berlin.OUT, Berlin.FROM_VELODROM]
		ribbon(road, a, b, 0.0 if road == Berlin.ROUND else -0.006 if second else -0.012, -1.0, 0.0, 1.0 if cobbled else 0.0, key in ["juni", "allee", "kiez", "gallery", "mitte", "platz"])
		for side in [-1.0, 1.0]:
			var outer := VERGE
			if key == "gallery" and side > 0.0: outer = 1162.0 - Berlin.RIVER.y - 4.0 # Up to the bank.
			_strip(road, a, b, side, -0.05, outer, -0.02 if road == Berlin.ROUND else -0.06 if second else -0.05, Color("5a7a3e") if key == "zoo" else Color("4e6a36") if key in GREEN or key == "drive" or key == "velodrom" and side > 0.0 else Color("67625a"), 0.09)
	match key:
		"viaduct": _viaduct(road, a, b)
		"zoo": _zoo(road, a, b)
		"juni": _juni(road, a, b)
		"stern": _stern(road, a, b)
		"tor": _tor(road, a, b)
		"linden": _linden(road, a, b)
		"alex": _alex(road, a, b)
		"allee": _allee(road, a, b)
		"kiez", "berg": _kiez(road, a, b, cobbled)
		"velodrom", "drive": _velodrom(road, a, b)
		"gallery": _gallery(road, a, b)
		"bridge": _bridge(road, a, b)
		"kreuzberg": _kreuzberg(road, a, b)
		"mitte": _mitte(road, a, b)
		"platz": _platz(road, a, b)
	commit("%s %d %d" % [key, road, int(a)])

## Between Potsdamer Platz and the Zoo, along the arches of the S-Bahn.
func _viaduct(road: int, a: float, b: float) -> void:
	if road != Berlin.ROUND:
		for side in [-1.0, 1.0]: people(road, a, b, side, 0.7, 1, 0.5)
		_lanterns(road, a, b, "whip")
		return
	for side in [-1.0, 1.0]:
		_pavement(road, a, b, side, 3.4)
		people(road, a, b, side, 0.6, 1, 0.75, false, 0.11)
	_lanterns(road, a, b, "whip")
	_row_of_trees(road, a, b, 15.0, 9.5, false, [-1.0])
	_row(road, a, b, -1.0, 17.0, [STONE, GLASS, STONE], 5, 7, 0.4, 0.2)

func _zoo(road: int, a: float, b: float) -> void:
	for side in [-1.0, 1.0]:
		_strip(road, a, b, side, 0.0, 2.4 if a > 190.0 else 1.5, 0.0, Color("8a7a5e"), 0.2)
		people(road, a, b, side, 0.5, 1, 0.55)
	_lanterns(road, a, b, "gas", 0.9)
	_wood(road, a, b, 15.0 if a < 190.0 else 30.0, 48.0, int((b - a) * 1.2))

func _juni(road: int, a: float, b: float) -> void:
	for side in [-1.0, 1.0]:
		_pavement(road, a, b, side, 3.0)
		people(road, a, b, side, 0.6, 1, 0.5 if a < 1100.0 else 0.95, false, 0.11)
		if a > 1200.0:
			barriers(road, a, b, side, 0.35, 0.8)
			people(road, a, b, side, 1.4, 2, 0.8, false, 0.11)
	_lanterns(road, a, b, "allee", 2.4)
	_row_of_trees(road, a, b, 12.0, 11.0)
	_wood(road, a, b, 15.0, 52.0, int((b - a) * 1.1))
	for i in 2: _flag_beside(road, rng.randf_range(a, b))

func _stern(road: int, a: float, b: float) -> void:
	for side in [-1.0, 1.0]:
		_strip(road, a, b, side, 0.0, 0.18, 0.12, Color("a39c8d"), 0.2, 4.0)
		people(road, a, b, side, 0.6, 1, 0.7)
	_lanterns(road, a, b, "whip", 1.2, [1.0])
	_wood(road, a, b, 22.0, 60.0, int((b - a) * 0.8))

func _tor(road: int, a: float, b: float) -> void:
	for side in [-1.0, 1.0]:
		for gap in [[a, minf(b, berlin.tor_s - 8.0)], [maxf(a, berlin.tor_s + 8.0), b]]:
			if gap[1] - gap[0] < 3.0: continue
			barriers(road, gap[0], gap[1], side, 0.5, 0.95)
			people(road, gap[0], gap[1], side, 1.2, 4, 1.0)

func _linden(road: int, a: float, b: float) -> void:
	for side in [-1.0, 1.0]:
		_pavement(road, a, b, side, 6.5)
		people(road, a, b, side, 0.6, 2 if a < 1660.0 else 1, 0.85, false, 0.11)
		if a > 1560.0: _row(road, maxf(a, 1562.0), b, side, 21.0, [ALTBAU, STONE, ALTBAU, ALLEE], 4, 5, 0.75)
	_lanterns(road, a, b, "allee", 2.2)
	_row_of_trees(road, a, b, 11.0, 9.5, true)
	_flag_beside(road, rng.randf_range(a, b))

func _alex(road: int, a: float, b: float) -> void:
	for side in [-1.0, 1.0]:
		_pavement(road, a, b, side, 5.0)
		people(road, a, b, side, 0.6, 2, 0.75, false, 0.11)
	_lanterns(road, a, b, "whip")
	# Rails and the wire of the tram.
	var out := batch("plain")
	var count := maxi(1, ceili((b - a) / 4.0))
	for i in count:
		var s0 := lerpf(a, b, float(i) / count)
		var s1 := lerpf(a, b, float(i + 1) / count)
		for x in [2.4, 3.84]: out.quad(route.at(road, s0, x) + Vector3.UP * 0.01, route.at(road, s1, x) + Vector3.UP * 0.01, route.at(road, s1, x + 0.07) + Vector3.UP * 0.01, route.at(road, s0, x + 0.07) + Vector3.UP * 0.01, Vector3.UP, lit(Color("7a7c7e"), 0.12))
		out.bar(route.at(road, s0, 3.1) + Vector3.UP * 5.6, route.at(road, s1, 3.1) + Vector3.UP * 5.6, 0.025, Color("14171b"))
	if a < 1990.0: _row_of_trees(road, a, b, 14.0, 12.0, true, [1.0])
	_row(road, a, b, 1.0 if a > 1990.0 else -1.0, 19.0, [SLABS, STONE, GLASS], 6, 8, 0.9, 0.0, 14.0)
	if a > 1990.0: _row(road, a, b, -1.0, 19.0, [SLABS, STONE], 6, 8, 0.9, 0.0, 14.0)

func _allee(road: int, a: float, b: float) -> void:
	for side in [-1.0, 1.0]:
		_pavement(road, a, b, side, 9.0)
		barriers(road, a, b, side, 0.35, 0.8)
		people(road, a, b, side, 1.1, 2, 0.8, false, 0.11)
		if absf(a - works.cinema_s) > 48.0 or side > 0.0: _row(road, a, b, side, 25.0, [ALLEE], 7, 8, 1.0, 0.0, 15.0)
	_lanterns(road, a, b, "allee", 2.6)
	_row_of_trees(road, a, b, 13.0, 12.0)
	for i in 2: _flag_beside(road, rng.randf_range(a, b))

## Where people live: old houses, shops that never close, cobbles on the hill.
func _kiez(road: int, a: float, b: float, cobbled: bool) -> void:
	for side in [-1.0, 1.0]:
		_pavement(road, a, b, side, 4.2)
		people(road, a, b, side, 0.6, 2 if cobbled else 1, 0.95 if cobbled else 0.6, false, 0.11)
		_row(road, a, b, side, 9.4, [ALTBAU, BALCONIES, GREY, ALTBAU, BALCONIES], 4, 5, 0.62)
	_lanterns(road, a, b, "cable")
	_row_of_trees(road, a, b, 19.0, 7.0, false, [1.0 if int(a / CHUNK) % 2 else -1.0])
	if cobbled: for i in 3: _flag_beside(road, rng.randf_range(a, b))
	if int(a / CHUNK) % 2: poster_column(beside(road, lerpf(a, b, 0.35), route.half_width(road, a) + 2.6), int(a) % 8)

func _velodrom(road: int, a: float, b: float) -> void:
	if road != Berlin.ROUND: return # See Sights.velodrom.
	_pavement(road, a, b, -1.0, 3.6)
	_strip(road, a, b, 1.0, 0.0, 0.18, 0.12, Color("a39c8d"), 0.2, 4.0)
	people(road, a, b, -1.0, 0.6, 1, 0.7, false, 0.11)
	people(road, a, b, 1.0, 0.7, 1, 0.6)
	_lanterns(road, a, b, "whip")
	_row(road, a, b, -1.0, 12.0, [SLABS, SLABS, BALCONIES, STONE], 5, 7, 0.4, 0.3)

func _gallery(road: int, a: float, b: float) -> void:
	_pavement(road, a, b, -1.0, 4.0)
	_strip(road, a, b, 1.0, 0.0, 2.6, 0.11, Color("8b857a"), 0.3, 4.0)
	people(road, a, b, -1.0, 0.6, 2, 0.7, false, 0.11)
	people(road, a, b, 1.0, 0.5, 1, 0.42, false, 0.11)
	_lanterns(road, a, b, "whip", 1.15, [-1.0])
	_row(road, a, b, -1.0, 16.0, [BRICK, GLASS, BRICK, SLABS], 3, 5, 0.3, 0.3, 14.0)
	_row_of_trees(road, a, b, 14.0, 9.5, false, [-1.0])

func _bridge(road: int, a: float, b: float) -> void:
	people(road, a, b, 1.0, 0.7, 1, 0.8, true, 0.14)

func _kreuzberg(road: int, a: float, b: float) -> void:
	for side in [-1.0, 1.0]:
		_pavement(road, a, b, side, 4.0)
		people(road, a, b, side, 0.6, 1, 0.75, false, 0.11)
	_row(road, a, b, 1.0, 9.4, [GREY, BALCONIES, ALTBAU, GREY], 4, 5, 0.85)
	_row(road, a, b, -1.0, 19.5, [GREY, ALTBAU, BALCONIES], 4, 5, 0.8)
	_lanterns(road, a, b, "whip", 1.15, [1.0])
	if int(a / CHUNK) % 2 == 0: poster_column(beside(road, lerpf(a, b, 0.6), route.half_width(road, a) + 2.7), int(a) % 8)

func _mitte(road: int, a: float, b: float) -> void:
	var here := absf((a + b) * 0.5 - works.checkpoint_s) < 50.0
	for side in [-1.0, 1.0]:
		_pavement(road, a, b, side, 4.0)
		people(road, a, b, side, 0.6, 3 if here else 1, 0.95 if here else 0.7, false, 0.11)
		_row(road, a, b, side, 11.5, [STONE, ALTBAU, GLASS, STONE], 5, 7, 0.75)
	_lanterns(road, a, b, "whip")

func _platz(road: int, a: float, b: float) -> void:
	for side in [-1.0, 1.0]:
		_pavement(road, a, b, side, 5.0)
		people(road, a, b, side, 0.6, 2, 0.8, false, 0.11)
		if a < 4735.0: _row(road, a, minf(b, 4748.0), side, 14.0, [GLASS, STONE, GLASS], 6, 8, 0.6, 0.0, 14.0)
	_lanterns(road, a, b, "whip")
	_flag_beside(road, rng.randf_range(a, b))

# --- the evening itself -----------------------------------------------------------------------------------------------------

## Deep blue above, the glow of the city below. Riders and public still need to be seen.
func open_sky() -> void:
	sky = Environment.new()
	sky.background_mode = Environment.BG_SKY
	sky.sky = Sky.new()
	sky.sky.sky_material = ProceduralSkyMaterial.new()
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("b9c4ee")
	sky.ambient_light_energy = 0.3
	sky.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	moon = DirectionalLight3D.new()
	moon.name = "BerlinMoon"
	moon.rotation_degrees = Vector3(-58, -60, 0)
	moon.light_color = Color("ffdcae") # Not the moon at all: what all those lamps do together.
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.shadow_enabled = false
	moon.hide()

## Fresh from Villers Pratte.
func reset() -> void:
	life.reset()
	_once_more()

## Another lap: the lion has gone home, the sausages are warm again.
func new_lap() -> void:
	life.new_lap()
	_once_more()

func _once_more() -> void:
	for item in sights: item.seen = false
	for post in helpers:
		post.given = false
		post.bottle.show()

func animate(dt: float, ride: Node) -> void:
	if life != null: life.animate(dt, ride)
