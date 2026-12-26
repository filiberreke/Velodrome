extends "res://venues/gent/gent_tunnel.gd"
## Easter egg in the Vélodrome: the stairs to the cellar, in the middle of the infield, fold
## flat into a ramp. Out between the boxes of the riders and down; in again up the same ramp and
## over the other side of the infield, onto the straight just past the line.
const CROSS_Z := -9.55 ## The gate between two boxes; see infield_layout.gd.
const LEAVE := -25.5 ## Where the roads leave and join the lowest line.
const STAIR := Rect2(-2.275, -4.70, 4.55, 9.40) ## The opening that is always there.
const LONGER := 8.45 ## ... and how far it reaches once the floor has slid away.
const LOW := -3.05
const RAMP_FROM := -5.25
const RAMP_TO := 13.6
const LAST := 58.0
const TREADS := 15
const FENCE_X := 16.81 ## Where the boarding stands beside the straights ...
const GAP := Vector2(-12.75, -8.05) ## ... and from where to where it opens: you cross it in the middle of the bend.

var treads: Array[Node3D] = []
var cleared: Array[Dictionary] = [] ## Everything that stood in the way: {node, visible} or {mesh, index, pose}.
var floors: Array[Dictionary] = []
var end_wall: Node3D
var lamps: Array[OmniLight3D] = []

func build(owner_game: Node3D) -> void:
	game = owner_game
	var path := Ramp.new()
	path.exit_lane = game.LANES[0]
	path.join_lane = game.LANES[0]
	exit_distance = _station(Vector2(-1, LEAVE))
	join_distance = _station(Vector2(1, LEAVE))
	var from: Vector3 = game._at(exit_distance, game.LANES[0])
	var to: Vector3 = game._at(join_distance, game.LANES[0])
	var out_road := Path.Road.new([[Vector2(from.x, from.z), 0], [Vector2(from.x, CROSS_Z), 5.4], [Vector2(0, CROSS_Z), 4.6], [Vector2(0, LAST), 0]])
	var in_road := Path.Road.new([[Vector2(0, LAST), 0], [Vector2(0, CROSS_Z), 4.6], [Vector2(to.x, CROSS_Z), 5.4], [Vector2(to.x, to.z), 0]])
	for road: Path.Road in [out_road, in_road]:
		road.heights.resize(road.points.size())
		for i in road.points.size(): road.heights[i] = _height(road.points[i], from.y)
		_brakes(road)
		path.roads.append(road)
	var top := _where(out_road, STAIR.position.y)
	var deep := _where(out_road, LONGER)
	_mark(out_road, [["ramp", top], ["ramp", deep], ["tunnel", out_road.length]])
	_mark(in_road, [["tunnel", in_road.length - deep], ["ramp", in_road.length - top], ["ramp", in_road.length]])
	path.ways = {WAY_OUT: [[0, 0.0, out_road.length]], WAY_IN: [[1, 0.0, in_road.length]]}
	prepare(path, game.arena.crowd, 0.6, true)
	hide()

func _mark(road: Path.Road, marks: Array) -> void:
	var s := 0.0
	for mark in marks:
		road.sections.append({"key": mark[0], "from": s, "to": mark[1], "half": 1.5 if s > 0.0 and mark != marks[-1] or mark[0] == "tunnel" else 1.15, "crr": 0.0})
		s = mark[1]

## Two tight corners between the boxes: nobody takes those at full speed.
func _brakes(road: Path.Road) -> void:
	road.limits.resize(road.points.size())
	for i in road.points.size(): road.limits[i] = minf(40.0, sqrt(8.5 / maxf(absf(road.curvature(i * Path.STEP)), 0.0005)))
	for i in range(road.points.size() - 2, -1, -1): road.limits[i] = minf(road.limits[i], sqrt(road.limits[i + 1] * road.limits[i + 1] + 2.0 * 4.0 * Path.STEP))

## The station where the ramp has this z: the last stretch of the way out runs along z.
func _where(line: Path.Road, z: float) -> float:
	var best := 0
	var nearest := INF
	for i in line.points.size():
		if absf(line.points[i].x) < 0.6 and absf(line.points[i].y - z) < nearest:
			nearest = absf(line.points[i].y - z)
			best = i
	return best * Path.STEP

