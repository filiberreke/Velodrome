extends "res://venues/roubaix/tour/tour_kit.gd"
## The streets themselves. Work is split into small tasks, so the neighbourhood can
## grow while the rider is still on the track instead of stalling the start.
const CHUNK := 48.0
## Winners on banners, in order of time: ride out in 1896, come back in 2026.
const WINNER_COUNT := 30
const STARS := {30: ""}
const GREAT := [4, 7, 8, 9, 10, 16, 18, 19] ## Three wins or more: across the street.

var tasks: Array[Callable] = []
var done := 0
var own_banner: Node3D
var figures := {}
var helpers: Array[Dictionary] = [] ## People handing out bidons: {road, s, side, node, bottle}

func plan() -> void:
	tasks = [_ground, _forecourt, _gate_public]
	for road in [Route.CITY, Route.HELL, Route.CARS]:
		for section in route.roads[road].sections:
			var s: float = section.from
			while s < section.to - 0.01:
				var e := minf(s + CHUNK, section.to)
				if section.to - e < 14.0: e = section.to
				tasks.append(_stretch.bind(road, s, e, section.key))
				s = e
	var z := -704.0
	while z < 132.0:
		tasks.append(_avenue.bind(z, minf(z + 38.0, 132.0)))
		z += 38.0
	tasks.append_array([_crossings, _team_buses, _landmarks, _gardens, _countryside_near, _countryside_far, _forest.bind(0.0, 0.34), _forest.bind(0.34, 0.67), _forest.bind(0.67, 1.0), _mine, _arches])
	for i in WINNER_COUNT: tasks.append(_winner.bind(i))
	tasks.append_array([_signs, _flares, _figures, _own_banner])

## Works for at most `budget_ms`; true once everything stands.
func work(budget_ms: float) -> bool:
	var until := Time.get_ticks_usec() + int(budget_ms * 1000.0)
	while done < tasks.size() and Time.get_ticks_usec() < until:
		tasks[done].call()
		done += 1
	return done >= tasks.size()

func p2(p: Vector3) -> Vector2: return Vector2(p.x, p.z)

# --- ground -----------------------------------------------------------------

func _ground() -> void:
	var node := MeshInstance3D.new()
	node.name = "TourGround"
	var plane := PlaneMesh.new()
	plane.size = Vector2(1900, 1900)
	node.mesh = plane
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://venues/roubaix/roubaix_surface.gdshader")
	grass.set_shader_parameter("tint", Color("16280a"))
	grass.set_shader_parameter("surface_kind", 1)
	node.material_override = grass
	node.position = Vector3(420, -0.11, -420)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

## Asphalt slope from the rim of the track down to the street, between the stands.
## One surface for the way out and the way in, which cross here.
func _forecourt() -> void:
	var out := batch("plain")
	var tar := batch("road")
	var tint := Color(0, 1, 0, 0)
	for ix in range(-9, 16):
		for iz in 24:
			var x0 := ix * 2.0
			var x1 := x0 + 2.0
			if iz < 5:
				x0 = maxf(x0, -5.3)
				x1 = minf(x1, 5.3)
				if x1 <= x0: continue
			var z0 := float(iz)
			var y0 := route.ground_y(Vector2(0, z0 + 0.001)) - 0.02
			var y1 := route.ground_y(Vector2(0, z0 + 1.0)) - 0.02
			var corners := []
			for c in [Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0 + 1.0), Vector3(x0, y1, z0 + 1.0)]: corners.append([c, Vector2(c.z, c.x), tint])
			_patch(tar, corners[0], corners[1], corners[2], corners[3])
			for edge in [[-18.0, x0, Vector3.LEFT], [32.0, x1, Vector3.RIGHT]]:
				if is_equal_approx(edge[1], edge[0]):
					out.quad(Vector3(edge[1], y0, z0), Vector3(edge[1], y1, z0 + 1.0), Vector3(edge[1], -0.1, z0 + 1.0), Vector3(edge[1], -0.1, z0), edge[2], Color("8d897f"))
	# Low walls where the slope meets the back of the stands.
	for x in [[-18.0, -5.3], [5.3, 32.0]]:
		var y := route.ground_y(Vector2(0, 5.0))
		out.quad(Vector3(x[0], y, 5.0), Vector3(x[1], y, 5.0), Vector3(x[1], -0.1, 5.0), Vector3(x[0], -0.1, 5.0), Vector3.FORWARD, Color("8d897f"))
	# The gate stands wide open today: both leaves turned back against the stands.
	var steel := Color("345b76")
	for side in [-1.0, 1.0]:
		var hinge := Vector3(side * 4.45, rim_top() , 0.1)
		var leaf := Vector3(side * 0.12, 0, 1).normalized() * 4.2
		for y in [0.17, 1.08]: out.bar(hinge + Vector3.UP * y, hinge + leaf + Vector3.UP * y, 0.05, steel)
		for i in 15:
			var foot: Vector3 = hinge + leaf * i / 14.0
			out.bar(foot + Vector3.UP * 0.17, foot + Vector3.UP * 1.08, 0.035, steel)
		out.block(Transform3D(Basis.IDENTITY, Vector3(side * 4.5, rim_top() - 0.05, 0.05)), Vector3(0.16, 1.3, 0.16), steel)
	commit("Forecourt")

func rim_top() -> float: return route.rim_y

func _gate_public() -> void:
	var group := {}
	# On the slope, wherever nobody rides.
	for i in roundi(240 * density):
		var p := Vector2(rng.randf_range(-17.0, 31.0), rng.randf_range(5.8, 18.6))
		if not is_free(p, 3.4): continue
		var face := Vector3(4.0 - p.x, 0, 8.0 - p.y).normalized()
		_person(group, Vector3(p.x, route.ground_y(p), p.y), face.rotated(Vector3.UP, rng.randf_range(-0.6, 0.6)))
	_emit(group)
	barriers(Route.CITY, 19.0, 62.0, -1.0, 0.45)
	barriers(Route.CITY, 19.0, 62.0, 1.0, 0.45)
	var last := route.roads[Route.CITY].length
	barriers(Route.CITY, last - 74.0, last - 30.0, -1.0, 0.45)
	barriers(Route.CITY, last - 74.0, last - 30.0, 1.0, 0.45)
	commit("Gate")

# --- streets ----------------------------------------------------------------

func _stretch(road: int, a: float, b: float, key: String) -> void:
	match key:
		"gate":
			if a > 100.0: ribbon(road, a, route.roads[road].length - 55.0, 0.012)
		"forecourt": ribbon(road, 45.0, b)
		"verdun": _verdun(road, a, b)
		"schuman": _schuman(road, a, b)
		"lannoy": _lannoy(road, a, b)
		"crupelandt": _strip_public(a, b)
		"maufait": ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0)
		"salengro": _salengro_side(road, a, b)
		"entry": _entry(road, a, b)
		"fields": _lane(road, a, b)
		"arbre": _arbre(road, a, b)
		"arenberg": ribbon(road, a, b)
	commit("%s %d" % [key, int(a)])

