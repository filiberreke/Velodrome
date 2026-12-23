extends "res://tests/test_sprint_simulations.gd"

func brain(profile: int, sample: int) -> SprintAI:
	var ai := SprintAI.new()
	ai.reset([0,profile],[1.0,1.0],[1.18,1.18])
	ai.rng.seed = sample; ai.prepare_tactics()
	ai.has_rolled = true; ai.opponent_visible = true; ai.player_acceleration = -0.5
	return ai

func selection() -> void:
	var accepted := 0
	for sample in range(1000):
		var ai := brain(2,sample)
		ai._consider_surplace(0.1,20.0,[97.0,100.0],[3.0,5.0],0.13,false)
		if ai.surplace_intent: accepted += 1
		for n in range(30): ai._consider_surplace(0.1,20.1+n*0.1,[97.0,100.0],[3.0,5.0],0.13,false)
		check(ai.surplace_choices == 1,"One20% draw per slowing episode, never per frame")
	# Matching the slowed rider, or losing sight between glances, is not a new offer.
	var declined: SprintAI
	for seed_value in range(100):
		var candidate := brain(2,seed_value)
		candidate._consider_surplace(0.1,20.0,[97.0,100.0],[3.0,5.0],0.13,false)
		if not candidate.surplace_intent:declined=candidate;break
	for n in range(50):
		declined.player_acceleration=0.0;declined.opponent_visible=n%2==0
		declined._consider_surplace(0.1,20.1+n*0.1,[97.0+n*0.3,100.0+n*0.3],[3.0,3.0],0.13,false)
	check(declined.surplace_choices==1 and declined.surplace_choice_made,"No reroll after merely matching speed or looking forwards")
	check(accepted >= 170 and accepted <= 230,"Approximately one in five sprinters accepts across1000 deterministic seeds")
	for profile in [1,3]:
		for sample in range(50):
			var ai := brain(profile,sample)
			ai._consider_surplace(0.1,20.0,[97.0,100.0],[0.2,5.0],0.13,false)
			check(ai.surplace_choices == 0,"Endurance physiology does not use the sprinter-only offer")
	for situation in ["following","fast","sprinting","hidden","late"]:
		var ai := brain(2,1)
		if situation == "hidden": ai.opponent_visible = false
		if situation == "sprinting": ai._start_sprint(19.0,600.0,50.0)
		ai._consider_surplace(0.1,20.0,[103.0 if situation == "following" else 97.0,100.0],[10.0 if situation == "fast" else 0.2,10.0 if situation == "fast" else 5.0],0.4 if situation == "late" else 0.13,false)
		check(ai.surplace_choices == 0,"Offer only in suitable tactical situations: "+situation)
	print("SURPLACE_SELECTION accepted=",accepted,"/1000")

func physical_stop(venue: String, sample: int):
	var game = fixture(venue,2,sample,80.0)
	game.distances.assign([97.3,100.0]);game.speeds.assign([0.2,4.0]);game.baseline_speed=0.2
	game.lane_offsets.fill(1.18);game.player_lane=0;game.x_ai.lane_targets.fill(1.18)
	game.clock=20.0;game.x_ai.has_rolled=true;game.x_ai.look_back_started_clock=19.5
	return game

func real_episodes() -> void:
	for venue in ["velodrome","gent","roubaix"]:
		var accepting := -1;var refusing := -1
		for sample in range(40):
			var g=physical_stop(venue,sample)
			g.watts=0.0;g.clock+=0.1;g._advance_race(0.1)
			if g.x_ai.surplace_intent: accepting=sample
			else: refusing=sample
			g.free()
			if accepting>=0 and refusing>=0:break
		check(accepting>=0 and refusing>=0,"Both tactical choices occur in real race fixtures")
		var game=physical_stop(venue,accepting)
		var min_speed:=4.0;var stopped_s:=0.0;var restarted:=false;var was_stopped:=false
		for n in range(180):
			game.watts=0.0;game.clock+=0.1;game._advance_race(0.1)
			min_speed=minf(min_speed,game.speeds[1])
			if game.x_ai.state=="SURPLACE" and game.speeds[1]<0.8334:stopped_s+=0.1;was_stopped=true
			if was_stopped and game.x_ai.surplace_exhausted and game.speeds[1]>1.0:restarted=true
		check(min_speed<0.2 and stopped_s>=5.0,"Surplace is reached from actual rolling physics: "+venue)
		check(restarted and game.x_ai.longest_surplace_seconds<=10.0,"Leaves after ten seconds without moving the stationary human: "+venue)
		check(game.speeds[0]==0.0 and game.x_ai.surplace_choices==1,"No artificial player movement and no offer rerolls")
		game.free()
		game=physical_stop(venue,refusing)
		for n in range(80):game.watts=0.0;game.clock+=0.1;game._advance_race(0.1)
		check(not game.x_ai.surplace_intent and game.speeds[1]>1.0,"Refusing rider remains free to ride on: "+venue)
		game.free()
		game=physical_stop(venue,accepting)
		for n in range(25):
			game.watts=0.0 if n<5 else 1200.0
			game.player_lane=2;game.clock+=0.1;game._advance_race(0.1)
		check(not game.x_ai.surplace_intent and game.x_ai.braking_accel==0.0,"A visible attack or taking the lead cancels the invitation")
		game.free()

func run() -> void:
	selection();real_episodes()
	print("SURPLACE_CHOICE checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
