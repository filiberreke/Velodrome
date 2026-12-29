extends "res://training_environment.gd"
## Isolated piste exercise: shares the empty training venue, never race state.
const Session := preload("res://derny_session.gd")
const Motor := preload("res://derny_motor.gd")
var motor := Motor.new()
const Visual := preload("res://derny_visual.gd")
const StayerVisual := preload("res://stayer_visual.gd")
const RiderVisual := preload("res://rider_visual.gd")
const LOWEST_LANE := 1.18
const BLUE_LINE := 3.55
const LANE_RISE_MPS := .20
var derny_lane_offset := LOWEST_LANE
var page
var session
var pilot: Node3D
var popup: Label
var player_speed := 20.0 / 3.6
var player_lane_offset := LOWEST_LANE
var player_lane_target := 0
var reduction := 0.0
var road_grade := 0.0
var grade_filter = preload("res://trainer_control.gd").RouteGradeFilter.new()
var demo := false
var demo_power := 130.0
var control_started := -1.0
var saved_camera := {}
var hud: Control
var countdown: AudioStreamPlayer ## Beeps before the motor changes speed.
var store
var activity := {}
var samples: Array[Dictionary] = []
var total_elapsed := 0.0
var total_distance := 0.0
var assisted_seconds := 0.0
var last_sample := -1.0
var last_save := 0.0
var saved_final := false
var too_close := false
var save_status := ""
var tempo_requests: Array[int] = []
var call_elapsed := 0.0
const FOLLOW_GAP := 2.8 # derny; the active value comes from session.follow_gap()
var pilot_kind := ""
const PASS_LATERAL := 1.1
const STANDSTILL_MPS := .5 ## Below this the clock of a training stands still.
const WAIT_BRAKE := 1.2
const WAIT_ACCELERATION := .25 # As gently as the lead-in lap.
var laps: Array[Dictionary] = []
var lap_origin := 0.0
var lap_started_s := 0.0
var lap_started_m := 0.0
var step_marks := PackedFloat64Array()
func _ready() -> void:
	super._ready()
	_setup_session()
func _setup_session() -> void:
	name = "DernyTrainingEnvironment"
	page = game.setup_panel.derny_page
	session = page.session
	page.scene = self
	store = game.setup_panel.training_store
	_use_pilot(session.motor_kind)
	popup = preload("res://race_popup.gd").new()
	game.setup_panel.add_child(popup)
	session.gesture_requested.connect(_pilot_gesture)
	session.speed_changed.connect(func(_kmh: int): step_marks.append(total_elapsed))
	hud = preload("res://derny_hud.gd").new()
	game.setup_panel.add_child(hud)
	hud.stop_button.pressed.connect(func(): game.setup_panel.piste_pause.open(self))
	countdown = preload("res://erg_countdown.gd").new()
	add_child(countdown)
	hud.hide()
func _pilot_gesture(action: String) -> void:
	if is_instance_valid(pilot): pilot.gesture(action)
## Derny or stayer motor (heavy motorbike with roller). In the training the stayer pacer
## wears his own red/black motorbike jacket; pacer_country_kit() is there for races where
## every rider gets a pacer in the national kit.
func _use_pilot(kind: String) -> void:
	if is_instance_valid(pilot) and pilot_kind == kind: return
	if is_instance_valid(pilot):
		remove_child(pilot)
		pilot.queue_free()
	pilot_kind = kind
	pilot = StayerVisual.new() if kind == "stayer" else Visual.new()
	pilot.name = "StayerPilot" if kind == "stayer" else "DernyPilot"
	if kind == "stayer": pilot.set_jacket(true)
	add_child(pilot)
func pacer_country_kit() -> String:
	var outfit: Dictionary = game.get_player_appearance_base()
	for key in [str(outfit.get("country_kit", "")), str(outfit.get("country", ""))]:
		var path := RiderVisual.national_kit_path(key, "skinsuit")
		if not path.is_empty() and ResourceLoader.exists(path, "Texture2D"): return key.strip_edges().to_lower()
	return ""