func _verdun(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	var x := route.at(road, (a + b) * 0.5).x
	var at_crossing := x > 142.0 and x < 190.0
	if not at_crossing:
		pavement(road, a, b, -1.0, 2.1, 3.0)
		pavement(road, a, b, 1.0, 2.1, 3.0)
	if x < 150.0:
		barriers(road, a, b, 1.0)
		barriers(road, a, b, -1.0)
		people(road, a, b, 1.0, 0.95, 3, 0.95, true)
		people(road, a, b, -1.0, 0.95, 2, 0.85, true)
		var green: Array[Vector3] = []
		for i in 4: green.append(Vector3(0, 0, 0) + route.at(road, lerpf(a, b, (i + 0.5) / 4.0), 9.5 + (i % 2) * 5.0))
		trees("plane", green)
	else:
		people(road, a, b, 1.0, 0.7, 1, 0.42)
		people(road, a, b, -1.0, 0.7, 1, 0.42)
		terrace_row(road, a, b, -1.0, 8.6, 2, 0.0, 0.0)
		terrace_row(road, a, b, 1.0, 11.5, 2, 0.0, 4.0)
		for side in [1.0]:
			verge(road, a, b, side * 6.6, side * 11.4, 0.05, Color("55693a"), 5.0)
			hedge(road, a + 1.0, b - 1.0, 7.0, 0.55, 0.9)
	for i in 2: lamp(frame(road, lerpf(a, b, 0.25 + i * 0.5), -6.1).rotated_local(Vector3.UP, PI * 0.5))

func _schuman(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	# The right side is open where the fork leaves for the countryside.
	var fork := b > route.fork_s - 6.0 and a < route.fork_s + 62.0
	pavement(road, a, b, -1.0, 1.9, 3.6)
	pavement(road, a, b, 1.0, 1.9, 3.6)
	terrace_row(road, a, b, -1.0, 5.7, 2, 0.07)
	terrace_row(road, a, b, 1.0, 5.7, 2, 0.05)
	people(road, a, b, -1.0, 0.45, 1, 0.75 if fork else 0.36)
	people(road, a, b, 1.0, 0.45, 1, 0.75 if fork else 0.36)
	if rng.randf() < 0.55:
		var s := lerpf(a, b, rng.randf_range(0.3, 0.7))
		people(road, s - 5.0, s + 5.0, -1.0 if rng.randf() < 0.5 else 1.0, 0.4, 2, 1.3)
	lamp(frame(road, (a + b) * 0.5, 5.3).rotated_local(Vector3.UP, -PI * 0.5))
	# Bunting from house to house.
	if not fork:
		var s := lerpf(a, b, 0.22)
		var pose := frame(road, s, 0.0)
		var out := batch("plain")
		var colours := [Color("d8dc28"), Color("202225"), Color("d62031"), Color("f6f4ea"), Color("1c4fa0")]
		for i in 22:
			var u0 := (i / 22.0 - 0.5) * 11.0
			var u1 := ((i + 1) / 22.0 - 0.5) * 11.0
			var h0 := 5.6 + u0 * u0 * 0.022
			var h1 := 5.6 + u1 * u1 * 0.022
			var p := pose.origin + pose.basis.x * u0 + Vector3.UP * h0
			var q := pose.origin + pose.basis.x * u1 + Vector3.UP * h1
			for facing in [pose.basis.z, -pose.basis.z]:
				out.triangle(p, q, (p + q) * 0.5 - Vector3.UP * 0.42, facing, colours[i % 5])

func _lannoy(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	var open := b > route.strip.x - 62.0 # crossing with Avenue Salengro
	if open:
		people(road, a, b, 1.0, 1.0, 2, 0.9)
		return
	pavement(road, a, b, -1.0, 2.2, 3.4)
	pavement(road, a, b, 1.0, 2.2, 3.4)
	terrace_row(road, a, b, -1.0, 7.0, 3, 0.24)
	terrace_row(road, a, b, 1.0, 7.0, 3, 0.24)
	people(road, a, b, -1.0, 0.45, 1, 0.55)
	people(road, a, b, 1.0, 0.45, 1, 0.55)
	lamp(frame(road, (a + b) * 0.5, -6.3).rotated_local(Vector3.UP, PI * 0.5))

## Spectators behind the hedges, and more of them on the closed carriageways.
func _strip_public(a: float, b: float) -> void:
	ribbon(Route.CITY, a, b)
	for side in [-1.0, 1.0]:
		people(Route.CITY, a, b, side, 2.75, 2, 1.0)
		people(Route.CITY, a, b, side, 5.0, 2, 0.62)

func _salengro_side(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0, true)
	if road == Route.CARS or a < route.strip.y + 46.0: return
	barriers(road, a, b, 1.0, 0.45)
	barriers(road, a, b, -1.0, 0.45)
	people(road, a, b, 1.0, 0.95, 2, 0.9, true)
	people(road, a, b, -1.0, 0.95, 2, 0.8, true)

func _entry(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.012)
	verge(road, a, b, 3.2, 6.2, 0.03, Color("858177"), 3.0)
	verge(road, a, b, -3.2, -6.2, 0.03, Color("858177"), 3.0)
	barriers(road, a, b, 1.0, 0.4, 0.95)
	barriers(road, a, b, -1.0, 0.4, 0.95)
	people(road, a, b, 1.0, 0.9, 3, 1.05, true)
	people(road, a, b, -1.0, 0.9, 3, 1.05, true)

# --- Avenue Roger Salengro and Espace Charles Crupelandt ----------------------

## Point on the avenue; `o` metres to the right of its middle.
func _on_avenue(z: float, o: float, y := 0.0) -> Vector3:
	var p := Route.salengro(z) + Vector2(-Route.SALENGRO.y, Route.SALENGRO.x) * o
	return Vector3(p.x, y, p.y)

func _avenue_slab(z0: float, z1: float, o0: float, o1: float, y: float, color: Color, kerb := false) -> void:
	var out := batch("plain")
	out.quad(_on_avenue(z0, o0, y), _on_avenue(z1, o0, y), _on_avenue(z1, o1, y), _on_avenue(z0, o1, y), Vector3.UP, color)
	if kerb:
		var outward := _on_avenue(z0, o0) - _on_avenue(z0, o1)
		out.quad(_on_avenue(z0, o0, y), _on_avenue(z1, o0, y), _on_avenue(z1, o0, -0.05), _on_avenue(z0, o0, -0.05), outward, color.darkened(0.1))

func _avenue_asphalt(z0: float, z1: float, middle: float, half: float, line := false) -> void:
	var tint := Color(0, half / 12.0, 0.15, 1.0 if line else 0.0)
	var corners := []
	for c in [[z0, -half], [z1, -half], [z1, half], [z0, half]]:
		corners.append([_on_avenue(c[0], middle + c[1], -0.018), Vector2(c[0], c[1]), tint])
	_patch(batch("road"), corners[0], corners[1], corners[2], corners[3])

func _avenue(z0: float, z1: float) -> void:
	var middle := (z0 + z1) * 0.5
	for side in [-1.0, 1.0]: _avenue_asphalt(z0, z1, side * Route.CARRIAGEWAY, 3.35, true)
	var strip_from := route.at(Route.CITY, route.strip.x).z
	var strip_to := route.at(Route.CITY, route.strip.y).z
	var maufait := route.at(Route.CITY, route.maufait_s).z
	var step := 0
	var z := z0
	var planes: Array[Vector3] = []
	while z < z1 - 0.01:
		var e := minf(z + 2.375, z1)
		var m := (z + e) * 0.5
		var on_strip := m > strip_from and m < strip_to
		var side_street := m > maufait - 1.5 and m < maufait + 10.5
		if side_street or (m > strip_to and m < strip_to + 74.0) or m < strip_from:
			_avenue_asphalt(z, e, 0.0, 7.7)
		elif m > -14.0 and m < 84.0: pass # crossing with Avenue de Verdun
		elif on_strip:
			for side in [-1.0, 1.0]:
				_avenue_slab(z, e, side * 3.38, side * 3.62, 0.085, Color("c3bfb3").lerp(Color("a9a599"), rng.randf()), true)
				_avenue_slab(z, e, side * 3.62, side * 5.6, 0.07, Color("64803a").lerp(Color("566f33"), rng.randf()))
				_avenue_slab(z, e, side * 7.72, side * 5.6, 0.07, Color("8a8064").lerp(Color("7a7058"), rng.randf()), true)
		else:
			_avenue_slab(z, e, 7.72, 0.0, 0.09, Color("5b7436").lerp(Color("4f6630"), rng.randf()), true)
			_avenue_slab(z, e, -7.72, 0.0, 0.09, Color("5b7436").lerp(Color("4f6630"), rng.randf()), true)
		if not side_street and not (m > -14.0 and m < 84.0) and m > -690.0:
			for side in [-1.0, 1.0]:
				_avenue_slab(z, e, side * 14.3, side * 14.5, 0.115, Color("a19d92"), true)
				_avenue_slab(z, e, side * 14.5, side * 17.2, 0.11, Color("77736b").lerp(Color("6e6a62"), rng.randf()))
		z = e
		step += 1
	# Hedges and plane trees of the strip; behind it trees only.
	var tree_z := ceilf(z0 / 10.0) * 10.0
	while tree_z < z1:
		for side in [-1.0, 1.0]:
			var at_z := tree_z + (5.0 if side > 0.0 else 0.0)
			if at_z > strip_from - 4.0 and at_z < strip_to and absf(at_z - maufait - 4.5) > 9.0: planes.append(_on_avenue(at_z, side * 5.25))
			elif (at_z > strip_to + 84.0 and at_z < -22.0) or at_z > 92.0: planes.append(_on_avenue(at_z, side * 4.0))
		tree_z += 10.0
	trees("plane", planes, VIEW_M, true)
	var bushes := batch("hedge")
	var turn := Basis(Vector3(Route.SALENGRO.x, 0, Route.SALENGRO.y), Vector3.UP, Vector3(-Route.SALENGRO.y, 0, Route.SALENGRO.x))
	z = z0
	while z < z1 - 0.01:
		var e := minf(z + 1.4, z1)
		var m := (z + e) * 0.5
		if m > strip_from + 3.0 and m < strip_to - 3.0 and (m < maufait - 2.0 or m > maufait + 11.0):
			for side in [-1.0, 1.0]:
				bushes.block(Transform3D(turn, _on_avenue(m, side * 5.15)), Vector3((e - z) * 1.03 / Route.SALENGRO.y, 0.80 + rng.randf_range(-0.03, 0.03), 0.85), Color.WHITE.darkened(rng.randf_range(0.0, 0.2)), Rect2(0.10, 0.60, 0.30, 0.26))
		z = e
	for side in [-1.0, 1.0]:
		if middle < -20.0: lamp(Transform3D(Basis(Vector3.UP.cross(Vector3(-Route.SALENGRO.y, 0, Route.SALENGRO.x) * -side), Vector3.UP, Vector3(-Route.SALENGRO.y, 0, Route.SALENGRO.x) * -side), _on_avenue(middle, side * 14.9)))
	_avenue_houses(z0, z1, -1.0, maufait)
	if middle < -560.0: _avenue_houses(z0, z1, 1.0, maufait)
	elif middle < -385.0: _park(z0, z1)
	elif middle < -165.0: _flats(z0, z1)
	commit("Avenue %d" % int(z0))

func _avenue_houses(z0: float, z1: float, side: float, maufait: float) -> void:
	if z0 > 80.0 and side > 0.0: return
	var z := z0
	var facing := Vector3(-Route.SALENGRO.y, 0, Route.SALENGRO.x) * -side
	while z < z1 - 3.0:
		var width := minf(rng.randf_range(5.6, 7.4), z1 - z)
		var m := z + width * 0.5
		z += width
		if (m > maufait - 4.0 and m < maufait + 13.0) or (m > -18.0 and m < 86.0) or m < -690.0: continue
		var p := _on_avenue(m, side * 17.3)
		var back := _on_avenue(m, side * 27.0)
		if not is_free(p2(back), 9.0) or not is_free(p2(p), 7.5): continue
		var front := rng.randi_range(0, 5)
		if rng.randf() < 0.22: front = [7, 8, 10, 11][rng.randi_range(0, 3)]
		house(Transform3D(Basis(Vector3.UP.cross(facing), Vector3.UP, facing), p), width * 1.02, 2 + int(rng.randf() < 0.45), front, 9.5)

## The green along the strip: railings, poplars and the pump track behind them.
func _park(z0: float, z1: float) -> void:
	var out := batch("plain")
	out.bar(_on_avenue(z0, 18.2, 0.15), _on_avenue(z1, 18.2, 0.15), 0.05, Color("4c5a52"))
	out.bar(_on_avenue(z0, 18.2, 1.35), _on_avenue(z1, 18.2, 1.35), 0.05, Color("4c5a52"))
	var n := int((z1 - z0) / 0.6)
	for i in n:
		var foot := _on_avenue(lerpf(z0, z1, float(i) / n), 18.2)
		for facing in [Vector3.LEFT, Vector3.RIGHT]:
			out.quad(foot + Vector3(0, 0.1, -0.012), foot + Vector3(0, 0.1, 0.012), foot + Vector3(0, 1.45, 0.012), foot + Vector3(0, 1.45, -0.012), facing, Color("4c5a52"))
	var tall: Array[Vector3] = []
	var wide: Array[Vector3] = []
	for i in 7: tall.append(_on_avenue(lerpf(z0, z1, (i + 0.5) / 7.0), 22.0 + rng.randf_range(-0.6, 0.6)))
	for i in 3: wide.append(_on_avenue(lerpf(z0, z1, rng.randf()), rng.randf_range(29.0, 44.0)))
	trees("poplar", tall)
	trees("plane", wide)

func _flats(z0: float, z1: float) -> void:
	var m := (z0 + z1) * 0.5
	var facing := Vector3(Route.SALENGRO.y, 0, -Route.SALENGRO.x)
	var p := _on_avenue(m, 33.0)
	if is_free(p2(p), 20.0):
		big_block(Transform3D(Basis(Vector3.UP.cross(facing), Vector3.UP, facing), p), Vector3((z1 - z0) * 0.80, 13.2, 11.0), 9 if int(m) % 2 else 3, Color(0.93, 0.92, 0.90), 6.6, Rect2(0.05, 0.06, 0.9, 0.42))
	var green: Array[Vector3] = []
	for i in 3: green.append(_on_avenue(lerpf(z0, z1, (i + 0.5) / 3.0), 21.5 + rng.randf_range(-1.0, 1.0)))
	trees("plane", green)

func _crossings() -> void:
	crossing(Vector2(30, -712), 34.0)
	crossing(Route.salengro(36.0), 29.0)
	# Rue de Maufait across the avenue, closed with barriers on both sides.
	var z := route.at(Route.CITY, route.maufait_s + 4.5).z
	for side in [-1.0, 1.0]:
		var corners := []
		for c in [[z - 4.0, 14.0], [z + 4.0, 14.0], [z + 4.0, 46.0], [z - 4.0, 46.0]]:
			corners.append([_on_avenue(c[0], side * c[1], -0.02), Vector2(c[1], c[0] - z), Color(0, 0.34, 0.1, 0)])
		_patch(batch("road"), corners[0], corners[1], corners[2], corners[3])
	commit("Crossings")
	for side in [-1.0, 1.0]:
		var group := {}
		for i in roundi(34 * density):
			var p := _on_avenue(z + rng.randf_range(-3.6, 3.6), side * rng.randf_range(15.0, 21.0))
			_person(group, p, (_on_avenue(z, 0.0) - p).normalized().rotated(Vector3.UP, rng.randf_range(-0.4, 0.4)))
		_emit(group)

# --- landmarks --------------------------------------------------------------

## The closed end of the avenue, where the teams have parked their buses.
func _team_buses() -> void:
	var tar := batch("road")
	var tint := Color(0, 5.0 / 12.0, 0.1, 1)
	for i in 12:
		var x0 := 42.0 - i * 14.0
		var corners := []
		for c in [Vector2(x0, 31), Vector2(x0 - 14.0, 31), Vector2(x0 - 14.0, 41), Vector2(x0, 41)]: corners.append([Vector3(c.x, -0.02, c.y), Vector2(c.x, c.y - 36.0), tint])
		_patch(tar, corners[0], corners[1], corners[2], corners[3])
	var out := batch("plain")
	out.quad(Vector3(44, 0.02, 41), Vector3(-126, 0.02, 41), Vector3(-126, 0.02, 56), Vector3(44, 0.02, 56), Vector3.UP, Color("75716a"))
	var teams := [["d62031", "f4f3ee"], ["0062c5", "ffd064"], ["18191b", "cedc28"], ["f4f3ee", "1c7a58"], ["ffd23c", "18191b"], ["182968", "f4f3ee"], ["6ecbf4", "0a1b49"]]
	for i in teams.size():
		var place := Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.35), Vector3(24.0 - i * 13.0, 0.35, 49.0))
		var body := Color(teams[i][0])
		out.block(place, Vector3(2.5, 1.2, 12.0), body)
		out.block(place.translated_local(Vector3(0, 1.2, 0)), Vector3(2.46, 1.15, 11.9), Color("1d252c"))
		out.block(place.translated_local(Vector3(0, 2.35, 0)), Vector3(2.5, 0.85, 12.0), body)
		out.block(place.translated_local(Vector3(0, 0.55, 0)), Vector3(2.54, 0.34, 11.0), Color(teams[i][1]))
		for x in [-1.12, 1.12]:
			for z in [-4.0, -2.8, 3.9]:
				out.block(place.translated_local(Vector3(x, -0.35, z)), Vector3(0.34, 0.95, 0.95), Color("1b1c1e"))
		# Awning with rollers and bikes underneath.
		var side := place.translated_local(Vector3(-2.7, 2.05, 0.5))
		out.block(side, Vector3(2.9, 0.06, 7.0), Color(teams[i][1]))
		for z in [-3.3, 3.3]: out.bar(side * Vector3(-1.35, 0, z), side * Vector3(-1.35, -2.35, z), 0.05, Color("c5cacc"))
	for x in [-66.0, 40.5]:
		for z in [32.5, 35.0, 37.5, 40.0]:
			out.bar(Vector3(x, 0, z - 1.1), Vector3(x, 1.05, z - 1.1), 0.05, Color("aab2b6"))
			out.bar(Vector3(x, 1.05, z - 1.1), Vector3(x, 1.05, z + 1.1), 0.05, Color("aab2b6"))
	commit("Team buses", 0.0)
	var group := {}
	for i in roundi(120 * density):
		var p := Vector2(rng.randf_range(-66.0, 38.0), rng.randf_range(30.0, 45.0))
		if is_free(p, 4.6): _person(group, Vector3(p.x, 0.02, p.y), Vector3(rng.randfn(), 0, -1.0 - rng.randf()).normalized())
	_emit(group)

func _landmarks() -> void:
	# Lycée opposite the track, a former textile mill with its chimney, and more mill roofs.
	big_block(Transform3D(Basis.IDENTITY, Vector3(98, 0, 66)), Vector3(70, 10.5, 14), 9, Color(0.92, 0.92, 0.90), 7.5, Rect2(0.05, 0.06, 0.9, 0.42))
	big_block(Transform3D(Basis.IDENTITY.rotated(Vector3.UP, 0.05), Vector3(235, 0, -372)), Vector3(62, 15, 34), MILL)
	var plain := batch("plain")
	for i in 6:
		var x := 206.0 + i * 11.6
		var roof := Transform3D(Basis.IDENTITY.rotated(Vector3.UP, 0.05), Vector3(x, 15.3, -372))
		var a := roof * Vector3(0, 0, -16)
		var b := roof * Vector3(0, 0, 16)
		var up := Vector3.UP * 3.4
		var over := roof.basis.x * 9.6
		plain.quad(a, b, b + up, a + up, -roof.basis.x, Color("8fa1a8"))
		plain.quad(a + up, b + up, b + over, a + over, Vector3.UP + roof.basis.x, Color("6d5a52"))
	_chimney(Vector3(184, 0, -345), 38.0)
	_chimney(Vector3(430, 0, -690), 31.0)
	big_block(Transform3D(Basis.IDENTITY, Vector3(425, 0, -660)), Vector3(38, 15, 26), MILL)
	# The church tower everybody steers by.
	var church := batch("facades")
	church.block(Transform3D(Basis.IDENTITY, Vector3(205, 0, -660)), Vector3(7.5, 26, 7.5), Color(0.96, 0.92, 0.86), cell(GABLE))
	church.block(Transform3D(Basis.IDENTITY, Vector3(222, 0, -660)), Vector3(28, 11, 12), Color(0.96, 0.92, 0.86), cell(GABLE))
	var tip := Vector3(205, 42, -660)
	var ring := [Vector3(201, 26, -664), Vector3(209, 26, -664), Vector3(209, 26, -656), Vector3(201, 26, -656)]
	for i in 4: plain.triangle(ring[i], ring[(i + 1) % 4], tip, (ring[i] + ring[(i + 1) % 4]) * 0.5 - Vector3(205, 26, -660), Color("4e555e"))
	commit("Landmarks", 0.0)

## Trees behind the houses and around the track, so no street ends in an empty lawn.
func _gardens() -> void:
	var cells := {}
	for i in 420:
		var p := Vector2(rng.randf_range(-190.0, 480.0), rng.randf_range(-830.0, 175.0))
		if p.x > -128.0 and p.x < 128.0 and p.y > -170.0 and p.y < 34.0: continue
		if p.x > 380.0 and p.y < -250.0 and p.y > -660.0: continue
		if p.y > 26.0 and p.y < 60.0 and p.x < 60.0: continue
		var beside := absf(p.x - Route.salengro(p.y).x) * Route.SALENGRO.y
		if beside < 31.0 or not is_free(p, 18.0): continue
		var key := Vector2i(floori(p.x / 90.0), floori(p.y / 90.0))
		if not cells.has(key):
			var empty: Array[Vector3] = []
			cells[key] = empty
		cells[key].append(Vector3(p.x, -0.05, p.y))
	for key in cells: trees("poplar" if (key.x + key.y) % 3 == 0 else "plane", cells[key], 400.0)
	# Rooftops across the avenue, and a wooded edge around everything.
	for row in [[Vector3(-150, 0, 96), Vector3(136, 0, 96), Vector3.FORWARD], [Vector3(196, 0, 104), Vector3(400, 0, 104), Vector3.FORWARD]]:
		var x: float = row[0].x
		while x < row[1].x:
			var width := rng.randf_range(6.0, 8.0)
			house(Transform3D(Basis(Vector3.UP.cross(row[2]), Vector3.UP, row[2]), Vector3(x, 0, row[0].z)), width, 2, rng.randi_range(0, 5), 9.0)
			x += width
		commit("Rooftops", 0.0)
	var edge := batch("hedge")
	for i in 150:
		var a := TAU * i / 150.0
		var p := Vector3(330 + cos(a) * 700.0, -1.0, -420 + sin(a) * 760.0)
		if p.x < -190.0: p.x = -190.0 - absf(sin(a * 3.0)) * 20.0
		var d := Vector3(-sin(a) * 700.0, 0, cos(a) * 760.0).normalized()
		edge.block(Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), p), Vector3(42, rng.randf_range(9.0, 15.0), 8), Color(0.55, 0.62, 0.56).darkened(rng.randf() * 0.2), Rect2(0.60, 0.60, 0.30, 0.30))
	commit("Horizon", 0.0)

