extends "res://venues/roubaix/tour/tour_kit.gd"
## Everything beside the road from Roubaix to Ghent and back: hills with their crowds,
## villages, the river, the old city with its three towers and the hall around the track.
const Flanders := preload("res://venues/flanders/flanders_route.gd")
const TERRAIN := preload("res://assets/flanders/terrain.glb")
const CHUNK := 60.0
const YELLOW := Color("face16")
const INK := Color("18191b")
const SAIRA := "res://assets/fonts/Saira-BlackItalic.ttf"
const COUNTRY := ["flanders", "flanders", "flanders", "belgium", "flanders", "belgium", "netherlands", "france", "italy", "denmark"]
const ARCH_ROW := {"kwaremont": 0, "paterberg": 1, "koppenberg": 2, "nokere": 3, "tiegem": 4}
var hills: Flanders ## The same roads, with their hills.
const YACHT_OUT := -21.4 ## Middle of the canal, left of the towpath.
const HELIPAD := Vector3(0, 9.3, -49.0) ## On the yacht, see build_landmarks.py.
var yacht_s := INF
var yacht: Transform3D
var drawbridge: Node3D
var planned := {}
var _trees := {} ## Trees of the fields, by road and stretch.

func plan(way: int) -> void:
	if planned.has(way): return
	if planned.is_empty():
		hills = route as Flanders
		var list := hills.data.trees
		for i in range(0, list.size(), 5):
			var key := Vector2i(int(list[i + 3]), int(list[i + 4] / CHUNK))
			if not _trees.has(key): _trees[key] = []
			_trees[key].append(Vector3(list[i], list[i + 2], list[i + 1]))
		tasks.append_array([_land, _water])
		for p in hills.data.canal: # The canal flows here.
			for shift in [Vector2.ZERO, Vector2(9, 0), Vector2(-9, 0), Vector2(0, 9), Vector2(0, -9)]: keep_free(p + shift)
		for s in range(int(hills.drawbridge.from) - 1, int(hills.drawbridge.to) + 2, 2): # Nobody on the bridge.
			for side in [-1.0, 1.0]: keep_free(p2(route.at(Flanders.BACK, s, side * 5.0)))
		if hills.south_s > 0.0: # No houses where the railway comes.
			for x in range(-10, 136, 6):
				for z in [-3.0, -14.0, -26.0]: keep_free(p2(_bridge_pose() * Vector3(x, 0, z)))
	planned[way] = true
	tasks.append(_ends.bind(way))
	for section in route.roads[way].sections:
		var s: float = section.from
		while s < section.to - 0.01:
			var e := minf((floorf(s / CHUNK) + 1.0) * CHUNK, section.to)
			if section.to - e < 12.0: e = section.to
			tasks.append(_stretch.bind(way, s, e, section.key))
			s = e
	tasks.append_array([_climb_arches.bind(way), _figures.bind(way), _signs.bind(way)])
	if way == Flanders.WAY_OUT:
		tasks.append_array([_kwaremont_village, _paterberg_top, _hall, _towers, _cars_road])
	else:
		var canal := hills.span(Flanders.BACK, "canal")
		yacht_s = canal.from + 300.0
		yacht = frame(Flanders.BACK, yacht_s, YACHT_OUT)
		yacht.origin.y = hills.roads[Flanders.BACK].y(yacht_s) - 1.1
		sight(yacht.origin + Vector3.UP * 6.5, 135.0)
		tasks.append_array([_nokere_village, _yacht, _drawbridge, _south_fork])
	for i in 5: tasks.append(_farms.bind(way, i))

func paint(key: String) -> Material:
	if key not in ["land", "woods"] or materials.has(key): return super.paint(key)
	var shader := ShaderMaterial.new()
	shader.shader = preload("res://venues/flanders/flanders_land.gdshader")
	shader.set_shader_parameter("land", load(HILLS + "land.jpg"))
	shader.set_shader_parameter("grain", load(ART + "asphalt.png"))
	shader.set_shader_parameter("metres", hills.data.size)
	shader.set_shader_parameter("leaves", 1.0 if key == "woods" else 0.0)
	materials[key] = shader
	return shader

func _uv(p: Vector3) -> Vector2: return Vector2(p.x - hills.data.origin.x, p.z - hills.data.origin.y) / hills.data.size

func _ground(p: Vector3) -> Vector3: return Vector3(p.x, hills.land(p2(p)), p.z)

# --- land and water -----------------------------------------------------------------

func _land() -> void:
	var land := TERRAIN.instantiate() as Node3D
	land.name = "FlandersLand"
	for tile: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		var woods := String(tile.name).begins_with("wood")
		tile.material_override = paint("woods" if woods else "land")
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.visibility_range_end = 1500.0
	add_child(land)

func _water() -> void:
	var out := batch("water")
	var b := hills.data.bridge
	var along := Vector2(sin(b.z), -cos(b.z))
	var across := Vector2(cos(b.z), sin(b.z))
	var at := func(k: int, side: float) -> Vector3:
		var away := -540.0 + k * 20.0
		var p: Vector2 = Vector2(b.x, b.y) + across * away + along * (-14.0 * sin(absf(away) / 90.0) * smoothstep(20.0, 120.0, absf(away)) + side * 23.0)
		return Vector3(p.x, hills.data.water_y, p.y)
	for k in 54: out.quad(at.call(k, -1.0), at.call(k, 1.0), at.call(k + 1, 1.0), at.call(k + 1, -1.0), Vector3.UP)
	commit("River", 1200.0)
	for from in range(1, hills.data.canal.size() - 2, 40): _canal(from, mini(from + 40, hills.data.canal.size() - 2))

## A piece of the canal with its banks; the height map is too coarse for an even waterline.
func _canal(from: int, to: int) -> void:
	var course := hills.data.canal
	var road: PackedVector2Array = hills.roads[Flanders.BACK].points
	var water := batch("water")
	var land := batch("land")
	var before := []
	for i in range(from, to + 1):
		var wide: Vector2 = (course[i + 1] - course[i - 1]).normalized().orthogonal()
		var near := 1000
		for k in range(1000, 2700, 8): if road[k].distance_squared_to(course[i]) < road[near].distance_squared_to(course[i]): near = k
		# Beside the towpath the bank stops at its verge; the ramps of the bridge lie over the banks.
		var gap := road[near].distance_to(course[i])
		var beside := near * hills.STEP < float(hills.drawbridge.from) - 75.0
		var row := []
		for side: float in [-1.0, 1.0]:
			var toward := (road[near] - course[i]).normalized().dot(wide * side)
			var widest := (gap - 4.6) / toward if beside and toward > 0.5 else INF
			for k in 5:
				var away := minf([13.8, 15.4, 18.0, 22.0, 27.0][k], widest)
				var p := course[i] + wide * side * away
				var y: float = hills.data.canal_y + (remap(away, 13.8, 15.4, -1.0, 0.05) if away < 15.4 else remap(away, 15.4, 18.0, 0.05, 0.62) if away < 18.0 else 0.62 + 0.025 * (away - 18.0))
				if away > 26.0: y = minf(hills.land(p), hills.data.canal_y + 1.6) - 0.15
				if not beside and gap < 50.0:
					var nearest := INF
					for m in range(near - 60, near + 61, 3): nearest = minf(nearest, road[m].distance_to(p))
					y -= 3.0 * smoothstep(5.1, 4.0, nearest)
				var at := Vector3(p.x, y, p.y)
				row.append([at, _uv(at), Color.WHITE])
			var edge: Vector2 = course[i] + wide * side * 18.5
			row.append(Vector3(edge.x, hills.data.canal_y, edge.y))
		if not before.is_empty():
			for k in [0, 1, 2, 3, 6, 7, 8, 9]: _patch(land, before[k], before[k + 1], row[k + 1], row[k])
			water.quad(before[5], before[11], row[11], row[5], Vector3.UP)
		before = row
	commit("Canal %d" % from, 1200.0)

## Barge with a wheelhouse.
func _barge(place: Transform3D, long: float, hull: Color) -> void:
	var out := batch("plain")
	out.block(place, Vector3(5.2, 1.5, long), hull)
	out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, 1.5, -long * 0.08)), Vector3(4.4, 0.55, long * 0.72), Color("8c3b2e"))
	out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, 1.5, long * 0.40)), Vector3(3.8, 2.3, 4.2), Color("e9e4d6"))
	out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, 2.6, long * 0.40)), Vector3(3.86, 0.8, 4.26), Color("33424c"))
	for end in [[-0.5, -3.2], [0.5, 2.0]]:
		var z: float = long * end[0]
		for side in [-1.0, 1.0]:
			out.triangle(place * Vector3(side * 2.6, 1.5, z), place * Vector3(side * 2.6, 0, z), place * Vector3(0, 1.7, z + end[1]), place.basis.x * side + place.basis.z * signf(end[1]), hull)
		out.triangle(place * Vector3(-2.6, 1.5, z), place * Vector3(2.6, 1.5, z), place * Vector3(0, 1.7, z + end[1]), Vector3.UP, hull.lightened(0.1))

