extends Node3D
## Everything that rides along: the red race car, two motorbikes with cameramen
## (René of the stayer training drives) and three riders to race against.
## One running distance (`progress`) counts for all; see tour_route.locate().
const Route := preload("res://venues/roubaix/tour/tour_route.gd")
const Motor := preload("res://stayer_visual.gd")
const Rider := preload("res://rider_visual.gd")
const CAR := preload("res://assets/roubaix_tour/race_car.glb")
const PASSENGER := preload("res://assets/roubaix_tour/tv_passenger.glb")
const DIRECTOR := preload("res://assets/crowd/flag_official.glb")
const DUST := preload("res://assets/roubaix_tour/dust.png")
const CAR_WAITS := 92.0
const MOTOR_WAITS := 76.0
const RIDERS_WAIT := 118.0
const RIVALS := [{"kit": "belgium", "name": "BEL", "sprint": 1.55}, {"kit": "netherlands", "name": "NED", "sprint": 1.38}, {"kit": "italy", "name": "ITA", "sprint": 1.24}]

class Mover extends RefCounted:
	var node: Node3D
	var progress := 0.0
	var speed := 0.0
	var lateral := 0.0
	var aim := 0.0 ## Lateral position it wants.
	var gap := 0.0 ## Distance ahead of the player it wants.
	var wait_at := 0.0
	var away := false ## Following the diversion, or finished.
	var lean := 0.0
	var dust: CPUParticles3D

var route: Route
var car := Mover.new()
var lead := Mover.new()
var second := Mover.new()
var rivals: Array[Mover] = []
var clock := 0.0
var pace := 8.0 ## Smoothed speed of the player.
var order := [0, 1, 2]
var next_swap := 20.0

func build(tour_route: Route) -> void:
	route = tour_route
	car.node = Node3D.new()
	car.node.name = "RaceCar"
	car.node.add_child(CAR.instantiate())
	var director := DIRECTOR.instantiate() as Node3D
	director.name = "RaceDirector"
	director.position = Vector3(0, 0.47, -0.42)
	director.rotation.y = PI # He watches the race behind him.
	car.node.add_child(director)
	var player := director.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null and player.has_animation("flag_wave"):
		player.get_animation("flag_wave").loop_mode = Animation.LOOP_LINEAR
		player.play("flag_wave")
	add_child(car.node)
	for item in [[lead, "LeadMotor"], [second, "SecondMotor"]]:
		var mover: Mover = item[0]
		mover.node = Node3D.new()
		mover.node.name = item[1]
		var bike := Motor.new()
		mover.node.add_child(bike)
		add_child(mover.node)
		bike.set_jacket(item[1] == "LeadMotor")
		for part in ["ST_Roller", "ST_RollerRack"]: # This is a camera motorbike today.
			var found := bike.find_child(part, true, false) as Node3D
			if found != null: found.hide()
		mover.node.add_child(PASSENGER.instantiate())
	for mover: Mover in [car, lead, second]:
		mover.dust = _dust(2.0 if mover == car else 1.1)
		mover.node.add_child(mover.dust)
		for part: GeometryInstance3D in mover.node.find_children("*", "GeometryInstance3D", true, false):
			part.visibility_range_end = 240.0
			# Bolts and gloves are too small to miss in a shadow.
			if part.get_aabb().size.length() < 0.55: part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in RIVALS.size():
		var mover := Mover.new()
		mover.node = Node3D.new()
		mover.node.name = "Rival" + RIVALS[i].name
		add_child(mover.node)
		var visual := Rider.new()
		visual.set_meta("rider_index", 1 + i % 3)
		visual.set_meta("country_kit", RIVALS[i].kit)
		mover.node.add_child(visual)
		visual.set_country_kit(RIVALS[i].kit)
		rivals.append(mover)
	reset()

