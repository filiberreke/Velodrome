extends "res://venues/berlin/berlin_build.gd"
## The infield on a night of the six days: food, a DJ and a crowd on the finish side, the
## boxes of twelve riders along the back straight. Seen from the bend with the stairs the
## finish (+X) is on the left and the boxes are on the right.
const Kiosks := preload("res://branded_kiosks.gd")
const Stairs := preload("res://venues/berlin/berlin_stairs.gd")
const RiderBox := preload("res://rennersboxen/rider_box.gd")
const Bike := preload("res://venues/gent/parked_bike.gd")
const CAR := preload("res://assets/roubaix_tour/race_car.glb")
const SJAMPANJE := preload("res://scenes/bars/SjampanjeBar.tscn")
const PURSOET := preload("res://scenes/bars/PursoetBar.tscn")
const JOURNALIST := preload("res://assets/people/journaliste_regenboog.glb")
const CHAMPION := preload("res://assets/people/renner_europees_kampioen.glb")
const PIZZA := preload("res://assets/people/pizza_vrienden_statafel.glb")
const NIGHT := preload("res://assets/boarding/sechs-tage-berlin-nacht.png")
const MAGENTA := preload("res://assets/boarding/sechs-tage-berlin-magenta.png")
const WURST := preload("res://assets/kiosks/kurvenwurst.png")
const EUROMAX := preload("res://assets/boarding/euromax-boarding.png")

const BOX_X := -14.1
const BOX_PITCH := 3.05
const GATE_HALF := 1.7 ## Opening in the rail, halfway the back straight.
const JURY := Rect2(14.6, -12.6, 4.4, 10.6)
const PITS := Rect2(-19.4, -20.8, 7.2, 41.6)
const STAGE_Z := 37.5

var cabins: Array[Node3D] = []
var official: Node3D
var lap_display: Node3D
var spectator_count := 0
var blockers: Array = [] ## [centre, radius], also filled by the shared kiosks.
var crowd: Crowd
var stairs: Stairs
var simple := false
var density := 0.6
var rng := RandomNumberGenerator.new()
var _boundary := PackedVector2Array()
var _people := {}
var _staff := {}

func build(host: Node3D, profile: Resource, route: RefCounted, kit: Crowd, steps: Stairs, simple_graphics: bool, crowd_density: float) -> void:
	venue = profile
	track = route
	crowd = kit
	stairs = steps
	simple = simple_graphics
	density = crowd_density
	rng.seed = 1909 # The year of the first six-day race in Berlin.
	_rail()
	for node in get_children(): node.set_meta("training_floor", true)
	_boxes()
	_jury()
	if not simple:
		_bar()
		_press()
		_container()
		_food()
		_tables()
	_stage()
	_beach_flags()
	_public()
	crowd.emit_cells(self, _staff, "BerlinStaff", [[0, 0.0, 16.0], [1, 16.0, 0.0]], 16.0)
	lap_display = preload("res://venues/lap_display.gd").build_at_finish(self, track.at(0.0, 0.0), track.outward(0.0))
	official = preload("res://venues/race_official.gd").new()
	official.name = "BerlinRaceOfficial"
	official.game = host
	official.official_lap_m = venue.lap_length_m
	add_child(official)
	official._build_flag_official()

# --- helpers ------------------------------------------------------------------------------------

