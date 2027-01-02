extends "res://venues/flanders/flanders_world.gd"
## Everything beside the roads around Villers Pratte: the motorway over La Redoute and the
## champagne bar on its top, spruce woods, the high fens with the stones of the winners, the
## old circuit, the waterfall, the town with its abbey and carnival, and the Vélodrome.
## What moves lives in ardennes_life.gd, the attic in ardennes_attic.gd.
const Ardennes := preload("res://venues/ardennes/ardennes_route.gd")
const Life := preload("res://venues/ardennes/ardennes_life.gd")
const Attic := preload("res://venues/ardennes/ardennes_attic.gd")
const Nature := preload("res://venues/ardennes/ardennes_nature.gd")
const Works := preload("res://venues/ardennes/ardennes_works.gd")
const River := preload("res://venues/ardennes/ardennes_river.gd")
const Safari := preload("res://venues/ardennes/ardennes_safari.gd")
const Jump := preload("res://venues/ardennes/ardennes_jump.gd")
const Curtain := preload("res://venues/ardennes/ardennes_curtain.gd")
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
var nature: Nature ## Woods, rocks and streams.
var works: Works ## The industrial estate on the flat road.
var river: River ## The winners, the waterfall and the cave along the Amblève.
var safari: Safari ## The ponies and the safari park.
var jump: Jump ## Bicycles that come over instead of along.
var curtain: Curtain ## Keeps what the woods hide out of the picture.
var snow := -1.0
var later: Array[Callable] = [] ## Roads you may still choose: built while you ride.
var _planned := {}
var chalet: Transform3D
var helipad := Vector3(28, 4.0, 0.5) ## On the chalet; see build_ardennes.py.
var halt_s := 0.0 ## The old station beside the way around the Stockeu.
var chalet_s := 0.0
var bar_s := 0.0
var monument_s := 0.0
const PAINT_EDGE_M := 0.35 ## Between the outermost letter and the grass.
var hut_name: Label3D

func plan(way: int) -> void:
	if planned.has(way): return
	if planned.is_empty():
		hills = route as Flanders
		ardennes = route as Ardennes
		var list := hills.data.trees
		for i in range(0, list.size(), 5):
			var key := Vector2i(int(list[i + 3]), int(list[i + 4] / CHUNK))
			if not _trees.has(key): _trees[key] = []
			_trees[key].append(Vector3(list[i], list[i + 2], list[i + 1]))
		curtain = Curtain.new()
		add_child(curtain)
		curtain.build(self)
		river = River.new()
		add_child(river)
		river.build(self)
		safari = Safari.new()
		add_child(safari)
		safari.build(self)
		jump = Jump.new()
		add_child(jump)
		jump.build(self)
		_choose_places()
		life = Life.new()
		add_child(life)
		attic = Attic.new()
		add_child(attic)
		nature = Nature.new()
		add_child(nature)
		nature.build(self)
		works = Works.new()
		add_child(works)
		works.build(self)
		river.clear_views()
		safari.clear_views()
		jump.clear_views()
		tasks.append_array([_land, life.build.bind(self)])
	var first := planned.is_empty()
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
			_plan(tasks, Ardennes.FLAT, 0.0, near)
			_plan(later, Ardennes.FLAT, 0.0, INF)
			_plan(later, Ardennes.GATE, 0.0, INF)
			_plan(later, Ardennes.LOOP, 0.0, INF)
			_plan(later, Ardennes.OUT, ardennes.join_s - near, INF)
		Ardennes.WAY_VALLEY:
			_plan(tasks, Ardennes.BACK, 0.0, ardennes.valley_s + near)
			_plan(tasks, Ardennes.VALLEY, 0.0, INF)
			_plan(tasks, Ardennes.BACK, ardennes.valley_join_s - near, INF)
			_plan(tasks, Ardennes.FLAT, 0.0, near)
		Ardennes.WAY_LOOP:
			_plan(tasks, Ardennes.BACK, 0.0, ardennes.fork_s + near)
			_plan(tasks, Ardennes.VALLEY, 0.0, near)
			_plan(tasks, Ardennes.LOOP, 0.0, INF)
			_plan(tasks, Ardennes.OUT, ardennes.join_s - near, INF)
		Ardennes.WAY_FROM_BERLIN:
			_plan(tasks, Ardennes.BACK, 0.0, near)
			_plan(tasks, Ardennes.OUT, ardennes.metro_join_s - near, INF)
		Ardennes.WAY_FLAT, Ardennes.WAY_GATE, Ardennes.WAY_HILLS, Ardennes.WAY_HILLS_GATE:
			_plan(tasks, Ardennes.BACK, 0.0, ardennes.flat_s + near)
			_plan(tasks, Ardennes.VALLEY, 0.0, INF)
			_plan(tasks, Ardennes.FLAT, 0.0, INF)
			_plan(tasks, Ardennes.GATE, 0.0, INF)
	if first: # Streams and distant woods come last: from the tunnel you see neither.
		tasks.append_array(nature.tasks())
		tasks.append_array(nature.far_tasks())

## Whatever may still be needed goes to the end of the queue.
func plan_rest() -> void:
	tasks.append_array(later)
	later.clear()