# --- beside the road ----------------------------------------------------------------

## Shaped strip on both sides, from the edge of the road until the open land takes over.
func _verges(road: int, a: float, b: float, mud := 0.2, paved := false) -> void:
	var out := batch("plain" if paved else "land")
	var count := maxi(1, ceili((b - a) / (4.0 if not paved else 3.5)))
	for side in [-1.0, 1.0]:
		var before := []
		for i in count + 1:
			var s := lerpf(a, b, float(i) / count)
			var half := route.half_width(road, s)
			var reach := hills.reach(road, s, side)
			var row := []
			for k in 9 if not hills.in_wedge(road, s, side) else 0:
				var away: float = half + [-0.06, 0.45, 1.3, 2.7, 4.4, 6.6, 9.4][k] if k < 7 else reach + [0.0, 4.0][k - 7]
				if k < 7: away = minf(away, reach - 0.1 * (7 - k))
				var p := route.at(road, s, side * away)
				if k == 0: p.y -= 0.03
				elif road == Flanders.SOUTH: p.y -= 0.02
				if k == 8: p.y = hills.land(p2(p)) - 0.4
				var trampled := mud * (1.0 - smoothstep(0.3, 3.2, away - half)) + 0.12 * mud
				row.append([p, _uv(p), Color(1.0 - trampled, 1, 1) if not paved else Color("827d73").lerp(Color("726e66"), rng.randf())])
			if not before.is_empty() and not row.is_empty():
				for k in 8: _patch(out, before[k], before[k + 1], row[k + 1], row[k])
			before = row

func _field_trees(road: int, a: float, b: float) -> void:
	var kinds := [[], [], []]
	for item in _trees.get(Vector2i(road, int((a + 0.1) / CHUNK)), []):
		var p := Vector3(item.x, 0, item.z)
		if is_free(p2(p), 20.0): kinds[int(item.y)].append(_ground(p))
	for i in 3:
		var places: Array[Vector3] = []
		places.assign(kinds[i])
		trees(["bush", "plane", "poplar"][i], places, 420.0)

## Rows of trees beside the road; `every` metres one, on one or both sides.
func _rows(road: int, a: float, b: float, kind: String, every: float, away: float, sides := [-1.0, 1.0], shadows := false) -> void:
	var places: Array[Vector3] = []
	var s := ceilf(a / every) * every
	while s < b:
		for side in sides:
			var p := route.at(road, s + rng.randf_range(-0.6, 0.6), side * (away + rng.randf_range(-0.4, 0.4)))
			if is_free(p2(p), minf(away - 1.0, 14.0)): places.append(p)
		s += every
	trees(kind, places, VIEW_M, shadows)

func _stretch(road: int, a: float, b: float, key: String) -> void:
	match key:
		"tunnel":
			ribbon(road, a, b)
			commit("%s %d" % [key, int(a)])
			return
		"border": _border(road, a, b)
		"fields": _open_road(road, a, b, 0.22)
		"foot": _foot(road, a, b)
		"plateau": _plateau(road, a, b)
		"descent": _descent(road, a, b)
		"kwaremont": _climb(road, a, b, key, 0.75, 1.0)
		"paterberg": _climb(road, a, b, key, 1.35, 1.0)
		"koppenberg": _hollow(road, a, b, 1.0)
		"nokere": _climb(road, a, b, key, 0.75, 1.0)
		"tiegem": _hollow(road, a, b, 0.6)
		"bridge": _bridge(road, a, b)
		"drawbridge": pass # See _drawbridge: part of the road goes up.
		"city": _city(road, a, b)
		"plaza": _plaza(road, a, b)
		"canal": _towpath(road, a, b)
	if key not in ["city", "plaza", "drawbridge"]: _field_trees(road, a, b)
	commit("%s %d %d" % [key, road, int(a)])

func _border(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	_verges(road, a, b, 0.1)
	var near_wall: float = a if road == Flanders.OUT else route.roads[road].sections[-1].from - b
	for side in [-1.0, 1.0]:
		people(road, a, b, side, 0.7, 1, 0.55 if near_wall < 130.0 else 0.3)
		pavement(road, a, b, side, 1.9)
	if near_wall < 150.0:
		terrace_row(road, a + (16.0 if near_wall < 60.0 and road == Flanders.OUT else 0.0), b - (16.0 if near_wall < 60.0 and road == Flanders.BACK else 0.0), 1.0, 7.4, 2, 0.1)
		terrace_row(road, a + (16.0 if near_wall < 60.0 and road == Flanders.OUT else 0.0), b - (16.0 if near_wall < 60.0 and road == Flanders.BACK else 0.0), -1.0, 7.4, 2, 0.1)

func _open_road(road: int, a: float, b: float, crowd_per_m: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.5)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.7, 1, crowd_per_m)
	if int(a / CHUNK) % 3 == 1 and not (road == Flanders.BACK and absf(a - float(hills.drawbridge.from)) < 110.0): _rows(road, a, b, "poplar", 9.0, 9.0, [1.0 if int(a / CHUNK) % 2 else -1.0], true)

func _foot(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.4)
	for side in [-1.0, 1.0]:
		people(road, a, b, side, 0.7, 2, 0.6)
	barriers(road, a, b, 1.0, 0.4)
	if rng.randf() < 0.7: _cottage_beside(road, lerpf(a, b, 0.5), -1.0 if rng.randf() < 0.5 else 1.0, 11.0)

## Cobbles between banks full of people.
func _climb(road: int, a: float, b: float, key: String, per_m: float, mud: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, mud)
	for side in [-1.0, 1.0]:
		people(road, a, b, side, 0.55, 1, per_m)
		people(road, a, b, side, 1.9, 2, per_m * 0.85)
		if key == "paterberg" and a > hills.span(road, key).from + 90.0: people(road, a, b, side, 3.8, 3, per_m * 0.7)
	for i in 3: _flag_beside(road, rng.randf_range(a, b))
	if key == "paterberg": # The famous fence on the right.
		var out := batch("plain")
		var s := a
		while s < b - 0.1:
			var e := minf(s + 3.0, b)
			var p := route.at(road, s, 9.6)
			var q := route.at(road, e, 9.6)
			out.bar(p - Vector3.UP * 0.2, p + Vector3.UP * 1.2, 0.12, Color("e8e6dc"))
			for y in [0.55, 1.05]: out.bar(p + Vector3.UP * y, q + Vector3.UP * y, 0.09, Color("e8e6dc"))
			s = e

func _flag_beside(road: int, s: float) -> void:
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var p := route.at(road, s, side * (route.half_width(road, s) + rng.randf_range(2.6, 5.5)))
	flag(p, COUNTRY[rng.randi_range(0, COUNTRY.size() - 1)], rng.randf_range(3.0, 4.6), rng.randf_range(1.3, 2.1))

## The Flemish lion lives with the artwork of this road, not with the national flags.
func flag(place: Vector3, country: String, height := 3.4, size := 1.5) -> void:
	if country == "flanders" and not materials.has("flag_flanders"):
		var cloth := ShaderMaterial.new()
		cloth.shader = preload("res://venues/roubaix/tour/tour_flag.gdshader")
		cloth.set_shader_parameter("cloth", load(HILLS + "flag_flanders.png"))
		materials["flag_flanders"] = cloth
	super.flag(place, country, height, size)

## Sunken lane under trees: the Koppenberg, and in asphalt the Tiegemberg.
func _hollow(road: int, a: float, b: float, amount: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.9 * amount)
	var climb := hills.span(road, "koppenberg" if road == Flanders.OUT else "tiegem")
	var up := (a - float(climb.from)) / (float(climb.to) - float(climb.from))
	var dark := up > 0.12 and up < 0.80
	for side in [-1.0, 1.0]:
		people(road, a, b, side, 0.5, 1, 0.95 * amount)
		people(road, a, b, side, 5.0, 2, 1.0 * amount)
	if dark:
		for away in [8.6, 11.8, 15.5]: _rows(road, a, b, "forest", 6.0 if away < 10.0 else 7.5, away, [-1.0, 1.0], away < 10.0)
		_rows(road, a, b, "bush", 5.0, 10.2)
	for i in 2: _flag_beside(road, rng.randf_range(a, b))