func _height(p: Vector2, track_y: float) -> float:
	if absf(p.x) < 3.0 and p.y > RAMP_FROM: return 0.012 + (LOW - 0.012) * smoothstep(RAMP_FROM, RAMP_TO, p.y)
	return lerpf(0.012, track_y, smoothstep(18.0, 20.2, absf(p.x)))

# --- opening ------------------------------------------------------------------------------------

func open_now(scene: Node) -> void:
	super.open_now(scene)
	clear_way()

func close(_scene: Node) -> void:
	open = false
	opened_for = 0.0
	hide()
	for item in moved:
		if is_instance_valid(item.node):
			item.node.visible = item.visible
			item.node.position = item.position
	moved.clear()
	for item in floors: if is_instance_valid(item.node): item.node.mesh = item.mesh
	floors.clear()
	for item in cleared:
		if item.has("node"):
			if is_instance_valid(item.node): item.node.visible = item.visible
		else: item.mesh.set_instance_transform(item.index, item.pose)
	cleared.clear()
	for node in get_children(): node.queue_free()
	hatches.clear()
	treads.clear()
	lamps.clear()
	rails.clear()
	tree_meshes.clear()

func animate(dt: float, _scene: Node) -> void:
	if not open: return
	opened_for += dt
	var t := smoothstep(0.0, 1.0, clampf(opened_for / OPENING_S, 0.0, 1.0))
	var line := route.roads[WAY_OUT]
	for i in treads.size(): # Every step sinks until it lies in the slope.
		var z := STAIR.position.y + 0.28 * (i + 0.5)
		var own := -0.03 - 0.18 * (i + 1)
		var y := line.y(_where(line, z))
		var k := clampf(t * 1.6 - 0.04 * i, 0.0, 1.0)
		var slope := (line.y(_where(line, z + 1.0)) - line.y(_where(line, z - 1.0))) / 2.0
		treads[i].position = Vector3(0, lerpf(own, y - 0.02, smoothstep(0.0, 1.0, k)), z)
		treads[i].rotation.x = -atan(slope) * k
	if not hatches.is_empty(): hatches[0].position = Vector3(0, -0.05 * smoothstep(0.0, 0.08, t), (STAIR.end.y + LONGER) * 0.5 + (LONGER - STAIR.end.y + 0.25) * smoothstep(0.1, 1.0, t))
	if end_wall != null: end_wall.position.y = -3.4 * smoothstep(0.25, 0.95, t)

## The passage starts under the floor: whoever follows the rider has to duck.
func ceiling(p: Vector3) -> float:
	if absf(p.x) > 3.0 or p.z < 2.0: return INF
	var under := _height(Vector2(0, maxf(p.z, LONGER)), 0.0) + 1.72
	return lerpf(2.2, under, smoothstep(2.0, LONGER - 1.2, p.z))

