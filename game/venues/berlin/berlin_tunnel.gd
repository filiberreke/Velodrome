extends "res://venues/velodrome/velodrome_tunnel.gd"
## Easter egg in Berlin: the platform between the stairs sinks, the floor behind it folds down
## and together they are the ramp to the car park, and from there to the streets. Out from the
## finish straight, across the party and down under the bend; back in up the same ramp, through
## the gate between the boxes and onto the back straight.
const Stairs := preload("res://venues/berlin/berlin_stairs.gd")
const LEAVE_S := 220.0 ## Track distance where the way out begins, at the start of the finish straight.
const JOIN_Z := 10.0 ## End of the way in, past the gate between the boxes.
const FLOOR_Y := 0.012
const LOW_Y := Stairs.DEEP + 0.012
const RAMP_FOOT := -48.5 ## Just under the rail: from here on it is level.
const HALF := Stairs.PLATFORM_HALF
const END_Z := -98.0
const RAIL_X := 19.15 ## The glass rail beside the finish straight ...
const RAIL_GAP := 2.9 ## ... opens this far on both sides of the line of the riders.
const STEEL := Color("c9d0d2")
const DARK := Color("1d2023")

var platform: Node3D
var shutter: Node3D
var top_z := 0.0
var crossing_z := 0.0
var arrows := {} ## Road -> node; only the ones for the way you are going are lit.

func build(owner_game: Node3D) -> void:
	game = owner_game
	top_z = game.arena.stairs.top_z
	var path := Ramp.new()
	path.exit_lane = game.LANES[0]
	path.join_lane = game.LANES[0]
	exit_distance = LEAVE_S
	join_distance = _station(Vector2(-1, JOIN_Z))
	var from: Vector3 = game._at(exit_distance, game.LANES[0])
	var to: Vector3 = game._at(join_distance, game.LANES[0])
	var out_road := Path.Road.new([[Vector2(from.x, from.z), 0]] + Stairs.OUT_LINE + [[Vector2(0, END_Z), 0]])
	var in_road := Path.Road.new([[Vector2(0, END_Z), 0]] + Stairs.IN_LINE + [[Vector2(to.x, to.z), 0]])
	for road: Path.Road in [out_road, in_road]:
		road.heights.resize(road.points.size())
		for i in road.points.size(): road.heights[i] = _height(road.points[i], from.y if road == out_road else to.y)
		_brakes(road)
		path.roads.append(road)
	join_distance -= to.z - in_road.points[-1].y # Roads end at a whole step: on the straight, so metre for metre.
	var top := _where(out_road, Stairs.RAMP_TOP)
	var deep := _where(out_road, RAMP_FOOT)
	_mark(out_road, [["ramp", top], ["ramp", deep], ["tunnel", out_road.length]])
	top = _where(in_road, Stairs.RAMP_TOP)
	deep = _where(in_road, RAMP_FOOT)
	_mark(in_road, [["tunnel", deep], ["ramp", top], ["ramp", in_road.length]])
	path.ways = {WAY_OUT: [[0, 0.0, out_road.length]], WAY_IN: [[1, 0.0, in_road.length]]}
	for p in out_road.points: if absf(p.x - RAIL_X) < 0.3: crossing_z = p.y
	prepare(path, game.arena.crowd, 0.6, true)
	hide()

## Slopes start and end softly, and are even in between.
func _height(p: Vector2, track_y: float) -> float:
	if absf(p.x) < 3.0 and p.y < Stairs.RAMP_TOP: return lerpf(FLOOR_Y, LOW_Y, _ease(clampf((Stairs.RAMP_TOP - p.y) / (Stairs.RAMP_TOP - RAMP_FOOT), 0.0, 1.0)))
	return lerpf(FLOOR_Y, track_y, smoothstep(22.0, 23.2, absf(p.x)))

static func _ease(t: float) -> float:
	const SOFT := 0.16
	if t < SOFT: return t * t / (2.0 * SOFT * (1.0 - SOFT))
	if t > 1.0 - SOFT: return 1.0 - (1.0 - t) * (1.0 - t) / (2.0 * SOFT * (1.0 - SOFT))
	return (t - SOFT * 0.5) / (1.0 - SOFT)