func _choose_places() -> void:
	bar_s = hills.span(Ardennes.OUT, "plateau").from + 34.0
	monument_s = hills.span(Ardennes.BACK, "stockeu").to + 34.0
	chalet_s = hills.span(Ardennes.OUT, "circuit").from + 250.0
	halt_s = hills.span(Ardennes.VALLEY, "ravel").from + 330.0
	for x in [-5.0, 5.0]:
		reserved.append(p2(route.at(Ardennes.BACK, ardennes.valley_s - 36.0, x)))
		reserved.append(p2(route.at(Ardennes.BACK, ardennes.metro_s - 36.0, x)))
	sight(route.at(Ardennes.METRO, Ardennes.METRO_M, -6.0) + Vector3.UP * 5.0, 60.0)
	for k in 12: reserved.append(p2(route.at(Ardennes.BACK, route.roads[Ardennes.BACK].sections[-1].from - 17.0 + k * 1.4, 4.6)))
	var at := frame(Ardennes.OUT, chalet_s, 88.0)
	var toward: Vector3 = (route.at(Ardennes.OUT, chalet_s - 70.0) - at.origin) * Vector3(1, 0, 1)
	chalet = Transform3D(Basis(Vector3.UP.cross(toward.normalized()), Vector3.UP, toward.normalized()), at.origin)
	chalet.origin.y = maxf(hills.land(p2(at.origin)), route.at(Ardennes.OUT, chalet_s).y - 3.0) + 1.5
	for spot in [[Ardennes.OUT, bar_s, 9.0], [Ardennes.OUT, bar_s + 9.0, 9.0], [Ardennes.OUT, bar_s - 9.0, 9.0], [Ardennes.BACK, monument_s, -7.5], [Ardennes.OUT, hills.data.marks.attic, -9.0], [Ardennes.OUT, hills.data.marks.attic + 7.0, -9.0], [Ardennes.OUT, hills.data.marks.attic - 7.0, -9.0]]:
		reserved.append(p2(route.at(spot[0], spot[1], spot[2])))
		for k in 5: keep_free(p2(route.at(spot[0], spot[1] + (k - 2) * 2.0, spot[2])))
	sight(route.at(Ardennes.OUT, hills.data.marks.attic + 1.0, -9.5) + Vector3.UP * 1.35, 46.0)
	var zoo: float = hills.span(Ardennes.OUT, "foot").from + 34.0
	for s in [zoo - 8.0, zoo + 9.0]: sight(route.at(Ardennes.OUT, s, 12.5) + Vector3.UP * 2.9, 40.0)
	for k in 14: keep_free(p2(route.at(Ardennes.OUT, zoo - 14.0 + k * 2.4, 13.0)))
	sight(route.at(Ardennes.OUT, bar_s + 1.0, 9.0) + Vector3.UP * 1.5, 42.0)
	sight(chalet.origin + Vector3.UP * 5.0, 150.0)
	var square := _square_span()
	sight(route.at(Ardennes.OUT, (square.x + square.y) * 0.5, -60.0) + Vector3.UP * 9.0, 92.0)
	sight(route.at(Ardennes.BACK, monument_s, -7.5) + Vector3.UP * 2.0, 40.0)
	for side in [-9.5, 8.2]: sight(route.at(Ardennes.VALLEY, halt_s, side) + Vector3.UP * 2.0, 46.0)
	# Nor in the way of the postman, the clerk and the snail.
	var works_s: float = hills.span(Ardennes.FLAT, "works").from
	for k in 26: reserved.append(p2(route.at(Ardennes.FLAT, works_s + 522.0 + k * 2.2, -4.9)))
	# Nothing and nobody between the road and the window of the attic.
	for k in 14:
		var s: float = hills.data.marks.attic - 15.6 + k * 2.4
		for lateral in [-4.0, -5.2]: reserved.append(p2(route.at(Ardennes.OUT, s, lateral)))
		keep_free(p2(route.at(Ardennes.OUT, s, -8.0)))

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
				[bar_s, _champagne], [marks.attic - 60.0, attic.build.bind(self)], [hills.span(road, "fagnes").from + 5.0, _milestones.bind(road)], [chalet_s - 130.0, _chalet], [hills.span(road, "circuit").from + 30.0, _circuit_start],
				[hills.span(road, "town").from + 5.0, _abbey], [hills.span(road, "town").from + 140.0, _square_life], [last - 170.0, _velodrome], [last - 170.0, _cars_road], [last - 170.0, _signs.bind(3)], [ardennes.metro_join_s - 70.0, _metro_exit], [ardennes.join_s - 60.0, _wedge.bind(1)], [ardennes.join_s - 60.0, _rosier_arch]]
		Ardennes.BACK:
			return [[0.0, _velodrome], [61.0, _metro_station], [80.0, _signs.bind(1)], [180.0, _town_exit], [ardennes.valley_s - 60.0, _valley_signpost], [ardennes.flat_s - 60.0, _flat_signpost], [last - 80.0, _side_street], [hills.span(road, "stockeu").from + 1.0, _climb_arches.bind(1)], [monument_s, _monument], [ardennes.fork_s - 30.0, _wedge.bind(0)], [ardennes.fork_s - 60.0, _signpost], [last - 200.0, _ends.bind(1)], [last - 200.0, _signs.bind(2)], [hills.span(road, "faucons").from - 30.0, _figures.bind(1)]]
		Ardennes.VALLEY:
			return [[0.0, _wedge.bind(2)], [70.0, _railway_signs], [halt_s - 20.0, _halt], [last - 150.0, _wedge.bind(3)]]
		Ardennes.FLAT:
			return [[0.0, _wedge.bind(4)], [ardennes.gate_s, _wedge.bind(6)], [last - 170.0, _wedge.bind(5)], [marks.bridge - 25.0, _stone_bridge], [ardennes.gate_s - 60.0, _gate_signpost]] + works.places() + river.places() + safari.places() + jump.places()
		Ardennes.GATE:
			return [[0.0, _east_gate]]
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
		"plain", "facades", "ard_fronts", "works_walls":
			shader.shader = preload("res://venues/ardennes/ardennes_solid.gdshader")
			shader.set_shader_parameter("grain", load(ART + "asphalt.png"))
			if key != "plain": shader.set_shader_parameter("skin", load((FOLDER if key != "facades" else ART) + key + ".png"))
			shader.set_shader_parameter("glow", 0.9 if key in ["ard_fronts", "works_walls"] else 0.35)
		"ard_arches", "ard_boards", "works_signs", "works_boards", "doyenne_winners":
			var cloth := StandardMaterial3D.new()
			cloth.vertex_color_use_as_albedo = true
			cloth.vertex_color_is_srgb = true
			cloth.roughness = 0.9
			cloth.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			cloth.albedo_texture = load(FOLDER + key + (".jpg" if key == "works_boards" else ".png"))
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
		"far":
			shader.shader = preload("res://venues/ardennes/ardennes_far.gdshader")
			shader.set_shader_parameter("grain", load(ART + "asphalt.png"))
		"stream":
			shader.shader = preload("res://venues/ardennes/ardennes_stream.gdshader")
			shader.set_shader_parameter("grain", load(ART + "asphalt.png"))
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

# --- land ------------------------------------------------------------------------

func _land() -> void:
	var land := LAND.instantiate() as Node3D
	land.name = "ArdennesLand"
	for tile: MeshInstance3D in land.find_children("*", "MeshInstance3D", true, false):
		tile.material_override = paint("woods" if String(tile.name).begins_with("wood") else "land")
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.visibility_range_end = 1300.0
	add_child(land)

# --- roads --------------------------------------------------------------------------------------

func ribbon(road: int, from: float, to: float, y := 0.0, half := -1.0, offset := 0.0, cobbles := -1.0, line := false) -> void:
	# Where the loop touches another road it lies a finger lower.
	var low := y
	if road in [Ardennes.LOOP, Ardennes.VALLEY, Ardennes.FLAT, Ardennes.GATE] and (from < 40.0 or to > route.roads[road].length - 40.0): low -= 0.014
	super.ribbon(road, from, to, low, half, offset, cobbles, line)

