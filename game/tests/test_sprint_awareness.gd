extends "res://tests/test_sprint_simulations.gd"
const LookBack := preload("res://contact/look_back_layer.gd")
const RiderVisual := preload("res://rider_visual.gd")
var awareness_results: Array[Dictionary] = []

class Cue extends Node:
	var weight := 0.0
	var side := 0.0
	func set_look_back(amount: float, direction: float) -> void:
		weight = amount; side = direction

func brain(seed_value: int = 1):
	var ai := SprintAI.new()
	ai.reset([0, 2], [1.0, 1.0], [2.38, 1.18])
	ai.rng.seed = seed_value; ai.prepare_tactics()
	ai.has_rolled = true; ai.prefers_lead = true
	ai.long_attack_progress = 1.0; ai.launch_seconds = 1.0
	ai.next_look_back_clock = 1000.0
	return ai

func fast_reaction(ai: SprintAI, dt: float, gap: float) -> float:
	for sample in range(ceili(0.5 / dt) + 1):
		var elapsed := sample * dt
		if ai._observe_attack(dt, 20.0 + elapsed, [100.0 + gap, 100.0], [14.0, 10.0], false): return elapsed
	return INF

func check_visibility() -> void:
	for dt in [0.025, 0.05, 0.1, 0.25]:
		for sample in range(16):
			var follower = brain(sample)
			var following_delay := fast_reaction(follower, dt, 2.7)
			var watching = brain(sample)
			watching.look_back_weight = 1.0
			var watching_delay := fast_reaction(watching, dt, -2.7)
			check(following_delay <= 0.12 + dt and watching_delay == following_delay, "Wheel and rearward sight give the same nearly instant reaction")
			var blind = brain(sample)
			for tick in range(ceili(2.0 / dt)):
				check(not blind._observe_attack(dt, 18.0 + tick * dt, [97.3, 100.0], [14.0, 10.0], false), "A forward-looking leader cannot see an attack behind")
			check(not blind.reaction_pending and blind.player_acceleration == 0.0, "An unseen attack has no pending reaction or hidden acceleration feed-forward")
			var passed_delay := fast_reaction(blind, dt, 0.1)
			check(passed_delay <= 0.12 + dt, "A passing rider becomes visible immediately without waiting for a glance")
	var half_turned = brain()
	half_turned.look_back_weight = 0.2
	check(not half_turned._observe_attack(0.1, 20.0, [97.3, 100.0], [14.0, 10.0], false), "Turning only slightly does not yet expose the rearward view")
	half_turned.look_back_weight = SprintAI.LOOK_BACK_SIGHT_WEIGHT
	check(fast_reaction(half_turned, 0.1, -2.7) <= 0.2, "Rearward vision starts at the shared visual pose threshold")
	var distant = brain(); distant.look_back_weight = 1.0
	check(fast_reaction(distant, 0.1, -20.0) <= 0.2, "Looking back also reveals an attacker further behind")
	# No indirect reaction through the ordinary LEAD power branch either.
	var slow = brain(); var attacking = brain()
	for tick in range(20):
		slow.step(0.1, 20.0 + tick * 0.1, [97.3, 100.0], [8.0, 10.0], [2.38, 1.18], [0.0, 0.0], [-1.0, -1.0], [0, 2], 3, 100.0, [0, 0])
		attacking.step(0.1, 20.0 + tick * 0.1, [97.3, 100.0], [18.0, 10.0], [2.38, 1.18], [0.0, 0.0], [-1.0, -1.0], [0, 2], 3, 100.0, [0, 0])
		check(is_equal_approx(slow.power_w[1], attacking.power_w[1]) and not attacking.wheel_chase_active, "Unseen acceleration cannot alter leader power or start an emergency burst")

func check_glances() -> void:
	for dt in [0.05, 0.1, 0.25]:
		var ai = brain(31); var replay = brain(31)
		ai.next_look_back_clock = -1.0; replay.next_look_back_clock = -1.0
		var glances := 0; var was_looking := false; var blended := false
		for tick in range(ceili(60.0 / dt)):
			var clock: float = 4.0 + tick * dt
			ai._update_look_back(dt, clock, [90.0, 100.0], [10.0, 10.0], [1.18, 2.38], false)
			replay._update_look_back(dt, clock, [90.0, 100.0], [10.0, 10.0], [1.18, 2.38], false)
			var looking: bool = ai.look_back_weight >= SprintAI.LOOK_BACK_SIGHT_WEIGHT
			if looking and not was_looking: glances += 1
			was_looking = looking
			blended = blended or (ai.look_back_weight > 0.0 and ai.look_back_weight < 1.0)
			check(ai.look_back_weight == replay.look_back_weight, "Replay uses the same glance schedule at a fixed timestep")
		check(glances >= 6 and glances <= 16 and blended, "A leader checks behind regularly with a smooth entry and return")
		ai.sprint_started[1] = true
		for tick in range(ceili(3.0 / dt)):
			ai._update_look_back(dt, 70.0 + tick * dt, [90.0, 100.0], [10.0, 10.0], [1.18, 2.38], false)
		check(ai.look_back_weight == 0.0 and ai.next_look_back_clock < 0.0, "Starting the sprint fades the glance and prevents another")
		ai.sprint_started[1] = false
		for tick in range(ceili(3.0 / dt)):
			ai._update_look_back(dt, 75.0 + tick * dt, [110.0, 100.0], [10.0, 10.0], [1.18, 2.38], false)
		check(ai.look_back_weight == 0.0 and ai.next_look_back_clock < 0.0, "Following a rider does not schedule unnecessary rearward glances")