func enter() -> void:
	if active: leave()
	_use_pilot(session.motor_kind)
	_prepare_venue()
	saved_camera = {"transform": game.camera.transform, "fov":game.camera.fov}
	demo = not game.trainer_seen
	demo_power = 130.0
	player_speed = 20.0 / 3.6
	derny_lane_offset = LOWEST_LANE
	player_lane_offset = LOWEST_LANE
	player_lane_target = 0
	reduction = 0.0
	road_grade = 0.0
	grade_filter.reset()
	control_started = game._now_s()
	samples = []
	total_elapsed = 0
	total_distance = 0
	assisted_seconds = 0
	last_sample = -1
	last_save = 0
	saved_final = false
	too_close = false
	tempo_requests.clear()
	call_elapsed = 0
	laps = []
	lap_origin = start_distance
	lap_started_s = 0
	lap_started_m = 0
	step_marks = PackedFloat64Array()
	countdown.reset()
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	activity = {"version":1, "id":stamp + "-%08x" % randi(), "kind":"derny", "motor":session.motor_kind, "title":String(TranslationServer.translate("TRAINING_HISTORY_STAYER_TRAINING" if session.motor_kind == "stayer" else "TRAINING_HISTORY_DERNY_TRAINING")), "started_unix":int(Time.get_unix_time_from_system()), "started_local":Time.get_datetime_string_from_system(false,true), "demo":demo,"trainer_virtual":game.trainer_virtual}
	activity["analysis_references"] = preload("res://player_profile.gd").new().analysis_references()
	hud.graph.ftp = float(activity.analysis_references.get("ftp_w",0))
	activity.merge(game.VenueCatalog.metadata(game.venue.id))
	session.LAP = game.LAP
	session.start(start_distance,page.start_speed.value)
	activity["start_speed_kmh"] = session.start_speed_kmh
	player_speed = session.target_kmh/3.6
	motor.speed_mps = player_speed
	motor.configure(game,session.start_speed_kmh,LOWEST_LANE)
	if not demo:
		game.setup_panel.ftp_page.reset_session(game._now_s(),game.trainer_control)
		game.trainer_control.arm()
	super.enter()
	_capture_sample()
	_persist(false)
	hud.show()
	page.selected_activity = {}
func leave() -> void:
	if session.running(): session.stop(String(TranslationServer.translate("MAIN_LEAVE_TRAINING")))
	if not activity.is_empty() and not saved_final:
		_capture_sample()
		_persist(true)
	hud.hide()
	release_trainer()
	popup.clear()
	super.leave()
	if not saved_camera.is_empty():
		game.camera.transform = saved_camera.transform
		game.camera.fov = saved_camera.fov
func release_trainer() -> void:
	game.trainer_control.tick(false, 0.0, 1.0, game._now_s())
func _lane_gap(from: float, to: float) -> float:
	var delta := to-from
	if absf(delta) > 60: return delta * game._path_metric(from,derny_lane_offset)
	var point: Vector3 = game._at(from,derny_lane_offset)
	var length := 0.0
	for i in range(1,5):
		var next: Vector3 = game._at(lerpf(from,to,i/4.0),derny_lane_offset)
		length += point.distance_to(next)
		point = next
	return length * signf(delta)
## From your front tyre to the back of the motor.
func wheel_gap() -> float: return maxf(0.0,gap()-float(session.motor().tail)-Session.FRONT_TYRE)
func gap() -> float:
	return _lane_gap(distance,session.derny_distance)
func _behind_derny(metres: float) -> float:
	var low: float = session.derny_distance-metres*2
	var high: float = session.derny_distance
	for i in range(10):
		var middle := (low+high)*.5
		if _lane_gap(middle,session.derny_distance) > metres: low = middle
		else: high = middle
	return low