## Beside the river the road is painted like the real ones here: no overtaking in the bends.
func _marking(road: int, s: float) -> float:
	if road != Ardennes.FLAT or route.roads[road].section(s).key in ["works", "town"]: return 1.0
	return 0.8 if absf(route.curvature(road, s - 12.0)) > 0.006 or absf(route.curvature(road, s + 12.0)) > 0.006 else 0.7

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
					elif paved and road != Ardennes.OUT: p.y -= 0.06 if road in [Ardennes.DRIVE, Ardennes.FROM_METRO] else 0.035 # Never over the road that it leaves.
					if k > 0 and side > 0.0 and road == Ardennes.BACK and s > turning.x and s < turning.y: p.y -= 0.16 # Here the side street crosses it.
					if k == 8: p.y = hills.land(p2(p)) - 0.4
					elif drop > 0.0 and k > 1: p.y = lerpf(p.y, minf(p.y, hills.land(p2(p)) + 0.3), drop * smoothstep(1.0, 4.0, away - half))
					var trampled := mud * (1.0 - smoothstep(0.3, 3.2, away - half)) + 0.12 * mud
					row.append([p, _uv(p), Color(1.0 - trampled, 1, 1) if not paved else Color("827d73").lerp(Color("726e66"), rng.randf())])
			if not before.is_empty() and not row.is_empty():
				for k in 8: _patch(out, before[k], before[k + 1], row[k + 1], row[k])
			before = row

func _stretch(road: int, a: float, b: float, key: String) -> void:
	match key:
		"tunnel":
			ribbon(road, a, b)
			commit("%s %d" % [key, int(a)])
			return
		"river": _river_road(road, a, b)
		"foot": _foot(road, a, b)
		"redoute": _redoute(road, a, b)
		"plateau": _camp(road, a, b) if road == Ardennes.BACK else _plateau(road, a, b)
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
		"ambleve", "riverside", "ravin", "safari": _riverside(road, a, b)
		"works": _works_road(road, a, b)
		"bridge": ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	if road == Ardennes.FLAT: river.winners(a, b)
	if key not in ["town", "plaza"]: _field_trees(road, a, b)
	if key not in ["town", "plaza", "works", "bridge"]: nature.roadside(road, a, b, 3.0 if key in ["redoute", "stockeu", "faucons", "rosier"] else 0.0)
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
	if ardennes.lie(road, s, side) in [Ardennes.VALE, Ardennes.ROCK]: return false # Nobody builds there.
	var pose := frame(road, s, side * away)
	var z: Vector3 = route.right(road, s) * -side
	pose = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), pose.origin)
	for x in [-0.5, 0.5]:
		if not is_free(p2(pose * Vector3(x * wide, 0, -3.0)), 6.8): return false
	for x in [-0.5, 0.0, 0.5]: keep_free(p2(pose * Vector3(x * wide, 0, -3.3))) # No trees in the living room.
	var walls := [Color("a39b8c"), Color("8f887c"), Color("e4ddcd"), Color("b3a48c")]
	_cottage(pose, wide, 6.6, walls[rng.randi_range(0, 3)], SLATE_BLUE, [Color("2f6048"), Color("7a2a2a"), Color("3a4a5c")][rng.randi_range(0, 2)])
	return true

func _river_road(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	_verges(road, a, b, 0.2)
	people(road, a, b, 1.0, 0.8, 1, 0.45)
	people(road, a, b, -1.0, 0.7, 1, 0.12)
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

func _woods(road: int, a: float, b: float, crowd_per_m: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.4)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.7, 1, crowd_per_m)

