extends SceneTree
## Shifting must keep working on the rollers, at the start line and in the player's own heat.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)

var failures := 0
var game: Game
var server := PacketPeerUDP.new()
var sample := 0
var signal_ok := true
const CHANGE_MS := 300 ## The bridge answers at once; the trainer follows a moment later.
var change_at := 0
## Same rules as the real bridge: gears exist only in active SIM mode.
var bridge := {"target_w": 0, "started": true, "disabled": false, "simulation_supported": true, "aero_scale_supported": true, "power_supported": true,
	"mode": "SIM", "desired_mode": "SIM", "desired_sim_backend": "resistance", "udp_owned": false, "release_confirmed": false}
var gear := 4

func _initialize() -> void: call_deferred("_run")

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func gears() -> bool: return bridge.mode == "SIM" and bridge.desired_mode == "SIM"

func answer() -> void:
	if change_at > 0 and Time.get_ticks_msec() >= change_at:
		change_at = 0
		bridge.mode = "RELEASED" if bridge.desired_mode == "ERG" else "SIM"
		bridge.release_confirmed = bridge.mode == "RELEASED"
	while server.get_available_packet_count() > 0:
		var request: Dictionary = JSON.parse_string(server.get_packet().get_string_from_utf8())
		var reply := {"type": "ack", "ok": true, "v": 1, "id": request.id}
		match String(request.command):
			"set_mode":
				bridge.desired_mode = request.mode; bridge.udp_owned = false
				change_at = Time.get_ticks_msec() + CHANGE_MS
			"set_grade":
				if bridge.desired_mode == "SIM":
					bridge.udp_owned = true; bridge.desired_sim_backend = "simulation"
				else:
					reply.type = "error"; reply.ok = false; reply.code = "wrong_mode"
			"set_target_power":
				bridge.desired_mode = "ERG"; bridge.udp_owned = false
				change_at = Time.get_ticks_msec() + CHANGE_MS
			"shift":
				if gears(): gear = clampi(gear + int(request.direction), 1, 12)
				else: reply.type = "error"; reply.ok = false; reply.code = "wrong_mode"
		reply.state = bridge.duplicate(true)
		server.set_dest_address("127.0.0.1", server.get_packet_port())
		server.put_packet(JSON.stringify(reply).to_utf8_buffer())

func ride(seconds: float, tick: Callable) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < until:
		sample += 1
		game._process_bridge_packet({"type": "telemetry", "valid": signal_ok, "power_w": 180, "speed_kmh": 0.0, "cadence_rpm": 80,
			"sample_id": sample, "gear": gear if gears() else null})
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

func press(button: String) -> void:
	for down in [true, false]:
		game._process_bridge_packet({"type": "controller_button", "source_button": button, "pressed": down})

## The arrows and A of the handlebar work the buttons below the rollers.
func _test_buttons(controller) -> void:
	var stage = controller.display
	var focus := func() -> Control: return root.gui_get_focus_owner()
	check(stage.is_overview_open(), "The result is open")
	press("A")
	press("A")
	check(not stage.is_overview_open(), "A closes the result")
	check(game._ride_context() == "rollers", "The handlebar belongs to the rollers")
	stage.refresh()
	stage._offer_focus()
	check(focus.call() == stage.start_button, "The next heat is offered first")
	var view: int = game.camera_mode
	press("SHIFT_UP_RIGHT")
	press("B")
	check(focus.call() == stage.start_button and not controller.start_requested and game.bikes[0].visible, "Shifting and B press nothing")
	var seen := {}
	for button in ["RIGHT", "RIGHT", "RIGHT", "RIGHT", "RIGHT", "RIGHT"]:
		seen[focus.call()] = true
		press(button)
	for item in [stage.start_button, stage.table_button, stage.end_button]: check(seen.has(item) or focus.call() == item, "Within reach: %s" % item.text)
	for i in 8: press("LEFT")
	check(focus.call() == stage.start_button, "And back again")
	check(game.camera_mode == view, "The arrows leave the race camera alone")
	stage.table_button.grab_focus()
	press("A")
	check(stage.is_overview_open(), "A opens the overview")
	press("B")
	check(not stage.is_overview_open(), "B closes it")
	stage.start_button.grab_focus()
	press("A")
	check(controller.start_requested, "A starts the next heat")
	controller.start_requested = false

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
	game.camera_mode = 2 # Through your own eyes.
	game._refresh_look_back()
	check(not game.bikes[0].visible, "You do not see yourself")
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
	check(game.bikes[0].visible, "Television shows the first rider as well")
	game._refresh_look_back()
	check(game.bikes[0].visible, "Also after looking back on the rollers")
	if "gear" in controller.display.bar:
		controller.display.refresh()
		check(controller.display.bar.gear.text == str(gear), "Gear in the bar below the rollers")
	else: check(false, "Gear in the bar below the rollers")
	_test_buttons(controller)
	signal_ok = false
	await ride(0.02, rollers)
	signal_ok = true
	await ride(2.0, rollers)
	await shifts("on the rollers after a single missed packet")
	signal_ok = false
	await ride(1.5, rollers)
	signal_ok = true
	await ride(2.0, rollers)
	await shifts("on the rollers after a lost signal")
	controller.request_start(game)
	for _i in range(10):
		if controller.state == "own": break
		controller.recovery_tick(game, 1.0 / 60.0)
	check(controller.state == "own", "Own heat")
	check(not game.bikes[0].visible and game.bikes[1].visible, "In your own heat you see the opponent, not yourself")
	await ride(1.5, line)
	await shifts("at the start line of the heat")
	game._begin_riding()
	await ride(1.5, line)
	check(game.trainer_control.phase == "ACTIVE", "Trainer has resistance in the heat (%s)" % game.trainer_control.phase)
	await shifts("in the heat")
	signal_ok = false
	await ride(1.5, line)
	signal_ok = true
	await ride(2.5, line)
	await shifts("in the heat after a lost signal")
	controller.leave(game)
	print("SPRINT_GEARS_OK" if failures == 0 else "SPRINT_GEARS_FAILED %d" % failures)
	server.close()
	game.queue_free()
	await process_frame
	quit(1 if failures else 0)
