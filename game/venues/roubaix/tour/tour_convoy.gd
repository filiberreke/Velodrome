extends Node3D
## Everything that rides along: the red race car, two motorbikes with cameramen
## (René of the stayer training drives) and three riders to race against.
## One running distance (`progress`) counts for all; see tour_route.locate().
const Path := preload("res://venues/roubaix/tour/tour_path.gd")
const Session := preload("res://derny_session.gd")
const Motor := preload("res://stayer_visual.gd")
const Rider := preload("res://rider_visual.gd")
const CAR := preload("res://assets/roubaix_tour/race_car.glb")
## Cameramen always sit facing the road: one films ahead, the other backwards under his arm,
## or you from the side when his motorbike drops back.
const FILMS_AHEAD := preload("res://assets/roubaix_tour/tv_passenger.glb")
const Operator := preload("res://venues/roubaix/tour/tour_operator.gd")
const VISIT_S := 11.0 ## How long the first motorbike rides beside you ...
const VISIT_EVERY := 34.0 ## ... and how long he stays away afterwards.
const VISIT_ROOM := 2.85 ## Half a road needs to be this wide.
const ELBOWS := 1.55 ## Between him and a rider.
const LINES := [0.0, -0.6, 1.15] ## Where the three ride: the wheels in front are easy to follow.
const DIRECTOR := preload("res://assets/crowd/flag_official.glb")
const DUST := preload("res://assets/roubaix_tour/dust.png")
# From the gate onwards, in the order in which they will ride.
const FOLLOWER_WAITS := 60.0
const RIDERS_WAIT := 76.0
const MOTOR_WAITS := 93.0
const CAR_WAITS := 111.0
## Air behind a motorbike with two men on it, and behind a car; see derny_session.gd.
const BEHIND_MOTOR := {"max_draft": 0.55, "full_gap": 4.5, "end_gap": 18.0, "min_gap": 1.6}
const BEHIND_CAR := {"max_draft": 0.60, "full_gap": 7.0, "end_gap": 26.0, "min_gap": 3.0}
const Duel := preload("res://venues/roubaix/tour/tour_duel.gd")
const Wardrobe := preload("res://venues/roubaix/tour/tour_wardrobe.gd")
const RIVALS := [
	{"name": "BEL", "sprint": 1.55, "kit": "yellow", "bike": ["#17181b", "#ffdc14", "#17181b"]},
	{"name": "NED", "sprint": 1.38, "kit": "blue", "bike": ["#f2f4f7", "#1f5fc4", "#1b2a55"]},
	{"name": "SLO", "sprint": 1.24, "kit": "rainbow", "bike": ["#fbfbf9", "#fbfbf9", "#fbfbf9"]},
]

class Mover extends RefCounted:
	var node: Node3D
	var progress := 0.0
	var speed := 0.0
	var lateral := 0.0
	var shown := 0.0 ## Where he is drawn: the same, without the trembling.
	var aim := 0.0 ## Lateral position it wants.
	var gap := 0.0 ## Distance ahead of the player it wants.
	var wait_at := 0.0
	var away := false ## Following the diversion, or finished.
	var lean := 0.0
	var dust: CPUParticles3D

var route: Path ## Set by tour_ride for every place.
var duel := Duel.new() ## They race you on every timed sector.
var room_ahead := 0.0 ## For whoever crosses the road between the camera and the riders.
var room_behind := 0.0 ## ... and for whoever runs after them.
var borrowed: Node3D ## Another car for the race director, see borrow_car().
var alone := false ## By choice of the player: no riders, no motorbikes, no car. See the page with his times.
var car := Mover.new()
var lead := Mover.new()
var second := Mover.new()
var rivals: Array[Mover] = []
var clock := 0.0
var pace := 8.0 ## Smoothed speed of the player.
var order := [0, 1, 2]
var next_swap := 20.0
var operator: Operator
var visit := "" ## "", "aside" (moving over), "beside", "leave".
var visit_left := 0.0
var next_visit := 16.0
var visits := 0

