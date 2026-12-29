extends "res://tests/test_sprint_simulations.gd"
## Acceptance baseline, not a second AI. Expected failures deliberately exit 1.
## Decision probes hold the observed scene fixed; race probes call _advance_race.
## See docs/sprint-scenario-baseline.md for criteria and scope.
const TITLES := {
	"1.1":"Start en tactische overgang", "1.2":"Tweede positie en hoogte zoeken",
	"1.3":"Surplace maximaal tien seconden", "1.4":"Verrassingsaanval volgens fysiologie",
	"1.5":"Aanval vanuit wiel of met meer dan acht meter voorsprong",
	"1.6":"Aanval met banking, punch en doorzetten", "1.7":"Regelmatig zichtbaar achterom kijken",
	"1.8":"Explosieve eerste reactie, daarna herevalueren",
	"2.1":"Aanvalskans stijgt richting finish", "2.2":"Oplopend en profielafhankelijk basistempo",
	"2.3":"Tijdrijder en aanvaller kiezen tijdig lange inspanning",
	"2.4":"Iedereen aangezet voor einde tweede ronde", "2.5":"Achtervolging zonder reserve voor verloren sprint",
	"2.6":"Tegenaanval met snelheid en energie in tweede ronde", "2.7":"Geen onhoudbare tegenaanval",
	"2.8":"Laatste ronde van leider bepaalt wedstrijdfase",
	"3.1":"Iedereen rijdt finale inspanning", "3.2":"Wiel houden zonder bruikbaar snelheidsoverschot",
	"3.3":"Snelheid van terugkomen omzetten in inhalen", "3.4":"Vrijgemaakte lijn op honderd meter benutten",
	"3.5":"Koprijder doseert en past aan", "3.6":"Versnellen bij tegenstander ernaast",
	"3.7":"Onderste banen en wiel voor haalbare passage", "3.8":"Eerst vrij rijden dan insturen",
	"A1":"Directe reactie vanuit het wiel", "A2":"Directe reactie tijdens achterom kijken",
	"A3":"Geen verborgen reactie, wel zicht naast zich", "A4":"Waarneming onthouden zonder verborgen informatie",
	"A5":"Achtervolgen bij gaten van acht tot vijftig meter", "A6":"Wiel duurzaam houden na vangst",
	"A7":"Echte grenzen van CP en W-prime", "A8":"Eigen aanval gecounterd blijft koersinspanning",
	"A9":"Fysieke finish en interpolatie voor beide renners",
	"B1":"Niet door bezet wiel rijden", "B2":"Niet in bezette baan sturen",
	"B3":"Hele oversteekroute moet vrij zijn", "B4":"Gelijktijdige baanwissel zonder overlap of voorkeur",
	"B5":"Geblokkeerd blijven, uitweg benutten zodra vrij", "B6":"Geen tunnelling bij grote tijdstap"}
var catalogue: Dictionary = {}
var race_rows: Array[Dictionary] = []

class Cue extends Node:
	var weight := 0.0
	var side := 0.0
	func set_look_back(amount: float, direction: float) -> void:
		weight = amount; side = direction

func record(id: String, profile: int, variant: String, ok: bool, metrics: Dictionary) -> void:
	assert(TITLES.has(id))
	if not catalogue.has(id): catalogue[id] = {"id":id,"title":TITLES[id],"variants":[]}
	catalogue[id].variants.append({"profile":profile,"variant":variant,"passed":ok,"metrics":metrics})

func brain(profile: int, seed_value: int = 1) -> SprintAI:
	var ai := SprintAI.new()
	ai.reset([0, profile], [1.0, 1.0], [1.18, 1.18])
	ai.rng.seed = seed_value; ai.prepare_tactics()
	return ai

func decision(ai: SprintAI, positions: Array[float], velocities: Array[float], lanes: Array[float], clock: float = 20.0, dt: float = 0.1, draft: float = 0.0) -> float:
	return ai.step(dt, clock, positions, velocities, lanes, [0.0, draft], [-1.0, -1.0], [0, 0], 3, 100.0, [0, 0])[1]

func roll(profile: int, remaining: float, gap: float, v0: float, v1: float, lane0: float = 1.18, lane1: float = 1.18, venue: String = "velodrome", strength: float = 80.0):
	var game = fixture(venue, profile, 1, strength)
	var position: float = game._race_length() - remaining
	game.distances.assign([position + gap, position]); game.speeds.assign([v0, v1]); game.baseline_speed = v0
	game.lane_offsets.assign([lane0, lane1]); game.player_lane = roundi((lane0 - game.LANES[0]) / game.EliminationMotion.LANE_SPACING)
	game.x_ai.lane_targets.assign([lane0, lane1]); game.clock = 20.0
	return game

func tick(game, dt: float = 0.1, watts_value: float = 350.0) -> void:
	game.watts = watts_value; game.clock += dt; game._advance_race(dt)

