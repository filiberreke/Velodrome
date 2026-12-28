extends SceneTree
## ERG workout: clock, free riding, pause, skipping, intensity, import and editor.
const Zwo := preload("res://zwo_workout.gd")
const Run := preload("res://workout_run.gd")
const Table := preload("res://erg_interval_table.gd")
class Workout extends "res://workout_training.gd":
	var clock := 100.0
	func now_s() -> float: return clock
class FakeTrainer extends "res://trainer_control.gd":
	## Reports a new target one tick late, like the bridge does.
	var simulation := true
	var log: Array = []
	func tick(enabled: bool, _grade: float, _aero: float, now: float, target: int = 0, _push_grade: float = 0.0, _push_seconds: float = 0.0) -> void:
		enabled = enabled and armed
		if enabled_before and not enabled: armed = false
		enabled_before = enabled
		owned = enabled
		if enabled: last_response = now # Silent while released, like the real client.
		var mode := "ERG" if target > 0 else "SIM"
		if not enabled: mode = "RELEASED"
		if log.is_empty() or log[-1] != mode: log.append(mode)
		var before: Variant = state.get("confirmed_target_w")
		var wanted := supported_power(target)
		state.merge({"mode":mode, "desired_mode":mode, "confirmed_target_w":state.get("next_w", wanted) if mode == "ERG" and before != null else wanted,
			"revision":1, "udp_owned":enabled, "release_confirmed":not enabled, "simulation_supported":simulation}, true)
		state["applied_revision"] = 1 if state.confirmed_target_w == wanted else 0
		state["next_w"] = wanted
var failures := 0
var samples := 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run_test")
func block(kind: String, seconds: float, power: float, high: float = -1.0) -> Dictionary:
	return {"kind":kind, "duration":seconds, "power_low":power, "power_high":power if high < 0 else high, "events":[]}
func ride(page: Workout, seconds: float, watts: float = 200.0, rpm: float = 90.0) -> void:
	for i in range(roundi(seconds * 10)):
		if not page.test.running(): return
		page.clock += 0.1
		samples += 1
		page.receive({"type":"telemetry", "valid":true, "power_w":watts, "speed_kmh":30.0, "cadence_rpm":rpm, "power_sample_id":samples, "power_age_s":0.0}, page.clock)
		page._process(0.1)
func start(blocks: Array, simulation: bool = true) -> Workout:
	var page := Workout.new()
	var client := FakeTrainer.new()
	client.simulation = simulation
	page.trainer = client
	root.add_child(page)
	page.set_process(false)
	page.load_workout({"id":"session_test", "name":"Sessie", "blocks":blocks})
	page.ftp_input.value = 250
	samples += 1
	page.receive({"type":"telemetry", "valid":true, "power_w":150.0, "cadence_rpm":90.0, "power_sample_id":samples, "power_age_s":0.0}, page.clock)
	page.begin()
	return page
func discard(page: Workout) -> void:
	if page.test.running(): page.finish("Test")
	page.free()
