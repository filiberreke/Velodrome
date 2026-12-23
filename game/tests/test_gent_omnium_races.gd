extends SceneTree
## Complete the Gent omnium and exercise the shared lap counter on every venue.
const Venues := preload("res://venues/venue_catalog.gd")
const APPROACH_M := preload("res://race_lap_cues.gd").APPROACH_M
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
	for venue_id in Venues.available_ids():
		game._reset()
		check(game._use_venue(venue_id), "Load lap counter venue: " + venue_id)
		check_display_geometry(game)
		for mode in [0, 1, 8]:
			for leader in [0, 1]:
				prepare_display_race(game, mode)
				check_bunch_lap_display(game, leader)
		for mode in [2, 3, 4, 5, 7]:
			prepare_display_race(game, mode)
			check_other_lap_display(game)
		for variant in [0, 1]:
			check_flying_lap_display(game, venue_id, variant)
		print("VENUE_LAP_DISPLAY ", venue_id, " modes=scratch,points,tempo,elimination,keirin,pursuit,team,time_trial,flying_lap")
	game.free(); await process_frame
	print("GENT_OMNIUM_RACES_OK" if failures == 0 else "GENT_OMNIUM_RACES_FAILED %d" % failures)
	quit(0 if failures == 0 else 1)

func check_scratch_lap_display(game: Node3D) -> void:
	var saved: Array[float] = game.distances.duplicate()
	var lap: float = game.LAP
	var jury = game.scratch_rules
	var before: Array[float] = [2.0 * lap - 11.0, lap - 2.0, lap - 3.0, lap - 4.0, lap - 5.0, lap - 6.0, lap - 7.0, lap - 8.0]
	var after: Array[float] = before.duplicate()
	var arrivals: Array[float] = game.finish_times.duplicate()
	after[0] += 12.0
	jury.advance(before, after, 1.0, 1.0, arrivals, game.race_laps)
	check(jury.credits[0] == 1, "Scratch jury recognizes the player's lap gain")
	game.distances.assign(after)
	game._update_hud()
	check_lap_faces(game, game.race_laps - 1)
	before = after.duplicate()
	after[1] += 5.0
	jury.advance(before, after, 2.0, 1.0, arrivals, game.race_laps)
	game.distances.assign(after)
	game._update_hud()
	check_lap_faces(game, game.race_laps - 1)
	jury.reset(game.rider_count)
	game.distances.assign(saved)


func check_flying_lap_display(game: Node3D, venue_id: String, variant: int) -> void:
	game._reset()
	var menu = game.setup_panel
	menu.select_mode(menu.FLYING_LAP_INDEX)
	menu.select_venue(venue_id)
	menu.flying_lap_variant.select(variant)
	game._confirm_start()
	game.broadcast_intro.finish()
	game._begin_riding()
	game._update_hud()
	var run_up_laps := roundi(game.flying_start.length_m / game.LAP)
	check_lap_faces(game, run_up_laps + 1)
	for crossing in range(1, run_up_laps + 1):
		check_lap_approach(game, crossing * game.LAP, run_up_laps + 1 - crossing)
		check(game.start_state == "RUN_UP" and game.clock == 0.0, "Anticipating a run-up passage leaves timing stopped")
		check(game.pursuit_half_crossings[0].is_empty(), "Run-up display does not register timed splits")
	if variant == 0:
		game.distances[0] = game.flying_start.length_m - 0.1
		game.speeds[0] = 14.0
		game._physics_process(1.0 / 60.0)
	else:
		# Run the actual lead-out to the timed start, including a missed hand-sling.
		game.distances[0] = 0.0
		game.watts = 450.0
		var ticks := 0
		while game.start_state == "RUN_UP" and ticks < 12000:
			game.flying_start.step(game, 1.0 / 60.0)
			ticks += 1
		check(game.flying_lap_leadout.handoff_done, "Lead-out hands off before the timed start")
	check(game.start_state == "RACING" and game.clock > 0.0 and game.clock < 1.0 / 60.0, "The timed lap starts at the line with an interpolated clock")
	game._update_hud()
	check_lap_faces(game, 1)
	check_lap_approach(game, game.LAP, 0)
	check(not game.finished and game.finish_times[0] < 0.0, "The board anticipates the finish while race timing continues")
	game.distances[0] = game.LAP - 9.0
	game.clock = 11.0
	game._physics_process(1.0 / 60.0)
	check(not game.finished and game.clock > 11.0 and game.finish_times[0] < 0.0, "Timing continues inside the display lead zone")
	check(game.lap_times[0].is_empty(), "Displaying zero does not register the timed lap")
	game.distances[0] = game.LAP - 0.1
	game.clock = 12.0
	game._physics_process(1.0 / 60.0)
	check(game.finished and game.finish_times[0] > 12.0 and game.finish_times[0] < 12.0 + 1.0 / 60.0, "The race completes at the interpolated finish-line crossing")
	check(game.lap_times[0].size() == 1, "Exactly one full lap is timed")
	game._update_hud()
	check_lap_faces(game, 0)

func check_lap_approach(game: Node3D, line: float, remaining: int) -> void:
	game.distances[0] = line - APPROACH_M - 0.01
	game._update_hud()
	check_lap_faces(game, remaining + 1)
	game.distances[0] = line - APPROACH_M
	game._update_hud()
	check_lap_faces(game, remaining)
	game.distances[0] = line - APPROACH_M + 0.01
	game._update_hud()
	check_lap_faces(game, remaining)