func _prop(title: String, place: Vector3, yaw: float, recolour := {}, room := 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Berlin_" + title
	node.mesh = crowd.prop(title)
	node.position = place
	node.rotation.y = yaw
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in node.mesh.get_surface_count():
		var paint := node.mesh.surface_get_material(i) as StandardMaterial3D
		if paint == null or not recolour.has(paint.resource_name): continue
		var fresh := paint.duplicate() as StandardMaterial3D
		fresh.albedo_color = Color(recolour[paint.resource_name])
		node.set_surface_override_material(i, fresh)
	add_child(node)
	if room > 0.0: _keep_free(place, room)
	return node

func _keep_free(place: Vector3, radius: float) -> void: blockers.append([Vector2(place.x, place.z), radius])

func _member(variant: String, place: Vector3, yaw: float, shirt := "", accent := 0.12) -> void:
	var look: Array = crowd.random_look(rng) if shirt.is_empty() else crowd.staff_look(rng, Color(shirt), accent)
	Crowd.add_to_group(_staff, variant, Transform3D(Basis(Vector3.UP, yaw), place), look)

func _guest(variant: String, place: Vector3, yaw: float) -> void:
	Crowd.add_to_group(_people, variant, Transform3D(Basis(Vector3.UP, yaw), place), crowd.random_look(rng))
	spectator_count += 1
	_keep_free(place, 0.42)

static func _yaw(direction: Vector3) -> float: return atan2(direction.x, direction.z)

func _free(p: Vector2, room := 0.3) -> bool:
	if not Geometry2D.is_point_in_polygon(p, _boundary) or JURY.has_point(p) or PITS.has_point(p): return false
	if stairs.covers(p, 0.2): return false
	for item in blockers:
		if p.distance_to(item[0]) < float(item[1]) + room: return false
	return true

# --- edge ---------------------------------------------------------------------------------------

## Glass between leaning posts, with a wooden handrail.
func _rail() -> void:
	var glass := batch("glass")
	var steel := batch("steel")
	var wood := batch("plain")
	var lap: float = venue.lap_length_m
	var count := 125
	for i in count:
		var s0 := lap * i / count
		var s1 := lap * (i + 1) / count
		var a := edge(s0, RAIL)
		var b := edge(s1, RAIL)
		if a.x < 0.0 and absf((a.z + b.z) * 0.5) < GATE_HALF: continue
		var up := Vector3.UP
		var gap := (b - a) * 0.03
		glass.quad(a + gap + up * 0.10, b - gap + up * 0.10, b - gap + up * 1.02, a + gap + up * 1.02, -track.outward(s0), Color(0.72, 0.84, 0.88, 0.20))
		wood.bar(a + up * 1.13, b + up * 1.13, 0.085, Color("c67a24"))
		steel.bar(a, a + up * 1.10, 0.06, Color("c3cacd"))
		steel.bar(a + up * 0.06, b + up * 0.06, 0.05, Color("9aa2a6"))
	for side in [-1.0, 1.0]: # Posts of the gate.
		steel.bar(Vector3(edge(lap * 0.5, RAIL).x, 0, side * GATE_HALF), Vector3(edge(lap * 0.5, RAIL).x, 1.16, side * GATE_HALF), 0.09, Color("c3cacd"))
	commit("BerlinRail")

func _boxes() -> void:
	for i in 12:
		var box := RiderBox.new()
		box.name = "BerlinRiderBox%02d" % (i + 1)
		box.country = RiderBox.COUNTRIES[[4, 0, 1, 6, 5, 2, 3, 9, 12, 13, 16, 17][i]] # The hosts first.
		box.visual_seed = 1909 + i
		box.include_equipment = false
		box.include_barriers = false
		box.curtain_open = [0.90, 0.84, 0.76, 0.88][i % 4]
		var row := i % 6
		box.position = Vector3(BOX_X, 0, (1.0 if i < 6 else -1.0) * (GATE_HALF + 1.75 + row * BOX_PITCH))
		box.rotation.y = -PI / 2 # The curtains open towards the track.
		add_child(box)
		cabins.append(box)
	var out := batch("plain")
	var steel := batch("steel")
	for side in [-1.0, 1.0]:
		for i in 6:
			var z: float = side * (GATE_HALF + 1.75 + i * BOX_PITCH)
			if i % 2 == 0: # Rollers with a bicycle ...
				out.block(Transform3D(Basis.IDENTITY, Vector3(-17.8, 0.0, z)), Vector3(0.62, 0.10, 1.45), Color("2b3a46"))
				for dz in [-0.5, -0.28, 0.42]: out.block(Transform3D(Basis.IDENTITY, Vector3(-17.8, 0.09, z + dz)), Vector3(0.54, 0.12, 0.12), Color("a9b2b6"))
				if not simple: Bike.build(self, Vector3(-17.8, 0.13, z), 0.0)
			else: # ... or a bench with tools.
				out.block(Transform3D(Basis.IDENTITY, Vector3(-17.7, 0.80, z)), Vector3(0.62, 0.06, 1.7), Color("c9a66c"))
				for dz in [-0.75, 0.75]: steel.bar(Vector3(-17.7, 0, z + dz), Vector3(-17.7, 0.80, z + dz), 0.06, Color("7f888c"))
				out.block(Transform3D(Basis.IDENTITY, Vector3(-17.7, 0.86, z - 0.4)), Vector3(0.34, 0.24, 0.52), Color("b03228"))
				out.block(Transform3D(Basis.IDENTITY, Vector3(-17.7, 0.86, z + 0.4)), Vector3(0.28, 0.12, 0.34), Color("2d3a44"))
			# Behind the bench or beside the rollers: the path along the boxes stays free.
			var place := Vector3(-17.95, 0, z + 1.35 * side) if i % 2 == 0 else Vector3(-18.45, 0, z)
			_member("staff_mechanic" if i % 2 else "staff_mechanic_f", place, PI * 0.5 if i % 2 else (PI if side > 0.0 else 0.0), ["d8402f", "e8b83a", "2e6fb7", "f0f0ea"][i % 4], 0.2)
	# Fence between the riders and the party, open at the gate.
	for side in [-1.0, 1.0]:
		var a := Vector3(-12.3, 0, side * (GATE_HALF + 0.2))
		var b := Vector3(-12.3, 0, side * (GATE_HALF + 1.75 + 5.6 * BOX_PITCH))
		_fence(steel, a, b)
		_fence(steel, b, Vector3(-19.0, 0, b.z))
	commit("BerlinPits")

func _fence(out: Batch, a: Vector3, b: Vector3) -> void:
	var grey := Color("aab2b6")
	for height in [0.18, 1.05]: out.bar(a + Vector3.UP * height, b + Vector3.UP * height, 0.04, grey)
	var count := maxi(2, roundi(a.distance_to(b) / 0.26))
	for i in count + 1: out.bar(a.lerp(b, float(i) / count) + Vector3.UP * (0.0 if i % 9 == 0 else 0.18), a.lerp(b, float(i) / count) + Vector3.UP * 1.05, 0.045 if i % 9 == 0 else 0.022, grey)

func _jury() -> void:
	var finish: Vector3 = track.at(0.0, 0.0)
	var out := batch("plain")
	var steel := batch("steel")
	_fence(steel, Vector3(JURY.position.x, 0, JURY.position.y), Vector3(JURY.position.x, 0, JURY.end.y))
	for z in [JURY.position.y, JURY.end.y]: _fence(steel, Vector3(JURY.position.x, 0, z), Vector3(JURY.end.x - 0.1, 0, z))
	for part in [[-2.4, 3.2], [2.0, 2.2]]:
		var middle := Vector3(16.6, 0, finish.z + part[0])
		out.block(Transform3D(Basis.IDENTITY, middle + Vector3.UP * 0.74), Vector3(0.75, 0.06, part[1]), Color("dcdad2"))
		out.block(Transform3D(Basis.IDENTITY, middle), Vector3(0.68, 0.74, part[1] - 0.06), Color("1c2026"))
		picture("BerlinJuryCloth", MAGENTA, Transform3D(facing(Vector3.RIGHT), middle + Vector3(0.36, 0.38, 0)), Vector2(minf(part[1] - 0.2, 1.8), minf(part[1] - 0.2, 1.8) / 3.0), 0.1)
		for i in roundi(part[1] / 1.1):
			var z: float = middle.z - part[1] * 0.5 + 0.55 + i * 1.08
			out.block(Transform3D(Basis.IDENTITY, Vector3(16.62, 0.80, z)), Vector3(0.26, 0.02, 0.38), Color("2a3138"))
			out.block(Transform3D(Basis(Vector3.BACK, 0.2), Vector3(16.78, 0.81, z)), Vector3(0.02, 0.27, 0.38), Color("1a2026"))
			out.block(Transform3D(Basis.IDENTITY, Vector3(15.72, 0.42, z)), Vector3(0.44, 0.06, 0.44), Color("3a4148"))
			out.block(Transform3D(Basis.IDENTITY, Vector3(15.50, 0.46, z)), Vector3(0.05, 0.48, 0.44), Color("3a4148"))
			_member("seat_m_relaxed" if i % 2 else "seat_f_phone", Vector3(15.72, 0, z), PI * 0.5, "2c4f86")
	_member("staff_official_m", Vector3(17.9, 0, finish.z + 1.9), PI * 0.5, "2c4f86")
	_member("staff_official_f", Vector3(17.7, 0, finish.z - 2.6), PI * 0.5 + 0.3, "2c4f86")
	for z in [-3.4, 3.4]: _member("staff_photographer", Vector3(18.4, 0, finish.z + z), PI * 0.5 + z * 0.16, "2b2d33", 0.1)
	# The bell of the last lap on its bracket.
	steel.bar(Vector3(18.5, 0, finish.z - 0.6), Vector3(18.5, 1.65, finish.z - 0.6), 0.055, Color("67777c"))
	steel.bar(Vector3(18.5, 1.65, finish.z - 0.6), Vector3(18.85, 1.65, finish.z - 0.6), 0.055, Color("67777c"))
	commit("BerlinJury")
	var shape := CylinderMesh.new()
	shape.top_radius = 0.09
	shape.bottom_radius = 0.20
	shape.height = 0.25
	shape.radial_segments = 20
	var bell := MeshInstance3D.new()
	bell.name = "FinishBell"
	bell.mesh = shape
	bell.material_override = mat("bd9b4e", 0.55)
	bell.position = Vector3(18.85, 1.52, finish.z - 0.6)
	add_child(bell)
	_prop("tv_camera", Vector3(18.0, 0, finish.z + 4.0), _yaw(Vector3(0.5, 0, -1)))
	_member("staff_photographer", Vector3(17.75, 0, finish.z + 4.5), _yaw(Vector3(0.5, 0, -1)), "1d2430", 0.1)

## Through the gate, along the strip with the benches, to the front of a box.
func way_to_box(target: Vector3) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-18.6, 0.15, 0.0), Vector3(-16.4, 0.15, 0.0), Vector3(-16.4, 0.15, target.z), target])

