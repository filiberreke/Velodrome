extends Node3D
## The Ronde van Vlaanderen Brug: a double drawbridge with balance beams where the road leaves the canal
## behind. From the towpath you see it standing open for a sailing boat; it comes down well
## before the first rider is there, so nobody ever has to wait. Behind the race it opens again.
## Between the piers there is room for the yacht of the GO: 22 m, and 19 m between the leaves.
const Kit := preload("res://venues/roubaix/tour/tour_kit.gd")
const BACK := 1
const HINGE := 11.0 ## From the middle of the canal to where a leaf turns.
const HALF := 4.1 ## Width of the deck, from the middle.
const REACH := 9.6 ## From the hinge to the hangers, and the same along the balance beam ...
const PIVOT := 8.6 ## ... which turns this high above the hinge.
const TAIL := 6.4 ## Behind the pivot, with the counterweight.
const UP := 1.45 ## Radians, 83 degrees.
const SECONDS := 9.0
const SPARE := 4.0 ## Seconds between the closing of the bridge and the first vehicle.
const OPENS_AFTER := 130.0 ## Metres between the last rider and the bridge.
const WHITE := Color("eceae0")
const BLUE := Color("223f5e")
const STONE := Color("8b8578")
const RED := Color("c8242b")
var middle := 0.0 ## Progress.
var lifted := 1.0 ## 0 = the road is open, 1 = the canal is.
var barred := 1.0 ## 1 = booms down.
var closing := false
var clock := 0.0
var leaves: Array[Node3D] = []
var beams: Array[Node3D] = []
var hangers: Array[Node3D] = []
var booms: Array[Node3D] = []
var lamps: Array[StandardMaterial3D] = []
var boat: Node3D
var skipper: MultiMeshInstance3D
var _kit: Kit
var _course := PackedVector2Array()
var _under := 0.0 ## Metres along the canal, below the bridge.
var _seen := INF
var _pace := 11.0
var _heights := PackedFloat32Array() ## Of the road on the bank, a metre apart, from the hinge backwards.

func build(kit: Kit, at: float) -> void:
	name = "Drawbridge"
	_kit = kit
	middle = at
	transform = kit.frame(BACK, at, 0.0)
	_course = kit.route.data.canal
	var nearest := 0
	for i in _course.size():
		if _course[i].distance_squared_to(kit.p2(position)) < _course[nearest].distance_squared_to(kit.p2(position)): nearest = i
	_under = nearest * 5.0
	var rise: float = position.y - kit.route.at(BACK, at - HINGE).y # The road is slightly arched.
	for i in 12: _heights.append(kit.route.at(BACK, at - HINGE - i).y - position.y + rise)
	var fixed := _bank()
	var leaf := _leaf(rise)
	var beam := _beam()
	var hanger := Kit.Batch.new()
	for x in [-1.0, 1.0]: hanger.bar(Vector3(x * 4.45, 0, 0), Vector3(x * 4.45, -PIVOT, 0), 0.13, BLUE)
	var rods := hanger.mesh()
	for end in [0.0, PI]: # Seen from both banks alike: z points at the middle of the canal.
		var bank := Node3D.new()
		bank.transform = Transform3D(Basis(Vector3.UP, end), Basis(Vector3.UP, end) * Vector3(0, -rise, -HINGE))
		add_child(bank)
		_add(bank, fixed, "Bank")
		var turn := Node3D.new()
		bank.add_child(turn)
		leaves.append(turn)
		_add(turn, leaf, "Leaf")
		turn = Node3D.new()
		turn.position.y = PIVOT
		bank.add_child(turn)
		beams.append(turn)
		_add(turn, beam, "Beams")
		turn = Node3D.new()
		bank.add_child(turn)
		hangers.append(turn)
		_add(turn, rods, "Hangers")
		_boom(bank)
		var pose := transform * bank.transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0, PIVOT + 2.32, -1.04)) # Above the counterweight, or you could not read it from the road.
		kit._panel(pose, Vector2(8.6, 0.86), BLUE, [["RONDE VAN VLAANDEREN BRUG", 0.43, 130]])
	_keeper()
	_build_boat()
	kit.commit("Drawbridge", 700.0)
	_show()

