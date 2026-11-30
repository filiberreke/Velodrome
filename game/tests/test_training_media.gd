extends SceneTree
## Exercise the training presentation using the real loopback trainer protocol.

class Game extends "res://main.gd":
	var port := 0
	func _bind_bridge(_port: int = UDP_PORT) -> Error:
		return super._bind_bridge(port)

var failures := 0
var browser_reports := 0
var browser_submissions := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("Expected telemetry port and trainer command port")
		quit(1)
		return
	var native := "--native" in args
	var game := Game.new()
	game.port = int(args[0])
	root.add_child(game)
	var menu = game.setup_panel
	var page = menu.workout_play_page
	var hud = menu.ftp_ramp_hud
	var media = hud.media
	page.trainer.port = int(args[1])
	menu.ftp_page.trainer.port = int(args[1])

	for i in range(250):
		await create_timer(0.02).timeout
		if page.live(game._now_s()): break
	check(page.live(game._now_s()), "Trainer telemetry reached the workout")
	page.load_workout({"id": "media-test", "name": "Media test",
		"blocks": [{"kind": "SteadyState", "duration": 180, "power_low": 0.65,
			"power_high": 0.65, "events": []}]})
	menu._show_section(14, "Workout", page)
	page.begin()
	for i in range(250):
		await create_timer(0.02).timeout
		if page.test.phase == "ERG": break
	check(page.test.phase == "ERG" and page.trainer.owned, "Trainer confirmed the workout target over UDP")
	if failures > 0:
		print("Workout phase: ", page.test.phase, " / ", page.result.text)
		quit(1)
		return

	var environment = game.training_environment
	var original_mode: Node.ProcessMode = game.arena.process_mode
	var original_3d := root.disable_3d
	var original_animator: Node = game.bikes[0].get_child(0).animator
	var original_subviewport: int = game.finish_photo_viewport.render_target_update_mode
	var stop: Button = hud.stop_test
	if native:
		check(media.available and not media.toggle_button.disabled, "CEF is available in the training HUD")
		if failures > 0:
			quit(1)
			return

	var expanded_browser_height := 0.0
	var expanded_area_height := 0.0
	for cycle in range(2):
		var player: Control
		if native:
			media.toggle_button.pressed.emit()
			player = media.browser
			player.ipc_message.connect(_browser_report, CONNECT_DEFERRED)
			var test_document := """
				<form><input aria-label="Search"
					style="position:fixed;inset:0;width:100%;height:100%"></form>
				<script>
					document.querySelector('form').addEventListener('submit', event => {
						event.preventDefault();
						window.sendIpcMessage('media-test-submitted:' + document.querySelector('input').value);
						const audio = new AudioContext();
						const tone = audio.createOscillator();
						tone.connect(audio.destination);
						tone.start();
						tone.stop(audio.currentTime + 2);
					});
					window.sendIpcMessage('media-test-ready');
				</script>
			"""
			player.set("url", "data:text/html," + test_document.uri_encode())
			if cycle == 0:
				check(hud.profile_graph.is_visible_in_tree(), "The graph starts expanded")
				expanded_browser_height = player.size.y
				expanded_area_height = media.browser_area.size.y
			else:
				check(not hud.profile_graph.is_visible_in_tree(), "Media remembers the graph setting during the workout")
				media.graph_toggle_button.pressed.emit()
				check(hud.profile_graph.is_visible_in_tree() and is_equal_approx(player.size.y, expanded_browser_height),
					"Expanding the graph restores the original player height")
			media.graph_toggle_button.pressed.emit()
		else:
			media.mode_changed.emit(true)
		var bike_position: Vector3 = game.bikes[0].position
		var distance: float = environment.distance
		var elapsed: float = page.test.elapsed
		var sample_count: int = page.activity_samples.size()
		var target: int = page.test.target(page.now_s())
		await create_timer(2.4).timeout
		var stop_rect := stop.get_global_rect()
		var dial_rect: Rect2 = hud.ramp_dial.get_global_rect()
		check(is_equal_approx(stop_rect.position.x, dial_rect.position.x) and stop_rect.position.y >= dial_rect.end.y,
			"The stop button is below the dial in the left column")
		if native:
			check(browser_reports == cycle + 1, "The CEF browser rendered a local test document")
			check(not media.toolbar.get_global_rect().intersects(game.bridge_devices.open_button.get_global_rect()),
				"The media toolbar leaves the trainer connection button accessible")
			check(not hud.profile_graph.is_visible_in_tree() and player == media.browser
				and player.size.y > expanded_browser_height and media.browser_area.size.y > expanded_area_height,
				"Collapsing the graph enlarges the same CEF control")
			check(media.graph_toggle_button.is_visible_in_tree() and not media.graph_toggle_button.get_global_rect().intersects(media.browser_area.get_global_rect()),
				"The expand button remains accessible below the player")
			var player_rect: Rect2 = media.browser_area.get_global_rect()
			check(is_equal_approx(player_rect.end.x, hud.get_global_rect().end.x - 32.0) and not player_rect.intersects(stop_rect),
				"The player extends to the right margin without covering the stop button")
		check(root.disable_3d and game.arena.process_mode == Node.PROCESS_MODE_DISABLED,
			"3D rendering and stadium processing are disabled in media mode")
		check(not original_animator.can_process() and game.bikes[0].position == bike_position,
			"Rider animation and poses are suspended")
		check(game.finish_photo_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"Auxiliary 3D viewport is suspended")
		check(page.test.running() and page.test.elapsed > elapsed and page.trainer.owned
			and page.trainer.state.get("confirmed_target_w") == target,
			"The same workout and trainer lease advance in media mode")
		check(page.activity_samples.size() > sample_count and environment.distance > distance,
			"Activity samples and training distance advance in media mode")
		check(hud.profile_graph.elapsed > elapsed and not hud.profile_graph.samples.is_empty() and stop.is_visible_in_tree(),
			"The workout graph continues to update and the stop button stays visible")

		if cycle == 0:
			if native:
				await _check_browser_input_and_audio(player, media, page)
				media.toggle_button.pressed.emit()
				check(not media.audio_player.playing, "Returning to the track stops browser audio")
			else:
				media.mode_changed.emit(false)
			await create_timer(0.2).timeout
			check(root.disable_3d == original_3d and game.arena.process_mode == original_mode
				and original_animator.can_process() and game.bikes[0].position != bike_position,
				"Returning to the track restores rendering and animation")
			check(page.test.running() and page.trainer.owned, "Returning to the track keeps the active workout")
			check(hud.profile_graph.is_visible_in_tree(), "The track always shows the workout graph")

	if not native:
		media.mode_changed.emit(false)
	stop.pressed.emit()
	for i in range(200):
		await create_timer(0.02).timeout
		if page.release_complete(): break
	check(root.disable_3d == original_3d and not media.active and not environment.active and page.release_complete(),
		"Stopping the workout releases the trainer and exits media mode")
	check(media.graph_expanded and hud.graph_panel.visible, "A new workout starts with the graph expanded")
	check(game.finish_photo_viewport.render_target_update_mode == original_subviewport,
		"Auxiliary viewport settings are restored")
	if not page.activity_virtual:
		var path: String = root.get_node("ActivityUploads").store.path(str(page.selected_activity.get("id", "")), "fit")
		var fit := FileAccess.get_file_as_bytes(path)
		check(fit.size() > 16 and fit.slice(8, 12).get_string_from_ascii() == ".FIT",
			"Original workout recorder produced a FIT file")

	if native:
		var ftp = menu.ftp_page
		menu.show_ftp()
		ftp.begin()
		await create_timer(0.1).timeout
		media.toggle_button.pressed.emit()
		check(media.active and hud.ftp_panel.is_visible_in_tree() and hud.step_panel.is_visible_in_tree() and
			media.browser_area.get_global_rect().end.x < hud.ftp_panel.get_global_rect().position.x,
			"An FTP test reserves space for the metrics and step panels beside the player")
		ftp.leave()

	print("VIRTUAL_BRIDGE_OK" if failures == 0 else "TRAINING_MEDIA_FAILED: %d" % failures)
	quit(0 if failures == 0 else 1)


