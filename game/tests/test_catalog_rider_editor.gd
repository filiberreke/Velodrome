extends SceneTree

const Catalog := preload("res://rider_catalog.gd")
const Store := preload("res://rider_catalog_store.gd")

class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)

func _initialize() -> void:
	run.call_deferred()

func settle() -> void:
	for frame in range(3): await process_frame

func set_text(editor: Control, field: String, value: String) -> void:
	editor.fields[field].text = value
	editor.fields[field].text_changed.emit(value)

func mouse_click(tree: Tree, row: TreeItem) -> void:
	var position := tree.get_global_transform_with_canvas() * tree.get_item_area_rect(row, 0).get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)

func run() -> void:
	assert(not FileAccess.file_exists(Store.USER_PATH), "Run with an isolated Godot user directory")
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	var store := game.rider_catalog_store
	var source := store.source_path
	assert(source.get_file() == "riders_config.example.cfg", "Use the bundled sample for this test")
	var sample_before := FileAccess.get_file_as_bytes(source)
	var player_before := game.get_player_appearance_base()
	var menu = game.setup_panel
	var page = menu.rider_database_page
	var editor = menu.rider_editor
	menu.show_rider_database()
	await settle()
	var entry: Dictionary = page.riders[0].duplicate(true)
	var section := "rider_%02d" % entry.slot
	var original := store.config
	var omnium = menu.tournament_page.draft.catalog
	assert(omnium.store == store and omnium.load_catalog())

	mouse_click(page.table, page.table.get_selected())
	await settle()
	assert(menu.page == menu.RIDER_EDITOR_PAGE and editor.preview.active)
	assert(editor.fields.name.has_focus() and editor.id_label.text.contains(entry.id))
	assert(editor.preview.rider.get_meta("rider_index") == entry.profile)
	set_text(editor, "name", "Naam in concept")
	game._ride_action("B")
	await settle()
	assert(menu.page == menu.RIDER_DATABASE_PAGE and page.table.has_focus() and not editor.preview.active)
	assert(store.config == original and page.riders[0] == entry and not FileAccess.file_exists(Store.USER_PATH))

	game._ride_action("A")
	await settle()
	assert(menu.page == menu.RIDER_EDITOR_PAGE)
	set_text(editor, "name", " ")
	editor.save()
	assert(editor.status.text == "AVATAR_NAME_REQUIRED" and menu.page == menu.RIDER_EDITOR_PAGE)
	set_text(editor, "name", "Bewerkte AI-renner")
	editor._select("category", "women")
	editor.fields.category.item_selected.emit(editor.fields.category.selected)
	assert(editor.preview.rider.female)
	editor.fields.cp_factor.value = 1.15
	editor.fields.record_1000m_s.value = 65.07
	editor.fields.arm_mass.value = 0.35
	editor._select("bike_frame_color_mode", "#1d65b0")
	editor.fields.bike_frame_color_mode.item_selected.emit(editor.fields.bike_frame_color_mode.selected)
	editor.save()
	await settle()
	assert(menu.page == menu.RIDER_DATABASE_PAGE and store.source_path == Store.USER_PATH)
	assert(FileAccess.get_file_as_bytes(source) == sample_before and game.get_player_appearance_base() == player_before)
	assert(Catalog.stable_id(store.config, section) == entry.id)
	assert(store.config.get_value(section, "name") == "Bewerkte AI-renner")
	assert(store.config.get_value(section, "skinsuit_png") == original.get_value(section, "skinsuit_png"))
	assert(store.config.get_value("rider_02", "name") == original.get_value("rider_02", "name"))
	assert(not store.config.has_section_key(section, "thigh_mass"))
	assert(omnium.entries[0] == entry and omnium.load_catalog())
	var updated: Dictionary = omnium.entries[0]
	assert(updated.name == "Bewerkte AI-renner" and updated.category == "women")
	assert(updated.jersey.bike_frame_color == "#1d65b0" and is_equal_approx(updated.morphs.ArmMass, 0.35))
	assert(is_equal_approx(updated.cp_factor, 1.15) and is_equal_approx(updated.records.record_1000m_s, 65.07))
	assert(game.available_startlist_riders().any(func(rider: Dictionary): return rider == updated))
	var restarted := Store.new()
	restarted.ensure_loaded()
	var reloaded: Dictionary = Catalog.entries(restarted.config)[0]
	assert(restarted.source_path == Store.USER_PATH and reloaded.id == updated.id and reloaded.name == updated.name)
	assert(reloaded.jersey == updated.jersey)
	assert(is_equal_approx(reloaded.cp_factor, updated.cp_factor))
	assert(is_equal_approx(reloaded.records.record_1000m_s, updated.records.record_1000m_s))

	var first_save := FileAccess.get_file_as_bytes(Store.USER_PATH)
	game._ride_action("A")
	await settle()
	set_text(editor, "name", "Tweede naam")
	editor._select("country_kit", "belgium")
	editor._select("outfit", "national")
	editor.fields.outfit.item_selected.emit(editor.fields.outfit.selected)
	editor.save()
	assert(FileAccess.get_file_as_bytes(Store.USER_PATH + ".bak") == first_save)
	assert(store.config.get_value(section, "country_kit") == "belgium" and Catalog.entries(store.config)[0].country == entry.country)
	await settle()

	game._ride_action("A")
	await settle()
	var external := ConfigFile.new()
	assert(external.load(Store.USER_PATH) == OK)
	external.set_value(section, "name", "Externe wijziging")
	assert(external.save(Store.USER_PATH) == OK)
	var external_bytes := FileAccess.get_file_as_bytes(Store.USER_PATH)
	store.ensure_loaded()
	assert(store.config.get_value(section, "name") == "Tweede naam")
	set_text(editor, "name", "Verouderd concept")
	editor.save()
	assert(editor.status.text == "RIDER_DATABASE_EDIT_CONFLICT" and menu.page == menu.RIDER_EDITOR_PAGE)
	assert(FileAccess.get_file_as_bytes(Store.USER_PATH) == external_bytes)
	editor.cancel()
	store.reload()
	page.reload()
	assert(page.riders[0].name == "Externe wijziging")
	game.free()
	print("PASS catalog rider editor: mouse and Ride, live preview, save/cancel, shared cache, backup and external edit conflict")
	quit()
