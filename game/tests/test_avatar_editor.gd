extends SceneTree
const Appearance := preload("res://player_appearance.gd")
const Catalog := preload("res://rider_catalog.gd")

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

func run() -> void:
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
	var database_tile := menu.configuration_page.find_child("MENU_RIDER_DATABASE", true, false) as Button
	assert(database_tile != null and database_tile.is_visible_in_tree() and database_tile.disabled)
	assert(database_tile.focus_mode == Control.FOCUS_NONE and database_tile.pressed.get_connections().is_empty())
	game._ride_action("A")
	await settle()
	var editor = menu.avatar_editor
	assert(menu.page == menu.AVATAR_PAGE and editor.preview.active)
	assert(editor.fields.name.has_focus())
	game._ride_action("A")
	assert(is_instance_valid(game.ride_navigation.keyboard))
	game._ride_action("B")
	assert(not is_instance_valid(game.ride_navigation.keyboard))

	assert(not editor.rows.hair_style.visible and editor.preview.rider.rig_scene.find_child("Bike", true, false).visible)
	text_field(editor, "name", "Preview rider")
	assert(editor.preview_name.text == "Preview rider")
	choose(editor, "category", "women")
	assert(editor.rows.hair_style.visible and editor.pursuit_notice.visible and editor.preview.rider.female)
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

	choose(editor, "outfit", "custom")
	text_field(editor, "skinsuit_png", "user://missing-avatar-test.png")
	editor.save()
	assert(editor.status.text == "AVATAR_INVALID_SKINSUIT" and menu.page == menu.AVATAR_PAGE)
	assert(game.get_player_appearance_base() == before and FileAccess.get_file_as_bytes(Appearance.SAVE_PATH) == disk_before)
	editor.restore_defaults()
	assert(editor.draft == Appearance.defaults() and not editor.preview.rider.female)
	assert(game.get_player_appearance_base() == before)
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key)
	await settle()
	assert(menu.page == menu.CONFIGURATION_PAGE and not editor.preview.active)
	assert(FileAccess.get_file_as_bytes(Appearance.SAVE_PATH) == disk_before)

	menu.show_avatar_editor()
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
	for field in Catalog.MORPHS: editor.fields[field].value = 0.4
	assert(editor.preview.rider.skinsuit_png == custom and editor.preview.rider.helmet_png == custom)
	editor.save()
	assert(menu.page == menu.CONFIGURATION_PAGE and not editor.preview.active)
	for art in menu.configuration_art:
		assert(art.configuration_art.resource_path.ends_with("/denmark.webp"))
	var restarted := Appearance.new()
	assert(restarted.load_preferences() == OK and restarted.profile.name == "Saved avatar")
	assert(restarted.profile.country_kit.is_empty() and restarted.profile.skinsuit_png == custom)
	assert(restarted.profile.helmet_png == custom and game.bikes[0].get_child(0).female)
	game.queue_free()
	await settle()
	print("PASS avatar editor: previews, mouse orbit, camera views, keyboard and Ride navigation, cancel, validation and persistence")
	quit()