func _plateau(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.5)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.7, 2, 0.6)
	# Camper vans that have been here since Thursday.
	var out := batch("plain")
	for i in int((b - a) / 11.0):
		var s := a + 6.0 + i * 11.0
		var p := route.at(road, s, 13.0)
		if not is_free(p2(p), 11.0) or rng.randf() < 0.2: continue
		var lowest := INF
		var highest := -INF
		for corner in [Vector2(-2, 9.6), Vector2(2, 9.6), Vector2(-2, 17.0), Vector2(2, 17.0)]:
			var y := route.at(road, clampf(s + corner.x, 0.0, route.roads[road].length), corner.y).y
			lowest = minf(lowest, y)
			highest = maxf(highest, y)
		if highest - lowest > 0.9: continue # Too steep to sleep here.
		var pose := frame(road, s, 13.0).rotated_local(Vector3.UP, PI * 0.5 + rng.randf_range(-0.12, 0.12))
		pose.origin = p - Vector3.UP * 0.1
		var stripe: Color = [Color("2467a8"), Color("b3342c"), Color("4b8a4e"), Color("d6a221")][rng.randi_range(0, 3)]
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), Vector3(2.2, 2.35, 5.6), Color("eeece4"))
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, 1.05, 0.02)), Vector3(2.24, 0.16, 5.62), stripe)
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, 1.55, 0.1)), Vector3(2.23, 0.6, 3.6), Color("3a4954"))
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0.4, 3.2)), Vector3(2.0, 1.2, 1.0), Color("e6e4dc"))
		for x in [-0.95, 0.95]:
			for z in [-1.8, 2.6]: out.block(pose * Transform3D(Basis.IDENTITY, Vector3(x, 0.05, z)), Vector3(0.24, 0.66, 0.66), Color("1d1f21"))
		out.quad(pose * Vector3(1.1, 2.5, -1.8), pose * Vector3(1.1, 2.5, 1.8), pose * Vector3(3.4, 2.15, 1.8), pose * Vector3(3.4, 2.15, -1.8), Vector3.UP, stripe)
		out.quad(pose * Vector3(1.1, 2.49, -1.8), pose * Vector3(1.1, 2.49, 1.8), pose * Vector3(3.4, 2.14, 1.8), pose * Vector3(3.4, 2.14, -1.8), Vector3.DOWN, stripe.darkened(0.3))
		if rng.randf() < 0.6: flag(pose * Vector3(-0.8, 2.6, -2.4), COUNTRY[rng.randi_range(0, COUNTRY.size() - 1)], 2.8, 1.5)

func _descent(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.35)
	for side in [-1.0, 1.0]: people(road, a, b, side, 1.2, 1, 0.12)
	# Arrows on the outside of the bends.
	var s := a
	while s < b:
		var bend := route.curvature(road, s)
		if absf(bend) > 1.0 / 190.0:
			var pose := frame(road, s, -signf(bend) * (route.half_width(road, s) + 1.7)).rotated_local(Vector3.UP, PI)
			_panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0.75, 0)), Vector2(1.1, 0.8), Color("c42230"), [["»" if bend > 0.0 else "«", 0.44, 200, SAIRA]])
		s += 16.0
	if int(a / CHUNK) % 2: _rows(road, a, b, "plane", 13.0, 8.5, [1.0 if int(a / CHUNK) % 4 == 1 else -1.0], true)

func _bridge(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	var out := batch("plain")
	var count := maxi(1, roundi((b - a) / 3.0))
	for side in [-1.0, 1.0]:
		for i in count:
			var s0 := lerpf(a, b, float(i) / count)
			var s1 := lerpf(a, b, float(i + 1) / count)
			var p := route.at(road, s0, side * 4.25)
			var q := route.at(road, s1, side * 4.25)
			var w: Vector3 = route.right(road, s0) * side
			var up := Vector3.UP
			out.quad(p + up * 0.16, q + up * 0.16, q + w * 1.9 + up * 0.16, p + w * 1.9 + up * 0.16, up, Color("8c887e"))
			out.quad(p, q, q + up * 0.16, p + up * 0.16, -w, Color("b5b0a2"))
			out.quad(p + w * 1.9 + up * 0.2, q + w * 1.9 + up * 0.2, q + w * 1.9 - up * 5.0, p + w * 1.9 - up * 5.0, w, Color("a39d90"))
			out.bar(p + w * 1.75 + up * 0.16, p + w * 1.75 + up * 1.2, 0.09, Color("2f5a48"))
			for y in [0.65, 1.2]: out.bar(p + w * 1.75 + up * y, q + w * 1.75 + up * y, 0.07, Color("2f5a48"))
		people(road, a, b, side, 0.8, 1, 0.9, true, 0.16)
	if hills.span(road, "bridge").to - b < 1.0:
		var d := hills.data.bridge
		var away := Vector3(cos(d.z), 0, sin(d.z))
		var over := Vector3(sin(d.z), 0, -cos(d.z))
		for item in [[46.0, 9.0, 30.0, Color("2b3d50")], [-62.0, -8.0, 26.0, Color("33483a")], [120.0, -2.0, 32.0, Color("4a2e2a")]]:
			var o: Vector3 = Vector3(d.x, hills.data.water_y - 0.5, d.y) + away * item[0] + over * item[1]
			_barge(Transform3D(Basis(Vector3.UP.cross(away), Vector3.UP, away), o), item[2], item[3])

func _towpath(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.3)
	people(road, a, b, 1.0, 0.7, 1, 0.3)
	people(road, a, b, -1.0, 0.8, 1, 0.12)
	_rows(road, a, b, "poplar", 11.0, 6.4, [1.0], true)
	var s := lerpf(a, b, 0.5)
	if int(a / CHUNK) % 2 == 0 and absf(s - yacht_s) > 92.0 and s < yacht_s + 92.0: # Nothing else fits beside the yacht, and before the bridge the way is clear.
		var pose := frame(road, s, -11.0)
		pose.origin.y = hills.roads[road].y(s) - 1.5
		_barge(pose, rng.randf_range(20.0, 32.0), [Color("2b3d50"), Color("33483a"), Color("4a2e2a")][rng.randi_range(0, 2)])

## Longer than a football field, wider than the lock it must have come through: the yacht
## of the GO, organiser of the Tour d'Ambiance. The two friends of the pizza oven are guests.
func _yacht() -> void:
	landmark("yacht.glb", yacht, 900.0)
	var out := batch("yacht_banner")
	# Cloth along the hull, on the side of the road (starboard is -x). The hull is straight here.
	for part in 6:
		var u0 := part / 6.0
		var u1 := (part + 1) / 6.0
		var a := yacht * Vector3(-8.64, 0.55, lerpf(-21.0, 13.0, u0))
		var b := yacht * Vector3(-8.64, 0.55, lerpf(-21.0, 13.0, u1))
		out.quad(a, b, b + Vector3.UP * 3.15, a + Vector3.UP * 3.15, -yacht.basis.x, Color.WHITE, Rect2(u0, 0, u1 - u0, 1))
	commit("Yacht banner", 500.0)
	for line in [["GO", 2.35, 300], ["TOUR D'AMBIANCE", 1.0, 92]]: # Name and home port on the stern.
		var label := Label3D.new()
		label.text = line[0]
		label.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
		label.font_size = line[2]
		label.pixel_size = 0.006
		label.outline_size = 0
		label.modulate = Color("e8b53a")
		label.double_sided = false
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.transform = yacht * Transform3D(Basis(Vector3.UP, PI), Vector3(0, line[1], -59.06))
		label.visibility_range_end = 260.0
		add_child(label)
	# At the railing, with a view of the race.
	var table := yacht * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-7.4, 4.4, -36.5))
	_figure("pizza_friends", load("res://assets/people/pizza_vrienden_statafel.glb"), table, 130.0)
	var guests := {}
	for spot in [[-7.6, 4.4, -29.0], [-7.7, 4.4, -44.0], [-7.6, 4.4, -46.2], [-6.9, 8.02, -30.5], [-6.9, 8.02, -33.5], [-6.6, 8.02, -36.2], [-6.4, 11.42, -24.0], [-6.4, 11.42, -26.6], [-5.4, 14.62, -16.5], [6.0, 8.02, -31.0], [-7.4, 11.42, -6.0], [-7.4, 11.42, 2.0], [-7.6, 8.02, 6.0]]:
		var toward := (-yacht.basis.x - yacht.basis.z * rng.randf_range(0.0, 0.8)).normalized()
		_person(guests, yacht * Vector3(spot[0], spot[1], spot[2]), toward)
	_emit(guests)
	# The man himself, one deck up, arms in the air.
	var host := {}
	Crowd.add_to_group(host, "stand_m_cheer", Transform3D(Basis(yacht.basis.z, Vector3.UP, -yacht.basis.x), yacht * Vector3(-6.7, 8.02, -27.5)), crowd.random_look(rng))
	_emit(host)
	# Mooring lines to the towpath.
	var ropes := batch("plain")
	for item in [[Vector3(-8.3, 4.5, -56.0), -66.0], [Vector3(-8.4, 4.6, 8.0), 20.0], [Vector3(-5.0, 6.2, 40.0), 58.0]]:
		var post := frame(Flanders.BACK, yacht_s + item[1], -5.2)
		ropes.bar(post.origin - Vector3.UP * 0.4, post.origin + Vector3.UP * 0.5, 0.28, Color("33373a"))
		var from: Vector3 = yacht * (item[0] as Vector3)
		var middle := (from + post.origin) * 0.5 - Vector3.UP * 0.7
		ropes.bar(from, middle, 0.07, Color("cfc4a0"))
		ropes.bar(middle, post.origin + Vector3.UP * 0.35, 0.07, Color("cfc4a0"))
	commit("Mooring lines", 160.0)

