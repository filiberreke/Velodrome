extends Node3D
## Construction helpers for the streets of Roubaix. Everything of one stretch and
## one material goes into a single mesh, so a street costs a handful of draw calls.
const Path := preload("res://venues/roubaix/tour/tour_path.gd")
const Crowd := preload("res://crowd_kit.gd")
const ART := "res://assets/roubaix_tour/"
const HILLS := "res://assets/flanders/"
const BLACK_AFTER := 0.6 ## Tunnels turn pitch black where one place ends ...
const BLACK_BEFORE := 11.0 ## ... and just behind the camera where the next one starts.
const VIEW_M := 340.0
## The named figures by the name of their model: size, the colours of what they pull on over
## bare arms and legs, the scarf from the palette of crowd.gdshader, and who has a hat already.
const WRAPS := {
	"JournalisteRegenboog": {"sex": "f", "sleeves": "faf9f3", "trousers": "34507c", "accent": 0.55},
	"ManGestreept": {"sex": "m", "sleeves": "172c39", "trousers": "67849a", "accent": 0.2},
	"ManRodePolo": {"sex": "m", "sleeves": "d9644d", "trousers": "adb5b2", "accent": 0.7},
	"OudereWoutSupporter": {"sex": "m", "accent": 0.05},
	"StrohoedWoutSupporter": {"sex": "m", "accent": 0.05, "hat": true},
	"JournalistGrijsModel": {"sex": "m", "accent": 0.55},
}
const CROWD_LODS := [[0, 0.0, 12.0], [1, 12.0, 40.0], [Crowd.FAR_LOD, 40.0, 210.0]]
const SIMPLE_LODS := [[1, 0.0, 24.0], [Crowd.FAR_LOD, 24.0, 140.0]]
const FLAGS := ["france", "belgium", "netherlands", "italy", "great_britain", "germany", "denmark", "switzerland", "slovenia", "spain"]

class Batch extends RefCounted:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()

	## Corners in order around the quad; `facing` picks the visible side.
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3, color := Color.WHITE, uv := Rect2()) -> void:
		var normal := (c - a).cross(b - d).normalized()
		if normal.dot(facing) < 0.0: normal = -normal
		var p := [a, b, c, d]
		var t := [Vector2(uv.position.x, uv.end.y), uv.end, Vector2(uv.end.x, uv.position.y), uv.position]
		# Godot front faces are clockwise.
		for i in ([0, 2, 1, 0, 3, 2] if (b - a).cross(c - a).dot(facing) > 0.0 else [0, 1, 2, 0, 2, 3]):
			vertices.append(p[i])
			normals.append(normal)
			uvs.append(t[i])
			colors.append(color)

	func triangle(a: Vector3, b: Vector3, c: Vector3, facing: Vector3, color := Color.WHITE, t := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) -> void:
		var normal := (b - a).cross(c - a).normalized()
		var flip := normal.dot(facing) > 0.0
		if normal.dot(facing) < 0.0: normal = -normal
		var p := [a, b, c]
		for i in ([0, 2, 1] if flip else [0, 1, 2]):
			vertices.append(p[i])
			normals.append(normal)
			uvs.append(t[i])
			colors.append(color)

	## Upright block without a floor. `frame` holds the centre of its base.
	func block(frame: Transform3D, size: Vector3, color: Color, uv := Rect2()) -> void:
		var x := frame.basis.x * size.x * 0.5
		var y := frame.basis.y * size.y
		var z := frame.basis.z * size.z * 0.5
		var o := frame.origin
		quad(o - x + z, o + x + z, o + x + z + y, o - x + z + y, z, color, uv)
		quad(o + x - z, o - x - z, o - x - z + y, o + x - z + y, -z, color, uv)
		quad(o + x + z, o + x - z, o + x - z + y, o + x + z + y, x, color, uv)
		quad(o - x - z, o - x + z, o - x + z + y, o - x - z + y, -x, color, uv)
		quad(o - x + z + y, o + x + z + y, o + x - z + y, o - x - z + y, y, color, uv)

	func bar(a: Vector3, b: Vector3, width: float, color: Color) -> void:
		var axis := b - a
		if axis.length() < 0.001: return
		var up := Vector3.UP if absf(axis.normalized().y) < 0.99 else Vector3.RIGHT
		var u := axis.cross(up).normalized() * width * 0.5
		var v := axis.cross(u).normalized() * width * 0.5
		for side in [[u, v], [v, -u], [-u, -v], [-v, u]]:
			quad(a + side[0] + side[1], a + side[0] - side[1], b + side[0] - side[1], b + side[0] + side[1], side[0], color)

	func mesh(into: ArrayMesh = null, material: Material = null) -> ArrayMesh:
		var result := into if into != null else ArrayMesh.new()
		if vertices.is_empty(): return result
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if material != null: result.surface_set_material(result.get_surface_count() - 1, material)
		return result

var route: Path
var tasks: Array[Callable] = []
var done := 0
var helpers: Array[Dictionary] = [] ## People handing out bidons: {road, s, side, node, bottle}
var crowd: Crowd
var density := 0.6
var simple := false
var rng := RandomNumberGenerator.new()
var materials := {}
var figures := {}
var _wrapped: Array[Node3D] = [] ## Of the named figures, whoever is in WRAPS.
var sponsors: Array = SPONSORS.slice(0, 13) ## Who pays for the barriers here.
var tree_meshes := {}
var barrier_mesh: ArrayMesh
var flag_cloth: PlaneMesh
var sights: Array[Dictionary] = [] ## Worth turning your head for: {at, reach, seen}. See tour_ride.
var reserved: Array[Vector2] = [] ## Places beside the road that spectators leave open.
var _houses: Array[Array] = [] ## [to its own space, half width, depth], so that no banner hangs in a front room.
var residents := {} ## Road and side -> [metres, who lives there], see neighbour().
var _grid := {} ## Road points per 8 m cell, for quick clearance checks.
var _batches := {}
var _poncho: StandardMaterial3D
var _public := {} ## Spectators of this stretch, placed together on commit.

func prepare(tour_route: Path, kit: Crowd, crowd_density: float, simple_graphics: bool) -> void:
	route = tour_route
	crowd = kit
	crowd.outdoors = true
	density = crowd_density
	simple = simple_graphics
	rng.seed = 18960419
	for index in route.roads.size():
		var line := route.roads[index].points
		for i in range(0, line.size(), 3): keep_free(line[i])

## Nothing grows, stands or is built here: roads, and what is planned later on.
func sight(at: Vector3, reach: float) -> void: sights.append({"at": at, "reach": reach, "seen": false})

func keep_free(p: Vector2) -> void:
	var cell := Vector2i((p / 8.0).floor())
	if not _grid.has(cell): _grid[cell] = PackedVector2Array()
	_grid[cell].append(p)

## True when p stays at least `margin` metres (up to 24) from the middle of every road.
func is_free(p: Vector2, margin: float) -> bool:
	var reach := ceili(margin / 8.0)
	var middle := Vector2i((p / 8.0).floor())
	for x in range(-reach, reach + 1):
		for y in range(-reach, reach + 1):
			for point in _grid.get(middle + Vector2i(x, y), PackedVector2Array()):
				if point.distance_squared_to(p) < margin * margin: return false
	return true

