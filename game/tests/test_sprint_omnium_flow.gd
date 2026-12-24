extends SceneTree
## Rijdt een volledig sprint-omnium in het echte spel: vijf onderdelen, AI-wedstrijden, opnames, herhalingen,
## tussentijds verlaten en hervatten, archief. De speler krijgt een vast vermogen (SPRINT_OMNIUM_WATTS).
## Omgevingsvariabelen: SPRINT_OMNIUM_VENUE (velodrome, gent, roubaix), SPRINT_OMNIUM_COUNT (12, 18).

class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)

const STEP := 1.0 / 60.0
var failures := 0
var game
var watts := 420.0

func _initialize() -> void: call_deferred("_run")

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error("CHECK " + message)

func _setting(name: String, fallback: String) -> String:
	var value := OS.get_environment(name)
	return fallback if value.is_empty() else value

## Eén fysicastap van het hele spel, zoals in _physics_process.
func _tick() -> void:
	if game.start_state == "WAIT_STOP" or game.start_state == "COUNTDOWN":
		game.watts = 0.0
		game.demo_launch_watts = watts
	game._physics_process(STEP)
	if game.sprint_controller.state == "own" and game._riding():
		game.watts = watts * (1.7 if game._race_length() - game.distances[0] < 200.0 else 1.0)

func _run() -> void:
	var venue := _setting("SPRINT_OMNIUM_VENUE", "velodrome")
	var count := int(_setting("SPRINT_OMNIUM_COUNT", "12"))
	watts = float(_setting("SPRINT_OMNIUM_WATTS", "420"))
	root.size = Vector2i(1920, 1080)
	game = Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	var menu = game.setup_panel
	menu.show_tournaments()
	await process_frame
	check(menu.tournament_page.body.find_child("SprintOmniumTile", true, false) != null, "Sprint omnium tile on the tournaments page")
	menu.show_sprint_omnium()
	var page = menu.sprint_omnium_page
	page.manager.store.folder = "user://test_sprint_omnium_flow/" + Crypto.new().generate_random_bytes(6).hex_encode()
	page.manager.load_session()
	page.view = "new"
	page.refresh()
	page.settings.merge({"venue": venue, "count": count, "ai_mode": "fast", "strength": 80.0, "category": "men"}, true)
	page._generate()
	check(page.roster.size() == count, "Roster generated: %d" % page.roster.size())
	page._start()
	await process_frame
	var controller = game.sprint_controller
	check(controller == game.sprint_omnium_controller and controller.state == "recovery", "On the rollers")
	var restarted := false
	var last_kind := ""
	var began := Time.get_ticks_msec()
	for step in 2000000:
		if Time.get_ticks_msec() - began > 540000: break
		var active: Dictionary = page.manager.state.active
		if active.is_empty() or active.phase == "cooldown": break
		if step % 400 == 0: await process_frame
		if controller.state == "recovery":
			var next: Dictionary = page.manager.next_heat()
			if next.get("kind", "") != last_kind:
				last_kind = String(next.kind)
				var reserves: Array = active.entrants.values().filter(func(r): return r.id != active.player).map(func(r): return float(r.reserve))
				print("  %s: AI reserve %.2f-%.2f, clock %d min" % [last_kind, reserves.min(), reserves.max(), int(active.clock / 60.0)])
			if next.own and not controller.start_requested: controller.request_start(game)
			if not restarted and active.events.size() == 3:
				# Verlaten en hervatten midden in het tornooi.
				restarted = true
				check(controller.leave(game), "Leave between events")
				check(menu.page == menu.SPRINT_OMNIUM_PAGE and game.sprint_controller == game.sprint_tournament_controller, "Back on the sprint omnium page")
				check(not game.get_viewport().disable_3d, "3D restored")
				page._enter()
				check(game.sprint_controller == game.sprint_omnium_controller and controller.state == "recovery", "Resumed")
				continue
		if not controller.failure.is_empty():
			check(false, "Failure: " + controller.failure)
			break
		_tick()
	var active: Dictionary = page.manager.state.active
	check(active.phase == "cooldown", "All five events ridden (phase %s, event %d, state %s, clock %.0f)" % [active.phase, active.events.size(), controller.state, game.clock])
	for event: Dictionary in active.events:
		print("%s:" % event.kind)
		if event.kind in ["kilo", "lap"]:
			var line := ""
			for id: String in event.ranking:
				for race: Dictionary in event.races:
					if race.riders[0] == id: line += "  %s%.2f" % ["*" if id == active.player else "", race.result.times[id]]
			print(line)
		else:
			for race: Dictionary in event.races:
				var parts := ""
				for id: String in race.result.order: parts += "  %s%.2f" % ["*" if id == active.player else "", race.result.times[id]]
				print("  ", race.id, " ", race.result.method, " film=", not String(race.result.get("replay", "")).is_empty(), parts)
				check(not String(race.result.get("replay", "")).is_empty(), "Film for " + String(race.id))
	if active.phase != "cooldown":
		print("Sprint omnium flow: ", failures, " failures")
		quit(1)
		return
	# Alle opnames terugspelen zonder fouten.
	var films := 0
	for event: Dictionary in active.events:
		for race: Dictionary in event.races:
			var id := String(race.result.get("replay", ""))
			if id.is_empty(): continue
			var film: Dictionary = controller.Film.read(id)
			check(not film.is_empty(), "Film readable " + id)
			films += 1
	controller.replay_queue.clear()
	for event: Dictionary in active.events:
		for race: Dictionary in event.races:
			if active.player in race.riders: controller.replay_queue.append(String(race.result.replay))
	var expected: int = controller.replay_queue.size()
	var played := 0
	for step in 60 * 900:
		var before: bool = controller.playback.is_empty()
		_tick()
		if before and not controller.playback.is_empty(): played += 1
		if controller.playback.is_empty() and controller.replay_queue.is_empty(): break
	check(expected >= 6 and played == expected, "Own replays played: %d of %d" % [played, expected])
	controller.display._show_table()
	check(controller.display.is_overview_open(), "Overview opens")
	controller.display._close_overview()
	check(controller.leave(game, true), "Archive and leave")
	check(page.manager.state.archive.size() == 1 and page.manager.state.active.is_empty(), "Archived")
	check(controller.Film.ids_for(String(page.manager.state.archive[0].id)).size() == 2, "Only the two finals are kept")
	page.result = page.manager.state.archive[0].duplicate(true)
	page.refresh()
	print("films ", films, " seconds ", (Time.get_ticks_msec() - began) / 1000)
	print("Sprint omnium flow: ", failures, " failures")
	page.manager.remove_archived([page.manager.state.archive[0].id])
	quit(1 if failures else 0)