## Through the industrial estate: kerbs, street lamps, workers who came out to have a look.
func _works_road(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	_verges(road, a, b, 0.15)
	for side in [-1.0, 1.0]:
		pavement(road, a, b, side, 1.8)
		people(road, a, b, side, 0.9, 1, 0.22, false, 0.1)
	var tower := a > works.from + 640.0 # Nothing stands in front of the radio tower there.
	_rows(road, a, b, "plane", 15.0, 8.4, [-1.0] if tower else [-1.0, 1.0], true)
	lamp(frame(road, (a + b) * 0.5, 5.6 if int(a / CHUNK) % 2 else -5.6).rotated_local(Vector3.UP, -PI * 0.5 if int(a / CHUNK) % 2 else PI * 0.5))

## Three arches of rubble stone with a hump, as over every stream here.
func _stone_bridge() -> void:
	var road := Ardennes.FLAT
	var middle: float = hills.data.marks.bridge
	const HALF := 25.0
	const SPAN := 8.4 ## Of one arch.
	const PIER := 1.7
	var out := batch("plain")
	var up := Vector3.UP
	var stone := func() -> Color: return Color("8f8a7e").lerp(Color("6f6b61"), rng.randf()).lerp(Color("9a8a6c"), rng.randf() * 0.35)
	var low: float = route.roads[road].y(middle) - 6.4
	var under := func(x: float) -> float: # Height of the stone above the water, x metres from the middle.
		var i := roundi(x / (SPAN + PIER))
		if absi(i) > 1: return low
		var off := x - i * (SPAN + PIER)
		if absf(off) >= SPAN * 0.5: return low
		return low + 1.7 + sqrt(maxf(0.0, 1.0 - pow(off / (SPAN * 0.5), 2.0))) * (3.05 if i == 0 else 2.55)
	for side in [-1.0, 1.0]:
		var x := -HALF
		var facing: Vector3 = route.right(road, middle) * side
		var wide := route.half_width(road, middle) + 0.75
		while x < HALF - 0.01:
			var e := minf(x + 0.6, HALF)
			var p := route.at(road, middle + x, side * wide)
			var q := route.at(road, middle + e, side * wide)
			var y0: float = under.call(x + 0.001)
			var y1: float = under.call(e - 0.001)
			var top0 := p.y + 1.0
			var top1 := q.y + 1.0
			for k in 5: # Courses, each stone in its own shade.
				var a := lerpf(y0, top0, k / 5.0)
				var b := lerpf(y1, top1, k / 5.0)
				var c := lerpf(y1, top1, (k + 1) / 5.0)
				var d := lerpf(y0, top0, (k + 1) / 5.0)
				out.quad(Vector3(p.x, a, p.z), Vector3(q.x, b, q.z), Vector3(q.x, c, q.z), Vector3(p.x, d, p.z), facing, stone.call())
			if y0 > low + 0.1 or y1 > low + 0.1: # The voussoirs stand out a little.
				out.quad(Vector3(p.x, y0, p.z) + facing * 0.12, Vector3(q.x, y1, q.z) + facing * 0.12, Vector3(q.x, y1 + 0.55, q.z) + facing * 0.12, Vector3(p.x, y0 + 0.55, p.z) + facing * 0.12, facing, Color("b3ab98") if int(x / 0.6) % 2 else Color("a49c89"))
			var ip := route.at(road, middle + x, side * (wide - 0.42))
			var iq := route.at(road, middle + e, side * (wide - 0.42))
			var tone: Color = stone.call()
			out.quad(Vector3(ip.x, p.y - 0.1, ip.z), Vector3(iq.x, q.y - 0.1, iq.z), Vector3(iq.x, top1, iq.z), Vector3(ip.x, top0, ip.z), -facing, tone)
			out.quad(Vector3(p.x, top0, p.z) + facing * 0.08, Vector3(q.x, top1, q.z) + facing * 0.08, Vector3(iq.x, top1, iq.z) - facing * 0.08, Vector3(ip.x, top0, ip.z) - facing * 0.08, up, Color("b3ab98").darkened(rng.randf() * 0.1))
			# The strip between wall and road.
			var r := route.at(road, middle + x, side * (wide - 0.9))
			var t := route.at(road, middle + e, side * (wide - 0.9))
			out.quad(r + up * 0.02, t + up * 0.02, Vector3(iq.x, q.y + 0.02, iq.z), Vector3(ip.x, p.y + 0.02, ip.z), up, Color("77746a"))
			if side > 0.0: # The vault.
				var far0 := route.at(road, middle + x, -wide)
				var far1 := route.at(road, middle + e, -wide)
				out.quad(Vector3(p.x, y0, p.z), Vector3(q.x, y1, q.z), Vector3(far1.x, y1, far1.z), Vector3(far0.x, y0, far0.z), Vector3.DOWN if absf(y0 - y1) < 1.0 else (q - p).normalized() * (1.0 if y0 < y1 else -1.0), Color("6a665c").darkened(rng.randf() * 0.1))
			x = e
		for i in [-1.0, 1.0]: # Cutwaters, pointed against the current.
			var s: float = middle + i * (SPAN + PIER) * 0.5
			var nose := route.at(road, s, side * (wide + 1.5))
			var l := route.at(road, s - PIER * 0.5, side * wide)
			var n := route.at(road, s + PIER * 0.5, side * wide)
			var high := low + 3.2
			for part in [[l, nose], [nose, n]]:
				var u: Vector3 = part[0]
				var w: Vector3 = part[1]
				out.quad(Vector3(u.x, low - 1.0, u.z), Vector3(w.x, low - 1.0, w.z), Vector3(w.x, high, w.z), Vector3(u.x, high, u.z), facing, stone.call())
			out.triangle(Vector3(l.x, high, l.z), Vector3(nose.x, high, nose.z), Vector3(n.x, high, n.z), up, Color("a49c89"))
	_board(road, middle - 34.0, 5.0, Vector2(2.3, 1.15), Color("5b3a26"), [["PONT DE L'AMBLÈVE", 0.72, 74, SAIRA], ["1787  ·  un peu bossu", 0.28, 52, SAIRA, YELLOW]])
	people(road, middle - 10.0, middle + 10.0, 1.0, 0.1, 1, 0.35)
	commit("Stone bridge", 700.0)

func _flat_signpost() -> void:
	_gantry(Ardennes.BACK, ardennes.flat_s - 36.0, [Color("14545e"), "↖  VILLERS PRATTE", "PAR L'AMBLÈVE  ·  PLAT", 92], [Color("123a7c"), "GAND  ↑", "ROCHE-AUX-FAUCONS"])

func _gate_signpost() -> void:
	_gantry(Ardennes.FLAT, ardennes.gate_s - 36.0, [Color("14545e"), "↖  ENCORE UN TOUR", "7,0 km  ·  PLAT", 96], [WINE, "VÉLODROME  ↗", "PORTE EST", 112])

## The east gate of the Vélodrome: a door in the side of the hall, and a car park before it.
func _east_gate() -> void:
	var road := Ardennes.GATE
	var door: float = route.roads[road].sections[0].to
	var pose := frame(road, door, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	var out := batch("plain")
	var navy := Color("142a43")
	var gold := Color("f2c05e")
	const HALF := 3.9
	const TOP := 4.1
	var z := pose.basis.z
	for item in [[-13.0, -HALF, -1.5, TOP], [HALF, 13.0, -1.5, TOP], [-13.0, 13.0, TOP, 8.6]]:
		out.quad(pose * Vector3(item[0], item[2], 0), pose * Vector3(item[1], item[2], 0), pose * Vector3(item[1], item[3], 0), pose * Vector3(item[0], item[3], 0), z, navy)
	for x in [-13.0, 13.0]: out.quad(pose * Vector3(x, -1.5, 0), pose * Vector3(x, -1.5, -46), pose * Vector3(x, 8.6, -46), pose * Vector3(x, 8.6, 0), pose.basis.x * signf(x), navy.lightened(0.05))
	out.quad(pose * Vector3(-13, 8.6, 0), pose * Vector3(13, 8.6, 0), pose * Vector3(13, 8.6, -46), pose * Vector3(-13, 8.6, -46), Vector3.UP, Color("9fa6aa"))
	for side in [-1.0, 1.0]: out.block(pose * Transform3D(Basis.IDENTITY, Vector3(side * (HALF + 0.35), 0, 0.25)), Vector3(0.7, TOP + 0.4, 0.7), gold)
	out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, TOP, 0.25)), Vector3(HALF * 2.0 + 1.4, 0.8, 0.7), gold)
	commit("East gate", 700.0)
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 5.2, 0.1)), Vector2(12.0, 2.6), navy, [["VÉLODROME", 1.60, 300, SAIRA], ["PORTE EST", 0.42, 100, SAIRA, gold]])
	commit("East gate sign", 420.0)
	tube(road, door, route.roads[road].length + 22.0, 3.9, 4.1, true, route.roads[road].length + BLACK_AFTER)
	ribbon(road, door, route.roads[road].length + BLACK_AFTER)
	commit("East tunnel", 240.0)
	var side := Ardennes.PARKING
	var length := route.roads[side].length
	ribbon(side, 5.0, length, -0.012)
	_verges(side, 13.0, length, 0.0, true)
	_board(road, maxf(4.0, door - 52.0), 5.8, Vector2(1.9, 0.9), Color("f2c52e"), [["VOITURES  →", 0.50, 58, SAIRA, INK], ["MOTOS  ·  TV", 0.20, 46, SAIRA, INK]], 1.7)
	commit("Car park", 300.0)

## Down through the woods: arrows on the outside of the bends, a rail along the valley.
func _descent(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.35)
	for side in [-1.0, 1.0]: people(road, a, b, side, 1.0, 1, 0.12)
	var s := a
	while s < b:
		var bend := route.curvature(road, s)
		var side := -signf(bend)
		if absf(bend) > 1.0 / 190.0 and not ardennes.in_wedge(road, s, side):
			var pose := frame(road, s, side * (route.half_width(road, s) + 1.15)).rotated_local(Vector3.UP, PI)
			_panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0.75, 0)), Vector2(1.1, 0.8), Color("c42230"), [["»" if bend > 0.0 else "«", 0.44, 200, SAIRA]])
		s += 16.0
	_guard(road, a, b)

## Beside the water: a road with a low wall of wooden posts, and somebody fishing now and then.
func _riverside(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	_verges(road, a, b, 0.25)
	if route.roads[road].section((a + b) * 0.5).key != "safari": # Nobody goes for a walk among the bears.
		for side in [-1.0, 1.0]: people(road, a, b, side, 0.9, 1, 0.12)
	_guard(road, a, b)

## Above the Roche-aux-Faucons there is no room for camper vans: a strip of grass, and then
## the drop. Small tents fit, behind the people and before the rail.
func _camp(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.5)
	for side in [-1.0, 1.0]:
		people(road, a, b, side, 0.7, 2, 0.6)
		var s := a + rng.randf_range(1.5, 3.0)
		while s < b - 1.5:
			var away := route.half_width(road, s) + rng.randf_range(4.1, 4.5)
			var spot := frame(road, s, side * away)
			var lie := ardennes.lie(road, s, side)
			var step := rng.randf_range(3.9, 5.6)
			s += step
			if lie in [Ardennes.ROCK, Ardennes.BANK] or ardennes.in_wedge(road, s, side) or not is_free(p2(spot.origin), 6.2) or rng.randf() < 0.12: continue
			var z: Vector3 = route.right(road, s) * -side
			_tent(Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z).rotated(Vector3.UP, rng.randf_range(-0.35, 0.35)), spot.origin))
	_guard(road, a, b, 6.2)