## The round trees behind the stands, drawn like the ones in the streets.
func replant(places: Array[Vector3]) -> void:
	var kept: Array[Vector3] = []
	for p in places:
		if absf(p.x - Route.salengro(p.z).x) > 24.0 and not (p.z > 0.0 and p.z < 60.0 and p.x > -30.0) and is_free(p2(p), 8.0): kept.append(p)
	trees("plane", kept, 0.0)

func _chimney(foot: Vector3, tall: float) -> void:
	var out := batch("facades")
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		var r0 := 1.9
		var r1 := 1.15
		var n := Vector3(cos((a + b) * 0.5), 0, sin((a + b) * 0.5))
		out.quad(foot + Vector3(cos(a), 0, sin(a)) * r0, foot + Vector3(cos(b), 0, sin(b)) * r0, foot + Vector3(cos(b) * r1, tall, sin(b) * r1), foot + Vector3(cos(a) * r1, tall, sin(a) * r1), n, Color(1, 0.94, 0.9), cell(GABLE, Rect2(0, 0, 0.2, 1)))
	batch("plain").block(Transform3D(Basis.IDENTITY, foot + Vector3.UP * (tall - 0.9)), Vector3(2.9, 0.5, 2.9), Color("6d5047"))

# --- countryside ------------------------------------------------------------