func _add(parent: Node3D, mesh: Mesh, label: String, view := 900.0) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = _kit.paint("plain")
	node.visibility_range_end = view
	parent.add_child(node)

func _road(z: float) -> float:
	var f := clampf(-z, 0.0, _heights.size() - 1.001)
	return lerpf(_heights[int(f)], _heights[int(f) + 1], f - int(f))

## Quay, pier, portal and the part of the deck that never moves.
func _bank() -> ArrayMesh:
	var out := Kit.Batch.new()
	var low := _kit.route.data.canal_y - position.y + 0.5 as float
	var deep := low - 4.0
	# The quay: level under the road, sloping down beside it like the verges behind it.
	var line := [Vector2(-12.5, low), Vector2(-7.4, -0.03), Vector2(7.4, -0.03), Vector2(12.5, low)]
	for i in 3:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		for step in 5: # Courses of stone.
			var y0 := lerpf(deep, 0.0, step / 5.0)
			var y1 := lerpf(deep, 0.0, (step + 1) / 5.0)
			out.quad(Vector3(a.x, minf(y0, a.y), -4.6), Vector3(b.x, minf(y0, b.y), -4.6), Vector3(b.x, minf(y1, b.y), -4.6), Vector3(a.x, minf(y1, a.y), -4.6), Vector3.BACK, STONE.darkened(0.05 * (step % 2) + 0.03 * i))
		for step in 6: # The top follows the road.
			var z0 := lerpf(-4.6, -10.5, step / 6.0)
			var z1 := lerpf(-4.6, -10.5, (step + 1) / 6.0)
			var on := [a.y + _road(z0) * float(a.y > low), b.y + _road(z0) * float(b.y > low), b.y + _road(z1) * float(b.y > low), a.y + _road(z1) * float(a.y > low)]
			out.quad(Vector3(a.x, on[0], z0), Vector3(b.x, on[1], z0), Vector3(b.x, on[2], z1), Vector3(a.x, on[3], z1), Vector3.UP, STONE.lightened(0.08))
		out.quad(Vector3(a.x, a.y - 0.02, -4.5), Vector3(b.x, b.y - 0.02, -4.5), Vector3(b.x, b.y - 0.32, -4.5), Vector3(a.x, a.y - 0.32, -4.5), Vector3.BACK, Color("b9b3a4"))
	for x in [-12.5, 12.5]: out.quad(Vector3(x, deep, -4.6), Vector3(x, deep, -10.5), Vector3(x, low, -10.5), Vector3(x, low, -4.6), Vector3(x, 0, 0), STONE.darkened(0.08))
	# The pier, with a sharp nose for the current that is not there.
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, deep, -1.4)), Vector3(12.4, -deep - 0.62, 3.0), STONE)
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, -0.72, -1.4)), Vector3(12.9, 0.2, 3.3), Color("b9b3a4"))
	for x in [-1.0, 1.0]:
		var tip := Vector3(x * 8.0, 0, -1.4)
		for z in [-2.9, 0.1]:
			var root := Vector3(x * 6.2, 0, z)
			out.quad(root + Vector3.UP * deep, tip + Vector3.UP * deep, tip + Vector3.UP * -0.62, root + Vector3.UP * -0.62, Vector3(x, 0, z + 1.4), STONE.darkened(0.04))
		out.triangle(Vector3(x * 6.2, -0.62, -2.9), Vector3(x * 6.2, -0.62, 0.1), tip + Vector3.UP * -0.62, Vector3.UP, Color("b9b3a4"))
		# Piles that keep ships off the pier.
		for pile in [9.6, 13.4, 17.6]:
			for k in 3:
				var foot := Vector3(x * pile + 0.34 * cos(k * TAU / 3.0), deep, -0.2 + 0.34 * sin(k * TAU / 3.0))
				out.bar(foot, Vector3(x * pile + 0.1 * cos(k * TAU / 3.0), low + 2.1, -0.2 + 0.1 * sin(k * TAU / 3.0)), 0.34, Color("4a4034"))
			out.block(Transform3D(Basis.IDENTITY, Vector3(x * pile, low + 1.75, -0.2)), Vector3(0.62, 0.4, 0.62), WHITE)
		# Beside the fixed deck: girder, kerb and railing.
		var edge: float = x * HALF
		out.quad(Vector3(edge, -0.8, -9.4), Vector3(edge, -0.8, -0.02), Vector3(edge, 0.13, -0.02), Vector3(edge, 0.13 + _road(-9.4), -9.4), Vector3(x, 0, 0), WHITE)
		_kerb(out, x, -9.4, -4.7, _road(-9.4), _road(-4.7))
		_kerb(out, x, -4.7, -0.02, _road(-4.7), 0.0)
		# The portal.
		var post := Vector3(x * 4.95, 0, -0.78)
		out.block(Transform3D(Basis.IDENTITY, post + Vector3.UP * -0.6), Vector3(0.62, PIVOT + 3.7, 0.56), WHITE)
		out.block(Transform3D(Basis.IDENTITY, post + Vector3.UP * -0.6), Vector3(0.86, 1.5, 0.8), BLUE)
		out.block(Transform3D(Basis.IDENTITY, post + Vector3.UP * (PIVOT + 3.1)), Vector3(0.84, 0.16, 0.78), BLUE)
		out.block(Transform3D(Basis.IDENTITY, Vector3(x * 4.95, PIVOT - 0.3, -0.25)), Vector3(0.4, 0.6, 0.8), BLUE)
		out.bar(post + Vector3.UP * (PIVOT - 0.4), Vector3(x * 4.95, 0.0, -6.6), 0.24, WHITE)
		out.bar(Vector3(x * 4.7, PIVOT + 0.9, -0.78), Vector3(x * 3.3, PIVOT + 2.45, -0.78), 0.2, WHITE)
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, PIVOT + 2.4, -0.78)), Vector3(9.4, 0.62, 0.42), WHITE)
	return out.mesh()