func _ramp_y(z: float) -> float: return _height(Vector2(0, z), 0.0)

## Under the rail and the wood there is less room than in the hall.
func ceiling(p: Vector3) -> float: return Stairs.CEILING - 0.18 if p.z < -46.4 else INF

## The camera only comes down where the ramp begins: until then there is a whole hall to look at.
func lowness(progress: float, way: int) -> float:
	var road := route.roads[way]
	var z := road.at(progress).y
	return smoothstep(Stairs.RAMP_TOP + 7.0, Stairs.RAMP_TOP - 9.0, z) if absf(road.at(progress).x) < 6.0 else 0.0

# --- opening ------------------------------------------------------------------------------------

func animate(dt: float, scene: Node) -> void:
	if not open: return
	var coming: bool = scene.tour != null and scene.tour.outside and scene.tour.way == WAY_IN
	for road in arrows: arrows[road].visible = (road == WAY_IN) == coming
	opened_for += dt
	var t := smoothstep(0.0, 1.0, clampf(opened_for / OPENING_S, 0.0, 1.0))
	if is_instance_valid(platform): platform.position.y = -4.6 * t
	if is_instance_valid(shutter): shutter.position.y = 2.9 * smoothstep(0.3, 1.0, t)
	if not hatches.is_empty(): hatches[0].rotation.x = -atan((-_ramp_y(top_z) + 0.10) / (Stairs.RAMP_TOP - top_z)) * t
	for rail in rails: rail.position.y = lerpf(-1.35, 0.0, smoothstep(0.55, 1.0, t))

func close(scene: Node) -> void:
	super.close(scene)
	platform = null
	shutter = null
	arrows.clear()

func _construct(_scene: Node) -> void:
	var arena: Node3D = game.arena
	platform = arena.stairs.get_node("BerlinPlatform")
	shutter = arena.stairs.get_node("BerlinShutter")
	for node: Node3D in [platform, shutter]: moved.append({"node": node, "visible": node.visible, "position": node.position})
	_open_floor()
	var out := batch("plain")
	_open_rail(out)
	_trench(out)
	commit("Trench", 0.0)
	# The floor behind the platform, on a hinge.
	var lid := Node3D.new()
	lid.name = "Floor that folds"
	var slab := Batch.new()
	var long := Stairs.RAMP_TOP - top_z
	slab.block(Transform3D(Basis.IDENTITY, Vector3(0, -0.12, -long * 0.5)), Vector3(HALF * 2.0 - 0.01, 0.12, long), Color("26292c"))
	_part(lid, slab)
	lid.position = Vector3(0, -0.002, Stairs.RAMP_TOP)
	hatches.append(lid)
	# Asphalt down the ramp and through the passage, and the tunnel behind the shutter.
	var line := route.roads[WAY_OUT]
	var dark := line.length + BLACK_AFTER
	ribbon(WAY_OUT, _where(line, Stairs.RAMP_TOP), dark, 0.0, HALF - 0.04)
	commit("Ramp", 0.0)
	tube(WAY_OUT, _where(line, Stairs.PASSAGE_END), line.length + 40.0, Stairs.PASSAGE_HALF, Stairs.CEILING - Stairs.DEEP, false, dark)
	for side in [-1.0, 1.0]: # The tunnel has slanting corners, the passage does not.
		var corner := Vector3(side * Stairs.PASSAGE_HALF, Stairs.CEILING, Stairs.PASSAGE_END - 0.01)
		batch("plain").triangle(corner, corner - Vector3(side * 0.62, 0, 0), corner - Vector3(0, 0.52, 0), Vector3.BACK, Color("7e8180"))
	commit("Passage", 0.0)
	_text("AUSFAHRT  ·  STADTMITTE", Vector3(0, -0.21, -47.24), 44, 0.0052, Color("face16"), 0.0)
	_text("↑  BAHN", Vector3(0, Stairs.CEILING - 0.18, -53.20), 60, 0.0052, Color("face16"), PI)
	_arrows(WAY_OUT)
	_arrows(WAY_IN)
	_fences()
	for z in [-33.0, -41.0]:
		var glow := OmniLight3D.new()
		glow.position = Vector3(0, _ramp_y(z) + 2.1, z)
		glow.light_color = Color("ffd89d")
		glow.light_energy = 0.7
		glow.omni_range = 6.0
		add_child(glow)
		lamps.append(glow)