## Where the towpath ends the road crosses the canal. The yacht has to come through as well,
## so the bridge opens; see flanders_drawbridge.gd.
func _drawbridge() -> void:
	var at := (float(hills.drawbridge.from) + float(hills.drawbridge.to)) * 0.5
	drawbridge = preload("res://venues/flanders/flanders_drawbridge.gd").new()
	ribbon(Flanders.BACK, hills.drawbridge.from, at - drawbridge.HINGE + 0.01)
	ribbon(Flanders.BACK, at + drawbridge.HINGE - 0.01, hills.drawbridge.to)
	add_child(drawbridge)
	drawbridge.build(self, at)
	sight(frame(Flanders.BACK, at, 0.0).origin + Vector3.UP * 6.0, 150.0)

func animate(dt: float, ride: Node) -> void:
	if ride.way == Flanders.WAY_BACK and is_instance_valid(drawbridge): drawbridge.animate(dt, ride)

func bridge_rings(ride: Node) -> bool: return ride.way == Flanders.WAY_BACK and is_instance_valid(drawbridge) and drawbridge.ringing()

# --- houses ----------------------------------------------------------------------------

## Low whitewashed house with a tiled roof; +z of `place` looks at the road.
func _cottage(place: Transform3D, width: float, deep: float, wall := Color("ece7da"), roof := Color("9a4a34"), shutters := Color("2f6048")) -> void:
	var out := batch("plain")
	var tall := 2.9
	var x := place.basis.x * width * 0.5
	var z := place.basis.z * deep * 0.5
	var o := place.origin
	var up := Vector3.UP
	out.block(Transform3D(place.basis, o - up * 1.4), Vector3(width, tall + 1.4, deep), wall)
	out.block(Transform3D(place.basis, o - up * 1.4), Vector3(width + 0.06, 1.9, deep + 0.06), Color("3b3a38"))
	var ridge := o + up * (tall + deep * 0.44)
	for side in [-1.0, 1.0]:
		var eave: Vector3 = o + z * side * 1.08 + up * (tall - 0.12)
		out.quad(eave - x * 1.04, eave + x * 1.04, ridge + x * 1.04, ridge - x * 1.04, z * side + up * deep, roof.lerp(Color("7e3c2c"), rng.randf() * 0.5))
		out.triangle(o + x * side - z + up * tall, o + x * side + z + up * tall, ridge + x * side, x * side, wall.darkened(0.05))
	out.block(Transform3D(place.basis, ridge + x * 0.6 - up * 0.5), Vector3(0.7, 1.3, 0.7), Color("8a4a3a"))
	var n := maxi(2, int(width / 2.6))
	for i in n:
		var at: Vector3 = o + z * 1.004 + x * ((i + 0.5) / n * 2.0 - 1.0)
		var door := i == n / 2
		var px := place.basis.x
		var y0 := 0.35 if door else 1.0
		out.quad(at - px * 0.5 + up * y0, at + px * 0.5 + up * y0, at + px * 0.5 + up * 2.35, at - px * 0.5 + up * 2.35, place.basis.z, shutters if door else Color("41525c"))
		if door: continue
		for side in [-1.0, 1.0]: out.quad(at + px * side * 0.76 - px * 0.24 + up * 0.95 + place.basis.z * 0.02, at + px * side * 0.76 + px * 0.24 + up * 0.95 + place.basis.z * 0.02, at + px * side * 0.76 + px * 0.24 + up * 2.4 + place.basis.z * 0.02, at + px * side * 0.76 - px * 0.24 + up * 2.4 + place.basis.z * 0.02, place.basis.z, shutters)

func _cottage_beside(road: int, s: float, side: float, away: float, wide := 11.0) -> bool:
	var pose := frame(road, s, side * away)
	var z: Vector3 = route.right(road, s) * -side
	pose = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), pose.origin)
	for x in [-0.5, 0.5]:
		if not is_free(p2(pose * Vector3(x * wide, 0, -3.0)), 6.8): return false
	var walls := [Color("ece7da"), Color("e6dcc6"), Color("b8694e"), Color("ddd3bd")]
	_cottage(pose, wide, 6.6, walls[rng.randi_range(0, 3)], Color("9a4a34"), [Color("2f6048"), Color("7a2a2a"), Color("2b4a72")][rng.randi_range(0, 2)])
	return true

func _church(place: Transform3D, brick := Color(0.98, 0.93, 0.88)) -> void:
	var out := batch("facades")
	var skin := cell(GABLE, Rect2(0.03, 0.03, 0.94, 0.94))
	var up := Vector3.UP
	out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, -1.5, -11.0)), Vector3(9.0, 8.5, 18.0), brick, skin)
	var slate := cell(SLATE, Rect2(0.02, 0.02, 0.96, 0.7))
	var plain := batch("plain")
	for side in [-1.0, 1.0]:
		out.quad(place * Vector3(side * 4.8, 6.9, -2.0), place * Vector3(side * 4.8, 6.9, -20.2), place * Vector3(0, 12.2, -20.2), place * Vector3(0, 12.2, -2.0), place.basis.x * side + up, Color.WHITE, slate)
		for i in 4:
			var o: Vector3 = place * Vector3(side * 4.53, 1.8, -5.0 - i * 4.0)
			var z := place.basis.z
			plain.quad(o - z * 0.6, o + z * 0.6, o + z * 0.6 + up * 3.2, o - z * 0.6 + up * 3.2, place.basis.x * side, Color("39464f"))
	out.triangle(place * Vector3(-4.5, 7.0, -20.0), place * Vector3(4.5, 7.0, -20.0), place * Vector3(0, 12.1, -20.0), -place.basis.z, brick, [skin.position, skin.end, skin.get_center()])
	out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, -1.5, 0)), Vector3(5.2, 18.5, 5.2), brick, skin)
	_spire(place * Transform3D(Basis.IDENTITY, Vector3(0, 17.0, 0)), 5.8, 14.0, Color("4a515a"))
	for facing in 4:
		var turn := place * Transform3D(Basis(up, facing * PI * 0.5), Vector3.ZERO)
		plain.quad(turn * Vector3(-0.9, 12.0, 2.63), turn * Vector3(0.9, 12.0, 2.63), turn * Vector3(0.9, 14.8, 2.63), turn * Vector3(-0.9, 14.8, 2.63), turn.basis.z, Color("2c3338"))
		plain.block(turn * Transform3D(Basis.IDENTITY, Vector3(0, 9.4, 2.62)), Vector3(1.7, 1.7, 0.08), Color("e9e4d2"))
	plain.quad(place * Vector3(-0.9, 0, 2.64), place * Vector3(0.9, 0, 2.64), place * Vector3(0.9, 2.9, 2.64), place * Vector3(-0.9, 2.9, 2.64), place.basis.z, Color("503626"))

func _spire(place: Transform3D, width: float, tall: float, color: Color) -> void:
	var out := batch("plain")
	var h := width * 0.5
	for facing in 4:
		var turn := place * Transform3D(Basis(Vector3.UP, facing * PI * 0.5), Vector3.ZERO)
		out.triangle(turn * Vector3(-h, 0, h), turn * Vector3(h, 0, h), turn * Vector3(0, tall, 0), turn.basis.z + Vector3.UP * 0.3, color.darkened(0.04 * facing))

func _village(road: int, a: float, b: float, away: float) -> void:
	for side in [-1.0, 1.0]:
		var s := a + rng.randf_range(0.0, 6.0)
		while s < b:
			var wide := rng.randf_range(8.0, 13.0)
			_cottage_beside(road, s + wide * 0.5, side, away + rng.randf_range(0.0, 2.0), wide)
			s += wide + rng.randf_range(1.0, 7.0)