static func crop(index: int) -> Rect2: return Rect2((index % 2) * 0.5 + 0.002, (index / 2) * 0.5 + 0.002, 0.496, 0.496)

## Patchwork of 10 m tiles; rapeseed stands a good metre high beside the road.
func _fields(x0: float, x1: float, z0: float, z1: float) -> void:
	var out := batch("fields")
	var x := x0
	while x < x1:
		var z := z0
		while z < z1:
			var p := Vector2(x + 5.0, z + 5.0)
			z += 10.0
			if p.x < 392.0 and p.y > -806.0: continue # town
			if not is_free(p, 7.6): continue
			var skewed := p.rotated(0.28)
			var plot := Vector2i(floori(skewed.x / 72.0), floori(skewed.y / 54.0))
			var kind := posmod(plot.x * 7 + plot.y * 5, 4)
			if kind == 3 and posmod(plot.x + plot.y, 3) == 0: kind = 0
			var tint := Color.WHITE.darkened(0.06 * posmod(plot.x, 3))
			if kind == 0:
				if is_free(p, 13.0): _rape(out, p, 10.0, tint)
				else:
					for corner in [Vector2(-2.5, -2.5), Vector2(2.5, -2.5), Vector2(-2.5, 2.5), Vector2(2.5, 2.5)]:
						if is_free(p + corner, 9.0): _rape(out, p + corner, 5.0, tint)
			else: out.quad(Vector3(p.x - 5, -0.04, p.y - 5), Vector3(p.x + 5, -0.04, p.y - 5), Vector3(p.x + 5, -0.04, p.y + 5), Vector3(p.x - 5, -0.04, p.y + 5), Vector3.UP, tint, crop(kind))
		x += 10.0

