extends SceneTree
## Menu -> opponent selection -> actual sprint -> results -> replay.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
	func _register_performance() -> void: pass
	func _capture_demo_fit_sample() -> void: pass
	func _record_ai_performances() -> void: pass

var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func settle() -> void:
	for frame in range(3): await process_frame

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	await settle()
	var menu = game.setup_panel
	menu.show_choices()
	await settle()
	check(menu.cards.size() == 12 and menu.DISPLAY_ORDER[-2] == menu.SPRINT_INDEX, "Sprint is added after all existing race tiles")
	check(root.get_visible_rect().encloses(menu.cards[menu.SPRINT_INDEX].get_global_rect()), "Sprint tile fits the reference viewport")
	for locale in ["nl", "en"]:
		TranslationServer.set_locale(locale)
		check(menu.tr(menu.MODES[menu.SPRINT_INDEX].title) == "Sprint", "Tile title is Sprint in " + locale)
	menu.select_mode(3)
	menu.count_input.value = 16
	menu.laps_input.value = 40
	menu.select_mode(menu.SPRINT_INDEX)
	check(menu.race_settings.visible and menu.difficulty_slider.is_visible_in_tree(), "Sprint lets the player choose AI strength")
	check(not menu.count_input.visible and not menu.laps_input.visible, "Fixed field size and laps cannot be edited")
	game._confirm_start()
	check(game.start_state == "SETUP", "Sprint cannot skip opponent selection")
	menu.start_button.pressed.emit()
	await settle()
	var roster = menu.startlist_page
	check(menu.page == 5 and roster.lineup.size() == 1 and roster.can_start(), "Start list contains exactly one opponent")
	var chosen: Dictionary = roster.available_candidates()[-1].duplicate(true)
	check(roster.replace_opponent(0, chosen), "Opponent can be changed through the existing picker")
	roster.back()
	menu.show_startlist()
	check(roster.lineup[0].id == chosen.id, "Sprint remembers its chosen opponent")
	menu.update_bridge_status(false, false, true)
	check(not roster.can_start() and roster.start_button.disabled, "Unavailable bridge blocks launch")
	menu.update_bridge_status(false, false, false)
	menu.difficulty_slider.value = 85
	roster.start_button.pressed.emit()
	check(game.race_mode == game.SPRINT_MODE and game.rider_count == 2 and game.race_laps == 3, "Launch ignores the previous points race settings")
	check(game.rider_identities[1].id == chosen.id, "Selected identity reaches the race")
	check(is_equal_approx(game.x_ai.cp[1] / game.rider_forms[1], float(chosen.cp_w) * 0.85), "Scratch AI uses the chosen rider and strength")
	game.broadcast_intro.finish()
	game._begin_riding()
	check(game.start_state == "RACING", "Race starts directly without neutralisation")
	game.clock = 60.0
	game.distances.assign([game._race_length() - 0.1, game._race_length() - 0.5])
	game.speeds.fill(15.0)
	game.baseline_speed = 15.0
	game.clock += 0.1
	game._advance_race(0.1)
	game._update_compact_hud([0, 1])
	game._refresh_fullscreen_results()
	check(game.finish_heading.tr(game.finish_heading.text) == "Sprint results", "Result heading identifies the sprint")
	check(game._strava_activity_title() == "Velodrome - Sprint", "Export title identifies the sprint")
	var race_plan := [game.x_ai.launch_seconds, game.x_ai.prefers_lead, game.x_ai.reaction_seconds]
	var day_form: float = game.rider_forms[1]
	game._restart_same_race()
	check(game.race_mode == game.SPRINT_MODE and game.rider_count == 2 and game.race_laps == 3, "Replay preserves fixed sprint format")
	check(game.rider_identities[1].id == chosen.id, "Replay preserves opponent identity")
	check([game.x_ai.launch_seconds, game.x_ai.prefers_lead, game.x_ai.reaction_seconds] == race_plan and game.rider_forms[1] == day_form, "Replay preserves tactical plan and day form")
	game.broadcast_intro.finish()
	game._reset()
	menu.select_mode(3)
	check(menu.count_input.value == 16 and menu.laps_input.value == 40, "Sprint leaves other race settings intact")
	game.free()
	print("SPRINT_FLOW failures=", failures)
	quit(0 if failures == 0 else 1)