## A dome of eight panels, or the ridge tent of somebody's grandfather. The door is on +z.
func _tent(place: Transform3D) -> void:
	var out := batch("plain")
	var colours: Array = [[Color("e8772e"), Color("f1b13b")], [Color("2f7d5b"), Color("9cc36b")], [Color("2f6fb0"), Color("d9e2e6")], [Color("c23b3b"), Color("e9d9c4")], [Color("7a5aa6"), Color("c9b7dc")], [Color("e3c332"), Color("5d6a72")]][rng.randi_range(0, 5)]
	var dark := Color("2a2d30")
	if rng.randf() < 0.65:
		var ring := func(k: int, step: int) -> Vector3:
			var turn := TAU * (k + 0.5) / 8.0
			var up: float = [0.0, 0.52, 0.95, 1.18][step]
			var wide: float = [1.0, 0.93, 0.60, 0.0][step]
			return place * Vector3(sin(turn) * 1.22 * wide, up - 0.06, cos(turn) * 1.32 * wide)
		for k in 8:
			var facing: Vector3 = place.basis * Vector3(sin(TAU * (k + 1) / 8.0), 0.6, cos(TAU * (k + 1) / 8.0))
			for step in 2: out.quad(ring.call(k, step), ring.call(k + 1, step), ring.call(k + 1, step + 1), ring.call(k, step + 1), facing, colours[k % 2])
			out.triangle(ring.call(k, 2), ring.call(k + 1, 2), ring.call(k, 3), facing + Vector3.UP, colours[k % 2].lightened(0.12))
		# The door, half open.
		out.quad(place * Vector3(-0.36, 0.0, 1.30), place * Vector3(0.36, 0.0, 1.30), place * Vector3(0.26, 0.62, 1.20), place * Vector3(-0.26, 0.62, 1.20), place.basis.z, dark)
		out.quad(place * Vector3(0.30, 0.0, 1.32), place * Vector3(0.62, 0.0, 1.27), place * Vector3(0.50, 0.55, 1.18), place * Vector3(0.24, 0.62, 1.22), place.basis.z, colours[1].lightened(0.1))
	else:
		for x in [-1.0, 1.0]:
			out.quad(place * Vector3(x * 1.02, -0.05, 1.25), place * Vector3(x * 1.02, -0.05, -1.25), place * Vector3(0, 1.26, -1.25), place * Vector3(0, 1.26, 1.25), place.basis * Vector3(x, 0.7, 0), colours[0].darkened(0.0 if x > 0.0 else 0.06))
			out.triangle(place * Vector3(x * 1.0, -0.05, 1.2), place * Vector3(x * 0.22, -0.05, 1.2), place * Vector3(0, 1.22, 1.2), place.basis.z, colours[1])
			for z in [-1.0, 1.0]: out.bar(place * Vector3(x * 0.55, 0.62, z * 1.25), place * Vector3(x * 1.25, -0.05, z * 1.7), 0.02, Color("e9e4d2"))
		out.triangle(place * Vector3(-0.24, -0.05, 1.19), place * Vector3(0.24, -0.05, 1.19), place * Vector3(0, 1.2, 1.19), place.basis.z, dark)
		out.triangle(place * Vector3(-1.0, -0.05, -1.24), place * Vector3(1.0, -0.05, -1.24), place * Vector3(0, 1.25, -1.24), -place.basis.z, colours[0].darkened(0.15))
		for z in [-1.26, 1.26]: out.bar(place * Vector3(0, -0.1, z), place * Vector3(0, 1.34, z), 0.04, Color("9a7b4f"))
	# What stays outside: a cool box, a folding chair, or boots drying on a stick.
	match rng.randi_range(0, 3):
		0: out.block(place * Transform3D(Basis(Vector3.UP, 0.3), Vector3(1.55, -0.02, 0.9)), Vector3(0.5, 0.34, 0.32), Color("3f86c4"))
		1:
			var seat := place * Transform3D(Basis(Vector3.UP, 0.5), Vector3(1.6, 0, 0.8))
			for x in [-0.24, 0.24]:
				out.bar(seat * Vector3(x, 0, 0.2), seat * Vector3(x, 0.85, -0.28), 0.035, Color("c4c8c6"))
				out.bar(seat * Vector3(x, 0, -0.22), seat * Vector3(x, 0.44, 0.2), 0.035, Color("c4c8c6"))
			for face in [1.0, -1.0]:
				out.quad(seat * Vector3(-0.24, 0.42, 0.2), seat * Vector3(0.24, 0.42, 0.2), seat * Vector3(0.24, 0.40, -0.12), seat * Vector3(-0.24, 0.40, -0.12), Vector3.UP * face, colours[1])
				out.quad(seat * Vector3(-0.24, 0.44, -0.10), seat * Vector3(0.24, 0.44, -0.10), seat * Vector3(0.24, 0.84, -0.27), seat * Vector3(-0.24, 0.84, -0.27), seat.basis.z * face, colours[1])

## Where the land falls away: posts with a rail.
func _guard(road: int, a: float, b: float, away := 1.75) -> void:
	if road == Ardennes.FLAT: return _steel(road, a, b)
	var out := batch("plain")
	var wood := Color("6f5a43")
	for side in [-1.0, 1.0]:
		var s := a
		while s < b - 0.1:
			var e := minf(s + 3.0, b)
			if ardennes.lie(road, s, side) == Ardennes.VALE and ardennes.lie(road, e, side) == Ardennes.VALE and not ardennes.in_wedge(road, s, side):
				var u := route.at(road, s, side * (route.half_width(road, s) + away))
				var w := route.at(road, e, side * (route.half_width(road, e) + away))
				out.block(Transform3D(Basis(route.right(road, s), Vector3.UP, route.direction(road, s)), u - Vector3.UP * 0.3), Vector3(0.16, 1.02, 0.16), wood)
				out.bar(u + Vector3.UP * 0.56, w + Vector3.UP * 0.56, 0.13, wood.lightened(0.10))
			s = e

