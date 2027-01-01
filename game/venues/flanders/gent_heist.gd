extends Node3D
## 10 April 1934, and today again: out of Saint Bavo's comes a gentleman on a bicycle with a panel of the
## altarpiece under his arm, the Just Judges. He rides along with you for a while, as if nothing happened,
## and then suddenly turns off towards Wetteren. Nobody has seen the painting since.
## Come back from the Ardennes and you meet him again: he comes from Wetteren and rides into Saint Bavo's.
## With the other panel he took that night. That one was really returned, in 1934.
const Flanders := preload("res://venues/flanders/flanders_route.gd")
const Convoy := preload("res://venues/roubaix/tour/tour_convoy.gd")
const Rider := preload("res://rider_visual.gd")
const Grip := preload("res://venues/flanders/gent_heist_arm.gd")
const ART := "res://assets/flanders/"
enum {WAITS, COMES_OUT, RIDES, TURNS, GONE}
const PANEL := Vector2(1.49, 0.51) ## Metres, as the real one.
const LOOKS := 46.0 ## Metres before his street he looks around and goes.
var world: Node3D
var route: Flanders
var him := Convoy.Mover.new()
var visual: Node3D
var state := WAITS
var s := 0.0 ## On the road he is on: out of the door, or to Wetteren.
var turn := 0.0 ## Where his street begins, on CENTRUM.
var back := false ## He brings something back: everything the other way round.
var side := 1.0 ## Between you and the houses, on this side.
var enter := Flanders.DOOR ## The road he comes from, and the one he leaves by ...
var leave := Flanders.WETTEREN
var meets := INF ## ... and where they are on the way you ride.
var goes := INF
var arts: Array[Node3D] = [] ## What he carries: on his left out of the church, on his right back in.
var grips: Array[SkeletonModifier3D] = []
var panels := 12
var times := 0 ## How often he got away with it.
var glance := 0.0
var events: Array[String] = [] ## For the commentary.

func build(owner_world: Node3D) -> void:
	world = owner_world
	route = world.hills
	name = "JustJudges"
	turn = route.beside(Flanders.WETTEREN, 0.0, Flanders.CENTRUM)
	him.node = Node3D.new()
	him.node.name = "Arsene"
	add_child(him.node)
	visual = Rider.new()
	visual.set_meta("rider_index", 2)
	visual.set_meta("jersey_config", {"skinsuit_png": ART + "gent_suit.png", "helmet_png": "res://assets/roubaix_tour/kits/retro_helmet.png", "visor": "", "bike_frame_color": "#1b1d20", "bike_accent_color": "#8c7442", "bike_disc_color": "#2a2b2e"})
	him.node.add_child(visual)
	_dress()
	him.node.hide()

## A bowler hat instead of a helmet, and the panel in a gilt frame under his left arm.
func _dress() -> void:
	var body: MeshInstance3D = visual.body_mesh
	var skeleton := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if body == null or skeleton == null: return
	var nothing := StandardMaterial3D.new()
	nothing.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	nothing.albedo_color = Color(0, 0, 0, 0)
	for i in body.mesh.get_surface_count():
		var material := body.mesh.surface_get_material(i)
		if material != null and material.resource_name in ["helmet", "helmet2", "visor", "visor_frame"]: body.set_surface_override_material(i, nothing)
	var holder := BoneAttachment3D.new()
	holder.bone_name = "head"
	skeleton.add_child(holder)
	var felt := StandardMaterial3D.new()
	felt.albedo_color = Color("16171a")
	felt.roughness = 0.85
	var hat := Node3D.new()
	hat.name = "Bowler"
	holder.add_child(hat)
	var dome := SphereMesh.new()
	dome.radius = 0.122
	dome.height = 0.235
	dome.radial_segments = 20
	dome.rings = 10
	var brim := CylinderMesh.new()
	brim.top_radius = 0.178
	brim.bottom_radius = 0.170
	brim.height = 0.014
	brim.radial_segments = 24
	brim.rings = 1
	for item in [[dome, 0.0], [brim, 0.0]]:
		var part := MeshInstance3D.new()
		part.mesh = item[0]
		part.material_override = felt
		hat.add_child(part)
	# Upright on his head, whatever the axes of that bone are.
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("head"))
	hat.transform = head.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, 0.10).scaled(Vector3(1.34, 1.30, 1.42)), head.origin + Vector3(0, 0.20, 0.055))
	var lip := MeshInstance3D.new()
	var hair := BoxMesh.new()
	hair.size = Vector3(0.10, 0.020, 0.022)
	lip.mesh = hair
	lip.material_override = felt
	lip.transform = head.affine_inverse() * Transform3D(Basis.IDENTITY, head.origin + Vector3(0, 0.046, 0.208))
	holder.add_child(lip)
	_panel(skeleton, "gent_judges.png", 1.0)
	_panel(skeleton, "gent_baptist.png", -1.0)
	for part in him.node.find_children("*", "GeometryInstance3D", true, false): part.visibility_range_end = 220.0