func phase_and_planning() -> void:
	for profile in [1, 2, 3]:
		var counts := [0, 0, 0]
		var early := 0
		for sample in range(64):
			for phase in range(3):
				var ai := brain(profile, sample)
				var distance: float = [0.18, 0.50, 0.65][phase] * 750.0
				decision(ai, [distance + 2.7, distance], [10.0, 10.0], [1.18, 1.18], 20.0, 0.1, 0.5)
				if ai.sprint_started[1]: counts[phase] += 1
			var early_ai := brain(profile, sample)
			decision(early_ai, [237.7, 235.0], [10.0, 10.0], [1.18, 1.18], 20.0, 0.1, 0.5)
			if early_ai.sprint_started[1]: early += 1
		record("2.1", profile, "64 matched seeds; 18/50/65 percent progress", counts[2] > counts[0] and counts[2] >= counts[1], {"launch_counts":counts,"seeds":64})
		# Surprise attacks are occasional across seeds; no forced random branch.
		record("1.4", profile, "64 seeds before first lap ends", early > 0 if profile != 2 else early < 32, {"early_launches":early,"seeds":64})
		if profile != 2: record("2.3", profile, "launch by middle of lap two", counts[1] >= 58, {"launched":counts[1],"seeds":64,"required":58})
		for sample in range(3):
			for leader_gap in [2.7, -9.0, -11.0]:
				var ai := brain(profile, sample)
				var output := 0.0
				var distance := 650.0 if leader_gap > 0.0 else 230.0
				for n in range(35): output = decision(ai, [distance + leader_gap, distance], [10.0, 10.0], [1.18, 2.38], 20.0 + n * 0.1, 0.1, 0.4 if leader_gap > 0.0 else 0.0)
				# Leading with >8m should be an available launch opportunity for every type.
				# Also exercise a planned final launch from second position.
				var expected := ai.sprint_started[1]
				record("1.5", profile, "seed%d gap%.1f" % [sample,leader_gap], expected, {"launched":ai.sprint_started[1],"state":ai.state,"power_w":output})
		for phase in [0.45, 0.60]:
			var ai := brain(profile)
			var distance: float = phase * 750.0
			var output := decision(ai, [distance - 6.0, distance], [10.0, 10.0], [2.38, 1.18])
			var earlier := brain(profile)
			var prior := decision(earlier, [279.0,285.0], [10.0,10.0], [2.38,1.18])
			record("2.2", profile, "progress%.2f" % phase, output > prior + 0.1, {"power_w":output,"earlier_w":prior,"cp_w":ai.cp[1],"state":ai.state})
		for remaining in [249.0, 180.0]:
			var ai := brain(profile)
			var position: float = 750.0 - remaining
			var output := decision(ai, [position - 8.0,position], [12.0,12.0], [2.38,1.18])
			record("3.1", profile, "remaining%.0f" % remaining, ai.sprint_started[1] and ai.state not in ["WAIT","SURPLACE"] and output > ai.cp[1], {"state":ai.state,"launched":ai.sprint_started[1],"power_w":output})
		var lagging := brain(profile)
		decision(lagging, [501.0,460.0], [12.0,12.0], [1.18,1.18])
		record("2.8", profile, "leader at501m AI460m", lagging.sprint_started[1], {"launched":lagging.sprint_started[1],"state":lagging.state})
	# Swapping only the type label must not override custom capacities.
	for label in [1,2,3]:
		var diesel_early := 0; var explosive_early := 0
		for seed_value in range(64):
			for diesel in [true,false]:
				var ai := brain(label, seed_value)
				ai.cp[1] = 300.0 if diesel else 240.0
				ai.pmax[1] = 750.0 if diesel else 1700.0
				ai.wmax[1] = 30000.0; ai.wprime[1] = 30000.0
				ai.rng.seed = seed_value; ai.prepare_tactics()
				decision(ai, [237.7,235.0], [10.0,10.0], [1.18,1.18],20.0,0.1,0.4)
				if ai.sprint_started[1]:
					if diesel: diesel_early += 1
					else: explosive_early += 1
		record("1.4",label,"custom physiological capacities, same label",diesel_early > explosive_early,{"diesel_early":diesel_early,"explosive_early":explosive_early})

func first_lap() -> void:
	for profile in [1,2,3]:
		var game = fixture("velodrome",profile,1,80.0)
		var speed4 := 0.0; var tactical := false
		for n in range(120):
			tick(game,0.1,200.0)
			if n == 39: speed4 = game.speeds[1]
			if n > 39 and game.x_ai.state in ["WAIT","FOLLOW","LEAD","SETUP"]: tactical = true
		record("1.1",profile,"standing start, first12s",speed4 > 2.0 and tactical,{"speed4_mps":speed4,"tactical_transition":tactical})
		game.free()
		game = roll(profile,725.0,-2.0,7.0,7.0)
		var banked_distance := 0.0
		while banked_distance < game.LAP and game.x_ai._banking_grade(banked_distance) < 0.34: banked_distance += 1.0
		game.distances.assign([banked_distance-2.0,banked_distance])
		var start_lane: float = game.lane_offsets[1]
		var coast := false
		for n in range(30):
			tick(game,0.1,150.0)
			coast = coast or game.ai_power_w[1] < game.x_ai.cp[1] * 0.7
		record("1.2",profile,"AI leads2m, no attack, first lap",coast and game.lane_offsets[1] >= start_lane + 0.6,{"eased":coast,"lane_gain_m":game.lane_offsets[1]-start_lane,"gap_m":game.distances[0]-game.distances[1]})
		game.free()
		for dt in [0.025,0.1,0.25]:
			var ai := brain(profile); ai.has_rolled = true
			var still_waiting := false
			for n in range(ceili(11.0/dt)):
				var speed := 2.1 if n == ceili(5.0/dt) else 0.2
				still_waiting = ai._surplace(dt,[100.0,102.7],[speed,speed],true)
			record("1.3",profile,"surplace with one pedal tap dt%.3f" % dt,not still_waiting and ai.surplace_exhausted and ai.longest_surplace_seconds <= 10.0,{"max_surplace_s":ai.longest_surplace_seconds,"exhausted":ai.surplace_exhausted})
		game = roll(profile,650.0,2.7,0.2,0.2)
		game.x_ai.has_rolled = true; game.x_ai.prefers_lead = false
		for n in range(130): tick(game,0.1,0.0)
		record("1.3",profile,"physical restart after surplace",game.x_ai.surplace_exhausted and game.speeds[1] > 1.0 and game.distances[1] > 102.7,{"exhausted":game.x_ai.surplace_exhausted,"speed_mps":game.speeds[1],"distance_m":game.distances[1]})
		game.free()
		var ai := brain(profile)
		var starts: Array[float] = []; var was_looking := false; var blended := false
		for n in range(600):
			ai._update_look_back(0.1,4.0+n*0.1,[90.0,100.0],[10.0,10.0],[1.18,2.38],false)
			var looking := ai.look_back_weight >= 0.6
			if looking and not was_looking: starts.append(4.0+n*0.1)
			blended = blended or (ai.look_back_weight > 0.0 and ai.look_back_weight < 1.0)
			was_looking = looking
		var intervals: Array[float] = []
		for n in range(1,starts.size()): intervals.append(snappedf(starts[n]-starts[n-1],0.01))
		game = fixture("velodrome",profile,1)
		var cue := Cue.new(); game.x_ai.look_back_weight = 0.8; game.x_ai.look_back_side = -1.0
		game._present_rider_look_back(cue,1)
		record("1.7",profile,"60s leader, presentation cue",starts.size() >= 6 and intervals.min() < intervals.max() and blended and cue.weight == 0.8,{"glances":starts.size(),"intervals_s":intervals,"presented_weight":cue.weight})
		cue.free(); game.free()

