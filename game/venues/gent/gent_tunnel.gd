extends "res://venues/roubaix/tour/tour_kit.gd"
## Easter egg in Ghent: two hatches in the infield of 't Kuipke slide open and show the
## tunnel to the outside world. Out on the right, in on the left; the road to Roubaix
## starts there, see venues/roubaix/tour/tour_ride.gd.
const WAY_OUT := 0
const WAY_IN := 1
const DEEP_END := -100.0
const FLOOR := -0.02
const DEEP := -3.2
const TOP := -6.0 ## z where the opening starts; it ends before the bend comes in.
const CUT := 24.0 ## Length of the opening in the floor.
const RAMP_X := 6.6
const LEAVE_Z := 17.0 ## Start of the one straight, end of the other.
const TURN := 26.0 ## Radius. More does not fit between track and ramp: the road would double back.
const WIDE := 1.9 ## Half the width of the opening.
const OPENING_S := 3.6

class Ramp extends "res://venues/roubaix/tour/tour_path.gd":
	var exit_lane := 1.18
	var join_lane := 1.18
	func level(road: int, s: float, _lateral: float, _p: Vector2) -> float: return roads[road].y(s)

var exit_distance := 0.0
var join_distance := 0.0
var open := false
var opened_for := 0.0
var game: Node3D
var hatches: Array[Node3D] = []
var rails: Array[Node3D] = []
var moved: Array[Dictionary] = [] ## Parts of the infield that make way.
var holes: Array[Rect2] = []

func build(owner_game: Node3D) -> void:
	game = owner_game
	var path := Ramp.new()
	path.exit_lane = game.LANES[0]
	path.join_lane = game.LANES[0]
	# Leave the finish straight at its start, go down under the bend; come up beside
	# the other straight and join the track at its end.
	exit_distance = _station(Vector2(1, LEAVE_Z))
	join_distance = _station(Vector2(-1, LEAVE_Z))
	var from: Vector3 = game._at(exit_distance, game.LANES[0])
	var to: Vector3 = game._at(join_distance, game.LANES[0])
	var out_road := Path.Road.new([[Vector2(from.x, from.z), 0], [Vector2(from.x, from.z - 8.0), TURN], [Vector2(RAMP_X, TOP + 1.5), TURN], [Vector2(RAMP_X, DEEP_END), 0]])
	var in_road := Path.Road.new([[Vector2(-RAMP_X, -72.0), 0], [Vector2(-RAMP_X, TOP + 1.5), TURN], [Vector2(to.x, to.z - 8.0), TURN], [Vector2(to.x, to.z), 0]])
	for road: Path.Road in [out_road, in_road]:
		road.heights.resize(road.points.size())
		for i in road.points.size():
			var p := road.points[i]
			road.heights[i] = _height(p, from.y)
		path.roads.append(road)
		var key_from := 0.0
		while (road.at(key_from).y > TOP) == (road.at(0.0).y > TOP): key_from += 0.5
		var tail := 0.0
		while (road.at(tail).y > TOP - CUT) == (road.at(0.0).y > TOP - CUT): tail += 0.5
		var marks := [["ramp", key_from], ["ramp", tail], ["tunnel", road.length]] if road == out_road else [["tunnel", tail], ["ramp", key_from], ["ramp", road.length]]
		var s := 0.0
		for mark in marks:
			road.sections.append({"key": mark[0], "from": s, "to": mark[1], "half": 1.5, "crr": 0.0})
			s = mark[1]
	path.ways = {WAY_OUT: [[0, 0.0, out_road.length]], WAY_IN: [[1, 0.0, in_road.length]]}
	prepare(path, game.arena.crowd, 0.6, true)
	holes = [Rect2(RAMP_X - WIDE, TOP - CUT, WIDE * 2.0, CUT), Rect2(-RAMP_X - WIDE, TOP - CUT, WIDE * 2.0, CUT)]
	hide()

## Track distance of the straight on this side (x) nearest to z.
func _station(at: Vector2) -> float:
	var best := 0.0
	var nearest := INF
	for i in int(game.LAP * 4.0):
		var p: Vector3 = game._at(i * 0.25, 1.0)
		if signf(p.x) == at.x and absf(p.z - at.y) < nearest:
			nearest = absf(p.z - at.y)
			best = i * 0.25
	return best