func paint(key: String) -> Material:
	if materials.has(key): return materials[key]
	var result: Material
	match key:
		"road":
			var shader := ShaderMaterial.new()
			shader.shader = preload("res://venues/roubaix/tour/tour_road.gdshader")
			shader.set_shader_parameter("cobbles", load(ART + "cobbles_albedo.png"))
			shader.set_shader_parameter("cobbles_normal", load(ART + "cobbles_normal.png"))
			shader.set_shader_parameter("asphalt", load(ART + "asphalt.png"))
			result = shader
		"leaves":
			var shader := ShaderMaterial.new()
			shader.shader = preload("res://venues/roubaix/tour/tour_leaves.gdshader")
			shader.set_shader_parameter("leaves", load(ART + "leaves.png"))
			result = shader
		_:
			var plain := StandardMaterial3D.new()
			plain.vertex_color_use_as_albedo = true
			plain.vertex_color_is_srgb = true
			plain.roughness = 0.9
			plain.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if key == "hedge": plain.albedo_texture = load(ART + "leaves.png")
			elif key not in ["plain", "lamps", "water", "void", "glass"]: plain.albedo_texture = load((HILLS if key.begins_with("hill_") or key.begins_with("gent_") else ART) + key + (".jpg" if key == "sponsors" else ".png"))
			if key in ["winners", "arches", "boards", "hill_arches", "hill_boards", "yacht_banner", "sponsors"]:
				# Printed cloth lets some light through; it stays readable in the shade.
				plain.emission_enabled = true
				plain.emission_texture = plain.albedo_texture
				plain.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				plain.emission = Color.WHITE
				plain.emission_energy_multiplier = 0.32
			if key == "gent_fronts": # Stepped gables, cut out of the sky.
				plain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				plain.alpha_scissor_threshold = 0.5
			if key in ["lamps", "void"]:
				plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				plain.disable_fog = true
			if key == "glass":
				plain.roughness = 0.06
				plain.metallic_specular = 0.75
			if key == "water":
				plain.albedo_color = Color("30464c")
				plain.roughness = 0.07
				plain.metallic_specular = 0.8
			result = plain
	materials[key] = result
	return result

func batch(key: String) -> Batch:
	if not _batches.has(key): _batches[key] = Batch.new()
	return _batches[key]

## Turns the batches filled so far into nodes. Meshes keep one stretch together for culling.
func commit(label: String, view := VIEW_M) -> void:
	for key in _batches:
		var data: Batch = _batches[key]
		if data.vertices.is_empty(): continue
		var node := MeshInstance3D.new()
		node.name = label + " " + key
		node.mesh = data.mesh()
		node.material_override = paint(key)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = view
		add_child(node)
	_batches.clear()
	_emit(_public)
	_public = {}

func frame(road: int, s: float, lateral: float, y := 0.0) -> Transform3D:
	var d := route.direction(road, s)
	var p := route.at(road, s, lateral)
	return Transform3D(Basis(Vector3.UP.cross(d), Vector3.UP, d), Vector3(p.x, p.y + y, p.z))

## Works for at most `budget_ms`; true once everything stands.
func work(budget_ms: float) -> bool:
	var until := Time.get_ticks_usec() + int(budget_ms * 1000.0)
	while done < tasks.size() and Time.get_ticks_usec() < until:
		tasks[done].call()
		done += 1
	return done >= tasks.size()

func p2(p: Vector3) -> Vector2: return Vector2(p.x, p.z)

# --- surfaces ---------------------------------------------------------------

## Road surface between two stations; half < 0 takes the width of the route itself.
func ribbon(road: int, from: float, to: float, y := 0.0, half := -1.0, offset := 0.0, cobbles := -1.0, line := false) -> void:
	var out := batch("road")
	var count := maxi(1, ceili((to - from) / 1.5))
	var row := func(i: int) -> Array:
		var s := lerpf(from, to, float(i) / count)
		var w := route.half_width(road, s) if half < 0.0 else half
		var pave := cobbles
		if pave < 0.0: pave = 1.0 if route.crr(road, minf(s + 0.01, to - 0.01)) > 0.0 else 0.0
		var dirt := 0.9 if route.muddy_verge(road) else 0.15
		var points := []
		for k in 5:
			var across: float = [-1.0, -0.5, 0.0, 0.5, 1.0][k] * w
			points.append([route.at(road, s, offset + across) + Vector3.UP * y, Vector2(s, across), Color(pave, w / 12.0, dirt, _marking(road, s) if line else 0.0)])
		return points
	var before: Array = row.call(0)
	for i in range(1, count + 1):
		var after: Array = row.call(i)
		for k in 4: _patch(out, before[k], before[k + 1], after[k + 1], after[k])
		before = after

## Paint on the asphalt: 1 = a broken line in the middle; 0.7 = the same and a line along both edges; 0.8 = these
## and an unbroken one in the middle.
func _marking(_road: int, _s: float) -> float: return 1.0

func _patch(out: Batch, a: Array, b: Array, c: Array, d: Array) -> void:
	var normal := (c[0] - a[0] as Vector3).cross(b[0] - d[0]).normalized()
	if normal.y < 0.0: normal = -normal
	var corners := [a, b, c, d]
	for i in ([0, 2, 1, 0, 3, 2] if (b[0] - a[0] as Vector3).cross(c[0] - a[0]).y > 0.0 else [0, 1, 2, 0, 2, 3]):
		out.vertices.append(corners[i][0])
		out.normals.append(normal)
		out.uvs.append(corners[i][1])
		out.colors.append(corners[i][2])

## Asphalt disc under a crossing.
func crossing(centre: Vector2, radius: float, y := -0.018) -> void:
	var out := batch("road")
	var tint := Color(0, 1, 0.1, 0)
	for i in 24:
		var a := centre + Vector2.from_angle(TAU * i / 24.0) * radius
		var b := centre + Vector2.from_angle(TAU * (i + 1) / 24.0) * radius
		_patch(out, [Vector3(centre.x, y, centre.y), centre, tint], [Vector3(a.x, y, a.y), a, tint], [Vector3(b.x, y, b.y), b, tint], [Vector3(centre.x, y, centre.y), centre, tint])

## A strip beside the road: verge (height 0) or kerb and pavement.
func verge(road: int, from: float, to: float, inner: float, outer: float, height: float, color: Color, keep_free := 0.0) -> void:
	var out := batch("plain")
	var count := maxi(1, ceili((to - from) / 2.5))
	for i in count:
		var s0 := lerpf(from, to, float(i) / count)
		var s1 := lerpf(from, to, float(i + 1) / count)
		var a := route.at(road, s0, inner)
		var b := route.at(road, s1, inner)
		var c := route.at(road, s1, outer)
		var d := route.at(road, s0, outer)
		if keep_free > 0.0:
			var middle := (a + b + c + d) * 0.25
			if not is_free(Vector2(middle.x, middle.z), keep_free): continue
		var up := Vector3.UP * (height - Path.ROAD_Y)
		out.quad(a + up, b + up, c + up, d + up, Vector3.UP, color.lerp(Color.BLACK, rng.randf() * 0.05))
		if height > 0.03:
			out.quad(a + up, b + up, b, a, a - d, color.darkened(0.12))

func pavement(road: int, from: float, to: float, side: float, width := 2.0, keep_free := 0.0) -> void:
	var edge := route.half_width(road, (from + to) * 0.5)
	verge(road, from, to, side * edge, side * (edge + 0.16), 0.115, Color("a19d92"), keep_free)
	verge(road, from, to, side * (edge + 0.16), side * (edge + width), 0.11, Color("77736b"), keep_free)

# --- under the ground -----------------------------------------------------------

