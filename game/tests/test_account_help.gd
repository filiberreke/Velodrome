extends SceneTree
## Login screen: the page that explains a local and an ATProto account. Also the local time
## and the tile text of the omnium, which came with it.
const Help := preload("res://account_help.gd")
const LocalTime := preload("res://local_time.gd")
class Chooser extends "res://player_startup.gd":
	func _download(_url: String, _limit: int) -> PackedByteArray:
		await get_tree().process_frame
		return PackedByteArray()
	func _continue() -> void:
		pass
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

func settle() -> void:
	for i in 4: await process_frame

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var client := root.get_node("AccountSync")
	var storage := preload("res://player_storage.gd")
	var original: String = storage.original_root
	storage.original_root = original.path_join("help-test-" + Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(storage.original_root)
	client.config_path = storage.shared_path("test.cfg")
	client.local = ConfigFile.new()
	client.platform_available = true
	client.port = 1
	var chooser := Chooser.new()
	root.add_child(chooser)
	chooser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await settle()
	for online in [false, true]:
		(chooser.online_mode if online else chooser.local_mode).button_pressed = true
		chooser._mode_changed()
		await settle()
		check(chooser.help_button.is_visible_in_tree(), "The question is there for both accounts")
	for locale in ["en", "nl"]:
		TranslationServer.set_locale(locale)
		chooser.help_button.pressed.emit()
		await settle()
		check(chooser.help_panel.is_visible_in_tree() and not chooser.panel.visible, "The help takes the place of the choices")
		check(root.gui_get_focus_owner() == chooser.help.back_button, "Back has the focus")
		check(chooser.size.y <= 1080.0 and chooser.help_panel.get_global_rect().end.y <= 1080.0 and chooser.help_panel.get_global_rect().position.y > 0.0, "It fits on the screen: " + locale)
		check(Help.website().ends_with("/nl/account-aanmaken/" if locale == "nl" else "/en/create-account/"), "The website opens in the same language")
		for label: Label in chooser.help.find_children("*", "Label", true, false):
			check(not tr(label.text).begins_with("PLAYER_HELP"), "Every text is translated: " + label.text)
		var escape := InputEventKey.new()
		escape.keycode = KEY_ESCAPE
		escape.physical_keycode = KEY_ESCAPE
		escape.pressed = true
		root.push_input(escape)
		await settle()
		check(chooser.panel.visible and not chooser.help_panel.visible and root.gui_get_focus_owner() == chooser.help_button, "Escape goes back to the choices")
	chooser._show_help(true)
	chooser.help.chosen.emit(false)
	check(chooser.panel.visible and chooser.local_mode.button_pressed and chooser.local_options.visible, "Choosing local opens the local players")
	chooser._show_help(true)
	chooser.help.chosen.emit(true)
	check(chooser.online_mode.button_pressed and chooser.online_options.visible and root.gui_get_focus_owner() == chooser.handle, "Choosing ATProto asks for the handle")
	chooser.free()
	client.port = 0
	client.local.clear()
	DirAccess.remove_absolute(client.config_path)
	DirAccess.remove_absolute(storage.original_root)
	storage.original_root = original

	var offset := int(Time.get_time_zone_from_system().bias) * 60
	var expected := Time.get_datetime_string_from_unix_time(1797762640 + offset, true).left(16)
	check(LocalTime.moment("2026-12-20T10:30:40Z") == expected and LocalTime.moment("2026-12-20T10:30:40.123Z") == expected, "Moments read in local time")
	check(LocalTime.moment("unknown") == "unknown", "An unreadable moment stays as it is")
	check(TranslationServer.get_translation_object("en").get_message("OMNIUM_TILE_NEW") == "New omnium", "The omnium tile is translated")
	print("ACCOUNT_HELP failures=", failures)
	quit(1 if failures else 0)