func _kerb(out: Kit.Batch, x: float, from: float, to: float, y0: float, y1: float) -> void:
	var tread := func(across: float, z: float, up: float) -> Vector3: return Vector3(x * across, lerpf(y0, y1, inverse_lerp(from, to, z)) + up, z)
	out.quad(tread.call(3.2, from, 0.13), tread.call(3.2, to, 0.13), tread.call(HALF, to, 0.13), tread.call(HALF, from, 0.13), Vector3.UP, Color("6d6457"))
	out.quad(tread.call(3.2, from, -0.05), tread.call(3.2, to, -0.05), tread.call(3.2, to, 0.13), tread.call(3.2, from, 0.13), Vector3(-x, 0, 0), WHITE)
	var count := roundi((to - from) / 1.55)
	for i in count + 1:
		var z := lerpf(from + 0.1, to - 0.1, float(i) / count)
		out.bar(tread.call(3.98, z, 0.1), tread.call(3.98, z, 1.12), 0.08, WHITE)
	for up in [0.62, 1.12]: out.bar(tread.call(3.98, from + 0.1, up), tread.call(3.98, to - 0.1, up), 0.075, WHITE)

func _leaf(rise: float) -> ArrayMesh:
	var out := Kit.Batch.new()
	var long := HINGE - 0.012
	var boards := 26
	for i in boards: # Oak planks across, seldom twice the same.
		var z0 := long * i / boards
		var z1 := long * (i + 1) / boards
		var y0 := rise * z0 / HINGE
		var y1 := rise * z1 / HINGE
		out.quad(Vector3(-3.2, y0, z0), Vector3(3.2, y0, z0), Vector3(3.2, y1, z1), Vector3(-3.2, y1, z1), Vector3.UP, Color("6f6554").darkened(0.05 + 0.16 * fposmod(i * 0.618, 1.0)))
	for x in [-1.0, 1.0]:
		_kerb(out, x, 0.02, long, 0.0, rise)
		var edge: float = x * HALF
		out.quad(Vector3(edge, -0.55, 0.0), Vector3(edge, -0.42, long), Vector3(edge, 0.13 + rise, long), Vector3(edge, 0.13, 0.0), Vector3(x, 0, 0), WHITE)
		out.block(Transform3D(Basis.IDENTITY, Vector3(x * 4.3, -0.24, REACH)), Vector3(0.5, 0.36, 0.34), BLUE)
	# What you see of it while it stands up: the girders underneath and the striped tip.
	out.quad(Vector3(-HALF, -0.42, 0.0), Vector3(HALF, -0.42, 0.0), Vector3(HALF, -0.36, long), Vector3(-HALF, -0.36, long), Vector3.DOWN, Color("5b6468"))
	for x in [-2.9, -1.0, 1.0, 2.9]: out.bar(Vector3(x, -0.5, 0.1), Vector3(x, -0.44, long - 0.1), 0.22, Color("c9ccc6"))
	for z in [1.2, 4.2, 7.2, 10.2]: out.bar(Vector3(-4.0, -0.48, z), Vector3(4.0, -0.48, z), 0.2, Color("c9ccc6"))
	for i in 12:
		var a := lerpf(-HALF, HALF, i / 12.0)
		var b := lerpf(-HALF, HALF, (i + 1) / 12.0)
		out.quad(Vector3(a, -0.42, long), Vector3(b, -0.42, long), Vector3(b, rise, long), Vector3(a, rise, long), Vector3.BACK, RED if i % 2 else WHITE)
	return out.mesh()

