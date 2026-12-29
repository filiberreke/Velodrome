extends "res://ftp_training.gd"
signal edit_requested(id: String)
const Run := preload("res://workout_run.gd")
var menu
var workout_id := ""
var brief := "" ## One line for the preparation card.
var item := {}
var ftp_input: SpinBox
var ftp_caption: Label
var edit_button: Button
var confirmation_at := 0.0
var desired_target := -1
var previous_free := false
var last_session_clock := 0.0
var summary: PanelContainer
var active_environment := false
const IDLE_PAUSE_S := 5.0 ## This long without pedalling pauses the workout.
const MOVING_RESUME_S := 1.0
var pause_reason := "" ## "manual", "idle" or "menu"; only "idle" ends by itself.
var hold_started := 0.0
var hold_total := 0.0
var idle_seconds := 0.0
var moving_seconds := 0.0
var reported_target: Variant = null
var step_log: Array[Dictionary] = []

## The session clock also stands still during a pause.
func session_now(now: float) -> float:
	return (hold_started if paused else signal_state.time(now)) - hold_total

func pause(why: String = "manual") -> void:
	if not test.running(): return
	idle_seconds = 0.0
	moving_seconds = 0.0
	if paused:
		if why != "idle": pause_reason = why
		return
	hold_started = signal_state.time(now_s())
	paused = true
	pause_reason = why

func resume() -> void:
	if not paused: return
	var now := now_s()
	hold_total += signal_state.time(now) - hold_started
	paused = false
	pause_reason = ""
	last_session_clock = session_now(now)
	_await_trainer(now)

func skip_step() -> void:
	if not test.running(): return
	test.skip()
	_log_step()
	if not test.running():
		finish(test.reason) # That was the last step.
		return
	if paused: resume()

func change_intensity(steps: int) -> void:
	if test.running(): test.adjust_intensity(steps)

## The clock waits until the trainer has taken over the new kind of load.
func _await_trainer(now: float) -> void:
	confirmation_at = now
	# Answers from before this moment say nothing about the bridge being gone.
	control_started_at[trainer.get_instance_id()] = now
	previous_free = test.target(now) <= 0
	test.phase = "CONNECTING"

## Only an FTP test ends after a minute without a trainer signal.
func _ftp_pause_expired(_now: float) -> bool: return false

func _pedalling() -> bool: return cadence_rpm >= 30.0 or measured >= 30.0
func _standing_still() -> bool: return measured < 20.0 and cadence_rpm < 5.0

func _menu_open() -> bool:
	if menu == null or not is_instance_valid(menu.avatar_game) or not menu.avatar_game.has_method("_ride_context"): return false
	return menu.avatar_game._ride_context() in ["settings", "devices", "pause"]

func _record_activity(at: float, power: float) -> void:
	if not paused: super._record_activity(at, power)

## Remember when each step was ridden on the clock of the saved ride.
func _log_step() -> void:
	var part: Dictionary = test.current()
	var index: int = int(part.index) if not part.is_empty() else -1
	if not step_log.is_empty() and step_log[-1].index == index: return
	var at := maxf(0.0, session_now(now_s()) - ramp_chart_start)
	if not step_log.is_empty() and not step_log[-1].has("end_s"): step_log[-1]["end_s"] = at
	if index >= 0: step_log.append({"index":index, "start_s":at})

func _saved_steps() -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	for entry in step_log:
		var index: int = entry.index
		var block: Dictionary = test.blocks[index]
		var step := {"index":index, "kind":str(block.kind), "planned_s":float(block.duration), "start_s":entry.start_s,
			"end_s":float(entry.get("end_s", entry.start_s)), "skipped":test.skipped.has(index), "interval":index in test.intervals}
		if block.kind != "FreeRide" and test.average_target(index) >= 0.0: step["target_w"] = test.average_target(index)
		if test.average_watts(index) >= 0.0: step["avg_w"] = test.average_watts(index)
		if block.has("cadence"): step["cadence"] = int(block.cadence)
		steps.append(step)
	return steps

