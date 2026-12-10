extends SceneTree
## Complete all four real race motors, retaining the tournament's Gent venue.
const Fixture := preload("res://tests/test_multiple_venue_selection.gd")
var failures := 0
func check(value: bool, message: String) -> void:
	if not value: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var game := Fixture.Game.new(); root.add_child(game)
	var menu = game.setup_panel
	var manager = menu.tournament_page.manager
	manager.store.folder = "user://gent_complete_omnium"
	manager.state = {"version":1, "active":{}, "archive":[]}
	var catalog := preload("res://omnium/omnium_catalog.gd").new()
	check(catalog.load_catalog(), "Omnium riders available")
	var rng := RandomNumberGenerator.new(); rng.seed = 2091
	var roster := catalog.generate(menu.tournament_page.player(), 8, "mixed", rng)
	check(manager.create(roster, "short", 85, int(Time.get_unix_time_from_system()), "gent"), "Create Gent omnium")
	var stages := ["scratch", "tempo", "elimination", "points"]
	for i in 4:
		menu.call("start_omnium_" + stages[i])
		check(game.venue.id == "gent" and game.omnium_race.enabled(), "Discipline starts in Gent: " + stages[i])
		game.broadcast_intro.finish(); game.demo_launch_watts = 320; game.watts = 320
		game._begin_riding(); game._finish_neutral_start()
		if i == 0: check_scratch_lap_display(game)
		if i == 2: check(absf(game.elimination_rules.interval_m - game.LAP) < .001, "Short omnium eliminates every actual lap")
		var ticks := 0
		while not game._all_riders_finished() and ticks < 40000:
			game.clock += .1; game._advance_race(.1); game.omnium_race.sample(game)
			ticks += 1
		check(game._all_riders_finished() and game.omnium_race.committed, "Real Gent omnium discipline completes: " + stages[i])
		if i < 3:
			check(manager.state.active.venue_id == "gent" and manager.state.active.results.size() == i + 1, "Intermediate results retain Gent")
		else:
			check(manager.state.active.is_empty() and manager.state.archive[-1].venue_id == "gent" and manager.state.archive[-1].results.size() == 4, "Completed omnium archives its venue and four results")
		print("GENT_OMNIUM ", stages[i], " ticks=", ticks)
		game._reset(); await process_frame
	check_flying_lap_display(game)
	game.free(); await process_frame
	print("GENT_OMNIUM_RACES_OK" if failures == 0 else "GENT_OMNIUM_RACES_FAILED %d" % failures)
	quit(0 if failures == 0 else 1)

func check_scratch_lap_display(game: Node3D) -> void:
	var lap: float = game.LAP
	var jury = game.scratch_rules
	var before: Array[float] = [2.0 * lap - 11.0, lap - 2.0, lap - 3.0, lap - 4.0, lap - 5.0, lap - 6.0, lap - 7.0, lap - 8.0]
	var after: Array[float] = before.duplicate()
	var arrivals: Array[float] = game.finish_times.duplicate()
	after[0] += 12.0
	jury.advance(before, after, 1.0, 1.0, arrivals, game.race_laps)
	check(jury.credits[0] == 1, "Scratch jury recognizes the player's lap gain")
	game.arena.set_ranking(after)
	for face in game.arena.infield.lap_display.get_children():
		if face is Label3D: check(face.text == str(game.race_laps - 1), "Both faces count the first race lap at its credited passage")
	before = after.duplicate()
	after[1] += 5.0
	jury.advance(before, after, 2.0, 1.0, arrivals, game.race_laps)
	game.arena.set_ranking(after)
	for face in game.arena.infield.lap_display.get_children():
		if face is Label3D: check(face.text == str(game.race_laps - 1), "The bunch crossing the same race lap does not count twice")
	jury.reset(game.rider_count)


func check_flying_lap_display(game: Node3D) -> void:
	var menu = game.setup_panel
	menu.select_mode(menu.FLYING_LAP_INDEX)
	menu.select_venue("gent")
	menu.flying_lap_variant.select(0)
	game._confirm_start()
	game.broadcast_intro.finish()
	game._begin_riding()
	game._update_hud()
	check_lap_faces(game, 4)
	for crossing in range(1, 4):
		check_lap_approach(game, crossing * game.LAP, 4 - crossing)
	game.distances[0] = game.flying_start.length_m - 0.1
	game.speeds[0] = 14.0
	game._physics_process(1.0 / 60.0)
	check(game.start_state == "RACING" and game.clock < 1.0 / 60.0, "The timed lap starts at the line")
	check_lap_faces(game, 1)
	check_lap_approach(game, game.LAP, 0)
	check(not game.finished, "The board anticipates the finish while race timing continues")
	game.distances[0] = game.LAP - 0.1
	game.clock = 12.0
	game._physics_process(1.0 / 60.0)
	check(game.finished and game.finish_times[0] >= 12.0, "The race completes at the finish line")
	check_lap_faces(game, 0)

func check_lap_approach(game: Node3D, line: float, remaining: int) -> void:
	game.distances[0] = line - 11.0
	game._update_hud()
	check_lap_faces(game, remaining + 1)
	game.distances[0] = line - 9.0
	game._update_hud()
	check_lap_faces(game, remaining)

func check_lap_faces(game: Node3D, remaining: int) -> void:
	for face in game.arena.infield.lap_display.get_children():
		if face is Label3D:
			check(face.text == str(remaining), "Gent's flying lap display shows %d laps to go" % remaining)
