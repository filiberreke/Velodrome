extends SceneTree
## Run with a rendered display, FFmpeg and isolated writable XDG_DATA_HOME.
const Mapping := preload("res://ride_mapping.gd")
const Keyboard := preload("res://keyboard_mapping.gd")
const Capture := preload("res://video/video_capture.gd")
const Encoder := preload("res://video/video_encoder.gd")
const Catalog := preload("res://omnium/omnium_catalog.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	root.push_input(event)

func click(button: Button) -> void:
	var position := button.get_global_transform_with_canvas() * (button.size / 2.0)
	var motion := InputEventMouseMotion.new()
	motion.position = position
	root.push_input(motion)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.pressed = pressed
		root.push_input(event)

func wait_active(capture: Node) -> bool:
	var deadline := Time.get_ticks_msec() + 12000
	while capture.busy() and capture.started < 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	return capture.started >= 0 and not capture.stop_requested

func wait_saved(capture: Node) -> bool:
	var deadline := Time.get_ticks_msec() + 28000
	while capture.busy() and Time.get_ticks_msec() < deadline:
		await process_frame
	return not capture.busy() and not capture.last_clip.is_empty()

func check_migrations() -> void:
	var ride := Mapping.new()
	var old := Mapping.defaults()
	old.race.erase("video_capture")
	old.race.camera_previous.button = "A"
	var path := "user://test_ride_video.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "profiles": old}))
	file.close()
	ride.load_settings(path)
	check(ride.customized and ride.action_for("race", "A") == "camera_previous", "Old Ride mapping is retained")
	check(ride.profiles.race.video_capture.button.is_empty(), "Ride video defaults to unassigned")
	check(ride.assign("race", "video_capture", "LEFT", "press").is_empty(), "Video can be mapped to Ride")
	check(ride.save(path) == OK, "Ride mapping writes")
	ride.load_settings(path)
	check(ride.action_for("race", "LEFT") == "video_capture", "Ride video mapping survives reload")

	var keyboard := Keyboard.new()
	var old_keys: Dictionary = Keyboard.DEFAULT_KEYS.duplicate(true)
	old_keys.global.erase("video_capture")
	old_keys.race.camera_next = KEY_F3
	path = "user://test_keys_video.json"
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "enabled": true, "profiles": old_keys}))
	file.close()
	keyboard.load_settings(path)
	check(keyboard.profiles.race.camera_next == KEY_F3 and keyboard.profiles.global.video_capture == 0,
		"Existing F3 assignment takes precedence during migration")

