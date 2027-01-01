extends Node3D
## Separate training presentation. Never enters the race start/finish state machine.
const Kit := preload("res://crowd_kit.gd")
const Themes := preload("res://rennersboxen/themes.gd")
const CoachVisual := preload("res://coach_visual.gd")
const CAMP := Vector3(-12.6, 0.0, -10.0)
var game: Node3D
var training_page: Control
var active := false
var distance := 0.0
var start_distance := 0.0
var saved: Array[Dictionary] = []
var camp: Node3D
var coach: Node3D
var coach_seconds := 0.0
var mechanic: Node3D
var training_floor: Node3D
var prepared_venue_id := ""

func _ready() -> void:
	game = get_parent()
	name = "TrainingEnvironment"
	visible = false
	training_floor = Node3D.new()
	add_child(training_floor)
	camp = Node3D.new()
	camp.name = "EigenPloegtent"
	camp.position = CAMP
	add_child(camp)
	var outfit: Dictionary = game.get_player_appearance_base()
	var country: String = game.RaceCountries.from_kit(outfit)
	var colour := Color(Themes.DATA[country].base) if Themes.DATA.has(country) else Color("164e98")
	camp.set_meta("country", country)
	# One compact open-sided team canopy, no crowd or extra equipment stalls.
	for x in [-2.0, 2.0]:
		for z in [-2.0, 2.0]: _box(camp, Vector3(x, 1.25, z), Vector3(0.055, 2.5, 0.055), Color("b8c8d0"))
	var vertices := PackedVector3Array()
	var corners := [Vector3(-2.2, 2.5, -2.2), Vector3(2.2, 2.5, -2.2), Vector3(2.2, 2.5, 2.2), Vector3(-2.2, 2.5, 2.2)]
	for i in range(4):
		vertices.append(corners[i]); vertices.append(Vector3(0, 3.35, 0)); vertices.append(corners[(i + 1) % 4])
	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var normals := PackedVector3Array()
	for i in range(0, vertices.size(), 3):
		var normal := (vertices[i + 1] - vertices[i]).cross(vertices[i + 2] - vertices[i]).normalized()
		if normal.y < 0.0: normal = -normal
		for j in range(3): normals.append(normal)
	arrays[Mesh.ARRAY_NORMAL] = normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var roof := MeshInstance3D.new()
	roof.name = "Canopy"
	roof.mesh = mesh
	roof.material_override = _material(colour)
	camp.add_child(roof)
	_box(camp, Vector3(0, 2.34, 2.1), Vector3(4.4, 0.32, 0.08), colour)
	var sign := Label3D.new()
	sign.text = "TRAINING_OWN_TEAM"
	sign.position = Vector3(0, 2.35, 2.16)
	sign.pixel_size = 0.004
	sign.font_size = 45
	camp.add_child(sign)
	coach = CoachVisual.new()
	add_child(coach)
	mechanic = _staff("Mecanicien", "mechanic", "stand_m_relaxed", Vector3(-14.8, 0, -11.5), colour)
	_prepare_venue()
	distance = start_distance

func _prepare_venue() -> void:
	if prepared_venue_id == game.venue.id: return
	prepared_venue_id = game.venue.id
	for child in training_floor.get_children(): child.free()
	var original := game.arena.get_node_or_null("LevendigMiddenterrein") as Node3D
	if original == null:
		start_distance = game.OPPOSITE_STRAIGHT_GATE_M
		var center: Vector3 = game._at(start_distance, -7.0)
		center.y = 0.0
		var outward: Vector3 = game._at(start_distance, 0.0) - center
		outward.y = 0.0
		outward = outward.normalized()
		var frame := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
		camp.transform = Transform3D(frame, center)
		mechanic.transform = Transform3D(frame, camp.transform * Vector3(3.2, 0, 1.8))
		return
	# Vélodrome keeps its original camp and its two floor meshes.
	for floor_name in ["Middenterrein vloer", "Veiligheidszone naast de cote d azur"]:
		training_floor.add_child(original.get_node(floor_name).duplicate())
	camp.transform = Transform3D(Basis.IDENTITY, CAMP)
	mechanic.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-14.8, 0, -11.5))
	# Locate the actual track point alongside the tent, independent of finish offset.
	var nearest := INF
	for metre in range(ceili(game.LAP)):
		var point: Vector3 = game._at(float(metre), 1.18)
		var separation := Vector2(point.x - CAMP.x, point.z - CAMP.z).length_squared()
		if separation < nearest:
			nearest = separation
			start_distance = float(metre)

