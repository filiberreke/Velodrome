extends SceneTree
const Appearance = preload("res://player_appearance.gd")
const Visual = preload("res://rider_visual.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	var path := "user://test_player_appearance.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var prefs = Appearance.new(path)
	prefs.load_preferences()
	check(prefs.suit_id == "configured", "Missing preferences must inherit config")
	check(prefs.suit_options.any(func(option: Dictionary) -> bool: return option.id == "belgium"), "Belgian suit is available")
	var base := {"country_kit": "belgium", "skinsuit_png": "custom.png", "helmet_png": "custom_helmet.png", "visor": "doorzichtig"}
	check(prefs.resolve(base) == base, "Configured appearance changed")
	var fallback: Dictionary = prefs.resolve(base, "default", "default", "donker")
	check(fallback.skinsuit_png == "" and fallback.country_kit == "" and fallback.helmet_png == "", "Default colors not restored")
	check(base.skinsuit_png == "custom.png", "Base config mutated")
	check(prefs.save_choices("italy", "france", "donker") == OK, "Save failed")
	var restored = Appearance.new(path)
	restored.load_preferences()
	check(restored.suit_id == "italy" and restored.helmet_id == "france" and restored.visor_id == "donker", "Restart lost choices")
	var invalid := ConfigFile.new()
	invalid.set_value("appearance", "suit", "unknown")
	invalid.set_value("appearance", "helmet", "unknown")
	invalid.set_value("appearance", "visor", "unknown")
	invalid.save(path)
	restored.load_preferences()
	check(restored.suit_id == "configured" and restored.helmet_id == "configured" and restored.visor_id == "configured", "Invalid preference fallback failed")
	prefs.settings_path = "user://missing_directory/test.cfg"
	check(prefs.save_choices("germany", "white", "doorzichtig") != OK and prefs.suit_id == "italy", "Failed save changed active choices")
	for pursuit in [false, true]:
		var host := Node.new()
		root.add_child(host)
		var preferences := Appearance.new(path)
		var player := Visual.new()
		player.set_meta("pursuit_mode", pursuit)
		Appearance.prepare_rider(player, {"country_kit": "belgium", "visor": "doorzichtig"})
		host.add_child(player)
		var ai = Visual.new()
		ai.set_meta("pursuit_mode", pursuit)
		host.add_child(ai)
		var original_materials: Array[Material] = []
		for surface in ai.body_mesh.mesh.get_surface_count():
			original_materials.append(ai.body_mesh.get_surface_override_material(surface))
		check(player.visor == "doorzichtig", "Configured clear visor not reflected")
		check(preferences.save_choices("netherlands", "united_states", "donker") == OK, "Save failed")
		player._play_pose(2)
		player.cadence_phase = 1.4
		player.body_mesh.set_blend_shape_value(0, 0.6)
		Appearance.apply_to_rider(player, preferences.profile)
		check(player.skinsuit_png.ends_with("netherlands/skinsuit.png"), "Player suit not applied")
		check(player.helmet_png.ends_with("united_states/helmet.png") and player.visor == "donker", "Helmet/visor not applied")
		check(player.current_pose == 2 and player.cadence_phase == 1.4, "Apply reset animation")
		check(is_equal_approx(player.body_mesh.get_blend_shape_value(0), 0.6), "Apply reset morph")
		for surface in original_materials.size():
			check(ai.body_mesh.get_surface_override_material(surface) == original_materials[surface], "AI changed")
		var respawn = Visual.new()
		respawn.set_meta("pursuit_mode", pursuit)
		preferences.load_preferences()
		Appearance.prepare_rider(respawn, preferences.profile)
		host.add_child(respawn)
		check(respawn.skinsuit_png == player.skinsuit_png and respawn.helmet_png == player.helmet_png, "Respawn lost attire")
		for rider in [player, ai, respawn]:
			Appearance.apply_to_rider(rider, {})
		host.queue_free()
		await process_frame
		await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Player appearance settings: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(0 if failures == 0 else 1)