func _kwaremont_village() -> void:
	var span := hills.span(Flanders.OUT, "kwaremont")
	var a: float = span.from + 380.0
	_village(Flanders.OUT, a, a + 150.0, 11.0)
	var z: Vector3 = route.right(0, a + 178.0)
	var spot := route.at(0, a + 178.0, -19.0)
	_church(Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), spot))
	commit("Kwaremont", 700.0)
	# The big tent, with a barrel organ's worth of colour.
	var s: float = span.to - 70.0
	var tent := frame(0, s, 21.0)
	tent.origin.y = route.at(0, s, 13.0).y
	var out := batch("plain")
	for i in 6:
		var part := tent * Transform3D(Basis.IDENTITY, Vector3(0, 0, -15.0 + i * 6.0))
		var tint := Color("f2efe6") if i % 2 else YELLOW
		out.block(part, Vector3(14.0, 3.1, 5.9), Color("f2efe6"))
		for side in [-1.0, 1.0]: out.quad(part * Vector3(side * 7.2, 3.1, -3), part * Vector3(side * 7.2, 3.1, 3), part * Vector3(0, 6.4, 3), part * Vector3(0, 6.4, -3), part.basis.x * side + Vector3.UP, tint)
	_panel(Transform3D(Basis(Vector3.UP.cross(-route.right(0, s)), Vector3.UP, -route.right(0, s)), route.at(0, s, 13.6) + Vector3.UP * 1.2), Vector2(9.0, 1.5), INK, [["PLOEGENVOORSTELLING VAN DE SPURTERS*", 1.0, 80, SAIRA, YELLOW], ["* VERTREKKEN LATER", 0.4, 60, SAIRA, Color.WHITE]])
	commit("Kwaremont tent", 500.0)

func _paterberg_top() -> void:
	var span := hills.span(Flanders.OUT, "paterberg")
	var pose := frame(0, span.to + 12.0, -13.0)
	_cottage(Transform3D(pose.basis.rotated(Vector3.UP, PI * 0.5), pose.origin), 14.0, 7.0)
	# Big screen on the top, facing the slope.
	var screen := frame(0, span.to - 14.0, 10.5).rotated_local(Vector3.UP, PI - 0.35)
	var out := batch("plain")
	for x in [-3.6, 3.6]: out.bar(screen * Vector3(x, -1.0, 0), screen * Vector3(x, 7.6, 0), 0.25, Color("4a5358"))
	_panel(screen * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 0.1)), Vector2(8.2, 4.6), Color("101a3c"), [["EUROMAX CYCLING LIVE", 3.9, 120, SAIRA, YELLOW], ["LAATSTE METERS", 2.7, 150, SAIRA], ["12,9 %", 1.1, 330, SAIRA, YELLOW]])
	commit("Paterberg top", 600.0)

func _nokere_village() -> void:
	var span := hills.span(Flanders.BACK, "nokere")
	_village(Flanders.BACK, span.from + 130.0, span.to + 40.0, 11.5)
	var s: float = span.to - 60.0
	var z: Vector3 = -route.right(1, s)
	_church(Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), route.at(1, s, 24.0)), Color(1.0, 0.98, 0.94))
	commit("Nokere", 700.0)

func _farms(road: int, i: int) -> void:
	var places := [[330.0, 1.0, 46.0], [1660.0, -1.0, 60.0], [2700.0, 1.0, 55.0], [4250.0, -1.0, 52.0], [4870.0, 1.0, 48.0]] if road == 0 else [[1180.0, 1.0, 44.0], [1700.0, -1.0, 58.0], [2080.0, 1.0, 52.0], [2850.0, -1.0, 54.0], [3760.0, 1.0, 46.0]]
	var pose := frame(road, places[i][0], places[i][1] * places[i][2])
	var o := _ground(pose.origin)
	if is_free(p2(o), 23.0):
		var turn := rng.randf_range(-0.4, 0.4)
		var yard := Transform3D(Basis(Vector3.UP, turn) * pose.basis, o)
		_cottage(yard, 15.0, 7.0)
		_cottage(Transform3D(yard.basis.rotated(Vector3.UP, PI * 0.5), _ground(yard * Vector3(14.0, 0, -10.0))), 18.0, 8.0, Color("a35c44"), Color("83402e"), Color("4a3a2c"))
		var round_trees: Array[Vector3] = []
		for k in 5: round_trees.append(_ground(yard * Vector3(-14.0 + k * 7.0, 0, -22.0 - (k % 2) * 4.0)))
		trees("plane", round_trees, 420.0)
		commit("Farm %d %d" % [road, i], 480.0)
	# Cows come to the wire for a bicycle race.
	var herd: Array[Transform3D] = []
	for k in 11:
		var s: float = places[i][0] + 40.0 + rng.randf_range(0.0, 60.0)
		var p := _ground(route.at(road, s, -places[i][1] * rng.randf_range(20.0, 46.0)))
		if is_free(p2(p), 17.0): herd.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
	scatter(_cow(), herd, "Cows", 260.0)

func _cow() -> ArrayMesh:
	var key := "cow"
	if tree_meshes.has(key): return tree_meshes[key]
	var out := Batch.new()
	var white := Color("eae6dc")
	var spot := Color("3a2a22")
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 0.72, 0)), Vector3(0.66, 0.74, 1.6), white)
	out.block(Transform3D(Basis.IDENTITY, Vector3(0.02, 0.86, 0.28)), Vector3(0.68, 0.62, 0.52), spot)
	out.block(Transform3D(Basis.IDENTITY, Vector3(-0.01, 0.95, -0.52)), Vector3(0.70, 0.52, 0.38), spot)
	out.block(Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, 1.05, 0.98)), Vector3(0.34, 0.40, 0.56), spot)
	out.block(Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, 0.93, 1.24)), Vector3(0.26, 0.26, 0.24), Color("d9b7a4"))
	for x in [-0.24, 0.24]:
		out.block(Transform3D(Basis.IDENTITY, Vector3(x, 1.42, 0.86)), Vector3(0.05, 0.16, 0.05), white)
		for z in [-0.62, 0.62]: out.block(Transform3D(Basis.IDENTITY, Vector3(x, 0, z)), Vector3(0.15, 0.76, 0.16), white)
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 0.56, -0.42)), Vector3(0.34, 0.2, 0.4), Color("d9b7a4"))
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 0.62, -0.84)), Vector3(0.06, 0.78, 0.06), white)
	tree_meshes[key] = out.mesh(null, paint("plain"))
	return tree_meshes[key]

# --- Ghent -------------------------------------------------------------------------------

## Houses with stepped gables; the ridge runs away from the street.
func _gables(road: int, from: float, to: float, side: float, away: float) -> void:
	var fronts := batch("gent_fronts")
	var walls := batch("facades")
	var s := from
	while s < to - 4.0:
		var wide := minf(rng.randf_range(5.4, 6.6), to - s)
		var middle := s + wide * 0.5
		s += wide
		var z: Vector3 = route.right(road, middle) * -side
		var o := route.at(road, middle, side * away) + Vector3.UP * 0.1
		var x := Vector3.UP.cross(z) * wide * 0.5
		if not is_free(p2(o - z * 9.0 + x), away - 0.6) or not is_free(p2(o - z * 9.0 - x), away - 0.6) or not is_free(p2(o), away - 0.6): continue
		var k := rng.randi_range(0, 7)
		var tall := rng.randf_range(11.0, 13.4)
		var uv := Rect2((k % 4) * 0.25 + 0.001, (k / 4) * 0.5 + 0.001, 0.248, 0.498)
		var tint := Color.WHITE.darkened(rng.randf() * 0.12)
		fronts.quad(o - x, o + x, o + x + Vector3.UP * tall, o - x + Vector3.UP * tall, z, tint, uv)
		var eave := Vector3.UP * tall * 0.60
		var ridge := Vector3.UP * tall * 0.955
		var back := o - z * 10.0
		var skin := cell(GABLE, Rect2(0.03, 0.03, 0.9, 0.9))
		var front := o - z * 0.05
		for e in [-1.0, 1.0]:
			walls.quad(front + x * e, back + x * e, back + x * e + eave, front + x * e + eave, x * e, tint, skin)
			walls.quad(front + x * e + eave, back + x * e + eave, back + ridge, front + ridge, x * e + Vector3.UP * 3.0, tint, cell(TILES if k % 3 else SLATE, Rect2(0.02, 0.02, 0.96, 0.8)))
		walls.quad(back + x, back - x, back - x + eave, back + x + eave, -z, tint, skin)