func _browser_report(message: String) -> void:
	if message == "media-test-ready":
		browser_reports += 1
	elif message == "media-test-submitted:v":
		browser_submissions += 1


func _check_browser_input_and_audio(player: Control, media: Control, page: Control) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = player.get_global_transform_with_canvas() * (player.size / 2.0)
		click.pressed = pressed
		root.push_input(click, true)
	for i in range(50):
		if root.gui_get_focus_owner() is LineEdit:
			break
		await create_timer(0.02).timeout
	check(root.gui_get_focus_owner() is LineEdit and player.is_ancestor_of(root.gui_get_focus_owner()),
		"The webpage search field has focus through CEF's text input control")
	for keycode in [KEY_V, KEY_ENTER]:
		for pressed in [true, false]:
			var event := InputEventKey.new()
			event.keycode = keycode
			event.pressed = pressed
			event.unicode = 118 if keycode == KEY_V else 13
			root.push_input(event, true)
		await create_timer(0.1).timeout
	var heard_audio := false
	for i in range(100):
		if media.audio_player.playing and AudioServer.get_bus_peak_volume_left_db(0, 0) > -30.0:
			heard_audio = true
			break
		await create_timer(0.02).timeout
	check(browser_submissions == 1, "Enter submits the typed webpage query once")
	check(page.test.running() and page.trainer.owned, "Enter in the browser leaves the workout and trainer lease active")
	check(heard_audio, "Browser audio reaches the Godot output bus")