func _open_floor() -> void:
	var node := game.arena.get_node("BerlinFloorPolished") as MeshInstance3D
	floors.append({"node": node, "mesh": node.mesh})
	node.mesh = _with_hole(node, Rect2(-HALF, top_z - 1.0, HALF * 2.0, Stairs.RAMP_TOP - top_z + 1.0))

## The rail beside the finish straight opens where the riders leave; at the boxes there is a gate.
func _open_rail(out: Batch) -> void:
	var hole := Rect2(RAIL_X - 0.8, crossing_z - RAIL_GAP, 1.6, RAIL_GAP * 2.0)
	for node in game.arena.infield.get_children():
		if not node is MeshInstance3D or not String(node.name).begins_with("BerlinRail"): continue
		var fresh := _with_hole(node, hole)
		if fresh == null: continue
		floors.append({"node": node, "mesh": node.mesh})
		node.mesh = fresh
	for z in [hole.position.y, hole.end.y]:
		for i in 5: out.bar(Vector3(RAIL_X, 0.24 * i, z), Vector3(RAIL_X, 0.24 * (i + 1), z), 0.10, Color("face16") if i % 2 else DARK)

## Height of the narrow stairs beside the ramp.
func _stair_y(z: float) -> float: return clampf((z - top_z) / (top_z - game.arena.stairs.foot_z) * -Stairs.DEEP, Stairs.DEEP, 0.0)

func _trench(out: Batch) -> void:
	var parts := 40
	for i in parts:
		var z0 := lerpf(Stairs.RAMP_TOP, RAMP_FOOT, float(i) / parts)
		var z1 := lerpf(Stairs.RAMP_TOP, RAMP_FOOT, float(i + 1) / parts)
		for side in [-1.0, 1.0]:
			var x: float = side * HALF
			# Up to the floor, beside the stairs up to the steps, and in the cellar a kerb.
			var rim := func(z: float) -> float: return FLOOR_Y - 0.012 if z > top_z else maxf(_stair_y(z), _ramp_y(z)) + 0.16
			var low0 := _ramp_y(z0) - 0.35
			var low1 := _ramp_y(z1) - 0.35
			var tint := Color("8d908e") if i % 2 else Color("878a88")
			out.quad(Vector3(x, low0, z0), Vector3(x, low1, z1), Vector3(x, rim.call(z1), z1), Vector3(x, rim.call(z0), z0), Vector3(-side, 0, 0), tint)
			if z1 > top_z - 0.01: continue
			var edge: float = x + side * 0.14
			out.quad(Vector3(edge, Stairs.DEEP, z0), Vector3(edge, Stairs.DEEP, z1), Vector3(edge, rim.call(z1), z1), Vector3(edge, rim.call(z0), z0), Vector3(side, 0, 0), tint.darkened(0.1))
			out.quad(Vector3(x, rim.call(z0), z0), Vector3(x, rim.call(z1), z1), Vector3(edge, rim.call(z1), z1), Vector3(edge, rim.call(z0), z0), Vector3.UP, Color("face16") if i % 2 else DARK)
	for side in [-1.0, 1.0]: # Lamps low in the wall.
		for i in 6:
			var z := lerpf(-30.5, -46.0, i / 5.0)
			batch("lamps").block(Transform3D(Basis(Vector3.RIGHT, 0.0), Vector3(side * (HALF - 0.03), _ramp_y(z) + 0.42, z)), Vector3(0.05, 0.09, 0.9), Color("fff0b8"))
	var count := 12
	for i in count: # Yellow and black around the opening in the floor.
		var z := lerpf(Stairs.RAMP_TOP, top_z, (i + 0.5) / count)
		for side in [-1.0, 1.0]: out.block(Transform3D(Basis.IDENTITY, Vector3(side * (HALF + 0.09), 0.0, z)), Vector3(0.18, 0.03, (Stairs.RAMP_TOP - top_z) / count), Color("face16") if i % 2 else DARK)