func build() -> void:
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
		if mover == lead:
			operator = Operator.new()
			mover.node.add_child(operator)
		else: mover.node.add_child(FILMS_AHEAD.instantiate())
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
		visual.set_meta("jersey_config", Wardrobe.rival(RIVALS[i].kit, RIVALS[i].bike[0], RIVALS[i].bike[1], RIVALS[i].bike[2]))
		mover.node.add_child(visual)
		rivals.append(mover)
	reset()

## In Berlin the race director drives something smaller; null = back to his own red car.
func borrow_car(other: Node3D) -> void:
	room_behind = 0.0
	if other != null and other.get_parent() == null: car.node.add_child(other)
	if is_instance_valid(borrowed) and borrowed != other: borrowed.hide()
	borrowed = other
	if other != null: other.show()
	(car.node.get_child(0) as Node3D).visible = other == null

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
func reset(keep_riders := false, further := 0.0) -> void:
	clock = 0.0
	next_swap = 20.0
	visit = ""
	next_visit = 16.0
	if alone:
		wait_away()
		return
	for item in [[car, CAR_WAITS, 27.0], [lead, MOTOR_WAITS, 9.5], [second, FOLLOWER_WAITS, -11.0]]:
		var mover: Mover = item[0]
		mover.wait_at = item[1] + further
		mover.progress = mover.wait_at
		mover.gap = item[2]
		mover.speed = 0.0
		mover.away = false
		mover.lateral = 3.2 if mover == second else -0.9
		mover.aim = mover.lateral
		mover.node.show()
	if keep_riders: return
	for i in rivals.size():
		rivals[i].wait_at = RIDERS_WAIT + further + i * 3.2
		rivals[i].progress = rivals[i].wait_at
		rivals[i].speed = 5.0
		rivals[i].lateral = LINES[i]
		rivals[i].aim = rivals[i].lateral
		rivals[i].away = false
		rivals[i].node.show()

func everyone() -> Array[Mover]:
	var all: Array[Mover] = [car, lead, second]
	all.append_array(rivals)
	return all

## Out of sight for as long as you are on your own, in the tunnel of Ghent.
func wait_away() -> void:
	for mover in everyone():
		mover.away = true
		mover.node.hide()