## Tunnel around a road: walls, ceiling, lamps every eight metres (on the same grid of
## stations everywhere, so one tunnel runs on into the next) and a lid against the sun.
## `black` = where the story jumps to the next place: the lamps die out towards it, and
## from there on everything is pitch dark.
func tube(road: int, from: float, to: float, half := 3.9, height := 4.1, lid := true, black := INF) -> void:
	if black < INF:
		var onward := 1.0 if black > route.roads[road].length * 0.5 else -1.0
		_black_hole(road, black, to if onward > 0.0 else from, half, height)
		if onward > 0.0: to = black
		else: from = black
	var out := batch("plain")
	var light := batch("lamps")
	var s := from
	while s < to - 0.01:
		var e := minf(s + 4.0, to)
		var a := frame(road, s, 0.0, -Path.ROAD_Y)
		var b := frame(road, e, 0.0, -Path.ROAD_Y)
		var glow := clampf((absf((s + e) * 0.5 - black) - 1.0) / 17.0, 0.0, 1.0) if black < INF else 1.0
		var shade := Color.WHITE.darkened(0.02 + 0.04 * float(int(s / 4.0) % 2)).darkened(1.0 - glow)
		for side in [-1.0, 1.0]:
			var inward: Vector3 = a.basis.x * -side
			var p: Vector3 = a.origin + a.basis.x * side * half
			var q: Vector3 = b.origin + b.basis.x * side * half
			var up := Vector3.UP
			out.quad(p, q, q + up * 1.15, p + up * 1.15, inward, Color("7d7f7c") * shade)
			out.quad(p + up * 1.15, q + up * 1.15, q + up * 1.45, p + up * 1.45, inward, Color("cedc28") * shade)
			out.quad(p + up * 1.45, q + up * 1.45, q + up * (height - 0.5), p + up * (height - 0.5), inward, Color("b9b6aa") * shade)
			out.quad(p + up * (height - 0.5), q + up * (height - 0.5), q + inward * 0.6 + up * height, p + inward * 0.6 + up * height, inward + Vector3.DOWN, Color("a8a59a") * shade)
			var kerb := maxf(0.3, half - route.half_width(road, s) + 0.08)
			out.quad(p + up * 0.03, q + up * 0.03, q + inward * kerb + up * 0.02, p + inward * kerb + up * 0.02, Vector3.UP, Color("6a6a66").darkened(1.0 - glow))
		var x := a.basis.x * (half - 0.6)
		var w := b.basis.x * (half - 0.6)
		out.quad(a.origin - x + Vector3.UP * height, a.origin + x + Vector3.UP * height, b.origin + w + Vector3.UP * height, b.origin - w + Vector3.UP * height, Vector3.DOWN, Color("93918a") * shade)
		if int(roundf(s / 4.0)) % 2 == 0 and glow > 0.35 and e - s > 2.2: # In the middle of its piece of ceiling: at the edge it would stick out of the mouth.
			for side in [-1.0, 1.0]:
				var spot := frame(road, (s + e) * 0.5, side * (half - 1.1), height - 0.09)
				light.block(Transform3D(spot.basis, spot.origin), Vector3(0.28, 0.07, 1.9), Color("fff3cf").darkened(1.0 - glow))
		s = e
	if not lid: return
	var middle := frame(road, (from + to) * 0.5, 0.0, height + 0.3)
	var cover := MeshInstance3D.new()
	cover.name = "TunnelShade"
	var box := BoxMesh.new()
	box.size = Vector3(half * 2.0 + 30.0, 0.4, to - from - 2.0)
	cover.mesh = box
	cover.transform = middle
	cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(cover)

## Fills the tunnel from wall to wall, and leaves nothing to see for a camera inside it.
func _black_hole(road: int, s: float, end: float, half: float, height: float) -> void:
	var out := batch("void")
	var back := -signf(end - s) * route.direction(road, s)
	var a := frame(road, s, 0.0, -0.4)
	var b := frame(road, end, 0.0, -0.4)
	var x := a.basis.x * (half + 0.3)
	var up := Vector3.UP * (height + 0.8)
	out.quad(a.origin - x, a.origin + x, a.origin + x + up, a.origin - x + up, back, Color.BLACK)
	out.quad(b.origin - x, b.origin + x, b.origin + x + up, b.origin - x + up, back, Color.BLACK)
	for side in [-1.0, 1.0]: out.quad(a.origin + x * side, b.origin + x * side, b.origin + x * side + up, a.origin + x * side + up, -x * side, Color.BLACK)
	var floor_up := Vector3.UP * (0.43 + Path.ROAD_Y)
	out.quad(a.origin - x + floor_up, a.origin + x + floor_up, b.origin + x + floor_up, b.origin - x + floor_up, Vector3.UP, Color.BLACK)
	out.quad(a.origin - x + up, a.origin + x + up, b.origin + x + up, b.origin - x + up, Vector3.DOWN, Color.BLACK)
	# This box is a little wider than the tunnel. Seen from inside, nothing shows past its edges.
	var base := a.origin + Vector3.UP * (0.4 - Path.ROAD_Y)
	half -= 0.01
	height -= 0.01
	for side in [-1.0, 1.0]:
		var z: Vector3 = a.basis.x * side
		out.quad(base + z * half, base + z * (half + 0.4), base + z * (half + 0.4) + Vector3.UP * (height + 0.5), base + z * half + Vector3.UP * (height + 0.5), -back, Color.BLACK)
		out.triangle(base + z * half + Vector3.UP * (height - 0.5), base + z * half + Vector3.UP * height, base + z * (half - 0.6) + Vector3.UP * height, -back, Color.BLACK)
	out.quad(base - a.basis.x * half + Vector3.UP * height, base + a.basis.x * half + Vector3.UP * height, base + a.basis.x * half + Vector3.UP * (height + 0.5), base - a.basis.x * half + Vector3.UP * (height + 0.5), -back, Color.BLACK)