## Along the Amblève: a steel rail on the side of the water, with a plank underneath for whoever slides.
func _steel(road: int, a: float, b: float) -> void:
	var out := batch("plain")
	var steel := Color("b4bbbd")
	var wood := Color("8d8a80")
	for side in [-1.0, 1.0]:
		var count := maxi(1, ceili((b - a) / 2.0))
		for i in count:
			var s := lerpf(a, b, float(i) / count)
			var e := lerpf(a, b, float(i + 1) / count)
			if ardennes.lie(road, s, side) != Ardennes.VALE or ardennes.lie(road, e, side) != Ardennes.VALE or ardennes.in_wedge(road, s, side): continue
			var u := route.at(road, s, side * (route.half_width(road, s) + 0.95))
			var w := route.at(road, e, side * (route.half_width(road, e) + 0.95))
			var x: Vector3 = route.right(road, s) * side
			var z: Vector3 = route.right(road, e) * side
			var row := [[0.44, 0.0], [0.52, -0.08], [0.60, 0.0], [0.68, -0.08], [0.76, 0.0]] # Two waves of a pressed sheet.
			for k in 4:
				var p: Array = row[k]
				var q: Array = row[k + 1]
				var tone := steel.darkened(0.10 if k % 2 else 0.0)
				out.quad(u + x * p[1] + Vector3.UP * p[0], w + z * p[1] + Vector3.UP * p[0], w + z * q[1] + Vector3.UP * q[0], u + x * q[1] + Vector3.UP * q[0], -x + Vector3.UP * (0.6 if k % 2 else -0.3), tone)
			out.quad(u + Vector3.UP * 0.44, w + Vector3.UP * 0.44, w + Vector3.UP * 0.76, u + Vector3.UP * 0.76, x, steel.darkened(0.25))
			out.quad(u + Vector3.UP * 0.06, w + Vector3.UP * 0.06, w + Vector3.UP * 0.34, u + Vector3.UP * 0.34, -x, wood.darkened(0.06 * (i % 2)))
			if i % 2 == 0: out.bar(u + x * 0.10 - Vector3.UP * 0.4, u + x * 0.10 + Vector3.UP * 0.74, 0.11, Color("8b9294"))

func _rosier(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.6)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.6, 2, 0.5)
	if int(a / CHUNK) % 2: _flag_beside(road, lerpf(a, b, 0.5))

func _stockeu(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.7)
	var up: float = (a - hills.span(road, "stockeu").from) / 560.0
	for side in [-1.0, 1.0]:
		people(road, a, b, side, 0.5, 1, 1.0)
		people(road, a, b, side, 1.8, 2, 0.8)
	for i in 3: _flag_beside(road, rng.randf_range(a, b))
	if up < 0.28: _village(road, a, b, 9.6)

func _faucons(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.7)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.5, 2, 0.75)
	for i in 2: _flag_beside(road, rng.randf_range(a, b))
	_guard(road, a, b)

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
		var p := route.at(road, rng.randf_range(a, b), (-1.0 if rng.randf() < 0.5 else 1.0) * rng.randf_range(7.0, 44.0))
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
	if int(a / CHUNK) % 2 == 0: _hoarding(road, lerpf(a, b, 0.4), 1.0 if int(a / CHUNK) % 4 == 0 else -1.0, int(a / CHUNK))

## Long boards on scaffolding beside the old circuit, two sponsors each.
func _hoarding(road: int, s: float, side: float, index: int) -> void:
	var half := route.half_width(road, s)
	var pose := frame(road, s, side * (half + 7.6), -Path.ROAD_Y).rotated_local(Vector3.UP, PI - side * 0.5)
	var pair: Array = [["velodrome_red", "frites"], ["euromax", "coffee"], ["wielerpraat", "sjampanje_light"], ["peloton", "stef_light"]][index / 2 % 4]
	for k in 2: sponsor(pose * Vector3(-2.62 + k * 5.24, 1.4, 0.02), pose.basis.z, 5.16, pair[k])
	for x in [-4.2, 0.0, 4.2]: batch("plain").bar(pose * Vector3(x, -1.6, -0.1), pose * Vector3(x, 3.1, -0.1), 0.12, Color("5b5148"))

# --- trees ---------------------------------------------------------------------------------------

func tree_mesh(kind: String, variant: int) -> ArrayMesh:
	if kind not in ["spruce", "heather", "fern"]: return super.tree_mesh(kind, variant)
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
	if kind == "fern":
		var plant := Batch.new()
		for k in 8:
			var turn := TAU * k / 8.0 + r.randf() * 0.5
			var out := Vector3(cos(turn), 0, sin(turn))
			var wide := Vector3(-out.z, 0, out.x) * 0.15
			var knee := out * 0.36 + Vector3.UP * r.randf_range(0.42, 0.62)
			var tip := out * r.randf_range(0.75, 0.95) + Vector3.UP * r.randf_range(0.16, 0.36)
			var tone := Color("4f6f2f").lerp(Color("6b7f35"), r.randf())
			for facing in [1.0, -1.0]:
				plant.quad(-wide * 0.3, wide * 0.3, knee + wide, knee - wide, (Vector3.UP - out * 0.6) * facing, tone.darkened(0.15))
				plant.triangle(knee - wide, knee + wide, tip, (Vector3.UP + out * 0.4) * facing, tone)
		for n in plant.normals.size(): plant.normals[n] = (plant.vertices[n] * Vector3(0.5, 0, 0.5) + Vector3.UP).normalized()
		tree_meshes[key] = plant.mesh(null, paint("plain"))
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
	label.transform = Transform3D(Basis(right, ahead * 1.5, right.cross(ahead)), route.at(road, s, lateral) + Vector3.UP * 0.022)
	label.visibility_range_end = 90.0
	label.set_meta("room", 2.0 * (route.half_width(road, s) - absf(lateral) - PAINT_EDGE_M))
	_fit(label)
	add_child(label)
	return label

## Whatever is painted stays on the road: as narrow as the name is long.
static func _fit(label: Label3D) -> void:
	var wide := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x * label.pixel_size
	label.basis.x = label.basis.x.normalized() * minf(0.62, float(label.get_meta("room")) / maxf(wide, 0.01))

func trees(kind: String, places: Array[Vector3], view := VIEW_M, shadows := false) -> void:
	super(kind, places, view, shadows)
	curtain.grow(kind, places)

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
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(-2.35, 4.7, 0)), Vector2(4.3, 1.3), Color("123a7c"), [["↖  GAND", 0.82, 130, SAIRA], ["ROCHE-AUX-FAUCONS", 0.30, 62, SAIRA]])
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(2.35, 4.7, 0)), Vector2(4.3, 1.3), WINE, [["VÉLODROME  ↗", 0.82, 118, SAIRA], ["BOUCLE DE LIÈGE  ·  4 km", 0.30, 62, SAIRA]])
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

# --- Villers Pratte --------------------------------------------------------------------------------------------

## The walls that go with the fronts in ard_fronts.png, see make_art.py.
const STONES: Array[Color] = [Color("8e887c"), Color("cec4ac"), Color("a49680"), Color("ded4bc"), Color("827e78"), Color("d6c096"), Color("b2765c"), Color("e8e2d0"), Color("989286"), Color("e2d6b8"), Color("888072"), Color("eee6d2"), Color("aa8068"), Color("ccba98"), Color("787674"), Color("d8cab0"), Color("928a7c"), Color("e6dec8"), Color("a8987e"), Color("d0be9e"), Color("7e7c78"), Color("f0eada"), Color("ac7058"), Color("dcceac")]