func _rape(out: Batch, p: Vector2, size: float, tint: Color) -> void:
	var tall := 1.02 + rng.randf() * 0.10
	var h := size * 0.5
	var top := Rect2(crop(0).position, crop(0).size * size / 10.0)
	out.quad(Vector3(p.x - h, tall, p.y - h), Vector3(p.x + h, tall, p.y - h), Vector3(p.x + h, tall, p.y + h), Vector3(p.x - h, tall, p.y + h), Vector3.UP, tint, top)
	var slice := Rect2(top.position, Vector2(top.size.x, 0.05))
	for side in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var x := Vector3.UP.cross(side) * h
		var o: Vector3 = Vector3(p.x, -0.05, p.y) + side * h
		out.quad(o - x, o + x, o + x + Vector3.UP * (tall + 0.05), o - x + Vector3.UP * (tall + 0.05), side, tint.darkened(0.30), slice)

func _countryside_near() -> void:
	_fields(390, 620, -680, -300)
	commit("Fields A", 0.0)
	_fields(620, 860, -600, -300)
	commit("Fields B", 0.0)

func _countryside_far() -> void:
	_fields(100, 560, -1180, -800)
	commit("Fields C", 0.0)
	_fields(390, 560, -800, -680)
	commit("Fields D", 0.0)

## Farm road between the sectors: asphalt with muddy edges.
func _lane(road: int, a: float, b: float) -> void:
	ribbon(road, a, b, 0.0, -1.0, 0.0, 0.0)
	var town := a < 92.0
	for side in [-1.0, 1.0]:
		var edge := route.half_width(road, (a + b) * 0.5)
		verge(road, a, b, side * (edge - 0.05), side * (edge + 1.5), 0.0, Color("6c6f45"), 2.0)
		verge(road, a, b, side * (edge + 1.5), side * (edge + 6.5), -0.03, Color("4d5a30"), 4.5)
		people(road, a, b, side, 0.7, 1, 0.5 if town else 0.16)
	if town:
		terrace_row(road, a + 16.0, b, 1.0, 6.4, 2)
		terrace_row(road, a + 16.0, b, -1.0, 6.4, 2)
	elif rng.randf() < 0.7:
		var rows: Array[Vector3] = []
		for i in 5:
			var p := route.at(road, lerpf(a, b, (i + 0.5) / 5.0), edge_side(i) * rng.randf_range(6.5, 8.0))
			if is_free(p2(p), 5.5): rows.append(Vector3(p.x, 0, p.z))
		trees("bush" if rng.randf() < 0.5 else "plane", rows)

func edge_side(i: int) -> float: return -1.0 if i % 2 else 1.0

func _arbre(road: int, a: float, b: float) -> void:
	ribbon(road, a, b)
	for side in [-1.0, 1.0]:
		verge(road, a, b, side * 2.35, side * 3.5, 0.005, Color("8a7a55"), 1.9)
		verge(road, a, b, side * 3.5, side * 4.6, 0.0, Color("6c6f45"), 2.9)
		verge(road, a, b, side * 4.6, side * 10.0, -0.03, Color("4d5a30"), 4.0)
		people(road, a, b, side, 1.5, 1, 0.75)
		people(road, a + 8.0, minf(b, a + 26.0), side, 2.1, 2, 0.8)

## Trouée d'Arenberg: dead straight, dark, with the old mine railway across it.
func _forest(from: float, to: float) -> void:
	var road := Route.HELL
	var a := lerpf(route.arenberg.x - 10.0, route.arenberg.y + 14.0, from)
	var b := lerpf(route.arenberg.x - 10.0, route.arenberg.y + 14.0, to)
	var places: Array[Vector3] = []
	for side in [-1.0, 1.0]:
		verge(road, a, b, side * 2.35, side * 4.3, 0.005, Color("6b5f45"))
		verge(road, a, b, side * 4.3, side * 34.0, 0.0, Color("3c4226"), 4.2)
		var s := a
		while s < b:
			places.append(_flat(route.at(road, s + rng.randf_range(-1.0, 1.0), side * rng.randf_range(6.4, 8.2))))
			for k in 2: places.append(_flat(route.at(road, s + rng.randf_range(-2.0, 2.0), side * rng.randf_range(9.0, 23.0))))
			s += 4.4
		var wall := batch("hedge")
		var count := ceili((b - a) / 6.0)
		for i in count:
			var p := _flat(route.at(road, lerpf(a, b, (i + 0.5) / count), side * 25.0))
			if not is_free(p2(p), 12.0): continue
			var d := route.direction(road, lerpf(a, b, (i + 0.5) / count))
			wall.block(Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), p), Vector3(6.6, rng.randf_range(6.5, 10.5), 2.5), Color(0.42, 0.46, 0.40).darkened(rng.randf() * 0.25), Rect2(0.60, 0.60, 0.30, 0.30))
		barriers(road, a, b, side, 1.95, 0.35)
		people(road, a, b, side, 2.5, 2, 0.85, true)
	commit("Forest %d" % int(a))
	var kept: Array[Vector3] = []
	for p in places:
		if is_free(p2(p), 5.0): kept.append(p)
	trees("forest", kept, 230.0)

func _flat(p: Vector3) -> Vector3: return Vector3(p.x, 0, p.z)

