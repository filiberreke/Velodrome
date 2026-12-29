extends "res://derny_environment.gd"
const Exercise := preload("res://piste_exercise_session.gd")
const Pacers := preload("res://free_training_pacers.gd")
var pacers := Pacers.new()
var pacer_bikes: Array[Node3D] = []
const Formation := preload("res://training_peloton.gd")
var pack_distance := 0.0 # Fixed lap-progress reference; pack_state holds the visible bounds.
var pack_lane := Formation.CENTER_LANE
var pack_state := {}
var pack_markers: Node3D
var pack_bikes: Array[Node3D] = []
var line_marker: Label3D
var last_power_sample_id := -1
const RoubaixTour := preload("res://venues/roubaix/tour/tour_ride.gd")
## Easter egg on Roubaix: out through the gate, see venues/roubaix/tour.
var tour: Node3D
func _setup_session() -> void:
	name = "PisteExerciseEnvironment"
	page = game.setup_panel.exercise_page; session = page.session; page.scene = self
	store = game.setup_panel.training_store
	popup = preload("res://race_popup.gd").new(); game.setup_panel.add_child(popup)
	hud = preload("res://piste_exercise_hud.gd").new(); game.setup_panel.add_child(hud)
	hud.stop_button.pressed.connect(func(): game.setup_panel.piste_pause.open(self))
	hud.hide()
	pack_markers = preload("res://peloton_markers.gd").new(); add_child(pack_markers)
	line_marker = Label3D.new(); line_marker.text = "PISTE_PURSUIT_START"; line_marker.font_size = 48; line_marker.pixel_size = .008; line_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED; add_child(line_marker)
func enter() -> void:
	if active: leave()
	_prepare_venue()
	saved_camera = {"transform":game.camera.transform,"fov":game.camera.fov}
	demo = not game.trainer_seen; demo_power = 180; control_started = game._now_s()
	player_lane_offset = LOWEST_LANE if page.kind != "take_lap" else pack_lane
	player_lane_target = game.LANES.find(player_lane_offset)
	reduction = 0; road_grade = 0; grade_filter.reset(); total_elapsed = 0; total_distance = 0; assisted_seconds = 0
	samples = []; last_sample = -1; last_save = 0; saved_final = false; too_close = false
	var line := Exercise.pursuit_line(game)
	pack_distance = line
	start_distance = 0.0 if page.kind == "free_ride" else line if page.kind == "flying_start" else Exercise.pack_tail(pack_distance)-Exercise.FOLLOW_GAP
	player_speed = 0.0 if page.kind == "free_ride" else Exercise.START_KMH/3.6 if page.kind == "flying_start" else page.tempo_input.value/3.6
	session.LAP = game.LAP
	session.start(page.kind,start_distance,page.tempo_input.value,0 if page.kind == "free_ride" else page.limit_input.value*60 if page.kind == "take_lap" else 600)
	if page.kind == "free_ride":
		var rng := RandomNumberGenerator.new(); rng.randomize(); pacers.reset(rng,start_distance,game.LAP)
	_update_pack_state()
	reduction = _draft_at(start_distance)
	last_power_sample_id = game.setup_panel.ftp_page.sample_id
	session.peak_w = demo_power if demo else game.setup_panel.ftp_page.measured
	var stamp := Time.get_datetime_string_from_system().replace(":","-")
	activity = {"version":1,"id":stamp+"-%08x" % randi(),"kind":page.kind,"title":Exercise.title(page.kind),"started_unix":int(Time.get_unix_time_from_system()),"started_local":Time.get_datetime_string_from_system(false,true),"demo":demo,"trainer_virtual":game.trainer_virtual,"initial_speed_kmh":player_speed*3.6,"line_distance":start_distance if page.kind == "free_ride" else line}
	activity["analysis_references"] = preload("res://player_profile.gd").new().analysis_references()
	hud.graph.ftp = float(activity.analysis_references.get("ftp_w",0))
	activity.merge(game.VenueCatalog.metadata(game.venue.id))
	if not page.omnium_origin.is_empty():
		activity["omnium_id"] = page.omnium_origin
		activity["title"] = "Omnium - Losrijden"
	line_marker.position = game._at(line,game.TRACK_OUTER_EDGE - 0.2)+Vector3.UP*1.5; line_marker.visible = page.kind == "flying_start"
	if page.kind == "take_lap" and pack_bikes.is_empty(): _build_pack()
	for bike in pack_bikes: bike.visible = page.kind == "take_lap"
	if page.kind == "free_ride" and pacer_bikes.is_empty(): _build_pacers()
	for bike in pacer_bikes: bike.visible = page.kind == "free_ride"
	pacers.speeds = page.pacer_speeds()
	for i in range(pacer_bikes.size()): pacer_bikes[i].get_child(1).text = Pacers.rider_name(pacers.speeds[i])
	if not demo:
		game.setup_panel.ftp_page.reset_session(game._now_s(),game.trainer_control)
		game.trainer_control.arm()
	_enter_training_venue()
	_open_tour()
	page.selected_activity = {}
	_capture_sample(); _persist(false); hud.show(); _present(0)
