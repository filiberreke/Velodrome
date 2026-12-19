extends SceneTree
const Appearance := preload("res://player_appearance.gd")
const Catalog := preload("res://rider_catalog.gd")
const Profile := preload("res://player_profile.gd")

class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass

func _initialize() -> void:
	run.call_deferred()

func settle() -> void:
	for frame in range(3): await process_frame

func text_field(editor: Control, key: String, value: String) -> void:
	editor.fields[key].text = value
	editor.fields[key].text_changed.emit(value)

func choose(editor: Control, key: String, id: String) -> void:
	editor._select(key, id)
	editor.fields[key].item_selected.emit(editor.fields[key].selected)

func bike_material(rider: Node, material_name: String) -> StandardMaterial3D:
	var bike: MeshInstance3D = rider.bike_mesh
	for surface in bike.mesh.get_surface_count():
		var material := bike.mesh.surface_get_material(surface)
		if material.resource_name == material_name:
			return bike.get_active_material(surface) as StandardMaterial3D
	return null

func run() -> void:
	var training_cfg := ConfigFile.new()
	training_cfg.set_value("rider", "weight_kg", 63.5)
	training_cfg.set_value("rider", "ftp_w", 240)
	training_cfg.set_value("rider", "ftp_source", "ramp_test")
	training_cfg.set_value("rider", "hr_max_bpm", 190)
	training_cfg.set_value("other", "keep", true)
	assert(training_cfg.save(preload("res://config_paths.gd").user_path(Profile.FILE_NAME)) == OK)
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	await settle()
	var menu = game.setup_panel
	assert(menu.configuration_art.size() == 2)
	for art in menu.configuration_art:
		assert(art.configuration_art.resource_path.ends_with("/belgium.webp"))
	var before := game.get_player_appearance_base()
	var disk_before := FileAccess.get_file_as_bytes(Appearance.SAVE_PATH)
	menu.configuration_tile.grab_focus()
	game._ride_action("A")
	await settle()
	assert(menu.page == menu.CONFIGURATION_PAGE and menu.my_rider_tile.has_focus())
	var database_tile: Button = menu.rider_database_tile
	assert(database_tile.is_visible_in_tree() and not database_tile.disabled)
	game._ride_action("RIGHT")
	assert(database_tile.has_focus())
	game._ride_action("A")
	await settle()
	var database = menu.rider_database_page
	var omnium_catalog := preload("res://omnium/omnium_catalog.gd").new()
	assert(omnium_catalog.load_catalog() and menu.page == menu.RIDER_DATABASE_PAGE)
	assert(database.search.has_focus() and database.riders == omnium_catalog.entries)
	var first: Dictionary = database.riders[0]
	assert(database.table.get_selected().get_text(4) == Catalog.stars_text(Catalog.strength_stars(first)))
	database.table.grab_focus()
	game._ride_action("DOWN")
	await settle()
	assert(database.details.text.contains(database.riders[1].id))
	database.search.text = first.id
	database.search.text_changed.emit(first.id)
	assert(database.table.get_root().get_child_count() == 1 and database.details.text.contains(first.id))
	database.category.select(2 if first.category == "men" else 1)
	database.category.item_selected.emit(database.category.selected)
	assert(database.table.get_root().get_child_count() == 0 and not database.details.visible)
	game._ride_action("B")
	await settle()
	assert(menu.page == menu.CONFIGURATION_PAGE and database_tile.has_focus())
	game._ride_action("LEFT")
	assert(menu.my_rider_tile.has_focus())
	game._ride_action("A")
	await settle()
	var editor = menu.avatar_editor
	assert(menu.page == menu.AVATAR_PAGE and editor.preview.active)
	assert(editor.fields.name.has_focus())
	assert(game.player_weight_kg == 63.5 and editor.fields.weight_kg.value == 63.5)
	assert(editor.fields.ftp_w.value == 240 and editor.fields.hr_max_bpm.value == 190)
	game._ride_action("A")
	assert(is_instance_valid(game.ride_navigation.keyboard))
	game._ride_action("B")
	assert(not is_instance_valid(game.ride_navigation.keyboard))

	assert(not editor.rows.hair_style.visible and editor.preview.rider.rig_scene.find_child("Bike", true, false).visible)
	assert(editor.rows.skin_color_slider.visible)
	editor.fields.skin_color_slider.grab_focus()
	game._ride_action("RIGHT")
	assert(editor.draft.skin_color == editor.SKIN_COLORS[2])
	assert(editor.preview.rider.skin_color == editor.draft.skin_color)
	text_field(editor, "skin_color", "#123")
	editor.save()
	assert(editor.status.text == "AVATAR_INVALID_SKIN_COLOR" and menu.page == menu.AVATAR_PAGE)
	text_field(editor, "skin_color", "#b98160")
	assert(editor.preview.rider.skin_color == "#b98160")
	text_field(editor, "name", "Preview rider")
	assert(editor.preview_name.text == "Preview rider")
	choose(editor, "category", "women")
	assert(editor.rows.hair_style.visible and editor.preview.rider.female)
	choose(editor, "hair_style", "short")
	text_field(editor, "hair_color", "#613720")
	assert(editor.preview.rider.get_visible_hair_style() == "short")
	choose(editor, "category", "men")
	assert(not editor.rows.hair_style.visible and not editor.preview.rider.female)
	choose(editor, "category", "women")
	assert(editor.preview.rider.get_visible_hair_style() == "short" and editor.draft.hair_color == "#613720")
	choose(editor, "outfit", "national")
	choose(editor, "country_kit", "belgium")
	assert(editor.preview.rider.helmet_png.ends_with("belgium/helmet.png"))
	choose(editor, "country", "japan")
	assert(editor.preview.rider.country_kit == "belgium")
	for art in menu.configuration_art:
		assert(art.configuration_art.resource_path.ends_with("/belgium.webp"))

	var shape: int = editor.preview.rider.body_mesh.find_blend_shape_by_name("ArmMass")
	editor.fields.arm_mass.grab_focus()
	game._ride_action("RIGHT")
	assert(editor.draft.arm_mass > 0.0)
	assert(is_equal_approx(editor.preview.rider.body_mesh.get_blend_shape_value(shape), editor.draft.arm_mass))
	var viewpoints := {}
	for button in editor.find_children("*", "Button", true, false):
		if button.text in ["SETTINGS_FRONT", "SETTINGS_REAR", "AVATAR_SIDE"]:
			button.pressed.emit()
			viewpoints[button.text] = editor.preview.camera.position
	assert(viewpoints.size() == 3 and viewpoints.SETTINGS_FRONT.z > 0.0 and viewpoints.SETTINGS_REAR.z < 0.0 and viewpoints.AVATAR_SIDE.x > 0.0)
	var initial_angle: float = editor.preview.orbit_angle
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	editor.preview._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.relative = Vector2(30, 0)
	editor.preview._gui_input(motion)
	assert(editor.preview.orbit_angle != initial_angle)

	var original_frame := bike_material(editor.preview.rider, "frame")
	editor.fields.bike_frame_color_mode.grab_focus()
	game._ride_action("RIGHT")
	game._ride_action("RIGHT")
	assert(editor.draft.bike_frame_color == "#1d65b0")
	assert(bike_material(editor.preview.rider, "frame").albedo_color.is_equal_approx(Color("#1d65b0")))
	choose(editor, "bike_frame_color_mode", "")
	assert(bike_material(editor.preview.rider, "frame") == original_frame)
	choose(editor, "bike_disc_color_mode", "custom")
	text_field(editor, "bike_disc_color", "#55")
	editor.save()
	assert(editor.status.text == "AVATAR_INVALID_BIKE_COLOR" and menu.page == menu.AVATAR_PAGE)
	text_field(editor, "bike_disc_color", "34B28A")
	assert(bike_material(editor.preview.rider, "accent").albedo_color.is_equal_approx(Color("#34b28a")))

	choose(editor, "outfit", "custom")
	text_field(editor, "skinsuit_png", "user://missing-avatar-test.png")
	editor.save()
	assert(editor.status.text == "AVATAR_INVALID_SKINSUIT" and menu.page == menu.AVATAR_PAGE)
	assert(game.get_player_appearance_base() == before and FileAccess.get_file_as_bytes(Appearance.SAVE_PATH) == disk_before)
	editor.restore_defaults()
	assert(editor.draft == Appearance.defaults() and not editor.preview.rider.female)
	assert(editor.fields.weight_kg.value == 75.0 and editor.fields.ftp_w.value == 200 and editor.fields.hr_max_bpm.value == 0)
	assert(not editor.rows.bike_disc_color.visible)
	assert(bike_material(editor.preview.rider, "frame") == bike_material(game.bikes[0].get_child(0), "frame"))
	assert(game.get_player_appearance_base() == before)
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key)
	await settle()
	assert(menu.page == menu.CONFIGURATION_PAGE and not editor.preview.active)
	assert(FileAccess.get_file_as_bytes(Appearance.SAVE_PATH) == disk_before)
	assert(new_training_values() == {"weight_kg": 63.5, "ftp_w": 240, "hr_max_bpm": 190})

	menu.show_avatar_editor()
	editor.fields.hr_max_bpm.value = 42
	editor.save()
	assert(editor.status.text == "AVATAR_INVALID_MAX_HR" and menu.page == menu.AVATAR_PAGE)
	editor.fields.hr_max_bpm.value = 0
	# A test result recorded while the editor is open remains authoritative until FTP is edited.
	assert(Profile.new().set_ftp(264, "ramp_test") == OK)
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.7, 0.3, 0.5, 0.65))
	var custom := "user://avatar-test.png"
	assert(image.save_png(custom) == OK)
	choose(editor, "outfit", "custom")
	text_field(editor, "skinsuit_png", custom)
	choose(editor, "helmet", "custom")
	text_field(editor, "helmet_png", custom)
	text_field(editor, "name", "Saved avatar")
	choose(editor, "country", "denmark")
	choose(editor, "category", "women")
	editor.fields.skin_color_slider.value = 6
	choose(editor, "bike_frame_color_mode", "#23824e")
	choose(editor, "bike_accent_color_mode", "custom")
	text_field(editor, "bike_accent_color", "#A42C67")
	choose(editor, "bike_disc_color_mode", "#efbf27")
	for field in Catalog.MORPHS: editor.fields[field].value = 0.4
	assert(editor.preview.rider.skinsuit_png == custom and editor.preview.rider.helmet_png == custom)
	await settle()
	var weight: LineEdit = editor.fields.weight_kg.get_line_edit()
	weight.grab_focus()
	weight.edit()
	weight.text = "67.5"
	editor.save()
	assert(menu.page == menu.CONFIGURATION_PAGE and not editor.preview.active)
	for art in menu.configuration_art:
		assert(art.configuration_art.resource_path.ends_with("/denmark.webp"))
	var restarted := Appearance.new()
	assert(restarted.load_preferences() == OK and restarted.profile.name == "Saved avatar")
	assert(restarted.profile.country_kit.is_empty() and restarted.profile.skinsuit_png == custom)
	assert(restarted.profile.helmet_png == custom and game.bikes[0].get_child(0).female)
	assert(restarted.profile.bike_frame_color == "#23824e")
	assert(restarted.profile.skin_color == editor.SKIN_COLORS[6] and game.bikes[0].get_child(0).skin_color == restarted.profile.skin_color)
	assert(restarted.profile.bike_accent_color == "#a42c67")
	assert(restarted.profile.bike_disc_color == "#efbf27")
	var player: Node = game.bikes[0].get_child(0)
	assert(bike_material(player, "frame").albedo_color.is_equal_approx(Color("#23824e")))
	assert(bike_material(player, "frame2").albedo_color.is_equal_approx(Color("#a42c67")))
	assert(bike_material(player, "accent").albedo_color.is_equal_approx(Color("#efbf27")))
	assert(not bike_material(game.bikes[1].get_child(0), "frame").albedo_color.is_equal_approx(Color("#23824e")))
	assert(game.player_weight_kg == 67.5)
	assert(new_training_values() == {"weight_kg": 67.5, "ftp_w": 264, "hr_max_bpm": 0})
	assert(training_cfg.load(Profile.SAVE_PATH) == OK and training_cfg.get_value("other", "keep"))
	assert(training_cfg.get_value("rider", "ftp_source") == "ramp_test")
	menu.show_avatar_editor()
	editor.fields.ftp_w.value = 277
	disk_before = FileAccess.get_file_as_bytes(Appearance.SAVE_PATH)
	editor.save()
	assert(FileAccess.get_file_as_bytes(Appearance.SAVE_PATH) == disk_before)
	assert(Profile.new().ftp() == 277)
	assert(training_cfg.load(Profile.SAVE_PATH) == OK and training_cfg.get_value("rider", "ftp_source") == "manual")
	assert(training_cfg.load(Profile.SAVE_PATH + ".bak") == OK and training_cfg.get_value("rider", "ftp_w") == 264)
	game.queue_free()
	await settle()
	print("PASS avatar editor: previews, mouse orbit, camera views, keyboard and Ride navigation, cancel, validation and persistence")
	quit()

func new_training_values() -> Dictionary:
	return Profile.new().editor_values()
