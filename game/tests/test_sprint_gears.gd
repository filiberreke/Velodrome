extends SceneTree
## Shifting must keep working on the rollers, at the start line and in the player's own heat.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)

var failures := 0
var game: Game
var server := PacketPeerUDP.new()
var sample := 0
var signal_ok := true
## Same rules as the real bridge: gears exist only in active SIM mode.
var bridge := {"started": true, "disabled": false, "simulation_supported": true, "aero_scale_supported": true, "power_supported": true,
	"mode": "SIM", "desired_mode": "SIM", "desired_sim_backend": "resistance", "udp_owned": false, "release_confirmed": false}
var gear := 4

func _initialize() -> void: call_deferred("_run")

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func answer() -> void:
	while server.get_available_packet_count() > 0:
		var request: Dictionary = JSON.parse_string(server.get_packet().get_string_from_utf8())
		var reply := {"type": "ack", "ok": true, "v": 1, "id": request.id}
		match String(request.command):
			"set_mode":
				bridge.mode = request.mode; bridge.desired_mode = request.mode
				bridge.udp_owned = false; bridge.release_confirmed = false
			"set_grade":
				if bridge.desired_mode == "SIM":
					bridge.udp_owned = true; bridge.desired_sim_backend = "simulation"
				else:
					reply.type = "error"; reply.ok = false; reply.code = "wrong_mode"
			"set_target_power":
				bridge.mode = "RELEASED"; bridge.desired_mode = "ERG"
				bridge.udp_owned = false; bridge.release_confirmed = true
			"shift":
				if bridge.desired_mode == "SIM": gear = clampi(gear + int(request.direction), 1, 12)
				else: reply.type = "error"; reply.ok = false; reply.code = "wrong_mode"
		reply.state = bridge.duplicate(true)
		server.set_dest_address("127.0.0.1", server.get_packet_port())
		server.put_packet(JSON.stringify(reply).to_utf8_buffer())

func ride(seconds: float, tick: Callable) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < until:
		sample += 1
		game._process_bridge_packet({"type": "telemetry", "valid": signal_ok, "power_w": 180, "speed_kmh": 0.0, "cadence_rpm": 80,
			"sample_id": sample, "gear": gear if bridge.desired_mode == "SIM" else null})
		tick.call()
		OS.delay_msec(10)
		answer()
		await process_frame

func shifts(where: String) -> void:
	var before := gear
	var idle := func() -> void: pass
	game._keyboard_race_action("shift_up")
	await ride(0.1, idle)
	check(gear == before + 1, "Shift up " + where)
	game._keyboard_race_action("shift_down")
	await ride(0.1, idle)
	check(gear == before, "Shift down " + where)
	check(game.trainer_gear == str(gear), "Gear is known " + where)

func _run() -> void:
	root.size = Vector2i(1920, 1080)
	game = Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	check(server.bind(0, "127.0.0.1") == OK, "Mock bridge")
	game.trainer_control.port = server.get_local_port()
	var menu = game.setup_panel
	menu.show_sprint_tournament()
	var page = menu.sprint_tournament_page
	page.manager.store.folder = "user://test_sprint_gears/" + Crypto.new().generate_random_bytes(6).hex_encode()
	page.view = "new"
	page.refresh()
	page.settings.count = 8
	page.settings.preset = "short"
	page.settings.wins = page.Bracket.formats("short")
	page.settings.ai_mode = "fast"
	page._generate()
	page._start()
	await process_frame
	await process_frame
	var controller = game.sprint_controller
	check(controller.state == "qualification", "Qualification launched")
	var line := func() -> void: game._update_trainer_control()
	await ride(1.5, line)
	await shifts("at the start line of the qualification")
	game._begin_riding()
	await ride(1.5, line)
	await shifts("in the qualification")
	for _step in 24000:
		if game._all_riders_finished(): break
		game.watts = 500.0
		if game.start_state == "RUN_UP": game.flying_start.step(game, 1.0 / 30.0)
		else:
			game.clock += 1.0 / 30.0
			game._advance_race(1.0 / 30.0)
	controller.own_tick(game, 1.0)
	check(controller.state == "recovery", "On the rollers")
	var rollers := func() -> void: controller.recovery_tick(game, 1.0 / 60.0)
	await ride(2.0, rollers)
	await shifts("on the rollers")
	if "gear" in controller.display.bar:
		controller.display.refresh()
		check(controller.display.bar.gear.text == str(gear), "Gear in the bar below the rollers")
	else: check(false, "Gear in the bar below the rollers")
	signal_ok = false
	await ride(1.5, rollers)
	signal_ok = true
	await ride(2.0, rollers)
	await shifts("on the rollers after a lost signal")
	controller.display.overview.confirmed.emit()
	controller.request_start(game)
	for _i in range(10):
		if controller.state == "own": break
		controller.recovery_tick(game, 1.0 / 60.0)
	check(controller.state == "own", "Own heat")
	await ride(1.5, line)
	await shifts("at the start line of the heat")
	game._begin_riding()
	await ride(1.5, line)
	check(game.trainer_control.phase == "ACTIVE", "Trainer has resistance in the heat (%s)" % game.trainer_control.phase)
	await shifts("in the heat")
	controller.leave(game)
	print("SPRINT_GEARS_OK" if failures == 0 else "SPRINT_GEARS_FAILED %d" % failures)
	server.close()
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)
