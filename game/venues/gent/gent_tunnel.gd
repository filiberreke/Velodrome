extends "res://venues/roubaix/tour/tour_kit.gd"
## Easter egg in Ghent: two hatches in the infield of 't Kuipke slide open and show the
## tunnel to the outside world. Out on the right, in on the left; the road to Roubaix
## starts there, see venues/roubaix/tour/tour_ride.gd.
const WAY_OUT := 0
const WAY_IN := 1
const WAY_SOUTH := 2 ## Underground to the right: the Ardennes and Villers Pratte.
const HALL := Rect2(4.0, -66.0, 10.6, 20.0) ## Underground hall where the ways part.
const SOUTH_X := 11.9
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
	var south := Path.Road.new([[Vector2(RAMP_X, HALL.end.y + 1.0), 0], [Vector2(RAMP_X, HALL.end.y - 4.0), 20], [Vector2(SOUTH_X, HALL.position.y + 5.0), 20], [Vector2(SOUTH_X, DEEP_END), 0]])
	south.heights = PackedFloat32Array([DEEP, DEEP])
	south.sections = [{"key": "tunnel", "from": 0.0, "to": south.length, "half": 1.5, "crr": 0.0}]
	path.roads.append(south)
	var parts := _where(out_road, HALL.end.y + 1.0)
	path.ways = {WAY_OUT: [[0, 0.0, out_road.length]], WAY_IN: [[1, 0.0, in_road.length]], WAY_SOUTH: [[0, 0.0, parts], [2, 0.0, south.length]]}
	path.forks = [{"way": WAY_OUT, "s": parts, "to": WAY_SOUTH, "decide": 2.0, "ahead_left": "TOUR_GENT_FORK_LEFT", "ahead_right": "TOUR_GENT_FORK_RIGHT", "took_left": "TOUR_GENT_TOOK_ROUBAIX", "took_right": "TOUR_GENT_TOOK_ARDENNES"}]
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
	if road == WAY_OUT: _hall(s_low, lintel - y_low, end, dark)
	else:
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

## The passage opens into a hall with two doors at the far end; keep right for the south.
func _hall(s_low: float, tall: float, end: float, dark: float) -> void:
	var line := route.roads[WAY_OUT]
	var s_in := _where(line, HALL.end.y)
	var s_out := _where(line, HALL.position.y)
	tube(WAY_OUT, s_low, s_in, WIDE, tall, false)
	ribbon(WAY_OUT, s_low, s_in, 0.0, WIDE)
	tube(WAY_OUT, s_out, end, WIDE, tall, false, dark)
	ribbon(WAY_OUT, s_out, dark, 0.0, WIDE)
	var south := route.roads[2]
	var south_in := _where(south, HALL.position.y)
	tube(2, south_in, south.length + 40.0, WIDE, tall, false, south.length + BLACK_AFTER)
	ribbon(2, south_in, south.length + BLACK_AFTER, 0.0, WIDE)
	var out := batch("plain")
	var lamps := batch("lamps")
	var y0 := DEEP
	var y1 := DEEP + tall
	var a := Vector3(HALL.position.x, y0, HALL.position.y)
	var up := Vector3.UP * tall
	var wide := Vector3.RIGHT * HALL.size.x
	var long := Vector3.BACK * HALL.size.y
	for i in 5: # Floor in slabs, walls in panels.
		var p := a + long * (i / 5.0)
		var q := a + long * ((i + 1) / 5.0)
		out.quad(p, p + wide, q + wide, q, Vector3.UP, Color("55585a").lightened(0.05 * (i % 2)))
		out.quad(p, q, q + up, p + up, Vector3.RIGHT, Color("a9a698") if i % 2 else Color("9d9a8c"))
		out.quad(p + wide, q + wide, q + wide + up, p + wide + up, Vector3.LEFT, Color("a9a698") if i % 2 else Color("9d9a8c"))
		lamps.block(Transform3D(Basis.IDENTITY, (p + q) * 0.5 + wide * 0.5 + up - Vector3.UP * 0.07), Vector3(5.6, 0.06, 0.22), Color("fff0b8"))
	out.quad(a + up, a + wide + up, a + wide + long + up, a + long + up, Vector3.DOWN, Color("6f6d66"))
	# Walls at both ends, with the openings left out.
	var wall := func(x0: float, x1: float, z: float, facing: Vector3) -> void:
		if x1 - x0 > 0.02: out.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), facing, Color("8f8c80"))
	wall.call(HALL.position.x, RAMP_X - WIDE, HALL.end.y, Vector3.FORWARD)
	wall.call(RAMP_X + WIDE, HALL.end.x, HALL.end.y, Vector3.FORWARD)
	wall.call(HALL.position.x, RAMP_X - WIDE, HALL.position.y, Vector3.BACK)
	wall.call(RAMP_X + WIDE, SOUTH_X - WIDE, HALL.position.y, Vector3.BACK)
	wall.call(SOUTH_X + WIDE, HALL.end.x, HALL.position.y, Vector3.BACK)
	for item in [[RAMP_X, Color("face16"), Color("18191b"), "◤ ROUBAIX", "kasseien"], [SOUTH_X, Color("8e1628"), Color("f6f4ea"), "ARDENNEN ◥", "Villers Pratte"]]:
		# Yellow line or red line on the floor, and a sign above the door.
		out.block(Transform3D(Basis.IDENTITY, Vector3(item[0], y1 - 0.86, HALL.position.y + 0.14)), Vector3(WIDE * 2.0 + 0.2, 0.84, 0.16), item[1])
		for text in [[item[3], y1 - 0.34, 78], [item[4], y1 - 0.68, 44]]:
			var label := Label3D.new()
			label.text = text[0]
			label.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
			label.font_size = text[2]
			label.pixel_size = 0.0052
			label.outline_size = 0
			label.modulate = item[2]
			label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			label.position = Vector3(item[0], text[1], HALL.position.y + 0.24)
			add_child(label)
		for i in 9:
			var t0 := i / 9.0
			var x := func(t: float) -> float: return lerpf(RAMP_X, item[0], smoothstep(0.1, 0.9, t))
			var z0 := HALL.end.y - t0 * HALL.size.y
			var z1 := z0 - HALL.size.y / 9.0 * 0.62
			out.quad(Vector3(x.call(t0) - 0.09, y0 + 0.02, z0), Vector3(x.call(t0) + 0.09, y0 + 0.02, z0), Vector3(x.call(t0 + 0.07) + 0.09, y0 + 0.02, z1), Vector3(x.call(t0 + 0.07) - 0.09, y0 + 0.02, z1), Vector3.UP, item[1])
	commit("Underground hall", 0.0)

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
