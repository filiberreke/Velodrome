extends SceneTree
const Appearance := preload("res://player_appearance.gd")
const Catalog := preload("res://rider_catalog.gd")
const Profile := preload("res://player_profile.gd")
const Visual := preload("res://rider_visual.gd")
const LEGACY_PROFILE := "user://config/rider_profile.cfg"

class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	assert(not FileAccess.file_exists(Appearance.SAVE_PATH), "Run with an isolated Godot user directory")
	assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://config")) == OK)
	var old_appearance := ConfigFile.new()
	old_appearance.set_value("appearance", "suit", "italy")
	old_appearance.set_value("appearance", "helmet", "default")
	old_appearance.set_value("appearance", "visor", "doorzichtig")
	assert(old_appearance.save(Appearance.SAVE_PATH) == OK)
	var original := FileAccess.get_file_as_bytes(Appearance.SAVE_PATH)
	var old_profile := ConfigFile.new()
	old_profile.set_value("rider", "name", "Legacy profile name")
	old_profile.set_value("rider", "weight_kg", 57.5)
	old_profile.set_value("rider", "ftp_w", 240)
	old_profile.set_value("rider", "hr_max_bpm", 190)
	assert(old_profile.save(LEGACY_PROFILE) == OK)
	var original_profile := FileAccess.get_file_as_bytes(LEGACY_PROFILE)

	var appearance := Appearance.new()
	var legacy := {
		"name": "CFG name", "country": "JAP", "category": " Women ", "country_kit": "france",
		"skinsuit_png": "user://old-suit.png", "helmet_png": "user://old-helmet.png",
		"visor": "donker", "hair_style": "ponytail", "hair_color": "#713820",
		"shoulder_width": -0.5, "arm_mass": 0.62,
	}
	assert(appearance.load_preferences(legacy) == OK)
	var avatar := appearance.profile.duplicate()
	assert(avatar.name == "Legacy profile name" and avatar.country == "japan" and avatar.category == "women")
	assert(avatar.country_kit == "italy" and avatar.skinsuit_png.ends_with("italy/skinsuit.png"))
	assert(avatar.helmet_default and avatar.helmet_png.is_empty() and avatar.visor == "doorzichtig")
	assert(avatar.hair_style == "ponytail" and avatar.hair_color == "#713820")
	assert(avatar.shoulder_width == -0.5 and avatar.arm_mass == 0.62)
	assert(FileAccess.get_file_as_bytes(Appearance.SAVE_PATH + ".pre-avatar.bak") == original)
	assert(FileAccess.get_file_as_bytes(LEGACY_PROFILE) == original_profile)
	assert(Profile.new().ftp() == 240 and Profile.new().analysis_references().hr_max_bpm == 190)
	avatar.name = "New avatar name"
	assert(appearance.save_profile(avatar) == OK)
	assert(FileAccess.get_file_as_bytes(Appearance.SAVE_PATH + ".pre-avatar.bak") == original)
	assert(FileAccess.file_exists(Appearance.SAVE_PATH + ".bak"))
	var restarted := Appearance.new()
	assert(restarted.load_preferences(legacy) == OK)
	assert(restarted.profile == avatar)
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	game.pursuit_opponent_config = {"profile": 1, "name": "Test renster", "country": "belgium",
		"category": "women", "jersey": {"country_kit": "belgium", "hair_style": "short", "hair_color": "#613720"}}
	for mode in [0, 1, 2, 3, 4, 5, 7, 8, game.FLYING_LAP_MODE]:
		game.race_mode = mode
		game.rider_count = 6 if mode == 3 else 8
		game.race_laps = 40
		game._configure_peloton()
		var player = game.bikes[0].get_child(0)
		assert(game._rider_name(0) == avatar.name and game.rider_identities[0].country == "japan")
		assert(player.female)
		assert(player.rig_scene.scene_file_path == (Visual.PURSUIT_FEMALE_SCENE if mode in [4, 5, 7] else Visual.RIDER_FEMALE_SCENE).resource_path)
		assert(player.skinsuit_png == avatar.skinsuit_png and player.helmet_png.is_empty())
		assert(player.visor == "doorzichtig")
		assert(player.get_visible_hair_style() == "ponytail" and player.hair_color == avatar.hair_color)
		for style in Visual.HAIR_STYLES:
			assert(player.set_hair_style(style) and player.get_visible_hair_style() == style)
		assert(player.set_hair_style(avatar.hair_style))
		if mode == 4:
			var opponent = game.bikes[1].get_child(0)
			assert(opponent.female and opponent.rig_scene.scene_file_path == Visual.PURSUIT_FEMALE_SCENE.resource_path)
			assert(opponent.get_visible_hair_style() == "short" and opponent.hair_color == "#613720")
		if mode == 5:
			for i in range(1, game.bikes.size()):
				var ai = game.bikes[i].get_child(0)
				assert(ai.female and ai.rig_scene.scene_file_path == Visual.PURSUIT_FEMALE_SCENE.resource_path)
		for cfg_key in Catalog.MORPHS:
			var shape: int = player.body_mesh.find_blend_shape_by_name(Catalog.MORPHS[cfg_key])
			assert(is_equal_approx(player.body_mesh.get_blend_shape_value(shape), avatar[cfg_key]))
		assert(is_equal_approx(game.player_weight_kg, 57.5))
		if mode in [4, 5, 7]:
			game.start_state = "SETUP"
			game.player_appearance.profile["category"] = "men"
			game.apply_player_appearance(true)
			var male = game.bikes[0].get_child(0)
			assert(not male.female and male.rig_scene.scene_file_path == Visual.PURSUIT_SCENE.resource_path)
			game.player_appearance.profile["category"] = "women"
			game.apply_player_appearance(true)
			var woman = game.bikes[0].get_child(0)
			assert(woman.female and woman.rig_scene.scene_file_path == Visual.PURSUIT_FEMALE_SCENE.resource_path)
			assert(woman.get_visible_hair_style() == avatar.hair_style)
		await process_frame
	game.queue_free()
	await process_frame
	for path in [Appearance.SAVE_PATH, Appearance.SAVE_PATH + ".bak", Appearance.SAVE_PATH + ".pre-avatar.bak", LEGACY_PROFILE]:
		assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)
	print("PASS avatar profile: migration, backups, restart, race appearance and unchanged training data")
	quit()