func _open_tour() -> void:
	if tour != null and tour.world_venue != game.arena: # Built for a stadium that is gone.
		tour.stop(); tour.queue_free(); tour = null
	if not RoubaixTour.available(game.venue.id,page.kind,page.omnium_origin):
		if tour != null: tour.stop()
		return
	if tour == null:
		tour = RoubaixTour.new(); add_child(tour)
	tour.start(self)
## The tour arrived at another stadium: arrange it like the one the session started in.
func change_venue() -> void:
	active = false
	var rng := RandomNumberGenerator.new(); rng.randomize(); pacers.reset(rng,0.0,game.LAP)
	prepared_venue_id = ""; _prepare_venue()
	line_marker.hide()
	_enter_training_venue()
func touring() -> bool: return tour != null and tour.outside
func looks_around() -> bool: return touring()
func on_open_road() -> bool: return touring()
func leave() -> void:
	if tour != null: tour.stop()
	_show_own_name(true)
	super.leave()
## As in a race: you know who you are, so no name above your own head.
func _show_own_name(on: bool) -> void:
	for child in game.bikes[0].get_children():
		if child is Label3D: child.visible = on
func receive_power_sample(now: float) -> void:
	var source = game.setup_panel.ftp_page
	if demo or not active or not session.running() or not source.fresh(now): return
	if source.sample_id == last_power_sample_id: return
	last_power_sample_id = source.sample_id
	# Preserve short measured peaks even if multiple UDP samples arrive in one frame.
	session.peak_w = maxf(session.peak_w,source.measured)
func _build_pack() -> void:
	for i in range(Exercise.PACK_COUNT):
		var bike := Node3D.new(); bike.name = "TrainingPeloton%d" % i; add_child(bike)
		var rider := preload("res://rider_visual.gd").new(); rider.set_meta("rider_index",1+i%3); rider.set_meta("country_kit",["netherlands","france","belgium","germany"][i%4]); bike.add_child(rider)
		pack_bikes.append(bike)
func _build_pacers() -> void:
	for i in range(4):
		var bike := Node3D.new(); bike.name = "Pacer%d" % i; add_child(bike)
		var rider := preload("res://rider_visual.gd").new(); rider.set_meta("rider_index",1+i%3); bike.add_child(rider)
		rider.set_training_colour(Pacers.COLOURS[i])
		var tag := Label3D.new(); tag.position.y = 2.6; tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED; tag.font_size = 42; tag.pixel_size = .005; tag.outline_size = 10; tag.modulate = Pacers.COLOURS[i].lightened(.2); tag.no_depth_test = true; tag.layers = 2; bike.add_child(tag)
		pacer_bikes.append(bike)
func steer(direction: int) -> void:
	if touring(): tour.steer(direction)
	elif session.running() and tour != null and tour.open and tour.steer_on_track(direction): pass
	elif session.running(): player_lane_target = clampi(player_lane_target+direction,0,game.LANES.size()-1)