func _dust(width: float) -> CPUParticles3D:
	var cloud := CPUParticles3D.new()
	cloud.name = "Dust"
	cloud.amount = 44
	cloud.lifetime = 2.6
	cloud.local_coords = false
	cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	cloud.emission_box_extents = Vector3(width * 0.5, 0.05, 0.2)
	cloud.position = Vector3(0, 0.25, -1.6)
	cloud.direction = Vector3(0, 0.5, -1)
	cloud.spread = 24.0
	cloud.initial_velocity_min = 0.4
	cloud.initial_velocity_max = 1.3
	cloud.gravity = Vector3(0, 0.12, 0)
	cloud.scale_amount_min = 0.6 + width * 0.25
	cloud.scale_amount_max = 1.3 + width * 0.5
	var growth := Curve.new()
	growth.add_point(Vector2(0, 0.35))
	growth.add_point(Vector2(1, 1.0))
	cloud.scale_amount_curve = growth
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.0)])
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	cloud.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(1.9, 1.9)
	var paint := StandardMaterial3D.new()
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.albedo_texture = DUST
	paint.albedo_color = Color("b9a57e")
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	paint.billboard_keep_scale = true
	quad.material = paint
	cloud.mesh = quad
	cloud.emitting = false
	return cloud

## Everybody back to their starting place outside the gate.
func reset(keep_riders := false) -> void:
	clock = 0.0
	next_swap = 20.0
	for item in [[car, CAR_WAITS, 36.0], [lead, MOTOR_WAITS, 15.0], [second, 58.0, -20.0]]:
		var mover: Mover = item[0]
		mover.wait_at = item[1]
		mover.progress = item[1]
		mover.gap = item[2]
		mover.speed = 0.0
		mover.away = false
		mover.lateral = 1.6 if mover == second else -1.4
		mover.aim = mover.lateral
		mover.node.show()
	if keep_riders: return
	for i in rivals.size():
		rivals[i].wait_at = RIDERS_WAIT + i * 3.2
		rivals[i].progress = rivals[i].wait_at
		rivals[i].speed = 5.0
		rivals[i].lateral = [0.5, -0.5, 1.1][i]
		rivals[i].aim = rivals[i].lateral
		rivals[i].away = false
		rivals[i].node.show()

## ride = the player's side of the story: progress, speed, lateral, hell, decided, power.
func advance(dt: float, ride: Node) -> void:
	clock += dt
	pace = lerpf(pace, ride.speed, 1.0 - exp(-dt / 2.5))
	var length := route.total(ride.hell)
	var shift := length - route.total(false)
	var here := route.locate(ride.progress, ride.hell)
	var on_cobbles := route.crr(here.road, here.s) > 0.0
	var side := -1.0 if ride.lateral > 0.0 else 1.0
	lead.aim = side * 0.9
	car.aim = -0.2
	# The second motorbike comes alongside on the cobbles for the close-up.
	second.gap = 5.2 if on_cobbles else -20.0
	second.aim = side * 1.75
	for mover: Mover in [car, lead, second]:
		if mover.away and not mover.node.visible: continue
		var limit := INF
		if not ride.decided: limit = route.fork_s - (6.0 if mover == car else 24.0) # Wait and see where you go.
		_chase(mover, ride.progress, pace, dt, 4.5, limit)
		if mover.progress > route.cars_s + shift: mover.away = true
		if mover.progress > route.cars_s + shift + route.roads[Route.CARS].length - 2.0: mover.node.hide()
	if clock > next_swap:
		next_swap = clock + 22.0
		order.push_back(order.pop_front())
	for i in rivals.size():
		var rider := rivals[i]
		if rider.away: continue
		var place: int = order.find(i)
		# The one behind keeps clear of the camera: just in front of it, or well behind the close view.
		rider.gap = [7.6, 4.4, -3.4 if ride.game.camera_mode != 0 else -7.5][place]
		rider.aim = [0.15, -0.45, 1.15][place] + (0.9 if place == 1 and absf(ride.lateral) < 0.5 else 0.0)
		# Whoever leads tries to ride away on the cobbles.
		if on_cobbles and place == 0: rider.gap = 13.0
		_chase(rider, ride.progress, maxf(pace, 5.5), dt, 1.8, INF)

