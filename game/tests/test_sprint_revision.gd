extends "res://tests/test_sprint_scenario_catalogue.gd"
## New requirements complement the existing 39-scenario catalogue.
const Motion := preload("res://sprint_motion.gd")

func glances() -> void:
	for profile in [1,2,3]:
		for dt in [0.025,0.1,0.25]:
			var fractions: Array[float] = []
			for speed in [3.0,8.0,17.0]:
				var ai := brain(profile,77)
				check(is_equal_approx(ai._look_duration(19.9/3.6),3.0) and is_equal_approx(ai._look_forward_pause(19.9/3.6),1.0),"Below20kmh: three seconds behind and one second forward")
				var visible := 0.0; var gestures := 0
				var durations: Array[float] = []; var start := -1.0
				for n in range(ceili(60.0/dt)):
					var clock_value: float = 4.0+n*dt
					ai._update_look_back(dt,clock_value,[90.0,100.0],[speed,speed],[1.18,2.38],false)
					if ai.look_back_weight >= ai.LOOK_BACK_SIGHT_WEIGHT: visible += dt
					if ai.look_back_started_clock >= 0.0 and start < 0.0: start = ai.look_back_started_clock; gestures += 1
					if ai.look_back_started_clock < 0.0 and start >= 0.0:
						durations.append(clock_value-start); start = -1.0
				check(gestures >= 6 and durations.size() >= 5,"Regular real gestures at every tested speed and timestep")
				for duration in durations: check(absf(duration-ai._look_duration(speed)) <= dt+0.001,"Actual gesture duration follows speed")
				fractions.append(visible/60.0)
				ai._start_sprint(70.0,250.0,20.0)
				check(ai.look_back_weight == 0.0,"Own acceleration immediately ends the rearward pose")
				for n in range(100): ai._update_look_back(dt,70.0+n*dt,[90.0,100.0],[speed,speed],[1.18,2.38],false)
				check(ai.look_back_weight == 0.0 and ai.next_look_back_clock < 0.0,"No rearward glances after own launch")
			check(fractions[0] > fractions[1] and fractions[1] > fractions[2],"Time looking behind decreases as speed rises")

func height_and_information() -> void:
	for profile in [1,2,3]:
		var slow := brain(profile); var fast := brain(profile)
		for ai in [slow,fast]:
			ai.track_point = func(distance: float,lane: float):return Vector3(distance,lane*0.65,lane)
			ai.long_attack_progress = 1.0; ai.launch_seconds = 1.0
			ai.next_look_back_clock = 1000.0
		decision(slow,[55.0,60.0],[5.0,7.0],[1.18,1.18])
		decision(fast,[55.0,60.0],[20.0,7.0],[1.18,1.18])
		check(slow.state == "SETUP" and slow.lane_targets[1] >= 3.58,"First-lap height is prepared without an imminent own attack")
		check(is_equal_approx(slow.power_w[1],fast.power_w[1]) and not fast.wheel_chase_active,"Unseen speed does not influence first-lap positioning power")
		check(not slow.sprint_started[1] and not fast.sprint_started[1],"Height preparation does not force an attack")

func longer_kick() -> void:
	for profile in [1,2,3]:
		for dt in [0.025,0.1,0.25]:
			var ai := brain(profile)
			ai._start_sprint(20.0,350.0,30.0)
			var before: float = ai.wprime[1]
			for n in range(ceili(3.5/dt)):
				var cap := ai.power_limit(1,dt)
				var power := decision(ai,[350.0,400.0],[10.0,12.0],[2.38,1.18],20.0+n*dt,dt)
				check(power >= cap*0.95 and power <= cap+0.001,"The own launch lasts at least3.5s within the real physical ceiling")
			check(ai.wprime[1] < before and ai.wprime[1] >= 0.0,"The longer launch spends finite reserve")
			for n in range(ceili(1.0/dt)): decision(ai,[350.0,400.0],[10.0,12.0],[2.38,1.18],24.0+n*dt,dt)
			check(ai.power_w[1] < ai.power_limit(1,dt)*0.95,"After the launch the rider budgets effort to the finish")

func release_after_braking() -> void:
	# Isolate contact release from race tactics: a free corridor permits motion;
	# this does not promise a win against a stronger opponent who accelerates too.
	for lap in [166.6666667,250.0,500.0]:
		for dt in [0.025,0.1,0.25]:
			for follower in [0,1]:
				var leader: int = 1-follower
				var positions: Array[float] = [lap-4.0,lap]
				if follower == 1: positions.reverse()
				var velocities: Array[float] = [10.0,10.0]
				velocities[follower] = 16.0
				var lanes: Array[float] = [1.18,1.18]
				var escaped := false; var safe := true; var blocked := false
				for n in range(ceili(9.0/dt)):
					var elapsed: float = n*dt
					var prior: Array[float] = lanes.duplicate()
					var requested: Array[float] = lanes.duplicate()
					if elapsed >= 2.0: requested[leader] = move_toward(lanes[leader],3.58,1.15*dt)
					lanes = Motion.constrain_lanes(positions,velocities,prior,requested,[-1.0,-1.0],dt,lap)
					velocities[follower] = minf(16.0,velocities[follower]+1.0*dt)
					var proposed: Array[float] = [velocities[0]*dt,velocities[1]*dt]
					var steps := Motion.constrain_steps(positions,prior,lanes,proposed,[-1.0,-1.0],lap)
					var gap: float = fposmod(positions[0]-positions[1]+lap*0.5,lap)-lap*0.5
					safe = safe and not overlap_segment(Vector2(gap,prior[0]-prior[1]),Vector2(gap+steps[0]-steps[1],lanes[0]-lanes[1]))
					if elapsed < 2.0 and steps[follower] < proposed[follower]-0.0001: blocked = true
					for i in range(2): positions[i] += steps[i]; velocities[i] = steps[i]/dt
					escaped = escaped or positions[follower] > positions[leader]+2.0
				check(safe and blocked and escaped,"Contact blocks both roles, then releases the freely accelerating follower on every venue/dt")
	# A lap difference does not make an occupied wheel transparent.
	for follower in [0,1]:
		var positions: Array[float] = [346.0,100.0]
		var steps: Array[float] = [6.0,2.5]
		if follower == 1: positions.reverse();steps.reverse()
		var result := Motion.constrain_steps(positions,[1.18,1.18],[1.18,1.18],steps,[-1.0,-1.0],250.0)
		check(result[follower] < steps[follower],"Contact also protects a lapped rider's wheel")

func run() -> void:
	glances(); height_and_information(); longer_kick(); release_after_braking()
	print("SPRINT_REVISION checks=",checks," failures=",failures)
	quit(0 if failures == 0 else 1)