func request_tempo(direction: int) -> void: steer(direction)
func _update_pack_state() -> void:
	pack_state = Formation.sample(pack_distance,session.elapsed) if session.kind == "take_lap" else {"distances":pacers.distances,"lanes":pacers.lanes} if session.kind == "free_ride" else {}
func _draft_at(player: float) -> float:
	if pack_state.is_empty(): return 0
	var best := 0.0
	for i in range(pack_state.distances.size()):
		var lateral: float = absf(player_lane_offset-float(pack_state.lanes[i]))
		if lateral >= 1: continue
		var gap: float = fposmod(float(pack_state.distances[i])-player,session.LAP)*game._path_metric(player,player_lane_offset)
		if gap > 1.5 and gap < 14:
			best = maxf(best,.5*minf(1,(14-gap)/10)*pow(1-lateral,2))
	return maxf(best,tour.shelter()) if tour != null and not tour.finale.is_empty() else best
func _step(dt: float, power: float) -> void:
	if touring():
		_tour_step(dt,power)
		return
	var before := distance; var old_speed := player_speed; var old_lane := player_lane_offset; var pack_before := pack_distance
	var previous: Vector3 = game._at(before,old_lane)
	player_lane_offset = move_toward(player_lane_offset,float(game.LANES[player_lane_target]),game.LANE_CHANGE_MPS*dt)
	reduction = _draft_at(before)
	player_speed = Session.next_speed(player_speed,power,reduction,dt)
	var next: Vector3 = game._at(before+player_speed*dt/game._path_metric(before,player_lane_offset),player_lane_offset)
	var side: Vector3 = game._at(before,player_lane_offset)
	player_speed = game._banked_speed(player_speed,next.y-side.y,side.y-previous.y,absf(player_lane_offset-old_lane),dt,power)
	distance += player_speed*dt/game._path_metric(before,player_lane_offset)
	too_close = false
	if session.kind == "take_lap":
		# Pace the bunch centre, not one changing leader. Riders are non-solid,
		# exactly as in scratch: the human is never capped behind another bike.
		pack_distance += session.target_kmh/3.6*dt/game._path_metric(Formation.center_distance(pack_distance),pack_lane)
	if session.kind == "free_ride": pacers.advance(game,dt)
	session.observe(dt,before,distance,old_speed,player_speed,power,pack_before,pack_distance)
	var fraction: float = session.last_fraction
	distance = lerpf(before,distance,fraction); player_lane_offset = lerpf(old_lane,player_lane_offset,fraction)
	pack_distance = lerpf(pack_before,pack_distance,fraction); player_speed = lerpf(old_speed,player_speed,fraction)
	var current: Vector3 = game._at(distance,player_lane_offset)
	road_grade = grade_filter.step(game.TrainerControl.route_grade(previous,current),dt*fraction)
	_update_pack_state()
	reduction = _draft_at(distance)
	total_elapsed = session.elapsed
	total_distance += maxf(0,distance-before)*game._path_metric(distance,player_lane_offset)
	if tour != null: tour.watch_track(before,dt)
## Out on the road the clock, power and distance run on; the lap waits at the gate.
func _tour_step(dt: float, power: float) -> void:
	var speed_before := player_speed
	pacers.advance(game,dt)
	tour.step(dt,power)
	session.observe(dt,distance,distance,speed_before,player_speed,power,0,0)
	_update_pack_state()
	total_elapsed = session.elapsed
func _place(bike: Node3D, at: float, lane: float, dt: float, power: float, cadence: float) -> void:
	var point: Vector3 = game._at(at,lane); var forward: Vector3 = game._direction(at,lane)
	bike.position = point+Vector3.UP*.1
	bike.rotation = Vector3(0,atan2(forward.x,forward.z),-game._bank_angle(game._track_s(at)))
	bike.get_child(0).call("set_victory",tour != null and tour.celebrating > 0 and bike == game.bikes[0]); bike.get_child(0).call("pedal",dt,cadence,power)