# --- party --------------------------------------------------------------------------------------

## The long white bar with blue light, left in the photograph.
func _bar() -> void:
	var out := batch("plain")
	var glow := batch("lamps")
	var origin := Vector3(11.4, 0, -27.5)
	for part in [[Vector3.ZERO, Vector3(7.2, 1.06, 0.85)], [Vector3(-3.2, 0, 1.6), Vector3(0.85, 1.06, 2.6)]]:
		out.block(Transform3D(Basis.IDENTITY, origin + part[0] + Vector3.UP * 0.14), part[1] - Vector3(0, 0.14, 0), Color("e9ecef"))
		out.block(Transform3D(Basis.IDENTITY, origin + part[0] + Vector3.UP * part[1].y), Vector3(part[1].x + 0.16, 0.07, part[1].z + 0.16), Color("f8f8f5"))
		glow.block(Transform3D(Basis.IDENTITY, origin + part[0] + Vector3.UP * 0.02), Vector3(part[1].x + 0.06, 0.12, part[1].z + 0.06), Color("3d7dff"))
	for i in 9: # Taps, glasses, warming lamps.
		var p := origin + Vector3(-3.0 + i * 0.74, 1.13, 0.05)
		if i % 3 == 0:
			batch("steel").bar(p, p + Vector3.UP * 0.62, 0.07, Color("d6b46a"))
			batch("steel").bar(p + Vector3.UP * 0.62, p + Vector3(0, 0.62, -0.28), 0.06, Color("d6b46a"))
			glow.block(Transform3D(Basis.IDENTITY, p + Vector3(0, 0.54, -0.28)), Vector3(0.10, 0.07, 0.10), Color("ffc46b"))
		for k in 4: out.block(Transform3D(Basis.IDENTITY, p + Vector3(0.14 + k * 0.10, 0, -0.2 + 0.13 * (k % 2))), Vector3(0.07, 0.17, 0.07), Color("e6b13e") if (i + k) % 3 else Color("f5e6c0"))
	commit("BerlinBar")
	picture("BerlinBarFront", NIGHT, Transform3D(facing(Vector3.FORWARD), origin + Vector3(0.6, 0.62, -0.435)), Vector2(2.4, 0.8), 0.5)
	for x in [-1.9, 0.2, 2.2]: _member("staff_vendor_m" if x < 0.0 else "staff_vendor_f", origin + Vector3(x, 0, 0.95), PI, "20242c", 0.0)
	for i in 8:
		if rng.randf() < density + 0.2: _guest(Crowd.STANDING[(i * 3) % Crowd.STANDING.size()], origin + Vector3(-3.0 + i * 0.86, 0, -1.05 - 0.35 * (i % 2)), rng.randf_range(-0.4, 0.4))
	for x in [-2.6, 0.0, 2.6]: _keep_free(origin + Vector3(x, 0, 0.4), 1.6)