## Railings come up out of the floor beside the ramp, and stand beside the stairs.
func _fences() -> void:
	var fence := Batch.new()
	for side in [-1.0, 1.0]:
		var x: float = side * (HALF + 0.24)
		for y in [0.52, 1.05]: fence.bar(Vector3(x, y, Stairs.RAMP_TOP + 0.1), Vector3(x, y, top_z), 0.05, STEEL)
		for k in 8:
			var z := lerpf(Stairs.RAMP_TOP + 0.1, top_z, k / 7.0)
			fence.bar(Vector3(x, 0, z), Vector3(x, 1.05, z), 0.05, STEEL)
		x = side * (HALF + 0.07)
		var before := Vector3.ZERO
		for k in 9:
			var z := lerpf(top_z, RAMP_FOOT + 1.4, k / 8.0)
			var foot := Vector3(x, maxf(_stair_y(z), _ramp_y(z)) + 0.16, z)
			fence.bar(foot, foot + Vector3.UP * 0.92, 0.045, STEEL)
			for y in [0.46, 0.92]: if k > 0: fence.bar(before + Vector3.UP * y, foot + Vector3.UP * y, 0.045, STEEL)
			before = foot
	var node := Node3D.new()
	node.name = "RampRails"
	_part(node, fence)
	rails.append(node)

## Yellow on the floor, from the track to the ramp and from the ramp to the track.
func _arrows(road: int) -> void:
	var out := batch("plain")
	var line := route.roads[road]
	var s := 3.0
	while s < line.length - 3.0:
		var p := line.at(s)
		if p.y > Stairs.RAMP_TOP + 1.2 and absf(p.x) < 21.0:
			var pose := frame(road, s, 0.0, 0.008)
			for side in [-1.0, 1.0]: out.quad(pose * Vector3(0, 0, 0.75), pose * Vector3(side * 0.6, 0, 0.1), pose * Vector3(side * 0.6, 0, -0.28), pose * Vector3(0, 0, 0.37), Vector3.UP, Color("face16"))
		s += 4.6
	commit("Floor arrows %d" % road, 0.0)
	arrows[road] = get_child(-1)

# --- the party ------------------------------------------------------------------------------------

## Whoever comes in from the street rides into a full house: the infield of the six days is lit
## again and only the two lines of the riders are free. The tent of the training makes way.
func welcome(scene: Node) -> void:
	for node: Node3D in [scene.camp, scene.mechanic]: if node.visible: _move_away(node)
	for item in scene.saved:
		if item.visible and is_instance_valid(item.node) and (game.arena.infield.is_ancestor_of(item.node) or game.arena.roof.is_ancestor_of(item.node)): item.node.show()
	for item in cleared: if item.has("node") and is_instance_valid(item.node): item.node.hide()
	clear_way()

func clear_way() -> void:
	if not game.arena.infield.visible: return
	var spots := PackedVector2Array()
	for road in route.roads:
		for i in range(0, road.points.size(), 2):
			if road.points[i].y < -50.0: continue
			var aside := road.directions[i].orthogonal() * 0.8 # The camera needs room as well, in the bends most of all.
			spots.append_array([road.points[i] - aside, road.points[i], road.points[i] + aside])
	for k in 14:
		for x in [-1.3, 1.3]: spots.append(Vector2(x, lerpf(Stairs.RAMP_TOP + 1.0, top_z - Stairs.PLATFORM_LENGTH, k / 13.0)))
	var known := {}
	for item in cleared: known[item.get("node", item.get("mesh"))] = true
	for node: GeometryInstance3D in game.arena.infield.find_children("*", "GeometryInstance3D", true, false):
		if node is MultiMeshInstance3D and node.multimesh != null and not known.has(node.multimesh): _thin_out(node, spots)
		elif node is MeshInstance3D and node.visible and not known.has(node) and _blocks(node, spots):
			cleared.append({"node": node, "visible": true})
			node.hide()