func steer(direction: int) -> void:
	if session.phase != "PACE": return
	var minimum := floori((game.LANES[0]-derny_lane_offset)/game.PLAYER_LANE_STEP_M)
	var maximum := ceili((game.LANES[-1]-derny_lane_offset)/game.PLAYER_LANE_STEP_M)
	player_lane_target = clampi(player_lane_target+direction,minimum,maximum)
func using_simulator() -> bool:
	return demo or game.trainer_virtual
func request_tempo(direction: int) -> void:
	if session.phase != "PACE" or direction == 0: return
	session.take_manual_control()
	if tempo_requests.is_empty():
		call_elapsed = 0
		hud.shout("ALLEZ" if direction > 0 else "HOW")
	tempo_requests.append(1 if direction > 0 else -1)
	session.step_elapsed = 0
func advance(dt: float) -> void:
	if not active or session == null: return
	var now: float = game._now_s()
	var live: bool = game.setup_panel.ftp_page.fresh(now)
	var source = game.setup_panel.ftp_page
	var paused: bool = not demo and not live
	if session.running() and demo and game.trainer_seen: session.stop(String(TranslationServer.translate("DERNY_RESTART_WITH_TRAINER")))
	if session.running() and not paused:
		# Small fixed-size steps keep the force model stable at slow frame rates.
		var remaining := minf(maxf(dt, 0), .25)
		while remaining > .00001:
			var step := minf(remaining, 1.0 / 120.0)
			_step(step, demo_power if demo else game.setup_panel.ftp_page.measured)
			remaining -= step
			if not session.running(): break
		coach.observe_training(distance,total_elapsed)
	var enabled: bool = session.running() and not demo and live
	_drive_trainer(source,session.running() and not demo,live,now)
	if enabled and source.live(now) and not source.resume_pending(game.trainer_control) and (not game.trainer_control.error.is_empty() or (now - control_started > 8 and game.trainer_control.last_response < control_started)):
		session.stop(String(TranslationServer.translate("DERNY_CONTROL_UNAVAILABLE")))
		release_trainer()
	if not session.running():
		finish_session(session.reason)
		return
	_present(0 if paused else dt)
	if total_elapsed - last_sample >= 1.0: _capture_sample()
	if total_elapsed - last_save >= save_interval(): _persist(false)
## Paused: the clock, the riders and the recording stand still. The trainer stays ours, on the flat.
func hold() -> void:
	if not active or session == null: return
	var source = game.setup_panel.ftp_page
	source.drive_trainer(game.trainer_control,session.running() and not demo,0.0,1.0,game._now_s())
	_present(0)
## A long ride takes longer to write, so it is written less often.
func save_interval() -> float: return clampf(total_elapsed/60.0,10.0,60.0)
func _count_lap(before: float, moved_m: float, dt: float) -> void:
	var line: float = lap_origin+(laps.size()+1)*session.LAP
	if distance < line or distance <= before: return
	var fraction := clampf((line-before)/(distance-before),0,1)
	var crossing := total_elapsed+dt*fraction
	var metres := total_distance+moved_m*fraction
	laps.append({"lap":laps.size()+1,"seconds":crossing-lap_started_s,"elapsed_s":crossing,"length_m":metres-lap_started_m})
	lap_started_s = crossing
	lap_started_m = metres
func on_open_road() -> bool: return false ## Climbs instead of banking: the trainer gets road gears.
func _drive_trainer(source, enabled: bool, _live: bool, now: float) -> void:
	game.trainer_control.road_cassette = on_open_road()
	source.drive_trainer(game.trainer_control,enabled,road_grade,1.0-reduction,now)
