extends SceneTree
## Issue #125, items 1 to 3: the account tile logs in, the buttons share the width, and the
## rider on the loading track keeps moving while the game builds.
const ACCOUNT := "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"
const LoadingScreen := preload("res://loading_screen.gd")

class Chooser extends "res://player_startup.gd":
	var logins := 0
	func _download(_url: String, _limit: int) -> PackedByteArray:
		await get_tree().process_frame
		return PackedByteArray()
	func _continue() -> void:
		if not continue_button.disabled: logins += 1

## Stands in for the game: a long _ready, with a preview that must not render half-built.
class SlowGame extends Node:
	const STEPS := 40
	var processed_early := false
	func _ready() -> void:
		var preview := SubViewport.new()
		preview.name = "Preview"
		preview.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(preview)
		var world := Node3D.new()
		world.name = "World"
		add_child(world)
		for i in STEPS:
			OS.delay_msec(15)
			var mesh := MeshInstance3D.new()
			mesh.visible = i != 3
			world.add_child(mesh)
	func _process(_delta: float) -> void:
		if LoadingScreen.active != null: processed_early = true

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

func run() -> void:
	root.size = Vector2i(1920, 1080)
	await check_login()
	await check_loading()
	print("LOGIN_LOADING failures=", failures)
	quit(1 if failures else 0)

func check_login() -> void:
	var client := root.get_node("AccountSync")
	var storage := preload("res://player_storage.gd")
	var original: String = storage.original_root
	storage.original_root = original.path_join("login-test-" + Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(storage.original_root)
	client.config_path = storage.shared_path("test.cfg")
	client.local = ConfigFile.new()
	client.platform_available = true
	client.port = 1
	client.local.set_value("account", "did", ACCOUNT)
	client.local.set_value("account_handles", ACCOUNT, "tim.example")
	var chooser := Chooser.new()
	root.add_child(chooser)
	chooser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 3: await process_frame
	check(chooser.account_card.is_visible_in_tree() and not chooser.account_card.disabled, "The account tile is a button")
	chooser.account_card.pressed.emit()
	chooser.continue_button.pressed.emit()
	check(chooser.logins == 2, "The tile does the same as the login button")
	check(chooser.continue_button.text == "PLAYER_LOG_IN", "The main button says Log in")
	check(chooser.continue_button.alignment == HORIZONTAL_ALIGNMENT_CENTER
		and is_equal_approx(chooser.continue_button.size.x, chooser.choices.size.x), "Log in takes the full width, centred")
	var left: Button = chooser.switch_user
	var right: Button = chooser.reauthorize
	check(left.is_visible_in_tree() and right.is_visible_in_tree() and is_equal_approx(left.global_position.y, right.global_position.y),
		"Switch user and authenticate again stand side by side")
	check(absf(left.size.x - right.size.x) <= 1.0 and absf(left.size.x + right.size.x + 12.0 - chooser.account_card.size.x) <= 1.0,
		"Both take half of the width")
	check(left.icon != null and right.icon != null and left.icon != right.icon, "Each has an icon of its own")
	for button in [left, right]:
		var font: Font = button.get_theme_font("font")
		for locale in ["en", "nl"]:
			var caption: String = TranslationServer.get_translation_object(locale).get_message(button.text)
			var needed := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x + 24.0 + 10.0 + 24.0
			check(not caption.is_empty() and needed <= button.size.x, "The caption fits: " + caption)
	left.pressed.emit()
	check(chooser.handle.is_visible_in_tree() and chooser.sign_in.is_visible_in_tree() and not chooser.account_card.visible
		and not chooser.continue_button.visible, "Switching asks for another handle, without a way into the old account by mistake")
	chooser.cancel_switch.pressed.emit()
	check(chooser.account_card.visible and chooser.continue_button.visible and not chooser.handle.visible, "Cancel returns to the account")
	client.status["reauthorizing"] = true
	chooser._refresh()
	check(chooser.account_card.disabled and chooser.continue_button.disabled, "The tile waits together with the button")
	client.status.clear()
	chooser.local_mode.button_pressed = true
	chooser._mode_changed()
	check(chooser.continue_button.text == "PLAYER_CONTINUE", "A local player continues")
	chooser.free()
	client.port = 0
	client.local.clear()
	DirAccess.remove_absolute(client.config_path)
	DirAccess.remove_absolute(storage.original_root)
	storage.original_root = original

func check_loading() -> void:
	for locale in ["en", "nl"]:
		check(TranslationServer.get_translation_object(locale).get_message("PLAYER_LOADING_ARENA").begins_with("Preparing the track"),
			"The last step is in English: " + locale)
	var before := Node.new()
	root.add_child(before)
	current_scene = before
	var loading := LoadingScreen.new()
	root.add_child(loading)
	await loading.stage("PLAYER_LOADING_ARENA")
	var positions := {}
	var frames := [0]
	var count := func():
		frames[0] += 1
		positions[snappedf(loading.track.distance, 0.1)] = true
	RenderingServer.frame_post_draw.connect(count)
	var packed := PackedScene.new()
	var template := SlowGame.new()
	packed.pack(template)
	template.free()
	var game: Node = loading.open(packed)
	RenderingServer.frame_post_draw.disconnect(count)
	# 40 steps of 15 ms: a frame about every 30 ms, all within one call.
	check(frames[0] >= 10 and positions.size() >= 10, "The rider moves during the blocking step (%d frames)" % frames[0])
	check(current_scene == game and game.get_parent() == root, "The game is the current scene")
	check(game.get_node("Preview").render_target_update_mode == SubViewport.UPDATE_ONCE, "The preview still has to render once")
	var distance: float = loading.track.distance
	await process_frame
	check(is_instance_valid(loading) and loading.track.distance != distance, "The rider goes on until the menu shows")
	var deadline := Time.get_ticks_msec() + 10000
	while LoadingScreen.active != null and Time.get_ticks_msec() < deadline: await process_frame
	await process_frame
	check(LoadingScreen.active == null and not is_instance_valid(loading), "The loading screen removes itself")
	check(not is_instance_valid(before), "The login screen is gone")
	check(game.process_mode == Node.PROCESS_MODE_INHERIT and not game.processed_early, "The game starts only when it is on display")
	check(game.get_node("World").get_child(0).visible and not game.get_node("World").get_child(3).visible, "Every mesh keeps its own visibility")
	LoadingScreen.keep_alive() # Without a loading screen this does nothing.
	game.free()