func reaction_delay(ai: SprintAI, dt: float, gap: float, watching: bool) -> float:
	ai.look_back_weight = 1.0 if watching else 0.0
	for n in range(ceili(0.5/dt)+1):
		if ai._observe_attack(dt,20.0+n*dt,[100.0+gap,100.0],[14.0,10.0],false): return n*dt
	return -1.0

func perception_and_power() -> void:
	for profile in [1,2,3]:
		for dt in [0.025,0.05,0.1,0.25]:
			for seed_value in range(8):
				var follower := brain(profile,seed_value)
				var delay := reaction_delay(follower,dt,2.7,false)
				var watcher := brain(profile,seed_value)
				var watching_delay := reaction_delay(watcher,dt,-2.7,true)
				record("A1",profile,"seed%d dt%.3f" %[seed_value,dt],delay >= 0.0 and delay <= 0.12+dt,{"reaction_s":delay})
				record("A2",profile,"seed%d dt%.3f" %[seed_value,dt],watching_delay >= 0.0 and watching_delay == delay,{"reaction_s":watching_delay,"following_s":delay})
			var blind := brain(profile)
			var hidden := reaction_delay(blind,dt,-3.0,false)
			# Front wheels 0.8m apart: bicycle bodies overlap longitudinally, side by side is visible.
			var alongside := reaction_delay(blind,dt,-0.8,false)
			var passed := reaction_delay(blind,dt,0.1,false)
			record("A3",profile,"hidden then alongside dt%.3f" %dt,hidden < 0.0 and alongside >= 0.0 and alongside <= 0.12+dt and passed >= 0.0,{"hidden_delay_s":hidden,"alongside_delay_s":alongside,"passed_delay_s":passed})
			var remembering := brain(profile)
			reaction_delay(remembering,dt,-2.7,true)
			remembering.look_back_weight = 0.0
			var remembered_speed := remembering.last_seen_player_speed
			var continued := remembering._observe_attack(dt,20.6,[97.3,100.0],[25.0,10.0],false)
			record("A4",profile,"seen attack then hidden acceleration dt%.3f" %dt,continued and remembering.last_seen_player_speed == remembered_speed and remembering.player_acceleration == 0.0,{"continues":continued,"remembered_mps":remembered_speed,"new_seen_mps":remembering.last_seen_player_speed,"feedforward_mps2":remembering.player_acceleration})
		for gap in [8.0,15.0,30.0,50.0]:
			var ai := brain(profile)
			var minimum_ratio := 1.0; var defended := true
			for n in range(120):
				var ceiling := ai.power_limit(1,0.1)
				var power := decision(ai,[100.0+gap,100.0],[14.0,10.0],[1.18,1.18],20.0+n*0.1)
				if n >= 3:
					minimum_ratio = minf(minimum_ratio,power/ceiling)
					defended = defended and ai.wheel_chase_active
			record("A5",profile,"12s opening gap%.0fm"%gap,defended and minimum_ratio >= 0.95,{"min_available_power_ratio":minimum_ratio,"reserve_fraction":ai.wprime[1]/ai.wmax[1]})
		for reserve in [0.0,0.5,1.0]:
			var ai := brain(profile); ai.wprime[1] = ai.wmax[1]*reserve
			var energy := ai.wprime[1]; var used := 0.0; var healthy := true
			for n in range(300):
				var adjusted_cp: float = ai.cp[1]*(1.0-0.10*ai.fatigue[1])
				var ceiling := ai.power_limit(1,0.1)
				var power := decision(ai,[150.0,100.0],[25.0,10.0],[1.18,1.18],20.0+n*0.1)
				used += maxf(0.0,power-adjusted_cp)*0.1
				healthy = healthy and power <= ceiling+0.001 and ai.wprime[1] >= 0.0 and ai.wprime[1] <= ai.wmax[1]
			record("A7",profile,"reserve%.1f impossible25mps chase"%reserve,healthy and used <= energy+0.01,{"initial_reserve_j":energy,"used_above_adjusted_cp_j":used,"remaining_j":ai.wprime[1]})
		var response := brain(profile); var minimum := 1.0
		for n in range(50):
			var ceiling := response.power_limit(1,0.1)
			var power := decision(response,[110.0,100.0],[14.0,10.0],[1.18,1.18],20.0+n*0.1)
			if n >= 3: minimum = minf(minimum,power/ceiling)
		record("1.8",profile,"first5s still opening, no forced cut-off",minimum >= 0.95 and response.wheel_chase_active,{"min_power_ratio":minimum,"state":response.state})
		var settled_power := 0.0
		for n in range(10): settled_power = decision(response,[102.7,100.0],[10.0,10.0],[1.18,1.18],25.0+n*0.1,0.1,0.7)
		record("1.8",profile,"ease once securely back on wheel",settled_power < response.cp[1],{"sheltered_w":settled_power,"cp_w":response.cp[1]})
		var countered := brain(profile)
		countered._start_sprint(19.0,650.0,50.0)
		var counter_power := 0.0
		for n in range(4): counter_power = decision(countered,[125.0,100.0],[14.0,10.0],[1.18,1.18],20.0+n*0.1)
		record("A8",profile,"own attack then passed by counter",countered.state in ["CHASE","SPRINT","FOLLOW"] and counter_power >= 0.95*countered.power_limit(1,0.1),{"state":countered.state,"power_w":counter_power})

