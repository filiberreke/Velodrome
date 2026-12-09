extends RefCounted
## Madison pair: index 0 is the lead-out, index 1 is the race rider.
const SoloPhysics := preload("res://pursuit_pacer.gd")
const Exchange := preload("res://madison_exchange.gd")
const RECEIVER_LANE := 3.58
const GIVER_LANE := 2.38
const GRAB_BEFORE_EXIT_M := 18.0
const EXCHANGE_APPROACH_M := 60.0
const WHEEL_GAP_M := 2.0 # Room for both bikes while staying close in the draft.
const RELEASE_AFTER_EXIT_M := 12.0
const RELEASE_CUE_M := 3.0
const MIN_HOLD_BEFORE_EXIT_M := 7.0
const ALONGSIDE_BEFORE_GRAB_M := 31.0
const ALONGSIDE_GAP_M := -0.42
const LAST_GRAB_GAP_M := 0.10
const RECEIVER_RELEASE_LEAD_M := 0.40
const SLING_ENERGY_FRACTION := 0.20

var madison := Exchange.new()
var animation: Node
var leadout: Node3D
var bikes: Array[Node3D] = []
var distances: Array[float] = [0.0, 0.0]
var speeds: Array[float] = [0.0, 0.0]
var lane_offsets: Array[float] = [GIVER_LANE, GIVER_LANE]
var finish_times: Array[float] = [-1.0, -1.0]
var finished := false
var bend_exit_m := 0.0
var grab_m := 0.0
var sling_start_m := 0.0
var contact_gap_m := 0.0
var approach_lane := -1.0
var draft_reduction := 0.0
var leader_power_w := 0.0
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
	draft_reduction = 0.0
	leader_power_w = 0.0

func prepare(race: Node3D) -> void:
	clear()
	game = race
	madison.reset()
	madison.advanced = true
	madison.receiver_approaches_from_behind = true
	# Race speed follows the player's power through the exchange.
	madison.giver_max_kmh = INF
	madison.lap_length_m = game.LAP
	# The finish is near the end of the straight, measured from the final bank transition.
	var last_straight: float = game.STRAIGHT - game.venue.transition_m - game.FINISH_STRAIGHT_CLEARANCE_M
	bend_exit_m = game.LAP * roundf(500.0 / game.LAP) - last_straight
	grab_m = bend_exit_m - GRAB_BEFORE_EXIT_M
	handoff_done = false
	contact_gap_m = 0.0
	approach_lane = -1.0
	release_distance = -1.0
	distances.assign([WHEEL_GAP_M, 0.0])
	speeds.fill(0.0)
	lane_offsets.assign([GIVER_LANE, GIVER_LANE])
	game.player_lane = game.LANES.find(GIVER_LANE)
	game.lane_offsets[0] = GIVER_LANE
	if game.bikes.is_empty():
		return
	leadout = Node3D.new()
	leadout.name = "FlyingLapLeadout"
	var player: Node = game.bikes[0].get_child(0)
	var rider := preload("res://rider_visual.gd").new()
	rider.set_meta("rider_index", 1)
	rider.set_meta("appearance_profile", player.get_meta("appearance_profile", player.get_meta("rider_index", 0)))
	game.PlayerAppearance.prepare_rider(rider, game.player_appearance.resolve(game.get_player_appearance_base()))
	leadout.add_child(rider)
	game.add_child(game.InterpolationGuard.interpolate(leadout))
	leadout.hide()
	bikes.assign([leadout, game.bikes[0]])
	animation = preload("res://madison_animation.gd").new()
	game.add_child(animation)

func apply_outfit(outfit: Dictionary) -> void:
	if is_instance_valid(leadout):
		game.PlayerAppearance.apply_to_rider(leadout.get_child(0), outfit)

func controls_leadout() -> bool:
	return is_instance_valid(game) and not handoff_done

func exchange_approach_started() -> bool:
	return distances[0] >= grab_m - EXCHANGE_APPROACH_M

func grab_button(source: String, pressed: bool) -> void:
	if not pressed:
		if input_sources.erase(source) and input_sources.is_empty():
			madison.button(false)
		return
	if not controls_leadout() or game.start_state != "RUN_UP" or not madison.active:
		return
	var was_held := not input_sources.is_empty()
	input_sources[source] = true
	if was_held:
		return
	madison.button(true)
	if madison.phase == Exchange.Phase.GRAB:
		sling_start_m = distances[0]
		contact_gap_m = distances[1] - distances[0]

func cancel_input(source: String) -> void:
	if input_sources.erase(source) and input_sources.is_empty():
		madison.cancel()

func clear_input() -> void:
	input_sources.clear()
	if madison.held:
		madison.cancel()

func _at(distance: float, lane: float) -> Vector3:
	return game._at(distance, lane)

