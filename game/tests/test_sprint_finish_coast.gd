extends SceneTree
## De winnaar rijdt op televisie en in de herhaling vloeiend over de meet, ook als de tweede nog niet binnen is.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
class Display extends CanvasLayer:
	func update_camera(_game, _seconds, _delta) -> void: pass
	func end_broadcast() -> void: pass
	func refresh() -> void: pass
const STEP := 1.0 / 60.0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error("CHECK " + message)

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	var catalog := preload("res://omnium/omnium_catalog.gd").new()
	catalog.store = game.rider_catalog_store
	catalog.load_catalog()
	var men: Array = catalog.entries.filter(func(rider: Dictionary) -> bool: return rider.category == "men")
	for venue in ["velodrome", "gent", "roubaix", "berlin"]:
		game._reset()
		game._use_venue(venue)
		var controller := preload("res://sprint_tournament/sprint_controller.gd").new()
		var display := Display.new()
		root.add_child(display)
		controller.display = display
		var riders: Array = [men[0].duplicate(true), men[9].duplicate(true)]
		riders[0].reserve = 1.0
		riders[1].reserve = 0.35
		game.sprint_event = {"riders": riders, "laps": 2, "seed": 77, "inside": riders[0].id, "ai_only": true, "no_visuals": false}
		game.race_mode = game.SPRINT_MODE
		game.ai_difficulty = 80.0
		game.finished = false
		game.clock = 0.0
		game.start_state = "SETUP"
		game._configure_peloton()
		game.start_state = "RACING"
		controller.state = "ai"
		var replay := preload("res://sprint_tournament/sprint_replay.gd").new()
		var previous := -1.0
		var smallest := INF
		var largest := 0.0
		var between := 0
		var winner := -1
		var ticks := 0
		while controller.state == "ai" and ticks < 60 * 280:
			ticks += 1
			controller._advance_ai(game, STEP)
			replay.record(game)
			if winner < 0 and game.finish_times.max() >= 0.0: winner = 0 if game.finish_times[0] >= 0.0 else 1
			var shown := [0.0, 0.0]
			for i in 2: shown[i] = game.coast_distances[i] if game.finish_times[i] >= 0.0 else game.distances[i]
			var lead := winner if winner >= 0 else (0 if shown[0] > shown[1] else 1)
			if winner >= 0:
				between += 1
				# Verplaatsing per beeld ten opzichte van de snelheid: 1 = vloeiend, 0 = stilstand.
				var expected: float = game.coast_speeds[lead] * STEP
				if previous >= 0.0:
					smallest = minf(smallest, (shown[lead] - previous) / expected)
					largest = maxf(largest, (shown[lead] - previous) / expected)
			previous = shown[lead]
		var gap := absf(game.finish_times[0] - game.finish_times[1])
		print("%s: gap %.2f s, %d frames after the winner, movement per frame %.2f-%.2f" % [venue, gap, between, smallest, largest])
		check(controller.state == "coast" and between > 1, venue + ": winner finishes before the runner-up")
		check(smallest > 0.8 and largest < 1.25, venue + ": winner keeps moving smoothly over the line")
		var last := replay.frames.size() - replay.STRIDE
		check(replay.frames[last + 1 + winner * 4] > game._race_length() + 0.5, venue + ": replay contains the winner rolling out")
		display.queue_free()
	print("Sprint finish coast: ", failures, " failures")
	quit(1 if failures else 0)