func momentum_and_finale() -> void:
	for profile in [1,2,3]:
		for remaining in [350.0,100.0]:
			var game = roll(profile,remaining,10.0,11.0,13.8,2.38,1.18)
			game.x_ai.wheel_chase_active = true
			var launched := -1.0; var passed := -1.0; var coast := 0.0
			var start: float = game.clock
			while game.clock < start+6.0 and game.finish_times[1] < 0.0:
				var hold: float = SprintAI.road_power(game.speeds[1],1.0)/0.975
				var ceiling: float = game.x_ai.power_limit(1,0.1)
				tick(game)
				if game.x_ai.momentum_finish_active and launched < 0.0: launched = game.clock-start
				if game.distances[1] > game.distances[0] and passed < 0.0: passed = game.clock-start
				if passed < 0.0 and game.ai_power_w[1] < 0.95*minf(hold,ceiling): coast += 0.1
			var metrics := {"committed_s":launched,"passed_s":passed,"intentional_coast_s":coast,"remaining_m":remaining}
			var ok := launched >= 0.0 and launched <= 0.2+0.001 and passed >= 0.0 and coast <= 0.1+0.001
			record("2.6" if remaining > 250.0 else "3.3",profile,"closing2.8mps, free inside",ok,metrics)
			game.free()
		var exhausted := brain(profile); exhausted.wprime[1] = 0.0; exhausted.wheel_chase_active = true
		var power := decision(exhausted,[410.0,400.0],[11.0,13.8],[2.38,1.18])
		record("2.7",profile,"closing fast, empty reserve",not exhausted.momentum_finish_active and exhausted.state in ["CHASE","FOLLOW"] and power <= exhausted.cp[1] + 0.001,{"state":exhausted.state,"power_w":power,"momentum":exhausted.momentum_finish_active})
		for remaining in [240.0,100.0]:
			var ai := brain(profile)
			ai.wprime[1] = 1500.0 # Can shelter; cannot sustain an unsheltered pass at13m/s.
			var position: float = 750.0-remaining
			decision(ai,[position+2.7,position],[13.0,13.0],[1.18,1.18],40.0,0.1,0.6)
			var holds := absf(ai.lane_targets[1]-1.18) < 0.1
			record("3.2",profile,"equal speed remaining%.0fm"%remaining,holds,{"target_lane_m":ai.lane_targets[1],"state":ai.state})
			var lead := brain(profile)
			decision(lead,[position-6.0,position],[13.0,13.0],[2.38,1.18],40.0)
			record("3.7",profile,"lower leader and sheltered follower remaining%.0fm"%remaining,holds and lead.lane_targets[1] <= 1.3,{"follower_target_m":ai.lane_targets[1],"leader_target_m":lead.lane_targets[1]})
		for lateral in [1.2,-1.2]:
			var ai := brain(profile)
			ai._start_sprint(40.0,150.0,10.0)
			var full_power_at := -1.0; var power_value := 0.0; var ceiling := 0.0
			for n in range(4):
				ceiling = ai.power_limit(1,0.1)
				power_value = decision(ai,[600.0,600.0],[16.0,13.0],[2.38+lateral,2.38],42.0+n*0.1)
				if full_power_at < 0.0 and power_value >= ceiling*0.95: full_power_at = n*0.1
			record("3.6",profile,"rival alongside lateral%.1f"%lateral,full_power_at >= 0.0 and full_power_at <= 0.12+0.1 and absf(ai.lane_targets[1]-(2.38+lateral)) >= 0.85,{"full_power_at_s":full_power_at,"available_w":ceiling,"actual_w":power_value,"target_lane_m":ai.lane_targets[1]})
		# A rival at front-wheel level is visible during the sprint. Compare equal budgets.
		var pressured := brain(profile); var safe := brain(profile)
		for ai in [pressured,safe]:
			ai._start_sprint(38.0,160.0,12.0)
			for n in range(40): decision(ai,[570.0,600.0],[10.0,13.0],[2.38,1.18],38.0+n*0.1)
		decision(pressured,[600.0,600.0],[16.0,13.0],[2.38,1.18],42.0)
		decision(safe,[570.0,600.0],[10.0,13.0],[2.38,1.18],42.0)
		var press_power := decision(pressured,[600.0,600.0],[16.0,13.0],[2.38,1.18],42.2)
		var safe_power := decision(safe,[570.0,600.0],[10.0,13.0],[2.38,1.18],42.0)
		record("3.5",profile,"visible alongside rival versus distant slower rival",press_power > safe_power+1.0,{"pressured_w":press_power,"safe_w":safe_power})
		for lead_gap in [0.8,4.0]:
			var ai := brain(profile); ai.state = "SPRINT"
			ai._choose_line([600.0-lead_gap,600.0],[13.0,14.0],[1.18,2.38],[-1.0,-1.0])
			var target: float = ai.lane_targets[1]
			record("3.8",profile,"ahead%.1fm"%lead_gap,target >= 2.03 if lead_gap < 2.5 else target <= 1.3,{"target_lane_m":target})