func _construct(scene: Node) -> void:
	var arena: Node3D = game.arena
	var infield := arena.get_node_or_null("LevendigMiddenterrein") as Node3D
	if infield != null and infield.has_node("Keldertrap"): _move_away(infield.get_node("Keldertrap"))
	var aside := Vector3(21.4, 0, 12.6) # The tent of the training stands in the gate.
	_move_away(scene.camp, aside)
	_move_away(scene.mechanic, aside)
	_cut_floors()
	var out := batch("plain")
	_open_fence(out)
	var stone := Color("cfcabb")
	var wall := Color("717a80")
	for side in [-1.0, 1.0]: # Coping, walls and rails of the stairwell, as they always were.
		out.block(Transform3D(Basis.IDENTITY, Vector3(side * 3.29, -0.06, 1.12)), Vector3(2.0, 0.08, 14.66), stone)
		var x: float = side * STAIR.end.x
		out.quad(Vector3(x, LOW - 0.1, STAIR.position.y), Vector3(x, LOW - 0.1, LONGER), Vector3(x, 0.02, LONGER), Vector3(x, 0.02, STAIR.position.y), Vector3(-side, 0, 0), wall)
		for z in [-4.6, -2.3, 0.0, 2.3, 4.7, 6.6, 8.4]: out.bar(Vector3(side * 2.49, 0, z), Vector3(side * 2.49, 1.10, z), 0.06, Color("c9d0d2"))
		out.bar(Vector3(side * 2.49, 1.10, -4.6), Vector3(side * 2.49, 1.10, 8.4), 0.06, Color("c9d0d2"))
		for i in 7: # Yellow and black, so that nobody walks into it.
			out.block(Transform3D(Basis.IDENTITY, Vector3(side * (STAIR.end.x + 0.09), 0.0, STAIR.position.y + 0.95 + i * 1.88)), Vector3(0.18, 0.035, 0.94), Color("face16"))
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, -0.06, STAIR.position.y - 0.75)), Vector3(4.55, 0.08, 1.50), stone)
	out.bar(Vector3(-2.49, 1.10, LONGER), Vector3(2.49, 1.10, LONGER), 0.06, Color("c9d0d2"))
	out.quad(Vector3(-2.275, LOW - 0.1, LONGER + 0.02), Vector3(2.275, LOW - 0.1, LONGER + 0.02), Vector3(2.275, LOW - 0.2, STAIR.position.y), Vector3(-2.275, LOW - 0.2, STAIR.position.y), Vector3.UP, Color("4c5358"))
	commit("Stairwell", 0.0)
	for i in TREADS:
		var tread := Node3D.new()
		tread.name = "Tread%d" % i
		var plate := Batch.new()
		plate.block(Transform3D(Basis.IDENTITY, Vector3(0, -0.16, 0)), Vector3(4.31, 0.16, 0.36), Color("616b70"))
		plate.block(Transform3D(Basis.IDENTITY, Vector3(0, -0.01, -0.13)), Vector3(4.31, 0.018, 0.03), Color("253038"))
		_part(tread, plate)
		treads.append(tread)
	var hatch := Node3D.new()
	hatch.name = "Floor that slides"
	var lid := Batch.new()
	lid.block(Transform3D(Basis.IDENTITY, Vector3(0, -0.11, 0)), Vector3(4.6, 0.10, LONGER - STAIR.end.y + 0.02), Color("5b7772"))
	for z in [-1.0, 1.0]: lid.block(Transform3D(Basis.IDENTITY, Vector3(0, -0.02, z * (LONGER - STAIR.end.y) * 0.5)), Vector3(4.6, 0.02, 0.12), Color("face16"))
	_part(hatch, lid)
	hatches.append(hatch)
	end_wall = Node3D.new()
	end_wall.name = "Wall that sinks"
	var slab := Batch.new()
	slab.block(Transform3D(Basis.IDENTITY, Vector3(0, -2.9, STAIR.end.y + 0.06)), Vector3(4.55, 2.85, 0.12), Color("2c3238"))
	_part(end_wall, slab)
	# The ramp under the steps, and the passage behind the wall.
	var line := route.roads[WAY_OUT]
	var s_top := _where(line, STAIR.position.y - 0.5)
	var s_floor := _where(line, STAIR.position.y + TREADS * 0.28)
	var s_low := _where(line, LONGER)
	var dark := line.length + BLACK_AFTER
	ribbon(WAY_OUT, s_floor, dark, 0.0, STAIR.end.x)
	commit("Ramp", 0.0)
	var tall := 0.02 - 0.22 - line.y(s_low)
	tube(WAY_OUT, s_low, line.length + 40.0, STAIR.end.x, tall, false, dark)
	# Seen from inside, over the mouth.
	var edge := batch("plain")
	edge.block(Transform3D(Basis.IDENTITY, Vector3(0, -0.52, LONGER + 0.1)), Vector3(4.6, 0.52, 0.2), Color("0062c5"))
	commit("Passage", 0.0)
	_text("VILLERS PRATTE  ·  ARDENNEN", Vector3(0, -0.26, LONGER - 0.02), 52, 0.0052, Color.WHITE, PI)
	_text("◣  BUITEN", Vector3(0, 0.62, LONGER - 0.04), 60, 0.006, Color("face16"), PI)
	_text("PISTE  ↑", Vector3(0, -0.26, LONGER + 0.22), 52, 0.0052, Color.WHITE, 0.0)
	for z in [-1.5, 5.5]:
		var glow := OmniLight3D.new()
		glow.position = Vector3(0, -0.7, z)
		glow.light_color = Color("ffd89d")
		glow.light_energy = 0.8
		glow.omni_range = 5.5
		add_child(glow)
		lamps.append(glow)
	_way_marks(s_top)

