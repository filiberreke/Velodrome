extends SceneTree

const Catalog := preload("res://rider_catalog.gd")
const CfgImport := preload("res://rider_cfg_import.gd")
const Store := preload("res://rider_catalog_store.gd")
const CFG_PATH := "user://renners-import-test.cfg"

class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)

func _initialize() -> void:
	run.call_deferred()

func settle() -> void:
	for frame in range(3): await process_frame

func write_cfg(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	file.store_string(contents)
	file.close()

func select_row(review: Control, index: int) -> void:
	review.table_rows[index].select(0)
	review.table.item_selected.emit()

func run() -> void:
	assert(not FileAccess.file_exists(Store.USER_PATH), "Run with an isolated Godot user directory")
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	var store := game.rider_catalog_store
	var sample := Catalog.entries(store.config)[0]
	assert(store.add_rider(store.config, {"name": sample.name, "country": "japan"}).error.is_empty())
	var before := FileAccess.get_file_as_bytes(Store.USER_PATH)
	var original_count := Catalog.entries(store.config).size()
	var section := "rider_%02d" % int(sample.slot)
	var old_design: Variant = store.config.get_value(section, "jersey_design", "")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLUE)
	assert(image.save_png("user://cfg-import-helm.png") == OK)
	write_cfg(CFG_PATH, "\uFEFF; persoonlijke catalogus\r\n[player]\r\nname=\"Niet importeren\"\r\n"
		+ "[rider_01] ; met opmerking\r\nid=\"extern-id\"\r\nname=\"Nieuw; \\\"Snel\\\"\"\r\ncountry=\"GER\"\r\ncategory=\"women\"\r\nhelmet_png=\"cfg-import-helm.png\"\r\ncp_factor=1.12\r\nnote=\"negeer\"\r\n"
		+ "[rider_02]\nname=%s\ncountry=\"ITA\"\nhelmet_png=\"cfg-import-helm.png\"\ncp_factor=1.20\n" % JSON.stringify(sample.name.to_lower())
		+ "[rider_03]\nname=%s\ncountry=\"FRA\"\n" % JSON.stringify("  " + sample.name.to_upper() + "  ")
		+ "[rider_04]\nname=\"Dubbele helm\"\nhelmet_png=\"cfg-import-helm.png\"\nhelmet_png=\"cfg-import-helm.png\" ; dubbel\n"
		+ "[rider_05]\nname=\"Gebroken aanhaling\n"
		+ "[rider_06]\nname=\"Slecht land\"\ncountry=\"XYZ\"\n"
		+ "[rider_07]\nname=\"Ongeldige helm\"\nhelmet_png=\"niet-aanwezig.png\"\n"
		+ "[rider_08]\nname=\"Overgeslagen\"\n"
		+ "[rider_09]\nname=\"Andere dubbele naam\"\n"
		+ "[rider_10]\nname=\"ANDERE DUBBELE NAAM\"\n"
		+ "[catalog]\nretired_rider_ids=PackedStringArray(\"rider_999\")\n")
	var parsed := CfgImport.read(CFG_PATH)
	assert(parsed.error.is_empty() and parsed.ignored == PackedStringArray(["id", "note"]))
	assert(parsed.rows.size() == 10 and parsed.rows[0].line == 4 and parsed.rows[8].section == "rider_09")
	assert(parsed.rows[0].name == "Nieuw; \"Snel\"" and parsed.rows[0].values.helmet_png == "user://cfg-import-helm.png")
	assert(parsed.rows[3].warnings[0] == ["RIDER_IMPORT_DUPLICATE_FIELD", "helmet_png"])
	assert(parsed.rows[3].errors.is_empty() and not parsed.rows[3].values.has("helmet_png"))
	assert(parsed.rows[4].errors[0] == ["RIDER_IMPORT_MALFORMED_ROW"])
	assert(parsed.rows[5].warnings[0] == ["RIDER_IMPORT_INVALID_FIELD", "country"])
	assert(parsed.rows[6].warnings[0] == ["RIDER_IMPORT_INVALID_FIELD", "helmet_png"])
	write_cfg("user://one-rider.cfg", "[rider_01]\nname=\"Rider, Name\"\ncp_factor=1.3\ncategory=\"men\"\n")
	var single := CfgImport.read("user://one-rider.cfg")
	assert(single.rows[0].values.name == "Rider, Name" and single.rows[0].line == 1)
	write_cfg("user://invalid.cfg", "name,cp_factor,category\nRider,1.3,men\n")
	assert(CfgImport.read("user://invalid.cfg").rows.is_empty())
	write_cfg("user://bad-name.cfg", "[rider_01]\nname=\"Eén\"\nname=\"Twee\"\n"
		+ "[rider_02]\ncountry=\"FRA\"\n"
		+ "[rider_03]\nname=42\n"
		+ "[rider_04]\nname=\"Eerste\"\n[rider_04]\nname=\"Tweede\"\n"
		+ "[rider_05\nname=\"Fout\"\n"
		+ "[rider_06]\nname=\"Overige renner\"\ncp_factor=\"te hoog\"\n")
	var bad_names := CfgImport.read("user://bad-name.cfg")
	assert(bad_names.rows[0].errors[0] == ["RIDER_IMPORT_DUPLICATE_FIELD", "name"])
	assert(bad_names.rows[1].errors[0] == ["AVATAR_NAME_REQUIRED"])
	assert(bad_names.rows[2].errors[0] == ["RIDER_IMPORT_INVALID_FIELD", "name"])
	assert(bad_names.rows[3].errors[0] == ["RIDER_IMPORT_DUPLICATE_SECTION", "rider_04"])
	assert(bad_names.rows[4].errors[0] == ["RIDER_IMPORT_DUPLICATE_SECTION", "rider_04"])
	assert(bad_names.rows[5].errors[0] == ["RIDER_IMPORT_MALFORMED_ROW"])
	assert(bad_names.rows[6].errors.is_empty() and bad_names.rows[6].warnings[0] == ["RIDER_IMPORT_INVALID_FIELD", "cp_factor"])
	write_cfg("user://multiline.cfg", "[rider_01]\nname=\"Meer\n[rider_999]\nregels\"\n[rider_02]\nname=\"Tweede\"\n")
	var multiline := CfgImport.read("user://multiline.cfg")
	assert(multiline.rows.size() == 2 and multiline.rows[0].name.contains("[rider_999]"))
	var bundled := CfgImport.read("res://config/riders_config.example.cfg")
	assert(bundled.rows.size() == original_count - 1 and bundled.rows.all(func(row: Dictionary): return row.errors.is_empty()))

	var menu = game.setup_panel
	menu.show_rider_database()
	menu.rider_database_page.import_button.pressed.emit()
	await settle()
	var review = menu.rider_import_page
	assert(menu.page == menu.RIDER_IMPORT_PAGE and review.picker.visible)
	assert(review.picker.filters[0].contains("*.cfg"))
	assert(menu.page_title.tr(menu.page_title.text) == "CFG importeren")
	game._ride_action("B")
	assert(not review.picker.visible and menu.page == menu.RIDER_IMPORT_PAGE)
	review.load_file(CFG_PATH)
	await settle()
	assert(review.table.has_focus() and review.approve_button.disabled)
	assert(review.table_rows[3].is_editable(0) and not review.table_rows[4].is_editable(0))
	assert(review.select_all.visible and not review.select_all.button_pressed)
	review.select_all.grab_focus()
	game._ride_action("A")
	assert(review.select_all.button_pressed)
	assert(review.rows.all(func(row: Dictionary): return row.selected == row.errors.is_empty()))
	assert(review.approve_button.disabled and FileAccess.get_file_as_bytes(Store.USER_PATH) == before)
	select_row(review, 0)
	review.table.grab_focus()
	game._ride_action("A")
	assert(not review.select_all.button_pressed and not review.rows[0].selected)
	review.select_all.grab_focus()
	game._ride_action("A")
	assert(review.select_all.button_pressed and review.rows[0].selected)
	game._ride_action("A")
	assert(not review.select_all.button_pressed and not review.rows.any(func(row: Dictionary): return row.selected))
	review.table.grab_focus()
	select_row(review, 3)
	game._ride_action("A")
	assert(not review.approve_button.disabled and "helmet_png" in review.operations[0].cleared)
	assert(review.values_label.text.contains("helmet_png"))
	game._ride_action("A")
	select_row(review, 0)
	game._ride_action("A")
	assert(review.rows[0].selected and not review.approve_button.disabled)
	TranslationServer.set_locale("en")
	assert(review.table.get_column_title(5) == "Check" and review.rows[0].selected)
	TranslationServer.set_locale("nl")
	assert(review.table.get_column_title(5) == "Controle")
	select_row(review, 1)
	game._ride_action("A")
	assert(review.approve_button.disabled and review.resolution.item_count == 3)
	var target := 0
	for index in range(1, review.resolution.item_count):
		if review.resolution.get_item_metadata(index) == sample.id: target = index
	assert(target > 0)
	review.resolution.select(target)
	review.resolution.item_selected.emit(target)
	assert(not review.approve_button.disabled and review.operations[1].replace_id == sample.id)

	select_row(review, 2)
	game._ride_action("A")
	assert(review.approve_button.disabled)
	review.name_input.text = "Nieuw na hernoemen"
	review.name_input.text_changed.emit(review.name_input.text)
	assert(not review.approve_button.disabled and review.operations[2].replace_id.is_empty())
	select_row(review, 8)
	game._ride_action("A")
	select_row(review, 9)
	game._ride_action("A")
	assert(review.approve_button.disabled and review.table_rows[8].get_text(5) == TranslationServer.translate("RIDER_IMPORT_DUPLICATE_SELECTION"))
	review.approve()
	assert(FileAccess.get_file_as_bytes(Store.USER_PATH) == before)
	game._ride_action("A")
	assert(not review.approve_button.disabled and review.operations.size() == 4)
	assert(FileAccess.get_file_as_bytes(Store.USER_PATH) == before)
	game._ride_action("B")
	await settle()
	assert(menu.page == menu.RIDER_DATABASE_PAGE and FileAccess.get_file_as_bytes(Store.USER_PATH) == before)

	menu._show_rider_import()
	await settle()
	game._ride_action("B")
	review.load_file(CFG_PATH)
	review.rows[0].selected = true
	review.rows[1].selected = true
	review.rows[1].replace_id = sample.id
	review.rows[2].selected = true
	review.rows[2].name = "Nieuw na hernoemen"
	review.rows[3].selected = true
	review.rows[4].selected = true
	review.approve()
	await settle()
	assert(menu.page == menu.RIDER_DATABASE_PAGE and Catalog.entries(store.config).size() == original_count + 3)
	assert(FileAccess.get_file_as_bytes(Store.USER_PATH + ".bak") == before)
	assert(Catalog.stable_id(store.config, section) == sample.id)
	assert(store.config.get_value(section, "jersey_design", "") == old_design)
	var changed := Catalog.entry(store.config, sample.slot, sample.profile)
	assert(changed.jersey.helmet_png == "user://cfg-import-helm.png" and is_equal_approx(changed.cp_factor, 1.2))
	assert(Catalog.entries(store.config).any(func(rider: Dictionary): return rider.name == "Nieuw na hernoemen"))
	assert(not Catalog.entries(store.config).any(func(rider: Dictionary): return rider.name == "Overgeslagen"))
	assert(Catalog.entries(store.config).any(func(rider: Dictionary): return rider.name == "Dubbele helm" and not rider.jersey.has("helmet_png")))
	var omnium = menu.tournament_page.draft.catalog
	assert(omnium.load_catalog() and omnium.entries.size() == original_count + 3)
	var reloaded := Store.new()
	reloaded.ensure_loaded()
	assert(Catalog.entries(reloaded.config).size() == original_count + 3)

	write_cfg("user://clear-warnings.cfg", "[rider_01]\nname=%s\nhelmet_png=\"onbekend.png\"\ncp_factor=\"niet-numeriek\"\n" % JSON.stringify(changed.name))
	menu._show_rider_import()
	await settle()
	game._ride_action("B")
	review.load_file("user://clear-warnings.cfg")
	review.rows[0].selected = true
	review.rows[0].replace_id = sample.id
	review.approve()
	await settle()
	assert(menu.page == menu.RIDER_DATABASE_PAGE and Catalog.stable_id(store.config, section) == sample.id)
	assert(not store.config.has_section_key(section, "helmet_png") and not store.config.has_section_key(section, "cp_factor"))
	assert(store.config.get_value(section, "jersey_design", "") == old_design)

	menu._show_rider_import()
	await settle()
	game._ride_action("B")
	review.load_file("user://one-rider.cfg")
	review.rows[0].selected = true
	var external := FileAccess.get_file_as_string(Store.USER_PATH) + "\n; external edit\n"
	write_cfg(Store.USER_PATH, external)
	review.approve()
	assert(menu.page == menu.RIDER_IMPORT_PAGE and review.status.text == "RIDER_DATABASE_EDIT_CONFLICT")
	assert(FileAccess.get_file_as_string(Store.USER_PATH) == external)
	game.free()
	print("PASS CFG import: per-row errors, selection, name resolution, atomic save, backup and concurrent edit")
	quit()
