extends RefCounted
## Madison pair: index 0 is the lead-out, index 1 is the race rider.
const SoloPhysics := preload("res://pursuit_pacer.gd")
const Exchange := preload("res://madison_exchange.gd")
const RECEIVER_LANE := 3.58
const GIVER_LANE := 2.38
const GRAB_BEFORE_EXIT_M := 18.0

var madison := Exchange.new()
var animation: Node
var leadout: Node3D
var bikes: Array[Node3D] = []
var distances: Array[float] = [0.0, 0.0]
var speeds: Array[float] = [0.0, 0.0]
var lane_offsets: Array[float] = [GIVER_LANE, GIVER_LANE]
var finish_times: Array[float] = [-1.0, -1.0]
var baseline_speed := 0.0
var finished := false
var bend_exit_m := 0.0
var grab_m := 0.0
var sling_start_m := 0.0
var grabbed := false
var input_sources := {}
var handoff_done := false
var release_distance := -1.0
var game: Node3D

func _init() -> void:
	madison.released.connect(_release)

func clear() -> void:
	if is_instance_valid(animation):
		animation.clear()
		animation.queue_free()
	if is_instance_valid(leadout):
		leadout.hide()
		leadout.queue_free()
	animation = null
	leadout = null
	bikes.clear()
	game = null
	input_sources.clear()

func prepare(race: Node3D) -> void:
	clear()
	game = race
	madison.reset()
	madison.lap_length_m = game.LAP
	# The finish is near the end of the straight, measured from the final bank transition.
	var last_straight: float = game.STRAIGHT - game.venue.transition_m - game.FINISH_STRAIGHT_CLEARANCE_M
	bend_exit_m = game.LAP * roundf(500.0 / game.LAP) - last_straight
	grab_m = bend_exit_m - GRAB_BEFORE_EXIT_M
	handoff_done = false
	grabbed = false
	release_distance = -1.0
	distances.assign([3.0, 0.0])
	speeds.fill(0.0)
	lane_offsets.assign([GIVER_LANE, GIVER_LANE])
	game.player_lane = game.LANES.find(GIVER_LANE)
	game.lane_offsets[0] = GIVER_LANE
	if game.bikes.is_empty():
		return
	leadout = Node3D.new()
	leadout.name = "FlyingLapLeadout"
	var rider := preload("res://rider_visual.gd").new()
	rider.set_meta("jersey_config", {"country_kit": "netherlands"})
	rider.set_meta("rider_index", 1)
	leadout.add_child(rider)
	game.add_child(leadout)
	leadout.hide()
	bikes.assign([leadout, game.bikes[0]])
	animation = preload("res://madison_animation.gd").new()
	game.add_child(animation)

func controls_leadout() -> bool:
	return is_instance_valid(game) and not handoff_done

func grab_button(source: String, pressed: bool) -> void:
	if not pressed:
		input_sources.erase(source)
		madison.button(not input_sources.is_empty())
	elif controls_leadout() and game.start_state == "RUN_UP":
		input_sources[source] = true
		madison.button(true)
		if madison.phase == Exchange.Phase.GRAB and madison.elapsed == 0.0:
			sling_start_m = distances[0]
			grabbed = true

func clear_input() -> void:
	input_sources.clear()
	madison.button(false)

func _at(distance: float, lane: float) -> Vector3:
	return game._at(distance, lane)

func _release(giver: int, receiver: int, efficiency: float) -> void:
	madison.apply_release(self, giver, receiver, efficiency)
	release_distance = distances[0]