func _release(giver: int, receiver: int, efficiency: float) -> void:
	# The lead-out hands over a share of their kinetic energy. With equal
	# rider masses, energy is proportional to squared speed.
	var transfer := speeds[giver] * speeds[giver] * SLING_ENERGY_FRACTION * efficiency
	speeds[giver] = sqrt(speeds[giver] * speeds[giver] - transfer)
	speeds[receiver] = sqrt(speeds[receiver] * speeds[receiver] + transfer)
	release_distance = distances[0]
	_handoff()

func _handoff() -> void:
	handoff_done = true
	draft_reduction = 0.0
	leader_power_w = 0.0
	game.player_lane = game.LANES.find(RECEIVER_LANE)

func step(dt: float) -> void:
	var player_power: float = game._pc_power(dt)
	if handoff_done:
		_advance_rider(1, game.LANES[game.player_lane], player_power, dt)
		# The receiver is outside. Let the lead-out peel away to the inside.
		_advance_rider(0, game.LANES[0], 0.0, dt)
		if madison.active: madison.step(self, dt)
	else:
		_update_draft()
		# Only aerodynamic drag is reduced. Measure the saving as a share
		# of the total power needed on the same line, including rolling drag.
		var air_drag: float = game.LEGACY_AIR_DRAG * speeds[0] * speeds[0]
		var saved_fraction: float = draft_reduction * air_drag / (air_drag + game.LEGACY_ROLLING_FORCE_N)
		leader_power_w = player_power / (1.0 - saved_fraction)
		if exchange_approach_started() and approach_lane < 0.0:
			approach_lane = lane_offsets[0]
		var previous_leader := distances[0]
		var move_out := _move_out_progress(previous_leader)
		var leader_lane: float = lerpf(approach_lane, GIVER_LANE, move_out) if approach_lane >= 0.0 else game.LANES[game.player_lane]
		_advance_rider(0, leader_lane, leader_power_w, dt)
		_position_receiver(dt, move_out, previous_leader)
		if move_out >= 1.0:
			_update_exchange(dt)
		if not handoff_done and distances[0] >= bend_exit_m + RELEASE_AFTER_EXIT_M:
			madison.cancel(TranslationServer.translate("MADISON_MISSED_GRAB"))
			_handoff()
	game.distances[0] = distances[1]
	game.speeds[0] = speeds[1]
	game.lane_offsets[0] = lane_offsets[1]

func _update_exchange(dt: float) -> void:
	var progress := distances[0]
	var too_late_to_grab := progress >= bend_exit_m - MIN_HOLD_BEFORE_EXIT_M
	if too_late_to_grab and madison.phase == Exchange.Phase.APPROACH:
		madison.cancel(TranslationServer.translate("MADISON_MISSED_GRAB"))
	if madison.active or not too_late_to_grab:
		madison.step(self, dt, _sling_phase(progress))

func _update_draft() -> void:
	var gap := distances[0] - distances[1]
	var lateral := absf(lane_offsets[0] - lane_offsets[1])
	var shelter := 0.0
	if speeds[1] >= game.DRAFT_MIN_SPEED_MPS and gap > 0.35 and gap < 9.0 and lateral < 1.15:
		var real_gap := _at(distances[0], lane_offsets[0]).distance_to(_at(distances[1], lane_offsets[1]))
		if real_gap >= 1.0 and real_gap <= 9.0:
			shelter = game._single_wheel_drag_reduction(gap, lateral) * game._race_draft_speed_factor(speeds[1])
	draft_reduction = shelter

func _sling_phase(distance: float) -> float:
	if distance <= bend_exit_m:
		return madison.peak_t * clampf(inverse_lerp(sling_start_m, bend_exit_m, distance), 0.0, 1.0)
	var late := (distance - bend_exit_m) / RELEASE_AFTER_EXIT_M
	return lerpf(madison.peak_t, 1.0, late)

func _advance_rider(index: int, target: float, power: float, dt: float) -> void:
	var distance := distances[index]
	var previous_lane := lane_offsets[index]
	var lane: float = move_toward(previous_lane, target, game.LANE_CHANGE_MPS * dt)
	if index == 0 and not handoff_done and approach_lane >= 0.0:
		lane = target
	lane_offsets[index] = lane
	var height := _at(distance, lane).y - _at(distance, previous_lane).y
	var result := SoloPhysics.advance(game, distance, speeds[index], power, dt, lane, 0.0, height, absf(lane - previous_lane))
	speeds[index] = float(result.speed)
	distances[index] += float(result.step)

func _move_out_progress(progress: float) -> float:
	return smoothstep(grab_m - EXCHANGE_APPROACH_M, grab_m - ALONGSIDE_BEFORE_GRAB_M, progress)