func _material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.85
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

func _box(parent: Node3D, at: Vector3, size: Vector3, colour: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = at
	node.material_override = _material(colour)
	parent.add_child(node)

func _staff(label: String, role: String, pose: String, at: Vector3, colour: Color) -> Node3D:
	var actor := Node3D.new()
	actor.name = label
	actor.position = at
	actor.rotation.y = -PI * 0.5 # Watch the rider on the western straight.
	actor.set_meta("role", role)
	add_child(actor)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261107
	var group := {}
	Kit.add_to_group(group, pose, Transform3D.IDENTITY, game.arena.crowd.staff_look(rng, colour, 0.0))
	game.arena.crowd.emit_group(actor, group, label, [[0, 0.0, 0.0]])
	return actor

func _hide(node: Node3D) -> void:
	saved.append({"node": node, "visible": node.visible})
	node.hide()

func enter() -> void:
	_prepare_venue()
	_enter_training_venue()

## At the boxes, like in a race. Laps count from where this session starts.
func _start_coach() -> void:
	coach_seconds = 0.0
	coach.place(game)
	coach.begin_training(start_distance, game.LAP)

func _enter_training_venue() -> void:
	_start_coach()
	if active:
		distance = start_distance
		advance(0.0)
		return
	active = true
	distance = start_distance
	for person in get_tree().get_nodes_in_group("stadium_people"):
		if not is_ancestor_of(person): _hide(person)
	for path in ["LevendigMiddenterrein", "EuroMaxCyclingCommentaryBox", "VelodromeStadiumShow"]:
		var node: Node3D = game.arena.get_node_or_null(path)
		if node != null: _hide(node)
	if game.venue.id in ["gent", "berlin"]:
		for child in game.arena.infield.get_children():
			if child is Node3D and not child.has_meta("training_floor"): _hide(child)
		if game.venue.id == "berlin":
			for beam: Node3D in game.arena.roof.beams: _hide(beam)
	elif game.venue.outdoor:
		for path in ["RoubaixInfield", "BroadcastDeck"]:
			_hide(game.arena.get_node(path))
	for bike in game.bikes: _hide(bike)
	show()
	game.camera_mode = 1 # Wide chase view: keep the rider visible during FTP training.
	game.bikes[0].show()
	advance(0.0)

func leave() -> void:
	if not active: return
	active = false
	hide()
	for i in range(saved.size() - 1, -1, -1):
		var item := saved[i]
		if is_instance_valid(item.node): item.node.visible = item.visible
	saved.clear()

func advance(dt: float) -> void:
	if not active: return
	var page = training_page if training_page != null else game.setup_panel.ftp_page
	var live: bool = (page.test.running() or bool(page.get("twenty_warmup"))) and page.fresh(page.now_s()) and not page.paused
	var speed: float = clampf(page.last_speed_kmh / 3.6, 0.0, 35.0) if live else 0.0
	distance += speed * dt / game._path_metric(distance, 1.18)
	if live: coach_seconds += dt
	coach.observe_training(distance, coach_seconds)
	var bike: Node3D = game.bikes[0]
	var point: Vector3 = game._at(distance, 1.18)
	var forward: Vector3 = game._direction(distance, 1.18)
	bike.position = point + Vector3.UP * 0.10
	bike.rotation = Vector3(0, atan2(forward.x, forward.z), -0.18 * game._curve_factor(distance))
	var visual := bike.get_child(0)
	visual.call("set_victory", false)
	visual.call("pedal", dt, maxf(0.0, game.cadence) if live else 0.0, page.measured if live else 0.0)
	# Use the track-aware chase camera shared with races. A fixed world-X offset
	# can put the training camera inside the stands as the rider turns.
	game._follow_rider_camera(distance, 1.18, dt, false, bike.position)
