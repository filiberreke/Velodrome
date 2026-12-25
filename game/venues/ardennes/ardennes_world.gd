extends "res://venues/flanders/flanders_world.gd"
## Everything beside the roads around Villers Pratte: the motorway over La Redoute and the
## champagne bar on its top, spruce woods, the high fens with the stones of the winners, the
## old circuit, the waterfall, the town with its abbey and carnival, and the Vélodrome.
## What moves lives in ardennes_life.gd, the attic in ardennes_attic.gd.
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const Life := preload("res://venues/ardennes/ardennes_life.gd")
const Attic := preload("res://venues/ardennes/ardennes_attic.gd")
const LAND := preload("res://assets/ardennes/terrain.glb")
const FOLDER := "res://assets/ardennes/"
const BAR := preload("res://scenes/bars/SjampanjeBar.tscn")
const Kiosks := preload("res://branded_kiosks.gd")
const SLATE_BLUE := Color("4b525c")
const WINE := Color("8e1628")
const STONE := Color("9a9284")
const HERE_FLAGS := ["belgium", "belgium", "belgium", "netherlands", "france", "slovenia", "spain", "italy", "great_britain", "germany"]
const ARCHES := {"redoute": 0, "rosier": 1, "stockeu": 2, "faucons": 3}
## The stones along the high fens: who won the oldest classic more than once.
const WINNERS := [["LÉON HOUA", "1892 · 1893 · 1894"], ["ALFONS SCHEPERS", "1929 · 1931 · 1935"], ["FRED DE BRUYNE", "1956 · 1958 · 1959"], ["EDDY MERCKX", "1969 · 71 · 72 · 73 · 75"], ["BERNARD HINAULT", "1977 · 1980"],
	["SEAN KELLY", "1984 · 1989"], ["MORENO ARGENTIN", "1985 · 86 · 87 · 91"], ["MICHELE BARTOLI", "1997 · 1998"], ["PAOLO BETTINI", "2000 · 2002"], ["ALEJANDRO VALVERDE", "2006 · 08 · 15 · 17"],
	["PHILIPPE GILBERT", "2011"], ["ANNA VAN DER BREGGEN", "2017 · 2018"], ["ANNEMIEK VAN VLEUTEN", "2019 · 2022"], ["DEMI VOLLERING", "2021 · 2023 · 2026"], ["REMCO EVENEPOEL", "2022 · 2023"], ["TADEJ POGAČAR", "2021 · 24 · 25 · 26"]]
const PAINTED := [["ALLEZ", 0.0], ["PHIL", 0.0], ["PHIL", 0.0], ["PHIL", 0.0], ["LOTTE", -0.6], ["REMCO", 0.7], ["WOUT", -0.5], ["TADEJ", 0.6], ["DEMI", -0.4], ["ALLEZ TIM", 0.0]]

var ardennes: Ardennes
var life: Life
var attic: Attic
var snow := -1.0
var later: Array[Callable] = [] ## Roads you may still choose: built while you ride.
var _planned := {}
var chalet: Transform3D
var helipad := Vector3(28, 4.0, 0.5) ## On the chalet; see build_ardennes.py.
var halt_s := 0.0 ## The old station beside the way around the Stockeu.
var chalet_s := 0.0
var bar_s := 0.0
var fall: Transform3D
var monument_s := 0.0
var hut_name: Label3D

func plan(way: int) -> void:
	if planned.has(way): return
	if planned.is_empty():
		hills = route as Flanders
		ardennes = route as Ardennes
		board_art = "ard_boards"
		var list := hills.data.trees
		for i in range(0, list.size(), 5):
			var key := Vector2i(int(list[i + 3]), int(list[i + 4] / CHUNK))
			if not _trees.has(key): _trees[key] = []
			_trees[key].append(Vector3(list[i], list[i + 2], list[i + 1]))
		_choose_places()
		life = Life.new()
		add_child(life)
		attic = Attic.new()
		add_child(attic)
		tasks.append_array([_land, _water, life.build.bind(self)])
	planned[way] = true
	tasks.append_array(later)
	later.clear()
	var near := 150.0
	match way:
		Ardennes.WAY_OUT:
			_plan(tasks, Ardennes.OUT, 0.0, INF)
			_plan(tasks, Ardennes.LOOP, route.roads[Ardennes.LOOP].length - near, INF)
		Ardennes.WAY_BACK:
			_plan(tasks, Ardennes.BACK, 0.0, INF)
			_plan(tasks, Ardennes.LOOP, 0.0, near)
			_plan(tasks, Ardennes.VALLEY, 0.0, near)
			_plan(later, Ardennes.VALLEY, 0.0, INF)
			_plan(later, Ardennes.LOOP, 0.0, INF)
			_plan(later, Ardennes.OUT, ardennes.join_s - near, INF)
		Ardennes.WAY_VALLEY:
			_plan(tasks, Ardennes.BACK, 0.0, ardennes.valley_s + near)
			_plan(tasks, Ardennes.VALLEY, 0.0, INF)
			_plan(tasks, Ardennes.BACK, ardennes.valley_join_s - near, INF)
		Ardennes.WAY_LOOP:
			_plan(tasks, Ardennes.BACK, 0.0, ardennes.fork_s + near)
			_plan(tasks, Ardennes.VALLEY, 0.0, near)
			_plan(tasks, Ardennes.LOOP, 0.0, INF)
			_plan(tasks, Ardennes.OUT, ardennes.join_s - near, INF)

## Whatever may still be needed goes to the end of the queue.
func plan_rest() -> void:
	tasks.append_array(later)
	later.clear()

func _choose_places() -> void:
	bar_s = hills.span(Ardennes.OUT, "plateau").from + 34.0
	monument_s = hills.span(Ardennes.BACK, "stockeu").to + 34.0
	chalet_s = hills.span(Ardennes.OUT, "circuit").from + 250.0
	halt_s = hills.span(Ardennes.VALLEY, "ravel").from + 330.0
	for x in [-5.0, 5.0]: reserved.append(p2(route.at(Ardennes.BACK, ardennes.valley_s - 36.0, x)))
	for k in 12: reserved.append(p2(route.at(Ardennes.BACK, route.roads[Ardennes.BACK].sections[-1].from - 17.0 + k * 1.4, 4.6)))
	var at := frame(Ardennes.OUT, chalet_s, 88.0)
	var toward: Vector3 = (route.at(Ardennes.OUT, chalet_s - 70.0) - at.origin) * Vector3(1, 0, 1)
	chalet = Transform3D(Basis(Vector3.UP.cross(toward.normalized()), Vector3.UP, toward.normalized()), at.origin)
	chalet.origin.y = maxf(hills.land(p2(at.origin)), route.at(Ardennes.OUT, chalet_s).y - 3.0) + 1.5
	var here := frame(Ardennes.OUT, hills.data.marks.fall, -25.0)
	var out: Vector3 = route.right(Ardennes.OUT, hills.data.marks.fall)
	fall = Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), here.origin - Vector3.UP * 1.4)
	for spot in [[Ardennes.OUT, bar_s, 9.0], [Ardennes.OUT, bar_s + 9.0, 9.0], [Ardennes.OUT, bar_s - 9.0, 9.0], [Ardennes.BACK, monument_s, -7.5], [Ardennes.OUT, hills.data.marks.attic, -9.0], [Ardennes.OUT, hills.data.marks.attic + 7.0, -9.0], [Ardennes.OUT, hills.data.marks.attic - 7.0, -9.0]]:
		reserved.append(p2(route.at(spot[0], spot[1], spot[2])))
		for k in 5: keep_free(p2(route.at(spot[0], spot[1] + (k - 2) * 2.0, spot[2])))
	sight(route.at(Ardennes.OUT, hills.data.marks.attic + 1.0, -9.5) + Vector3.UP * 1.35, 46.0)
	var zoo: float = hills.span(Ardennes.OUT, "foot").from + 34.0
	for s in [zoo - 8.0, zoo + 9.0]: sight(route.at(Ardennes.OUT, s, 12.5) + Vector3.UP * 2.9, 40.0)
	for k in 14: keep_free(p2(route.at(Ardennes.OUT, zoo - 14.0 + k * 2.4, 13.0)))
	sight(route.at(Ardennes.OUT, bar_s + 1.0, 9.0) + Vector3.UP * 1.5, 42.0)
	sight(chalet.origin + Vector3.UP * 5.0, 150.0)
	sight(fall.origin + Vector3.UP * 7.0, 95.0)
	var square := _square_span()
	sight(route.at(Ardennes.OUT, (square.x + square.y) * 0.5, -60.0) + Vector3.UP * 9.0, 92.0)
	sight(route.at(Ardennes.BACK, monument_s, -7.5) + Vector3.UP * 2.0, 40.0)
	for side in [-9.5, 8.2]: sight(route.at(Ardennes.VALLEY, halt_s, side) + Vector3.UP * 2.0, 46.0)
	# Nothing and nobody between the road and the window of the attic.
	for k in 14:
		var s: float = hills.data.marks.attic - 15.6 + k * 2.4
		for lateral in [-4.0, -5.2]: reserved.append(p2(route.at(Ardennes.OUT, s, lateral)))
		keep_free(p2(route.at(Ardennes.OUT, s, -8.0)))
	for x in range(-16, 17, 4): keep_free(p2(fall * Vector3(x, 0, 6)))

func _plan(list: Array[Callable], road: int, from: float, to: float) -> void:
	for section in route.roads[road].sections:
		var s: float = section.from
		while s < section.to - 0.01:
			var e := minf((floorf(s / CHUNK) + 1.0) * CHUNK, section.to)
			if section.to - e < 12.0: e = section.to
			var key := Vector2i(road, roundi(s))
			if not _planned.has(key) and e > from and s < to:
				_planned[key] = true
				list.append(_stretch.bind(road, s, e, section.key))
				for extra in _extras(road): # What stands along this stretch.
					if extra[0] >= s and extra[0] < e: list.append(extra[1])
			s = e