## Railway on a dike with a brick wall. `pose` stands at its foot, +z towards the riders;
## `mouths` are the places along x where roads go under it.
func railway(pose: Transform3D, mouths: Array, left: float, right: float, train: Color, deep := 48.0) -> void:
	const TALL := 7.4
	const HALF := 3.9
	const TOP := 4.1
	var wall := batch("facades")
	var out := batch("plain")
	var brick := cell(GABLE, Rect2(0.04, 0.04, 0.9, 0.9))
	var z := pose.basis.z
	var piece := func(x0: float, x1: float, y0: float, y1: float) -> void:
		var count := maxi(1, roundi((x1 - x0) / 7.0))
		for i in count:
			var a := pose * Vector3(lerpf(x0, x1, float(i) / count), y0, 0)
			var b := pose * Vector3(lerpf(x0, x1, float(i + 1) / count), y0, 0)
			wall.quad(a, b, b + Vector3.UP * (y1 - y0), a + Vector3.UP * (y1 - y0), z, Color(0.86, 0.82, 0.80), brick)
	var x := left
	var sorted := mouths.duplicate()
	sorted.sort()
	for mouth in sorted:
		piece.call(x, mouth - HALF, -1.0, TALL)
		piece.call(mouth - HALF, mouth + HALF, TOP, TALL)
		for side in [-1.0, 1.0]:
			out.block(pose * Transform3D(Basis.IDENTITY, Vector3(mouth + side * (HALF + 0.3), 0, 0.05)), Vector3(0.6, TOP + 0.45, 0.5), Color("c9c3b2"))
			out.quad(pose * Vector3(mouth + side * HALF, TOP - 0.5, 0.02), pose * Vector3(mouth + side * (HALF - 0.6), TOP, 0.02), pose * Vector3(mouth + side * HALF, TOP, 0.02), pose * Vector3(mouth + side * HALF, TOP, 0.02), z, Color("c9c3b2"))
		out.block(pose * Transform3D(Basis.IDENTITY, Vector3(mouth, TOP, 0.05)), Vector3(HALF * 2.0 + 1.2, 0.55, 0.5), Color("c9c3b2"))
		x = mouth + HALF
	piece.call(x, right, -1.0, TALL)
	for side in [left, right]: # Ends that slope down into the grass.
		var e := 14.0 * signf(side)
		out.triangle(pose * Vector3(side, TALL, 0), pose * Vector3(side, -1, 0), pose * Vector3(side + e, -1, 0), z, Color("6f8a45"))
		out.quad(pose * Vector3(side, TALL, 0), pose * Vector3(side, TALL, -deep), pose * Vector3(side + e, -1, -deep), pose * Vector3(side + e, -1, 0), pose.basis.x * e + Vector3.UP * 8.0, Color("5b7a38"))
	out.block(pose * Transform3D(Basis.IDENTITY, Vector3((left + right) * 0.5, TALL, 0.0)), Vector3(right - left, 0.25, 0.7), Color("b7b2a4"))
	out.quad(pose * Vector3(left, TALL, 0), pose * Vector3(right, TALL, 0), pose * Vector3(right, TALL, -deep), pose * Vector3(left, TALL, -deep), Vector3.UP, Color("6d6a58"))
	out.quad(pose * Vector3(left, TALL, -deep), pose * Vector3(right, TALL, -deep), pose * Vector3(right, -1, -deep - 12.0), pose * Vector3(left, -1, -deep - 12.0), -z + Vector3.UP, Color("5b7a38"))
	for i in int((right - left) / 3.0) + 1:
		var foot := pose * Vector3(left + i * 3.0, TALL + 0.25, 0.0)
		if foot.distance_to(pose * Vector3(right, TALL, 0)) > 0.0: out.bar(foot, foot + Vector3.UP * 1.0, 0.06, Color("50606a"))
	for y in [0.75, 1.25]: out.bar(pose * Vector3(left, TALL + y, 0), pose * Vector3(right, TALL + y, 0), 0.05, Color("50606a"))
	for i in int((right - left) / 32.0) + 1: # Overhead line.
		var mast := pose * Vector3(left + 8.0 + i * 32.0, TALL, -7.5)
		if left + 8.0 + i * 32.0 > right: break
		out.bar(mast, mast + Vector3.UP * 7.0, 0.22, Color("70787a"))
		out.bar(mast + Vector3.UP * 6.4, mast + Vector3.UP * 6.4 + z * 4.6, 0.1, Color("70787a"))
	out.bar(pose * Vector3(left, TALL + 5.6, -3.6), pose * Vector3(right, TALL + 5.6, -3.6), 0.03, Color("2f3436"))
	for i in 5:
		var car := pose * Transform3D(Basis.IDENTITY, Vector3(lerpf(left, right, 0.5) - 52.0 + i * 24.6, TALL + 0.55, -3.6))
		out.block(car, Vector3(24.0, 1.30, 2.8), Color("d7dade"))
		out.block(Transform3D(car.basis, car.origin + Vector3.UP * 1.30), Vector3(23.9, 0.90, 2.76), Color("29333c"))
		out.block(Transform3D(car.basis, car.origin + Vector3.UP * 2.20), Vector3(24.0, 0.80, 2.8), train)
		for door in [-7.0, 7.0]: out.block(car * Transform3D(Basis.IDENTITY, Vector3(door, 0.05, 1.41)), Vector3(1.5, 2.2, 0.04), Color("e8b21c"))

# --- buildings --------------------------------------------------------------

## facades.png holds 4 x 5 cells of 7.5 m; row 3: gable brick, tiles, slate, mill; row 4: more shops.
static func cell(index: int, trim := Rect2(0, 0, 1, 1)) -> Rect2:
	const SIZE := Vector2(0.25, 0.2)
	return Rect2((Vector2(index % 4, index / 4) + trim.position) * SIZE + Vector2(0.0008, 0.0008), trim.size * SIZE - Vector2(0.0016, 0.0016))

const GABLE := 12
const TILES := 13
const SLATE := 14
const MILL := 15
const SHOPS: Array[int] = [7, 8, 10, 11, 16, 17, 18, 19] ## Baker, pub, bicycles, chips, butcher, tobacconist, hairdresser, chemist.
const HOMES: Array[int] = [0, 1, 2, 3, 4, 5, 6, 9]
const PLOT_M := 4.2 ## No house is narrower, so that two neighbours never share a plot.

## Who lives on a plot along the street: a shop, 0 .. shops - 1, or below zero a house without one, -1 .. -homes.
## It follows from the place alone, for the houses are built in pieces and in any order. From one house to the next
## the plot counts on by one, two or three, and then neighbours are never the same. Of every eight plots
## share * 8 hold a shop, and every kind of shop has its turn before one comes back.
static func tenant(plot: int, share: float, shops: int, homes: int, start := 0) -> int:
	var block := floori(plot / 8.0)
	var mine := posmod(plot, 8)
	var first := posmod(hash([block, start]), 8)
	var open := false
	var before := 0
	for k in roundi(share * 8.0):
		var place := (first + k * 3) % 8
		if place == mine: open = true
		elif place < mine: before += 1
	if open: return posmod((block * roundi(share * 8.0) + before) * 5 + start, shops)
	return -1 - posmod(plot * 3 + block + start, homes)

## The same for a house in the middle of `s` metres along a road. Written down for the tests.
func neighbour(road: int, s: float, side: float, share: float, shops: int, homes: int) -> int:
	var kind := tenant(floori(s / PLOT_M), share, shops, homes, road * 7 + (3 if side > 0.0 else 0))
	var street := Vector2i(road, 1 if side > 0.0 else -1)
	if not residents.has(street): residents[street] = []
	residents[street].append([s, kind])
	return kind

## Terraced house; `place` = middle of its front on the pavement, +z towards the street.
func house(place: Transform3D, width: float, floors: int, front: int, depth := 9.0) -> void:
	_houses.append([place.affine_inverse(), width * 0.5, depth])
	var out := batch("facades")
	var tint := Color.WHITE.darkened(rng.randf() * 0.16)
	var x := place.basis.x * width * 0.5
	var z := place.basis.z
	var o := place.origin
	var base := 6.6 + rng.randf_range(-0.25, 0.35)
	var eave := base + (floors - 2) * 3.0
	var up := Vector3.UP
	out.quad(o - x, o + x, o + x + up * base, o - x + up * base, z, tint, cell(front))
	for extra in floors - 2:
		var y := base + extra * 3.0
		out.quad(o - x + up * y, o + x + up * y, o + x + up * (y + 3.0), o - x + up * (y + 3.0), z, tint, cell(front, Rect2(0, 0.03, 1, 0.45)))
	var back := o - z * depth
	out.quad(back + x, back - x, back - x + up * eave, back + x + up * eave, -z, tint, cell(GABLE))
	var ridge := o - z * depth * 0.5 + up * (eave + depth * 0.36)
	for side in [-1.0, 1.0]:
		var e: Vector3 = x * side
		out.quad(o + e, back + e, back + e + up * eave, o + e + up * eave, e, tint, cell(GABLE))
		out.triangle(o + e + up * eave, back + e + up * eave, ridge + e, e, tint, [cell(GABLE).position, cell(GABLE).end, cell(GABLE).get_center()])
	var roof := cell(SLATE if rng.randf() < 0.4 else TILES, Rect2(0, 0, 1, 0.75))
	var over := z * 0.28 - up * 0.10
	out.quad(o - x + up * eave + over, o + x + up * eave + over, ridge + x, ridge - x, z + up, tint, roof)
	out.quad(back + x + up * eave - over - up * 0.2, back - x + up * eave - over - up * 0.2, ridge - x, ridge + x, up - z, tint, roof)
	var stack := Transform3D(place.basis, ridge + x * (0.78 if rng.randf() < 0.5 else -0.78) - up * 0.7)
	out.block(stack, Vector3(0.55, 1.9, 0.9), tint, cell(GABLE, Rect2(0, 0, 0.12, 0.2)))
	var plain := batch("plain")
	plain.block(Transform3D(stack.basis, stack.origin + up * 1.9), Vector3(0.68, 0.10, 1.02), Color("77716a"))
	if rng.randf() < 0.35: # dormer
		var dormer := Transform3D(place.basis, o - z * 1.7 + up * (eave + 0.55))
		out.block(dormer, Vector3(1.5, 1.35, 1.7), tint, cell(front, Rect2(0.13, 0.16, 0.24, 0.24)))
		plain.block(Transform3D(place.basis, dormer.origin + up * 1.35), Vector3(1.7, 0.10, 2.0), Color("4c4f55"))