## Wall with logos, a rider and the reporter in front of it.
func _press() -> void:
	var stand := Node3D.new()
	stand.name = "BerlinInterviews"
	stand.position = Vector3(5.2, 0, -28.4)
	stand.rotation.y = PI
	add_child(stand)
	preload("res://podium_sponsor_wall.gd").build(stand)
	box("BackdropCore", Vector3(0, 1.4, -0.89), Vector3(3.6, 2.4, 0.10), mat("243b55"), stand)
	for item in [[JOURNALIST, Vector3(-0.48, 0, 0.1), PI * 0.5 - 0.5], [CHAMPION, Vector3(0.62, 0, 0.1), -PI * 0.5 + 0.6]]:
		var figure := (item[0] as PackedScene).instantiate() as Node3D
		figure.position = item[1]
		figure.rotation.y = item[2]
		stand.add_child(figure)
	var camera := Vector3(5.6, 0, -31.6)
	_prop("tv_camera", camera, _yaw(Vector3(5.2, 0, -28.5) - camera))
	_member("staff_photographer", camera + Vector3(0.1, 0, -0.55), 0.0, "1d2430", 0.1)
	for x in [-1.2, 0.0, 1.2]: _keep_free(Vector3(5.2 + x, 0, -28.4), 1.5)
	_keep_free(camera, 1.0)
	# The camera for the first bend, on the platform between the stairs.
	var front: float = stairs.top_z - stairs.PLATFORM_LENGTH
	_prop("tv_camera", Vector3(0.5, 0.01, front + 0.9), _yaw(Vector3(0.5, 0, -1)))
	_member("staff_photographer", Vector3(0.24, 0.01, front + 1.45), _yaw(Vector3(0.5, 0, -1)), "1d2430", 0.1)
	_member("staff_official_f", Vector3(-1.0, 0.01, front + 1.7), PI - 0.4, "c8106e", 0.1)