## From the lowest line over the flat floor, then down the ramp.
func _height(p: Vector2, track_y: float) -> float:
	var off := smoothstep(13.4, 11.6, absf(p.x))
	var y := lerpf(track_y, 0.02, off)
	return y + (DEEP - 0.02) * smoothstep(TOP + 1.0, TOP - CUT + 1.5, p.y) if p.y < TOP + 1.0 else y

# --- opening ---------------------------------------------------------------------------------

func start_opening(scene: Node) -> void:
	if open: return
	open = true
	opened_for = 0.0
	_construct(scene)
	show()
	animate(0.0, scene)

func open_now(scene: Node) -> void:
	start_opening(scene)
	opened_for = 100.0
	animate(0.0, scene)

func close(_scene: Node) -> void:
	open = false
	opened_for = 0.0
	hide()
	for item in moved:
		if is_instance_valid(item.node):
			item.node.visible = item.visible
			item.node.position = item.position
	moved.clear()
	for node in get_children(): node.queue_free()
	hatches.clear()
	rails.clear()
	tree_meshes.clear()

func _move_away(node: Node3D, by := Vector3.INF) -> void:
	moved.append({"node": node, "visible": node.visible, "position": node.position})
	if by == Vector3.INF: node.hide()
	else: node.position += by

func animate(dt: float, _scene: Node) -> void:
	if not open: return
	opened_for += dt
	var t := smoothstep(0.0, 1.0, clampf(opened_for / OPENING_S, 0.0, 1.0))
	for i in hatches.size():
		var inward := -signf(holes[i].get_center().x)
		hatches[i].position.x = holes[i].get_center().x + inward * t * (WIDE * 2.0 + 0.1)
		hatches[i].position.y = 0.03 * smoothstep(0.0, 0.06, t)
	for rail in rails: rail.position.y = lerpf(-1.25, 0.0, smoothstep(0.55, 1.0, t))

## The camera stays below this height.
func ceiling(_p: Vector3) -> float: return INF

## 0..1: how close behind the rider the camera has to stay here; the passage under a track is low.
func lowness(progress: float, way: int) -> float: return smoothstep(8.0, 20.0, progress if way != WAY_IN else route.total(way) - progress)

func _construct(scene: Node) -> void:
	var arena: Node3D = game.arena
	# The closed floors make way for floors with two openings in them.
	for name_text in ["GentFloor"]: _move_away(arena.get_node(name_text))
	_move_away(arena.infield.get_node("GentOwnInfieldFloor"))
	# The rail around the infield opens where the riders cross it, the tent moves over.
	for node in arena.infield.get_children():
		if not node is MeshInstance3D or not node.mesh is BoxMesh: continue
		var p: Vector3 = node.position
		if p.y < 0.2 or p.y > 1.3 or not node.visible: continue
		var over_hole := holes.any(func(hole: Rect2) -> bool: return hole.grow(0.45).has_point(Vector2(p.x, p.z)))
		if over_hole or absf(p.x) > 7.0 and p.z > -16.0 and p.z < 15.0: _move_away(node)
	var camp: Node3D = scene.camp
	if camp.position.x < -1.0: _move_away(camp, Vector3(6.4, 0, 0))
	if scene.mechanic.position.x < -1.0: _move_away(scene.mechanic, Vector3(6.4, 0, 0))
	if scene.coach.position.x < -11.0: _move_away(scene.coach, Vector3(2.2, 0, 0)) # The riders come past here.
	var dark := Color("393a38")
	var out := batch("plain")
	# Infield, following the edge of the track, in strips between the openings.
	var steps := 300
	for i in steps:
		var a: Vector3 = arena.track.at(game.LAP * i / steps, 0.0)
		var b: Vector3 = arena.track.at(game.LAP * (i + 1) / steps, 0.0)
		if a.x < 0.0 or b.x < 0.0 or absf(a.z - b.z) < 0.0001: continue
		var z0 := minf(a.z, b.z)
		var z1 := maxf(a.z, b.z)
		for cut in [holes[0].position.y, holes[0].end.y]: # Split a strip at the end of an opening.
			if cut > z0 and cut < z1: z1 = cut if cut - z0 > z1 - cut else z1
		var x0 := (a if a.z < b.z else b).x
		var x1 := (b if a.z < b.z else a).x
		var m := (z0 + z1) * 0.5
		var spans := [[-1.0, 1.0]]
		if m > holes[0].position.y and m < holes[0].end.y: spans = [[-1.0, -holes[0].end.x], [-holes[0].position.x, holes[0].position.x], [holes[0].end.x, 1.0]]
		for part in spans:
			var left0: float = -x0 if part[0] == -1.0 else part[0]
			var left1: float = -x1 if part[0] == -1.0 else part[0]
			var right0: float = x0 if part[1] == 1.0 else part[1]
			var right1: float = x1 if part[1] == 1.0 else part[1]
			out.quad(Vector3(left0, FLOOR, z0), Vector3(right0, FLOOR, z0), Vector3(right1, FLOOR, z1), Vector3(left1, FLOOR, z1), Vector3.UP, dark)
	# Everything under the stands.
	for box in [Rect2(-34, -43, 68, 8.0), Rect2(-34, 34.9, 68, 8.1), Rect2(-34, -35, 21.2, 70), Rect2(12.8, -35, 21.2, 70)]:
		out.quad(Vector3(box.position.x, -0.12, box.position.y), Vector3(box.end.x, -0.12, box.position.y), Vector3(box.end.x, -0.12, box.end.y), Vector3(box.position.x, -0.12, box.end.y), Vector3.UP, Color("343638"))
	commit("Infield with openings", 0.0)
	for road in 2: _ramp(road)
	_signs()