## On the side of the street, so that you see what it is. `way` = 1 under his left arm.
func _panel(skeleton: Skeleton3D, art: String, arm: float) -> void:
	var frame := Node3D.new()
	frame.name = art.get_basename().to_pascal_case()
	visual.add_child(frame)
	frame.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(21.0) * arm) * Basis(Vector3.BACK, deg_to_rad(6.0) * arm), Vector3(0.33 * arm, 1.02, 0.10))
	var board := BoxMesh.new()
	board.size = Vector3(0.035, PANEL.y, PANEL.x)
	var oak := StandardMaterial3D.new()
	oak.albedo_color = Color("6d4f2a")
	board.material = oak
	var wood := MeshInstance3D.new()
	wood.mesh = board
	frame.add_child(wood)
	var out := StandardMaterial3D.new()
	out.albedo_texture = load(ART + art)
	out.roughness = 0.35
	out.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var sheet := QuadMesh.new()
	sheet.size = Vector2(PANEL.y, PANEL.x)
	sheet.material = out
	var picture := MeshInstance3D.new()
	picture.mesh = sheet
	# Lying on its side, the sky towards the front wheel, and the painting to the outside.
	picture.transform = Transform3D(Basis(Vector3(0, arm, 0), Vector3(0, 0, 1), Vector3(arm, 0, 0)), Vector3(0.0185 * arm, 0, 0))
	frame.add_child(picture)
	arts.append(frame)
	var grip := Grip.new()
	grip.arm = arm
	grip.target = Vector3(0.40 * arm, 0.765, 0.16)
	skeleton.add_child(grip)
	grips.append(grip)

## Another ride, or another round: he comes back for the next one.
func reset(afresh := true) -> void:
	state = WAITS
	_told = -1
	s = 0.0
	him.speed = 0.0
	him.lean = 0.0
	him.node.hide()
	if afresh:
		panels = 12
		times = 0
	world.centre.show_panels(panels)

## Which way do you ride through the city, and where does he come from and go to?
func _plan(way: int) -> void:
	back = way == Flanders.WAY_NORTH
	side = -1.0 if back else 1.0
	enter = Flanders.FROM_WETTEREN if back else Flanders.DOOR
	leave = Flanders.DOOR_IN if back else Flanders.WETTEREN
	var joins := turn if back else route.beside(Flanders.DOOR, route.roads[Flanders.DOOR].length, Flanders.CENTRUM)
	var parts := route.beside(Flanders.DOOR_IN, 0.0, Flanders.CENTRUM) if back else turn
	meets = route.north_c - joins if back else route.progress_of(Flanders.CENTRUM, joins, way)
	goes = route.north_c - parts if back else route.progress_of(Flanders.CENTRUM, parts, way)
	for i in 2:
		arts[i].visible = (i == 1) == back
		grips[i].active = (i == 1) == back