func check_lap_faces(game: Node3D, remaining: int) -> void:
	game._update_lap_display()
	check(game.arena.infield.lap_display != null, "The venue has a lap counter")
	if game.arena.infield.lap_display == null: return
	var faces := 0
	for face in game.arena.infield.lap_display.get_children():
		if face is Label3D:
			faces += 1
			check(face.text == str(remaining), "%s mode %d shows %d laps to go (got %s)" % [game.venue.id, game.race_mode, remaining, face.text])
	check(faces == 2, "Exactly two readable counter faces exist")


func check_display_geometry(game: Node3D) -> void:
	var display: Node3D = game.arena.infield.lap_display
	check(display != null, game.venue.id + " has a physical lap counter")
	if display == null: return
	var finish: Vector3 = game._at(0.0, 0.0)
	var delta := display.global_position - finish
	check(Vector2(delta.x, delta.z).length() < 1.0 and display.global_position.y > 2.7, "Counter hangs at the actual finish's inner edge")
	var faces := display.find_children("*", "Label3D", false, false)
	check(faces.size() == 2, "Physical counter has two faces")
	if faces.size() == 2:
		check(faces[0].global_basis.z.dot(faces[1].global_basis.z) < -0.99, "Counter faces opposite viewing directions")


func prepare_display_race(game: Node3D, mode: int) -> void:
	game._reset()
	game.race_mode = mode
	game.race_laps = 10
	game.rider_count = 8
	game._configure_peloton()
	if mode in [4, 5, 7]:
		game._prepare_pursuit({}, 300.0)
		if mode == 5: game.team_race.prepare(game, {}, 300.0)
	game._set_menu_visible(false)
	game._begin_riding()
	game._update_hud()
	check_lap_faces(game, game.race_laps)


func check_bunch_lap_display(game: Node3D, leader: int) -> void:
	var lap: float = game.LAP
	game.distances.fill(lap - 9.0)
	game._update_hud()
	check_lap_faces(game, game.race_laps) # Neutral lap has no presentation lead.
	game._finish_neutral_start()
	game.distances.fill(0.0)
	check_lap_approach(game, lap, game.race_laps - 1)
	var jury = game.scratch_rules if game.race_mode == 0 else (game.points_rules if game.race_mode == 1 else game.tempo_rules)
	# Catch the bunch across the line: one physical lap gained, one race lap elapsed.
	var before: Array[float] = []
	for i in game.rider_count: before.append(lap - 1.0 - i)
	before[leader] = 2.0 * lap - 11.0
	var after: Array[float] = before.duplicate()
	after[leader] += 12.0
	advance_jury(game, jury, before, after, 1.0)
	check(jury.credits[leader] == 1, "Jury awards a real lap gain")
	check_lap_faces(game, game.race_laps - 1)
	before = after.duplicate()
	after[1 if leader == 0 else 0] += 5.0
	advance_jury(game, jury, before, after, 2.0)
	check_lap_faces(game, game.race_laps - 1) # Same passage is not counted twice.
	# Awarded laps do not move the race finish or end timing early.
	after.fill((game.race_laps - 0.5) * lap)
	after[leader] = (game.race_laps + 1) * lap - 9.0
	game.distances.assign(after)
	game._update_hud()
	check_lap_faces(game, 0)
	check(jury.finish_clock < 0.0 and game.finish_times[leader] < 0.0, "Zero on the board does not finish a bunch race")
	# Cross the credited leader's actual finish, then move its odometer back to
	# prove the jury's completed-lap/finish state keeps the board at zero.
	before = after.duplicate()
	after[leader] = (game.race_laps + 1) * lap + 1.0
	advance_jury(game, jury, before, after, 3.0)
	check(jury.finish_clock >= 0.0 and game.finish_times[leader] >= 0.0, "Jury finishes only at the credited line passage")
	check_lap_faces(game, 0)
	game.distances.fill(0.0)
	game._update_hud()
	check_lap_faces(game, 0)


func advance_jury(game: Node3D, jury: RefCounted, before: Array[float], after: Array[float], seconds: float) -> void:
	if game.race_mode == 0:
		jury.advance(before, after, seconds, 1.0, game.finish_times, game.race_laps)
	else:
		jury.advance(before, after, seconds, 1.0, game.finish_times)
	game.distances.assign(after)
	game._update_hud()


func check_other_lap_display(game: Node3D) -> void:
	if game.start_state == "NEUTRAL": game._finish_neutral_start()
	game.distances.fill(0.0)
	var leader := 0 if game.rider_count == 1 or game.race_mode in [4, 5, 7] else 1
	_display_progress(game, leader, game.LAP - APPROACH_M - 0.01)
	game._update_hud()
	check_lap_faces(game, game.race_laps)
	_display_progress(game, leader, game.LAP)
	game._update_hud()
	check_lap_faces(game, game.race_laps - 1)
	_display_progress(game, leader, game._race_length())
	game._update_hud()
	check_lap_faces(game, 0)
	_display_progress(game, leader, game._race_length() + game.LAP)
	game._update_hud()
	check_lap_faces(game, 0) # Never count below zero after the finish.

func _display_progress(game: Node3D, rider: int, distance: float) -> void:
	if game.race_mode == 5:
		game.team_race.progress[0] = distance
	else:
		game.distances[rider] = distance
