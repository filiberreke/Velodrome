extends SceneTree
const Menu := preload("res://race_menu.gd")
var failures := 0
var starts := 0
func _initialize() -> void: call_deferred("run_test")
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func settle() -> void:
	for i in range(3): await process_frame
func run_test() -> void:
	root.content_scale_size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var menu := Menu.new()
	root.add_child(menu)
	menu.start_requested.connect(func() -> void: starts += 1)
	await settle()
	check(menu.cards.size() == 12 and menu.gallery_grid.columns == 6, "Twelve disciplines fit in two rows")
	var order: Array[String] = []
	for card in menu.gallery_grid.get_children(): order.append(String(card.name))
	check(order == ["scratch", "pursuit", "team_pursuit", "points", "elimination", "madison", "keirin", "time_trial", "tempo", "flying_lap", "sprint", "flying_200"], "Sprint is appended after the existing disciplines")
	for resolution in [Vector2i(1280,720), Vector2i(1600,900), Vector2i(1920,1080), Vector2i(2560,1440)]:
		root.size = resolution
		await settle()
		var bounds := root.get_visible_rect()
		for card in menu.cards:
			check(bounds.encloses(card.get_global_rect()), "Every tile fits at %s" % resolution)
		for i in range(menu.cards.size()):
			for j in range(i + 1, menu.cards.size()): check(not menu.cards[i].get_global_rect().intersects(menu.cards[j].get_global_rect()), "Gallery cards do not overlap")
	var original_locale := TranslationServer.get_locale()
	var personal_previews := {"PERFORMANCE_TITLE":"performance_awards", "MENU_MY_RIDES":"ride_analysis"}
	menu.show_hub()
	for locale in ["en", "nl"]:
		TranslationServer.set_locale(locale)
		for resolution in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
			root.size = resolution
			await settle()
			for caption in personal_previews:
				var tile := menu.hub_page.find_child(caption, true, false) as Button
				var content: HBoxContainer = tile.get_child(0)
				var title: Label = content.get_child(0).get_child(0)
				var art: Control = content.get_child(1).get_child(0)
				check(art.kind == personal_previews[caption], "Personal tile uses the new artwork")
				check(tile.get_global_rect().grow(0.1).encloses(art.get_global_rect()), "Artwork fits at %s (%s)" % [resolution, locale])
				check(title.get_global_rect().end.x <= art.get_global_rect().position.x, "Title and artwork have separate space at %s (%s)" % [resolution, locale])
	await check_sprint_tile(menu)
	TranslationServer.set_locale(original_locale)
	menu.show_choices()
	await settle()
	for index in range(menu.MODES.size()):
		if index in menu.PLAYABLE: continue
		menu.cards[index].pressed.emit()
		await settle()
		check(menu.page == 2 and menu.start_button.disabled, "Future discipline opens an informative unavailable page")
		check(not menu.race_settings.visible and not menu.demo_settings.visible, "Future discipline hides active race inputs")
		menu.start_button.pressed.emit()
		menu.update_bridge_status(true,true,false)
		check(menu.start_button.disabled and starts == 0, "Trainer status cannot enable an unimplemented discipline")
		menu.bridge_action("B")
		check(menu.page == 1, "Bridge back works from future disciplines")
	menu.update_bridge_status(false,false,false)
	menu.records_store.path = "user://menu_theme_layout_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(menu.records_store.path))
	for i in range(10):
		menu.records_store.add({"id":"layout_%d"%i,"mode":4,"distance_m":1000,"team_size":0,"seconds":60.0+i,"player_name":"Een lange voorbeeldnaam","finished_at":1793520000.0+i,"finished_local":"01/11/2026 10:24"})
	menu.show_records()
	await settle()
	var page = menu.performance_page
	check(page.table.get_child_count() == 12, "Records show the best of ten completed performances")
	check(root.get_visible_rect().encloses(page.back_button.get_global_rect()), "Records back button fits")
	page.back_button.pressed.emit()
	check(menu.performance_hub.visible, "Records returns to My Performance")
	menu.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://menu_theme_layout_test.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://menu_theme_layout_test.json.bak"))
	print("MENU_THEME failures=", failures)
	quit(0 if failures == 0 else 1)


func check_sprint_tile(menu: Control) -> void:
	for locale in ["en", "nl"]:
		TranslationServer.set_locale(locale)
		menu.show_tournaments()
		for resolution in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
			root.size = resolution
			await settle()
			var tiles: HBoxContainer = menu.tournament_page.body.get_child(0)
			var tile: Button = tiles.get_child(1)
			var title := tile.find_child("SprintTitle", true, false) as Label
			var qualifiers := tile.find_child("QualificationCards", true, false) as HBoxContainer
			var bracket := tile.find_child("SprintBracket", true, false) as Control
			check(title.text == tr("SPRINT_TOURNAMENT"), "Localized sprint title at %s (%s)" % [resolution, locale])
			check(title.get_theme_font("font") == preload("res://menu_theme.gd").display(), "Sprint uses the Omnium display font")
			check(qualifiers.get_child_count() == 2, "Two qualification previews")
			check(bracket.rounds.map(func(round_matches): return round_matches.size()) == [4, 2, 1], "Bracket shows the path to the final")
			check(tile.get_global_rect().grow(0.1).encloses(title.get_global_rect()), "Sprint title fits at %s (%s)" % [resolution, locale])
			check(tile.get_global_rect().grow(0.1).encloses(bracket.get_global_rect()), "Sprint bracket fits at %s (%s)" % [resolution, locale])
			check(not title.get_global_rect().intersects(qualifiers.get_global_rect()), "Sprint title and qualification previews do not overlap")
	var tiles: HBoxContainer = menu.tournament_page.body.get_child(0)
	tiles.get_child(1).pressed.emit()
	check(menu.sprint_tournament_page.visible, "Sprint tile still opens the tournament")