func _extras(road: int) -> Array:
	var marks: Dictionary = hills.data.marks
	var last := route.roads[road].length
	match road:
		Ardennes.OUT:
			return [[0.0, _ends.bind(0)], [0.0, _portal_out], [70.0, _signs.bind(0)], [hills.span(road, "redoute").from + 1.0, _climb_arches.bind(0)], [marks.viaduct, _viaduct], [hills.span(road, "foot").from + 20.0, _zoo], [hills.span(road, "redoute").from + 260.0, _names],
				[bar_s, _champagne], [marks.attic - 60.0, attic.build.bind(self)], [hills.span(road, "fagnes").from + 5.0, _milestones.bind(road)], [chalet_s - 130.0, _chalet], [marks.fall - 90.0, _waterfall], [hills.span(road, "circuit").from + 30.0, _circuit_start],
				[hills.span(road, "town").from + 5.0, _abbey], [hills.span(road, "town").from + 140.0, _square_life], [last - 170.0, _velodrome], [last - 170.0, _cars_road], [last - 170.0, _signs.bind(3)], [ardennes.join_s - 60.0, _wedge.bind(1)], [ardennes.join_s - 60.0, _rosier_arch]]
		Ardennes.BACK:
			return [[0.0, _velodrome], [80.0, _signs.bind(1)], [180.0, _town_exit], [ardennes.valley_s - 60.0, _valley_signpost], [last - 80.0, _side_street], [hills.span(road, "stockeu").from + 1.0, _climb_arches.bind(1)], [monument_s, _monument], [ardennes.fork_s - 30.0, _wedge.bind(0)], [ardennes.fork_s - 60.0, _signpost], [last - 200.0, _ends.bind(1)], [last - 200.0, _signs.bind(2)], [hills.span(road, "faucons").from - 30.0, _figures.bind(1)]]
		Ardennes.VALLEY:
			return [[0.0, _wedge.bind(2)], [70.0, _railway_signs], [halt_s - 20.0, _halt], [last - 150.0, _wedge.bind(3)]]
		_:
			return [[90.0, _milestones.bind(road)], [1500.0, _milestones.bind(road + 10)], [1000.0, _doyenne_board]]

func _figures(_way: int) -> void:
	_helper("Plateauuitbater Faucons", preload("res://assets/bars/hosts/sjampanje_plateauuitbater.glb"), Ardennes.BACK, hills.span(Ardennes.BACK, "faucons").from - 20.0, 1.0)

# --- materials --------------------------------------------------------------------------

func paint(key: String) -> Material:
	if materials.has(key): return materials[key]
	var shader := ShaderMaterial.new()
	match key:
		"land", "woods":
			shader.shader = preload("res://venues/ardennes/ardennes_land.gdshader")
			shader.set_shader_parameter("land", load(FOLDER + "land.jpg"))
			shader.set_shader_parameter("grain", load(ART + "asphalt.png"))
			shader.set_shader_parameter("metres", hills.data.size)
			shader.set_shader_parameter("leaves", 1.0 if key == "woods" else 0.0)
		"needles":
			shader.shader = preload("res://venues/ardennes/ardennes_needles.gdshader")
			shader.set_shader_parameter("grain", load(ART + "asphalt.png"))
		"plain", "facades", "ard_fronts":
			shader.shader = preload("res://venues/ardennes/ardennes_solid.gdshader")
			shader.set_shader_parameter("grain", load(ART + "asphalt.png"))
			if key != "plain": shader.set_shader_parameter("skin", load((FOLDER if key == "ard_fronts" else ART) + key + ".png"))
			shader.set_shader_parameter("glow", 0.9 if key == "ard_fronts" else 0.35)
		"ard_arches", "ard_boards":
			var cloth := StandardMaterial3D.new()
			cloth.vertex_color_use_as_albedo = true
			cloth.vertex_color_is_srgb = true
			cloth.roughness = 0.9
			cloth.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			cloth.albedo_texture = load(FOLDER + key + ".png")
			cloth.emission_enabled = true
			cloth.emission_texture = cloth.albedo_texture
			cloth.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			cloth.emission = Color.WHITE
			cloth.emission_energy_multiplier = 0.32
			materials[key] = cloth
			return cloth
		"indoor": # Vertex colours that no snow falls on.
			var room := StandardMaterial3D.new()
			room.vertex_color_use_as_albedo = true
			room.vertex_color_is_srgb = true
			room.roughness = 0.9
			materials[key] = room
			return room
		"falling":
			shader.shader = preload("res://venues/ardennes/ardennes_water.gdshader")
			shader.set_shader_parameter("grain", load(ART + "asphalt.png"))
		_: return super.paint(key)
	shader.set_shader_parameter("snow", maxf(snow, 0.0))
	materials[key] = shader
	return shader

## 0 = spring, 1 = everything white.
func set_snow(value: float) -> void:
	if is_equal_approx(value, snow): return
	snow = value
	for key in materials:
		if materials[key] is ShaderMaterial: materials[key].set_shader_parameter("snow", value)
	if life != null: life.set_snow(value)

# --- land and water ------------------------------------------------------------------------

func _land() -> void:
	var land := LAND.instantiate() as Node3D
	land.name = "ArdennesLand"
	for tile: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		tile.material_override = paint("woods" if String(tile.name).begins_with("wood") else "land")
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.visibility_range_end = 1300.0
	add_child(land)

## The Amblève runs beside the first village.
func _water() -> void:
	var river := hills.span(Ardennes.OUT, "river")
	var out := batch("water")
	var s: float = river.from - 40.0
	while s < river.to + 45.0:
		var p := [route.at(0, s, -6.0), route.at(0, s + 15.0, -6.0), route.at(0, s + 15.0, -36.0), route.at(0, s, -36.0)]
		for i in 4: p[i].y = hills.roads[0].y(clampf(s, river.from, river.to)) - 1.1
		out.quad(p[0], p[1], p[2], p[3], Vector3.UP)
		s += 15.0
	commit("Ambleve", 700.0)

# --- roads --------------------------------------------------------------------------------------

func ribbon(road: int, from: float, to: float, y := 0.0, half := -1.0, offset := 0.0, cobbles := -1.0, line := false) -> void:
	# Where the loop touches another road it lies a finger lower.
	var low := y
	if road in [Ardennes.LOOP, Ardennes.VALLEY] and (from < 40.0 or to > route.roads[road].length - 40.0): low -= 0.014
	super.ribbon(road, from, to, low, half, offset, cobbles, line)

func _verges(road: int, a: float, b: float, mud := 0.2, paved := false) -> void:
	var out := batch("plain" if paved else "land")
	var count := maxi(1, ceili((b - a) / (4.0 if not paved else 7.0)))
	var gap: float = hills.data.marks.attic
	var mouth: float = route.more_cars[0].s
	var turning := Vector2(mouth + 3.0, mouth + 23.0)
	for side in [-1.0, 1.0]:
		var before := []
		for i in count + 1:
			var s := lerpf(a, b, float(i) / count)
			var half := route.half_width(road, s)
			var reach := hills.reach(road, s, side)
			var drop := 0.0
			if road == Ardennes.OUT and side < 0.0: drop = smoothstep(17.0, 11.0, absf(s - gap)) # The house with the attic.
			var row := []
			if not ardennes.in_wedge(road, s, side):
				for k in 9:
					var away: float = half + [-0.06, 0.45, 1.3, 2.7, 4.4, 6.6, 9.4][k] if k < 7 else reach + [0.0, 4.0][k - 7]
					if k < 7: away = minf(away, reach - 0.1 * (7 - k))
					var p := route.at(road, s, side * away)
					if k == 0: p.y -= 0.03
					elif paved and road != Ardennes.OUT: p.y -= 0.06 if road == Ardennes.DRIVE else 0.035 # Never over the road that it leaves.
					if k > 0 and side > 0.0 and road == Ardennes.BACK and s > turning.x and s < turning.y: p.y -= 0.16 # Here the side street crosses it.
					if k == 8: p.y = hills.land(p2(p)) - 0.4
					elif drop > 0.0 and k > 1: p.y = lerpf(p.y, minf(p.y, hills.land(p2(p)) + 0.3), drop * smoothstep(1.0, 4.0, away - half))
					var trampled := mud * (1.0 - smoothstep(0.3, 3.2, away - half)) + 0.12 * mud
					row.append([p, _uv(p), Color(1.0 - trampled, 1, 1) if not paved else Color("827d73").lerp(Color("726e66"), rng.randf())])
			if not before.is_empty() and not row.is_empty():
				for k in 8: _patch(out, before[k], before[k + 1], row[k + 1], row[k])
			before = row

## The ground between two roads that part: grass, and gravel in the corner.
func _wedge(end: int) -> void:
	var item: Dictionary = ardennes.wedges[end * 2]
	var there: Dictionary = ardennes.wedges[end * 2 + 1]
	var out := batch("land")
	var before := []
	var count := maxi(2, ceili((item.to - item.from) / 3.0))
	for i in count + 1:
		var s := lerpf(item.from, item.to, float(i) / count)
		var other := ardennes.beside(item.road, s, item.other)
		var a := route.at(item.road, s, item.side * (route.half_width(item.road, s) - 0.06))
		var b := route.at(item.other, other, there.side * (route.half_width(item.other, other) - 0.06))
		var row := []
		if (b - a).dot(route.right(item.road, s) * item.side) > 0.1:
			for k in 6:
				var t := k / 5.0
				var p := a.lerp(b, t) - Vector3.UP * (0.03 + 0.25 * sin(t * PI) * clampf(a.distance_to(b) / 20.0, 0.0, 1.0))
				row.append([p, _uv(p), Color(1.0 - 0.7 * clampf(1.0 - a.distance_to(b) / 9.0, 0.0, 1.0), 1, 1)])
		if not before.is_empty() and not row.is_empty():
			for k in 5: _patch(out, before[k], before[k + 1], row[k + 1], row[k])
		before = row
	commit("Wedge %d" % end, 400.0)

func _stretch(road: int, a: float, b: float, key: String) -> void:
	match key:
		"tunnel":
			ribbon(road, a, b)
			commit("%s %d" % [key, int(a)])
			return
		"river": _river_road(road, a, b)
		"foot": _foot(road, a, b)
		"redoute": _redoute(road, a, b)
		"plateau": _plateau(road, a, b)
		"descent": _descent(road, a, b)
		"woods": _woods(road, a, b, 0.10)
		"rosier": _rosier(road, a, b)
		"stockeu": _stockeu(road, a, b)
		"faucons": _faucons(road, a, b)
		"fagnes": _fagnes(road, a, b)
		"circuit": _circuit(road, a, b)
		"town": _town(road, a, b)
		"plaza": _plaza(road, a, b)
		"border": _border(road, a, b)
		"ravel": _ravel(road, a, b)
	if key not in ["town", "plaza"]: _field_trees(road, a, b)
	commit("%s %d %d" % [key, road, int(a)])