func race_probe(venue: String, profile: int, seed_value: int, strength: float, strategy: String) -> void:
	var game = fixture(venue,profile,seed_value,strength,4)
	var attack := -1.0; var caught := -1.0; var stable := 0.0; var longest_hold := 0.0
	var after_capture := 0.0; var held_after_capture := 0.0
	var waste := 0.0; var longest_waste := 0.0; var first_ratio := 1.0; var first_samples := 0
	var launch_leader_laps := -1.0; var last_lap_min_ratio := 1.0
	var descent := 0.0; var setup := 0.0; var peak_launch := 0.0; var launch_above_cp := 0.0
	var unhealthy := false; var trace: Array[Dictionary] = []
	while not game._all_riders_finished() and game.clock < 350.0:
		if strategy == "early750" and attack < 0.0 and game.distances[0] >= game.LAP*0.5: attack = game.clock
		if strategy == "long350" and attack < 0.0 and game.distances[0] >= game.LAP: attack = game.clock
		var elapsed: float = game.clock-attack if attack >= 0.0 else -1.0
		var watts_value := 200.0
		if strategy == "steady": watts_value = 300.0
		elif strategy == "early750" and elapsed >= 0.0: watts_value = 750.0 if elapsed < 5.0 else 500.0
		elif strategy == "long350" and elapsed >= 0.0: watts_value = 350.0
		if strategy == "long350" and game.distances[0] >= game._race_length()-100.0: game.player_lane = 2
		var ceiling: float = game.x_ai.power_limit(1,0.1)
		var previous_lane: float = game.lane_offsets[1]; var position: float = game.distances[1]
		var was_started: bool = game.x_ai.sprint_started[1]
		tick(game,0.1,watts_value)
		var gap: float = game.distances[0]-game.distances[1]
		if game.x_ai.state == "SETUP": setup += 0.1
		if game.x_ai.sprint_started[1]:
			if not was_started: launch_leader_laps = maxf(game.distances[0],game.distances[1])/game.LAP
			descent += maxf(0.0,game._at(position,previous_lane).y-game._at(position,game.lane_offsets[1]).y)
			if game.clock-game.x_ai.sprint_start_clock < 1.5:
				peak_launch = maxf(peak_launch,game.ai_power_w[1]); launch_above_cp = maxf(launch_above_cp,game.ai_power_w[1]-game.x_ai.cp[1])
		if game.finish_times[1] < 0.0:
			unhealthy = unhealthy or game.ai_power_w[1] > ceiling+0.001 or game.x_ai.wprime[1] < 0.0 or not is_finite(game.speeds[1])
			if attack >= 0.0:
				var shelter: bool = gap >= 1.2 and gap <= 4.0 and game._draft_drag_reduction(1) >= 0.30 and absf(game.speeds[0]-game.speeds[1]) <= 0.35
				stable = stable+0.1 if shelter else 0.0; longest_hold = maxf(longest_hold,stable)
				if caught < 0.0 and stable >= 1.0: caught = game.clock-attack-stable
				if caught >= 0.0 and game.finish_times[0] < 0.0 and gap >= 0.0:
					after_capture += 0.1
					if shelter: held_after_capture += 0.1
				var urgent: bool = gap > 9.0 and game.speeds[0] >= game.speeds[1]-0.2 and game.x_ai.wprime[1] > 0.1*game.x_ai.wmax[1] and game.x_ai.opponent_visible
				waste = waste+0.1 if urgent and game.ai_power_w[1] < 0.80*ceiling else 0.0
				longest_waste = maxf(longest_waste,waste)
				if elapsed > 0.3 and elapsed < 3.0 and gap > 4.0 and game.speeds[0] > game.speeds[1] and game.x_ai.opponent_visible:
					first_samples += 1; first_ratio = minf(first_ratio,game.ai_power_w[1]/ceiling)
				if roundi(game.clock*10.0)%10 == 0: trace.append({"clock_s":game.clock,"gap_m":gap,"power_w":game.ai_power_w[1],"reserve_j":game.x_ai.wprime[1],"draft_reduction":game._draft_drag_reduction(1),"state":game.x_ai.state})
			if game.x_ai.sprint_started[1] and maxf(game.distances[0],game.distances[1]) >= 2.0*game.LAP:
				last_lap_min_ratio = minf(last_lap_min_ratio,game.ai_power_w[1]/maxf(1.0,game.x_ai.cp[1]))
	var label := "%s seed%d %.0f%% %s"%[venue,seed_value,strength,strategy]
	var completed: bool = game._all_riders_finished() and not unhealthy
	var metrics := {"venue":venue,"seed":seed_value,"difficulty":strength,"strategy":strategy,"completed":completed,"launch_leader_laps":launch_leader_laps,"caught_after_s":caught,"longest_hold_s":longest_hold,"post_capture_s":after_capture,"post_capture_shelter_fraction":held_after_capture/maxf(0.1,after_capture),"longest_wasted_chase_s":longest_waste,"first_min_power_ratio":first_ratio,"first_samples":first_samples,"setup_s":setup,"descent_m":descent,"peak_launch_w":peak_launch,"min_lastlap_cp_ratio":last_lap_min_ratio,"player_laps":game.lap_times[0],"ai_laps":game.lap_times[1]}
	if strategy == "steady":
		record("2.4",profile,label,completed and launch_leader_laps >= 0.0 and launch_leader_laps <= 2.0+0.01,metrics)
	else:
		record("2.5",profile,label,completed and longest_waste <= 0.3+0.001,metrics)
	race_rows.append({"profile":profile,"variant":label,"metrics":metrics,"trace":trace})
	game.free()

