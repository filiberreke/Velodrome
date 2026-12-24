extends SceneTree

class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)

var failures := 0

func _initialize() -> void: call_deferred("_run")

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	var menu = game.setup_panel
	menu.show_tournaments()
	await process_frame
	var tiles: Node = menu.tournament_page.body.get_child(0).get_child(0)
	check(tiles is HBoxContainer and tiles.get_child_count() == 2, "Two tournament tiles")
	menu.show_sprint_tournament()
	var page = menu.sprint_tournament_page
	page.manager.store.folder = "user://test_sprint_flow/" + Crypto.new().generate_random_bytes(6).hex_encode()
	page.view = "new"
	page.refresh()
	page.settings.count = 8
	page.settings.preset = "short"
	page.settings.wins = page.Bracket.formats("short")
	page.settings.ai_mode = "fast"
	page._generate()
	check(page.roster.size() == 8, "Sprint roster generated")
	check(not page.advanced, "Advanced setup starts closed")
	page._start()
	await process_frame
	await process_frame
	var controller = game.sprint_controller
	check(controller.state == "qualification" and game.race_mode == game.FLYING_200_MODE, "Real flying 200 qualification launched")
	if controller.state != "qualification":
		quit(1)
		return
	game.watts = 0.0
	game._begin_riding()
	for _step in 24000:
		if game._all_riders_finished(): break
		game.watts = 500.0
		if game.start_state == "RUN_UP":
			game.flying_start.step(game, 1.0 / 30.0)
		else:
			game.clock += 1.0 / 30.0
			game._advance_race(1.0 / 30.0)
	check(game._all_riders_finished(), "Qualification reaches the finish")
	controller.own_tick(game, 1.0)
	check(controller.state == "recovery" and controller.display.shown, "Qualification goes to recovery")
	check(controller.display.is_overview_open(), "The result and bracket open automatically after qualification")
	var bracket := controller.display.overview.find_child("TournamentBracket", true, false) as Control
	check(bracket != null and bracket.cards.size() == 8, "Every duel is visible in the overview bracket")
	controller.display.overview.confirmed.emit()
	var tournament: Dictionary = page.manager.state.active
	check(tournament.qualification.size() == 8, "Player plus seven measured AI estimates")
	if tournament.qualification.size() != 8:
		quit(1)
		return
	controller.request_start(game)
	for _i in range(10):
		if controller.state == "own": break
		controller.recovery_tick(game, 1.0 / 60.0)
	check(controller.state == "own" and game.race_mode == game.SPRINT_MODE, "Planner routes to a real own H2H")
	check(controller.session.metadata.get("sprint_tournament_id") == tournament.id, "Same live activity through transition")
	if controller.state != "own":
		quit(1)
		return
	var before: Dictionary = page.manager.next_heat()
	check(controller.leave(game), "Save and leave an uncompleted attempt")
	check(menu.page == 29 and page.manager.state.active.status == "paused", "Saved menu return")
	page.manager.load_session()
	check(page.manager.next_heat() == before, "Same uncompleted heat after reload")
	check(not game.get_viewport().disable_3d, "Leaving recovery restores 3D rendering")
	print("Sprint tournament flow: ", failures, " failures")
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)