## Fronts of stone and timber, 6.4 m wide, under roofs of slate. Three out of eight are shops.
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
		var who := neighbour(road, middle, side, 0.375, 16, 8)
		var k := who if who >= 0 else 15 - who # After the sixteen shops come eight houses.
		var tall := rng.randf_range(7.7, 9.0)
		var up := Vector3.UP
		var tint := Color.WHITE.darkened(rng.randf() * 0.10)
		var wall := STONES[k]
		fronts.quad(o - x, o + x, o + x + up * tall, o - x + up * tall, z, tint, Rect2((k % 4) * 0.25 + 0.001, (k / 4) / 6.0 + 0.0004, 0.248, 1.0 / 6.0 - 0.0008))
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
	var banner := Label3D.new()
	_figure("Wout fan", load("res://assets/people/supporter_wout.glb"), _facing_road(0, span.y - 9.0, 4.75, 0.4), 90.0).add_child(banner)
	banner.text = "WOUT WOUT WOUT!"
	banner.font = load(SAIRA)
	banner.font_size = 72
	banner.pixel_size = 0.0047
	banner.outline_size = 0
	banner.modulate = Color("172d40")
	banner.double_sided = false
	banner.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	banner.position = Vector3(0, 2.52, 0.215)
	banner.visibility_range_end = 90.0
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
		if mouth - b < 150.0: terrace_row(road, a, minf(b, mouth - 16.0), side, 7.4, 2) # Ghent: no French shops there.

func _side_street() -> void:
	var length := route.roads[Ardennes.SIDE_STREET].length
	ribbon(Ardennes.SIDE_STREET, 5.0, length, -0.012)
	_verges(Ardennes.SIDE_STREET, 13.0, length, 0.0, true)
	var s: float = route.roads[Ardennes.BACK].sections[-1].from - 24.0
	_board(Ardennes.BACK, s, 5.7, Vector2(1.9, 0.9), Color("f2c52e"), [["→  VOITURES", 0.50, 58, SAIRA, INK], ["MOTOS  ·  TV", 0.20, 46, SAIRA, INK]], 1.7)
	commit("Side street", 300.0)
	# One tunnel, two lanes. In the dark they part.
	_gantry(Ardennes.BACK, route.roads[Ardennes.BACK].sections[-1].from - Ardennes.CHOOSE_M, [Color("243b55"), "↑  GAND-PISTE", "LE KUIPKE", 100], [Color("123a7c"), "GAND-CENTRE  ↗", "ROUBAIX PAR LES MONTS", 92])

# --- the metro ------------------------------------------------------------------------------------------------

## Every town dreams of a metro. This one got a line, with one other stop. Nobody asked where.
## One door for whoever leaves and whoever comes back.
func _metro_station() -> void:
	var road := Ardennes.METRO
	var length := route.roads[road].length
	ribbon(road, 0.5, Ardennes.METRO_M, -0.012)
	_wedge(7, true)
	_verges(road, 0.0, Ardennes.METRO_M - 0.6, 0.0, true)
	for side in [-1.0, 1.0]:
		_kerb(road, 4.0 if side < 0.0 else Ardennes.METRO_M - 14.0, Ardennes.METRO_M - 0.6, side, 2.2) # On the right the way back bends off.
		people(road, 4.0, Ardennes.METRO_M - 3.0, side, 0.55, 1, 0.75, false, 0.1)
	commit("Metro road", 420.0)
	tube(road, Ardennes.METRO_M, length + 44.0, 3.9, 4.1, true, length + BLACK_AFTER) # Dark from this side only: see _black_hole.
	ribbon(road, Ardennes.METRO_M, length + BLACK_AFTER)
	commit("Metro tunnel", 260.0)
	_metro_house(frame(road, Ardennes.METRO_M, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI), 98.0, "LIGNE 1  :  BERLIN  ·  DIRECT")
	commit("Metro station", 700.0)
	_gantry(Ardennes.BACK, ardennes.metro_s - 36.0, [Color("123a7c"), "↖  STOCKEU", "GAND  ·  LIÈGE  ·  AMBLÈVE"], [Color("1f4f9e"), "BERLIN  ↗", "MÉTRO  ·  742 km  ·  4 min"])
	_board(road, 36.0, 6.4, Vector2(2.6, 1.5), Color("f2efe6"), [["PROCHAIN MÉTRO", 1.10, 62, SAIRA, INK], ["22 MARS 1987", 0.68, 84, SAIRA, WINE], ["vélos : maintenant", 0.28, 50, SAIRA, INK]], 1.7) # On the left runs the road to Liège.

## Out of the metro and over the forecourt to the hall; the vehicles go straight on, past it.
func _metro_exit() -> void:
	var road := Ardennes.FROM_METRO
	var length := route.roads[road].length
	ribbon(road, 60.0, length - 0.5, -0.024) # Under the two roads that it touches.
	_wedge(8, true)
	_verges(road, 60.0, length, 0.0, true)
	for side in [-1.0, 1.0]: people(road, 58.0, length - 6.0, side, 0.55, 2, 0.8, false)
	var yard := Ardennes.YARD
	var s := 6.0
	while s < route.roads[yard].length - 4.0: # Not where it runs over another road.
		var mine := Vector2(s + 2.0, INF)
		for other in [road, Ardennes.OUT, Ardennes.DRIVE]: mine.y = minf(mine.y, ardennes._distance(yard, mine.x, other) - route.half_width(other, ardennes.beside(yard, mine.x, other)))
		if mine.y > -0.6: ribbon(yard, s, s + 4.0, 0.004)
		s += 4.0
	commit("Metro back road", 420.0)
	_board(road, 78.0, -6.4, Vector2(2.6, 1.2), Color("0062c5"), [["VÉLODROME  ↑", 0.76, 84, SAIRA], ["Berlin, c'était bien ?", 0.28, 48, SAIRA]], 1.7) # Left: on the right everybody leaves for Liège.