func banking_and_hold() -> void:
	for venue in ["velodrome","gent","roubaix"]:
		for profile in [1,2,3]:
			var game = fixture(venue,profile,1,100.0)
			var distance := 0.0
			while distance < game.LAP and game.x_ai._banking_grade(distance) < 0.34: distance += 1.0
			game.distances.assign([distance-20.0,distance]); game.speeds.fill(10.0); game.baseline_speed = 10.0
			game.lane_offsets.fill(1.18); game.player_lane = 0; game.x_ai.lane_targets.fill(1.18)
			game.clock = 20.0
			# Arrange a launch opportunity six seconds ahead at a real banked bend.
			# This fixes the plan, not the line choice, power output or movement.
			game.x_ai.long_attack_progress = (distance+60.0)/game._race_length()
			game.x_ai.launch_seconds = 1.0
			var setup := 0.0; var descent := 0.0; var punch := 0.0; var committed := true
			while game.finish_times[1] < 0.0 and game.clock < 350.0:
				var prior_lane: float = game.lane_offsets[1]; var prior_distance: float = game.distances[1]
				tick(game,0.1,100.0)
				if game.x_ai.state == "SETUP": setup += 0.1
				if game.x_ai.sprint_started[1]:
					descent += maxf(0.0,game._at(prior_distance,prior_lane).y-game._at(prior_distance,game.lane_offsets[1]).y)
					committed = committed and game.x_ai.state not in ["WAIT","SURPLACE","SETUP"]
					if game.clock-game.x_ai.sprint_start_clock < 1.5: punch = maxf(punch,game.ai_power_w[1]-game.x_ai.cp[1])
			record("1.6",profile,venue+" banked launch, clear corridor",game.finish_times[1] >= 0.0 and setup > 0.0 and descent > 0.05 and punch > 10.0 and committed,{"setup_s":setup,"descent_m":descent,"punch_above_cp_w":punch,"committed_to_finish":committed})
			game.free()
			for strength in [80.0,100.0]:
				game = roll(profile,game_lap(venue),-20.0,12.5,12.5,2.38,1.18,venue,strength)
				game.x_ai._start_sprint(game.clock,game.LAP,game.LAP/12.5)
				var depleted_remaining := -1.0; var idle_s := 0.0; var healthy := true
				while game.finish_times[1] < 0.0 and game.clock < 350.0:
					var remaining: float = game._race_length()-game.distances[1]
					var ceiling: float = game.x_ai.power_limit(1,0.1)
					tick(game)
					healthy = healthy and game.ai_power_w[1] <= ceiling+0.001 and game.x_ai.wprime[1] >= 0.0
					if game.x_ai.wprime[1] < 0.01 and depleted_remaining < 0.0: depleted_remaining = remaining
					if game.distances[1] > game.distances[0]+3.0 and game.ai_power_w[1] < 0.85*game.x_ai.cp[1]: idle_s += 0.1
				record("3.5",profile,"%s %.0f%% lead and pace final lap"%[venue,strength],healthy and game.finish_times[1] >= 0.0 and depleted_remaining <= 10.0 and idle_s <= 0.2,{"depleted_with_remaining_m":depleted_remaining,"idle_while_leading_s":idle_s,"finish_s":game.finish_times[1],"reserve_at_finish_j":game.x_ai.wprime[1]})
				game.free()
			for strength in [80.0,100.0]:
				game = roll(profile,2.5*game_lap(venue),8.0,12.0,12.0,1.18,1.18,venue,strength)
				var start: float = game.clock
				var caught := -1.0; var stable := 0.0; var longest_hold := 0.0
				var post_capture := 0.0; var protected_time := 0.0; var lost := 0.0; var max_lost := 0.0
				var phase_end := false; var maximum_gap := 8.0; var collision_free := true
				while not phase_end and game.clock < start+200.0 and game.finish_times[1] < 0.0:
					var before := Vector2(game.distances[0]-game.distances[1],game.lane_offsets[0]-game.lane_offsets[1])
					tick(game,0.1,450.0)
					collision_free = collision_free and not overlap_segment(before,Vector2(game.distances[0]-game.distances[1],game.lane_offsets[0]-game.lane_offsets[1]))
					var gap: float = game.distances[0]-game.distances[1]
					var shelter: bool = gap >= 1.2 and gap <= 4.0 and game._draft_drag_reduction(1) >= 0.30 and absf(game.speeds[0]-game.speeds[1]) <= 0.35
					stable = stable+0.1 if shelter else 0.0; longest_hold = maxf(longest_hold,stable)
					if caught < 0.0 and stable >= 1.0: caught = game.clock-start-stable
					if caught >= 0.0:
						post_capture += 0.1
						if shelter: protected_time += 0.1
						lost = lost+0.1 if gap > 9.0 else 0.0; max_lost = maxf(max_lost,lost)
					maximum_gap = maxf(maximum_gap,gap)
					# A safe pass or the final passing zone legitimately ends wheel holding.
					phase_end = gap < -2.5 or game._race_length()-game.distances[1] <= maxf(35.0,game.speeds[1]*4.0)
				record("A6",profile,"%s %.0f%% rolling450W attack2.5laps out"%[venue,strength],phase_end and collision_free and caught >= 0.0 and longest_hold >= 5.0 and max_lost <= 0.5,{"caught_after_s":caught,"longest_hold_s":longest_hold,"post_capture_s":post_capture,"sheltered_s":protected_time,"longest_lost_wheel_s":max_lost,"maximum_gap_m":maximum_gap,"reached_final_or_safe_pass":phase_end,"collision_free":collision_free})
				game.free()

			for strength in [80.0,100.0]:
				game = roll(profile,100.0,10.0,11.0,13.8,1.18,1.18,venue,strength)
				game.x_ai.wheel_chase_active = true; game.player_lane = 2
				var start: float = game.clock; var free_at := -1.0; var passed_at := -1.0; var coast := 0.0; var overlap := false
				while game.clock < start+6.0 and game.finish_times[1] < 0.0:
					var before := Vector2(game.distances[0]-game.distances[1],game.lane_offsets[0]-game.lane_offsets[1])
					var hold: float = SprintAI.road_power(game.speeds[1],1.0)/0.975
					var ceiling: float = game.x_ai.power_limit(1,0.1)
					tick(game)
					var after := Vector2(game.distances[0]-game.distances[1],game.lane_offsets[0]-game.lane_offsets[1])
					overlap = overlap or overlap_segment(before,after)
					if free_at < 0.0 and absf(after.y) >= 0.88: free_at = game.clock-start
					if passed_at < 0.0 and after.x < 0.0: passed_at = game.clock-start
					if free_at >= 0.0 and passed_at < 0.0 and game.ai_power_w[1] < 0.95*minf(hold,ceiling): coast += 0.1
				record("3.4",profile,"%s %.0f%% actual steering at100m"%[venue,strength],free_at >= 0.0 and passed_at >= free_at and passed_at <= 6.0 and coast <= 0.1+0.001 and not overlap,{"corridor_free_s":free_at,"passed_s":passed_at,"coast_after_free_s":coast,"overlap":overlap})
				game.free()

