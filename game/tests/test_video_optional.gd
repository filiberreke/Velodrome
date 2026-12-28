extends SceneTree
## Issue #125, items 6 and 7: video capture is optional and remembers its settings.
## Runs headless; test_video_capture.gd records real clips.
const Capture := preload("res://video/video_capture.gd")
const Storage := preload("res://player_storage.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

func reloaded() -> Node:
	var capture := Capture.new()
	root.add_child(capture)
	return capture

func settle() -> void:
	for i in 3: await process_frame

func run() -> void:
	root.size = Vector2i(1920, 1080)
	# A file of an earlier version, kept per player and without the new switch.
	var old := ConfigFile.new()
	old.set_value("video", "fps", 25)
	old.set_value("video", "height", 1080)
	old.set_value("video", "folder", "/tmp/clips")
	DirAccess.remove_absolute(Capture.settings_path())
	Storage.activate("local", Storage.create_local("Video test"))
	old.save(preload("res://config_paths.gd").user_path(Capture.SETTINGS))
	var migrated := reloaded()
	check(migrated.fps == 25 and migrated.height == 1080 and migrated.folder == "/tmp/clips", "Settings of an earlier version are kept")
	check(not migrated.enabled, "Video capture starts switched off")
	migrated.free()

	var window: Node = preload("res://game_window.tscn").instantiate()
	root.add_child(window)
	var game = window.game
	await settle()
	game.bridge_devices.close_page()
	var settings = game.get_node("GameSettings")
	var page = settings.video_settings
	var row: Control = game.video_controls.hud_row
	game.setup_panel.show_piste_exercise("free_ride")
	game.setup_panel.exercise_page.begin()
	await settle()
	check(not game._video_can_start() and not row.is_visible_in_tree(), "No Record button before it is switched on")
	game._toggle_video()
	check(not game.video.busy(), "The shortcut does nothing either")
	var training_hud: Control = hud()
	check(training_hud != null, "The training HUD is on screen")
	game.setup_panel.exercise_page.finish("MAIN_STOPPED_MANUALLY")
	await settle()

	# In a race the row is: devices, settings, (Record,) exit.
	game.setup_panel.select_mode(0)
	game._confirm_start()
	game.broadcast_intro.finish()
	game.start_state = "RACING"
	game.running = true
	game._update_hud()
	await settle()
	var gear: Button = settings.open_button
	var bridge: Button = game.bridge_devices.open_button
	check(not row.visible and is_equal_approx(gear.offset_right, -68.0), "Settings takes the place of Record")
	check(is_equal_approx(gear.offset_left - bridge.offset_right, 15.0), "The other buttons close up too")

	settings.toggle_menu()
	page.refresh()
	check(not page.options.visible and page.enable_button.text == "VIDEO_ENABLE", "The settings start with one button to switch it on")
	page.enable_button.pressed.emit()
	check(game.video.enabled and page.options.visible and page.enable_button.text == "VIDEO_DISABLE", "One press switches it on")
	page.fps_choice.select(page.fps_choice.get_item_index(30))
	page.fps_choice.item_selected.emit(page.fps_choice.selected)
	page.sound_check.button_pressed = false
	page.save_folder.text = "relative/folder"
	page.save_folder.text_submitted.emit(page.save_folder.text)
	check(settings.save_status.text == "VIDEO_ERROR_FOLDER" and game.video.folder == "/tmp/clips", "A wrong folder is refused at once")
	settings._close_settings() # Back, without Apply and save.
	await settle()
	check(row.visible and game.video_controls.button.is_visible_in_tree(), "Record shows at once")
	check(is_equal_approx(gear.offset_right, -200.0) and gear.offset_right < row.offset_left + 1.0, "Settings makes room for Record")

	# Another start, also as another player: the settings belong to this computer.
	Storage.activate("local", Storage.create_local("Video test 2"))
	var next := reloaded()
	check(next.enabled and next.fps == 30 and next.height == 1080 and not next.sound and next.hud and next.folder == "/tmp/clips",
		"Everything is back after a restart")
	next.free()

	settings.toggle_menu()
	page.enable_button.pressed.emit()
	settings._close_settings()
	await settle()
	check(not row.visible and is_equal_approx(gear.offset_right, -68.0), "Switched off again, Record leaves no gap")
	next = reloaded()
	check(not next.enabled and next.fps == 30, "Off is remembered as well, with the other settings")
	next.free()

	# The stacks above the training graphs use rows instead of positions.
	for script in ["res://derny_hud.gd", "res://ftp_ramp_hud.gd"]:
		var stack: Control = load(script).new()
		root.add_child(stack)
		await settle()
		var probe := Control.new()
		stack.add_child(probe)
		var anchor: Control = stack.graph if "graph" in stack and stack.graph != null and script.contains("derny") else stack.workout_panel
		anchor.show()
		stack.show()
		stack.place_workout_button(probe, 1)
		var without: float = probe.offset_bottom
		row.visible = true
		stack.place_workout_button(probe, 1)
		check(is_equal_approx(without - probe.offset_bottom, 60.0), "Settings moves down one row without Record: " + script)
		row.visible = false
		stack.free()
	window.free()
	print("VIDEO_OPTIONAL failures=", failures)
	quit(1 if failures else 0)

func hud() -> Control:
	for node in get_nodes_in_group(&"race_hud_layouts"):
		if node is Control and node.is_visible_in_tree(): return node
	return null