## ride = the player's side of the story: progress, speed, lateral, hell, decided, power.
func advance(dt: float, ride: Node) -> void:
	clock += dt
	duel.settle = maxf(0.0, duel.settle - dt)
	if not duel.key.is_empty() and ride.in_sector.is_empty(): duel.stop() # To another place halfway.
	pace = lerpf(pace, ride.speed, 1.0 - exp(-dt / 2.5))
	if alone: return
	var here := route.locate(ride.progress, ride.way)
	var fork: Dictionary = ride.next_fork()
	var turn_off := cars_at(ride.way)
	var on_cobbles := route.crr(here.road, here.s) > 0.0
	var ends := bunch(ride.progress)
	# Vehicles never ride through the riders: the car and one camera stay in front of the
	# first, the other camera follows the last. On the cobbles the front one comes closer.
	lead.gap = ends.y - ride.progress + (6.5 if on_cobbles else 9.5) + room_ahead
	second.gap = ends.x - ride.progress - 11.0 - room_behind
	car.gap = ends.y - ride.progress + 27.0 + room_ahead
	var barrier: Node3D = ride.red_light()
	if barrier != null and barrier.holds(): # In front of the train, not under it.
		lead.gap += 45.0
		car.gap += 45.0
	if not follows(lead, ride): lead.aim = 0.9 if int(clock / 24.0) % 2 == 0 else -0.9
	second.aim = 0.8
	car.aim = -0.2
	_visit(dt, ride, ends, turn_off, fork)
	for mover: Mover in [car, lead, second]:
		if mover.away and not mover.node.visible: continue
		var limit := INF
		if not fork.is_empty(): limit = fork.s - (6.0 if mover == car else 24.0) # Wait and see where you go.
		if mover == lead and not visit.is_empty() and mover.progress < ends.y + 5.5: limit = INF # Beside you he goes where you go: first back to the front.
		if mover == second and mover.progress <= mover.wait_at + 0.5: mover.aim = 3.2 # Parked beside the road.
		_chase(mover, ride.progress, pace, dt, 4.5, limit)
		if mover.away: continue
		if mover == lead and visit.is_empty(): _stay_ahead(mover, ends.y + 4.0, ride.speed)
		elif mover == car: _stay_ahead(mover, ends.y + 11.0 if lead.away or not visit.is_empty() else maxf(ends.y + 11.0, lead.progress + 6.0), ride.speed) # Also while the motorbike is beside you.
		elif mover == second and mover.progress > mover.wait_at + 0.5: mover.progress = minf(mover.progress, ends.x - 5.0)
		if mover.progress > turn_off: mover.away = true
	for mover: Mover in [car, lead, second]:
		if mover.away and mover.progress > turn_off + _way_off(ride.way): mover.node.hide()
	var followed := rivals.any(func(rider): return follows(rider, ride))
	if clock > next_swap: # Nobody leaves his place while you sit in his wheel.
		next_swap = clock + (3.0 if followed else 22.0)
		if not followed: order.push_back(order.pop_front())
	var lets_go := 0
	for i in rivals.size():
		var rider := rivals[i]
		if rider.away: continue
		var place: int = order.find(i)
		# The one behind keeps clear of the camera: just in front of it, or well behind the close view.
		rider.gap = [7.6 if room_ahead == 0.0 else 5.2, 4.4 if room_ahead == 0.0 else 3.0, -3.4 if ride.game.camera_mode != 0 else -7.5][place]
		if not follows(rider, ride): rider.aim = LINES[place]
		# Whoever leads tries to ride away on the cobbles.
		if on_cobbles and place == 0: rider.gap = 13.0
		if not duel.key.is_empty(): rider.gap = 6.0 if duel.racing(i) else -4.5 - 3.4 * lets_go # Who does not race, lets you go.
		if not duel.key.is_empty() and not duel.racing(i): lets_go += 1
		_keep_clear(rider, i, ride)
		var races: bool = duel.racing(i) and not ride.beyond_road(rider.progress)
		var stop: float = barrier.safe_speed(rider.progress, [0.0, 0.7, 2.6][place]) if barrier != null else INF
		if stop < INF: rider.aim = [-1.1, 0.9, 0.2][place] if absf(ride.lateral) > 0.6 else [-1.3, 1.3, 0.8][place]
		if races: duel.drive(rider, i, ride, _slipstream(rider, ride), _wheel(rider, i, ride), dt)
		else: _chase(rider, ride.progress, maxf(pace, 5.5), dt, 1.8, INF, duel.settle > 0.0 or not duel.key.is_empty())
		if rider.speed > stop:
			rider.progress -= (rider.speed - stop) * dt
			rider.speed = stop
		_no_contact(rider, i, ride, dt)
		if duel.racing(i): duel.watch(rider, i, ride.sector_clock)
		if not visit.is_empty() and absf(rider.progress - lead.progress) < 5.5: # Room for the motorbike.
			rider.aim = maxf(rider.aim, lead.lateral + ELBOWS)
			rider.lateral = maxf(rider.lateral, minf(lead.lateral + 1.25, rider.lateral + dt * 1.6))

## However hard he brakes: never through the riders behind him.
func _stay_ahead(mover: Mover, least: float, race_speed: float) -> void:
	if mover.progress >= least: return
	mover.progress = least
	mover.speed = maxf(mover.speed, race_speed)

## Now and then the first motorbike moves over to the left, lets the riders come alongside,
## films you from the side for a while and rides on ahead again.
func _visit(dt: float, ride: Node, ends: Vector2, turn_off: float, fork: Dictionary) -> void:
	if lead.away:
		visit = ""
		return
	if visit.is_empty() and clock < next_visit - 6.0: return
	var free := _room_beside(ride, turn_off, fork)
	if visit.is_empty():
		if clock < next_visit or not free or pace < 2.5 or lead.progress > ends.y + 24.0 or lead.progress < ends.y + 5.0: return # He moves over with room to spare.
		visit = "aside"
		visit_left = VISIT_S
		visits += 1
	var here := route.locate(lead.progress, ride.way)
	var edge := -(route.half_width(here.road, here.s) - 0.55)
	lead.aim = clampf(ride.lateral - 2.2, edge, maxf(edge, -1.3))
	# Gone too, as soon as you need his place.
	if visit != "leave" and (not free or visit_left <= 0.0 or ride.lateral < edge + ELBOWS - 0.25): visit = "leave"
	if visit == "aside" and lead.lateral < lead.aim + 0.35: visit = "beside"
	if visit == "beside":
		lead.gap = 1.2 + 0.8 * sin(visit_left * 0.75) # A little before you, a little beside you.
		if absf(lead.progress - ride.progress - lead.gap) < 1.6: visit_left -= dt
	elif visit == "leave" and lead.progress > ends.y + 5.0:
		visit = ""
		next_visit = clock + VISIT_EVERY

