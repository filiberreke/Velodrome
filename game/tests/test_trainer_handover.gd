extends SceneTree
## The bridge answers at once, but the trainer follows a moment later. The game may not take that
## moment for somebody else's session, and it picks up again after the bridge itself let go.
const Client := preload("res://trainer_control.gd")
const LEASE := 5.0
const CHANGE_S := 0.3 ## Reset and a new mode take the real trainer a few tenths of a second.
var failures := 0
var server := PacketPeerUDP.new()
var client := Client.new()
var now := 100.0
var owner_until := -1.0
var applied_at := INF
var silent_until := -1.0
var shifts := 0
var bridge := {"started": true, "disabled": false, "simulation_supported": true, "aero_scale_supported": true, "waiting_for_feedback": false,
	"mode": "SIM", "desired_mode": "SIM", "target_w": 0, "desired_sim_backend": "resistance", "udp_owned": false, "release_confirmed": false, "reconnect_ready": false}

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("%s (%s %s)" % [message, client.phase, client.error])

func want(mode: String) -> void:
	bridge.desired_mode = mode
	applied_at = now + CHANGE_S

func let_go() -> void:
	bridge.merge({"udp_owned": false, "desired_sim_backend": "resistance", "reconnect_ready": true}, true)
	want("ERG")

func trainer_follows() -> void:
	if bridge.udp_owned and now >= owner_until: let_go()
	if now >= applied_at:
		applied_at = INF
		bridge.mode = "RELEASED" if bridge.desired_mode == "ERG" else "SIM"
		bridge.release_confirmed = bridge.mode == "RELEASED"

func answer() -> void:
	if now < silent_until: return
	while server.get_available_packet_count() > 0:
		var request: Dictionary = JSON.parse_string(server.get_packet().get_string_from_utf8())
		var code := ""
		match String(request.command):
			"set_mode":
				bridge.merge({"udp_owned": false, "reconnect_ready": false}, true)
				want(request.mode)
			"set_grade":
				if bridge.desired_mode != "SIM": code = "wrong_mode"
				else:
					bridge.merge({"udp_owned": true, "desired_sim_backend": "simulation"}, true)
					owner_until = now + LEASE
			"heartbeat":
				if not bridge.udp_owned: code = "no_lease"
				else: owner_until = now + LEASE
			"set_target_power":
				bridge.udp_owned = false
				want("ERG")
			"shift":
				if bridge.mode == "SIM" and bridge.desired_mode == "SIM": shifts += 1
				else: code = "wrong_mode"
		var status := bridge.duplicate(true)
		status["udp_owned_by_requester"] = bridge.udp_owned
		var reply := {"type": "ack" if code.is_empty() else "error", "ok": code.is_empty(), "code": code, "v": 1, "id": request.id, "state": status}
		server.set_dest_address("127.0.0.1", server.get_packet_port())
		server.put_packet(JSON.stringify(reply).to_utf8_buffer())

func ride(seconds: float, enabled := true) -> void:
	var until := now + seconds
	while now < until:
		trainer_follows()
		client.tick(enabled, 4.0, 1.0, now)
		OS.delay_msec(2)
		answer()
		OS.delay_msec(2)
		now += 0.05

func rides(where: String) -> void:
	check(client.error.is_empty() and client.phase == "ACTIVE" and client.owned and bridge.mode == "SIM", "Resistance " + where)
	var before := shifts
	client.shift(-1, now)
	ride(0.2)
	check(shifts == before + 1, "Gears " + where)

func _initialize() -> void:
	check(server.bind(0, "127.0.0.1") == OK, "Mock bridge")
	client.port = server.get_local_port()
	client.arm()
	ride(3.0)
	rides("at the start")
	for stall in [2.0, 3.1, 4.0, 4.9, 5.1, 9.0]: # The game stands still.
		now += stall
		ride(3.0)
		rides("after the game stood still for %.1f s" % stall)
	ride(0.05, false) # One missed packet, as on the rollers.
	client.arm()
	ride(3.0)
	rides("after one missed packet")
	let_go() # The bridge had no processor time and lost the trainer for a moment.
	ride(3.0)
	rides("after the bridge let go")
	silent_until = now + 7.0
	ride(10.0)
	rides("after a silent bridge")
	bridge.merge({"udp_owned": false, "desired_mode": "ERG", "mode": "ERG", "target_w": 200, "reconnect_ready": false}, true)
	ride(3.0)
	check(client.phase == "BLOCKED" and not client.owned and bridge.mode == "ERG", "A target set by somebody else is left alone")
	client.socket.close(); server.close()
	print("TRAINER_HANDOVER_OK" if failures == 0 else "TRAINER_HANDOVER_FAILED %d" % failures)
	quit(failures)