func _part(node: Node3D, plate) -> void:
	var skin := MeshInstance3D.new()
	skin.mesh = plate.mesh(null, paint("plain"))
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(skin)
	add_child(node)

func _text(value: String, place: Vector3, size: int, pixel: float, ink: Color, yaw: float) -> void:
	var label := Label3D.new()
	label.text = value
	label.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
	label.font_size = size
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = ink
	label.double_sided = false
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.position = place
	label.rotation.y = yaw
	add_child(label)

## Arrows on the floor, from the track between the boxes to the ramp.
func _way_marks(until: float) -> void:
	var out := batch("plain")
	var s := 10.5
	while s < until - 1.0:
		var pose := frame(WAY_OUT, s, 0.0, 0.012)
		for side in [-1.0, 1.0]:
			out.quad(pose * Vector3(0, 0, 0.75), pose * Vector3(side * 0.6, 0, 0.1), pose * Vector3(side * 0.6, 0, -0.28), pose * Vector3(0, 0, 0.37), Vector3.UP, Color("face16"))
		s += 3.4
	commit("Floor arrows", 0.0)

## The glass boarding around the infield opens where the two roads cross it.
func _open_fence(out: Batch) -> void:
	for title in ["Glazen binnenboarding", "Boarding voetplint", "Leuning binnenkant", "Leuning buitenkant", "Leuning bovenkant"]:
		var node := game.arena.get_node_or_null(title) as MeshInstance3D
		if node == null: continue
		var mesh := node.mesh
		for x in [-FENCE_X, FENCE_X]:
			var fresh := _with_hole(node, Rect2(x - 0.8, GAP.x, 1.6, GAP.y - GAP.x))
			if node.mesh == mesh: floors.append({"node": node, "mesh": mesh})
			node.mesh = fresh
	for x in [-FENCE_X, FENCE_X]:
		for z in [GAP.x, GAP.y]:
			for i in 6: out.bar(Vector3(x, 0.24 * i - 0.05, z), Vector3(x, 0.24 * i + 0.19, z), 0.09, Color("face16") if i % 2 else Color("1d2126"))

## Floors that lie over the longer opening get a hole in them, whatever they are made of.
## The lowest one is the ground of the arena, at -0.20.
func _cut_floors() -> void:
	var hole := Rect2(STAIR.position.x, STAIR.end.y - 0.1, STAIR.size.x, LONGER - STAIR.end.y + 0.1)
	for node: MeshInstance3D in game.find_children("*", "MeshInstance3D", true, false):
		if is_ancestor_of(node) or not node.mesh is ArrayMesh: continue
		var box: AABB = node.global_transform * node.get_aabb()
		if box.size.y > 0.12 or box.position.y < -0.25 or box.end.y > 0.12: continue
		if not Rect2(box.position.x, box.position.z, box.size.x, box.size.z).intersects(hole): continue
		var fresh := _with_hole(node, hole)
		if fresh == null: continue
		floors.append({"node": node, "mesh": node.mesh})
		node.mesh = fresh

func _with_hole(node: MeshInstance3D, hole: Rect2) -> ArrayMesh:
	var result := ArrayMesh.new()
	var place := node.global_transform
	for surface in node.mesh.get_surface_count():
		var arrays: Array = node.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(0, index.size(), 3):
			var corners := []
			for k in 3: corners.append([points[index[i + k]], uvs[index[i + k]] if not uvs.is_empty() else Vector2.ZERO, colors[index[i + k]] if not colors.is_empty() else Color.WHITE])
			for piece in _outside(corners, place, hole):
				for k in range(1, piece.size() - 1):
					for corner in [piece[0], piece[k], piece[k + 1]]:
						tool.set_normal(normals[index[i]] if not normals.is_empty() else (place.basis.inverse() * Vector3.UP).normalized())
						if not uvs.is_empty(): tool.set_uv(corner[1])
						if not colors.is_empty(): tool.set_color(corner[2])
						tool.add_vertex(corner[0])
		result = tool.commit(result)
		if result.get_surface_count() > 0: result.surface_set_material(result.get_surface_count() - 1, node.mesh.surface_get_material(surface))
	return result

