extends SceneTree
## Run on a real display with VELO_VIDEO_BENCH=1 and isolated user data.
const SAMPLE_SECONDS := 5.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if OS.get_environment("VELO_VIDEO_BENCH") != "1" or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var variant := OS.get_environment("VELO_VIDEO_VARIANT")
	var config := ConfigFile.new()
	config.set_value("display", "width", 1920)
	config.set_value("display", "height", 1080)
	config.set_value("display", "fullscreen", false)
	config.set_value("arena", "simple_infield", OS.get_environment("VELO_VIDEO_SIMPLE") == "1")
	config.save(preload("res://config_paths.gd").user_path("display_settings.cfg"))
	var game: Node
	if variant == "baseline":
		game = (load("res://main.tscn") as PackedScene).instantiate()
		root.add_child(game)
	else:
		var shell = (load("res://game_window.tscn") as PackedScene).instantiate()
		root.add_child(shell)
		game = shell.game
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var venue := OS.get_environment("VELO_VIDEO_VENUE")
	var mode := int(OS.get_environment("VELO_VIDEO_MODE"))
	if not game._use_venue(venue):
		quit(3)
		return
	seed(20261208)
	if mode < 0:
		game.setup_panel.venue_id = venue
		game.setup_panel.show_piste_exercise("free_ride")
		game.setup_panel.exercise_page.begin()
	else:
		game.race_mode = mode
		game.race_laps = 50
		game.rider_count = 24
		game._configure_peloton()
		game._set_menu_visible(false)
		game._begin_riding()
		game._finish_neutral_start()
		game.camera_mode = 1
		game.watts = 300.0
	for frame in 8:
		await RenderingServer.frame_post_draw
	var recorder = game.get("video") if variant != "baseline" else null
	if recorder != null: recorder.set("enabled", true) # Optional since issue #125; ignored by older versions.
	if variant in ["720", "1080"]:
		recorder.height = int(variant)
		recorder.sound = false
		recorder.folder = OS.get_environment("VELO_VIDEO_OUTPUT")
		game._toggle_video()
		for frame in 3:
			await RenderingServer.frame_post_draw
	var times: Array[float] = []
	var started := Time.get_ticks_usec()
	var last := started
	while last - started < SAMPLE_SECONDS * 1000000.0:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	var dropped := 0
	var bytes := 0
	var error := ""
	if variant in ["720", "1080"]:
		recorder.stop()
		while recorder.busy():
			await process_frame
		dropped = recorder.last_dropped
		error = recorder.last_error
		if not recorder.last_clip.is_empty():
			var file := FileAccess.open(recorder.last_clip.path, FileAccess.READ)
			if file != null: bytes = file.get_length()
	var elapsed := (last - started) / 1000000.0
	times.sort()
	var slow_count := maxi(1, ceili(times.size() * .01))
	var slow_sum := 0.0
	for i in slow_count: slow_sum += times[-1 - i]
	print("VIDEO_BENCH ", JSON.stringify({
		"variant": variant, "venue": venue, "simple": OS.get_environment("VELO_VIDEO_SIMPLE") == "1",
		"mode": mode, "frames": times.size(), "fps": times.size() / elapsed, "low_1pct_fps": 1000.0 * slow_count / slow_sum,
		"frame_mean_ms": elapsed * 1000.0 / times.size(), "frame_max_ms": times[-1],
		"godot_static_ram_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
		"adapter": RenderingServer.get_video_adapter_name(), "output_bytes": bytes, "dropped": dropped, "error": error
	}))
	quit(0 if error.is_empty() else 4)