func check_shoulder() -> void:
	# [own lane, chaser lane, shoulder]: right unless the chaser rides lower.
	for sample in [[0.6, 0.6, 1.0], [0.6, 0.5, 1.0], [0.6, 2.4, 1.0], [3.5, 3.5, 1.0], [3.5, 5.0, 1.0], [3.5, 0.6, -1.0], [2.4, 1.2, -1.0]]:
		var ai = brain(31); ai.next_look_back_clock = 4.0
		ai._update_look_back(0.1, 4.0, [90.0, 100.0], [10.0, 10.0], [sample[1], sample[0]], false)
		check(ai.look_back_started_clock == 4.0 and ai.look_back_side == sample[2], "The leader looks over the right shoulder unless the chaser rides lower: %s" % [sample])
	# The shoulders on a real track: left is the inside, right the outside.
	var game = fixture("velodrome", 2, 1)
	var forward: Vector3 = (game._at(101.0, 1.2) - game._at(100.0, 1.2)).normalized()
	var outside: Vector3 = (game._at(100.0, 3.0) - game._at(100.0, 1.0)).normalized()
	for side in [-1.0, 1.0]:
		var sk := skeleton_fixture(); root.add_child(sk)
		sk.rotation.y = atan2(forward.x, forward.z)
		var before := (sk.global_basis * sk.get_bone_global_pose(3).basis).orthonormalized()
		var layer := LookBack.new(); layer.weight = 1.0; layer.side = side
		layer.apply_pose(sk)
		var gaze := (sk.global_basis * sk.get_bone_global_pose(3).basis).orthonormalized() * before.inverse() * forward
		check(gaze.dot(outside) * side > 0.5, "The head turns to the chosen side of the track")
		layer.free(); sk.free()
	game.free()

func skeleton_fixture() -> Skeleton3D:
	var sk := Skeleton3D.new()
	var names := ["pelvis", "chest", "neck", "head", "hand.L", "hand.R", "crank"]
	var parents := [-1, 0, 1, 2, 1, 1, -1]
	for i in range(names.size()):
		sk.add_bone(names[i]); sk.set_bone_parent(i, parents[i])
		var rest := Transform3D(Basis.IDENTITY, Vector3(0, 0.2, 0))
		if i in [2, 3]: rest.basis = Basis(Vector3.RIGHT, -0.4 if i == 2 else 0.2)
		sk.set_bone_rest(i, rest)
	sk.reset_bone_poses()
	return sk

func check_pose() -> void:
	for pose in [0.0, -0.2, -0.4, 0.3]:
		for side in [-1.0, 1.0]:
			for amount in [0.0, 0.25, 0.6, 1.0]:
				var sk := skeleton_fixture()
				root.add_child(sk)
				sk.set_bone_pose_rotation(2, Quaternion(Vector3.RIGHT, pose))
				sk.set_bone_pose_rotation(6, Quaternion(Vector3.RIGHT, 1.4))
				var head_before := sk.get_bone_global_pose(3)
				var hands := [sk.get_bone_global_pose(4), sk.get_bone_global_pose(5)]
				var crank := sk.get_bone_pose_rotation(6)
				var layer := LookBack.new(); layer.weight = amount; layer.side = side
				layer.apply_pose(sk)
				var expected := Basis(Vector3.UP, -deg_to_rad(105.0) * side * amount) * head_before.basis
				check(sk.get_bone_global_pose(3).basis.is_equal_approx(expected), "Neck and head form the requested glance despite different animated/rest rotations")
				check(sk.get_bone_global_pose(4).is_equal_approx(hands[0]) and sk.get_bone_global_pose(5).is_equal_approx(hands[1]) and sk.get_bone_pose_rotation(6).is_equal_approx(crank), "Looking back preserves the grips, torso and pedal phase")
				layer.free(); sk.free()
	var visual := RiderVisual.new()
	visual.rig_scene = Node3D.new(); visual.add_child(visual.rig_scene)
	var sk := skeleton_fixture(); sk.name = "Skeleton3D"; visual.rig_scene.add_child(sk)
	visual.set_look_back(0.8, -1.0)
	check(is_instance_valid(visual.look_back_layer) and visual.look_back_layer.weight == 0.8, "The rider visual attaches the real pose modifier on demand")
	visual.set_look_back(0.0)
	check(visual.look_back_layer == null, "Inactive riders retain no glance modifier")
	visual.free()