func hud_message() -> String:
	var status: String = signal_state.status(now_s())
	if not status.is_empty(): return status
	if test.phase == "CONNECTING": return tr("FTP_WAIT_FOR_ERG_CONFIRMATION") if test.target(0) > 0 else ""
	return test.instruction()

func _ready() -> void:
	test = Run.new()
	add_child(countdown)
	trainer.erg_only = true
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",14)
	title = _label("Workout",34)
	detail = _label("",22)
	var caption := _label("WORKOUT_FTP_FOR_THIS_WORKOUT_W",20)
	ftp_caption = caption
	caption.tooltip_text = "WORKOUT_DEFAULTS_TO_YOUR_PLAYER_FTP_CHANGES_HERE_APPLY_ONLY_TO_THIS_WORKOUT"
	ftp_input = SpinBox.new()
	ftp_input.min_value = 20; ftp_input.max_value = 1000; ftp_input.step = 1
	add_child(ftp_input)
	result = _label("",24)
	start_button = _button("WORKOUT_START_WORKOUT",begin)
	edit_button = _button("WORKOUT_EDIT",func(): edit_requested.emit(workout_id))
	stop_button = _button("WORKOUT_STOP_RELEASE_ERG",func(): finish(String(TranslationServer.translate("MAIN_STOPPED_MANUALLY"))))
	back_button = _button("WORKOUT_EDITOR_ERG_TRAINING",leave)
	summary = preload("res://erg_workout_summary.gd").new()
	add_child(summary)
	summary.workouts_requested.connect(leave)
	summary.details_requested.connect(func(id: String):
		if menu != null: menu.show_saved_ride(id))
	_refresh()
func load_workout(workout: Dictionary) -> void:
	summary.clear()
	selected_activity = {}
	result.text = ""
	item = workout
	workout_id = str(item.id)
	test.load_workout(item)
	if has_meta("preparation_card"):
		get_meta("preparation_card").preview.set_workout(item.blocks)
	ftp_input.value = player_profile.ftp()
	title.text = str(item.name)
	brief = tr("WORKOUT_BRIEF") % [item.blocks.size(),tr("MENU_BLOCK") if item.blocks.size() == 1 else tr("MENU_BLOCKS"),int(ceil(test.duration()/60))]
	detail.text = brief
	_refresh()
func begin() -> void:
	var now := now_s()
	if test.running(): return
	if not live(now): result.text = "WORKOUT_WAIT_FOR_FRESH_POWER_READINGS"; return
	if not release_complete() or (menu != null and not menu.ftp_page.release_complete()): result.text = "WORKOUT_WAIT_FOR_THE_PREVIOUS_TRAINER_SESSION_TO_BE_RELEASED"; return
	test.ftp_w = roundi(ftp_input.value)
	for block in test.blocks:
		if block.kind != "FreeRide" and maxf(float(block.power_low),float(block.power_high))*test.ftp_w > 1300:
			result.text = "WORKOUT_THIS_FTP_PRODUCES_A_TARGET_ABOVE_1300_W_ADJUST_THE_WORKOUT_OR_YOUR_FTP"; return
	paused = false
	pause_reason = ""
	hold_total = 0.0
	idle_seconds = 0.0
	reported_target = null
	step_log.clear()
	countdown.reset()
	reset_session(now,trainer)
	ramp_chart_start = session_now(now)
	activity_started_unix = int(Time.get_unix_time_from_system())
	activity_analysis_references = player_profile.analysis_references()
	activity_power_mask = 0
	activity_started_local = Time.get_datetime_string_from_system().replace("T"," ")
	upload_status = ""
	_reset_ramp_dashboard()
	activity_samples.clear()
	activity_distance = 0.0
	selected_activity = {}
	summary.clear()
	last_session_clock = session_now(now)
	test.start(last_session_clock)
	desired_target = -1
	confirmation_at = now
	previous_free = test.target(now) <= 0
	trainer.arm()
	active_environment = true
	_log_step()
	environment_requested.emit(true)
	# No focus on a button that is out of sight: one key press would end the ride.
	get_viewport().gui_release_focus()