## Open white container with the red car of the race director, right in the photograph.
func _container() -> void:
	var place := Transform3D(Basis(Vector3.UP, -0.42), Vector3(-10.4, 0, -28.2))
	var out := batch("plain")
	var glow := batch("lamps")
	var white := Color("dfe3e4")
	var size := Vector3(6.0, 2.75, 3.0)
	out.block(place, Vector3(size.x, 0.14, size.z), Color("3b4247"))
	out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, 0, size.z * 0.5)), Vector3(size.x, size.y, 0.10), white)
	for x in [-1.0, 1.0]: out.block(place * Transform3D(Basis.IDENTITY, Vector3(x * size.x * 0.5, 0, 0)), Vector3(0.10, size.y, size.z), white)
	out.block(place * Transform3D(Basis.IDENTITY, Vector3(0, size.y, 0)), Vector3(size.x + 0.1, 0.12, size.z + 0.1), white)
	for i in 14: out.block(place * Transform3D(Basis.IDENTITY, Vector3(-2.8 + i * 0.43, 0.15, size.z * 0.5 + 0.06)), Vector3(0.14, size.y - 0.3, 0.05), white.darkened(0.12))
	glow.block(place * Transform3D(Basis.IDENTITY, Vector3(0, 0.16, size.z * 0.5 - 0.09)), Vector3(size.x - 0.2, size.y - 0.3, 0.03), Color("1c7f74"))
	for z in [-0.9, 0.3]: glow.block(place * Transform3D(Basis.IDENTITY, Vector3(0, size.y - 0.08, z)), Vector3(size.x - 0.5, 0.05, 0.10), Color("d5fff2"))
	commit("BerlinContainer")
	picture("BerlinContainerScreen", EUROMAX, place * Transform3D(facing(Vector3.FORWARD), Vector3(-1.2, 1.55, size.z * 0.5 - 0.13)), Vector2(3.0, 1.0), 0.8)
	var car := CAR.instantiate() as Node3D
	car.name = "BerlinRaceCar"
	car.transform = place * Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.25), Vector3(0.5, 0.02, -3.0))
	add_child(car)
	for x in [-2.4, 0.0, 2.4]: _keep_free(place * Vector3(x, 0, 0), 1.9)
	for x in [-1.4, 0.4, 2.2]: _keep_free(place * Vector3(x, 0, -3.0), 1.5)

func _food() -> void:
	var kit := Kiosks.new()
	kit.host = self
	# The Berlin speciality: a dark tent with warm lamps.
	var wurst: Node3D = kit._root("Kurvenwurst", Vector3(-5.0, 0, -23.6)) # Beside the line of the ramp.
	wurst.rotation.y = PI
	_wurst(wurst)
	var fries: Node3D = kit._root("ChassePatate", Vector3(12.6, 0, 13.5))
	fries.rotation.y = -PI * 0.5
	kit._fries(fries)
	kit._batch_static(fries)
	var coffee: Node3D = kit._root("Kopwerk", Vector3(-7.0, 0, 27.0))
	kit._coffee(coffee)
	kit._batch_static(coffee)
	for item in [[SJAMPANJE, Vector3(11.0, 0, 26.0), 0.0], [PURSOET, Vector3(-8.6, 0, 16.0), PI * 0.5]]:
		var bar := (item[0] as PackedScene).instantiate() as Node3D
		bar.position = item[1]
		bar.rotation.y = item[2]
		add_child(bar)
	for spot in [Vector3(-5, 0, -23.2), Vector3(12.6, 0, 13.5), Vector3(-7, 0, 27), Vector3(11, 0, 26), Vector3(-8.6, 0, 16)]: _keep_free(spot, 3.0)
	# Queues.
	for line in [[Vector3(-4.6, 0, -26.6), Vector3(0.25, 0, -0.85), 0.0, 4], [Vector3(10.0, 0, 13.2), Vector3(-0.85, 0, 0.2), PI * 0.5, 5], [Vector3(-7.4, 0, 30.4), Vector3(0.3, 0, 0.8), PI, 3]]:
		for i in line[3]:
			if rng.randf() < density + 0.25: _guest(Crowd.STANDING[(i * 5 + 1) % Crowd.STANDING.size()], line[0] + line[1] * i, line[2] + rng.randf_range(-0.3, 0.3))