func _position_receiver(dt: float, move_out: float, previous_leader: float) -> void:
	var progress := distances[0]
	var previous := distances[1]
	var gap: float
	if madison.phase in [Exchange.Phase.GRAB, Exchange.Phase.SLING]:
		# Continue to move forward beside the lead-out while holding hands.
		var hold_progress := smoothstep(sling_start_m, bend_exit_m + RELEASE_AFTER_EXIT_M, progress)
		gap = lerpf(contact_gap_m, RECEIVER_RELEASE_LEAD_M, hold_progress)
	else:
		# Move out from the wheel, then creep forward within reach. This keeps
		# the grab window open while both bikes travel through the final bend.
		var pull_up := smoothstep(0.10, 1.0, move_out)
		var alongside := smoothstep(grab_m - ALONGSIDE_BEFORE_GRAB_M, bend_exit_m - MIN_HOLD_BEFORE_EXIT_M, progress)
		gap = lerpf(-WHEEL_GAP_M, ALONGSIDE_GAP_M, pull_up)
		gap += (LAST_GRAB_GAP_M - ALONGSIDE_GAP_M) * alongside
		# A cancelled grab must not pull the receiver back into formation.
		gap = maxf(gap, previous - previous_leader)
	lane_offsets[1] = lerpf(approach_lane, RECEIVER_LANE, move_out) if approach_lane >= 0.0 else lane_offsets[0]
	distances[1] = progress + gap
	var metric: float = game._path_metric(previous, lane_offsets[1])
	speeds[1] = (distances[1] - previous) / dt * metric

func exchange_hud_state(grab_key: String) -> Dictionary:
	if not madison.active or madison.phase not in [Exchange.Phase.APPROACH, Exchange.Phase.GRAB, Exchange.Phase.SLING]:
		return {}
	var state := madison.parameters()
	state["caption"] = TranslationServer.translate("FLYING_LAP_HAND_SLING")
	state["grab_hint"] = TranslationServer.translate("FLYING_LAP_GRAB") % grab_key
	state["instruction"] = TranslationServer.translate("FLYING_LAP_EXCHANGE_APPROACH")
	if madison.phase in [Exchange.Phase.GRAB, Exchange.Phase.SLING]:
		state["release_window"] = Vector2(_sling_phase(bend_exit_m - RELEASE_CUE_M), _sling_phase(bend_exit_m + RELEASE_CUE_M))
		state["release_hint"] = _release_hint(grab_key)
	return state

func _release_hint(grab_key: String) -> String:
	var to_exit := bend_exit_m - distances[0]
	if to_exit <= RELEASE_CUE_M:
		return TranslationServer.translate("FLYING_LAP_RELEASE") % grab_key
	return TranslationServer.translate("FLYING_LAP_HOLD") % ceili(to_exit)

func notice(grab_key: String) -> String:
	if handoff_done:
		var steer_self := TranslationServer.translate("FLYING_LAP_STEER_SELF")
		if not madison.failure_reason.is_empty():
			return "%s · %s" % [madison.failure_reason, steer_self]
		if release_distance >= 0.0:
			var score: String = TranslationServer.translate("FLYING_LAP_EXCHANGE_SCORE") % roundi(madison.score_percent())
			return "%s · %s" % [score, steer_self]
		return steer_self
	if madison.can_grab:
		return TranslationServer.translate("FLYING_LAP_GRAB") % grab_key
	if madison.phase in [Exchange.Phase.GRAB, Exchange.Phase.SLING]:
		return _release_hint(grab_key)
	if not madison.failure_reason.is_empty():
		return madison.failure_reason
	if exchange_approach_started():
		return TranslationServer.translate("FLYING_LAP_EXCHANGE_APPROACH")
	return TranslationServer.translate("FLYING_LAP_STEER_LEADOUT")

func present(dt: float) -> void:
	if not is_instance_valid(leadout):
		return
	leadout.visible = game.start_state == "RUN_UP" and (not controls_leadout() or game.camera_mode != 2 or game.look_back_held)
	if game.start_state != "RUN_UP":
		if is_instance_valid(animation.rig_g): animation.clear()
		return
	var lane := lane_offsets[0] + madison.visual_offsets[0]
	var distance := distances[0]
	var tangent: Vector3 = game._direction(distance, lane)
	var roll: float = game._smooth_rider_lean(leadout.rotation.z, distance, speeds[0], dt)
	leadout.position = _at(distance - game.FRONT_WHEEL_TIP_M, lane) + Vector3.UP * game._rider_model_lift(roll)
	leadout.rotation = Vector3(0.0, atan2(tangent.x, tangent.z), roll)
	leadout.get_child(0).pedal(dt, clampf(speeds[0] * 6.0, 0.0, 120.0), leader_power_w)
	animation.update_pair(self, dt)
