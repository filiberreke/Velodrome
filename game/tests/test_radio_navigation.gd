extends SceneTree
# Target the real Vélodrome menu without hitting external services.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass

var failures := 0
func _initialize() -> void: call_deferred("run_test")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func settle() -> void:
	for i in range(5): await process_frame

func run_test() -> void:
	root.size = Vector2i(1920, 1080)
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	await settle()
	game.bridge_devices.close_page()
	var menu = game.setup_panel
	var radio = menu.radio_page
	radio.first_open = false
	menu.show_hub()
	await settle()
	check(menu.radio_tile.is_visible_in_tree() and menu.radio_tile.get_parent().get_child_count() == 4, "Radio tile added without removing existing personal tiles")
	var shortcut := menu.find_child("RadioShortcut", true, false) as Button
	check(shortcut != null and shortcut.is_visible_in_tree(), "Radio header shortcut")
	menu.radio_tile.pressed.emit()
	await settle()
	check(menu.page == menu.RADIO_PAGE and radio.is_visible_in_tree() and not menu.hub_page.visible, "Radio tile opens standalone page")
	check(root.gui_get_focus_owner() == radio.back_button, "Radio opens with focused back button")
	var entries := preload("res://ride_navigation.gd").controls(menu)
	check(entries.has(radio.back_button) and entries.has(radio.channels), "Radio controls are available to controller navigation")
	check(radio.get_global_rect().end.x <= root.size.x + 1.0 and radio.get_global_rect().end.y <= root.size.y + 1.0, "Radio page fits 1920x1080")
	radio.settings.show()
	await settle()
	radio.radio.feeds.append("https://example.test/" + "long-podcast-feed-".repeat(12))
	radio.radio.library.append({"id": "long-title".sha256_text(), "title": "Long podcast title ".repeat(24), "show": "A cycling podcast", "duration": 120, "language": "nl", "url": "https://example.test/episode.mp3"})
	radio._rebuild()
	radio._select(0)
	await settle()
	check(radio.get_global_rect().end.x <= root.size.x + 1.0 and radio.get_global_rect().end.y <= root.size.y + 1.0, "Long title and feed settings fit 1920x1080")
	menu.bridge_action("B")
	await settle()
	check(menu.hub_page.is_visible_in_tree() and not radio.visible, "Controller B returns to hub")
	menu.show_choices()
	await settle()
	shortcut.pressed.emit()
	await settle()
	check(radio.is_visible_in_tree() and not menu.choice_page.visible, "Header opens Radio from another menu")
	menu.hide()
	await settle()
	# Playback now continues in races and trainings: the radio bar (radio_dock.gd) takes over.
	check(not radio.is_visible_in_tree() and menu.radio_dock != null, "Radio page hidden when leaving setup; the radio bar stays available")
	game.queue_free()
	await settle()
	print("RADIO_NAVIGATION failures=", failures)
	quit(1 if failures else 0)