## Pavement, but not across the mouth of another road.
func _kerb(road: int, a: float, b: float, side: float, width: float) -> void:
	var from := a
	var s := a
	while s < b - 0.01:
		var next := minf(s + 2.0, b)
		if hills.in_wedge(road, (s + next) * 0.5, side):
			if s > from: pavement(road, from, s, side, width)
			from = next
		s = next
	if b > from: pavement(road, from, b, side, width)

## The ground between two roads that part: grass, and gravel in the corner.
func _wedge(end: int, paved := false) -> void:
	var item: Dictionary = hills.wedges[end * 2]
	var there: Dictionary = hills.wedges[end * 2 + 1]
	var out := batch("plain" if paved else "land")
	var before := []
	var count := maxi(2, ceili((item.to - item.from) / 3.0))
	for i in count + 1:
		var s := lerpf(item.from, item.to, float(i) / count)
		var other := hills.beside(item.road, s, item.other)
		var a := route.at(item.road, s, item.side * (route.half_width(item.road, s) - 0.06))
		var b := route.at(item.other, other, there.side * (route.half_width(item.other, other) - 0.06))
		var row := []
		if (b - a).dot(route.right(item.road, s) * item.side) > 0.1:
			for k in 6:
				var t := k / 5.0
				var p := a.lerp(b, t) - Vector3.UP * (0.03 + 0.25 * sin(t * PI) * clampf(a.distance_to(b) / 20.0, 0.0, 1.0))
				row.append([p, _uv(p), Color(1.0 - 0.7 * clampf(1.0 - a.distance_to(b) / 9.0, 0.0, 1.0), 1, 1) if not paved else Color("827d73").lerp(Color("726e66"), rng.randf())])
		if not before.is_empty() and not row.is_empty():
			for k in 5: _patch(out, before[k], before[k + 1], row[k + 1], row[k])
		before = row
	commit("Wedge %d" % end, 400.0)

func _city(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0)
	_verges(road, a, b, 0.0, true)
	var square := road == Flanders.OUT and a > _square().x - 8.0 and b < _square().y + 8.0
	for side in [-1.0, 1.0]:
		_kerb(road, a, b, side, 2.4)
		people(road, a, b, side, 0.55, 2 if square else 1, 0.95 if square else 0.7, false, 0.1)
		if square and side < 0.0:
			people(road, a, b, side, 1.9, 3, 0.7, false, 0.1)
			continue
		_gables(road, a, b, side, 7.6)
	lamp(frame(road, (a + b) * 0.5, 6.0).rotated_local(Vector3.UP, -PI * 0.5))
	# Tram rails and their wire.
	var out := batch("plain")
	var count := maxi(1, ceili((b - a) / 3.0))
	for i in count:
		var s0 := lerpf(a, b, float(i) / count)
		var s1 := lerpf(a, b, float(i + 1) / count)
		for x in [-2.9, -1.9]: out.quad(route.at(road, s0, x) + Vector3.UP * 0.012, route.at(road, s1, x) + Vector3.UP * 0.012, route.at(road, s1, x + 0.07) + Vector3.UP * 0.012, route.at(road, s0, x + 0.07) + Vector3.UP * 0.012, Vector3.UP, Color("4a4d50"))
		out.bar(route.at(road, s0, -2.4) + Vector3.UP * 6.2, route.at(road, s1, -2.4) + Vector3.UP * 6.2, 0.02, Color("25282a"))
	if int(a / CHUNK) % 2 == 0: _bunting(road, lerpf(a, b, 0.4))
	else: _flag_beside(road, lerpf(a, b, 0.6))

func _square() -> Vector2:
	var city := hills.span(Flanders.OUT, "city")
	return Vector2(city.from + 146.0, city.from + 300.0)

func _bunting(road: int, s: float) -> void:
	var pose := frame(road, s, 0.0)
	var out := batch("plain")
	for i in 24:
		var u0 := (i / 24.0 - 0.5) * 14.6
		var u1 := ((i + 1) / 24.0 - 0.5) * 14.6
		var p := pose.origin + pose.basis.x * u0 + Vector3.UP * (5.4 + u0 * u0 * 0.02)
		var q := pose.origin + pose.basis.x * u1 + Vector3.UP * (5.4 + u1 * u1 * 0.02)
		for facing in [pose.basis.z, -pose.basis.z]: out.triangle(p, q, (p + q) * 0.5 - Vector3.UP * 0.5, facing, YELLOW if i % 2 else INK)

## Saint Nicholas, the Belfry and Saint Bavo stand in one line, as they really do.
func _towers() -> void:
	var square := _square()
	var stone := Color("b0a48a")
	var up := Vector3.UP
	for item in [[0.10, "nicholas"], [0.50, "belfry"], [0.93, "bavo"]]:
		var out := batch("plain")
		var s := lerpf(square.x, square.y, item[0])
		var z: Vector3 = route.right(0, s)
		var place := Transform3D(Basis(up.cross(z), up, z), route.at(0, s, -36.0))
		var wide := 11.0
		var tall := 42.0
		match item[1]:
			"nicholas":
				tall = 38.0
				out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, -1, -22.0)), Vector3(17.0, 20.0, 34.0), stone.darkened(0.06))
				for side in [-1.0, 1.0]: out.quad(place * Vector3(side * 8.7, 18.9, -5), place * Vector3(side * 8.7, 18.9, -39), place * Vector3(0, 28.0, -39), place * Vector3(0, 28.0, -5), place.basis.x * side + up, Color("565d66"))
				out.triangle(place * Vector3(-8.5, 19, -5), place * Vector3(8.5, 19, -5), place * Vector3(0, 28, -5), place.basis.z, stone)
				_spire(place * Transform3D(Basis.IDENTITY, Vector3(0, tall, 0)), 8.6, 13.0, Color("565d66"))
				for x in [-1.0, 1.0]:
					for y in [-1.0, 1.0]:
						var corner := place * Transform3D(Basis.IDENTITY, Vector3(x * 5.4, 0, y * 5.4))
						out.block(corner, Vector3(2.5, tall + 3.0, 2.5), stone.lightened(0.05))
						_spire(corner * Transform3D(Basis.IDENTITY, Vector3(0, tall + 3.0, 0)), 2.8, 6.0, Color("565d66"))
			"belfry":
				wide = 10.0
				tall = 54.0
				out.block(place * Transform3D(Basis.IDENTITY, Vector3(12.5, -1, -3.0)), Vector3(17.0, 15.0, 15.0), stone.lightened(0.08))
				for side in [-1.0, 1.0]: out.quad(place * Vector3(4.0, 13.9, -3.0 + side * 7.7), place * Vector3(21.2, 13.9, -3.0 + side * 7.7), place * Vector3(21.2, 22.0, -3.0), place * Vector3(4.0, 22.0, -3.0), place.basis.z * side + up, Color("4d545d"))
				out.triangle(place * Vector3(21.0, 14, -10.5), place * Vector3(21.0, 14, 4.5), place * Vector3(21.0, 22, -3), place.basis.x, stone.lightened(0.08))
				for x in [-1.0, 1.0]:
					for y in [-1.0, 1.0]: _spire(place * Transform3D(Basis.IDENTITY, Vector3(x * 4.6, tall, y * 4.6)), 1.8, 7.0, stone)
				_spire(place * Transform3D(Basis.IDENTITY, Vector3(0, tall, 0)), 8.6, 12.0, Color("4d545d"))
				out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, tall + 8.0, 0)), Vector3(3.4, 5.0, 3.4), stone.lightened(0.1))
				_spire(place * Transform3D(Basis.IDENTITY, Vector3(0, tall + 13.0, 0)), 4.0, 11.0, Color("4d545d"))
				# The gilded dragon keeps watch over the city, and today over the race.
				var perch := place * Vector3(0, tall + 23.6, 0)
				var gold := Color("f0c23c")
				var d := route.direction(0, s)
				out.bar(perch, perch + up * 1.0, 0.3, gold)
				out.bar(perch + up * 1.0 - d * 1.9, perch + up * 1.5 + d * 1.2, 0.75, gold)
				out.bar(perch + up * 1.5 + d * 1.2, perch + up * 2.6 + d * 2.1, 0.45, gold)
				out.bar(perch + up * 1.0 - d * 1.9, perch + up * 2.2 - d * 3.4, 0.28, gold)
				for facing in [z, -z]: out.triangle(perch + up * 1.5 + d * 0.9, perch + up * 1.4 - d * 1.1, perch + up * 3.6 - d * 1.0, facing, gold)
			"bavo":
				wide = 13.0
				tall = 52.0
				out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, -1, -26.0)), Vector3(20.0, 24.0, 40.0), stone.darkened(0.03))
				for side in [-1.0, 1.0]: out.quad(place * Vector3(side * 10.2, 22.9, -6), place * Vector3(side * 10.2, 22.9, -46), place * Vector3(0, 32.0, -46), place * Vector3(0, 32.0, -6), place.basis.x * side + up, Color("565d66"))
				for x in [-1.0, 1.0]:
					for y in [-1.0, 1.0]:
						var corner := place * Transform3D(Basis.IDENTITY, Vector3(x * 6.2, 0, y * 6.2))
						out.block(corner, Vector3(2.8, tall + 1.0, 2.8), stone.lightened(0.05))
						_spire(corner * Transform3D(Basis.IDENTITY, Vector3(0, tall + 1.0, 0)), 2.6, 5.5, stone.lightened(0.1))
		out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, -1, 0)), Vector3(wide, tall + 1.0, wide), stone)
		for facing in 4:
			var turn := place * Transform3D(Basis(up, facing * PI * 0.5), Vector3.ZERO)
			for band in 4:
				var y0 := 6.0 + band * (tall - 8.0) / 4.0
				var y1 := y0 + (tall - 8.0) / 4.0 - 2.6
				for x in [-0.21, 0.21]:
					var c := wide * float(x)
					out.quad(turn * Vector3(c - 0.8, y0, wide * 0.5 + 0.04), turn * Vector3(c + 0.8, y0, wide * 0.5 + 0.04), turn * Vector3(c + 0.8, y1, wide * 0.5 + 0.04), turn * Vector3(c - 0.8, y1, wide * 0.5 + 0.04), turn.basis.z, Color("3a4046"))
				out.block(turn * Transform3D(Basis.IDENTITY, Vector3(0, y1 + 1.3, wide * 0.5)), Vector3(wide + 0.3, 0.4, 0.4), stone.lightened(0.14))
		if item[1] == "belfry": out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, tall - 9.0, wide * 0.5 + 0.1)), Vector3(3.8, 3.8, 0.2), gold_leaf())
		commit("Tower " + item[1], 1500.0)