func _mine() -> void:
	var out := batch("plain")
	# Steel footbridge of the mine railway, halfway through the forest.
	var pose := frame(Route.HELL, lerpf(route.arenberg.x, route.arenberg.y, 0.46), 0.0, -Route.ROAD_Y)
	var rust := Color("5d4437")
	for end in [-1.0, 1.0]:
		for leg in [-0.7, 0.7]:
			out.bar(pose * Vector3(end * 5.6, 0, leg), pose * Vector3(end * 5.2, 6.0, leg), 0.22, rust)
		for i in 4: out.bar(pose * Vector3(end * 5.5, i * 1.5, -0.7 if i % 2 else 0.7), pose * Vector3(end * 5.4, (i + 1) * 1.5, 0.7 if i % 2 else -0.7), 0.09, rust)
		batch("facades").block(pose * Transform3D(Basis.IDENTITY, Vector3(end * 9.0, 0, 0)), Vector3(3.4, 6.2, 3.4), Color(0.86, 0.80, 0.76), cell(GABLE))
	for side in [-0.75, 0.75]:
		for y in [6.0, 7.5]: out.bar(pose * Vector3(-10.4, y, side), pose * Vector3(10.4, y, side), 0.16, rust)
		for i in 14: out.bar(pose * Vector3(-10.4 + i * 1.5, 6.0 + 1.5 * (i % 2), side), pose * Vector3(-8.9 + i * 1.5, 7.5 - 1.5 * (i % 2), side), 0.07, rust)
	out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, 5.94, 0)), Vector3(20.8, 0.12, 1.5), Color("4b3b32"))
	# Pit head (chevalement) and spoil heap of Wallers-Arenberg on the horizon.
	var pit := Vector3(790, 0, -655)
	var steel := Color("4a5560")
	for corner in [Vector3(-7, 0, -5), Vector3(7, 0, -5), Vector3(-7, 0, 5), Vector3(7, 0, 5)]:
		var head := pit + Vector3(corner.x * 0.35, 38, corner.z * 0.6)
		out.bar(pit + corner, head, 0.75, steel)
	for level in range(1, 6):
		var k := level / 6.0
		var w := lerpf(7.0, 2.5, k)
		var d := lerpf(5.0, 3.0, k)
		for z in [-d, d]:
			out.bar(pit + Vector3(-w, 38 * k, z), pit + Vector3(w, 38 * k, z), 0.4, steel)
			out.bar(pit + Vector3(-w, 38 * k, z), pit + Vector3(lerpf(7.0, 2.5, k + 0.166), 38 * (k + 0.166), z), 0.28, steel)
	out.bar(pit + Vector3(-22, 0, 0), pit + Vector3(-2, 38, 0), 0.9, steel)
	out.block(Transform3D(Basis.IDENTITY, pit + Vector3.UP * 38), Vector3(8, 0.6, 8), steel)
	for z in [-2.0, 2.0]:
		for i in 12:
			var a := TAU * i / 12.0
			var b := TAU * (i + 1) / 12.0
			var hub := pit + Vector3(0, 42.2, z)
			out.bar(hub + Vector3(cos(a), sin(a), 0) * 3.4, hub + Vector3(cos(b), sin(b), 0) * 3.4, 0.35, steel)
			if i % 2 == 0: out.bar(hub, hub + Vector3(cos(a), sin(a), 0) * 3.4, 0.14, steel)
	big_block(Transform3D(Basis.IDENTITY, pit + Vector3(20, 0, 8)), Vector3(26, 13, 16), MILL, Color.WHITE, 6.5)
	for heap in [[Vector3(850, -1, -780), 78.0, 46.0], [Vector3(905, -1, -520), 62.0, 34.0]]:
		for i in 18:
			var a := TAU * i / 18.0
			var b := TAU * (i + 1) / 18.0
			var p: Vector3 = heap[0] + Vector3(cos(a), 0, sin(a)) * heap[1] * (1.0 + 0.06 * sin(i * 2.1))
			var q: Vector3 = heap[0] + Vector3(cos(b), 0, sin(b)) * heap[1] * (1.0 + 0.06 * sin((i + 1) * 2.1 if i < 17 else 0.0))
			var ta: Vector3 = p.lerp(heap[0], 0.86) + Vector3.UP * heap[2]
			var tb: Vector3 = q.lerp(heap[0], 0.86) + Vector3.UP * heap[2]
			out.quad(p, q, tb, ta, (p + q) * 0.5 - heap[0] + Vector3.UP * 40.0, Color("4d5040").lerp(Color("3d3b38"), rng.randf()))
			out.triangle(ta, tb, heap[0] + Vector3.UP * heap[2], Vector3.UP, Color("45443d"))
	# Windmill in the fields before the crossroads.
	var mill := Vector3(668, 0, -448)
	for i in 10:
		var a := TAU * i / 10.0
		var b := TAU * (i + 1) / 10.0
		out.quad(mill + Vector3(cos(a), 0, sin(a)) * 3.4, mill + Vector3(cos(b), 0, sin(b)) * 3.4, mill + Vector3(cos(b) * 2.4, 9.5, sin(b) * 2.4), mill + Vector3(cos(a) * 2.4, 9.5, sin(a) * 2.4), Vector3(cos(a + 0.3), 0, sin(a + 0.3)), Color("cfc8b8"))
		out.triangle(mill + Vector3(cos(a) * 2.6, 9.4, sin(a) * 2.6), mill + Vector3(cos(b) * 2.6, 9.4, sin(b) * 2.6), mill + Vector3.UP * 12.2, Vector3(cos(a + 0.3), 0.6, sin(a + 0.3)), Color("5a4a40"))
	for i in 4:
		var arm := Vector3(0, cos(i * PI / 2 + 0.4), sin(i * PI / 2 + 0.4))
		var hub := mill + Vector3(-3.0, 9.8, 0)
		out.bar(hub, hub + arm * 7.0, 0.16, Color("6b5a4a"))
		var width := Vector3(0, -arm.z, arm.y) * 1.0
		for facing in [Vector3.LEFT, Vector3.RIGHT]:
			out.quad(hub + arm * 1.4, hub + arm * 7.0, hub + arm * 7.0 + width, hub + arm * 1.4 + width, facing, Color("d9d2c0"))
	commit("Mine", 0.0)
	_railway_bridge()
	_cafe()

func _railway_bridge() -> void:
	var s := route.roads[Route.HELL].corners[1] + 66.0
	var pose := frame(Route.HELL, s, 0.0, -Route.ROAD_Y)
	var brick := batch("facades")
	for side in [-1.0, 1.0]:
		for i in 6:
			brick.block(pose * Transform3D(Basis.IDENTITY, Vector3(side * (7.5 + i * 7.0), 0, 0)), Vector3(7.0, 6.6 - i * 0.05, 9.0), Color(0.88, 0.84, 0.82), cell(GABLE))
	var out := batch("plain")
	out.block(pose * Transform3D(Basis.IDENTITY, Vector3(0, 5.6, 0)), Vector3(8.4, 1.1, 9.2), Color("50606a"))
	for z in [-4.4, 4.4]:
		out.bar(pose * Vector3(-46, 7.6, z), pose * Vector3(46, 7.6, z), 0.07, Color("50606a"))
		for i in 24: out.bar(pose * Vector3(-46 + i * 4.0, 6.6, z), pose * Vector3(-46 + i * 4.0, 7.6, z), 0.06, Color("50606a"))
	# A regional train waits for the race to pass.
	for i in 3:
		var car := pose * Transform3D(Basis.IDENTITY, Vector3(-15.0 + i * 15.6, 6.9, 0.4))
		out.block(car, Vector3(15.0, 1.25, 2.8), Color("d7dade"))
		out.block(Transform3D(car.basis, car.origin + Vector3.UP * 1.25), Vector3(14.9, 0.85, 2.76), Color("29333c"))
		out.block(Transform3D(car.basis, car.origin + Vector3.UP * 2.1), Vector3(15.0, 0.75, 2.8), Color("2467a8"))
	var low := pose * Vector3(0, 5.52, -4.68)
	var x := pose.basis.x * 4.7
	batch("arches").quad(low + x, low - x, low - x + Vector3.UP * 1.2, low + x + Vector3.UP * 1.2, -pose.basis.z, Color.WHITE, arch_uv(6))
	commit("Railway bridge", 420.0)

func _cafe() -> void:
	var s := route.roads[Route.HELL].corners[4]
	var corner := route.at(Route.HELL, s)
	var out_way := -(route.direction(Route.HELL, s + 14.0) - route.direction(Route.HELL, s - 14.0)).normalized()
	var place := Transform3D(Basis(Vector3.UP.cross(-out_way), Vector3.UP, -out_way), _flat(corner + out_way * 15.0))
	house(place, 9.5, 2, 3, 10.0)
	house(Transform3D(place.basis, place * Vector3(9.0, 0, -1.2)), 8.0, 2, 8, 9.0)
	var name_board := Label3D.new()
	name_board.text = "CAFÉ DE L'ARBRE"
	name_board.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
	name_board.font_size = 96
	name_board.pixel_size = 0.0068
	name_board.modulate = Color("8c1f22")
	name_board.outline_size = 0
	name_board.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_board.transform = Transform3D(place.basis, place * Vector3(0, 3.42, 0.06))
	name_board.visibility_range_end = 160.0
	add_child(name_board)
	var out := batch("plain")
	for i in 5:
		var table := place * Vector3(-4.0 + i * 2.6, 0, 3.0)
		out.block(Transform3D(place.basis, table + Vector3.UP * 0.70), Vector3(1.2, 0.05, 0.7), Color("9c7a50"))
		for x in [-0.5, 0.5]: out.bar(table + place.basis.x * x, table + place.basis.x * x + Vector3.UP * 0.7, 0.05, Color("4a4a48"))
		var pole := table + Vector3.UP * 2.2
		out.bar(table, pole, 0.05, Color("e8e4d8"))
		for k in 6:
			var a := TAU * k / 6.0
			var b := TAU * (k + 1) / 6.0
			out.triangle(pole + Vector3(cos(a), -0.25, sin(a)) * 1.3, pole + Vector3(cos(b), -0.25, sin(b)) * 1.3, pole + Vector3.UP * 0.25, Vector3.UP, Color("c8262e") if (k + i) % 2 else Color("f3efe2"))
	commit("Cafe")
	var group := {}
	for i in roundi(90 * density):
		var p := place * Vector3(rng.randf_range(-11.0, 13.0), 0, rng.randf_range(1.6, 9.0))
		if not is_free(p2(p), 3.7): continue
		_person(group, p, (-out_way).rotated(Vector3.UP, rng.randf_range(-0.8, 0.8)) * -1.0 if rng.randf() < 0.12 else (corner - p + Vector3(0, p.y - corner.y, 0)).normalized())
	_emit(group)