func _field_trees(road: int, a: float, b: float) -> void:
	var kinds := [[], [], []]
	for item in _trees.get(Vector2i(road, int((a + 0.1) / CHUNK)), []):
		var p := Vector3(item.x, 0, item.z)
		if is_free(p2(p), 20.0): kinds[int(item.y)].append(_ground(p))
	for i in 3:
		var places: Array[Vector3] = []
		places.assign(kinds[i])
		trees(["bush", "plane", "spruce"][i], places, 420.0)

func _flag_beside(road: int, s: float) -> void:
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	if ardennes.in_wedge(road, s, side): return
	flag(route.at(road, s, side * (route.half_width(road, s) + rng.randf_range(2.6, 5.5))), HERE_FLAGS[rng.randi_range(0, HERE_FLAGS.size() - 1)], rng.randf_range(3.0, 4.6), rng.randf_range(1.3, 2.1))

func _cottage_beside(road: int, s: float, side: float, away: float, wide := 11.0) -> bool:
	var pose := frame(road, s, side * away)
	var z: Vector3 = route.right(road, s) * -side
	pose = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), pose.origin)
	for x in [-0.5, 0.5]:
		if not is_free(p2(pose * Vector3(x * wide, 0, -3.0)), 6.8): return false
	var walls := [Color("a39b8c"), Color("8f887c"), Color("e4ddcd"), Color("b3a48c")]
	_cottage(pose, wide, 6.6, walls[rng.randi_range(0, 3)], SLATE_BLUE, [Color("2f6048"), Color("7a2a2a"), Color("3a4a5c")][rng.randi_range(0, 2)])
	return true

func _river_road(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	_verges(road, a, b, 0.2)
	people(road, a, b, 1.0, 0.8, 1, 0.45)
	people(road, a, b, -1.0, 0.7, 1, 0.12)
	_rows(road, a, b, "plane", 14.0, 6.2, [-1.0], true)
	var s := a + 3.0
	while s < b - 6.0:
		var wide := rng.randf_range(9.0, 12.0)
		if rng.randf() < 0.8: _cottage_beside(road, s + wide * 0.5, 1.0, 11.0 + rng.randf_range(0.0, 2.0), wide)
		s += wide + rng.randf_range(2.0, 7.0)

## The climb where it always starts: people from top to bottom.
func _redoute(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.9)
	var up: float = (a - hills.span(road, "redoute").from) / 920.0
	for side in [-1.0, 1.0]:
		people(road, a, b, side, 0.5, 1, 0.7 + up * 0.6)
		people(road, a, b, side, 1.8, 2, 0.5 + up * 0.8)
	for i in 4: _flag_beside(road, rng.randf_range(a, b))
	if up < 0.55 and rng.randf() < 0.7: _cottage_beside(road, lerpf(a, b, 0.5), -1.0 if rng.randf() < 0.5 else 1.0, 14.0)
	if up > 0.35: _rows(road, a, b, "bush", 7.0, 12.0)

func _woods(road: int, a: float, b: float, crowd_per_m: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.4)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.7, 1, crowd_per_m)
	_spruces(road, a, b, 8.0)

func _spruces(road: int, a: float, b: float, near: float) -> void:
	for row in 4: _rows(road, a, b, "spruce", 5.6 + row * 1.2, near + row * 4.6, [-1.0, 1.0], row == 0)

func _rosier(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.6)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.6, 2, 0.5)
	if int(a / CHUNK) % 2: _flag_beside(road, lerpf(a, b, 0.5))
	_spruces(road, a, b, 9.0)

func _stockeu(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.7)
	var up: float = (a - hills.span(road, "stockeu").from) / 560.0
	for side in [-1.0, 1.0]:
		people(road, a, b, side, 0.5, 1, 1.0)
		people(road, a, b, side, 1.8, 2, 0.8)
	for i in 3: _flag_beside(road, rng.randf_range(a, b))
	if up < 0.28: _village(road, a, b, 9.6)
	elif up < 0.8: _rows(road, a, b, "plane", 9.0, 10.0, [-1.0, 1.0], true)

func _faucons(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.7)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.5, 2, 0.75)
	for i in 2: _flag_beside(road, rng.randf_range(a, b))
	for row in 3: _rows(road, a, b, "spruce", 6.0, 9.5 + row * 4.4, [-1.0], row == 0)

## High fens: heather, a few crooked trees and poles that show the snowplough the way.
func _fagnes(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.25)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.9, 1, 0.13)
	var out := batch("plain")
	var s := ceilf(a / 24.0) * 24.0
	while s < b:
		for side in [-1.0, 1.0]:
			if ardennes.in_wedge(road, s, side): continue
			var foot := route.at(road, s, side * (route.half_width(road, s) + 0.75))
			for k in 6: out.bar(foot + Vector3.UP * (k * 0.38 - 0.1), foot + Vector3.UP * ((k + 1) * 0.38 - 0.1), 0.055, Color("d9372c") if k % 2 else Color("f2f0e8"))
		s += 24.0
	var tufts: Array[Vector3] = []
	var lone: Array[Vector3] = []
	for i in int((b - a) * 0.9):
		var p := route.at(road, rng.randf_range(a, b), (-1.0 if rng.randf() < 0.5 else 1.0) * rng.randf_range(7.0, 60.0))
		if not is_free(p2(p), 7.0): continue
		p.y = maxf(p.y, hills.land(p2(p))) if is_free(p2(p), 18.0) else p.y
		if i % 17 == 0: lone.append(p)
		else: tufts.append(p)
	trees("heather", tufts, 130.0)
	trees("spruce", lone, 420.0)

## Down over the circuit of the old days: wide, kerbs in the bends, steel along the edge.
func _circuit(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	_verges(road, a, b, 0.2)
	var out := batch("plain")
	var s := a
	while s < b - 0.1:
		var e := minf(s + 2.0, b)
		var bend := route.curvature(road, (s + e) * 0.5)
		for side in [-1.0, 1.0]:
			var half := route.half_width(road, s)
			if absf(bend) > 1.0 / 210.0:
				var tint := Color("c8222c") if int(s / 2.0) % 2 else Color("eceae2")
				var p := [route.at(road, s, side * (half - 0.35)), route.at(road, e, side * (half - 0.35)), route.at(road, e, side * (half + 0.55)), route.at(road, s, side * (half + 0.55))]
				out.quad(p[0] + Vector3.UP * 0.012, p[1] + Vector3.UP * 0.012, p[2] + Vector3.UP * 0.07, p[3] + Vector3.UP * 0.07, Vector3.UP, tint)
				out.quad(p[3] + Vector3.UP * 0.07, p[2] + Vector3.UP * 0.07, p[2] - Vector3.UP * 0.1, p[3] - Vector3.UP * 0.1, route.right(road, s) * side, tint.darkened(0.2))
			if signf(bend) != side or absf(bend) < 1.0 / 400.0: # Steel, except on the inside of a bend.
				var u := route.at(road, s, side * (half + 2.3))
				var w := route.at(road, e, side * (half + 2.3))
				for y in [0.42, 0.72]: out.quad(u + Vector3.UP * y, w + Vector3.UP * y, w + Vector3.UP * (y + 0.24), u + Vector3.UP * (y + 0.24), route.right(road, s) * -side, Color("aeb4b6"))
				if int(s / 2.0) % 2 == 0: out.bar(u - Vector3.UP * 0.2 + route.right(road, s) * side * 0.06, u + Vector3.UP * 0.98 + route.right(road, s) * side * 0.06, 0.10, Color("6f7678"))
		s = e
	for side in [-1.0, 1.0]: people(road, a, b, side, 2.9, 1, 0.35)
	if int(a / CHUNK) % 2: _rows(road, a, b, "spruce", 7.0, 12.0, [1.0 if int(a / CHUNK) % 4 == 1 else -1.0], true)
	else: _hoarding(road, lerpf(a, b, 0.4), 1.0 if int(a / CHUNK) % 4 == 0 else -1.0, int(a / CHUNK))

## Long boards on scaffolding, painted for a race that nobody remembers.
func _hoarding(road: int, s: float, side: float, index: int) -> void:
	var half := route.half_width(road, s)
	var pose := frame(road, s, side * (half + 7.6), -Path.ROAD_Y).rotated_local(Vector3.UP, PI - side * 0.5)
	var text: Array = [["VÉLODROME  ·  VIRAGE SUIVANT", Color("0062c5")], ["PNEUS D'ÉPOQUE", Color("b3342c")], ["HUILE & FRITES", Color("e8a81c")], ["PELOTON PREDICTOR", Color("16785c")]][index / 2 % 4]
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 1.4, 0)), Vector2(9.4, 1.7), text[1], [[text[0], 0.85, 104, SAIRA]])
	for x in [-4.2, 0.0, 4.2]: batch("plain").bar(pose * Vector3(x, -1.6, -0.1), pose * Vector3(x, 3.1, -0.1), 0.12, Color("5b5148"))

# --- trees ---------------------------------------------------------------------------------------