func run() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_environment("VELO_VIDEO_TEST") != "1":
		quit(2)
		return
	check_migrations()
	var config := ConfigFile.new()
	config.set_value("display", "fullscreen", false)
	config.set_value("arena", "simple_infield", true)
	config.save(preload("res://config_paths.gd").user_path("display_settings.cfg"))
	var shell := preload("res://game_window.tscn").instantiate()
	root.add_child(shell)
	root.size = Vector2i(1280, 720)
	var game = shell.game
	var video = game.video
	var output := OS.get_environment("VELO_VIDEO_OUTPUT")
	check(output.is_absolute_path(), "Test has an absolute output directory")
	if not output.is_absolute_path():
		quit(2)
		return
	video.enabled = true
	video.folder = output
	video.height = 1080
	video.fps = 25
	video.hud = false
	video.sound = false
	check(video.save_preferences() == OK, "Video settings write")
	var second := Capture.new()
	root.add_child(second)
	check(second.enabled and second.folder == output and second.fps == 25 and second.height == 1080 and not second.sound and not second.hud,
		"Video settings survive reload")
	second.free()
	video.height = 720
	video.hud = true
	video.sound = true
	check(not game.video_results.visible, "No clip section is shown before a recording")

	game.setup_panel.show_piste_exercise("free_ride")
	game.setup_panel.exercise_page.begin()
	var tone := _test_tone()
	root.add_child(tone)
	tone.play()
	check(game._video_can_start(), "Free training exposes the recorder")
	await process_frame
	key(KEY_F3, true)
	await process_frame
	if not await wait_active(video):
		print("VIDEO_F3_DEBUG ", [video.status, game._ride_context(), game.keyboard_mapping.caption("global", "video_capture"), shell.size, root.gui_get_focus_owner()])
		check(false, "F3 starts capture through the game viewport")
		quit(1)
		return
	key(KEY_F3, true, true)
	await create_timer(0.65).timeout
	check(not video.stop_requested and game.video_controls.indicator.visible, "F3 echo does not stop capture and HUD is visible")
	key(KEY_F3, false)
	key(KEY_F3, true)
	key(KEY_F3, false)
	check(await wait_saved(video), "F3 stops and finalizes an MP4")
	var first: Dictionary = video.last_clip.duplicate()
	check(first.get("audio", false), "Godot game audio is muxed")
	tone.queue_free()

	game.ride_mapping.assign("race", "video_capture", "LEFT", "press")
	var edge := {"source_button": "LEFT", "pressed": true}
	game._ride_raw_button(edge, false)
	check(await wait_active(video), "Ride raw press starts capture")
	game._ride_raw_button(edge, false)
	await create_timer(0.55).timeout
	check(not video.stop_requested, "Held Ride button does not retrigger capture")
	edge.pressed = false
	game._ride_raw_button(edge, false)
	edge.pressed = true
	game._ride_raw_button(edge, false)
	edge.pressed = false
	game._ride_raw_button(edge, false)
	check(await wait_saved(video), "Second Ride press finalizes capture")
	var session: String = game.video_group
	check(video.clips.get(session, []).size() == 2 and first.get("path") != video.last_clip.get("path"),
		"Both recordings survive with distinct filenames")
	game.setup_panel.exercise_page.finish("MAIN_STOPPED_MANUALLY")
	check(game.video_training_results.visible and game.video_training_results.rows.get_child_count() == 8,
		"Training results show both clips and their actions")
	print("VIDEO_FUNCTIONAL_CLIPS ", JSON.stringify(video.clips.get(session, [])))
	await check_open_actions(game.video_training_results, first.get("path", ""))
	var result_list: Control = game.video_training_results
	game.setup_panel.show_training_history()
	check(not result_list.visible, "A different training history view clears the previous session's clips")
	check(AudioServer.get_bus_effect_count(0) == 0, "Audio effects are removed after sequential recordings")
	await check_race_results(game)
	shell.free()
	await process_frame
	await check_failures(output)

	if OS.get_environment("VELO_VIDEO_SKIP_LIMIT") != "1":
		var viewport := SubViewport.new()
		viewport.size = Vector2i(1280, 720)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var color := ColorRect.new()
		color.size = Vector2(1280, 720)
		color.color = Color("234899")
		viewport.add_child(color)
		var recorder := Capture.new()
		root.add_child(recorder)
		recorder.folder = output
		recorder.fps = 25
		recorder.hud = true # The limit fixture renders a 2D color swatch.
		recorder.sound = false
		recorder.start(viewport, "limit", "Test", "Limit")
		check(await wait_active(recorder), "Limit fixture starts recording")
		var began := recorder.started
		while recorder.busy() and not recorder.stop_requested and Time.get_ticks_msec() - began < 63000:
			await process_frame
		check(recorder.automatic, "Real elapsed time stops capture automatically")
		check(await wait_saved(recorder) and recorder.last_clip.get("duration", -1.0) == 60.0, "Auto-stop produces a 60-second MP4")
		print("VIDEO_LIMIT_CLIP ", JSON.stringify(recorder.last_clip))
		recorder.free()
		viewport.free()

	print("VIDEO_FUNCTIONAL_FAILURES ", failures.size())
	quit(0 if failures.is_empty() else 1)

func _test_tone() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 44100
	var pcm := PackedByteArray()
	pcm.resize(4410 * 2)
	for sample in 4410:
		pcm.encode_s16(sample * 2, int(15000.0 * sin(TAU * sample * 440.0 / 44100.0)))
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = 4410
	player.stream = stream
	return player