## What is left of a triangle outside the hole, in up to four pieces.
func _outside(corners: Array, place: Transform3D, hole: Rect2) -> Array:
	var pieces := []
	var rest := corners
	for cut in [[0, hole.position.x, 1.0], [0, hole.end.x, -1.0], [2, hole.position.y, 1.0], [2, hole.end.y, -1.0]]:
		var away := _half(rest, place, cut[0], cut[1], -cut[2])
		if away.size() > 2: pieces.append(away)
		rest = _half(rest, place, cut[0], cut[1], cut[2])
		if rest.size() < 3: break
	return pieces

func _half(corners: Array, place: Transform3D, axis: int, limit: float, keep: float) -> Array:
	var result := []
	for i in corners.size():
		var a: Array = corners[i - 1]
		var b: Array = corners[i]
		var da: float = ((place * (a[0] as Vector3))[axis] - limit) * keep
		var db: float = ((place * (b[0] as Vector3))[axis] - limit) * keep
		if (da >= 0.0) != (db >= 0.0):
			var t := da / (da - db)
			result.append([a[0].lerp(b[0], t), a[1].lerp(b[1], t), a[2].lerp(b[2], t)])
		if db >= 0.0: result.append(b)
	return result

## Benches, stalls, fences and people along the two roads step aside. Called whenever the
## infield fills up; what is hidden comes back as soon as the ramp closes.
func clear_way() -> void:
	var infield := game.arena.get_node_or_null("LevendigMiddenterrein") as Node3D
	var spots := PackedVector2Array()
	for road in route.roads:
		for i in range(0, road.points.size(), 2):
			if road.points[i].y < STAIR.position.y + 0.5 or absf(road.points[i].x) > 1.0: spots.append(road.points[i])
	for x in [-1.6, 0.0, 1.6]:
		for z in [6.0, 7.4]: spots.append(Vector2(x, z))
	var known := {}
	for item in cleared: known[item.get("node", item.get("mesh"))] = true
	var roots: Array[Node] = []
	if infield != null: roots.append(infield)
	if game.arena.has_node("Boarding staanders"): roots.append(game.arena.get_node("Boarding staanders"))
	for root: Node in roots:
		for node: Node in [root] + root.find_children("*", "GeometryInstance3D", true, false):
			if node is MultiMeshInstance3D and node.multimesh != null and not known.has(node.multimesh): _thin_out(node, spots)
			elif node is MeshInstance3D and node.visible and not known.has(node) and _blocks(node, spots):
				cleared.append({"node": node, "visible": true})
				node.hide()

func _near(p: Vector2, spots: PackedVector2Array, margin: float) -> bool:
	for spot in spots:
		if spot.distance_squared_to(p) < margin * margin: return true
	return false

func _thin_out(node: MultiMeshInstance3D, spots: PackedVector2Array) -> void:
	var many := node.multimesh
	if many.transform_format != MultiMesh.TRANSFORM_3D: return
	for i in many.instance_count:
		var pose := many.get_instance_transform(i)
		var p := node.global_transform * pose.origin
		if p.y > 2.4 or not _near(Vector2(p.x, p.z), spots, 1.75): continue
		cleared.append({"mesh": many, "index": i, "pose": pose})
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.0001), pose.origin - Vector3.UP * 5.0))

func _blocks(node: MeshInstance3D, spots: PackedVector2Array) -> bool:
	if node.mesh == null: return false
	var box: AABB = node.global_transform * node.get_aabb()
	if box.end.y < 0.16 or box.position.y > 2.2 or box.size.x > 9.0 or box.size.z > 9.0: return false
	var area := Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(1.0)
	for spot in spots:
		if area.has_point(spot): return true
	return false