func tree_mesh(kind: String, variant: int) -> ArrayMesh:
	if kind not in ["spruce", "heather"]: return super.tree_mesh(kind, variant)
	var key := "%s%d" % [kind, variant]
	if tree_meshes.has(key): return tree_meshes[key]
	var r := RandomNumberGenerator.new()
	r.seed = hash(key)
	if kind == "heather":
		var tuft := Batch.new()
		var tone := [Color("6b5a3a"), Color("5a4a40"), Color("7a6a44")][variant] as Color
		for k in 7:
			var turn := TAU * k / 7.0 + r.randf()
			var x := Vector3(cos(turn), 0, sin(turn)) * r.randf_range(0.25, 0.5)
			var top := Vector3(r.randf_range(-0.2, 0.2), r.randf_range(0.35, 0.7), r.randf_range(-0.2, 0.2))
			for facing in [1.0, -1.0]: tuft.triangle(-x * 0.6 - Vector3.UP * 0.1, x * 0.6 - Vector3.UP * 0.1, top + x * 0.3, Vector3(-x.z, 0.2, x.x) * facing, tone.lightened(r.randf() * 0.15))
		tree_meshes[key] = tuft.mesh(null, paint("plain"))
		return tree_meshes[key]
	var wood := Batch.new()
	var needles := Batch.new()
	var tall := 13.0 + variant * 2.2
	_limb(wood, Vector3(0, -0.4, 0), Vector3(0, tall * 0.7, 0), 0.24, 0.10, Color("5d4a3a"))
	var tiers := 9
	var green := Color("2c4a34").lerp(Color("3a5a36"), variant * 0.4)
	for i in tiers:
		var t := float(i) / (tiers - 1)
		var y := lerpf(1.7, tall - 1.1, pow(t, 0.92))
		var wide := lerpf(2.75, 0.45, pow(t, 0.9)) * r.randf_range(0.9, 1.08)
		var drop := wide * 0.62 + 0.45
		var sides := 9
		var twist := r.randf() * TAU
		for k in sides:
			var a := twist + TAU * k / sides
			var b := twist + TAU * (k + 1) / sides
			var ra := wide * (1.0 + 0.13 * sin(k * 2.4 + i))
			var rb := wide * (1.0 + 0.13 * sin(((k + 1) % sides) * 2.4 + i))
			var out := Vector3(cos((a + b) * 0.5), 0.55, sin((a + b) * 0.5))
			var p := Vector3(cos(a) * 0.10, y + drop * 0.55, sin(a) * 0.10)
			var q := Vector3(cos(b) * 0.10, y + drop * 0.55, sin(b) * 0.10)
			var u := Vector3(cos(a) * ra, y - drop * 0.45, sin(a) * ra)
			var w := Vector3(cos(b) * rb, y - drop * 0.45, sin(b) * rb)
			var first := needles.normals.size()
			needles.quad(u, w, q, p, out, green.lightened(r.randf() * 0.08 + t * 0.06), Rect2(float(k) / sides, 0, 1.0 / sides, 1.0))
			for n in range(first, needles.normals.size()):
				var v := needles.vertices[n]
				needles.normals[n] = (Vector3(v.x, 0, v.z).normalized() + Vector3.UP * 0.7).normalized()
	var mesh := wood.mesh(null, paint("plain"))
	needles.mesh(mesh, paint("needles"))
	tree_meshes[key] = mesh
	return mesh

# --- La Redoute ----------------------------------------------------------------------------------------

## The motorway to Liège flies over the first metres of the climb, with a traffic jam on it.
func _viaduct() -> void:
	var s: float = hills.data.marks.viaduct
	var pose := frame(Ardennes.OUT, s, 0.0).rotated_local(Vector3.UP, 0.23)
	pose.origin.y = route.at(0, s).y + 17.5
	var out := batch("plain")
	var grey := Color("a9a79e")
	var x := pose.basis.x
	var z := pose.basis.z
	for i in 26:
		var a := pose.origin + x * (-260.0 + i * 20.0)
		var b := a + x * 20.0
		for side in [-1.0, 1.0]:
			out.quad(a + z * side * 11.0, b + z * side * 11.0, b + z * side * 11.0 + Vector3.UP * 1.0, a + z * side * 11.0 + Vector3.UP * 1.0, z * side, grey.lightened(0.1))
			out.quad(a + z * side * 11.0, b + z * side * 11.0, b + z * side * 7.6 - Vector3.UP * 2.3, a + z * side * 7.6 - Vector3.UP * 2.3, z * side - Vector3.UP * 0.4, grey)
			out.bar(a + z * side * 11.0 + Vector3.UP * 1.35, b + z * side * 11.0 + Vector3.UP * 1.35, 0.12, Color("c9cdce"))
		out.quad(a - z * 7.6 - Vector3.UP * 2.3, b - z * 7.6 - Vector3.UP * 2.3, b + z * 7.6 - Vector3.UP * 2.3, a + z * 7.6 - Vector3.UP * 2.3, Vector3.DOWN, grey.darkened(0.25))
		out.quad(a - z * 11.0 + Vector3.UP * 0.1, b - z * 11.0 + Vector3.UP * 0.1, b + z * 11.0 + Vector3.UP * 0.1, a + z * 11.0 + Vector3.UP * 0.1, Vector3.UP, Color("4d4f52"))
	for u in [-150.0, -100.0, -56.0, -19.0, 21.0, 58.0, 102.0, 150.0]:
		for w in [-5.0, 5.0]:
			var top: Vector3 = pose.origin + x * u + z * w - Vector3.UP * 2.2
			if not is_free(p2(top), 9.0): continue
			out.block(Transform3D(pose.basis, Vector3(top.x, hills.land(p2(top)) - 2.0, top.z)), Vector3(1.9, top.y - hills.land(p2(top)) + 2.0, 2.6), grey.darkened(0.06))
	commit("Viaduct", 700.0)
	life.traffic(pose)

## Names on the tarmac, large enough for the helicopter.
func _names() -> void:
	var from: float = hills.span(0, "redoute").from + 250.0
	for i in PAINTED.size(): _tarmac(0, from + i * 34.0, PAINTED[i][1], PAINTED[i][0], 2.5)
	hut_name = _tarmac(0, from + 352.0, 0.0, "", 2.7) # Your own name comes here.

func _tarmac(road: int, s: float, lateral: float, text: String, tall: float) -> Label3D:
	var ahead := (route.at(road, s + tall, lateral) - route.at(road, s - tall, lateral)).normalized()
	var right: Vector3 = route.right(road, s)
	var label := Label3D.new()
	label.text = text
	label.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
	label.font_size = 160
	label.pixel_size = tall / 160.0
	label.outline_size = 0
	label.modulate = Color(0.93, 0.93, 0.90, 0.88)
	label.shaded = true
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.transform = Transform3D(Basis(right * clampf(9.0 / (maxf(text.length(), 4.0) * tall * 0.6), 0.2, 0.62), ahead * 1.5, right.cross(ahead)), route.at(road, s, lateral) + Vector3.UP * 0.022)
	label.visibility_range_end = 90.0
	add_child(label)
	return label

## Next door to the climb lies a zoo, really. One of the neighbours has heard the race coming.
func _zoo() -> void:
	var s: float = hills.span(0, "foot").from + 34.0
	var out := batch("plain")
	for i in 14:
		var a := route.at(0, s - 26.0 + i * 4.0, 9.5)
		var b := route.at(0, s - 22.0 + i * 4.0, 9.5)
		out.bar(a - Vector3.UP * 0.4, a + Vector3.UP * 2.6, 0.16, Color("6b4a30"))
		for y in [0.7, 1.4, 2.1, 2.5]: out.bar(a + Vector3.UP * y, b + Vector3.UP * y, 0.10, Color("7a5a3c"))
	commit("Zoo fence", 160.0)
	_board(0, s - 34.0, 5.2, Vector2(2.5, 1.2), Color("1f6b3c"), [["PARC ANIMALIER", 0.74, 78, SAIRA], ["ne pas nourrir les coureurs", 0.30, 50, SAIRA, YELLOW]])
	life.giraffes([_facing_road(0, s - 8.0, 11.6, 0.3), _facing_road(0, s + 9.0, 14.0, 0.75)])

## On top: champagne, fries, music and the two hosts of the Vélodrome.
func _champagne() -> void:
	var out := batch("plain")
	for i in 6: # Wooden terrace.
		for k in 9:
			var p := frame(0, bar_s - 13.5 + k * 3.0 + 1.5, 6.1 + i * 1.7)
			out.block(p * Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)), Vector3(1.66, 0.56, 2.96), Color("a57b49").darkened(0.08 * ((i + k) % 2)))
	commit("Terrace", 200.0)
	var bar := BAR.instantiate() as Node3D
	bar.name = "ChampagneRedoute"
	var z: Vector3 = route.right(0, bar_s) # The front of this model is -z.
	bar.transform = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), route.at(0, bar_s, 9.6) + Vector3.UP * 0.05)
	add_child(bar)
	for part: GeometryInstance3D in bar.find_children("*", "GeometryInstance3D", true, false):
		part.visibility_range_end = 170.0
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stall := Kiosks.new()
	stall.host = self
	var fries: Node3D = stall._root("FritesRedoute", Vector3.ZERO)
	stall._fries(fries)
	stall._batch_static(fries)
	var y: Vector3 = -route.right(0, bar_s + 9.0)
	fries.transform = Transform3D(Basis(Vector3.UP.cross(y), Vector3.UP, y), route.at(0, bar_s + 9.4, 9.4) + Vector3.UP * 0.05)
	var guests := {}
	for i in 15:
		var s := bar_s - 12.0 + i * 1.75
		var p := route.at(0, s, 5.6 + 1.3 * (i % 3)) + Vector3.UP * 0.05
		Crowd.add_to_group(guests, ["stand_f_drink", "stand_m_drink", "stand_m_cheer", "stand_f_talk", "stand_m_drink"][i % 5], Transform3D(Basis(Vector3.UP, atan2(-route.right(0, s).x, -route.right(0, s).z) + rng.randf_range(-0.7, 0.7)), p), crowd.random_look(rng))
	_emit(guests)
	_helper("Champagne", preload("res://assets/bars/hosts/sjampanje_plateauuitbater.glb"), 0, bar_s - 6.0, 1.0)
	_figure("Pizza on the hill", load("res://assets/people/pizza_vrienden_statafel.glb"), _facing_road(0, bar_s - 10.5, 7.4, 0.2), 110.0)
	arch(0, bar_s - 16.0, 6, 3, 0.0, false, "ard_arches")
	commit("Champagne arch", 420.0)

# --- high up ----------------------------------------------------------------------------------------------

