extends SceneTree
## Stop a training halfway up a climb: its plate must not come along on the next ride.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.setup_panel.select_venue("velodrome")
	game.setup_panel.show_piste_exercise("free_ride")
	game.setup_panel.exercise_page.begin()
	var scene = game.piste_training
	var tour = scene.tour
	tour.in_sector = "stockeu"
	tour.hud.sector("stockeu")
	tour.hud.refresh(0.1)
	check(tour.hud.plate_key == "stockeu" and tour.hud.plate_left > 0.0, "The plate stays during the climb")
	tour.stop()
	tour.start(scene)
	tour.hud.refresh(0.1)
	check(tour.hud.plate_left <= 0.0 and not tour.hud.plate.visible, "A new ride starts without the old plate")
	tour.hud.sector_time("faucons", 100.0, -1.0, 1)
	tour.hud.refresh(0.1)
	check(tour.hud.plate_left > 8.0, "The time at the top is still shown for a while")
	tour.stop()
	print("TOUR_PLATE_OK" if failures == 0 else "TOUR_PLATE_FAILED %d" % failures)
	game.queue_free()
	await process_frame
	quit(failures)