func _beam() -> ArrayMesh:
	var out := Kit.Batch.new()
	for x in [-1.0, 1.0]:
		out.bar(Vector3(x * 4.45, 0, -TAIL), Vector3(x * 4.45, 0, 1.0), 0.52, WHITE)
		out.bar(Vector3(x * 4.45, 0, 1.0), Vector3(x * 4.45, 0, REACH + 0.25), 0.36, WHITE)
	for item in [[REACH, REACH], [6.2, 6.2], [2.6, 2.6], [2.6, 6.2], [6.2, 2.6]]: out.bar(Vector3(-4.45, 0, item[0]), Vector3(4.45, 0, item[1]), 0.17, WHITE)
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, -0.75, -TAIL)), Vector3(9.5, 1.15, 1.5), BLUE)
	return out.mesh()

## Two half booms and a red lamp on this side.
func _boom(bank: Node3D) -> void:
	for x in [-1.0, 1.0]:
		var foot := Vector3(x * 4.3, 0, -10.7)
		var out := Kit.Batch.new()
		out.block(Transform3D(Basis.IDENTITY, foot - Vector3.UP * 0.3), Vector3(0.42, 1.35, 0.42), WHITE)
		var mast := foot + Vector3(x * 0.55, 0, 0)
		out.bar(mast - Vector3.UP * 0.3, mast + Vector3.UP * 2.6, 0.1, Color("aeb4b4"))
		out.block(Transform3D(Basis.IDENTITY, mast + Vector3(0, 1.9, -0.08)), Vector3(0.5, 0.62, 0.1), Color("1a1c1e"))
		_add(bank, out.mesh(), "Boom post", 260.0)
		var disc := CylinderMesh.new()
		disc.top_radius = 0.16
		disc.bottom_radius = 0.16
		disc.height = 0.05
		disc.radial_segments = 16
		disc.rings = 0
		var lamp := MeshInstance3D.new()
		lamp.mesh = disc
		lamp.rotation.x = PI * 0.5
		lamp.position = mast + Vector3(0, 2.21, -0.15)
		lamp.visibility_range_end = 260.0
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lamp.material_override = glow
		lamps.append(glow)
		bank.add_child(lamp)
		var turn := Node3D.new()
		turn.position = foot + Vector3(0, 0.98, 0)
		turn.set_meta("side", x)
		bank.add_child(turn)
		booms.append(turn)
		out = Kit.Batch.new()
		for i in 7: out.block(Transform3D(Basis.IDENTITY, Vector3(-x * (i + 0.5) * 0.6, 0, 0)), Vector3(0.6, 0.13, 0.07), RED if i % 2 == 0 else Color("f6f6f2"))
		out.block(Transform3D(Basis.IDENTITY, Vector3(x * 0.45, -0.08, 0)), Vector3(0.5, 0.3, 0.22), Color("4a4e50"))
		_add(turn, out.mesh(), "Boom", 260.0)