## Stones as beside the old state roads, one for everybody who won here more than once.
func _milestones(road: int) -> void:
	var first := 0
	var places := []
	match road:
		Ardennes.OUT: # On the pass itself: the ones with four or five.
			for item in [[8.0, 9], [44.0, 15], [80.0, 6], [116.0, 3]]: places.append([Ardennes.OUT, hills.span(0, "fagnes").from + item[0], item[1]])
		Ardennes.LOOP:
			for i in 9: places.append([Ardennes.LOOP, 96.0 + i * 62.0, [0, 1, 2, 3, 4, 5, 6, 7, 8][i]])
		_:
			for i in 6: places.append([Ardennes.LOOP, 1420.0 + i * 62.0, [9, 10, 11, 12, 13, 14][i]])
	for item in places:
		var side := 1.0 if first % 2 == 0 else -1.0
		first += 1
		if absf(item[1] - roundf(item[1] / 24.0) * 24.0) < 5.0: item[1] = roundf(item[1] / 24.0) * 24.0 + 10.0 # Not behind a snow pole.
		if ardennes.in_wedge(item[0], item[1], side): continue
		var lateral: float = side * (route.half_width(item[0], item[1]) + 1.75)
		var pose := frame(item[0], item[1], lateral, -Path.ROAD_Y).rotated_local(Vector3.UP, PI + side * 0.42)
		var out := batch("plain")
		var great: bool = item[2] in [3, 6, 9, 15]
		var size := Vector3(1.75, 1.7 if great else 1.35, 0.42)
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)), size + Vector3(0, 0.5, 0), Color("b4ada0"))
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, size.y, 0)), Vector3(1.5, 0.22, 0.42), Color("b4ada0"))
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, size.y + 0.22, 0)), Vector3(1.0, 0.14, 0.42), WINE)
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, size.y - 0.36, 0)), Vector3(1.77, 0.34, 0.44), WINE)
		for line in [[WINNERS[item[2]][0], size.y - 0.19, 46, Color("f6f4ea")], [WINNERS[item[2]][1], size.y - 0.62, 40, Color("2a2724")], ["LA DOYENNE", 0.34, 26, Color("5d564c")]]:
			var label := Label3D.new()
			label.text = line[0]
			label.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
			label.font_size = line[2] * 2
			label.pixel_size = minf(0.0026, 1.62 / (line[0].length() * line[2] * 2 * 0.56))
			label.outline_size = 0
			label.modulate = line[3]
			label.double_sided = false
			label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			label.transform = pose * Transform3D(Basis.IDENTITY, Vector3(0, line[1], 0.232))
			label.visibility_range_end = 75.0
			add_child(label)
	commit("Milestones %d" % road, 260.0)

## 1980, told on a board: the day on which only 21 riders came home.
func _doyenne_board() -> void:
	_board(Ardennes.LOOP, 1035.0, 5.4, Vector2(3.5, 2.0), Color("5b3a26"), [["NEIGE - BASTOGNE - NEIGE", 1.62, 70, SAIRA, YELLOW], ["20 AVRIL 1980", 1.16, 92, SAIRA], ["174 PARTANTS", 0.70, 74, SAIRA], ["21 À L'ARRIVÉE", 0.28, 74, SAIRA]])

## The stone of the greatest stands on the Stockeu. Today there is nobody on it.
func _monument() -> void:
	var pose := frame(Ardennes.BACK, monument_s, -7.5, -Path.ROAD_Y)
	var z: Vector3 = route.right(1, monument_s).lerp(-route.direction(1, monument_s), 0.45).normalized()
	pose.basis = Basis(Vector3.UP.cross(z), Vector3.UP, z)
	var out := batch("plain")
	for i in 3: out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, -0.6 + i * 0.22, 0)), Vector3(5.4 - i * 0.9, 0.84, 4.2 - i * 0.8), Color("8f887c").lightened(0.05 * i))
	out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0)), Vector3(2.5, 1.35, 1.1), Color("77716a"))
	out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, 1.95, 0)), Vector3(2.7, 0.16, 1.3), Color("b4ada0"))
	# A slab behind it, with the outline of a rider who is not there.
	out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0.4, -1.0)), Vector3(3.9, 4.5, 0.45), Color("a49c8d"))
	var shape := batch("void")
	var ink := Color("2c2a28")
	var at := func(x: float, y: float) -> Vector3: return pose * Vector3(x, 2.25 + y, -0.76)
	for item in [[-0.72, 0.36], [0.72, 0.36]]:
		for k in 16: shape.triangle(at.call(item[0], item[1]), at.call(item[0] + cos(TAU * k / 16.0) * 0.36, item[1] + sin(TAU * k / 16.0) * 0.36), at.call(item[0] + cos(TAU * (k + 1) / 16.0) * 0.36, item[1] + sin(TAU * (k + 1) / 16.0) * 0.36), z, ink)
	for line in [[-0.72, 0.36, -0.12, 0.36, 0.09], [-0.12, 0.36, 0.52, 0.86, 0.09], [-0.34, 0.92, -0.12, 0.36, 0.09], [0.72, 0.36, 0.56, 0.98, 0.08], [-0.30, 1.05, 0.10, 1.44, 0.30], [0.10, 1.44, 0.52, 1.06, 0.13], [-0.30, 1.05, 0.02, 0.72, 0.17], [0.02, 0.72, -0.10, 0.28, 0.12]]:
		var a: Vector3 = at.call(line[0], line[1])
		var b: Vector3 = at.call(line[2], line[3])
		var w: Vector3 = (b - a).cross(z).normalized() * line[4] * 0.5
		shape.quad(a - w, a + w, b + w, b - w, z, ink)
	for k in 14: shape.triangle(at.call(0.30, 1.66), at.call(0.30 + cos(TAU * k / 14.0) * 0.17, 1.66 + sin(TAU * k / 14.0) * 0.19), at.call(0.30 + cos(TAU * (k + 1) / 14.0) * 0.17, 1.66 + sin(TAU * (k + 1) / 14.0) * 0.19), z, ink)
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0.86, 0.53)), Vector2(2.1, 0.86), Color("3a3632"), [["EDDY", 0.56, 100, SAIRA, YELLOW], ["1969 · 1971 · 1972 · 1973 · 1975", 0.20, 34, SAIRA]])
	# A note hangs on it, as on the door of a shop.
	_panel(pose * Transform3D(Basis(Vector3.BACK, 0.06), Vector3(0.05, 2.72, -0.70)), Vector2(1.5, 0.72), Color("f6f0d8"), [["PARTI ROULER", 0.46, 54, SAIRA, Color("b3202c")], ["retour vers 17 h", 0.17, 40, SAIRA, INK]])
	for side in [-1.0, 1.0]: flag(pose * Vector3(side * 3.1, 0, -0.6), "belgium", 5.2, 1.9)
	commit("Monument", 320.0)

func _signpost() -> void:
	var s := ardennes.fork_s - 34.0
	var pose := frame(Ardennes.BACK, s, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	var out := batch("plain")
	for x in [-4.6, 4.6]: out.bar(pose * Vector3(x, -0.6, -0.05), pose * Vector3(x, 6.3, -0.05), 0.20, Color("6b7376"))
	out.bar(pose * Vector3(-4.6, 6.1, -0.05), pose * Vector3(4.6, 6.1, -0.05), 0.18, Color("6b7376"))
	# Seen by the rider: +x of this pose is on his left.
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(-2.35, 4.7, 0)), Vector2(4.3, 1.3), Color("123a7c"), [["↖  GENT", 0.82, 130, SAIRA], ["ROCHE-AUX-FAUCONS", 0.30, 62, SAIRA]])
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(2.35, 4.7, 0)), Vector2(4.3, 1.3), WINE, [["VÉLODROME  ↗", 0.82, 118, SAIRA], ["RONDJE LUIK  ·  4 km", 0.30, 62, SAIRA]])
	commit("Signpost", 360.0)

func _rosier_arch() -> void: pass

# --- the way down --------------------------------------------------------------------------------------------

func _chalet() -> void:
	var house := landmark_here("chalet.glb", chalet, 1100.0)
	house.name = "ChaletDAmbiance"
	var out := batch("plain")
	var pole := chalet * Vector3(-13.0, 0, 13.0)
	out.bar(pole - Vector3.UP * 3.0, pole + Vector3.UP * 12.0, 0.18, Color("d8dcdd"))
	commit("Chalet pole", 700.0)
	flag(pole + Vector3.UP * 7.0, "belgium", 5.0, 3.4)
	_panel(chalet * Transform3D(Basis.IDENTITY, Vector3(0, 9.7, 9.5)), Vector2(15.0, 1.5), Color("5a3a22"), [["CHALET D'AMBIANCE", 0.75, 230, SAIRA, Color("e8b53a")]])
	commit("Chalet name", 700.0)
	var guests := {}
	for x in [-12.0, -9.0, -5.0, 4.0, 8.0, 11.0]: _person(guests, chalet * Vector3(x, 7.12, 8.7), chalet.basis.z)
	for x in [-7.0, 2.0]: Crowd.add_to_group(guests, "stand_m_cheer", Transform3D(chalet.basis, chalet * Vector3(x, 10.62, 8.7)), crowd.random_look(rng))
	_emit(guests)
	life.hot_tub(chalet * Transform3D(Basis.IDENTITY, Vector3(-20.5, 0.75, 5.0)))
	# A private lane down to the road, and a sign that explains nothing.
	_board(0, chalet_s - 62.0, 7.6, Vector2(3.0, 1.2), Color("f2efe6"), [["PRIVÉ", 0.76, 110, SAIRA, WINE], ["sauf ambiance", 0.28, 66, SAIRA, INK]])

func landmark_here(file: String, place: Transform3D, view: float) -> Node3D:
	var model := (load(FOLDER + file) as PackedScene).instantiate() as Node3D
	model.name = file.get_basename().capitalize()
	model.transform = place
	dress_model(model, view)
	add_child(model)
	return model

func _circuit_start() -> void:
	var s: float = hills.span(0, "circuit").from + 40.0
	var out := batch("plain")
	for row in 4:
		for i in 14: # Chequered line of the old circuit.
			var x0 := -3.5 + i * 0.5
			var p := [route.at(0, s + row * 0.5, x0), route.at(0, s + row * 0.5, x0 + 0.5), route.at(0, s + row * 0.5 + 0.5, x0 + 0.5), route.at(0, s + row * 0.5 + 0.5, x0)]
			out.quad(p[0] + Vector3.UP * 0.014, p[1] + Vector3.UP * 0.014, p[2] + Vector3.UP * 0.014, p[3] + Vector3.UP * 0.014, Vector3.UP, Color("ecebe4") if (row + i) % 2 else INK)
	commit("Old start", 160.0)
	_board(0, s - 14.0, 6.2, Vector2(3.0, 1.5), Color("f2efe6"), [["ANCIEN CIRCUIT", 1.02, 82, SAIRA, WINE], ["1921 - 1978", 0.58, 66, SAIRA, INK], ["voitures : prudence", 0.22, 44, SAIRA, INK]])