func _ramp(road: int) -> void:
	var hole := holes[road]
	var out := batch("plain")
	var lamps := batch("lamps")
	var line := route.roads[road]
	var top := hole.end.y
	var bottom := hole.position.y
	# Station where the ramp starts / where it goes underground.
	var s_top := _where(line, top)
	var s_low := _where(line, bottom)
	ribbon(road, minf(s_top, s_low), maxf(s_top, s_low), 0.0, WIDE)
	var c := hole.get_center().x
	var n := 12
	for i in n:
		var z0 := lerpf(top, bottom, float(i) / n)
		var z1 := lerpf(top, bottom, float(i + 1) / n)
		var y0 := line.y(_where(line, z0))
		var y1 := line.y(_where(line, z1))
		for side in [-1.0, 1.0]:
			var x: float = c + side * WIDE
			out.quad(Vector3(x, y0, z0), Vector3(x, y1, z1), Vector3(x, FLOOR, z1), Vector3(x, FLOOR, z0), Vector3(-side, 0, 0), Color("a9a698") if i % 2 else Color("a19e90"))
			if y1 < -0.7:
				var y := (y0 + y1) * 0.5 + 0.55
				lamps.block(Transform3D(Basis(Vector3.RIGHT, atan2(y1 - y0, z0 - z1)), Vector3(x - side * 0.04, y, (z0 + z1) * 0.5)), Vector3(0.06, 0.09, 1.3), Color("fff0b8"))
	# Mouth of the tunnel under the banking.
	var y_low := line.y(s_low)
	var lintel := -0.42
	out.block(Transform3D(Basis.IDENTITY, Vector3(c, lintel, bottom + 0.15)), Vector3(WIDE * 2.0, 0.42, 0.3), Color("243b55"))
	var sign := Label3D.new()
	sign.text = "ROUBAIX  ·  ARDENNEN" if road == WAY_OUT else ""
	sign.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
	sign.font_size = 60
	sign.pixel_size = 0.0052
	sign.outline_size = 0
	sign.modulate = Color("face16")
	sign.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	sign.position = Vector3(c, lintel + 0.21, bottom + 0.32)
	add_child(sign)
	var dark := line.length + BLACK_AFTER if road == WAY_OUT else -BLACK_BEFORE
	var end := dark + (40.0 if road == WAY_OUT else -40.0)
	tube(road, minf(s_low, end), maxf(s_low, end), WIDE, lintel - y_low, false, dark)
	ribbon(road, minf(s_low, dark), maxf(s_low, dark), 0.0, WIDE)
	commit("Ramp %d" % road, 0.0)
	# Yellow and black stripes around the opening.
	var edge := batch("plain")
	var count := 25
	for i in count:
		var z0 := lerpf(bottom, top, float(i) / count)
		var z1 := lerpf(bottom, top, float(i + 1) / count)
		for side in [-1.0, 1.0]:
			var x: float = c + side * (WIDE + 0.09)
			edge.block(Transform3D(Basis.IDENTITY, Vector3(x, FLOOR, (z0 + z1) * 0.5)), Vector3(0.18, 0.05, z1 - z0), Color("face16") if i % 2 else Color("18191b"))
	commit("Edge %d" % road, 0.0)
	# The hatch itself: the floor, on wheels.
	var hatch := Node3D.new()
	hatch.name = "Hatch%d" % road
	var plate := Batch.new()
	plate.block(Transform3D(Basis.IDENTITY, Vector3(0, FLOOR - 0.06, 0)), Vector3(WIDE * 2.0 + 0.02, 0.09, CUT), Color("393a38"))
	for x in [-WIDE + 0.12, WIDE - 0.12]: plate.block(Transform3D(Basis.IDENTITY, Vector3(x, FLOOR - 0.02, 0)), Vector3(0.12, 0.07, CUT), Color("face16"))
	var skin := MeshInstance3D.new()
	skin.mesh = plate.mesh(null, paint("plain"))
	hatch.add_child(skin)
	hatch.position = Vector3(c, 0, hole.get_center().y)
	add_child(hatch)
	hatches.append(hatch)
	# Railings rise out of the floor on three sides.
	var fence := Batch.new()
	var steel := Color("c9d0d2")
	var corners := [Vector3(c - WIDE - 0.3, 0, top), Vector3(c - WIDE - 0.3, 0, bottom - 0.3), Vector3(c + WIDE + 0.3, 0, bottom - 0.3), Vector3(c + WIDE + 0.3, 0, top)]
	for i in 3:
		for y in [0.55, 1.05]: fence.bar(corners[i] + Vector3.UP * y, corners[i + 1] + Vector3.UP * y, 0.05, steel)
		var m := maxi(1, roundi(corners[i].distance_to(corners[i + 1]) / 1.8))
		for k in m + 1:
			var p: Vector3 = corners[i].lerp(corners[i + 1], float(k) / m)
			fence.bar(p, p + Vector3.UP * 1.05, 0.05, steel)
	var rail := MeshInstance3D.new()
	rail.name = "HatchRail%d" % road
	rail.mesh = fence.mesh(null, paint("plain"))
	add_child(rail)
	rails.append(rail)