func _present(dt: float) -> void:
	_show_own_name(false)
	if touring():
		tour.present(dt)
		if touring() and tour.indoors(): # The others ride on around the open tunnel.
			for i in range(4): _place(pacer_bikes[i],pacers.distances[i],pacers.lanes[i],dt,180+i*70,85)
		hud.update_training(self)
		return
	_place(game.bikes[0],distance,player_lane_offset,dt,demo_power if demo else game.setup_panel.ftp_page.measured,85 if demo else maxf(0,game.cadence))
	if session.kind == "take_lap":
		for i in range(pack_bikes.size()): _place(pack_bikes[i],float(pack_state.distances[i]),float(pack_state.lanes[i]),dt,180,85)
		# Scratch's marker renderer expects front-wheel progress, whereas our
		# training poses use bike roots. Convert once so the strips align.
		pack_markers.update_bunch(game,{"front":float(pack_state.front)+game.FRONT_WHEEL_TIP_M,"tail":float(pack_state.tail)+game.FRONT_WHEEL_TIP_M},true)
	else: pack_markers.update_bunch(game,{},false)
	if session.kind == "free_ride":
		for i in range(4): _place(pacer_bikes[i],pacers.distances[i],pacers.lanes[i],dt,180+i*70,85)
	game.visual_rolls[0] = game.bikes[0].rotation.z
	game._follow_rider_camera(distance,player_lane_offset,dt,false,game.bikes[0].position)
	game.bikes[0].visible = game.look_back_held or game.camera_mode != 2
	if tour != null: tour.present(dt)
	hud.update_training(self)
func _capture_sample() -> void:
	if not demo and not game.setup_panel.ftp_page.fresh(game._now_s()): return
	if not samples.is_empty() and total_elapsed <= float(samples[-1].time_s): return
	samples.append({"time_s":total_elapsed,"distance_m":total_distance,"game_speed_kmh":player_speed*3.6,"power_w":demo_power if demo else game.setup_panel.ftp_page.measured,"heart_rate_bpm":null if demo else game.trainer_heart_rate_bpm,"cadence_rpm":-1 if demo else game.cadence,"draft_pct":reduction*100,"lane_m":player_lane_offset,"height_m":tour.altitude() if tour != null and tour.open else game._at(distance,player_lane_offset).y,"gained_m":session.gained_m,"assisted":false,"power_virtual":game.trainer_virtual,"power_held":not demo and not game.setup_panel.ftp_page.live(game._now_s())})
	last_sample = total_elapsed; hud.graph.set_marks(session.laps.map(func(lap): return lap.elapsed_s)); hud.graph.set_samples(samples)
func _persist(final: bool) -> void:
	if activity.is_empty(): return
	activity["control_mode"] = "keyboard" if demo else "trainer"
	activity["power_source"] = "manual" if demo or activity.get("trainer_virtual", false) else "physical"
	if not demo:
		for sample in samples:
			if sample.get("power_held", false) or bool(sample.get("power_virtual", false)) != bool(activity.get("trainer_virtual", false)):
				activity.power_source = "mixed"
				break
	activity.merge(session.result(),true)
	activity.merge({"samples":samples,"duration_s":total_elapsed,"distance_m":total_distance,"assisted_seconds":0,"reason":session.reason,"final":final},true)
	if demo:
		save_status = String(TranslationServer.translate("TRAINING_PC_TEST_RIDE_SIMULATED_ACTIVITY"))
		return
	var saved_ok: bool = store.save(activity)
	save_status = String(TranslationServer.translate("PISTE_EXERCISE_PAGE_TRAINING_SAVED_IN_THE_GAME")) if saved_ok else String(TranslationServer.translate("TRAINING_SAVE_FAILED"))+": "+store.error
	if saved_ok:
		last_save = total_elapsed
		if final:
			saved_final = true

func finish_session(reason: String, show_result: bool = true) -> void:
	session.stop(reason); _capture_sample(); _persist(true); release_trainer(); hud.hide(); popup.clear()
	page.show_activity(activity,save_status)
	if show_result:
		game.setup_panel._exercise_environment(false)
		game.setup_panel.show_piste_exercise(session.kind, false)