func _step(dt: float, power: float) -> void:
	if not tempo_requests.is_empty():
		call_elapsed += dt
		if call_elapsed >= .8:
			session.change_tempo(tempo_requests.pop_front())
			call_elapsed = 0
			if not tempo_requests.is_empty(): hud.shout("ALLEZ" if tempo_requests[0] > 0 else "HOW")
	var previous: Vector3 = game._at(distance, player_lane_offset)
	var before := distance
	var desired_lane := Session.lane_at_speed(session.target_kmh,session.start_speed_kmh)
	var old_derny_lane := derny_lane_offset
	derny_lane_offset = move_toward(derny_lane_offset,desired_lane,LANE_RISE_MPS*dt)
	var metric: float = game._path_metric(distance,derny_lane_offset)
	var runup: bool = session.phase == "RUNUP"
	var motor_mean: float = session.start_speed_kmh if runup else session.target_kmh
	if session.waiting or session.rejoining:
		motor.speed_mps = move_toward(motor.speed_mps,session.pace_kmh/3.6,(WAIT_BRAKE if session.waiting else WAIT_ACCELERATION)*dt)
	else:
		motor.configure(game,motor_mean,Session.lane_at_speed(motor_mean,session.start_speed_kmh))
		motor.advance_speed(game,session.derny_distance,old_derny_lane,derny_lane_offset,dt)
	too_close = false
	if runup:
		# Assisted approach: measured watts remain real; virtual motion follows pilot.
		player_lane_offset = derny_lane_offset
		player_lane_target = 0
		session.advance(dt,game._path_metric(session.derny_distance,derny_lane_offset),session.derny_distance-3/metric,metric,motor.speed_mps)
		distance = _behind_derny(3.0)
		player_speed = motor.speed_mps
		assisted_seconds += dt
	else:
		var lateral_before := player_lane_offset
		var gap_before := gap()
		var following_lane := clampf(derny_lane_offset + player_lane_target * game.PLAYER_LANE_STEP_M,game.LANES[0],game.LANES[-1])
		player_lane_offset = move_toward(player_lane_offset,following_lane,game.LANE_CHANGE_MPS*dt)
		reduction = session.shelter(gap_before,player_lane_offset-derny_lane_offset)
		player_speed = Session.next_speed(player_speed,power,reduction,dt)
		var forward: Vector3 = game._at(distance+player_speed*dt/game._path_metric(distance,player_lane_offset),player_lane_offset)
		var side: Vector3 = game._at(distance,player_lane_offset)
		player_speed = game._banked_speed(player_speed,forward.y-side.y,side.y-previous.y,absf(player_lane_offset-lateral_before),dt,power)
		distance += player_speed*dt/game._path_metric(distance,player_lane_offset)
		if gap_before < -.5*session.LAP: session.derny_distance += session.LAP # A lap up: the derny is ahead of you again.
		session.advance(dt,game._path_metric(session.derny_distance,derny_lane_offset),distance,metric,motor.speed_mps,player_lane_offset-derny_lane_offset,player_speed*3.6)
		# Hold the wheel despite excess watts. Deliberately move two lanes out to pass.
		var follow_gap: float = session.follow_gap()
		if gap_before > 0 and absf(player_lane_offset-derny_lane_offset) < PASS_LATERAL and gap() < follow_gap + .06:
			player_speed = minf(player_speed,motor.speed_mps)
			distance = minf(distance,before+player_speed*dt/game._path_metric(before,player_lane_offset))
			if gap() < follow_gap: distance = _behind_derny(follow_gap)
			too_close = true
		elif gap() < follow_gap + .15 and gap() > 0 and player_speed > motor.speed_mps + .02 and absf(player_lane_offset-derny_lane_offset) < PASS_LATERAL:
			too_close = true
	var current: Vector3 = game._at(distance,player_lane_offset)
	road_grade = grade_filter.step(game.TrainerControl.route_grade(previous,current),dt)
	reduction = session.shelter(gap(),player_lane_offset-derny_lane_offset)
	if session.phase == "PACE" and player_speed < STANDSTILL_MPS: return
	var moved := maxf(0,(distance-before)*game._path_metric(distance,player_lane_offset))
	_count_lap(before,moved,dt)
	total_elapsed += dt
	total_distance += moved