func check_race_results(game: Node) -> void:
	var menu = game.setup_panel
	var page = menu.tournament_page
	page.manager.store.folder = "user://omnium_video_test_" + str(Time.get_ticks_usec())
	page.manager.state = {"version": 1, "active": {}, "archive": []}
	var catalog := Catalog.new()
	check(catalog.load_catalog(), "Omnium catalog loads")
	var rng := RandomNumberGenerator.new()
	rng.seed = 30
	var riders := catalog.generate(page.player(), 8, "mixed", rng)
	check(page.manager.create(riders, "women", 95, int(Time.get_unix_time_from_system())), "Omnium fixture starts")
	menu.show_omnium_details()
	menu.start_omnium_scratch()
	check(game.omnium_race.enabled(), "Omnium scratch is active")
	game.broadcast_intro.finish()
	game._begin_riding()
	game._finish_neutral_start()
	var video = game.video
	video.hud = false
	video.sound = false
	game._toggle_video()
	check(await wait_active(video), "Game-only capture starts")
	await create_timer(0.5).timeout
	game.get_node("GameSettings").toggle_menu()
	check(video.stop_requested, "Opening settings finalizes an active recording")
	check(await wait_saved(video), "Clip through alternate camera is saved")
	game.get_node("GameSettings").toggle_menu()

	var omnium_group: String = game.video_group
	game._toggle_video()
	check(await wait_active(video), "Second recording starts in the same race")
	await create_timer(0.35).timeout
	game._pause_race()
	check(video.stop_requested and await wait_saved(video), "Pausing finalizes an active recording")
	game._resume_race()
	check(video.clips.get(omnium_group, []).size() == 2, "Same race retains both clips")
	for i in 8:
		game.finish_times[i] = 100.0 + i
	game.finished = true
	game.omnium_race.sample(game)
	await process_frame
	await process_frame
	check(game.finish_overlay.visible and game.video_results.visible, "Race result includes the stored clip")
	game._continue_omnium()
	menu.start_omnium_tempo()
	check(game.video_group == omnium_group, "Next discipline shares the previous clip group")
	game.broadcast_intro.finish()
	game._begin_riding()
	game._finish_neutral_start()
	await process_frame
	click(game.video_controls.button)
	check(await wait_active(video), "HUD button starts recording in the next omnium discipline")
	await create_timer(0.5).timeout
	game.leave_race_with_videos()
	check(await wait_saved(video), "Early race exit finalizes the clip")
	check(game.exit_menu.video_results.visible and game.exit_menu.video_results.rows.get_child_count() == 12,
		"Early race exit still lists all three omnium clips")
	print("VIDEO_OMNIUM_CLIPS ", JSON.stringify(video.clips.get(omnium_group, [])))


func check_open_actions(results: PanelContainer, path: String) -> void:
	var trace := OS.get_environment("VELO_VIDEO_OPEN_TRACE")
	if trace.is_empty() or path.is_empty(): return
	var actions: HBoxContainer = results.rows.get_child(2)
	actions.get_child(0).pressed.emit()
	var deadline := Time.get_ticks_msec() + 2000
	while not FileAccess.file_exists(trace) and Time.get_ticks_msec() < deadline:
		await process_frame
	check(FileAccess.get_file_as_string(trace).strip_edges() == path, "Video button passes the full file path to the OS")
	DirAccess.remove_absolute(trace)
	actions.get_child(1).pressed.emit()
	deadline = Time.get_ticks_msec() + 2000
	while not FileAccess.file_exists(trace) and Time.get_ticks_msec() < deadline:
		await process_frame
	check(FileAccess.get_file_as_string(trace).strip_edges() == path.get_base_dir(), "Folder button passes the containing directory to the OS")

func check_failures(output: String) -> void:
	var recorder := Capture.new()
	root.add_child(recorder)
	recorder.folder = "relative/path"
	recorder.start(root, "bad-folder", "Test", "Error")
	check(not await wait_saved(recorder) and recorder.last_error == "VIDEO_ERROR_FOLDER", "Invalid folder fails gracefully")
	if OS.get_name() == "Linux" and OS.has_feature("editor"):
		var previous_path := OS.get_environment("PATH")
		OS.set_environment("PATH", "")
		if Encoder.executable().is_empty():
			recorder.folder = output
			recorder.start(root, "missing-encoder", "Test", "Error")
			var saved := await wait_saved(recorder)
			check(not saved and recorder.last_error == "VIDEO_ERROR_ENCODER", "Missing encoder fails gracefully")
		OS.set_environment("PATH", previous_path)
	check(recorder.target == null and recorder.worker == null and recorder.thread == null, "Failure clears the render and worker state")
	recorder.free()
