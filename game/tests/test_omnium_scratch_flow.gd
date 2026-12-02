extends SceneTree
const Catalog := preload("res://omnium/omnium_catalog.gd")
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass

func _initialize() -> void: run.call_deferred()
func run() -> void:
	var game := Game.new(); root.add_child(game)
	game.set_physics_process(false)
	var menu = game.setup_panel
	var page = menu.tournament_page
	page.manager.store.folder = "user://omnium_flow_test_" + str(Time.get_ticks_usec())
	page.manager.state = {"version":1,"active":{},"archive":[]}
	assert(page.draft.catalog.load_catalog())
	for category in ["men", "women", "mixed"]:
		page.generate(category)
		assert(page.draft.riders.size() == 16 and page.draft.opponent_count() == 15)
	page.editing = false
	var catalog := Catalog.new(); assert(catalog.load_catalog())
	var human: Dictionary = page.player()
	human.country = "netherlands"
	human.erase("jersey")
	human.erase("morphs")
	human.erase("category")
	var avatar := game.get_player_appearance_base()
	avatar.country_kit = "portugal"
	avatar.bike_frame_color = "#23824e"
	assert(game.player_appearance.save_profile(avatar) == OK)
	var belgian: Dictionary = catalog.candidates([human], "women").filter(func(entry: Dictionary) -> bool: return entry.country == "belgium" and int(entry.slot) >= 100 and not entry.jersey.has("helmet_png"))[0]
	var riders: Array[Dictionary] = [human, belgian]
	while riders.size() < 8:
		var available: Array = catalog.candidates(riders).filter(func(entry: Dictionary) -> bool: return int(entry.slot) >= 100 and not entry.jersey.has("helmet_png"))
		assert(not available.is_empty())
		riders.append(available[0])
	riders[1].erase("outfit_version")
	riders[1].jersey.erase("country_kit")
	var helmet := "res://assets/riders/national_kits/belgium/helmet.png"
	assert(game.player_appearance.resolve({}, "", "belgium").helmet_png == helmet)
	assert(page.manager.create(riders, "women", 95, int(Time.get_unix_time_from_system())))
	menu.show_omnium_details()
	await process_frame
	menu.start_omnium_scratch()
	assert(game.omnium_race.enabled())
	assert(game.race_mode == 0 and game.race_laps == 40 and game.rider_count == 8)
	assert(game.ai_difficulty == 95)
	assert(game.start_state == "INTRO")
	game.omnium_race.update_hud(game)
	assert(game.omnium_race.hud.rows.get_child_count() == 9)
	await process_frame
	assert(not menu.visible)
	assert(game.bikes[1].get_child(0).female)
	assert(game.bikes[0].get_child(0).country_kit == "portugal")
	var saved_player: Dictionary = page.manager.state.active.riders[0].duplicate(true)
	assert(saved_player.country == "netherlands" and saved_player.jersey.country_kit == "portugal")
	assert(saved_player.jersey.bike_frame_color == "#23824e")
	avatar.name = "Changed after tournament start"
	avatar.country_kit = "france"
	avatar.bike_frame_color = "#1d65b0"
	assert(game.player_appearance.save_profile(avatar) == OK)
	game.apply_player_appearance()
	assert(game.bikes[0].get_child(0).country_kit == "portugal")
	assert(game._active_player_name() == saved_player.name)
	check_national_helmets(game, riders)
	for i in range(8): assert(game.rider_identities[i].id == riders[i].id)
	game._reset()
	await process_frame
	assert(not game.omnium_race.enabled())
	assert(menu.visible and menu.page == 7 and page.opened)
	assert(page.manager.state.active.results.is_empty() and page.manager.state.active.attempt.is_empty())
	assert(int(page.manager.state.active.started) > 0)
	# Reload the saved roster without helmet fields and retry within the deadline.
	assert(page.manager.load_session(int(Time.get_unix_time_from_system())))
	menu.start_omnium_scratch()
	assert(game.omnium_race.enabled() and game.race_laps == 40)
	assert(game.bikes[0].get_child(0).country_kit == "portugal")
	assert(page.manager.state.active.riders[0] == JSON.parse_string(JSON.stringify(saved_player)))
	assert(game.rider_kits[0].bike_frame_color == "#23824e")
	check_national_helmets(game, riders)
	game._finish_neutral_start()
	for i in range(8): game.finish_times[i] = 100 + i
	game.omnium_race.sample(game)
	assert(game.omnium_race.committed)
	game._reset()
	await process_frame
	assert(menu.page == 7 and page.opened)
	assert(page.manager.state.active.results.size() == 1)
	for suffix in ["state.json", "state.json.bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(page.manager.store.folder.path_join(suffix)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(page.manager.store.folder))
	await process_frame
	game.queue_free(); await process_frame
	print("PASS omnium scratch flow: direct start, fixed settings/IDs, abort, return to details and retry")
	quit()

func check_national_helmets(game: Game, riders: Array[Dictionary]) -> void:
	for i in range(1, riders.size()):
		var helmet_path := "res://assets/riders/national_kits/%s/helmet.png" % riders[i].country
		assert(game.bikes[i].get_child(0).helmet_png == helmet_path, "Incorrect helmet for " + String(riders[i].id))