## His house on the quay, and himself outside: this he does not see every day.
func _keeper() -> void:
	var o := Vector3(-9.6, -0.1, -HINGE - 7.4)
	var out := Kit.Batch.new()
	var place := func(x: float, y: float, z: float) -> Transform3D: return Transform3D(Basis.IDENTITY, o + Vector3(x, y, z))
	out.block(place.call(0, -5.0, 0), Vector3(4.6, 5.0, 4.8), STONE)
	out.block(place.call(0, 0, 0), Vector3(5.0, 0.12, 5.2), Color("b9b3a4"))
	out.block(place.call(-0.4, 0.12, 0), Vector3(3.2, 0.9, 3.2), WHITE)
	out.block(place.call(-0.4, 1.02, 0), Vector3(3.1, 1.25, 3.1), Color("2f3f4a"))
	for x in [-1.95, -0.4, 1.15]:
		for z in [-1.55, 0.0, 1.55]:
			if x != -0.4 or z != 0.0: out.block(place.call(x, 1.02, z), Vector3(0.14, 1.25, 0.14), WHITE)
	out.block(place.call(-0.4, 2.27, 0), Vector3(3.24, 0.3, 3.24), WHITE)
	out.block(place.call(-0.4, 2.57, 0), Vector3(4.1, 0.16, 4.1), BLUE)
	out.block(place.call(1.19, 0.12, 0.7), Vector3(0.06, 1.95, 0.85), BLUE)
	_add(self, out.mesh(), "House of the keeper", 420.0)
	_kit.flag(transform * (o + Vector3(-1.9, 2.7, 1.5)), "flanders", 3.4, 1.7)
	var group := {}
	_kit.Crowd.add_to_group(group, "stand_m_cheer", transform * Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.5), o + Vector3(1.85, 0.12, -0.7)), _kit.crowd.random_look(_kit.rng))
	_kit._emit(group)

func _build_boat() -> void:
	boat = Node3D.new()
	boat.name = "Sailing boat"
	_kit.add_child(boat)
	var out := Kit.Batch.new()
	var hull := Color("f1f0ea")
	# Ribs from stern to bow: half the width at the deck and at the water, height of the deck.
	var ribs := [[-4.4, 0.95, 0.72, 0.85], [-2.6, 1.3, 1.02, 0.85], [0.0, 1.45, 1.1, 0.9], [2.4, 1.1, 0.72, 1.0], [4.0, 0.5, 0.22, 1.12], [4.9, 0.03, 0.02, 1.2]]
	for i in ribs.size() - 1:
		var a: Array = ribs[i]
		var b: Array = ribs[i + 1]
		for x in [-1.0, 1.0]:
			for part in [[0.0, 0.14, RED], [0.14, 0.72, hull], [0.72, 0.86, BLUE], [0.86, 1.0, hull]]:
				var rib := func(r: Array, t: float) -> Vector3: return Vector3(x * lerpf(r[2], r[1], t), lerpf(-0.15, r[3], t), r[0])
				out.quad(rib.call(a, part[0]), rib.call(b, part[0]), rib.call(b, part[1]), rib.call(a, part[1]), Vector3(x, 0.1, 0.1), part[2])
		out.quad(Vector3(-a[1], a[3], a[0]), Vector3(a[1], a[3], a[0]), Vector3(b[1], b[3], b[0]), Vector3(-b[1], b[3], b[0]), Vector3.UP, Color("b08a58"))
	out.quad(Vector3(-0.95, 0.85, -4.4), Vector3(0.95, 0.85, -4.4), Vector3(0.72, -0.15, -4.4), Vector3(-0.72, -0.15, -4.4), Vector3.FORWARD, hull)
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 0.88, 0.7)), Vector3(1.5, 0.5, 2.6), hull)
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 1.02, 0.7)), Vector3(1.54, 0.2, 2.0), Color("2f3f4a"))
	out.bar(Vector3(0, 0.9, 0.9), Vector3(0, 12.4, 0.9), 0.13, Color("d8d3c4"))
	out.bar(Vector3(0, 2.0, 0.8), Vector3(0.35, 2.0, -3.5), 0.11, Color("d8d3c4"))
	for facing in [1.0, -1.0]: # Mainsail, a little to leeward, and the jib.
		var cloth := Color("f7f4ea") if facing > 0.0 else Color("e6e2d6")
		out.triangle(Vector3(0, 2.15, 0.78), Vector3(0.35, 2.15, -3.4), Vector3(0, 12.0, 0.8), Vector3(facing, 0, 0), cloth)
		out.triangle(Vector3(0, 1.5, 4.7), Vector3(0.5, 1.7, 1.2), Vector3(0, 10.6, 1.0), Vector3(facing, 0, 0), RED if facing > 0.0 else RED.darkened(0.12))
	out.bar(Vector3(0, 1.2, 4.85), Vector3(0, 12.2, 0.95), 0.03, Color("40464a"))
	out.bar(Vector3(0, 0.95, -4.35), Vector3(0, 12.2, 0.9), 0.03, Color("40464a"))
	_add(boat, out.mesh(), "Hull and sails", 700.0)
	skipper = _kit.crowd.multimesh(boat, _kit.crowd._outfit("stand_m_relaxed", 0), [Transform3D(Basis.IDENTITY, Vector3(-0.25, 0.86, -2.6))], [_kit.crowd.random_look(_kit.rng)], "Skipper", 0.0, 90.0)
	skipper.set_meta("wear", _kit.crowd.wear)