func _waterfall() -> void:
	landmark_here("falls.glb", fall, 600.0)
	var water := batch("falling")
	var width := 4.6
	for k in 9:
		var y0 := 14.9 - k * 1.66
		var y1 := y0 - 1.66
		var z0 := -5.6 + 4.9 * pow(k / 9.0, 0.7)
		var z1 := -5.6 + 4.9 * pow((k + 1) / 9.0, 0.7)
		var w0 := width * (0.42 + 0.05 * k)
		var w1 := width * (0.42 + 0.05 * (k + 1))
		water.quad(fall * Vector3(-w1, y1, z1 + 0.5), fall * Vector3(w1, y1, z1 + 0.5), fall * Vector3(w0, y0, z0 + 0.5), fall * Vector3(-w0, y0, z0 + 0.5), fall.basis.z, Color.WHITE, Rect2(0.0, k / 9.0, 1.0, 1.0 / 9.0))
	commit("Waterfall", 600.0)
	var pool := batch("water")
	pool.quad(fall * Vector3(-9.5, 0.12, 0.0), fall * Vector3(9.5, 0.12, 0.0), fall * Vector3(6.0, 0.12, 9.0), fall * Vector3(-6.0, 0.12, 9.0), Vector3.UP)
	commit("Pool", 300.0)
	life.spray(fall)
	_board(0, hills.data.marks.fall - 46.0, -6.6, Vector2(2.8, 1.2), Color("5b3a26"), [["CASCADE", 0.72, 104, SAIRA], ["vue de face : 0,8 s", 0.28, 52, SAIRA, YELLOW]])

# --- Villers Pratte --------------------------------------------------------------------------------------------

## Fronts of stone and timber, 6.4 m wide, under roofs of slate.
func _town_row(road: int, a: float, b: float, side: float, away: float) -> void:
	var fronts := batch("ard_fronts")
	var out := batch("plain")
	var s := a
	while s < b - 3.0:
		var wide := minf(rng.randf_range(6.0, 7.2), b - s)
		var middle := s + wide * 0.5
		s += wide
		if ardennes.in_wedge(road, middle, side): continue
		var z: Vector3 = route.right(road, middle) * -side
		var o := route.at(road, middle, side * away) - Vector3.UP * 0.1
		var x := Vector3.UP.cross(z) * wide * 0.5
		var margin := away - 0.7
		if not is_free(p2(o), margin) or not is_free(p2(o - z * 9.0 + x), margin) or not is_free(p2(o - z * 9.0 - x), margin): continue
		var k := rng.randi_range(0, 7)
		var tall := rng.randf_range(7.7, 9.0)
		var up := Vector3.UP
		var tint := Color.WHITE.darkened(rng.randf() * 0.10)
		var wall: Color = [Color("8e887c"), Color("cec4ac"), Color("a49680"), Color("ded4bc"), Color("827e78"), Color("d6c096"), Color("b2765c"), Color("e8e2d0")][k]
		fronts.quad(o - x, o + x, o + x + up * tall, o - x + up * tall, z, tint, Rect2((k % 4) * 0.25 + 0.001, (k / 4) * 0.5 + 0.001, 0.248, 0.498))
		var back := o - z * 9.0
		var ridge := o - z * 4.5 + up * (tall + 3.9)
		for e in [-1.0, 1.0]:
			out.quad(o + x * e - up * 2.0, back + x * e - up * 2.0, back + x * e + up * tall, o + x * e + up * tall, x * e, wall.darkened(0.06))
			out.triangle(o + x * e + up * tall, back + x * e + up * tall, ridge + x * e, x * e, wall.darkened(0.1))
			var eave: Vector3 = (o + z * 0.35 if e > 0.0 else back - z * 0.35) + up * (tall - 0.28)
			out.quad(eave - x * 1.03, eave + x * 1.03, ridge + x * 1.03, ridge - x * 1.03, z * e + up, SLATE_BLUE.lightened(rng.randf() * 0.06))
		out.block(Transform3D(Basis(x.normalized(), up, z), ridge + x * 0.7 - up * 0.8), Vector3(0.8, 1.9, 0.8), Color("7d5a4a"))
		if rng.randf() < 0.45:
			var d := Transform3D(Basis(x.normalized(), up, z), o - z * 1.5 + up * (tall + 0.35))
			out.block(d, Vector3(1.5, 1.4, 1.8), wall)
			out.quad(d * Vector3(-0.5, 0.3, 0.92), d * Vector3(0.5, 0.3, 0.92), d * Vector3(0.5, 1.2, 0.92), d * Vector3(-0.5, 1.2, 0.92), z, Color("f0ce82") if rng.randf() < 0.5 else Color("34404c"))
			out.block(d * Transform3D(Basis.IDENTITY, Vector3(0, 1.4, 0)), Vector3(1.8, 0.14, 2.1), SLATE_BLUE)

## Pavement, but not across the mouth of another road.
func _kerb(road: int, a: float, b: float, side: float, width: float) -> void:
	var from := a
	var s := a
	while s < b - 0.01:
		var next := minf(s + 2.0, b)
		if ardennes.in_wedge(road, (s + next) * 0.5, side):
			if s > from: pavement(road, from, s, side, width)
			from = next
		s = next
	if b > from: pavement(road, from, b, side, width)

func _square_span() -> Vector2:
	var town := hills.span(Ardennes.OUT, "town")
	return Vector2(town.from + 128.0, town.from + 236.0)

func _town(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.0, true)
	var span := _square_span()
	for side in [-1.0, 1.0]:
		var square: bool = road == Ardennes.OUT and side < 0.0 and b > span.x and a < span.y
		_kerb(road, a, b, side, 2.3)
		people(road, a, b, side, 0.55, 2, 0.75, false, 0.1)
		if square: # The square lies open; houses only before and after it.
			_town_row(road, a, minf(b, span.x), side, 7.4)
			_town_row(road, maxf(a, span.y), b, side, 7.4)
		else: _town_row(road, a, b, side, 7.4)
	if not ardennes.in_wedge(road, (a + b) * 0.5, 1.0): lamp(frame(road, (a + b) * 0.5, 5.9).rotated_local(Vector3.UP, -PI * 0.5))
	_bunting(road, lerpf(a, b, 0.35))

func _abbey() -> void:
	var span := _square_span()
	var s := (span.x + span.y) * 0.5
	var z: Vector3 = route.right(0, s)
	var o := route.at(0, s, -72.0)
	o.y = route.at(0, s).y
	landmark_here("abbey.glb", Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), o), 900.0)
	# Paving from the street to the gate.
	var out := batch("plain")
	for i in 14:
		for k in 5:
			var p := [span.x - 4.0 + i * 8.3, span.x + 4.3 + i * 8.3]
			var q := [-6.4 - k * 8.0, -14.4 - k * 8.0]
			if p[1] > span.y + 6.0: continue
			var c := Color("8c877b").lerp(Color("7a766c"), rng.randf())
			out.quad(route.at(0, p[0], q[0]) + Vector3.UP * 0.02, route.at(0, p[1], q[0]) + Vector3.UP * 0.02, _level_with(route.at(0, p[1], q[1]), o.y), _level_with(route.at(0, p[0], q[1]), o.y), Vector3.UP, c)
	commit("Abbey square", 500.0)

func _level_with(p: Vector3, y: float) -> Vector3: return Vector3(p.x, y + 0.02, p.z)

## Carnival on the square, and in the dark weeks of the year a tree with lights.
func _square_life() -> void:
	var span := _square_span()
	var poses: Array[Transform3D] = []
	for i in 34:
		var s := lerpf(span.x + 2.0, span.y - 2.0, (i + rng.randf()) / 34.0)
		var p := route.at(0, s, -5.4 - rng.randf_range(0.0, 7.0))
		var z: Vector3 = (route.right(0, s) - route.direction(0, s) * rng.randf_range(-0.2, 0.9)).normalized()
		poses.append(Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), p + Vector3.UP * 0.04))
	life.carnival(poses, span)
	life.market(frame(0, lerpf(span.x, span.y, 0.62), -21.0))
	# Old friends: they get everywhere.
	_figure("Reporter", load("res://assets/people/journaliste_regenboog.glb"), _facing_road(0, span.x + 6.0, 4.75, 0.4), 90.0)
	_figure("Chihuahua", load("res://assets/people/chihuahua_lasagne.glb"), _facing_road(0, span.x + 15.0, 4.6, 0.1), 60.0)
	_figure("Wout fan", load("res://assets/people/supporter_wout.glb"), _facing_road(0, span.y - 9.0, 4.75, 0.4), 90.0)
	arch(0, hills.span(0, "town").from + 4.0, 4, 2, 0.0, false, "ard_arches")
	commit("Town arch", 420.0)

func _town_exit() -> void:
	life.home(frame(Ardennes.BACK, 74.0, 2.1))
	arch(Ardennes.BACK, hills.span(1, "stockeu").from - 26.0, 4, 2, 0.0, false, "ard_arches")
	commit("Town exit arch", 420.0)

## Gables of Ghent on both sides, with a side street on the right for whoever has an engine.
func _border(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	_verges(road, a, b, 0.1)
	var mouth: float = route.roads[road].sections[-1].from
	for side in [-1.0, 1.0]:
		people(road, a, b, side, 0.7, 1, 0.55 if mouth - b < 130.0 else 0.3)
		var end := minf(b, mouth - 17.0) if side > 0.0 else b
		if end > a: pavement(road, a, end, side, 1.9)
		if mouth - b < 150.0: terrace_row(road, a, minf(b, mouth - 16.0), side, 7.4, 2, 0.1)

func _side_street() -> void:
	var length := route.roads[Ardennes.SIDE_STREET].length
	ribbon(Ardennes.SIDE_STREET, 5.0, length, -0.012)
	_verges(Ardennes.SIDE_STREET, 13.0, length, 0.0, true)
	var s: float = route.roads[Ardennes.BACK].sections[-1].from - 24.0
	_board(Ardennes.BACK, s, 5.7, Vector2(1.9, 0.9), Color("f2c52e"), [["→  AUTO'S", 0.50, 74, SAIRA, INK], ["MOTO'S  ·  TV", 0.20, 46, SAIRA, INK]], 1.7)
	commit("Side street", 300.0)

# --- the railway of long ago --------------------------------------------------------------------------------

## Straight on is the Stockeu; left you ride around it.
func _valley_signpost() -> void:
	var pose := frame(Ardennes.BACK, ardennes.valley_s - 36.0, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	var out := batch("plain")
	for x in [-5.0, 5.0]: out.bar(pose * Vector3(x, -0.6, -0.05), pose * Vector3(x, 6.3, -0.05), 0.20, Color("6b7376"))
	out.bar(pose * Vector3(-5.0, 6.1, -0.05), pose * Vector3(5.0, 6.1, -0.05), 0.18, Color("6b7376"))
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(-2.5, 4.7, 0)), Vector2(4.5, 1.3), Color("1d6b43"), [["↖  GENT", 0.82, 130, SAIRA], ["VIA DE VALLEI  ·  VLAK", 0.30, 62, SAIRA]])
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(2.5, 4.7, 0)), Vector2(4.5, 1.3), WINE, [["STOCKEU  ↗", 0.82, 118, SAIRA], ["RONDJE LUIK  ·  GENT", 0.30, 62, SAIRA]])
	commit("Valley signpost", 360.0)

