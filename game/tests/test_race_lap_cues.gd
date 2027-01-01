extends "res://tests/test_sprint_simulations.gd"
const Cues := preload("res://race_lap_cues.gd")
const Signals := preload("res://race_signals.gd")
const Board := preload("res://venues/lap_display.gd")
const Official := preload("res://venues/race_official.gd")
const HUD := preload("res://race_hud.gd")

func setup_race(venue: String, mode: int):
	var g=Race.new();root.add_child(g)
	g.VenueRuntime.configure(g,g.VenueCatalog.find(venue))
	# Keirin's configuration spawns a binary derny model. This presentation
	# fixture configures the same six positions without loading that visual.
	g.race_mode=0 if mode==3 else mode;g.rider_count=6 if mode==3 else 4;g.race_laps=10
	g._configure_peloton();g.race_mode=mode
	if mode==3:g.race_laps=6
	g.start_state="RACING";g.running=true
	return g

func set_progress(g, value: float) -> void:
	g.distances.fill(value)
	if g.race_mode==5:g.team_race.progress[0]=value

func passages() -> void:
	for venue in ["gent","velodrome","roubaix","berlin"]:
		for mode in [0,1,2,3,4,5,7,8,11]:
			var g=setup_race(venue,mode)
			var signals=Signals.new();root.add_child(signals);signals.set_process(false)
			var board=Node3D.new();var face=Label3D.new();board.add_child(face);root.add_child(board)
			var official=Official.new();official.game=g;official.official_lap_m=g.LAP;official.official_new_model=true;official.flag_node=Node3D.new();official.add_child(official.flag_node);root.add_child(official);official.set_process(false)
			var line:float=g._race_length()-g.LAP
			for distance in [40.01,40.0,20.0,0.01,0.0,-0.01]:
				set_progress(g,line-distance)
				var cue:Dictionary=g._last_lap_bell_cue()
				signals.update_bell(cue.active,cue.distance,g.finished)
				Board.update(board,g,g.distances);official._process(0.016)
				var in_window:bool=distance>0.0 and distance<=40.0
				check(signals.bell_active==in_window and official.official_bell_active==in_window,"Image, sound gate and official share40m approach, stop on crossing: %s mode%d d%.2f"%[venue,mode,distance])
				check(face.text==("2" if distance>40.0 else "1"),"Lap board switches on the same boundary: %s mode%d"%[venue,mode])
				if not in_window:check(not signals.bell_audio.playing,"No audio before approach or after the line")
			signals._process(9.0);check(not signals.bell.visible,"Animation cannot reappear after crossing")
			signals.clear();set_progress(g,line-30.0);var cue:Dictionary=g._last_lap_bell_cue();signals.update_bell(cue.active,cue.distance,false)
			signals._process(10.0);check(signals.bell.visible and signals.bell_active,"Waiting in the approach cannot expire the bell early")
			signals.update_bell(true,0.0,false);signals.update_bell(true,20.0,false);check(not signals.bell_active,"No second ring after a reversed presentation clock")
			g.finished=true;check(not g._last_lap_bell_cue().active,"Finished race cannot ring again")
			g.finished=false
			for lap_index in range(1,g.race_laps+1):
				for distance in [40.01,40.0,0.0]:
					set_progress(g,lap_index*g.LAP-distance)
					var prior:Array[float]=g.distances.duplicate()
					Board.update(board,g,g.distances)
					var expected:int=g.race_laps-lap_index+(1 if distance>40.0 else 0)
					check(int(face.text)==expected,"Every lap, including finish, advances40m early")
					check(g.distances==prior,"Presentation never changes physical distance or timing")
			signals.free();board.free();official.free();g.free()
	# Lap gains/losses must not make the odometer trigger another lap's bell.
	for mode in [0,1,8]:
		var g=setup_race("velodrome",mode)
		var line:float=g._race_length()-g.LAP
		g.distances.fill(line-40.0);g.distances[0]+=g.LAP;g._lap_credits()[0]=1
		check(is_equal_approx(g._last_lap_bell_cue().distance,40.0),"Gained lap is corrected before deciding the bell line")
		g.distances[0]-=2.0*g.LAP;g._lap_credits()[0]=-1
		check(is_equal_approx(g._last_lap_bell_cue().distance,40.0),"Lost lap uses the same eligible passage")
		g.free()
	var g=setup_race("velodrome",2)
	g.distances.fill(100.0);g.distances[0]=g._race_length();g.elimination_rules.eliminated.append(0)
	check(Cues.progress(g)==100.0,"An eliminated rider cannot advance the board or bell")
	g.free()

func flying() -> void:
	for venue in ["gent","velodrome","roubaix","berlin"]:
		var g=setup_race(venue,9);g.race_laps=1;g.start_state="RUN_UP";g.flying_start.length_m=g.flying_start.lap_run_up_length(g.LAP)
		var signals=Signals.new();root.add_child(signals);signals.set_process(false)
		for distance in [40.01,40.0,0.1]:
			g.distances[0]=g.flying_start.length_m-distance
			var cue:Dictionary=g._last_lap_bell_cue();signals.update_bell(cue.active,cue.distance,false)
			check(signals.bell_active==(distance<=40.0),"Flying lap rings before its timed start on "+venue)
			check(Cues.laps_to_go(g)==(2 if distance>40.0 else 1),"Flying run-up board anticipates the same start line")
		g.start_state="RACING";g.distances[0]=0.0
		var cue:Dictionary=g._last_lap_bell_cue();signals.update_bell(cue.active,cue.distance,false)
		check(not signals.bell_active and not signals.bell_audio.playing,"Flying lap starts with bell already stopped")
		g.distances[0]=g.LAP-40.0;check(Cues.laps_to_go(g)==0,"One-lap board anticipates finish without changing physical distance")
		signals.free();g.free()

func layout() -> void:
	for dimensions in [Vector2i(1920,1080),Vector2i(1280,720),Vector2i(960,540)]:
		root.size=dimensions
		var hud=HUD.new();root.add_child(hud)
		await process_frame;await process_frame
		hud._layout_signals()
		var signals=hud.signals;var area:Rect2=signals.free_view;var bell=signals.bell
		if dimensions.x==1920:check(is_equal_approx(bell.size.x,215.0),"Bell dimensions are exactly half the original430px")
		check(bell.size.x<=215.0 and bell.position.x>=hud.left_stack.get_rect().end.x,"Bell is small and in the free view to the right of the HUD column")
		for angle in [-17.0,0.0,17.0]:
			bell.rotation=deg_to_rad(angle)
			for corner in [Vector2.ZERO,Vector2(bell.size.x,0),bell.size,Vector2(0,bell.size.y)]:
				check(area.grow(0.01).has_point(bell.get_transform()*corner),"Entire swinging bell stays inside free view at "+str(dimensions))
		hud.free()

func run() -> void:
	passages();flying();await layout()
	print("RACE_LAP_CUES checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
