extends SceneTree
## Building another stadium can freeze the game longer than the bridge waits. The ride goes on.
const Client := preload("res://trainer_control.gd")
const LEASE := 5.0
var failures := 0
var server := PacketPeerUDP.new()
var client := Client.new()
var owner_until := -1.0
var foreign := false
var bridge := {"started": true, "disabled": false, "simulation_supported": true, "aero_scale_supported": true,
	"mode": "SIM", "desired_mode": "SIM", "desired_sim_backend": "resistance", "udp_owned": false, "release_confirmed": false}

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func expire(now: float) -> void:
	if bridge.udp_owned and now >= owner_until:
		bridge.merge({"udp_owned": false, "mode": "RELEASED", "desired_mode": "ERG", "desired_sim_backend": "resistance", "release_confirmed": true, "reconnect_ready": true}, true)

func answer(now: float) -> void:
	while server.get_available_packet_count() > 0:
		var request: Dictionary = JSON.parse_string(server.get_packet().get_string_from_utf8())
		var code := ""
		match String(request.command):
			"set_mode": bridge.merge({"mode": request.mode, "desired_mode": request.mode, "udp_owned": false, "release_confirmed": false, "reconnect_ready": false}, true)
			"set_grade":
				if bridge.desired_mode != "SIM": code = "wrong_mode"
				else:
					bridge.merge({"udp_owned": true, "desired_sim_backend": "simulation"}, true)
					owner_until = now + LEASE
			"heartbeat":
				if not bridge.udp_owned: code = "no_lease"
				else: owner_until = now + LEASE
			"set_target_power": bridge.merge({"mode": "RELEASED", "desired_mode": "ERG", "udp_owned": false, "release_confirmed": true}, true)
		var status := bridge.duplicate(true)
		status["udp_owned_by_requester"] = bridge.udp_owned and not foreign
		var reply := {"type": "ack" if code.is_empty() else "error", "ok": code.is_empty(), "code": code, "v": 1, "id": request.id, "state": status}
		server.set_dest_address("127.0.0.1", server.get_packet_port())
		server.put_packet(JSON.stringify(reply).to_utf8_buffer())

func ride(from: float, seconds: float) -> float:
	var now := from
	while now < from + seconds:
		expire(now)
		client.tick(true, 4.0, 1.0, now)
		OS.delay_msec(2)
		answer(now)
		OS.delay_msec(2)
		now += 0.05
	return now

func _initialize() -> void:
	check(server.bind(0, "127.0.0.1") == OK, "Mock bridge")
	client.port = server.get_local_port()
	client.arm()
	var now := ride(100.0, 3.0)
	check(client.phase == "ACTIVE", "Riding")
	for stall in [2.0, 3.5, 4.9, 8.0, 25.0]:
		expire(now + stall)
		now = ride(now + stall, 3.0)
		check(client.error.is_empty() and client.phase == "ACTIVE" and client.owned, "Goes on after %.1f s (%s %s)" % [stall, client.phase, client.error])
	foreign = true
	now += 8.0
	bridge.merge({"udp_owned": true, "mode": "SIM", "desired_mode": "SIM"}, true)
	owner_until = INF
	now = ride(now, 2.0)
	check(client.error == "control_busy", "Another program that took over is left alone (%s)" % client.error)
	client.socket.close(); server.close()
	print("TRAINER_STALL_OK" if failures == 0 else "TRAINER_STALL_FAILED %d" % failures)
	quit(failures)
