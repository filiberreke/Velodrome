extends SceneTree
## Opnames van het omnium: wie binnen of afgevallen is rolt uit, ook als de rest van de koers versneld wordt berekend.
const Catalog := preload("res://omnium/omnium_catalog.gd")
const Highlights := preload("res://euromax/euromax_highlights.gd")
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error("CHECK " + message)

func run() -> void:
	await scenario("scratch")
	await scenario("elimination")
	print("Omnium highlight coast: ", failures, " failures")
	quit(1 if failures else 0)

func scenario(kind: String) -> void:
	var game := Game.new()
	root.add_child(game); game.set_physics_process(false)
	var menu = game.setup_panel; var page = menu.tournament_page
	page.manager.store.folder = "user://omnium_highlight_coast_" + str(Time.get_ticks_usec())
	page.manager.state = {"version": 1, "active": {}, "archive": []}
	var catalog := Catalog.new(); assert(catalog.load_catalog())
	var rng := RandomNumberGenerator.new(); rng.seed = 30
	var riders := catalog.generate(page.player(), 8, "mixed", rng)
	var stamp := int(Time.get_unix_time_from_system())
	assert(page.manager.create(riders, "men", 95, stamp))
	var ids: Array = []; var energy := {}
	for rider in riders:
		ids.append(rider.id)
		if not rider.get("is_player", false): energy[rider.id] = {"reserve": 0.8, "timestamp": stamp - 3600}
	if kind == "elimination":
		for discipline in ["scratch", "tempo"]:
			var attempt: Dictionary = page.manager.begin_attempt(stamp)
			assert(page.manager.finish_attempt(attempt.id, {"discipline": discipline, "order": ids}, energy, stamp))
	menu.show_omnium_details(); await process_frame
	if kind == "elimination": menu.start_omnium_elimination()
	else: menu.start_omnium_scratch()
	await process_frame
	game.omnium_race.clock_source = func(): return stamp
	game._begin_riding(); game._finish_neutral_start()
	if kind == "elimination":
		game.clock = 100.0; game.finished = true; game.finish_times[0] = 99.0
		game.distances[0] = 250.0 + game.REAR_TRAILING_EDGE_M
		game.elimination_rules.active[0] = false; game.elimination_rules.eliminated.assign([0]); game.elimination_rules.next_line_m = 500.0
		for i in range(1, 8): game.distances[i] = 495.0 + i * 0.2; game.speeds[i] = 12.0
		for i in range(8): game.elimination_rules.last_rear_m[i] = game.distances[i] - game.REAR_TRAILING_EDGE_M
	else:
		# De speler is net als eerste binnen; de anderen volgen verspreid.
		game.clock = 300.0; game.finished = true; game.finish_times[0] = 299.9
		game.distances[0] = game._race_length(); game.coast_distances[0] = game._race_length(); game.coast_speeds[0] = 14.0
		for i in range(1, 8): game.distances[i] = game._race_length() - 60.0 * i; game.speeds[i] = 13.0
	game.finish_overlay.show(); game._refresh_fullscreen_results()
	for frame in range(10000):
		await process_frame
		if not game.results_completion.active: break
	check(game._all_riders_finished(), kind + ": race completed")
	var saved: Array = game.omnium_highlights.saved.duplicate()
	check(not saved.is_empty(), kind + ": clips saved")
	var frozen := 0
	var clips := 0
	for entry in saved:
		var clip := Highlights.read(entry.id)
		clips += 1
		var data: PackedFloat32Array = clip.frames
		var stride := int(clip.header.stride)
		for i in game.rider_count:
			for at in range(stride, data.size(), stride):
				var base := at + 1 + i * Highlights.FIELDS
				# Snelheid zonder verplaatsing: de renner staat stil op de meet terwijl hij zou moeten uitrollen.
				if data[base + 2] > 5.0 and data[base] - data[base - stride] < 0.05: frozen += 1
	print("%s: %d clips, %d frozen rider frames" % [kind, clips, frozen])
	check(frozen == 0, kind + ": riders keep rolling after the finish or elimination")
	if kind == "elimination":
		var clip := Highlights.read(saved[-1].id)
		var out: Array = clip.header.get("out", [])
		check(out.size() == 8 and out.filter(func(t): return float(t) >= 0.0).size() == game.elimination_rules.eliminated.size(), "elimination times stored")
		var player = preload("res://omnium/omnium_highlight_player.gd").new()
		check(player.start(game, String(saved[0].id).get_slice("_%02d_" % 1, 0)), "replay starts")
		for i in 600:
			player.advance(game, 1.0 / 60.0)
			if player.time > float(out[0]) + 2.55: break
		check(not game.bikes[0].visible, "rider eliminated long ago is off the track")
		check(game.bikes.filter(func(bike): return bike.visible).size() >= 6, "remaining riders stay visible")
		player.stop(game)
		game._set_menu_visible(false)
		check(game.bikes.all(func(bike): return bike.visible), "all riders visible again")
	for entry in saved: DirAccess.remove_absolute(ProjectSettings.globalize_path(Highlights.DIRECTORY.path_join(String(entry.id) + ".clip")))
	for suffix in ["state.json", "state.json.bak"]: DirAccess.remove_absolute(ProjectSettings.globalize_path(page.manager.store.folder.path_join(suffix)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(page.manager.store.folder))
	game.queue_free(); await process_frame