## A path for bicycles where the trains used to run: flat, between hedges and telegraph poles.
func _ravel(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.25)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.9, 1, 0.14)
	_rows(road, a, b, "bush", 6.5, 7.6)
	_rows(road, a, b, "plane", 17.0, 11.0, [1.0 if int(a / CHUNK) % 2 else -1.0], true)
	var out := batch("plain")
	const EVERY := 36.0
	var s := ceilf(a / EVERY) * EVERY
	while s < b:
		var feet := [route.at(road, s, -5.4), route.at(road, minf(s + EVERY, route.roads[road].length), -5.4)]
		var across := route.right(road, s)
		if not ardennes.in_wedge(road, s, -1.0) and is_free(p2(feet[0]), 4.4):
			out.bar(feet[0] - Vector3.UP * 0.4, feet[0] + Vector3.UP * 6.2, 0.17, Color("5d4a37"))
			for y in [5.3, 5.8]:
				out.bar(feet[0] + Vector3.UP * y - across * 0.62, feet[0] + Vector3.UP * y + across * 0.62, 0.09, Color("5d4a37"))
				for x in [-0.55, 0.55]:
					out.block(Transform3D(Basis.IDENTITY, feet[0] + Vector3.UP * (y + 0.05) + across * x), Vector3(0.09, 0.14, 0.09), Color("dfe6e2"))
					if s + EVERY < route.roads[road].length - 30.0:
						var before: Vector3 = feet[0] + Vector3.UP * (y + 0.16) + across * x
						var to: Vector3 = feet[1] + Vector3.UP * (y + 0.16) + route.right(road, s + EVERY) * x
						for k in 4: # Wires hang through.
							var sag := func(t: float) -> Vector3: return before.lerp(to, t) - Vector3.UP * 1.5 * t * (1.0 - t)
							out.bar(sag.call(k / 4.0), sag.call((k + 1) / 4.0), 0.022, Color("2a2d30"))
		s += EVERY
	s = ceilf((a - 20.0) / 100.0) * 100.0 + 20.0
	while s < b: # Every hundred metres an old stone, white with a black cap.
		var foot := frame(road, s, 3.9)
		if not ardennes.in_wedge(road, s, 1.0):
			out.block(foot.translated_local(Vector3(0, -0.1, 0)), Vector3(0.30, 0.62, 0.22), Color("e9e6da"))
			out.block(foot.translated_local(Vector3(0, 0.52, 0)), Vector3(0.32, 0.12, 0.24), Color("26282a"))
		s += 100.0

func _railway_signs() -> void:
	_board(Ardennes.VALLEY, 92.0, 5.2, Vector2(2.7, 1.3), Color("1d6b43"), [["ANCIENNE VOIE FERRÉE", 0.88, 60, SAIRA], ["GENT  ·  0 col", 0.40, 78, SAIRA]])
	_board(Ardennes.VALLEY, hills.span(Ardennes.VALLEY, "woods").to + 40.0, 5.0, Vector2(2.5, 1.2), Color("f2efe6"), [["DÉSOLÉ, EDDY", 0.70, 84, SAIRA, WINE], ["le Stockeu, c'est par là-haut", 0.28, 40, SAIRA, INK]])

## The halt where the last train left in the sixties. One wagon stayed behind, and sells waffles.
func _halt() -> void:
	var road := Ardennes.VALLEY
	var out := batch("plain")
	var facing := func(side: float, away: float, y := 0.0) -> Transform3D: # +z looks at the road.
		var z: Vector3 = route.right(road, halt_s) * -side
		return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), route.at(road, halt_s, side * away) + Vector3.UP * y)
	# Left: platform, building, clock that has stood still ever since.
	var floor: Transform3D = facing.call(-1.0, 6.9)
	out.block(floor.translated_local(Vector3(0, -0.6, 0)), Vector3(34.0, 1.0, 3.6), Color("8d877b"))
	out.block(floor.translated_local(Vector3(0, 0.40, 1.70)), Vector3(34.0, 0.03, 0.22), Color("f2f0e8"))
	var house: Transform3D = facing.call(-1.0, 8.9, 0.3)
	_cottage(house, 15.0, 6.6, Color("a4553f"), SLATE_BLUE, Color("2f6048"))
	commit("Halt", 520.0)
	_panel(house * Transform3D(Basis.IDENTITY, Vector3(0, 3.05, 0.42)), Vector2(6.6, 0.62), Color("173f95"), [["VILLERS-PRATTE-HALTE", 0.31, 88, SAIRA]])
	out = batch("plain")
	var clock := house * Transform3D(Basis.IDENTITY, Vector3(5.6, 2.55, 0.9))
	for k in 14:
		var p := Vector3(cos(TAU * k / 14.0), sin(TAU * k / 14.0), 0) * 0.42
		var q := Vector3(cos(TAU * (k + 1) / 14.0), sin(TAU * (k + 1) / 14.0), 0) * 0.42
		out.triangle(clock.origin, clock * p, clock * q, clock.basis.z, Color("f6f3e6"))
	for hand in [Vector3(-0.17, 0.12, 0.02), Vector3(0.22, 0.24, 0.02)]: out.bar(clock * Vector3(0, 0, 0.02), clock * hand, 0.035, Color("1a1b1d"))
	# Right: a few metres of rail and the last wagon.
	var track: Transform3D = facing.call(1.0, 8.2)
	for i in 15: out.block(track.translated_local(Vector3(-8.4 + i * 1.2, -0.08, 0)), Vector3(0.24, 0.14, 2.3), Color("4f4438"))
	for z in [-0.72, 0.72]: out.block(track.translated_local(Vector3(0, 0.06, z)), Vector3(18.0, 0.14, 0.07), Color("7a5a48"))
	var brown := Color("7c3f2c")
	out.block(track.translated_local(Vector3(0, 0.78, 0)), Vector3(9.4, 0.22, 2.5), Color("26282a"))
	for x in [-3.1, 3.1]:
		for z in [-0.78, 0.78]:
			for k in 10:
				var hub := track * Vector3(x, 0.60, z)
				var side: float = signf(z)
				out.triangle(hub + track.basis.z * side * 0.06, hub + track.basis * Vector3(cos(TAU * k / 10.0) * 0.44, sin(TAU * k / 10.0) * 0.44, side * 0.06), hub + track.basis * Vector3(cos(TAU * (k + 1) / 10.0) * 0.44, sin(TAU * (k + 1) / 10.0) * 0.44, side * 0.06), track.basis.z * side, Color("3a3d40"))
	out.block(track.translated_local(Vector3(0, 1.0, -1.18)), Vector3(9.0, 2.4, 0.08), brown)
	for x in [-1.0, 1.0]:
		out.block(track.translated_local(Vector3(x * 4.46, 1.0, 0)), Vector3(0.08, 2.4, 2.4), brown.darkened(0.12))
		out.block(track.translated_local(Vector3(x * 3.15, 1.0, 1.18)), Vector3(2.7, 2.4, 0.08), brown)
		for k in 5: out.block(track.translated_local(Vector3(x * (2.0 + k * 0.56), 1.0, 1.235)), Vector3(0.05, 2.4, 0.03), brown.darkened(0.3))
	out.block(track.translated_local(Vector3(0, 1.0, 0.98)), Vector3(3.6, 0.95, 0.42), Color("d9b98a")) # The counter in the open door.
	out.block(track.translated_local(Vector3(0, 1.0, -1.1)), Vector3(3.6, 2.3, 0.05), Color("ffdf9c"))
	for k in 6: # Rounded roof.
		var a0 := PI * k / 6.0
		var a1 := PI * (k + 1) / 6.0
		var p0 := Vector3(0, 3.40 + sin(a0) * 0.42, cos(a0) * 1.36)
		var p1 := Vector3(0, 3.40 + sin(a1) * 0.42, cos(a1) * 1.36)
		out.quad(track * (p0 - Vector3.RIGHT * 4.7), track * (p0 + Vector3.RIGHT * 4.7), track * (p1 + Vector3.RIGHT * 4.7), track * (p1 - Vector3.RIGHT * 4.7), track.basis * Vector3(0, sin((a0 + a1) * 0.5), cos((a0 + a1) * 0.5)), Color("5a6165"))
	for k in 9: out.block(track.translated_local(Vector3(-1.6 + k * 0.4, 1.96, 0.95)), Vector3(0.24, 0.05, 0.20), Color("c98a3a")) # Waffles.
	commit("Waffle wagon", 420.0)
	_panel(track * Transform3D(Basis.IDENTITY, Vector3(0, 3.5, 1.42)), Vector2(5.2, 0.66), Color("f3c53a"), [["GAUFRES DE LIÈGE", 0.33, 96, SAIRA, Color("6b2a1a")]])
	commit("Waffle sign", 420.0)
	var guests := {}
	for x in [-1.0, 0.7]: _person(guests, track * Vector3(x, 0.98, 0.1), track.basis.z)
	for i in 9: Crowd.add_to_group(guests, ["stand_f_drink", "stand_m_drink", "stand_f_talk", "stand_m_cheer"][i % 4], Transform3D(Basis(Vector3.UP, atan2(track.basis.z.x, track.basis.z.z) + (PI if i % 3 == 0 else 0.0) + rng.randf_range(-0.5, 0.5)), track * Vector3(-5.4 + i * 1.3, 0.02, 2.5 + 0.5 * (i % 2))), crowd.random_look(rng))
	for i in 12: _person(guests, floor * Vector3(-13.0 + i * 2.3, 0.42, 0.6 + 0.5 * (i % 2)), floor.basis.z)
	_emit(guests)
	_helper("Waffles", preload("res://assets/bars/hosts/sjampanje_tooguitbater.glb"), road, halt_s + 7.0, 1.0)