## A row of houses along a road, `offset` metres from its middle.
func terrace_row(road: int, from: float, to: float, side: float, offset: float, floors := 2, shops := 0.0, gap := 0.0, depth := 9.0) -> void:
	var s := from
	while s < to - 4.4:
		var width := minf(rng.randf_range(5.2, 7.0), to - s)
		var d := route.direction(road, s + width * 0.5)
		var p := route.at(road, s + width * 0.5, side * offset)
		p.y -= Path.ROAD_Y
		var z: Vector3 = route.right(road, s + width * 0.5) * -side
		s += width + (gap if rng.randf() < 0.5 else 0.0)
		var ok := true
		for corner in [p - d * width * 0.5, p + d * width * 0.5, p - z * depth - d * width * 0.5, p - z * depth + d * width * 0.5]:
			ok = ok and is_free(Vector2(corner.x, corner.z), 6.0 if offset > 8.0 else offset - 0.8)
		if not ok: continue
		var who := neighbour(road, s - width * 0.5, side, shops, SHOPS.size(), HOMES.size())
		var front := SHOPS[who] if who >= 0 else HOMES[-1 - who]
		house(Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), p), width, floors + (1 if rng.randf() < 0.22 else 0), front, depth)

## Flat-roofed block (school, flats, mill) with a repeated facade cell.
func big_block(place: Transform3D, size: Vector3, front: int, tint := Color.WHITE, cell_m := 7.5, trim := Rect2(0, 0, 1, 1)) -> void:
	var out := batch("facades")
	var rows := maxi(1, roundi(size.y / (cell_m * trim.size.y)))
	for face in [[Vector3.BACK, size.x, size.z], [Vector3.FORWARD, size.x, size.z], [Vector3.RIGHT, size.z, size.x], [Vector3.LEFT, size.z, size.x]]:
		var z: Vector3 = place.basis * face[0]
		var x := Vector3.UP.cross(z)
		var columns := maxi(1, roundi(face[1] / cell_m))
		for column in columns:
			for level in rows:
				var a: Vector3 = place.origin + z * face[2] * 0.5 + x * (float(column) / columns - 0.5) * face[1] + Vector3.UP * size.y * level / rows
				var dx: Vector3 = x * face[1] / columns
				var dy := Vector3.UP * size.y / rows
				out.quad(a, a + dx, a + dx + dy, a + dy, z, tint, cell(front, trim))
	batch("plain").block(Transform3D(place.basis, place.origin + Vector3.UP * size.y), Vector3(size.x + 0.4, 0.45, size.z + 0.4), Color("8b877e"))

# --- street furniture -------------------------------------------------------

## Metal crowd barrier, 2.4 m, front towards +z.
func _barrier() -> ArrayMesh:
	if barrier_mesh != null: return barrier_mesh
	var out := Batch.new()
	var steel := Color("aab2b6")
	for y in [0.18, 1.06]: out.bar(Vector3(-1.17, y, 0), Vector3(1.17, y, 0), 0.042, steel)
	for x in [-1.17, 1.17]: out.bar(Vector3(x, 0.0, 0), Vector3(x, 1.06, 0), 0.042, steel)
	for i in 11:
		var x := -0.98 + i * 0.196
		for facing in [Vector3.BACK, Vector3.FORWARD]:
			out.quad(Vector3(x - 0.009, 0.18, 0), Vector3(x + 0.009, 0.18, 0), Vector3(x + 0.009, 1.06, 0), Vector3(x - 0.009, 1.06, 0), facing, steel)
	for x in [-0.95, 0.95]: out.bar(Vector3(x, 0.02, -0.28), Vector3(x, 0.02, 0.28), 0.04, steel)
	barrier_mesh = out.mesh(null, paint("plain"))
	return barrier_mesh

## sponsors.jpg: the artwork of the boards in the stadiums (make_sponsors.py), 3 : 1.
const SPONSORS := ["velodrome", "velodrome_light", "velodrome_red", "wielerpraat", "peloton", "euromax", "tour", "sjampanje",
	"sjampanje_light", "stef", "stef_light", "frites", "coffee", "ville", "region"]
static func sponsor_uv(who: String) -> Rect2:
	var index := SPONSORS.find(who)
	return Rect2((index % 2) * 0.5 + 0.0012, (index / 2) * 0.125 + 0.0009, 0.4976, 0.1232)

## A board of any width, standing on `low` (the middle of its lower edge), facing z.
func sponsor(low: Vector3, z: Vector3, width: float, who: String) -> void:
	var x := Vector3.UP.cross(z).normalized() * width * 0.5
	var up := Vector3.UP * width / 3.0
	batch("sponsors").quad(low - x, low + x, low + x + up, low - x + up, z, Color.WHITE, sponsor_uv(who))

## boards.png: 8-15 hand-made signs. The first eight were lettered boards; sponsors.jpg replaces them.
static func board_uv(index: int) -> Rect2:
	return Rect2((index % 2) * 0.5 + 0.001, (index / 2) * 0.125 + 0.001, 0.498, 0.123)

## Barriers beside the road, some with a board. Skips units that would block another road.
func barriers(road: int, from: float, to: float, side: float, gap := 0.35, boards := 0.7) -> void:
	var poses: Array[Transform3D] = []
	var s := from + 1.2
	var index := rng.randi_range(0, sponsors.size() - 1)
	while s < to - 1.0:
		var lateral := side * (route.half_width(road, s) + gap)
		var p := route.at(road, s, lateral)
		var z: Vector3 = route.right(road, s) * -side
		if is_free(Vector2(p.x, p.z), route.half_width(road, s) + gap - 0.25):
			var pose := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), p)
			poses.append(pose)
			if rng.randf() < boards:
				sponsor(p + z * 0.045 + Vector3.UP * 0.25, z, 2.36, sponsors[index])
				if rng.randf() < 0.3: index = rng.randi_range(0, sponsors.size() - 1)
		s += 2.4
	scatter(_barrier(), poses, "Barriers", 120.0)