## Hold a distance to the player without overshooting or braking hard.
func _chase(mover: Mover, player: float, reference: float, dt: float, grip: float, limit: float) -> void:
	var error := player + mover.gap - mover.progress
	var wish := reference + clampf(error * 0.35, -reference * 0.6, 5.0)
	if mover.progress <= mover.wait_at + 0.5 and error < 0.0: wish = 0.0
	if error < -40.0: wish = minf(wish, 1.0)
	if limit < INF: wish = minf(wish, sqrt(maxf(0.0, limit - mover.progress) * 2.0 * 2.2))
	mover.speed = move_toward(mover.speed, maxf(0.0, wish), grip * dt)
	mover.progress += mover.speed * dt
	mover.lateral = move_toward(mover.lateral, mover.aim, dt * 0.8)

## Slipstream behind the other riders, by the same rule as the pacers on the track.
func shelter(progress: float, lateral: float) -> float:
	var best := 0.0
	for rider in rivals:
		if rider.away: continue
		var aside := absf(lateral - rider.lateral)
		var gap := rider.progress - progress
		if aside < 1.0 and gap > 1.5 and gap < 14.0: best = maxf(best, 0.5 * minf(1.0, (14.0 - gap) / 10.0) * pow(1.0 - aside, 2.0))
	return best

func present(dt: float, ride: Node) -> void:
	var shift := route.total(ride.hell) - route.total(false)
	for mover: Mover in [car, lead, second]:
		if not mover.node.visible: continue
		var at := route.locate(mover.progress, ride.hell)
		if mover.away:
			at = {"road": Route.CARS, "s": mover.progress - route.cars_s - shift}
			if at.s > route.roads[Route.CARS].length - 2.0:
				mover.node.hide()
				continue
		_place(mover, at.road, at.s, dt, 0.0 if mover == car else 1.0)
		mover.dust.emitting = mover.speed > 3.0 and ride.air.amount < 0.3 and at.road == Route.HELL and route.crr(at.road, at.s) > 0.0
		if mover != car:
			var bike := mover.node.get_child(0)
			bike.animator.speed_scale = 1.0 if mover.speed > 0.5 else 0.0
	if not ride.outside and ride.rides > 0: return # On the track; tour_ride places them there.
	for rider in rivals:
		if rider.away or rider.progress >= route.total(ride.hell): continue
		var at := route.locate(rider.progress, ride.hell)
		_place(rider, at.road, at.s, dt, 1.0)
		var cadence := clampf(rider.speed * 8.6, 0.0, 104.0)
		rider.node.get_child(0).pedal(dt, cadence, 330.0 if rider.gap > 10.0 else 210.0)

func _place(mover: Mover, road: int, s: float, dt: float, leans: float) -> void:
	var half := route.half_width(road, s) - (1.0 if leans == 0.0 else 0.5)
	var lateral := clampf(mover.lateral, -half, half)
	var p := route.at(road, s, lateral)
	var ahead := route.at(road, s + 1.2, lateral)
	var behind := route.at(road, s - 1.2, lateral)
	var forward := (ahead - behind).normalized()
	if forward.length_squared() < 0.5: forward = route.direction(road, s)
	var rough := 1.0 if route.crr(road, s) > 0.0 else 0.0
	p.y += (0.012 * sin(s * 7.3) + 0.008 * sin(s * 12.9 + mover.gap)) * rough
	var target := atan(mover.speed * mover.speed * route.curvature(road, s) / 9.81) if road >= 0 else 0.0
	mover.lean = lerpf(mover.lean, clampf(target, -0.6, 0.6) * leans, 1.0 - exp(-5.0 * dt))
	mover.node.basis = Basis.looking_at(-forward) * Basis(Vector3.BACK, mover.lean + rough * 0.012 * sin(s * 5.1))
	mover.node.position = p