## A wide stretch without setts, forks, trains or crossing animals, and nobody on the left.
func _room_beside(ride: Node, turn_off: float, fork: Dictionary) -> bool:
	if ride.indoors() or room_ahead > 0.0: return false
	var on := 0.0 if not visit.is_empty() else 1.0 # Starting asks for more road than finishing.
	var clear := maxf(35.0, pace * 5.0) + on * maxf(70.0, pace * 12.0)
	if turn_off - ride.progress < clear + 30.0 or route.total(ride.way) - ride.progress < clear + 60.0: return false
	if not fork.is_empty() and fork.s - ride.progress < clear + 40.0: return false
	var barrier: Node3D = ride.red_light()
	if barrier != null and (barrier.holds() or on > 0.0): return false
	var s := -4.0
	while s < clear:
		var spot := route.locate(ride.progress + s, ride.way)
		if route.half_width(spot.road, spot.s) < VISIT_ROOM or route.crr(spot.road, spot.s) > 0.0: return false
		s += 6.0
	return not ride.taken_left(clear)

func names() -> Array: return RIVALS.map(func(item): return item.name)

## Last and first rider of the race, you included.
func bunch(player: float) -> Vector2:
	var ends := Vector2(player, player)
	for rider in rivals:
		if rider.away: continue
		ends = Vector2(minf(ends.x, rider.progress), maxf(ends.y, rider.progress))
	return ends

## You are in the slipstream of this one: he rides on in a straight line.
func follows(rider: Mover, ride: Node) -> bool:
	var gap: float = rider.progress - ride.progress
	return not rider.away and gap > 0.8 and gap < 13.0 and absf(rider.lateral - ride.lateral) < 1.0

## Whoever has his place in front of you or behind you, and is there, need not move over.
## Only when you come past at speed.
func _in_line(rider: Mover, ride: Node) -> bool:
	if duel.racing(rivals.find(rider)): return false # Now it counts.
	var ahead: float = rider.progress - ride.progress
	if ahead > 0.8: return rider.gap > 0.0 and ride.speed - rider.speed < 1.6
	return ahead < -1.9 and rider.gap < 0.0 and rider.speed - ride.speed < 1.6

## Elbows out: whoever still gets too close moves over quickly, or waits behind.
func _no_contact(rider: Mover, index: int, ride: Node, dt: float) -> void:
	var here := route.locate(rider.progress, ride.way)
	var room := maxf(0.6, route.half_width(here.road, here.s) - 0.5)
	for k in index + 1:
		var other_progress: float = ride.progress if k == index else rivals[k].progress
		var other_lateral: float = ride.lateral if k == index else rivals[k].lateral
		if k < index and rivals[k].away: continue
		var ahead := other_progress - rider.progress
		var aside := rider.lateral - other_lateral
		if absf(ahead) > 2.6 or absf(aside) > 0.75: continue
		if k == index and _in_line(rider, ride):
			if ahead < 0.0: # He keeps his line, and his distance.
				rider.progress += minf(2.1 + ahead, dt * 1.5) if ahead > -2.1 else 0.0
				rider.speed = maxf(rider.speed, ride.speed)
			continue
		var side := 1.0 if aside >= 0.0 else -1.0
		if absf(other_lateral + side * 0.8) > room and absf(aside) < 0.4: side = -side
		rider.lateral = clampf(move_toward(rider.lateral, other_lateral + side * 0.8, dt * 2.2), -room, room)
		if duel.racing(index) and k < index and not duel.racing(k): continue # He squeezes past.
		if ahead > 0.0 and ahead < 1.9 and absf(rider.lateral - other_lateral) < 0.5:
			rider.progress -= minf(1.9 - ahead, dt * 1.5)
			rider.speed = minf(rider.speed, pace if not duel.racing(index) else ride.speed if k == index else rivals[k].speed)