# --- arches, banners and signs ------------------------------------------------

func _arches() -> void:
	for item in [[Route.CITY, route.strip.x + 2.0, 0, 0, 3.7, true], [Route.CITY, route.strip.y - 1.0, 1, 0, 3.7, false],
			[Route.CITY, flamme_s(), 4, 1, 3.9, true], [Route.CITY, route.roads[Route.CITY].corners[17] - 42.0, 5, 2, 3.6, false],
			[Route.HELL, route.arbre.x + 1.0, 2, 0, 3.0, true], [Route.HELL, route.arenberg.x + 1.0, 3, 0, 3.0, true]]:
		arch(item[0], item[1], item[2], item[3], item[4], item[5])
		commit("Arch %d" % item[2])

## One kilometre from the finish: 250 m of road and one and a half laps of the track.
func flamme_s() -> float: return route.roads[Route.CITY].length - 250.0

func winner_s(index: int) -> float:
	return lerpf(92.0, route.roads[Route.CITY].length - 190.0, float(index) / (WINNER_COUNT - 1))

func _winner(index: int) -> void:
	var s := winner_s(index)
	for blocked in [[178.0, 216.0], [route.fork_s - 70.0, route.fork_s - 20.0], [route.strip.x - 40.0, route.strip.x + 12.0], [route.maufait_s - 8.0, route.maufait_s + 16.0], [route.strip.y - 12.0, route.strip.y + 60.0], [flamme_s() - 14.0, flamme_s() + 10.0]]:
		if s > blocked[0] and s < blocked[1]: s = blocked[1]
	var key: String = route.roads[Route.CITY].section(s).key
	var side := -1.0 if index % 2 else 1.0
	if index in GREAT and key in ["schuman", "lannoy", "verdun"]:
		overhead(Route.CITY, s, "winners", winner_uv(index))
	elif key == "crupelandt": banner(Route.CITY, s, side * 7.4, "winners", winner_uv(index), Vector2(6.0, 0.75), 2.55, 48.0)
	elif key == "schuman": banner(Route.CITY, s, side * 4.4, "winners", winner_uv(index), Vector2(4.0, 0.5), 2.9, 66.0)
	else: banner(Route.CITY, s, side * (route.half_width(Route.CITY, s) + 3.4), "winners", winner_uv(index), Vector2(6.0, 0.75), 2.45, 48.0)
	commit("Winner %d" % index, 160.0)

## The last banner before the track carries the rider's own name, once it is earned.
func _own_banner() -> void:
	var s := route.roads[Route.CITY].corners[16] + 62.0
	overhead(Route.CITY, s, "winners", winner_uv(30), 7.4, 4.4)
	own_banner = Node3D.new()
	own_banner.name = "OwnBanner"
	own_banner.transform = frame(Route.CITY, s, 0.0).rotated_local(Vector3.UP, PI)
	add_child(own_banner)
	for key in _batches:
		var node := MeshInstance3D.new()
		node.mesh = (_batches[key] as Batch).mesh()
		node.material_override = paint(key)
		node.transform = own_banner.transform.affine_inverse()
		own_banner.add_child(node)
	_batches.clear()
	for line in [["Name", 5.37, 92], ["Years", 5.02, 44]]:
		var label := Label3D.new()
		label.name = line[0]
		label.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
		label.font_size = line[2]
		label.pixel_size = 0.0052
		label.outline_size = 0
		label.modulate = Color("18191b")
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.position = Vector3(0, line[1], 0.05)
		own_banner.add_child(label)
	own_banner.hide()

func show_own_banner(rider: String, years: String) -> void:
	if own_banner == null: return
	var label := own_banner.get_node("Name") as Label3D
	label.text = rider.to_upper()
	var width := label.font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 92).x * label.pixel_size
	label.font_size = floori(92 * minf(1.0, 5.4 / maxf(width, 0.01)))
	(own_banner.get_node("Years") as Label3D).text = years
	own_banner.visible = not rider.is_empty()

func _panel(pose: Transform3D, size: Vector2, back: Color, lines: Array) -> void:
	var out := batch("plain")
	out.block(Transform3D(pose.basis, pose.origin), Vector3(size.x, size.y, 0.08), back)
	for line in lines:
		var label := Label3D.new()
		label.text = line[0]
		label.font = load(line[3] if line.size() > 3 else "res://assets/fonts/Saira-BlackItalic.ttf")
		label.font_size = line[2]
		label.pixel_size = 0.005
		label.outline_size = 0
		label.modulate = line[4] if line.size() > 4 else Color.WHITE
		label.double_sided = false
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.transform = Transform3D(pose.basis, pose * Vector3(0, line[1], 0.05))
		label.visibility_range_end = 150.0
		add_child(label)

func _signs() -> void:
	# Gantry before the fork: stay left for Roubaix, keep right for the hell of the north.
	var pose := frame(Route.CITY, route.fork_s - 34.0, 0.0).rotated_local(Vector3.UP, PI)
	var out := batch("plain")
	for side in [-1.0, 1.0]: out.bar(pose * Vector3(side * 4.9, 0, 0), pose * Vector3(side * 4.9, 6.5, 0), 0.18, Color("6b7376"))
	out.bar(pose * Vector3(-4.9, 6.5, 0), pose * Vector3(4.9, 6.5, 0), 0.18, Color("6b7376"))
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(-2.35, 4.75, 0.1)), Vector2(4.5, 1.5), Color("123a7c"), [["↑  ROUBAIX", 0.98, 120], ["VÉLODROME  ★", 0.38, 72]])
	_panel(pose * Transform3D(Basis.IDENTITY, Vector3(2.35, 4.75, 0.1)), Vector2(4.5, 1.5), Color("1a1b1d"), [["L'ENFER DU NORD  ➚", 0.98, 86, "res://assets/fonts/Saira-BlackItalic.ttf", Color("d2dc28")], ["★★★★★", 0.38, 84, "res://assets/fonts/Saira-BlackItalic.ttf", Color("d2dc28")]])
	# Vehicles leave the race here.
	var bend := frame(Route.CITY, route.cars_s + 14.0, -6.2).rotated_local(Vector3.UP, PI)
	_panel(bend * Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0)), Vector2(2.6, 1.3), Color("e8b21c"), [["DÉVIATION  ↑", 0.86, 72, "res://assets/fonts/Saira-BlackItalic.ttf", Color("18191b")], ["VOITURES · MOTOS", 0.36, 44, "res://assets/fonts/Saira-BlackItalic.ttf", Color("18191b")]])
	for x in [-1.0, 1.0]: out.bar(bend * Vector3(x, 0, 0), bend * Vector3(x, 1.5, 0), 0.07, Color("6b7376"))
	commit("Signs", 200.0)
	for i in 40:
		var hell := i >= 26
		var road := Route.HELL if hell else Route.CITY
		var s := rng.randf_range(route.arbre.x, route.arenberg.y) if hell else rng.randf_range(70.0, route.roads[Route.CITY].length - 60.0)
		if i < 12: s = lerpf(route.strip.x + 8.0, route.strip.y - 8.0, i / 11.0)
		var lateral := (7.0 if i < 12 else route.half_width(road, s) + rng.randf_range(2.7, 3.4)) * (1.0 if i % 2 else -1.0)
		var p := route.at(road, s, lateral)
		if is_free(p2(p), 3.2):
			flag(p, FLAGS[rng.randi_range(0, FLAGS.size() - 1)], rng.randf_range(2.9, 4.2), rng.randf_range(1.2, 1.8))
			commit("Flag pole", 130.0)
	# Hand-made signs held above the crowd.
	for i in 26:
		var road := Route.HELL if i >= 17 else Route.CITY
		var s := lerpf(80.0, route.roads[road].length - 120.0, (i % 17) / 16.0) + rng.randf_range(-8.0, 8.0)
		var lead := 6.4 if s > route.strip.x and s < route.strip.y and road == Route.CITY else route.half_width(road, s) + 1.3
		var hold := frame(road, s, lead * (1.0 if i % 2 else -1.0), -Route.ROAD_Y)
		if not is_free(p2(hold.origin), 2.6): continue
		var z := (-hold.basis.z).rotated(Vector3.UP, 0.7 * (1.0 if i % 2 else -1.0) * -1.0)
		var x := Vector3.UP.cross(z) * 0.62
		var low := hold.origin + Vector3.UP * 1.95
		batch("boards").quad(low - x, low + x, low + x + Vector3.UP * 0.32, low - x + Vector3.UP * 0.32, z, Color.WHITE, board_uv(8 + i % 8))
		batch("plain").quad(low + x, low - x, low - x + Vector3.UP * 0.32, low + x + Vector3.UP * 0.32, -z, Color("cfc6ae"))
		commit("Hand sign", 90.0)
		var holder := {}
		Crowd.add_to_group(holder, "stand_m_cheer", Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), hold.origin - z * 0.12), crowd.random_look(rng))
		crowd.emit_group(self, holder, "Sign holder", [[1, 0.0, 90.0]])
	flag(Vector3(-9, route.ground_y(Vector2(0, 9)), 9), "france", 6.0, 2.4)
	flag(Vector3(20, route.ground_y(Vector2(0, 11)), 11), "belgium", 6.0, 2.4)
	commit("Gate flags")