func _cars_road() -> void:
	var length := route.roads[Ardennes.DRIVE].length
	ribbon(Ardennes.DRIVE, 6.0, length, -0.012)
	_verges(Ardennes.DRIVE, 34.0, length, 0.0, true)
	commit("Cars", 300.0)

## The Vélodrome in its valley: a wooden bowl with a silver shell, and two doors in front.
func _velodrome() -> void:
	if figures.has("hall"): return
	var door: float = route.roads[0].sections[-1].from
	var pose := frame(0, door, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	# +z looks at the arriving riders; the way out lies at +x... seen from the hall 17 m to the side.
	var out_door := pose.affine_inverse() * route.at(1, route.roads[1].sections[0].to)
	var middle := out_door.x * 0.5
	var hall := landmark_here("velodrome.glb", pose * Transform3D(Basis.IDENTITY, Vector3(middle, 0, -9.0)), 1300.0)
	figures["hall"] = hall
	var out := batch("plain")
	var navy := Color("142a43")
	var z := pose.basis.z
	var up := Vector3.UP
	const HALF := 3.9
	const TOP := 4.1
	var low := minf(0.0, out_door.x) - 9.0
	var high := maxf(0.0, out_door.x) + 9.0
	var piece := func(x0: float, x1: float, y0: float, y1: float, color: Color) -> void:
		out.quad(pose * Vector3(x0, y0, 0), pose * Vector3(x1, y0, 0), pose * Vector3(x1, y1, 0), pose * Vector3(x0, y1, 0), z, color)
	var left := minf(0.0, out_door.x)
	var right := maxf(0.0, out_door.x)
	for item in [[low, left - HALF], [left + HALF, right - HALF], [right + HALF, high]]: piece.call(item[0], item[1], -1.5, TOP, navy)
	piece.call(low, high, TOP, 9.4, navy)
	for x in [low, high]: out.quad(pose * Vector3(x, -1.5, 0), pose * Vector3(x, -1.5, -14), pose * Vector3(x, 9.4, -14), pose * Vector3(x, 9.4, 0), pose.basis.x * signf(x - middle), navy.lightened(0.05))
	out.quad(pose * Vector3(low, 9.4, 0), pose * Vector3(high, 9.4, 0), pose * Vector3(high, 9.4, -14), pose * Vector3(low, 9.4, -14), up, Color("9fa6aa"))
	for mouth in [0.0, out_door.x]:
		for side in [-1.0, 1.0]: out.block(pose * Transform3D(Basis.IDENTITY, Vector3(mouth + side * (HALF + 0.35), 0, 0.25)), Vector3(0.7, TOP + 0.4, 0.7), Color("f2c05e"))
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(mouth, TOP, 0.25)), Vector3(HALF * 2.0 + 1.4, 0.8, 0.7), Color("f2c05e"))
	var gone: float = out_door.x
	out.quad(pose * Vector3(gone - HALF, 0, -9.0), pose * Vector3(gone + HALF, 0, -9.0), pose * Vector3(gone + HALF, TOP, -9.0), pose * Vector3(gone - HALF, TOP, -9.0), z, Color("1b1d20"))
	for side in [-1.0, 1.0]: out.quad(pose * Vector3(gone + side * (HALF + 0.05), 0, 0), pose * Vector3(gone + side * (HALF + 0.05), 0, -9.0), pose * Vector3(gone + side * (HALF + 0.05), TOP, -9.0), pose * Vector3(gone + side * (HALF + 0.05), TOP, 0), pose.basis.x * -side, Color("6f6c64"))
	commit("Hall front", 900.0)
	var sign := MeshInstance3D.new()
	var quad := QuadMesh.new()
	var art: Texture2D = load("res://assets/branding/velodrome_wordmark.png")
	quad.size = Vector2(15.0, 15.0 * art.get_height() / art.get_width())
	var skin := StandardMaterial3D.new()
	skin.albedo_texture = art
	skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	skin.alpha_scissor_threshold = 0.4
	skin.emission_enabled = true
	skin.emission_texture = art
	skin.emission_energy_multiplier = 0.5
	quad.material = skin
	sign.name = "Wordmark"
	sign.mesh = quad
	sign.visibility_range_end = 700.0
	sign.transform = pose * Transform3D(Basis.IDENTITY, Vector3(middle, 7.1, 0.08))
	add_child(sign)
	for item in [[0.0, "PISTE  ↑"], [out_door.x, "SORTIE"]]:
		var label := Label3D.new()
		label.text = item[1]
		label.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
		label.font_size = 96
		label.pixel_size = 0.0060
		label.outline_size = 0
		label.modulate = navy
		label.double_sided = false
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.transform = Transform3D(pose.basis, pose * Vector3(item[0], TOP + 0.4, 0.62))
		add_child(label)
	for road in [Ardennes.OUT, Ardennes.BACK]: _hall_tube(road)

func _hall_tube(road: int) -> void:
	var sections := route.roads[road].sections
	if road == Ardennes.OUT:
		tube(road, sections[-1].from, sections[-1].to + 44.0, 3.9, 4.1, true, sections[-1].to + BLACK_AFTER)
		ribbon(road, sections[-1].to, sections[-1].to + BLACK_AFTER)
	else:
		tube(road, -44.0, sections[0].to, 3.9, 4.1, true, -BLACK_BEFORE)
		ribbon(road, -BLACK_BEFORE, 0.0)
	commit("Hall tunnel %d" % road, 240.0)

# --- ends and signs ------------------------------------------------------------------------------------------------

## The other ends, where the tunnels to Ghent begin: under the railway, as in Flanders.
func _ends(way: int) -> void:
	var sections := route.roads[way].sections
	if way == Ardennes.WAY_OUT:
		tube(way, -44.0, sections[0].to, 3.9, 4.1, true, -BLACK_BEFORE)
		ribbon(way, -BLACK_BEFORE, 0.0)
		commit("Tunnel start", 240.0)
	else:
		tube(way, sections[-1].from, sections[-1].to + 44.0, 3.9, 4.1, true, sections[-1].to + BLACK_AFTER)
		ribbon(way, sections[-1].to, sections[-1].to + BLACK_AFTER)
		commit("Tunnel end", 240.0)
	var wall := frame(way, sections[0].to, 0.0, -Path.ROAD_Y) if way == Ardennes.WAY_OUT else frame(way, sections[-1].from, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	railway(wall, [0.0], -150.0, 150.0, Color("8e1628"))
	commit("Railway %d" % way, 900.0)

func _portal_out() -> void:
	arch(0, 118.0, 5, 3, 0.0, false, "ard_arches")
	commit("Border arch", 420.0)

func _climb_arches(way: int) -> void:
	for item in route.sectors:
		if item.road != way or item.has("ways"): continue
		arch(way, item.from - 2.0, ARCHES[item.key], 0, 0.0, false, "ard_arches")
		arch(way, item.to + 1.0, ARCHES[item.key], 1, 0.0, false, "ard_arches")
		commit("Arch " + item.key, 420.0)
		for i in 9:
			var s: float = lerpf(item.from + 12.0, item.to - 8.0, (i + rng.randf() * 0.7) / 9.0)
			var side := -1.0 if i % 2 else 1.0
			if absf(s - hills.data.marks.attic) < 16.0 and way == 0 or ardennes.in_wedge(way, s, side): continue
			var pose := frame(way, s, side * (route.half_width(way, s) + 1.5)).rotated_local(Vector3.UP, PI + side * 0.5)
			var o := pose.origin + Vector3.UP * 2.1
			var x := pose.basis.x * 0.72
			batch("ard_boards").quad(o - x, o + x, o + x + Vector3.UP * 0.36, o - x + Vector3.UP * 0.36, pose.basis.z, Color.WHITE, board_uv(8 + (i * 3 + int(item.from)) % 8))
		commit("Hand-made " + item.key, 130.0)

func _signs(which: int) -> void:
	var blue := Color("123a7c")
	match which:
		0:
			_board(0, 84.0, 5.6, Vector2(2.9, 1.25), blue, [["VILLERS PRATTE  5", 0.82, 88, SAIRA], ["REMOUCHAMPS", 0.36, 72, SAIRA]])
			_board(0, hills.span(0, "redoute").from - 16.0, 5.4, Vector2(2.4, 1.3), Color("f2efe6"), [["2ème vitesse", 0.86, 70, SAIRA, INK], ["conseillée", 0.36, 70, SAIRA, INK]])
			_board(0, hills.span(0, "woods").from + 26.0, 5.0, Vector2(1.9, 1.5), Color("f2efe6"), [["⚠", 0.92, 170, SAIRA, Color("d6202c")], ["SANGLIERS", 0.32, 66, SAIRA, INK]])
		1:
			_board(1, 200.0, 6.6, Vector2(2.6, 1.2), blue, [["STOCKEU  ↑", 0.76, 96, SAIRA], ["GENT  ·  LIÈGE", 0.30, 66, SAIRA]])
		2:
			var border: Dictionary = hills.span(1, "border")
			_board(1, border.from + 40.0, 5.6, Vector2(2.4, 1.1), blue, [["GENT", 0.72, 110, SAIRA], ["via tunnel", 0.28, 66, SAIRA]])
		3:
			_board(0, hills.span(0, "plaza").from + 10.0, -5.8, Vector2(2.6, 1.1), Color("0062c5"), [["VÉLODROME", 0.70, 92, SAIRA], ["250 m  ·  bois", 0.28, 62, SAIRA]])

func animate(dt: float, ride: Node) -> void:
	if life == null: return
	if hut_name != null and hut_name.text.is_empty():
		var known := String(ride.game.player_display_name).strip_edges().to_upper()
		hut_name.text = "ALLEZ " + (known if known not in ["", "JIJ", "YOU"] and known.length() < 12 else "TOI")
		hut_name.basis.x = hut_name.basis.x.normalized() * clampf(9.0 / (hut_name.text.length() * 2.7 * 0.6), 0.2, 0.62)
	life.animate(dt, ride)
	if attic.ready_: attic.animate(dt, ride)