func _wurst(stand: Node3D) -> void:
	var out := batch("plain")
	var glow := batch("lamps")
	var black := Color("1d1f22")
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.0)), Vector3(4.6, 1.02, 0.6), Color("8e1f1a"))
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 1.02, 1.04)), Vector3(4.8, 0.07, 0.80), Color("cda066"))
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.7)), Vector3(4.6, 2.3, 0.08), Color("3a1512"))
	for x in [-2.3, 2.3]:
		for z in [-1.7, 1.3]: batch("steel").bar(Vector3(x, 0, z), Vector3(x, 2.35, z), 0.07, Color("9da5a8"))
	var corners := [Vector3(-2.5, 2.35, -1.9), Vector3(2.5, 2.35, -1.9), Vector3(2.5, 2.35, 1.6), Vector3(-2.5, 2.35, 1.6)]
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		out.triangle(a, b, Vector3(0, 3.25, -0.15), (a + b) * 0.5 + Vector3.UP * 2.0, black)
		out.triangle(a, b, Vector3(0, 3.23, -0.15), Vector3.DOWN, Color("4a2a20"))
		out.quad(a - Vector3.UP * 0.22, b - Vector3.UP * 0.22, b, a, (a + b) * 0.5 * Vector3(1, 0, 1), Color("a02a22"))
	for x in [-1.6, -0.5, 0.6, 1.7]:
		batch("steel").bar(Vector3(x, 2.4, 0.7), Vector3(x, 1.95, 0.7), 0.02, black)
		glow.block(Transform3D(Basis.IDENTITY, Vector3(x, 1.84, 0.7)), Vector3(0.20, 0.13, 0.20), Color("ffc163"))
	# The grill, with sausages in rows.
	out.block(Transform3D(Basis.IDENTITY, Vector3(-0.7, 0.70, -0.5)), Vector3(2.2, 0.32, 0.9), Color("5a6165"))
	glow.block(Transform3D(Basis.IDENTITY, Vector3(-0.7, 1.02, -0.5)), Vector3(2.1, 0.015, 0.8), Color("7a2a10"))
	for i in 12: out.bar(Vector3(-1.62 + i * 0.165, 1.07, -0.8), Vector3(-1.62 + i * 0.165, 1.07, -0.25), 0.07, Color("a8562a").darkened(0.1 * (i % 3)))
	for x in [-1.8, -1.4, 0.9, 1.3]: # Paper trays on the counter.
		out.block(Transform3D(Basis.IDENTITY, Vector3(x, 1.09, 1.1)), Vector3(0.26, 0.05, 0.17), Color("f3ead6"))
		out.block(Transform3D(Basis.IDENTITY, Vector3(x, 1.14, 1.1)), Vector3(0.20, 0.04, 0.11), Color("b5371f"))
	commit("Wurst", stand)
	picture("WurstSign", WURST, Transform3D(Basis.IDENTITY, Vector3(0, 2.92, 1.66)), Vector2(3.6, 1.2), 0.55, stand)
	picture("WurstCounter", WURST, Transform3D(Basis.IDENTITY, Vector3(0, 0.52, 1.305)), Vector2(2.4, 0.8), 0.25, stand)
	for x in [-0.9, 0.8]:
		var place := stand.transform * Vector3(x, 0, 0.35)
		_member("staff_vendor_m" if x < 0.0 else "staff_vendor_f", place, stand.rotation.y, "f4efe2", 0.55)