func scatter(mesh: Mesh, poses: Array[Transform3D], label: String, view := VIEW_M, shadows := false) -> void:
	if poses.is_empty(): return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = poses.size()
	var middle := Vector3.ZERO
	for pose in poses: middle += pose.origin
	middle /= poses.size()
	for i in poses.size(): many.set_instance_transform(i, Transform3D(poses[i].basis, poses[i].origin - middle))
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = many
	node.position = middle
	node.visibility_range_end = view
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func lamp(place: Transform3D) -> void:
	var out := batch("plain")
	var o := place.origin
	out.bar(o, o + Vector3.UP * 6.4, 0.11, Color("4d5a58"))
	out.bar(o + Vector3.UP * 6.35, o + Vector3.UP * 6.75 + place.basis.z * 1.5, 0.08, Color("4d5a58"))
	out.block(Transform3D(place.basis, o + Vector3.UP * 6.66 + place.basis.z * 1.7), Vector3(0.24, 0.12, 0.7), Color("d6d8cf"))

func hedge(road: int, from: float, to: float, lateral: float, width := 0.75, height := 0.78) -> void:
	var out := batch("hedge")
	var count := maxi(1, roundi((to - from) / 1.4))
	for i in count:
		var s := lerpf(from, to, (i + 0.5) / count)
		var pose := frame(road, s, lateral, -Path.ROAD_Y)
		var turn := Basis(pose.basis.z, Vector3.UP, -pose.basis.x) # long side along the road
		out.block(Transform3D(turn, pose.origin), Vector3((to - from) / count + 0.03, height + rng.randf_range(-0.03, 0.03), width), Color.WHITE.darkened(rng.randf_range(0.02, 0.2)), Rect2(0.10, 0.60, 0.30, 0.26))

# --- banners ----------------------------------------------------------------

static func winner_uv(index: int) -> Rect2:
	return Rect2((index % 2) * 0.5 + 0.0006, (index / 2) / 16.0 + 0.0006, 0.4988, 0.0613)

## Two posts with a cloth between them, turned towards approaching riders.
func banner(road: int, s: float, lateral: float, key: String, uv: Rect2, size := Vector2(6.0, 0.75), height := 2.5, angle := 42.0) -> void:
	var pose := frame(road, s, lateral, -Path.ROAD_Y)
	var z := (-pose.basis.z).rotated(Vector3.UP, deg_to_rad(angle) * -signf(lateral))
	var x := Vector3.UP.cross(z)
	# In a narrow street: closer to the kerb first, then turned further along the houses.
	var kerb: float = route.half_width(road, s) + 0.35
	var turned := angle
	while _in_a_house(pose.origin, x * size.x * 0.5) and turned < 84.0:
		var reach := absf(lateral)
		while reach > kerb and _in_a_house(pose.origin, x * size.x * 0.5):
			reach -= 0.2
			if reach - size.x * 0.5 * cos(deg_to_rad(turned)) < kerb: break
			pose = frame(road, s, reach * signf(lateral), -Path.ROAD_Y)
		if not _in_a_house(pose.origin, x * size.x * 0.5): break
		turned += 4.0
		pose = frame(road, s, lateral, -Path.ROAD_Y)
		z = (-pose.basis.z).rotated(Vector3.UP, deg_to_rad(turned) * -signf(lateral))
		x = Vector3.UP.cross(z)
	hang(pose.origin - x * size.x * 0.5, pose.origin + x * size.x * 0.5, z, key, uv, size.y, height)
	for end in [-0.5, 0.5]:
		var foot: Vector3 = pose.origin + x * size.x * end
		batch("plain").bar(foot, foot + Vector3.UP * (height + size.y + 0.15), 0.07, Color("5c5f60"))

## Does a cloth from middle - half to middle + half touch a house, or nearly so?
func _in_a_house(middle: Vector3, half: Vector3) -> bool:
	const CLEAR := 0.2
	for item in _houses:
		var own: Transform3D = item[0]
		if (own * middle).length() > 30.0: continue
		for i in 13:
			var p := own * (middle + half * (i / 6.0 - 1.0))
			if absf(p.x) < item[1] + CLEAR and p.z < CLEAR and p.z > -item[2] - CLEAR: return true
	return false

## Slightly sagging cloth between two points; readable from both sides.
func hang(a: Vector3, b: Vector3, z: Vector3, key: String, uv: Rect2, tall: float, height: float, sag := 0.05) -> void:
	var out := batch(key)
	for i in 6:
		var u0 := i / 6.0
		var u1 := (i + 1) / 6.0
		var p := a.lerp(b, u0) + Vector3.UP * (height - sag * 4.0 * u0 * (1.0 - u0))
		var q := a.lerp(b, u1) + Vector3.UP * (height - sag * 4.0 * u1 * (1.0 - u1))
		var top := Vector3.UP * tall
		out.quad(p + z * 0.01, q + z * 0.01, q + top + z * 0.01, p + top + z * 0.01, z, Color.WHITE, Rect2(uv.position.x + uv.size.x * u0, uv.position.y, uv.size.x / 6.0, uv.size.y))
		out.quad(q - z * 0.01, p - z * 0.01, p + top - z * 0.01, q + top - z * 0.01, -z, Color.WHITE, Rect2(uv.position.x + uv.size.x * (1.0 - u1), uv.position.y, uv.size.x / 6.0, uv.size.y))

## Cloth across the whole street, on ropes between two masts.
func overhead(road: int, s: float, key: String, uv: Rect2, width := 7.4, reach := 5.6) -> void:
	var pose := frame(road, s, 0.0)
	var x := -pose.basis.x # reads from left to right for an approaching rider
	var tall := width * uv.size.y / uv.size.x * (1.0 if key != "arches" else 0.5)
	if key == "winners": tall = width / 8.0
	var height := 5.0
	hang(pose.origin - x * width * 0.5, pose.origin + x * width * 0.5, -pose.basis.z, key, uv, tall, height, 0.12)
	var out := batch("plain")
	for side in [-1.0, 1.0]:
		var foot: Vector3 = pose.origin + x * reach * side
		foot.y -= Path.ROAD_Y
		out.bar(foot, foot + Vector3.UP * 6.5, 0.12, Color("4d5a58"))
		for y in [height, height + tall]:
			out.bar(foot + Vector3.UP * (y + 0.2), pose.origin + x * width * 0.5 * side + Vector3.UP * y, 0.02, Color("d8d6cc"))

static func arch_uv(row: int) -> Rect2: return Rect2(0.0008, row * 0.125 + 0.0008, 0.9984, 0.1234)