func _process(dt: float) -> void:
	var now := now_s()
	track_activity_power_hold(now)
	var clock := session_now(now)
	var advancing := minf(dt,maxf(0,clock-last_session_clock))
	last_session_clock = clock
	if test.running() and _menu_open(): pause("menu")
	if paused:
		drive_trainer(trainer,false,0,1,now)
		moving_seconds = moving_seconds + dt if live(now) and _pedalling() else 0.0
		if pause_reason == "idle" and moving_seconds >= MOVING_RESUME_S: resume()
		_refresh()
		return
	var target: int = test.target(now)
	var free: bool = target <= 0
	# Free riding keeps the trainer in road mode, so there is resistance and shifting works.
	var controlled: bool = not free or free_load_possible()
	if test.running() and free != previous_free: _await_trainer(now)
	if test.running() and target != desired_target:
		desired_target = target
		if live(now) and controlled and trainer.phase != "RELEASING" and trainer.error.is_empty(): trainer.arm()
	if test.running() and live(now) and controlled and not trainer.armed and trainer.phase != "RELEASING" and trainer.error.is_empty(): trainer.arm()
	drive_trainer(trainer,test.running() and controlled,0,1,now,target if not free else 0)
	if test.running() and (not live(now) or resume_pending(trainer)):
		confirmation_at = now
		if fresh(now) and test.phase in ["ERG","FREE"]: test.advance(advancing, measured if live(now) else -1.0)
	elif test.running():
		if not trainer.error.is_empty(): finish(tr("WORKOUT_TRAINER_ERROR") % tr(trainer.error))
		elif controlled and trainer.last_response >= 0 and now-control_response_at(trainer) > 3: finish(String(TranslationServer.translate("FTP_TRAINER_BRIDGE_NO_LONGER_RESPONDING")))
		elif free:
			var ready: bool = (trainer.owned and trainer.state.get("mode") == "SIM" and trainer.state.get("desired_mode") == "SIM") if controlled else release_complete()
			if ready: test.phase = "FREE"
			if test.phase == "FREE": test.advance(advancing, measured if live(now) else -1.0)
			elif now-confirmation_at > 8: finish(String(TranslationServer.translate("WORKOUT_RELEASE_FOR_FREE_RIDING_NOT_CONFIRMED")))
		else:
			var state: Dictionary = trainer.state
			var owned_erg: bool = trainer.owned and state.get("mode") == "ERG" and state.get("desired_mode") == "ERG"
			var reported: Variant = state.get("confirmed_target_w")
			if owned_erg and state.get("applied_revision",-1) == state.get("revision",-2) and reported == trainer.supported_power(target):
				confirmation_at = now
				test.phase = "ERG"
			elif owned_erg and reported != reported_target: confirmation_at = now # Following a ramp, one report behind.
			reported_target = reported
			# Once the trainer is in ERG the clock keeps running while it moves to a new target.
			if test.phase == "ERG" and owned_erg: test.advance(advancing, measured if live(now) else -1.0)
			if now-confirmation_at > 8: finish(String(TranslationServer.translate("FTP_ERG_TARGET_NOT_CONFIRMED_BY_TRAINER")))
		idle_seconds = idle_seconds + dt if test.phase in ["ERG","FREE"] and _standing_still() else 0.0
		if test.running() and idle_seconds >= IDLE_PAUSE_S: pause("idle")
	if test.running():
		_log_step()
		var part: Dictionary = test.current()
		if not part.is_empty(): countdown.update(float(part.block.duration) - float(part.seconds), float(part.block.duration))
	if active_environment and not test.running():
		countdown.update(0.0, 0.0) # The last step ran out.
		finish(test.reason)
	_refresh()
