extends SceneTree
## Coach beside the track in each venue, from the real race and training cameras.
class Screen extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
const Coach := preload("res://coach_visual.gd")
const OUTPUT := "res://verification/coach/"
var game: Screen
func _initialize() -> void: call_deferred("capture")
func shot(file_name: String) -> void:
	for i in range(3): await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUTPUT + file_name + ".png")
	print("CAPTURED ", file_name)
func capture() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	TranslationServer.set_locale("nl")
	root.size = Vector2i(1600, 900)
	game = Screen.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		game._use_venue(venue_id)
		game.race_mode = 7
		game.race_laps = 4
		game._configure_peloton()
		game._set_menu_visible(false)
		game.broadcast_intro.cancel()
		game.start_state = "RACING"
		game.clock = 18.44
		game._register_lap_crossings(0, game.LAP - 0.5, 0.5, 0.02)
		game.speeds[0] = 14.0
		for view in [[1, 5.0, "wide"], [0, 4.0, "close"], [2, 4.5, "pov"]]:
			game.camera_mode = view[0]
			game.distances[0] = game.LAP * 2.0 + Coach.spot(game) - game._rider_distance(0, 0.0) - float(view[1])
			for i in range(60): game._update_visuals(0.1)
			await shot("%s_%s" % [venue_id, view[2]])
		var coach: Node3D = game.race_coach.coach
		game.camera.global_position = coach.transform * Vector3(-0.9, 1.4, 3.0)
		game.camera.look_at(coach.transform * Vector3(-0.1, 0.7, 0))
		game.camera.fov = 45.0
		await shot(venue_id + "_detail")
		game.start_state = "SETUP"
	game._use_venue("velodrome")
	game.setup_panel.venue_id = "velodrome"
	game.setup_panel.show_piste_exercise("free_ride")
	game.setup_panel.exercise_page.begin()
	var scene = game.exercise_training_environment
	while scene.distance < scene.start_distance - fposmod(scene.start_distance, game.LAP) + game.LAP + Coach.spot(game) - 4.0: scene.advance(0.05)
	await shot("training_free_ride")
	game.free()
	quit()