## Supporters with coloured smoke, where the race is hardest.
func _flares() -> void:
	var corner := route.roads[Route.HELL].corners[4]
	for item in [[Route.HELL, corner - 16.0, -5.6, "d62031"], [Route.HELL, corner + 20.0, 6.0, "ffb52e"], [Route.HELL, route.arenberg.x + 96.0, 5.4, "d62031"],
			[Route.HELL, route.arenberg.x + 205.0, -5.4, "ffb52e"], [Route.HELL, route.arenberg.x + 300.0, 5.4, "d62031"], [Route.CITY, route.strip.x + 214.0, -7.0, "cedc28"]]:
		var place := route.at(item[0], item[1], item[2])
		var cloud := CPUParticles3D.new()
		cloud.name = "Flare"
		cloud.amount = 34
		cloud.lifetime = 5.0
		cloud.preprocess = 5.0
		cloud.local_coords = false
		cloud.position = place + Vector3.UP * 2.1
		cloud.direction = Vector3(0.35, 1, 0.1)
		cloud.spread = 16.0
		cloud.initial_velocity_min = 0.7
		cloud.initial_velocity_max = 1.5
		cloud.gravity = Vector3(0.12, 0.05, 0.05)
		cloud.scale_amount_min = 0.9
		cloud.scale_amount_max = 1.9
		var growth := Curve.new()
		growth.add_point(Vector2(0, 0.15))
		growth.add_point(Vector2(1, 1.0))
		cloud.scale_amount_curve = growth
		var fade := Gradient.new()
		fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.62), Color(1, 1, 1, 0.0)])
		fade.offsets = PackedFloat32Array([0.0, 0.10, 1.0])
		cloud.color_ramp = fade
		var puff := QuadMesh.new()
		puff.size = Vector2(1.7, 1.7)
		var smoke := StandardMaterial3D.new()
		smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke.vertex_color_use_as_albedo = true
		smoke.albedo_texture = load(ART + "dust.png")
		smoke.albedo_color = Color(item[3])
		smoke.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		smoke.billboard_keep_scale = true
		puff.material = smoke
		cloud.mesh = puff
		cloud.visibility_range_end = 150.0
		add_child(cloud)

# --- familiar faces ------------------------------------------------------------

func _figure(key: String, scene: PackedScene, place: Transform3D, view: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = key
	holder.transform = place
	var model := scene.instantiate() as Node3D
	holder.add_child(model)
	for part: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
		part.visibility_range_end = view
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(holder)
	figures[key] = holder
	return holder

func _facing_road(road: int, s: float, lateral: float, turn := 0.45) -> Transform3D:
	var pose := frame(road, s, lateral, 0.0)
	var z := (route.right(road, s) * -signf(lateral)).lerp(-pose.basis.z, turn).normalized()
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), pose.origin)

func _figures() -> void:
	# The barman of Sjampanje and his waiter hand out bidons.
	for post in [["Tooguitbater", preload("res://assets/bars/hosts/sjampanje_tooguitbater.glb"), Route.CITY, 640.0, 1.0],
			["Plateauuitbater", preload("res://assets/bars/hosts/sjampanje_plateauuitbater.glb"), Route.HELL, route.roads[Route.HELL].corners[4] + 22.0, 1.0],
			["Tooguitbater 2", preload("res://assets/bars/hosts/sjampanje_tooguitbater.glb"), Route.CITY, route.strip.x - 96.0, -1.0]]:
		var road: int = post[2]
		var lateral: float = post[4] * (route.half_width(road, post[3]) - 0.15)
		var node := _figure(post[0], post[1], _facing_road(road, post[3], lateral, 0.5), 70.0)
		var bottle := _bottle()
		bottle.position = Vector3(0.42, 1.28, 0.34)
		node.add_child(bottle)
		helpers.append({"road": road, "s": float(post[3]), "side": float(post[4]), "node": node, "bottle": bottle, "given": false})
	# The coach crouches where the cobbles start, board in hand.
	var coach := preload("res://coach_visual.gd").new()
	coach.name = "TourCoach"
	add_child(coach)
	coach.transform = _facing_road(Route.CITY, route.strip.x + 20.0, 4.3, 0.55)
	figures["coach"] = coach
	# EuroMax Cycling reports live from the last sector, on a stage above the crowd.
	var desk := _facing_road(Route.CITY, route.strip.x + 118.0, -7.4, 0.35)
	desk.origin.y = 0.0
	var floor_y := 1.25
	var out := batch("plain")
	out.block(desk, Vector3(3.8, floor_y, 2.6), Color("22304f"))
	out.block(desk * Transform3D(Basis.IDENTITY, Vector3(0, floor_y, 0.80)), Vector3(3.2, 0.92, 0.45), Color("182968"))
	for x in [-1.75, 1.75]: out.bar(desk * Vector3(x, floor_y, -1.0), desk * Vector3(x, floor_y + 2.7, -1.0), 0.07, Color("9aa4aa"))
	out.block(desk * Transform3D(Basis.IDENTITY, Vector3(0, floor_y + 2.6, -0.3)), Vector3(3.9, 0.08, 1.9), Color("182968"))
	for spot in [[Vector3(0, 0.30, 1.31), Vector2(3.4, 0.85)], [Vector3(0, floor_y + 0.13, 1.04), Vector2(2.6, 0.65)], [Vector3(0, floor_y + 2.62, 0.66), Vector2(3.0, 0.75)]]:
		var at: Vector3 = desk * (spot[0] as Vector3)
		var x: Vector3 = desk.basis.x * spot[1].x * 0.5
		batch("boards").quad(at - x, at + x, at + x + Vector3.UP * spot[1].y, at - x + Vector3.UP * spot[1].y, desk.basis.z, Color.WHITE, board_uv(3))
	commit("EuroMax live", 150.0)
	for side in [-1.0, 1.0]:
		var name_text := "left" if side < 0.0 else "right"
		_figure("euromax_" + name_text, load("res://assets/broadcast/commentators/euromax_%s_mii.glb" % name_text), desk * Transform3D(Basis.IDENTITY, Vector3(side * 0.72, floor_y + 0.02, 0.0)), 55.0)

func _bottle() -> Node3D:
	var out := Batch.new()
	out.block(Transform3D.IDENTITY, Vector3(0.072, 0.17, 0.072), Color("f4f4ee"))
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)), Vector3(0.075, 0.07, 0.075), Color("0062c5"))
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 0.17, 0)), Vector3(0.05, 0.05, 0.05), Color("d62031"))
	var node := MeshInstance3D.new()
	node.name = "Bidon"
	node.mesh = out.mesh()
	node.material_override = paint("plain")
	node.visibility_range_end = 60.0
	return node