func step(dt: float) -> void:
	if handoff_done:
		_advance_rider(1, game.LANES[game.player_lane], game.watts, dt)
		_advance_rider(0, 6.58, 0.0, dt)
		if madison.active: madison.step(self, dt)
	else:
		_advance_rider(0, game.LANES[game.player_lane], game.watts, dt)
		_position_receiver(dt)
		if distances[0] >= grab_m - 12.0:
			var sling_progress := inverse_lerp(sling_start_m, bend_exit_m, distances[0])
			madison.step(self, dt, clampf(sling_progress, 0.0, 1.0))
		if distances[0] >= bend_exit_m:
			handoff_done = true
			game.player_lane = game.LANES.find(RECEIVER_LANE)
			if release_distance < 0.0:
				madison.cancel(TranslationServer.translate("MADISON_MISSED_GRAB"))
	game.distances[0] = distances[1]
	game.speeds[0] = speeds[1]
	game.lane_offsets[0] = lane_offsets[1]

func _advance_rider(index: int, target: float, power: float, dt: float) -> void:
	var distance := distances[index]
	var previous_lane := lane_offsets[index]
	var lane: float = move_toward(previous_lane, target, game.LANE_CHANGE_MPS * dt)
	lane_offsets[index] = lane
	var height := _at(distance, lane).y - _at(distance, previous_lane).y
	var result := SoloPhysics.advance(game, distance, speeds[index], power, dt, lane, 0.0, height, absf(lane - previous_lane))
	speeds[index] = float(result.speed)
	if index == 0 and not handoff_done and distance >= grab_m - 45.0:
		# Match the maximum speed of the Madison exchange during the approach.
		speeds[index] = minf(speeds[index], 54.0 / 3.6)
	distances[index] += speeds[index] * dt / game._path_metric(distance, lane)

func _position_receiver(dt: float) -> void:
	# Move the waiting rider up alongside the lead-out before the hand-sling.
	# The two bikes keep their longitudinal gap during hand contact.
	var progress := distances[0]
	var alongside := smoothstep(grab_m - 62.0, grab_m - 12.0, progress)
	var gap := lerpf(-3.0, 3.0, alongside) * (1.0 - smoothstep(grab_m - 12.0, grab_m, progress))
	if not grabbed:
		gap -= 3.0 * smoothstep(grab_m + 1.0, grab_m + 6.0, progress)
	distances[1] = progress + gap
	lane_offsets[1] = lerpf(GIVER_LANE, RECEIVER_LANE, smoothstep(grab_m - 75.0, grab_m - 40.0, progress))
	if madison.phase in [Exchange.Phase.GRAB, Exchange.Phase.SLING]:
		speeds[1] = lerpf(speeds[1], speeds[0], minf(dt * 5.0, 1.0))
	else:
		speeds[1] = maxf(0.0, speeds[0] - 0.7 * alongside)

func notice(grab_key: String) -> String:
	if madison.can_grab:
		return TranslationServer.translate("FLYING_LAP_GRAB") % grab_key
	if madison.phase in [Exchange.Phase.GRAB, Exchange.Phase.SLING]:
		return TranslationServer.translate("FLYING_LAP_SLING")
	if not handoff_done:
		if not madison.failure_reason.is_empty():
			return madison.failure_reason
		if distances[0] >= grab_m - 40.0:
			return TranslationServer.translate("FLYING_LAP_EXCHANGE_LANE")
		return TranslationServer.translate("FLYING_LAP_STEER_LEADOUT")
	return TranslationServer.translate("FLYING_LAP_STEER_SELF")

func present(dt: float) -> void:
	if not is_instance_valid(leadout):
		return
	leadout.visible = game.start_state == "RUN_UP" and (not controls_leadout() or game.camera_mode != 2 or game.look_back_held)
	if game.start_state != "RUN_UP":
		if is_instance_valid(animation.rig_g): animation.clear()
		return
	var lane := lane_offsets[0] + madison.visual_offsets[0]
	var distance := distances[0] - float(game.FRONT_WHEEL_TIP_M)
	var tangent: Vector3 = game._direction(distance, lane)
	leadout.position = _at(distance, lane) + Vector3.UP * 0.085
	leadout.rotation.y = atan2(tangent.x, tangent.z)
	leadout.get_child(0).pedal(dt, clampf(speeds[0] * 6.0, 0.0, 120.0), game.watts if controls_leadout() else 0.0)
	animation.update_pair(self, dt)