func animate(dt: float, ride: Node) -> void:
	if state == GONE: return
	if state == WAITS: _plan(ride.way)
	elif state != TURNS and back != (ride.way == Flanders.WAY_NORTH) or ride.way in [Flanders.WAY_BACK, Flanders.WAY_SOUTH] and state != TURNS: # You are already out of town.
		state = GONE
		him.node.hide()
		return
	match state:
		WAITS:
			if meets == INF: return
			# He needs some seconds to the road, and wants to be there just before you.
			var ahead: float = meets - ride.progress
			var seconds := 7.8 if back else 6.0
			if ahead > clampf(ride.speed * seconds, 34.0, 100.0) or ahead < 8.0: return
			state = COMES_OUT
			s = 0.0
			him.speed = 2.5
			him.lateral = 0.0
			him.shown = 0.0
			him.node.show()
			times += 1
			if back: panels = 11
			else: panels -= 1
			world.centre.show_panels(panels)
			events.append("heist_back" if back else "heist" if times == 1 else "heist_again")
		COMES_OUT:
			var length: float = route.roads[enter].length
			him.speed = move_toward(him.speed, clampf(ride.speed + 0.8, 5.5, 9.0), dt * 2.0)
			s += him.speed * dt
			if s < length: ride.convoy._place(him, enter, s, dt, 1.0)
			else:
				state = RIDES
				him.progress = meets + s - length
				him.lateral = 0.0 if back else 2.7
				him.shown = him.lateral
		RIDES: _along(dt, ride)
		TURNS:
			him.speed = move_toward(him.speed, 9.5 if not back else 4.0, dt * 2.5)
			him.lateral = move_toward(him.lateral, 0.0, dt * 1.6)
			s += him.speed * dt
			if s > route.roads[leave].length - 1.0:
				state = GONE
				him.node.hide()
				if back: # Inside. They hang it in its place.
					panels += 1
					world.centre.show_panels(panels)
				return
			ride.convoy._place(him, leave, s, dt, 1.0)
	visual.set_look_back(glance, -side)
	visual.pedal(dt, clampf(him.speed * 8.6, 0.0, 112.0), 240.0)

## Beside you, between you and the houses, until he has to turn off.
func _along(dt: float, ride: Node) -> void:
	var ridden := him.progress - meets
	var left := goes - him.progress
	var hurry := left < LOOKS
	var gap := 3.3 # Far enough ahead to see what he carries.
	var mine: float = ride.lateral * side # As if he were always on your right.
	var aim := clampf(mine + 1.5, 1.9, 2.95)
	if mine > 1.35: # No room beside you: then in front.
		gap = 6.0
		aim = 2.2
	if hurry: gap += 7.0 * smoothstep(LOOKS, 14.0, left)
	for rival in ride.convoy.rivals: # Nobody touches the painting.
		if not rival.away and absf(rival.progress - him.progress) < 2.5 and absf(rival.lateral * side - aim) < 1.0: aim = clampf(rival.lateral * side + 1.1, 1.9, 3.05)
	var error: float = ride.progress + gap - him.progress
	var wanted := clampf(ride.speed + clampf(error * 0.55, -3.0, 4.5), 4.0, 17.0)
	if left < 30.0: wanted = minf(wanted, sqrt(7.5 * 7.5 + 2.0 * 3.2 * maxf(0.0, left - 1.0))) # A sharp corner.
	him.speed = move_toward(him.speed, wanted, dt * 4.0)
	him.progress += him.speed * dt
	him.lateral = move_toward(him.lateral, aim * side, dt * (0.9 if ridden > 20.0 or not back else 2.4))
	glance = move_toward(glance, 1.0 if hurry and left > 20.0 or ridden > 36.0 and ridden < 60.0 else 0.0, dt * 2.5)
	if ridden > 46.0 and (times == 1 or back): _once("baptist" if back else "judges")
	if left <= 0.0:
		state = TURNS
		s = -left
		glance = 0.0
		events.append("returned" if back else "wetteren")
		return
	var spot := route.locate(him.progress, ride.way)
	ride.convoy._place(him, spot.road, spot.s, dt, 1.0)

var _told := -1
func _once(what: String) -> void:
	if _told == times: return
	_told = times
	events.append(what)