## Inflatable-style arch over the road; row and leg index arches.png.
func arch(road: int, s: float, row: int, leg: int, span := 0.0, pennant := false, art := "arches") -> void:
	var pose := frame(road, s, 0.0)
	var out := batch(art)
	var half := (span if span > 0.0 else route.half_width(road, s)) + 0.75
	var x := pose.basis.x
	var z := pose.basis.z
	var leg_uv := Rect2(leg * 0.25 + 0.004, 0.878, 0.115, 0.12)
	for side in [-1.0, 1.0]:
		var foot: Vector3 = pose.origin + x * side * half
		foot.y = route.at(road, s, side * half).y
		for level in 3:
			out.block(Transform3D(pose.basis, foot + Vector3.UP * level * 1.62), Vector3(0.95, 1.62, 0.6), Color.WHITE, leg_uv)
	var tall := (half * 2.0 + 0.95) / 8.0
	var low := pose.origin + Vector3.UP * 4.75
	var end := x * (half + 0.475)
	out.quad(low + end - z * 0.31, low - end - z * 0.31, low - end - z * 0.31 + Vector3.UP * tall, low + end - z * 0.31 + Vector3.UP * tall, -z, Color.WHITE, arch_uv(row))
	out.quad(low - end + z * 0.31, low + end + z * 0.31, low + end + z * 0.31 + Vector3.UP * tall, low - end + z * 0.31 + Vector3.UP * tall, z, Color.WHITE, arch_uv(row))
	out.quad(low - end - z * 0.31, low + end - z * 0.31, low + end + z * 0.31, low - end + z * 0.31, Vector3.DOWN, Color.WHITE, Rect2(leg * 0.25 + 0.05, 0.94, 0.01, 0.01))
	out.quad(low - end - z * 0.31 + Vector3.UP * tall, low + end - z * 0.31 + Vector3.UP * tall, low + end + z * 0.31 + Vector3.UP * tall, low - end + z * 0.31 + Vector3.UP * tall, Vector3.UP, Color.WHITE, Rect2(leg * 0.25 + 0.05, 0.94, 0.01, 0.01))
	if pennant:
		var red := batch("plain")
		for facing in [-z, z]:
			red.triangle(low - x * 0.55, low + x * 0.55, low + Vector3.DOWN * 1.0, facing, Color("d21f2c"))

func flag(place: Vector3, country: String, height := 3.4, size := 1.5) -> void:
	batch("plain").bar(place, place + Vector3.UP * height, 0.035, Color("d4d8cf"))
	var key := "flag_" + country
	if not materials.has(key):
		var path := "res://assets/flags/%s.png" % country
		if not ResourceLoader.exists(path): return
		var cloth := ShaderMaterial.new()
		cloth.shader = preload("res://venues/roubaix/tour/tour_flag.gdshader")
		cloth.set_shader_parameter("cloth", load(path))
		materials[key] = cloth
	if flag_cloth == null:
		flag_cloth = PlaneMesh.new()
		flag_cloth.orientation = PlaneMesh.FACE_Z
		flag_cloth.size = Vector2(1.0, 0.66)
		flag_cloth.center_offset = Vector3(0.5, -0.33, 0)
		flag_cloth.subdivide_width = 6
	var node := MeshInstance3D.new()
	node.name = "Flag"
	node.mesh = flag_cloth
	node.material_override = materials[key]
	node.position = place + Vector3.UP * height
	node.scale = Vector3.ONE * size
	node.rotation.y = rng.randf_range(-0.7, 0.7)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 130.0
	add_child(node)

# --- trees ------------------------------------------------------------------

## kinds: plane (avenue), poplar, forest, bush. Three shapes of each.
func tree_mesh(kind: String, variant: int) -> ArrayMesh:
	var key := "%s%d" % [kind, variant]
	if tree_meshes.has(key): return tree_meshes[key]
	var r := RandomNumberGenerator.new()
	r.seed = hash(key)
	var wood := Batch.new()
	var leaves := Batch.new()
	var bark: Color = {"plane": Color("8d8570"), "poplar": Color("6d6658"), "forest": Color("6b6457"), "bush": Color("5f5546")}[kind]
	var shape: Dictionary = {
		"plane": {"trunk": 3.6, "radius": 0.30, "centre": Vector3(0, 8.3, 0), "reach": Vector3(4.4, 3.5, 4.4), "cards": 44, "size": 3.0, "limbs": 7},
		"poplar": {"trunk": 5.0, "radius": 0.24, "centre": Vector3(0, 9.6, 0), "reach": Vector3(1.0, 7.6, 1.0), "cards": 34, "size": 2.5, "limbs": 3},
		"forest": {"trunk": 8.6, "radius": 0.19, "centre": Vector3(0, 11.6, 0), "reach": Vector3(2.8, 3.4, 2.8), "cards": 20, "size": 3.4, "limbs": 5},
		"bush": {"trunk": 0.5, "radius": 0.08, "centre": Vector3(0, 1.2, 0), "reach": Vector3(1.0, 0.7, 1.0), "cards": 9, "size": 1.7, "limbs": 0}}[kind]
	var lean := Vector3(r.randf_range(-0.3, 0.3), 0, r.randf_range(-0.3, 0.3))
	var top: Vector3 = lean + Vector3.UP * shape.trunk
	_limb(wood, Vector3(0, -0.1, 0), top * 0.5, shape.radius * 1.2, shape.radius * 0.95, bark.darkened(0.08))
	_limb(wood, top * 0.5, top, shape.radius * 0.95, shape.radius * 0.75, bark)
	for i in int(shape.limbs):
		var angle := TAU * (i + r.randf_range(-0.3, 0.3)) / float(shape.limbs)
		var out_to: Vector3 = shape.centre + Vector3(cos(angle), r.randf_range(-0.35, 0.5), sin(angle)) * shape.reach * 0.72
		var knee := top.lerp(out_to, 0.45) + Vector3.UP * 0.5
		_limb(wood, top - Vector3.UP * r.randf() * 0.6, knee, shape.radius * 0.5, shape.radius * 0.34, bark.lightened(0.05))
		_limb(wood, knee, out_to, shape.radius * 0.34, shape.radius * 0.10, bark.lightened(0.08))
	var quarter: int = {"plane": 0 if variant < 2 else 1, "poplar": 2, "forest": 3 if variant > 0 else 0, "bush": 2}[kind]
	var uv := Rect2((quarter % 2) * 0.5, (quarter / 2) * 0.5, 0.5, 0.5)
	for i in int(shape.cards):
		var direction := Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
		var spread := pow(r.randf(), 0.45)
		var p: Vector3 = shape.centre + direction * shape.reach * spread
		var x := Vector3(r.randfn(), r.randfn() * 0.6, r.randfn()).normalized()
		var y := x.cross(Vector3(r.randfn(), r.randfn(), r.randfn())).normalized()
		var size: float = shape.size * r.randf_range(0.8, 1.15) * 0.5
		var first := leaves.normals.size()
		var light := clampf(0.74 + 0.30 * direction.y * spread + r.randf_range(-0.07, 0.07), 0.45, 1.1)
		leaves.quad(p - x * size - y * size, p + x * size - y * size, p + x * size + y * size, p - x * size + y * size, direction, Color(light, light, light * 0.95), uv)
		# Rounded shading: light the card as part of the crown, not as a flat plate.
		for k in range(first, leaves.normals.size()): leaves.normals[k] = (direction + Vector3.UP * 0.45).normalized()
	var mesh := wood.mesh(null, paint("plain"))
	leaves.mesh(mesh, paint("leaves"))
	tree_meshes[key] = mesh
	return mesh

func _limb(out: Batch, a: Vector3, b: Vector3, ra: float, rb: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.8 else Vector3.UP).normalized()
	for k in 6:
		var n0 := u.rotated(axis, TAU * k / 6.0)
		var n1 := u.rotated(axis, TAU * (k + 1) / 6.0)
		var first := out.normals.size()
		out.quad(a + n0 * ra, a + n1 * ra, b + n1 * rb, b + n0 * rb, n0 + n1, color)
		for i in range(first, out.normals.size()):
			var p: Vector3 = out.vertices[i]
			out.normals[i] = (p - a - axis * (p - a).dot(axis)).normalized()

func trees(kind: String, places: Array[Vector3], view := VIEW_M, shadows := false) -> void:
	var groups := [[], [], []]
	for p in places:
		var size := rng.randf_range(0.86, 1.14)
		groups[rng.randi_range(0, 2)].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.92, 1.1), size)), p))
	for i in 3:
		var poses: Array[Transform3D] = []
		poses.assign(groups[i])
		scatter(tree_mesh(kind, i), poses, "Trees " + kind, view, shadows)