func gold_leaf() -> Color: return Color("e9c95a")

func _plaza(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0)
	_verges(road, a, b, 0.0, true)
	for side in [-1.0, 1.0]:
		barriers(road, a, b, side, 0.4, 0.95)
		people(road, a, b, side, 0.95, 3, 1.0, true)
	var green: Array[Vector3] = []
	for i in 6:
		var p := route.at(road, lerpf(a, b, (i + 0.5) / 6.0), (-1.0 if i % 2 else 1.0) * rng.randf_range(9.0, 15.0))
		if is_free(p2(p), 7.5): green.append(p)
	trees("plane", green, VIEW_M, true)

func _cars_road() -> void:
	ribbon(Flanders.CARS, 8.0, route.roads[Flanders.CARS].length, -0.012)
	_verges(Flanders.CARS, 20.0, route.roads[Flanders.CARS].length, 0.0, true)
	commit("Cars", 300.0)

## The hall around the track, with one door in and one door out.
func _hall() -> void:
	var door: float = hills.span(Flanders.OUT, "tunnel").from # First tunnel of the list ...
	door = route.roads[0].sections[-1].from # ... the last one is the door of the hall.
	var pose := frame(0, door, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	var wall := batch("facades")
	var out := batch("plain")
	var brick := cell(GABLE, Rect2(0.04, 0.04, 0.9, 0.9))
	var z := pose.basis.z
	var up := Vector3.UP
	var tint := Color(1.0, 0.95, 0.90)
	const HALF := 3.9
	const TOP := 4.1
	const LOW := -26.0
	const HIGH := 43.0
	var piece := func(x0: float, x1: float, y0: float, y1: float, uv: Rect2, step: float) -> void:
		var n := maxi(1, roundi((x1 - x0) / step))
		for i in n:
			var p := pose * Vector3(lerpf(x0, x1, float(i) / n), y0, 0)
			var q := pose * Vector3(lerpf(x0, x1, float(i + 1) / n), y0, 0)
			wall.quad(p, q, q + up * (y1 - y0), p + up * (y1 - y0), z, tint, uv)
	piece.call(LOW, -HALF, -1.0, 5.2, brick, 6.0)
	piece.call(HALF, 17.0 - HALF, -1.0, 5.2, brick, 6.0)
	piece.call(17.0 + HALF, HIGH, -1.0, 5.2, brick, 6.0)
	piece.call(-HALF, HALF, TOP, 5.2, brick, 8.0)
	piece.call(17.0 - HALF, 17.0 + HALF, TOP, 5.2, brick, 8.0)
	piece.call(LOW, HIGH, 5.2, 11.0, cell(MILL, Rect2(0.02, 0.02, 0.96, 0.47)), 7.6)
	for i in 12:
		var x := lerpf(LOW, HIGH, i / 11.0)
		if absf(x) > HALF + 1.2 and absf(x - 17.0) > HALF + 1.2: out.block(pose * Transform3D(Basis.IDENTITY, Vector3(x, -1, 0.12)), Vector3(0.9, 12.4, 0.5), Color("d9d0ba"))
	out.block(pose * Transform3D(Basis.IDENTITY, Vector3((LOW + HIGH) * 0.5, 11.0, -0.1)), Vector3(HIGH - LOW + 1.0, 0.8, 1.0), Color("d9d0ba"))
	for mouth in [0.0, 17.0]:
		for side in [-1.0, 1.0]: out.block(pose * Transform3D(Basis.IDENTITY, Vector3(mouth + side * (HALF + 0.3), 0, 0.2)), Vector3(0.7, TOP + 0.5, 0.7), Color("243b55"))
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(mouth, TOP, 0.2)), Vector3(HALF * 2.0 + 1.3, 1.1, 0.7), Color("243b55"))
	# The way out lies in the dark; seen from inside this plate does not exist.
	out.quad(pose * Vector3(17.0 - HALF, 0, -9.0), pose * Vector3(17.0 + HALF, 0, -9.0), pose * Vector3(17.0 + HALF, TOP, -9.0), pose * Vector3(17.0 - HALF, TOP, -9.0), z, Color("1b1d20"))
	for side in [-1.0, 1.0]: out.quad(pose * Vector3(17.0 + side * (HALF + 0.05), 0, 0), pose * Vector3(17.0 + side * (HALF + 0.05), 0, -9.0), pose * Vector3(17.0 + side * (HALF + 0.05), TOP, -9.0), pose * Vector3(17.0 + side * (HALF + 0.05), TOP, 0), pose.basis.x * -side, Color("6f6c64"))
	# Barrel roof with a rounded front.
	var rows := 14
	var middle := (LOW + HIGH) * 0.5
	var arc := func(i: int, depth: float, shrink := 1.0) -> Vector3:
		var t := PI * i / rows
		return pose * Vector3(middle - cos(t) * (HIGH - LOW) * 0.5 * shrink, 11.8 + sin(t) * 9.5 * shrink, depth)
	for i in rows:
		out.triangle(pose * Vector3(middle, 11.8, 0), arc.call(i, 0.0), arc.call(i + 1, 0.0), z, Color("e4dcc8"))
		out.quad(arc.call(i, 0.4), arc.call(i + 1, 0.4), arc.call(i + 1, -62.0), arc.call(i, -62.0), arc.call(i, 0.0) - pose * Vector3(middle, 11.8, 0.0) + arc.call(i + 1, 0.0) - pose * Vector3(middle, 11.8, 0.0), Color("7e8b92") if i % 2 else Color("879499"))
	for x in [LOW, HIGH]: out.quad(pose * Vector3(x, -1, 0), pose * Vector3(x, -1, -62), pose * Vector3(x, 12, -62), pose * Vector3(x, 12, 0), pose.basis.x * signf(x), Color("a5634c"))
	commit("Kuipke", 900.0)
	for line in [["'t KUIPKE", 15.2, 560, Color("243b55")], ["GENT  ·  166⅔ m  ·  SINDS 1922", 12.7, 190, Color("b3342c")]]:
		var label := Label3D.new()
		label.text = line[0]
		label.font = load(SAIRA)
		label.font_size = line[2] / 2
		label.pixel_size = 0.0125
		label.outline_size = 0
		label.modulate = line[3]
		label.double_sided = false
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.transform = Transform3D(pose.basis, pose * Vector3(middle, line[1], 0.12))
		add_child(label)
	for item in [[0.0, "PISTE  ↑"], [17.0, "UIT"]]:
		var label := Label3D.new()
		label.text = item[1]
		label.font = load(SAIRA)
		label.font_size = 110
		label.pixel_size = 0.0065
		label.outline_size = 0
		label.double_sided = false
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.transform = Transform3D(pose.basis, pose * Vector3(item[0], TOP + 0.55, 0.58))
		add_child(label)