## Metres along the canal, before (-) or past the bridge.
func _float(sailed: float) -> void:
	var f := clampf((_under + sailed) / 5.0, 1.0, _course.size() - 2.001)
	var i := int(f)
	var here := _course[i].lerp(_course[i + 1], f - i)
	var ahead := (_course[i + 1] - _course[i - 1]).lerp(_course[mini(i + 2, _course.size() - 1)] - _course[i], f - i).normalized()
	var z := Vector3(ahead.x, 0, ahead.y)
	boat.transform = Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z) * Basis(Vector3.BACK, -0.05 + 0.025 * sin(clock * 1.1)), Vector3(here.x, _kit.route.data.canal_y + 0.04 * sin(clock * 1.7), here.y))

func animate(dt: float, ride: Node) -> void:
	clock += dt
	var race: Vector2 = ride.convoy.bunch(ride.progress)
	var first := race.y
	var last := race.x
	for mover in [ride.convoy.car, ride.convoy.lead, ride.convoy.second]:
		if mover.away or not mover.node.visible: continue
		first = maxf(first, mover.progress)
		last = minf(last, mover.progress)
	_pace = lerpf(_pace, clampf(ride.speed, 6.0, 18.0), clampf(dt / 3.0, 0.0, 1.0))
	var closes_at := _pace * (SECONDS + SPARE) + 15.0
	var left := middle - first
	var shut := left < closes_at and last < middle + OPENS_AFTER
	closing = shut and lifted > 0.0
	if absf(first - _seen) > 40.0: # A new ride: everything in its place.
		lifted = 0.0 if shut else 1.0
		barred = lifted
	_seen = first
	# Booms down before it rises, and up when it lies.
	if shut: lifted = move_toward(lifted, 0.0, dt * maxf(1.0 / SECONDS, lifted * ride.speed / maxf(left - 25.0 - ride.speed * 2.5, 1.0)))
	elif barred >= 1.0: lifted = move_toward(lifted, 1.0, dt / SECONDS)
	barred = move_toward(barred, 0.0 if shut and lifted <= 0.0 else 1.0, dt / 2.2)
	# The boat is through before the bridge comes down, however fast you ride.
	var clear := closes_at + 10.0
	_float(remap(minf(left, 640.0), 640.0, clear, -115.0, 17.0) if left > clear else remap(left, clear, -250.0, 17.0, 215.0))
	if skipper.get_meta("wear") != _kit.crowd.wear:
		skipper.set_meta("wear", _kit.crowd.wear)
		skipper.multimesh.mesh = _kit.crowd._outfit("stand_m_relaxed", 0)
	_show()

func ringing() -> bool: return barred > 0.0 and (lifted > 0.0 and lifted < 1.0 or barred < 1.0)

func _show() -> void:
	var angle := UP * smoothstep(0.0, 1.0, lifted)
	for i in 2:
		leaves[i].rotation.x = -angle
		beams[i].rotation.x = -angle
		hangers[i].position = Vector3(0, PIVOT + sin(angle) * REACH, cos(angle) * REACH)
	for boom in booms: boom.rotation.z = -float(boom.get_meta("side")) * deg_to_rad(84.0) * (1.0 - smoothstep(0.0, 1.0, barred))
	for i in lamps.size():
		var on := barred > 0.0 and fposmod(clock * 1.3 + (i % 2) * 0.5, 1.0) < 0.5
		lamps[i].albedo_color = Color("ff2a1c") if on else Color("3a0d0d")