func _present(dt: float) -> void:
	var point: Vector3 = game._at(distance, player_lane_offset)
	var forward: Vector3 = game._direction(distance, player_lane_offset)
	var bike: Node3D = game.bikes[0]
	bike.position = point + Vector3.UP * .10
	bike.rotation = Vector3(0, atan2(forward.x, forward.z), -game._bank_angle(game._track_s(distance)))
	bike.get_child(0).call("set_victory", false)
	bike.get_child(0).call("pedal", dt if session.running() else 0, 85.0 if demo else maxf(0, game.cadence), demo_power if demo else game.setup_panel.ftp_page.measured)
	pilot.animator.speed_scale = 1.0 if session.running() else 0.0
	var pilot_forward: Vector3 = game._direction(session.derny_distance, derny_lane_offset)
	pilot.position = game._at(session.derny_distance, derny_lane_offset)
	pilot.rotation = Vector3(0, atan2(pilot_forward.x, pilot_forward.z), -game._bank_angle(game._track_s(session.derny_distance)))
	game.visual_rolls[0] = bike.rotation.z
	game._follow_rider_camera(distance,player_lane_offset,dt,false,bike.position)
	bike.visible = game.look_back_held or game.camera_mode != 2
	countdown.update(maxf(0.0,session.next_change()),session.step_seconds())
	hud.update_training(self)

func _capture_sample() -> void:
	if not demo and not game.setup_panel.ftp_page.fresh(game._now_s()): return
	if not samples.is_empty() and total_elapsed <= float(samples[-1].time_s): return
	samples.append({"time_s":total_elapsed,"distance_m":total_distance,"game_speed_kmh":player_speed*3.6,"power_w":demo_power if demo else game.setup_panel.ftp_page.measured,"heart_rate_bpm":null if demo else game.trainer_heart_rate_bpm,"cadence_rpm":-1.0 if demo else game.cadence,"draft_pct":reduction*100,"target_kmh":session.target_kmh,"derny_speed_kmh":motor.speed_mps*3.6,"derny_power_w":motor.power_w,"assisted":session.phase=="RUNUP","power_virtual":game.trainer_virtual,"power_held":not demo and not game.setup_panel.ftp_page.live(game._now_s())})
	if session is Session: samples[-1].gap_m = gap() # The relay training has no motor.
	last_sample = total_elapsed
	hud.graph.set_marks(step_marks)
	hud.graph.set_samples(samples)
func _persist(final: bool) -> void:
	if activity.is_empty(): return
	activity["control_mode"] = "keyboard" if demo else "trainer"
	activity["power_source"] = "manual" if demo or activity.get("trainer_virtual", false) else "physical"
	if not demo:
		for sample in samples:
			if sample.get("power_held", false) or bool(sample.get("power_virtual", false)) != bool(activity.get("trainer_virtual", false)):
				activity.power_source = "mixed"
				break
	activity.merge({"samples":samples,"duration_s":total_elapsed,"distance_m":total_distance,"assisted_seconds":assisted_seconds,"completed_kmh":session.completed_kmh,"laps":laps,"reason":session.reason,"final":final},true)
	if demo:
		save_status = String(TranslationServer.translate("TRAINING_PC_TEST_RIDE_SIMULATED_ACTIVITY"))
		return
	var saved: bool = store.save(activity)
	save_status = String(TranslationServer.translate("PISTE_EXERCISE_PAGE_TRAINING_SAVED_IN_THE_GAME")) if saved else String(TranslationServer.translate("TRAINING_SAVE_FAILED"))+": "+store.error
	if saved:
		last_save = total_elapsed
		if final:
			saved_final = true

func finish_session(reason: String, show_result: bool = true) -> void:
	session.stop(reason)
	_capture_sample()
	_persist(true)
	release_trainer()
	hud.hide()
	popup.clear()
	page.show_activity(activity,save_status)
	if show_result:
		game.setup_panel._piste_environment(false)
		game.setup_panel.show_derny(false)
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and not saved_final and not activity.is_empty():
		session.stop(String(TranslationServer.translate("MAIN_GAME_CLOSED")))
		_persist(true)