# --- ends, arches, signs -------------------------------------------------------------------

func _ends(way: int) -> void:
	var sections := route.roads[way].sections
	var first: Dictionary = sections[0]
	var last: Dictionary = sections[-1]
	tube(way, -44.0, first.to, 3.9, 4.1, true, -BLACK_BEFORE)
	ribbon(way, -BLACK_BEFORE, 0.0)
	commit("Tunnel start %d" % way, 240.0)
	tube(way, last.from, last.to + 44.0, 3.9, 4.1, true, last.to + BLACK_AFTER)
	ribbon(way, last.to, last.to + BLACK_AFTER)
	commit("Tunnel end %d" % way, 240.0)
	var wall: Transform3D
	if way == Flanders.WAY_OUT: wall = frame(way, first.to, 0.0, -Path.ROAD_Y)
	else: wall = frame(way, last.from, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	railway(wall, [0.0], -150.0, 150.0, Color("c8a028") if way == Flanders.WAY_OUT else Color("2467a8"))
	commit("Railway %d" % way, 1100.0)

## Foot of the railway bridge over the road to the Ardennes, +z towards the riders.
func _bridge_pose() -> Transform3D:
	return frame(Flanders.SOUTH, Flanders.UNDER_M, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)

## Straight on under the railway: the short cut to Villers Pratte that is on no map.
func _south_fork() -> void:
	var road := Flanders.SOUTH
	var length := route.roads[road].length
	ribbon(road, 0.5, Flanders.UNDER_M, -0.012)
	_wedge(0, true)
	_verges(road, 0.0, Flanders.UNDER_M - 1.0, 0.0, true)
	for side in [-1.0, 1.0]:
		_kerb(road, 2.0, Flanders.UNDER_M - 0.6, side, 2.0)
		people(road, 4.0, Flanders.UNDER_M - 3.0, side, 0.55, 1, 0.8, false, 0.1)
	_gables(road, 5.0, Flanders.UNDER_M - 4.0, 1.0, 7.4)
	commit("South fork", 420.0)
	tube(road, Flanders.UNDER_M, length + 40.0, 3.9, 4.1, true, length + BLACK_AFTER)
	ribbon(road, Flanders.UNDER_M, length + BLACK_AFTER)
	commit("South tunnel", 260.0)
	var pose := _bridge_pose()
	railway(pose, [0.0], -7.0, 132.0, Color("8e1628"), 100.0)
	commit("South railway", 900.0)
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 4.95, 0.3)), Vector2(8.4, 1.75), Color("8e1628"), [["VILLERS PRATTE", 1.0, 190, SAIRA], ["ARDENNEN", 0.32, 110, SAIRA, YELLOW]])
	commit("South name", 420.0)
	_gantry(Flanders.BACK, hills.south_s - 36.0, [Color("123a7c"), "↖  ROUBAIX", "VLAAMSE HELLINGEN"], [Color("8e1628"), "ARDENNEN  ↑", "VILLERS PRATTE  ·  VÉLODROME"])
	_board(Flanders.BACK, hills.south_s - 150.0, 5.8, Vector2(2.7, 1.25), Color("8e1628"), [["VILLERS PRATTE", 0.80, 78, SAIRA], ["rechtdoor, onder de brug", 0.34, 50, SAIRA, YELLOW]])

func _climb_arches(way: int) -> void:
	for item in route.sectors:
		if item.road != way: continue
		arch(way, item.from - 2.0, ARCH_ROW[item.key], 0, 0.0, false, "hill_arches")
		arch(way, item.to + 1.0, ARCH_ROW[item.key], 1, 0.0, false, "hill_arches")
		commit("Arch " + item.key, 420.0)
	if way == Flanders.WAY_OUT:
		arch(way, 128.0, 6, 1, 0.0, false, "hill_arches")
		commit("Border arch", 420.0)
		arch(way, hills.span(way, "plaza").from + 6.0, 5, 2, 0.0, false, "hill_arches")
		commit("Ghent arch", 420.0)

func _board(road: int, s: float, lateral: float, size: Vector2, back: Color, lines: Array, foot := 1.3) -> void:
	var pose := frame(road, s, lateral, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, foot, 0)), size, back, lines)
	for x in [-size.x * 0.4, size.x * 0.4]: batch("plain").bar(pose * Vector3(x, -0.8, -0.06), pose * Vector3(x, foot + size.y, -0.06), 0.09, Color("6b7376"))
	commit("Board %d %d" % [road, int(s)], 220.0)

## Two signs over the road: which way, and how far. All signs speak the language of the place: French in
## Roubaix and the Ardennes (where Gent is Gand), Dutch in Flanders. The hint on screen is in the language of the player.
func _gantry(road: int, s: float, left: Array, right: Array, view := 380.0) -> void:
	var pose := frame(road, s, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	var out := batch("plain")
	for x in [-5.0, 5.0]: out.bar(pose * Vector3(x, -0.6, -0.05), pose * Vector3(x, 6.3, -0.05), 0.20, Color("6b7376"))
	out.bar(pose * Vector3(-5.0, 6.1, -0.05), pose * Vector3(5.0, 6.1, -0.05), 0.18, Color("6b7376"))
	for item in [[-2.5, left], [2.5, right]]:
		_panel(pose * Transform3D(Basis.IDENTITY, Vector3(item[0], 4.7, 0)), Vector2(4.6, 1.3), item[1][0], [[item[1][1], 0.82, item[1][3] if item[1].size() > 3 else 118, SAIRA], [item[1][2], 0.30, 60, SAIRA]])
	commit("Gantry", view)

func _signs(way: int) -> void:
	var blue := Color("123a7c")
	if way == Flanders.WAY_OUT:
		_board(way, 82.0, 5.6, Vector2(2.6, 1.25), blue, [["GENT  52", 0.82, 120, SAIRA], ["OUDENAARDE  27", 0.36, 72, SAIRA]])
		_board(way, 90.0, 5.6, Vector2(2.3, 0.75), Color("d8c39a"), [["binnendoor: 6 km !", 0.37, 74, SAIRA, Color("7a2a2a")]])
		_board(way, 4780.0, 5.8, Vector2(2.4, 1.1), blue, [["GENT", 0.72, 120, SAIRA], ["CENTRUM  1", 0.28, 70, SAIRA]])
	else:
		_board(way, 640.0, 5.0, Vector2(2.4, 1.1), blue, [["ROUBAIX", 0.72, 104, SAIRA], ["via NOKERE", 0.28, 66, SAIRA]])
		var border: Dictionary = hills.span(way, "border")
		_board(way, border.from + 40.0, 5.6, Vector2(2.4, 1.5), Color("173f95"), [["★ ★ ★", 1.2, 80, SAIRA, YELLOW], ["FRANCE", 0.62, 130, SAIRA]])
		_board(way, border.from + 70.0, -5.6, Vector2(2.6, 1.1), Color("1a1b1d"), [["L'ENFER VOUS ATTEND", 0.72, 62, SAIRA, Color("d2dc28")], ["ROUBAIX  1", 0.30, 80, SAIRA]])
	# Hand-made signs above the crowd on the climbs.
	for item in route.sectors:
		if item.road != way: continue
		for i in 9:
			var s: float = lerpf(item.from + 12.0, item.to - 8.0, (i + rng.randf() * 0.7) / 9.0)
			var side := -1.0 if i % 2 else 1.0
			var pose := frame(way, s, side * (route.half_width(way, s) + 1.5)).rotated_local(Vector3.UP, PI + side * 0.5)
			var index := 8 + (i * 3 + int(item.from)) % 8
			var o := pose.origin + Vector3.UP * 2.1
			var x := pose.basis.x * 0.72
			batch("hill_boards").quad(o - x, o + x, o + x + Vector3.UP * 0.36, o - x + Vector3.UP * 0.36, pose.basis.z, Color.WHITE, board_uv(index))
		commit("Hand-made " + item.key, 130.0)

func _figures(way: int) -> void:
	var barman := preload("res://assets/bars/hosts/sjampanje_tooguitbater.glb")
	var waiter := preload("res://assets/bars/hosts/sjampanje_plateauuitbater.glb")
	if way == Flanders.WAY_OUT:
		_helper("Tooguitbater Kwaremont", barman, way, hills.span(way, "kwaremont").to - 40.0, 1.0)
		_helper("Plateauuitbater Koppenberg", waiter, way, hills.span(way, "koppenberg").from - 60.0, -1.0)
	else: _helper("Tooguitbater Nokere", barman, way, hills.span(way, "nokere").from - 40.0, 1.0)