## Standing tables with a green light, in lines across the floor.
func _tables() -> void:
	var out := batch("plain")
	var glow := batch("lamps")
	var spots: Array[Vector3] = []
	for z in [-15.5, -9.5, 7.0, 13.0, 19.0]:
		for x in [-7.5, -2.5, 2.5, 7.5]:
			var p := Vector3(x + 1.0, 0, z)
			if _clear(p, 1.3) and Stairs.from_lines(Vector2(p.x, p.z)) > 2.1: spots.append(p) # Not where riders cross.
	for index in spots.size():
		var p := spots[index]
		for i in 10:
			var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 10.0) * 0.40
			var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 10.0) * 0.40
			out.triangle(p + Vector3.UP * 1.12, p + a + Vector3.UP * 1.12, p + b + Vector3.UP * 1.12, Vector3.UP, Color("ece9df"))
			out.quad(p + a + Vector3.UP * 0.4, p + b + Vector3.UP * 0.4, p + b + Vector3.UP * 1.12, p + a + Vector3.UP * 1.12, a + b, Color("20262b"))
			glow.quad(p + a * 1.03 + Vector3.UP * 1.02, p + b * 1.03 + Vector3.UP * 1.02, p + b * 1.03 + Vector3.UP * 1.08, p + a * 1.03 + Vector3.UP * 1.08, a + b, Color("2bd58e"))
		out.block(Transform3D(Basis.IDENTITY, p), Vector3(0.5, 0.05, 0.5), Color("3c4246"))
		out.block(Transform3D(Basis.IDENTITY, p), Vector3(0.08, 0.5, 0.08), Color("3c4246"))
		for k in 3: out.block(Transform3D(Basis.IDENTITY, p + Vector3(-0.16 + k * 0.16, 1.12, 0.07 * (k % 2))), Vector3(0.075, 0.18, 0.075), Color("e2ac3a") if k else Color("f3efe4"))
		_keep_free(p, 0.62)
		var start := rng.randf() * TAU
		for i in 4:
			if rng.randf() > density + 0.15: continue
			var q := p + Vector3.RIGHT.rotated(Vector3.UP, start + TAU * i / 4.0) * 0.82
			_guest(["stand_f_drink", "stand_m_drink", "stand_f_talk", "stand_m_relaxed"][(i + index) % 4], q, _yaw(p - q) + rng.randf_range(-0.3, 0.3))
	commit("BerlinTables")
	var friends := PIZZA.instantiate() as Node3D
	friends.name = "BerlinPizzaFriends"
	friends.position = Vector3(4.0, 0, -18.6)
	friends.rotation.y = PI
	add_child(friends)
	_keep_free(friends.position, 1.5)

func _clear(p: Vector3, room: float) -> bool:
	for item in blockers:
		if Vector2(p.x, p.z).distance_to(item[0]) < float(item[1]) + room: return false
	return true

## DJ under the big screen.
func _stage() -> void:
	var out := batch("plain")
	var glow := batch("lamps")
	var origin := Vector3(0, 0, STAGE_Z)
	out.block(Transform3D(Basis.IDENTITY, origin), Vector3(9.0, 0.95, 5.0), Color("15181c"))
	out.quad(origin + Vector3(-4.5, 0.955, -2.5), origin + Vector3(4.5, 0.955, -2.5), origin + Vector3(4.5, 0.955, 2.5), origin + Vector3(-4.5, 0.955, 2.5), Vector3.UP, Color("2a2f35"))
	glow.block(Transform3D(Basis.IDENTITY, origin + Vector3(0, 0.82, -2.52)), Vector3(9.0, 0.07, 0.04), Color("e0288a"))
	out.block(Transform3D(Basis.IDENTITY, origin + Vector3(0, 0.95, -0.9)), Vector3(2.7, 1.05, 0.8), Color("0f1215"))
	for x in [-0.8, 0.0, 0.8]: out.block(Transform3D(Basis.IDENTITY, origin + Vector3(x, 2.0, -0.9)), Vector3(0.52, 0.06, 0.52), Color("3c444b"))
	glow.block(Transform3D(Basis.IDENTITY, origin + Vector3(0, 2.0, -0.62)), Vector3(2.4, 0.03, 0.05), Color("2fe39a"))
	for side in [-1.0, 1.0]: # Loudspeakers and the towers of the arch.
		for i in 3: out.block(Transform3D(Basis.IDENTITY, origin + Vector3(side * 3.75, 0.95 + i * 0.72, -1.7)), Vector3(1.0, 0.70, 0.75), Color("101316") if i % 2 else Color("171b1f"))
		for dx in [-0.18, 0.18]:
			for dz in [-0.18, 0.18]: batch("steel").bar(origin + Vector3(side * 4.75 + dx, 0, 1.9 + dz), origin + Vector3(side * 4.75 + dx, 5.3, 1.9 + dz), 0.05, Color("aab2b6"))
		for i in 12: batch("steel").bar(origin + Vector3(side * 4.75 - 0.18, i * 0.44, 1.72), origin + Vector3(side * 4.75 + 0.18, (i + 1) * 0.44, 1.72), 0.03, Color("aab2b6"))
	for dy in [0.0, 0.34]: batch("steel").bar(origin + Vector3(-4.93, 5.0 + dy, 1.72), origin + Vector3(4.93, 5.0 + dy, 1.72), 0.05, Color("aab2b6"))
	for i in 24: batch("steel").bar(origin + Vector3(-4.8 + i * 0.4, 5.0 + 0.34 * (i % 2), 1.72), origin + Vector3(-4.4 + i * 0.4, 5.34 - 0.34 * (i % 2), 1.72), 0.03, Color("aab2b6"))
	for i in 7:
		out.block(Transform3D(Basis.IDENTITY, origin + Vector3(-3.6 + i * 1.2, 4.66, 1.62)), Vector3(0.28, 0.32, 0.28), Color("121518"))
		glow.block(Transform3D(Basis.IDENTITY, origin + Vector3(-3.6 + i * 1.2, 4.63, 1.55)), Vector3(0.22, 0.10, 0.22), [Color("ff6bb5"), Color("6fffc4"), Color("86b0ff")][i % 3])
	out.block(Transform3D(Basis.IDENTITY, origin + Vector3(0, 0.95, 2.12)), Vector3(8.7, 3.5, 0.16), Color("0b0d10"))
	commit("BerlinStage")
	picture("BerlinStageScreen", MAGENTA, Transform3D(facing(Vector3.FORWARD), origin + Vector3(0, 2.85, 2.02)), Vector2(8.4, 2.8), 0.75)
	picture("BerlinDeskFront", NIGHT, Transform3D(facing(Vector3.FORWARD), origin + Vector3(0, 1.48, -1.31)), Vector2(2.4, 0.8), 0.6)
	_member("stand_m_cheer", origin + Vector3(0.1, 0.96, -0.15), PI, "20242c", 0.6)
	for x in [-3.6, -1.2, 1.2, 3.6]: _keep_free(origin + Vector3(x, 0, 0), 3.0)