# --- people -----------------------------------------------------------------

## Spectators beside the road. `lead` = distance of the first row from the road edge.
func people(road: int, from: float, to: float, side: float, lead: float, rows: int, per_m: float, rail := false, y := 0.0) -> void:
	var group := _public
	for row in rows:
		var s := from + rng.randf()
		while s < to:
			var chance := 1.0 - pow(1.0 - density, 1.6 - row * 0.25)
			var step := rng.randf_range(0.75, 1.3) / per_m
			s += step
			if rng.randf() > chance: continue
			var edge := route.half_width(road, s)
			var lateral := side * (edge + lead + row * 0.62 + rng.randf_range(-0.12, 0.18))
			var p := route.at(road, s, lateral)
			if not is_free(Vector2(p.x, p.z), minf(edge + lead - 0.35, 4.2)): continue
			if reserved.any(func(spot: Vector2) -> bool: return spot.distance_squared_to(p2(p)) < 2.6): continue
			p.y += y
			var facing := (route.right(road, s) * -side - route.direction(road, s) * rng.randf_range(0.0, 0.9)).normalized()
			_person(group, p, facing, rail and row == 0)

func _person(group: Dictionary, p: Vector3, facing: Vector3, rail := false) -> void:
	var variants: Array = Crowd.RAIL if rail else Crowd.STANDING
	# A few poses per place keep the number of draw calls down.
	var region := absi(floori(p.x / 16.0) * 3 + floori(p.z / 16.0) * 5)
	var variant: String = variants[(region + rng.randi_range(0, 2) * 3) % variants.size()]
	if not rail and rng.randf() < 0.26: variant = "stand_m_cheer" if region % 2 else "stand_m_clap"
	Crowd.add_to_group(group, variant, Transform3D(Basis(Vector3.UP.cross(facing), Vector3.UP, facing), p), crowd.random_look(rng))

## `inside` = under a roof or in the hot tub: these people do not dress for the weather.
func _emit(group: Dictionary, inside := false) -> void:
	if group.is_empty(): return
	crowd.outdoors = not inside
	crowd.emit_cells(self, group, "TourPublic", SIMPLE_LODS if simple else CROWD_LODS, 16.0)
	crowd.outdoors = true

# --- signs and figures -----------------------------------------------------------

## Board with lines of text: [text, height, size, font, colour].
func _panel(pose: Transform3D, size: Vector2, back: Color, lines: Array) -> void:
	var out := batch("plain")
	out.block(Transform3D(pose.basis, pose.origin), Vector3(size.x, size.y, 0.08), back)
	for line in lines:
		var label := Label3D.new()
		label.text = line[0]
		label.font = load(line[3] if line.size() > 3 else "res://assets/fonts/Saira-BlackItalic.ttf")
		# Whatever is written on it stays on it.
		var wide: float = label.font.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, line[2]).x * 0.005
		label.font_size = mini(line[2], int(line[2] * size.x * 0.92 / maxf(wide, 0.01)))
		label.pixel_size = 0.005
		label.outline_size = 0
		label.modulate = line[4] if line.size() > 4 else Color.WHITE
		label.double_sided = false
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.transform = Transform3D(pose.basis, pose * Vector3(0, line[1], 0.05))
		label.visibility_range_end = 150.0
		add_child(label)

## Models of build_landmarks.py: colour per vertex and glass.
func dress_model(model: Node3D, view: float, shadows := false) -> void:
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = paint("glass" if String(part.name).begins_with("Glass") else "plain")
		part.visibility_range_end = view
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func landmark(file: String, place: Transform3D, view: float, shadows := false) -> Node3D:
	var model := (load(ART + file) as PackedScene).instantiate() as Node3D
	model.name = file.get_basename().capitalize()
	model.transform = place
	dress_model(model, view, shadows)
	add_child(model)
	return model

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
	for part in model.find_children("*", "MeshInstance3D", true, false):
		if not WRAPS.has(String(part.name)): continue
		_wrapped.append(part)
		_wrap(part)
	return holder

## Everybody along these roads in the clothes for "", "rain" or "snow".
func dress(weather: String) -> void:
	if weather == crowd.wear: return
	crowd.dress(self, weather)
	for person in _wrapped: _wrap(person)

## The named figures come in summer clothes. For bad weather they get long sleeves and
## trousers, with a poncho over it or a hat and a scarf.
func _wrap(person: MeshInstance3D) -> void:
	var look: Dictionary = WRAPS[String(person.name)]
	for part in person.get_children():
		if part.has_meta("wrap"): part.free()
	var bad := crowd.wear != ""
	for i in person.mesh.get_surface_count():
		var paint := person.mesh.surface_get_material(i) as BaseMaterial3D
		var override: Material = null
		if not bad or not look.has("sleeves"): pass
		elif paint.resource_name == "skin":
			override = ShaderMaterial.new()
			override.shader = preload("figure_wear.gdshader")
			override.set_shader_parameter("skin", paint.albedo_color)
			override.set_shader_parameter("sleeves", Color(look.sleeves))
			override.set_shader_parameter("trousers", Color(look.trousers))
		elif paint.resource_name in ["denim", "denim_cuff"]:
			override = paint.duplicate()
			override.albedo_color = Color(look.trousers)
		person.set_surface_override_material(i, override)
	# Sunglasses in her hair: not under a hat.
	var glasses := person.get_parent().get_node_or_null("ZonnebrilEnHaaraccenten") as Node3D
	if glasses != null: glasses.visible = not bad
	if not bad: return
	for piece in ["poncho", "hood"] if crowd.wear == "rain" else ["scarf", "beanie"]:
		if look.has("hat") and piece in ["hood", "beanie"]: continue
		var cloth := crowd.multimesh(person, crowd.wrap_mesh("wrap_%s_%s" % [look.sex, piece]), [Transform3D.IDENTITY], [[Color.WHITE, Color(0, 0.3, 0, look.accent)]], piece)
		cloth.set_meta("wrap", true)
		cloth.remove_from_group("stadium_people")
		cloth.visibility_range_end = person.visibility_range_end
		if crowd.wear == "rain": cloth.material_override = _plastic()

## A poncho from a petrol station: you can still see what is under it.
func _plastic() -> StandardMaterial3D:
	if _poncho == null:
		_poncho = StandardMaterial3D.new()
		_poncho.albedo_color = Color(0.86, 0.93, 0.98, 0.42)
		_poncho.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_poncho.cull_mode = BaseMaterial3D.CULL_DISABLED
		_poncho.roughness = 0.25
	return _poncho

func _facing_road(road: int, s: float, lateral: float, turn := 0.45) -> Transform3D:
	var pose := frame(road, s, lateral, 0.0)
	var z := (route.right(road, s) * -signf(lateral)).lerp(-pose.basis.z, turn).normalized()
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), pose.origin)

## Somebody with a bidon in his hand, standing on the edge of the road.
func _helper(key: String, scene: PackedScene, road: int, s: float, side: float) -> void:
	var node := _figure(key, scene, _facing_road(road, s, side * (route.half_width(road, s) - 0.15), 0.5), 70.0)
	var bottle := _bottle()
	bottle.position = Vector3(0.42, 1.28, 0.34)
	node.add_child(bottle)
	helpers.append({"road": road, "s": s, "side": side, "node": node, "bottle": bottle, "given": false})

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
