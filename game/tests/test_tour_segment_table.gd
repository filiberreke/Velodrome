extends SceneTree
## Free training: laps in the stadium, segment times on the road.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func rows(hud) -> Array:
	return hud.lap_rows.get_children().map(func(row: Node) -> Array: return row.get_children().map(func(label: Label) -> String: return label.text) if row is HBoxContainer else [row.text])

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.setup_panel.select_venue("roubaix")
	game.setup_panel.show_piste_exercise("free_ride")
	game.setup_panel.exercise_page.begin()
	var scene = game.piste_training
	var tour = scene.tour
	var hud = scene.hud
	hud.update_training(scene)
	check(hud.table_column.text == "TRACK_HUD_LAP", "Laps on the track")
	tour.outside = true
	hud.update_training(scene)
	check(hud.table_title.text == "TOUR_SEGMENTS_TITLE" and rows(hud) == [["TOUR_SEGMENTS_NONE"]], "Segments on the road")
	check(hud.current_lap_label.text.contains("Crupelandt"), "What comes next (%s)" % hud.current_lap_label.text)
	tour.in_sector = "arenberg"
	tour.sector_clock = 61.5
	hud.update_training(scene)
	check(hud.current_lap_label.text == "Trouée d'Arenberg · 1:01.500", "The clock runs on the segment")
	tour.in_sector = ""
	scene.activity["tour_sectors"] = [{"key": "arenberg", "seconds": 201.25, "watts": 200.0, "place": 1}, {"key": "crupelandt", "seconds": 40.0, "watts": 200.0, "place": 3}]
	hud.update_training(scene)
	check(rows(hud) == [["Trouée d'Arenberg", "3:21.250"], ["Espace Charles Crupelandt", "0:40.000"]], "Ridden segments with their times %s" % [rows(hud)])
	check(hud.lap_rows.get_child(0).get_child(1).get_theme_color("font_color") == hud.MenuStyle.TRACK_GOLD and hud.lap_rows.get_child(1).get_child(1).get_theme_color("font_color") != hud.MenuStyle.TRACK_GOLD, "Only the best time is gold")
	if DisplayServer.get_name() != "headless":
		TranslationServer.set_locale("nl")
		for i in 6: await process_frame
		root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	tour.outside = false
	hud.update_training(scene)
	check(hud.table_column.text == "TRACK_HUD_LAP" and rows(hud).is_empty(), "Laps again in the stadium")
	print("TOUR_SEGMENTS_OK" if failures == 0 else "TOUR_SEGMENTS_FAILED %d" % failures)
	game.queue_free()
	await process_frame
	quit(failures)