func _where(line: Path.Road, z: float) -> float:
	var best := 0
	for i in line.points.size():
		if absf(line.points[i].y - z) < absf(line.points[best].y - z): best = i
	return best * Path.STEP

## Arrows on the floor from the track to the ramp.
func _signs() -> void:
	var out := batch("plain")
	var line := route.roads[WAY_OUT]
	for i in 5:
		var s := 6.0 + i * 3.6
		if line.at(s).y < holes[0].end.y + 0.8: break
		var pose := frame(0, s, 0.0, 0.006)
		if absf(line.at(s).x) > 12.6: continue
		for side in [-1.0, 1.0]:
			out.quad(pose * Vector3(0, 0, 0.9), pose * Vector3(side * 0.75, 0, 0.1), pose * Vector3(side * 0.75, 0, -0.35), pose * Vector3(0, 0, 0.45), Vector3.UP, Color("face16"))
	commit("Floor arrows", 0.0)
	var board := Label3D.new()
	board.text = "◣ ROUBAIX · ARDENNEN"
	board.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
	board.font_size = 90
	board.pixel_size = 0.007
	board.outline_size = 14
	board.outline_modulate = Color("18191b")
	board.modulate = Color("face16")
	board.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	board.position = Vector3(holes[0].get_center().x, 1.0, holes[0].position.y - 0.34)
	var holder := Node3D.new()
	holder.name = "TunnelBoard"
	holder.add_child(board)
	add_child(holder)
	rails.append(holder)