func run_test() -> void:
	for simulation in [true, false]:
		var page := start([block("SteadyState", 5, .8), block("FreeRide", 20, 0), block("SteadyState", 5, .8)], simulation)
		ride(page, 15)
		check(page.test.phase == "FREE" and page.trainer.log[-1] == ("SIM" if simulation else "RELEASED"), "Free riding has road resistance when the trainer supports it")
		ride(page, 30)
		check(page.test.reason == TranslationServer.translate("WORKOUT_COMPLETE"), "ERG returns after a long free step: " + page.test.reason)
		discard(page)
	var ramp := start([block("Warmup", 60, .4, 1.2)])
	ride(ramp, 58)
	check(ramp.test.running() and ramp.test.elapsed > 55, "A ramp takes as long as planned, %.1f s" % ramp.test.elapsed)
	discard(ramp)

	var beeping := start([block("SteadyState", 20, .8), block("FreeRide", 20, 0), block("SteadyState", 4, .9), block("Recovery", 20, .4)])
	ride(beeping, 14)
	check(beeping.countdown.beeps == 0, "No beeps yet")
	ride(beeping, 7)
	check(beeping.countdown.beeps == 3, "Three beeps before the next step: %d" % beeping.countdown.beeps)
	check(beeping.countdown.changes == 1 and beeping.countdown.stream == beeping.countdown.CHANGE, "A high beep on the change: %d" % beeping.countdown.changes)
	beeping.skip_step()
	ride(beeping, 10)
	check(beeping.countdown.beeps == 3 and beeping.countdown.changes == 1, "Skipping and very short steps are silent: %d" % beeping.countdown.beeps)
	ride(beeping, 26)
	check(beeping.countdown.beeps == 6 and not beeping.test.running(), "Three beeps before the end: %d" % beeping.countdown.beeps)
	check(beeping.countdown.changes == 2, "A high beep at the end: %d" % beeping.countdown.changes)
	discard(beeping)
	var last_second := start([block("SteadyState", 20, .8), block("Recovery", 20, .4), block("SteadyState", 20, .8)])
	while last_second.countdown.beeps < 3: ride(last_second, .1)
	last_second.pause()
	ride(last_second, 5)
	check(last_second.countdown.changes == 0, "Silent during a pause")
	last_second.resume()
	ride(last_second, 3)
	check(last_second.countdown.beeps == 3 and last_second.countdown.changes == 1, "The high beep follows after a pause in the last second")
	while last_second.countdown.beeps < 6: ride(last_second, .1)
	ride(last_second, .3)
	last_second.skip_step()
	ride(last_second, 3)
	check(last_second.countdown.changes == 1, "Skipping in the last second is silent")
	while last_second.countdown.beeps < 9: ride(last_second, .1)
	last_second.finish("Test")
	check(last_second.countdown.changes == 1, "Stopping in the last second is silent")
	discard(last_second)

	var page := start([block("SteadyState", 60, .8), block("Recovery", 30, .4), block("SteadyState", 60, .8), block("Cooldown", 30, .5, .3)])
	ride(page, 10)
	var at: float = page.test.elapsed
	var session: float = page.session_now(page.clock)
	page.pause()
	ride(page, 20)
	check(page.test.elapsed == at and page.session_now(page.clock) == session and not page.trainer.owned, "A pause freezes the clocks and lets go of the trainer")
	check(page.paused, "A manual pause does not end by pedalling")
	page.resume()
	ride(page, 5)
	check(page.test.elapsed > at + 4 and is_equal_approx(page.session_now(page.clock), session + 5) and page.trainer.owned, "Resuming continues where the pause began")
	ride(page, 7, 0, 0)
	check(page.paused and page.pause_reason == "idle", "Five seconds without pedalling pauses")
	ride(page, 2)
	check(not page.paused, "Pedalling resumes by itself")
	page.change_intensity(-2)
	check(page.test.target(0) == 180, "Two steps down is ten percent less")
	ride(page, 2)
	page.skip_step()
	check(page.test.current().index == 1, "Skipping goes to the next step")
	ride(page, 3)
	page.pause()
	page.skip_step()
	check(not page.paused and page.test.current().index == 2, "Skipping during a pause also resumes")
	ride(page, 200)
	check(not page.test.running() and not page.selected_activity.partial, "Workout completes after skipping")
	var steps: Array = page.selected_activity.workout_steps
	check(steps.size() == 4 and steps[0].skipped and steps[0].interval and not steps[1].interval, "Ride keeps every step")
	check(is_equal_approx(steps[2].target_w, 180.0) and is_equal_approx(steps[2].avg_w, 200.0) and Table.verdict(steps[2]) == 1, "Step keeps the adjusted target and the delivered power")
	check(steps[3].end_s > steps[3].start_s and is_equal_approx(steps[3].start_s, steps[2].end_s), "Steps follow each other on the ride clock")
	discard(page)

	var last := start([block("SteadyState", 60, .8)])
	ride(last, 5); last.pause(); last.skip_step()
	check(not last.active_environment and last.test.phase == "RESULT", "Skipping the last step ends the workout")
	discard(last)

	var session_run := Run.new()
	var parts := [block("Warmup", 60, .4, .7)]
	for i in range(3): parts.append(block("SteadyState", 30, 1.2)); parts.append(block("SteadyState", 30, .5))
	session_run.load_workout({"blocks":parts})
	check(session_run.intervals == [1, 3, 5], "Only the hard steps count as intervals")
	var client := preload("res://trainer_control.gd").new()
	client.state = {"power_range":{"min_w":50, "max_w":1000, "increment_w":5}}
	check([20, 187, 188, 1300].map(client.supported_power) == [50, 185, 190, 1000], "Targets follow what the trainer accepts")
	client.state = {}
	check(client.supported_power(187) == 187, "Without a range nothing changes")
	client.close()

	var zwo := Zwo.new()
	check(zwo.parse('<workout_file><name>N</name><workout><IntervalsT Repeat="2" OnDuration="60" OffDuration="60" PowerOnLow="1" PowerOnHigh="1.2" OffPower=".5" Cadence="100" CadenceResting="85"><textevent timeoffset="0" message="a"/><textevent timeoffset="70" message="b"/><textevent timeoffset="150" message="c"/></IntervalsT><Freeride Duration="300"/><MaxEffort Duration="20"/><RestDay/><SteadyState Duration="60" Power=".8" Cadence="90"/></workout></workout_file>'), "Import reads variants: " + zwo.error)
	check(zwo.blocks.map(func(b): return b.kind) == ["SteadyState", "Recovery", "SteadyState", "Recovery", "FreeRide", "FreeRide", "SteadyState"], "No step is lost")
	check(is_equal_approx(zwo.blocks[0].power_low, 1.1) and zwo.blocks[0].cadence == 100 and zwo.blocks[1].cadence == 85 and zwo.blocks[6].cadence == 90, "Power range and cadence are kept")
	check(zwo.blocks[0].events[0].message == "a" and zwo.blocks[1].events == [{"time":10.0, "message":"b"}] and zwo.blocks[2].events == [{"time":30.0, "message":"c"}], "Messages move to the step they belong to")
	check(Array(zwo.skipped) == ["RestDay"], "Unknown parts are reported")

	var editor = preload("res://workout_editor.gd").new()
	root.add_child(editor)
	editor.library.folder = "user://test_erg_session_workouts"
	editor.new_workout()
	check(editor.name_edit.text == TranslationServer.translate("WORKOUT_EDITOR_NEW_TRAINING_SESSION") and not editor.name_edit.text.begins_with("WORKOUT_"), "New workout has a readable name")
	var left := [0]
	editor.back_requested.connect(func(): left[0] += 1)
	editor.leave()
	check(left[0] == 1, "Nothing changed, nothing asked")
	editor._set_block_value("duration", 300.0)
	editor.leave()
	check(left[0] == 1 and editor.leave_dialog.visible, "Unsaved changes ask first")
	editor.dialog_action("B")
	await process_frame
	check(not editor.leave_dialog.visible and editor.blocks[0].duration == 300.0, "Cancel keeps the changes")
	editor.leave()
	editor.leave_dialog.get_ok_button().pressed.emit()
	check(left[0] == 2 and editor.library.all_workouts().size() == 1, "Save and leave")
	await process_frame
	editor.message_edit.text = "Rustig"
	editor.leave()
	editor.discard_button.pressed.emit()
	check(left[0] == 3 and editor.blocks[0].events.is_empty(), "Do not save restores the saved workout")
	for item in editor.library.all_workouts(): editor.library.delete_workout(item.id)
	editor.free()

	var Intensity := preload("res://workout_intensity.gd")
	check(Intensity.ZONE_LIMITS == preload("res://ride_analysis.gd").POWER_BANDS and Intensity.zone_color(1.08) == preload("res://ride_analysis_theme.gd").POWER_ZONE_COLORS[4], "Workout and analysis use the same zones")
	var library := preload("res://workout_library.gd").new()
	library.folder = "user://test_erg_session_starters"
	var Starters := preload("res://workout_starters.gd")
	Starters.offer(library)
	var given: Array = library.all_workouts()
	check(given.size() == 7, "A new player gets seven example workouts")
	for item in given:
		var minutes: float = library.total_seconds(item.blocks) / 60.0
		check(Run.new().load_workout(item) and minutes >= 30 and minutes <= 75 and not str(item.name).begins_with("STARTER"), "%s is ready to ride, %.0f min" % [item.name, minutes])
	library.set_favorite(given[-1].id, true)
	check(library.all_workouts()[0].id == given[-1].id, "A favourite comes first")
	library.save_workout(given[-1].id, "Andere naam", given[-1].blocks)
	check(library.is_favorite(given[-1].id), "Editing keeps the star")
	library.delete_workout(given[0].id)
	Starters.offer(library)
	check(library.all_workouts().size() == 6, "A deleted example does not come back")
	for item in library.all_workouts(): library.delete_workout(item.id)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(library.folder.path_join(Starters.MARKER)))

	var menu := preload("res://race_menu.gd").new()
	menu.workout_library.folder = library.folder
	root.add_child(menu)
	await process_frame
	menu.show_training()
	check(menu.erg_help_button.is_visible_in_tree(), "The ERG menu offers help")
	for opener in [menu.erg_help_button, null]:
		if opener == null:
			menu.show_ftp_twenty()
			opener = menu.ftp_page.get_meta("preparation_card").help_toggle
		var origin: int = menu.page
		var caption: String = menu.page_title.text
		opener.pressed.emit()
		await process_frame
		check(menu.page == menu.ERG_HELP_PAGE and menu.erg_help_page.is_visible_in_tree() and not menu.erg_help_button.visible, "Help opens")
		menu.bridge_action("B")
		await process_frame
		await process_frame
		check(menu.page == origin and menu.page_title.text == caption and root.gui_get_focus_owner() == opener, "Help goes back to where it was opened")
	menu.keyboard_mapping.profiles.menu.back = KEY_K
	menu.show_erg_help()
	check(menu.erg_help_page.table.get_children().any(func(cell): return cell.text == "K"), "Help shows the keys the player has set")
	menu.free()
	print("ERG_SESSION failures=", failures)
	quit(0 if failures == 0 else 1)