## Riders pass beside each other, and beside you.
func _keep_clear(rider: Mover, index: int, ride: Node) -> void:
	var here := route.locate(rider.progress, ride.way)
	var room := maxf(0.6, route.half_width(here.road, here.s) - 0.5)
	for k in index + 1: # The player, and the riders before this one in the list.
		var other_progress: float = ride.progress if k == index else rivals[k].progress
		var other_lateral: float = ride.lateral if k == index else rivals[k].lateral
		if k < index and rivals[k].away: continue
		if k == index and _in_line(rider, ride) or k < index and follows(rider, ride): continue
		if absf(other_progress - rider.progress) > (4.5 if k == index or rivals[k].gap * rider.gap < 0.0 else 2.7) or absf(rider.aim - other_lateral) >= 0.85: continue
		var side := 1.0 if rider.lateral >= other_lateral else -1.0
		if absf(other_lateral + side * 0.85) > room: side = -side
		rider.aim = other_lateral + side * 0.85

## Running distance where vehicles leave the race; INF when they stay with it.
func cars_at(way: int) -> float:
	var exit := _exit(way)
	return route.progress_of(exit.road, exit.s, way) if not exit.is_empty() else INF

## The side road for vehicles on this way.
func _exit(way: int) -> Dictionary:
	if not route.cars.is_empty() and route.progress_of(route.cars.road, route.cars.s, way) < INF: return route.cars
	for item in route.more_cars:
		if route.progress_of(item.road, item.s, way) < INF: return item
	return {}

func _way_off(way: int) -> float:
	var exit := _exit(way)
	return route.roads[exit.to].length - 2.0 if not exit.is_empty() else 0.0

## Nobody drives into a tunnel under a track.
func stay_outside() -> void:
	for mover: Mover in [car, lead, second]:
		mover.away = true
		mover.node.hide()

## Hold a distance to the player without overshooting or braking hard.
func _chase(mover: Mover, player: float, reference: float, dt: float, grip: float, limit: float, calm := false) -> void:
	var error := player + mover.gap - mover.progress
	var wish := reference + clampf(error * (0.12 if calm else 0.35), -reference * (0.25 if calm else 0.6), 2.5 if calm else 5.0)
	if mover.progress <= mover.wait_at + 0.5 and error < 0.0: wish = 0.0
	if error < -40.0: wish = minf(wish, 1.0)
	if limit < INF: wish = minf(wish, sqrt(maxf(0.0, limit - mover.progress) * 2.0 * 2.2))
	mover.speed = move_toward(mover.speed, maxf(0.0, wish), grip * dt)
	mover.progress += mover.speed * dt
	mover.lateral = move_toward(mover.lateral, mover.aim, dt * 0.8)

## Slipstream: behind the other riders by the same rule as the pacers on the track,
## behind the motorbikes and the car as behind a derny.
func shelter(progress: float, lateral: float, vehicles := true) -> float:
	var best := 0.0
	if vehicles:
		for mover: Mover in [lead, second, car]:
			if mover.away or not mover.node.visible or mover.speed < 1.0: continue
			var wide := 0.6 if mover == car else 1.0
			best = maxf(best, Session.draft_reduction(mover.progress - progress, (lateral - mover.lateral) * wide, BEHIND_CAR if mover == car else BEHIND_MOTOR))
	for rider in rivals:
		if rider.away: continue
		var aside := absf(lateral - rider.lateral)
		var gap := rider.progress - progress
		best = maxf(best, _behind(gap, aside))
	return best

## The same for a rider who races: behind the vehicles, the others and you.
func _slipstream(rider: Mover, ride: Node) -> float:
	var was := rider.away
	rider.away = true # Not behind himself.
	var best := shelter(rider.progress, rider.lateral)
	rider.away = was
	return maxf(best, _behind(ride.progress - rider.progress, absf(ride.lateral - rider.lateral)))