func game_lap(venue: String) -> float:
	var game = fixture(venue,1,1)
	var length: float = game.LAP
	game.free()
	return length

func overlap_segment(before: Vector2, after: Vector2) -> bool:
	# Swept rectangular body envelope, front-wheel longitudinal references.
	# 1.8m bicycle length, 0.75m lateral clearance. Relative linear segment.
	var enter := 0.0; var leave := 1.0
	for axis in range(2):
		var extent: float = [1.8,0.75][axis]
		var velocity: float = after[axis]-before[axis]
		if absf(velocity) < 0.000001:
			if absf(before[axis]) >= extent: return false
		else:
			var a: float = (-extent-before[axis])/velocity
			var b: float = (extent-before[axis])/velocity
			enter = maxf(enter,minf(a,b)); leave = minf(leave,maxf(a,b))
	return enter < leave and leave > 0.0 and enter < 1.0

func collision_probe(profile: int, id: String, human_moves: bool, dt: float) -> void:
	var game = roll(profile,450.0,0.0,10.0,10.0)
	var actor := 0 if human_moves else 1
	var other := 1-actor
	var duration := 2.0; var opening_at := -1.0
	if id in ["B1","B6","B5"]:
		game.distances[actor] -= 4.0
		game.speeds[actor] = 24.0 if id == "B6" else 16.0
		game.baseline_speed = game.speeds[0]
		if id == "B5": duration = 6.0; opening_at = 2.0
	elif id == "B2":
		game.lane_offsets.assign([1.18,2.38] if human_moves else [2.38,1.18])
		game.player_lane = 2
		game.x_ai.lane_targets.assign([1.18,2.38])
	elif id == "B3":
		game.lane_offsets.assign([3.58,2.38] if human_moves else [2.38,3.58])
		game.player_lane = 0 if human_moves else 2
		game.x_ai.lane_targets.assign([2.38,1.18])
	elif id == "B4":
		game.lane_offsets.assign([1.18,2.38] if human_moves else [2.38,1.18])
		game.player_lane = 2 if human_moves else 0
		game.x_ai.lane_targets.assign([game.lane_offsets[1],game.lane_offsets[0]])
	var overlap := false; var before_open_overlap := false; var escaped := false
	var min_distance := 1000.0
	var free_acceleration := false; var free_acceleration_at := -1.0
	for n in range(ceili(duration/dt)):
		var elapsed := n*dt
		# B2/B3 are steering requests delivered before the normal race step.
		# Human uses controls; AI uses the real line planner, not forced physics.
		if id in ["B2","B3"] and not human_moves:
			game.x_ai.state = "SPRINT"
			game.x_ai._choose_line(game.distances,game.speeds,game.lane_offsets,game.finish_times)
		if id == "B5" and elapsed >= opening_at:
			# The leading rider clears the shared line through ordinary steering.
			if other == 0: game.player_lane = 4
			else: game.x_ai.lane_targets[other] = 3.58
		var before := Vector2(game.distances[0]-game.distances[1],game.lane_offsets[0]-game.lane_offsets[1])
		var prior_speed: float = game.speeds[actor]
		tick(game,dt,1200.0 if human_moves else 180.0)
		var after := Vector2(game.distances[0]-game.distances[1],game.lane_offsets[0]-game.lane_offsets[1])
		var hit := overlap_segment(before,after)
		overlap = overlap or hit
		if opening_at >= 0.0 and elapsed < opening_at: before_open_overlap = before_open_overlap or hit
		if opening_at >= 0.0 and elapsed >= opening_at:
			if game.distances[actor] > game.distances[other]+1.8: escaped = true
			# Leaving a blockage means using the free corridor. It cannot require
			# beating a stronger rival who chooses to accelerate alongside us.
			if absf(before.y) >= 1.05 and absf(after.y) >= 1.05 and before.y*after.y > 0.0 and game.speeds[actor] > prior_speed + 0.05*dt:
				free_acceleration = true
				if free_acceleration_at < 0.0: free_acceleration_at = elapsed-opening_at
		min_distance = minf(min_distance,absf(after.x))
	var ok := not overlap
	# A small opening is no reason to attack for a virtual rider: it may keep the shelter and pass later.
	var saving: bool = not human_moves and game.x_ai.state in ["FOLLOW", "CHASE"]
	if id == "B5": ok = not before_open_overlap and not overlap and (free_acceleration or saving)
	record(id,profile,"%s dt%.3f"%["human" if human_moves else "AI",dt],ok,{"swept_overlap":overlap,"overlap_before_opening":before_open_overlap,"escaped_after_opening":escaped,"free_acceleration_after_opening":free_acceleration,"free_acceleration_after_s":free_acceleration_at,"min_longitudinal_gap_m":min_distance})
	game.free()