## Sandstone, slate and one blue lamp. `pose`: middle of the door, +z towards the street.
func _metro_house(pose: Transform3D, deep: float, line: String) -> void:
	const HALF := 3.9
	const TOP := 4.1
	const WIDE := 8.2
	const TALL := 8.4
	var out := batch("plain")
	var z := pose.basis.z
	var stone := Color("c9b48a")
	var blue := Color("1f4f9e")
	for item in [[-WIDE, -HALF, -1.0, TOP], [HALF, WIDE, -1.0, TOP], [-WIDE, WIDE, TOP, TALL]]:
		out.quad(pose * Vector3(item[0], item[2], 0), pose * Vector3(item[1], item[2], 0), pose * Vector3(item[1], item[3], 0), pose * Vector3(item[0], item[3], 0), z, stone)
	for side in [-1.0, 1.0]:
		out.quad(pose * Vector3(side * WIDE, -1.0, 0), pose * Vector3(side * WIDE, -1.0, -deep), pose * Vector3(side * WIDE, TALL, -deep), pose * Vector3(side * WIDE, TALL, 0), pose.basis.x * side, stone.darkened(0.12))
		out.quad(pose * Vector3(side * (WIDE + 0.4), TALL - 0.1, 0.4), pose * Vector3(side * (WIDE + 0.4), TALL - 0.1, -deep), pose * Vector3(0, TALL + 4.4, -deep), pose * Vector3(0, TALL + 4.4, 0.4), pose.basis.x * side + Vector3.UP, SLATE_BLUE)
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(side * (HALF + 0.35), 0, 0.12)), Vector3(0.7, TOP + 0.4, 0.5), Color("efe6cd"))
		for k in int(deep / 9.0): out.quad(pose * Vector3(side * (WIDE + 0.03), 3.0, -4.0 - k * 9.0), pose * Vector3(side * (WIDE + 0.03), 3.0, -7.0 - k * 9.0), pose * Vector3(side * (WIDE + 0.03), 6.4, -7.0 - k * 9.0), pose * Vector3(side * (WIDE + 0.03), 6.4, -4.0 - k * 9.0), pose.basis.x * side, Color("3a4a56"))
	out.triangle(pose * Vector3(-WIDE, TALL, 0), pose * Vector3(WIDE, TALL, 0), pose * Vector3(0, TALL + 4.2, 0), z, stone.lightened(0.06))
	out.triangle(pose * Vector3(-WIDE, TALL, -deep), pose * Vector3(WIDE, TALL, -deep), pose * Vector3(0, TALL + 4.2, -deep), -z, stone.darkened(0.1))
	out.quad(pose * Vector3(-WIDE, -1.0, -deep), pose * Vector3(WIDE, -1.0, -deep), pose * Vector3(WIDE, TALL, -deep), pose * Vector3(-WIDE, TALL, -deep), -z, stone.darkened(0.14))
	out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, TOP, 0.12)), Vector3(HALF * 2.0 + 1.4, 0.5, 0.5), Color("efe6cd"))
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 4.85, 0.1)), Vector2(12.6, 2.4), blue, [["MÉTRO", 1.42, 290, SAIRA], [line, 0.40, 100, SAIRA, YELLOW]])
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 8.6, 0.1)), Vector2(2.0, 2.0), blue, [["U", 1.0, 340, SAIRA]])
	for x in [-6.1, 6.1]: # A lamp beside the door.
		out.bar(pose * Vector3(x, 0, 1.6), pose * Vector3(x, 3.0, 1.6), 0.10, Color("2b3a34"))
		batch("lamps").block(pose * Transform3D(Basis.IDENTITY, Vector3(x, 3.0, 1.6)), Vector3(0.42, 0.42, 0.42), Color("fff0c4"))

# --- the railway of long ago --------------------------------------------------------------------------------

## Straight on is the Stockeu; left you ride around it.
func _valley_signpost() -> void:
	var pose := frame(Ardennes.BACK, ardennes.valley_s - 36.0, 0.0, -Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	var out := batch("plain")
	for x in [-5.0, 5.0]: out.bar(pose * Vector3(x, -0.6, -0.05), pose * Vector3(x, 6.3, -0.05), 0.20, Color("6b7376"))
	out.bar(pose * Vector3(-5.0, 6.1, -0.05), pose * Vector3(5.0, 6.1, -0.05), 0.18, Color("6b7376"))
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(-2.5, 4.7, 0)), Vector2(4.5, 1.3), Color("1d6b43"), [["↖  GAND", 0.82, 130, SAIRA], ["PAR LA VALLÉE  ·  PLAT", 0.30, 62, SAIRA]])
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(2.5, 4.7, 0)), Vector2(4.5, 1.3), WINE, [["STOCKEU  ↗", 0.82, 118, SAIRA], ["BOUCLE DE LIÈGE  ·  GAND", 0.30, 62, SAIRA]])
	commit("Valley signpost", 360.0)

## A path for bicycles where the trains used to run: flat, between hedges and telegraph poles.
func _ravel(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	_verges(road, a, b, 0.25)
	for side in [-1.0, 1.0]: people(road, a, b, side, 0.9, 1, 0.14)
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
	_board(Ardennes.VALLEY, 92.0, 5.2, Vector2(2.7, 1.3), Color("1d6b43"), [["ANCIENNE VOIE FERRÉE", 0.88, 60, SAIRA], ["GAND  ·  0 col", 0.40, 78, SAIRA]])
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
	_emit(guests, true) # Behind the counter, dry.
	guests = {}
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
		tube(road, sections[-1].from, sections[-1].to + 23.0, 3.9, 4.1, true, sections[-1].to + BLACK_AFTER) # No further than the hall.
		ribbon(road, sections[-1].to, sections[-1].to + BLACK_AFTER)
	else:
		tube(road, -23.0, sections[0].to, 3.9, 4.1, true, -BLACK_BEFORE)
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
			_board(1, 200.0, 6.6, Vector2(2.6, 1.2), blue, [["STOCKEU  ↑", 0.76, 96, SAIRA], ["GAND  ·  LIÈGE", 0.30, 66, SAIRA]])
		2:
			var border: Dictionary = hills.span(1, "border")
			_board(1, border.from + 40.0, 5.6, Vector2(2.4, 1.1), blue, [["GAND", 0.72, 110, SAIRA], ["par le tunnel", 0.28, 66, SAIRA]])
		3:
			_board(0, hills.span(0, "plaza").from + 10.0, -5.8, Vector2(2.6, 1.1), Color("0062c5"), [["VÉLODROME", 0.70, 92, SAIRA], ["250 m  ·  bois", 0.28, 62, SAIRA]])

## The next round of the flat road: who has gone home comes out again.
func new_lap(metres: float) -> void:
	life.new_lap(metres)
	works.reset()
	for item in sights: item.seen = false

## Where many people stand together, whatever the road is called there.
func cheers(here: Dictionary) -> float:
	return 0.5 * clampf(1.3 - absf(here.s - jump.s0) / 60.0, 0.0, 1.0) if here.road == Ardennes.FLAT else 0.0

func animate(dt: float, ride: Node) -> void:
	if life == null: return
	if hut_name != null and hut_name.text.is_empty():
		var known := String(ride.game.player_display_name).strip_edges().to_upper()
		hut_name.text = "ALLEZ " + (known if known not in ["", "JIJ", "YOU"] and known.length() < 12 else "TOI")
		_fit(hut_name)
	life.animate(dt, ride)
	nature.animate(dt, ride)
	var here := route.locate(ride.progress, ride.way)
	works.animate(dt, ride, here)
	safari.animate(dt, ride, here)
	jump.animate(dt, ride, here)
	curtain.animate(here, ride.game.camera)
	if attic.ready_: attic.animate(dt, ride)