func check_runtime_pose() -> void:
	var sk := skeleton_fixture(); root.add_child(sk)
	var base := sk.get_bone_global_pose(3).basis
	var layer := LookBack.new(); layer.weight = 0.8; layer.side = 1.0
	sk.add_child(layer)
	var samples: Array[Basis] = []
	layer.modification_processed.connect(func(): samples.append(sk.get_bone_global_pose(3).basis))
	for frame in range(4): await process_frame
	var expected := Basis(Vector3.UP, -deg_to_rad(105.0) * 0.8) * base
	check(not samples.is_empty(), "Godot executes the attached SkeletonModifier3D through its normal animation pipeline")
	for sample in samples: check(sample.is_equal_approx(expected), "The runtime glance does not accumulate rotations across frames")
	layer.weight = 0.0
	for frame in range(2): await process_frame
	check(samples[-1].is_equal_approx(base), "Ending the glance restores the incoming riding pose")
	sk.free()

func lead_attack(venue_id: String, profile: int, watching: bool, dt: float = 0.1) -> void:
	var game = fixture(venue_id, profile, 1)
	var position: float = game.LAP * 0.5
	game.distances.assign([position - 4.0, position]); game.speeds.fill(12.0); game.baseline_speed = 12.0
	game.lane_offsets.assign([2.38, 1.18]); game.x_ai.lane_targets.assign([2.38, 1.18])
	game.x_ai.has_rolled = true; game.x_ai.prefers_lead = true
	game.x_ai.long_attack_progress = 1.0; game.x_ai.launch_seconds = 8.0
	game.x_ai.next_look_back_clock = 1000.0
	game.x_ai.look_back_started_clock = 19.6 if watching else -1.0
	game.clock = 20.0
	var reaction_s := -1.0; var visible_s := -1.0; var gap_at_reaction := INF; var healthy := true
	while not game._all_riders_finished() and game.clock < 350.0:
		var elapsed: float = game.clock - 20.0
		game.watts = 1200.0 if elapsed < 3.0 else 700.0
		var ceiling: float = game.x_ai.power_limit(1, dt)
		game.clock += dt; game._advance_race(dt)
		var gap: float = game.distances[0] - game.distances[1]
		elapsed = game.clock - 20.0
		if visible_s < 0.0 and gap >= -SprintAI.PERIPHERAL_SIGHT_M: visible_s = elapsed
		if reaction_s < 0.0 and game.clock <= game.x_ai.react_until:
			reaction_s = elapsed; gap_at_reaction = gap
		if not watching and visible_s < 0.0:
			check(game.clock > game.x_ai.react_until and not game.x_ai.wheel_chase_active, "A blind leader cannot counter before the attacker is alongside in " + venue_id)
		if game.finish_times[1] < 0.0: healthy = healthy and game.ai_power_w[1] <= ceiling + 0.001
		healthy = healthy and game.x_ai.wprime[1] >= 0.0 and is_finite(game.speeds[1]) and game.speeds[1] >= 0.0
	check(game._all_riders_finished() and healthy, "Awareness scenario completes within real physical budgets")
	if watching:
		check(reaction_s >= 0.0 and reaction_s <= 0.12 + 2.0 * dt + 0.001 and gap_at_reaction < 0.0, "A leader looking back counters before the opponent is alongside")
	else:
		check(visible_s >= 0.0 and reaction_s >= visible_s - 0.001 and reaction_s <= visible_s + 0.12 + 2.0 * dt + 0.001, "A blind leader reacts promptly after the attacker is visibly alongside")
	var cue := Cue.new()
	game.x_ai.look_back_weight = 0.8; game.x_ai.look_back_side = -1.0
	game.finish_times[1] = -1.0; game.start_state = "RACING"; game.running = true; game.finished = false
	game._present_rider_look_back(cue, 1)
	check(cue.weight == 0.8 and cue.side == -1.0, "Rendered cue receives the same pose weight as tactical sight")
	game._present_rider_look_back(cue, 0)
	check(cue.weight == 0.0, "The automatic glance never controls the player's avatar")
	game.finish_times[1] = game.clock; game._present_rider_look_back(cue, 1)
	check(cue.weight == 0.0, "Finishing clears the visible glance")
	awareness_results.append({"venue":venue_id,"profile":profile,"watching":watching,"dt_s":dt,"reaction_s":reaction_s,"visible_s":visible_s,"gap_at_reaction_m":gap_at_reaction})
	cue.free(); game.free()

func run() -> void:
	check_visibility(); check_glances(); check_shoulder(); check_pose()
	await check_runtime_pose()
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		for profile in [1, 2, 3]:
			for watching in [false, true]: lead_attack(venue_id, profile, watching)
	for profile in [1, 2, 3]:
		for watching in [false, true]: lead_attack("velodrome", profile, watching, 1.0 / 60.0)
	print("SPRINT_AWARENESS_RESULTS ", JSON.stringify(awareness_results))
	print("SPRINT_AWARENESS races=", awareness_results.size(), " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