func finishes() -> void:
	for venue in ["velodrome","gent","roubaix"]:
		for profile in [1,2,3]:
			for winner in [0,1]:
				var game = fixture(venue,profile,1)
				var line: float = game._race_length()
				game.distances.assign([line-0.1 if winner == 0 else line-1.0,line-0.1 if winner == 1 else line-1.0])
				game.speeds.fill(15.0); game.baseline_speed = 15.0; game.clock = 60.0
				tick(game)
				var ok: bool = game._all_riders_finished() and game._winner_index() == winner and game.finish_times[0] > 60.0 and game.finish_times[1] < 60.1 and game.finish_times[0] != game.finish_times[1]
				record("A9",profile,"%s winner%d same tick"%[venue,winner],ok,{"times":game.finish_times.duplicate(),"winner":game._winner_index()})
				game.free()

func mirrored_switches() -> void:
	for profile in [1,2,3]:
		for dt in [0.025,0.1,0.25]:
			var a = roll(profile,450.0,0.0,10.0,10.0,1.18,2.38)
			var b = roll(profile,450.0,0.0,10.0,10.0,2.38,1.18)
			a.player_lane = 2; a.x_ai.lane_targets[1] = 1.18
			b.player_lane = 0; b.x_ai.lane_targets[1] = 2.38
			var hit := false
			var initial_a: Array[float] = a.lane_offsets.duplicate(); var initial_b: Array[float] = b.lane_offsets.duplicate()
			for n in range(ceili(1.5/dt)):
				var before_a := Vector2(0.0,a.lane_offsets[0]-a.lane_offsets[1])
				var before_b := Vector2(0.0,b.lane_offsets[0]-b.lane_offsets[1])
				a._move_lanes(dt); b._move_lanes(dt)
				hit = hit or overlap_segment(before_a,Vector2(0.0,a.lane_offsets[0]-a.lane_offsets[1])) or overlap_segment(before_b,Vector2(0.0,b.lane_offsets[0]-b.lane_offsets[1]))
			var human_travel: float = absf(a.lane_offsets[0]-initial_a[0])+absf(b.lane_offsets[0]-initial_b[0])
			var ai_travel: float = absf(a.lane_offsets[1]-initial_a[1])+absf(b.lane_offsets[1]-initial_b[1])
			var priority_bias := absf(human_travel-ai_travel)
			record("B4",profile,"mirrored identical steering dt%.3f"%dt,not hit and priority_bias <= 0.01,{"swept_overlap":hit,"human_travel_m":human_travel,"ai_travel_m":ai_travel,"index_priority_bias_m":priority_bias})
			a.free(); b.free()

func run() -> void:
	phase_and_planning(); first_lap(); perception_and_power(); momentum_and_finale(); finishes(); banking_and_hold(); mirrored_switches()
	for venue in ["velodrome","gent","roubaix"]:
		for profile in [1,2,3]:
			for strategy in ["steady","early750","long350"]:
				for strength in [80.0,100.0]:
					for seed_value in range(3): race_probe(venue,profile,seed_value,strength,strategy)
		print("CATALOGUE races done ",venue)
	for profile in [1,2,3]:
		for strength in [40.0,120.0]: race_probe("velodrome",profile,2,strength,"early750")
		for id in ["B1","B2","B3","B4","B5","B6"]:
			for human in [true,false]:
				for dt in [0.025,0.1,0.25]: collision_probe(profile,id,human,dt)
	var rows: Array[Dictionary] = []; var passed := 0; var variants := 0; var passed_variants := 0
	for id in TITLES:
		assert(catalogue.has(id),"Scenario has no executed tests: "+id)
		var row: Dictionary = catalogue[id]
		row["passed"] = row.variants.all(func(v): return v.passed)
		row["passed_variants"] = row.variants.filter(func(v): return v.passed).size()
		row["total_variants"] = row.variants.size()
		variants += row.total_variants; passed_variants += row.passed_variants
		if row.passed: passed += 1
		rows.append(row)
		print("CATALOGUE ",id," ","PASS" if row.passed else "FAIL"," ",row.passed_variants,"/",row.total_variants," ",row.title)
	var report := {"baseline_commit":OS.get_environment("VELODROME_BASELINE_COMMIT"),"engine":Engine.get_version_info().string,"scenario_count":rows.size(),"passed_scenarios":passed,"failed_scenarios":rows.size()-passed,"variant_count":variants,"passed_variants":passed_variants,"failed_variants":variants-passed_variants,"standing_races":race_rows.size(),"scenarios":rows,"races":race_rows}
	var output := OS.get_environment("VELODROME_SCENARIO_REPORT")
	if not output.is_empty():
		var file := FileAccess.open(output,FileAccess.WRITE)
		assert(file != null,"Cannot write scenario report")
		file.store_string(JSON.stringify(report,"\t"))
	print("CATALOGUE_TOTAL scenarios=",rows.size()," pass=",passed," fail=",rows.size()-passed," variants=",variants," passed_variants=",passed_variants," races=",race_rows.size())
	quit(0 if passed == rows.size() else 1)