func _beach_flags() -> void:
	for spot in [[72.0, "c8106e"], [86.0, "1c4b9c"], [150.0, "31c48d"], [212.0, "31c48d"], [224.0, "c8106e"], [21.0, "1c4b9c"]]:
		var p := edge(spot[0], RAIL - 1.1)
		if stairs.covers(Vector2(p.x, p.z), 0.4): continue
		_prop("beach_flag", p, _yaw(track.outward(spot[0])), {"beachflag": spot[1]}, 0.4)

## Along the rail two rows deep, in front of the stage, and small groups everywhere else.
func _public() -> void:
	for i in 200:
		var p := edge(venue.lap_length_m * i / 200.0, RAIL - 0.45)
		_boundary.append(Vector2(p.x, p.z))
	var s := 0.0
	while s < venue.lap_length_m:
		for row in (1 if simple else 2):
			var p := edge(s + row * 0.3, RAIL - 0.62 - row * 0.72)
			if rng.randf() < density + 0.15 and _free(Vector2(p.x, p.z), 0.28):
				_guest(Crowd.RAIL[rng.randi() % 2] if row == 0 else Crowd.STANDING[rng.randi() % Crowd.STANDING.size()], p, _yaw(track.outward(s)) + rng.randf_range(-0.25, 0.25))
		s += 0.75
	for row in (4 if simple else 9): # They came for the music.
		for i in 17:
			var p := Vector3((i - 8) * 0.78 + rng.randf_range(-0.2, 0.2), 0, STAGE_Z - 4.2 - row * 0.85 + rng.randf_range(-0.2, 0.2))
			if rng.randf() < density + 0.2 and _free(Vector2(p.x, p.z), 0.2): _guest(["stand_m_cheer", "stand_m_clap", "stand_f_drink", "stand_f_talk", "stand_f_phone"][rng.randi() % 5], p, rng.randf_range(-0.35, 0.35))
	var wanted := roundi((220.0 if simple else 620.0) * density / 0.6)
	var placed := 0
	for attempt in 6000:
		if placed >= wanted: break
		var middle := Vector3(rng.randf_range(-12.0, 19.0), 0, rng.randf_range(-42.0, 47.0))
		if not _free(Vector2(middle.x, middle.z), 0.5): continue
		var size := rng.randi_range(2, 5)
		var start := rng.randf() * TAU
		for i in size:
			var p := middle + Vector3.RIGHT.rotated(Vector3.UP, start + TAU * i / size) * (0.42 + size * 0.09)
			if not _free(Vector2(p.x, p.z), 0.18): continue
			_guest(Crowd.STANDING[rng.randi() % Crowd.STANDING.size()], p, _yaw(middle - p) + rng.randf_range(-0.4, 0.4))
			placed += 1
	crowd.emit_cells(self, _people, "BerlinInfieldPublic", [[1, 0.0, 14.0], [Crowd.FAR_LOD, 14.0, 0.0]] if simple else [[0, 0.0, 12.0], [1, 12.0, 32.0], [Crowd.FAR_LOD, 32.0, 0.0]], 12.0)
