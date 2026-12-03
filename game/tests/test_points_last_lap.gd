extends SceneTree
## Issue #78: run with --headless --path game --script res://tests/test_points_last_lap.gd
const Venues := preload("res://venues/venue_catalog.gd")
const PointsController := preload("res://omnium/omnium_points_controller.gd")
const OmniumCatalog := preload("res://omnium/omnium_catalog.gd")

class Game extends "res://main.gd":
	func _ready() -> void: set_physics_process(false)
	func _spawn_peloton() -> void: pass
	func _save_recording(_reason: String) -> void: pass

class Overlay extends Control:
	var signals = preload("res://race_signals.gd").new()
	func _ready() -> void: add_child(signals); signals.set_process(false)

var failures := 0
var scenarios := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	for venue_id in Venues.available_ids():
		for omnium in [false, true]:
			for credit in [-2, -1, 0, 1, 2]:
				test_points(venue_id, omnium, credit)
		for leadout in [false, true]: await test_flying_lap(venue_id, leadout)
	# Let the audio server release the audible flying-lap cues before shutdown.
	await create_timer(0.1).timeout
	print("POINTS_LAST_LAP scenarios=%d failures=%d" % [scenarios, failures])
	quit(0 if failures == 0 else 1)

func make_game(venue_id: String) -> Game:
	var game := Game.new()
	root.add_child(game)
	game.VenueRuntime.configure(game, Venues.find(venue_id))
	game.race_overlay = Overlay.new()
	game.add_child(game.race_overlay)
	return game

func position(game: Game, progress: float, credit: int) -> void:
	game.distances.fill(progress)
	game.distances[0] += credit * game.LAP
	game.peloton_info = game.peloton_state.sample(game.distances, game.points_rules.credits, game.finish_times)

func cue(game: Game) -> void:
	var jury = game.points_rules
	var before := [jury.points.duplicate(), jury.credits.duplicate(), jury.events.duplicate(true), jury.sprints.duplicate(true)]
	game._update_countdown_display()
	check(before == [jury.points, jury.credits, jury.events, jury.sprints], "Bell leaves jury scoring intact")

func test_points(venue_id: String, omnium: bool, credit: int) -> void:
	scenarios += 1
	var label := "%s omnium=%s credit=%d" % [venue_id, omnium, credit]
	var game := make_game(venue_id)
	game.race_mode = 1; game.race_laps = 40; game.rider_count = 8
	if omnium:
		var catalog := OmniumCatalog.new()
		check(catalog.load_catalog(), "Omnium rider catalog available")
		var rng := RandomNumberGenerator.new(); rng.seed = 78
		var riders := catalog.generate({"id":"player", "name":"Player", "country":"belgium", "profile":0, "is_player":true}, 8, "mixed", rng)
		game.omnium_race = PointsController.new()
		game.omnium_race.context = {"id":"bell_regression", "riders":riders, "results":[]}
	game._configure_peloton()
	if omnium:
		check(game.omnium_race.enabled() and game.omnium_race.mode() == game.race_mode, label + " uses points controller")
		check(game.x_ai.omnium_tactics != null, label + " configures omnium AI")
	game.start_state = "RACING"; game.clock = 100.0
	var jury = game.points_rules
	var lap: float = game.LAP
	# Obtain credits from the real jury, including repeated gains/losses.
	game.distances.fill(35.0 * lap + 30.0)
	game.distances[0] += credit * lap + signi(credit)
	for i in range(absi(credit)): jury._judge_laps(game.distances, float(i))
	check(jury.credits[0] == credit and jury.points[0] == 20 * credit, label + " jury recognizes laps")
	var cues = game.race_overlay.signals
	if credit > 0:
		position(game, (39 - credit) * lap + 1.0, credit)
		cue(game)
		check(not cues.last_lap_announced, label + " no early bell at raw player lap 39")
	position(game, 39.0 * lap - 1.0, credit)
	check(game._hud_race_lap() == 39, label + " HUD before last lap")
	cue(game)
	check(not cues.last_lap_announced, label + " waits before peloton last lap")
	position(game, 39.0 * lap + 1.0, credit)
	var notices = preload("res://points_notifications.gd").new()
	check(notices.collect(jury, float(game.peloton_info.center)).has(String(TranslationServer.translate("HUD_FINAL_SPRINT"))), label + " final sprint warning")
	check(game._hud_race_lap() == 40, label + " HUD on last lap")
	cue(game)
	check(cues.last_lap_announced and cues.bell.visible, label + " bell agrees with sprint warning and HUD")
	cues._process(3.0); cue(game)
	check(not cues.bell.visible, label + " bell does not repeat")
	# Empty bunch fallback must still remove awarded laps.
	game.peloton_info.clear()
	check(is_equal_approx(game._last_lap_progress(), game.distances[0] - credit * lap), label + " corrected fallback")
	# Finish via actual jury crossings: doubled points and the same physical order.
	position(game, 40.0 * lap - 1.0, credit)
	var previous: Array[float] = game.distances.duplicate()
	position(game, 40.0 * lap + 1.0, credit)
	jury.advance(previous, game.distances, 101.0, 1.0, game.finish_times)
	check(jury.complete() and jury.sprints[-1].order == [0,1,2,3,4,5,6,7], label + " final order intact")
	check(jury.points == [20 * credit + 10,6,4,2,0,0,0,0], label + " final points intact")
	# A trailing player may still be racing after the common finish. No late bell.
	cues.clear(); game.finished = false
	game.peloton_info = {"center":39.5 * lap}
	cue(game)
	check(not cues.last_lap_announced, label + " no bell after jury final sprint")
	# A new race may announce again; neutral/start phases cannot announce.
	jury.reset(8, 40); game.finish_times.fill(-1.0)
	cues.clear(); game.start_state = "NEUTRAL"; cue(game)
	check(not cues.last_lap_announced, label + " neutral phase stays silent")
	game.start_state = "RACING"; cue(game)
	check(cues.last_lap_announced, label + " next race can ring again")
	game.finished = true; cue(game)
	check(not cues.bell.visible, label + " finish hides bell")
	print("POINTS_BELL ", label)
	game.free()

func test_flying_lap(venue_id: String, leadout: bool) -> void:
	scenarios += 1
	var game := make_game(venue_id)
	game.race_mode = game.FLYING_LAP_MODE; game.race_laps = 1
	game.flying_lap_with_leadout = leadout
	game._configure_peloton()
	game.start_state = "RUN_UP"
	var cues = game.race_overlay.signals
	game._update_countdown_display()
	check(not cues.last_lap_announced, venue_id + " flying lap waits during run-up")
	game._finish_flying_start()
	check(cues.last_lap_announced and cues.bell.visible and cues.bell_audio.playing, venue_id + " flying lap rings audibly at timed start")
	await create_timer(0.1).timeout
	cues._process(3.0); game.distances[0] = game.LAP * 0.5
	game._update_countdown_display()
	check(not cues.bell.visible, venue_id + " flying lap does not repeat bell")
	game.finished = true; game._update_countdown_display()
	check(not cues.bell.visible, venue_id + " flying lap finish hides bell")
	cues.clear()
	await create_timer(0.1).timeout
	game.free()