func _behind(gap: float, aside: float) -> float:
	return 0.5 * minf(1.0, (14.0 - gap) / 10.0) * pow(1.0 - aside, 2.0) if aside < 1.0 and gap > 1.5 and gap < 14.0 else 0.0

## Who rides just ahead of him, near his own line.
func _wheel(rider: Mover, index: int, ride: Node) -> Dictionary:
	var best := {}
	for k in rivals.size() + 1:
		if k == index or k < rivals.size() and (rivals[k].away or not duel.racing(k)): continue # Whoever lets go, is no wheel to wait for.
		var gap: float = (ride.progress if k == rivals.size() else rivals[k].progress) - rider.progress
		var line: float = ride.lateral if k == rivals.size() else rivals[k].lateral
		if gap < 0.9 or gap > 12.0 or absf(line - rider.lateral) > 1.6 or not best.is_empty() and best.gap < gap: continue
		best = {"gap": gap, "speed": ride.speed if k == rivals.size() else rivals[k].speed, "lateral": line}
	return best

func present(dt: float, ride: Node) -> void:
	var turn_off := cars_at(ride.way)
	for mover: Mover in [car, lead, second]:
		if not mover.node.visible: continue
		var at := route.locate(mover.progress, ride.way)
		if mover.away:
			if turn_off == INF or mover.progress - turn_off > _way_off(ride.way):
				mover.node.hide()
				continue
			at = {"road": _exit(ride.way).to, "s": mover.progress - turn_off}
		_place(mover, at.road, at.s, dt, 0.0 if mover == car else 1.0)
		mover.dust.emitting = mover.speed > 3.0 and ride.air.amount < 0.3 and route.muddy_verge(at.road) and route.crr(at.road, at.s) > 0.0
		if mover != car:
			var bike := mover.node.get_child(0)
			bike.animator.speed_scale = 1.0 if mover.speed > 0.5 else 0.0
		if mover == lead: operator.follow(dt, visit == "beside" or (visit == "leave" and mover.progress < ride.progress + 7.0), ride.game.bikes[0].global_position + Vector3.UP * 1.05)
	if not ride.outside and ride.rides > 0: return # On the track; tour_ride places them there.
	for rider in rivals:
		if rider.away: continue
		if ride.beyond_road(rider.progress): # Already on the track, just ahead of you.
			ride.place_on_track(rider, dt)
			continue
		var at := route.locate(rider.progress, ride.way)
		_place(rider, at.road, at.s, dt, 1.0)
		var cadence := clampf(rider.speed * 8.6, 0.0, 104.0)
		rider.node.get_child(0).pedal(dt, cadence, 330.0 if rider.gap > 10.0 or duel.racing(rivals.find(rider)) else 210.0)

func _place(mover: Mover, road: int, s: float, dt: float, leans: float) -> void:
	var half := route.half_width(road, s) - (1.0 if leans == 0.0 else 0.5)
	# Whoever keeps looking for room would tremble: draw where he is on average.
	mover.shown = mover.lateral if absf(mover.lateral - mover.shown) > 0.9 else lerpf(mover.shown, mover.lateral, 1.0 - exp(-dt * 7.0))
	var lateral := clampf(mover.shown, -half, half)
	var p := route.at(road, s, lateral)
	var ahead := route.at(road, s + 1.2, lateral)
	var behind := route.at(road, s - 1.2, lateral)
	var forward := (ahead - behind).normalized()
	var rough := 1.0 if route.crr(road, s) > 0.0 else 0.0
	p.y += (0.012 * sin(s * 7.3) + 0.008 * sin(s * 12.9 + mover.gap)) * rough
	var target := atan(mover.speed * mover.speed * route.curvature(road, s) / 9.81) if road >= 0 else 0.0
	mover.lean = lerpf(mover.lean, clampf(target, -0.6, 0.6) * leans, 1.0 - exp(-5.0 * dt))
	mover.node.basis = Basis.looking_at(-forward) * Basis(Vector3.BACK, mover.lean + rough * 0.012 * sin(s * 5.1))
	mover.node.position = p