func finish(message: String) -> void:
	if not active_environment: return
	test.stop(message)
	if not step_log.is_empty() and not step_log[-1].has("end_s"): step_log[-1]["end_s"] = maxf(0.0, session_now(now_s()) - ramp_chart_start)
	paused = false
	var saved := false
	if activity_samples.size() >= 2:
		var energy := 0.0
		var covered := 0.0
		for i in range(1,activity_samples.size()):
			var dt: float = float(activity_samples[i].time_s) - float(activity_samples[i-1].time_s)
			if dt <= 0.0 or dt > 10.0: continue
			energy += dt * float(activity_samples[i-1].power_w)
			covered += dt
		var average: float = energy / covered if covered > 0.0 else 0.0
		var activity := {
			"version":1, "id":"erg_%d" % activity_started_unix + "_%08x" % randi(), "kind":"erg_workout", "trainer_distance_version":1, "demo":false, "trainer_virtual":activity_power_mask & 2 != 0, "power_source":activity_power_source(), "control_mode":"trainer" if activity_power_mask & 3 else "unknown",
			"title":str(item.get("name","ERG-workout")), "reason":test.reason,
			"started_unix":activity_started_unix, "started_local":activity_started_local,
			"duration_s":float(activity_samples[-1].time_s), "distance_m":activity_distance,
			"samples":activity_samples.duplicate(true), "mean_power_w":average,
			"ftp_reference_w":float(ftp_input.value), "partial":test.elapsed + 0.001 < test.duration(),
			"workout_steps":_saved_steps()
		}
		var archive := preload("res://training_store.gd").new()
		activity.merge(activity_venue)
		activity["analysis_references"] = activity_analysis_references
		selected_activity = activity
		saved = archive.save(activity)

	_release(now_s())
	active_environment = false
	environment_requested.emit(false)
	summary.present(test.reason, selected_activity, saved)
	_refresh()
	summary.focus_result.call_deferred()
func leave() -> void:
	finish(String(TranslationServer.translate("MAIN_LEAVE_TRAINING")))
	back_requested.emit()
func _refresh() -> void:
	if start_button == null: return
	var running: bool = test.running()
	var preparing: bool = not running and test.phase != "RESULT"
	start_button.visible = preparing
	if preparing:
		# Say beforehand what is missing, like the FTP tests do.
		var waiting := "WORKOUT_WAIT_FOR_FRESH_POWER_READINGS" if not live(now_s()) else "" if release_complete() and (menu == null or menu.ftp_page.release_complete()) else "WORKOUT_WAIT_FOR_THE_PREVIOUS_TRAINER_SESSION_TO_BE_RELEASED"
		start_button.disabled = not waiting.is_empty()
		if not waiting.is_empty(): result.text = waiting
		elif result.text in ["", "WORKOUT_WAIT_FOR_FRESH_POWER_READINGS", "WORKOUT_WAIT_FOR_THE_PREVIOUS_TRAINER_SESSION_TO_BE_RELEASED"]: result.text = "FTP_TRAINER_READY"
	stop_button.visible = running
	edit_button.visible = preparing
	ftp_input.editable = preparing
	ftp_input.visible = preparing
	detail.visible = preparing
	result.visible = test.phase != "RESULT"
	back_button.disabled = running
	if running:
		var target := tr("WORKOUT_FREE_RIDING") if test.phase == "FREE" else tr("WORKOUT_TARGET_WATTS") % test.target(now_s())
		result.text = tr("WORKOUT_D_02D_D_02D_S_0F_W_MEASURED_S") % [int(test.elapsed)/60,int(test.elapsed)%60,int(test.duration())/60,int(test.duration())%60,target,measured,test.instruction()]
		result.text += "\n%s · %s" % [tr("PERFORMANCE_CADENCE"), cadence_text()]
		var status := signal_state.status(now_s())
		if not status.is_empty(): result.text += "\n"+status
	elif test.phase == "RESULT": summary.update_release(release_complete())

func _record_ramp_sample(_at: float, power: float) -> void:
	if not test.running(): return
	if ramp_samples.is_empty() or test.elapsed > float(ramp_samples[-1].t):
		ramp_samples.append({"t":test.elapsed,"w":power,"hr":heart_rate_bpm,"rpm":cadence_rpm})
