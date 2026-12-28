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

func test_episode(id: String, show: String, days_ago: int) -> Dictionary:
	var day := Time.get_date_dict_from_unix_time(int(Time.get_unix_time_from_system()) - days_ago * 86400)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return {"id": id.sha256_text(), "title": id, "show": show, "pubDate": "%d %s %d 12:00:00 +0000" % [day.day, months[day.month - 1], day.year], "duration": 120, "language": "nl", "url": "https://example.test/episode.mp3"}

## Issue #125: the loading track covers the page until it is ready, or shows its error.
func check_first_opening(menu, radio) -> void:
	radio.radio.library.clear()
	radio.radio.directory.clear()
	radio.radio.feeds.assign(["http://127.0.0.1:9/unreachable"])
	radio.first_open = true
	menu.show_radio()
	check(radio.loading.is_visible_in_tree() and not radio.scroll.visible, "The loading track shows at once")
	check(radio.back_button.is_visible_in_tree(), "Back stays available while the Radio loads")
	var track: Control = radio.loading.find_children("*", "Control", true, false).filter(func(node): return node.has_method("advance"))[0]
	var before: float = track.distance
	await settle()
	check(track.distance != before, "The rider keeps moving")
	var deadline := Time.get_ticks_msec() + 30000
	while radio.loading.visible and Time.get_ticks_msec() < deadline: await process_frame
	check(not radio.loading.visible and radio.scroll.visible, "The overlay goes when loading fails")
	check(not radio.radio.refreshing and radio.state_label.text == tr("RADIO_FEED_ERROR"), "The page then shows the error")
	radio.radio.feeds.assign([radio.radio.Feed.WIELERPRAAT])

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
	# Model a followed show, an editorial pick that is not followed, an older
	# episode, an episode already started, and a duplicate across two feeds.
	radio.radio.library.clear()
	radio.radio.progress.clear()
	radio.radio.favourites.clear()
	var fresh := test_episode("fresh", "She Rides", 1)
	var started := test_episode("started", "She Rides", 1)
	for episode in [fresh, fresh.duplicate(), started, test_episode("old", "She Rides", 9), test_episode("curated", "La Koers", 1), test_episode("other", "Other Podcast", 2)]:
		radio.radio.library.append(episode)
	radio.radio.progress[started.id] = {"position": 30.0, "duration": 120.0, "completed": false}
	radio.radio.library_changed.emit()
	check(not menu.radio_tile_badge.visible, "Hide new badge without personal favourites")
	radio.radio.toggle_show_favourite("she rides")
	check(menu.radio_tile_badge.visible and menu.radio_tile_badge.text == (tr("RADIO_NEW_COUNT") % 1).to_upper(), "Count only new, unique and unstarted episodes of followed shows")
	radio.radio.toggle_show_favourite("La Koers")
	check(menu.radio_tile_badge.text == (tr("RADIO_NEW_COUNT") % 2).to_upper(), "Following another show immediately updates the badge")
	radio.radio.toggle_show_favourite("La Koers")
	radio.radio.toggle_show_favourite("She Rides")
	check(not menu.radio_tile_badge.visible, "Unfollowing removes the count and hides an empty badge")
	radio.radio.library.clear()
	radio.radio.progress.clear()
	radio.radio.library_changed.emit()
	# Issue #125: the header has no headphone button, and no empty place where it was.
	var cloud := menu.find_child("AccountCloudStatus", true, false) as Control
	check(menu.find_child("RadioShortcut", true, false) == null, "No Radio button in the header")
	var header: Array = cloud.get_parent().get_children()
	check(header[header.find(cloud) + 1] is Control and not header[header.find(cloud) + 1] is Button
		and is_equal_approx(header[header.find(cloud) + 1].position.x - cloud.position.x - cloud.size.x, 22.0), "The trainer status follows the cloud directly")
	menu.radio_tile.pressed.emit()
	await settle()
	check(menu.page == menu.RADIO_PAGE and radio.is_visible_in_tree() and not menu.hub_page.visible, "Radio tile opens standalone page")
	check(root.gui_get_focus_owner() == radio.back_button, "Radio opens with focused back button")
	# The selected and hovered-selected check button must remain legible on
	# its pale fill, including when a remote preference updates the UI.
	radio.radio.set_continuous(true)
	radio._update_player()
	check(radio.continuous.button_pressed, "Continuous preference reflected in the player")
	for state in ["pressed", "hover_pressed"]:
		var fill: StyleBoxFlat = radio.continuous.get_theme_stylebox(state)
		var ink: Color = radio.continuous.get_theme_color("font_" + state + "_color")
		var contrast := (fill.bg_color.srgb_to_linear().get_luminance() + 0.05) / (ink.srgb_to_linear().get_luminance() + 0.05)
		check(contrast >= 4.5, "Continuous playback text contrasts in " + state)
	radio.radio.set_continuous(false)
	radio._update_player()
	check(not radio.continuous.button_pressed and radio.continuous.get_theme_color("font_color").get_luminance() > 0.6, "Unselected continuous playback text remains visible on navy")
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
	await check_first_opening(menu, radio)
	menu.hide()
	await settle()
	# Playback now continues in races and trainings: the radio bar (radio_dock.gd) takes over.
	check(not radio.is_visible_in_tree() and menu.radio_dock != null, "Radio page hidden when leaving setup; the radio bar stays available")
	game.queue_free()
	await settle()
	print("RADIO_NAVIGATION failures=", failures)
	quit(1 if failures else 0)
