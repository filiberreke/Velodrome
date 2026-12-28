extends SceneTree
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(1280, 720) if "--small" in OS.get_cmdline_user_args() else Vector2i(1920, 1080)
	var menu = preload("res://race_menu.gd").new()
	root.add_child(menu)
	menu.set_process(false)
	var page = menu.workout_play_page
	page.set_process(false)
	var blocks := [
		{"kind":"SteadyState","duration":60.0,"power_low":0.75,"power_high":0.75,"events":[]},
		{"kind":"FreeRide","duration":30.0,"power_low":0.0,"power_high":0.0,"events":[]},
		{"kind":"Warmup","duration":60.0,"power_low":0.5,"power_high":1.2,"events":[]}
	]
	page.load_workout({"id":"hud_test","name":"HUD test","blocks":blocks})
	menu._show_section(14,"Workout",page)
	page.receive({"type":"telemetry","valid":true,"power_sample_id":0,"power_age_s":0.0,"power_w":180.0,"heart_rate_bpm":140.0,"cadence_rpm":90.0,"gear":6,"speed_kmh":35.0},page.now_s())
	page.begin()
	check(page.test.running() and menu.ftp_ramp_hud.visible and menu.session_panel.position.x < 0,"Workout starts in race HUD with controller offscreen")
	var hud = menu.ftp_ramp_hud
	for i in range(41):
		page.test.elapsed = float(i)
		page._record_ramp_sample(page.now_s(),180.0 if i < 20 else 240.0)
	hud.update_workout(page)
	check(not hud.ftp_panel.visible and not hud.step_panel.visible,"Workout hides FTP and ramp-only statistics")
	check(hud.power_meter.target_visible and hud.power_meter.target == 150.0,"Workout supplies current ERG target to race meter")
	check(hud.timeline.is_visible_in_tree() and hud.timeline.watts == 150 and hud.timeline.active == 0 and hud.timeline.remaining == 20,"Countdown tracks actual block and upcoming free ride")
	var graph = hud.workout_graph
	check(graph.samples.size() == 41 and graph.workout_duration == 150 and graph.is_visible_in_tree() and not hud.profile_graph.is_visible_in_tree(),"Workout telemetry and full target profile reach the live analysis graph")
	check(graph.targets == [Vector4(0, 60, 150, 150), Vector4(90, 150, 100, 240)],"Plan preserves free-ride gap, constant target and ramp")
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://erg_hud.png")
	page.test.elapsed = 70.0
	hud.update_workout(page)
	check(hud.timeline.active == 1 and hud.timeline.watts == 0 and not hud.power_meter.target_visible,"FreeRide hides ERG arrow and shows free countdown")
	page.test.elapsed = 100.0
	hud.update_workout(page)
	check(hud.timeline.active == 2 and hud.timeline.remaining == 50,"Final ramp block uses its own countdown duration")
	for i in range(41):
		page.activity_samples.append({"time_s":float(i),"distance_m":i*8.0,"power_w":180.0 if i < 20 else 240.0,"heart_rate_bpm":140.0+i/2.0,"cadence_rpm":90.0,"game_speed_kmh":35.0})
	page.activity_distance = 320.0
	page.test.advance(100.0)
	page.finish(page.test.reason)
	check(not hud.visible and menu.menu_margin.visible and page.get_parent() == menu.menu_layout,"Completion restores workout menu")
	check(page.selected_activity.get("kind") == "erg_workout","Completion retains activity archive")
	var archive := preload("res://training_store.gd").new()
	var stored := archive.load_activity(page.selected_activity.id)
	check(stored.get("samples",[]).size() == 41,"Workout can be read back from history storage")
	var summary = page.summary
	check(summary.visible and not page.start_button.visible and not page.edit_button.visible,"Completed workout has a summary and action area")
	check(summary.values[0].text == "0:00:40" and summary.values[1].text == "0.32 km" and summary.values[2].text == "210 W" and summary.values[3].text == "240 W","Summary shows recorded time, distance, average and peak power")
	check(summary.actions != null and summary.actions.activity_id == stored.id and summary.actions.export.visible and summary.actions.upload.visible,"FIT and Strava controls use the saved activity")
	var uploads := root.get_node("ActivityUploads")
	check(uploads.store.export_fit(stored.id, "user://erg_summary_export.fit") == OK,"Summary activity FIT can be downloaded from the shared store")
	await process_frame
	check(root.gui_get_focus_owner() == summary.details,"Controller or keyboard focus starts on the details action")
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://erg_summary.png")
	uploads.set_process(false)
	summary.actions.upload.pressed.emit()
	check(uploads.manual.count(stored.id) == 1 and summary.actions.upload.disabled,"Strava action queues this activity and disables repeat submission")
	menu.bridge_action("A")
	check(menu.page == 20 and menu.performance_page.section == "rides" and menu.performance_page.detail_measurements and menu.performance_page.detail_id == stored.id,"Confirm opens the exact ride in My Activities")
	menu.bridge_action("B")
	check(menu.performance_page.listing.visible,"Returning from details opens the activities list")
	menu.show_erg_history()
	check(menu.page == 20 and menu.performance_page.scope == "erg" and menu.performance_page.entries.all(func(entry): return entry.kind in ["erg_workout","ftp_test"]) and menu.performance_page.entries.any(func(entry): return entry.id == stored.id),"History is the ride list, limited to ERG and FTP")
	menu.performance_page.go_back()
	check(menu.page == 6,"Back from the history returns to ERG training")
	menu.show_activity_history("rides")
	check(menu.performance_page.scope.is_empty(),"My Rides still shows every ride")
	menu.show_erg_history()
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://erg_history.png")
	menu._show_section(14,"Workout",page)
	summary.workouts.pressed.emit()
	check(menu.page == 6 and menu.training_page.visible,"Other workouts opens the ERG workout library")
	page.load_workout({"id":"hud_test","name":"HUD test","blocks":blocks})
	menu._show_section(14,"Workout",page)
	check(not summary.visible and page.start_button.visible,"Another workout starts at its preparation screen")
	page.receive({"type":"telemetry","valid":true,"power_sample_id":1,"power_age_s":0.0,"power_w":180.0},page.now_s())
	page.trainer.close()
	page.begin()
	hud.update_workout(page)
	hud.stop_test.pressed.emit()
	check(page.test.running() and page.paused and menu.erg_pause.visible,"HUD button pauses and asks before stopping")
	menu.erg_pause.stop_button.pressed.emit()
	check(not page.test.running() and not hud.visible and menu.menu_margin.visible,"HUD stop button ends workout and restores menu")
	check(summary.visible and summary.actions == null and not summary.details.visible and summary.workouts.visible,"Stopping without measurements gives a result without invalid export or detail actions")
	var ftp = menu.ftp_page
	ftp.set_process(false)
	ftp.test.start(ftp.session_now(ftp.now_s()))
	hud.update_ftp(ftp)
	check(hud.ftp_panel.visible and hud.step_panel.visible and hud.graph_panel.visible and not hud.workout_panel.visible,"Ramp FTP panel and original graph restore after an ERG session")
	ftp.test.stop("Test")
	ftp.select_test(true)
	ftp.twenty_warmup = true
	hud.update_ftp(ftp)
	check(hud.ftp_panel.visible and not hud.step_panel.visible and hud.profile_graph.twenty_mode,"Twenty minute warmup keeps FTP HUD and constant target graph")
	ftp.twenty_warmup = false
	menu.free()
	print("ERG_RACE_HUD failures=",failures)
	quit(0 if failures == 0 else 1)
