extends SceneTree
## Road gears outside the stadium, track gears on the boards and with an older bridge.
const Client := preload("res://trainer_control.gd")
class Ride extends Node3D:
	var outside := false
class Stadium extends Node3D:
	var trainer_control = Client.new()
class Source:
	var road: Array[bool] = []
	func drive_trainer(client, _enabled, _grade, _aero, _now) -> void: road.append(client.road_cassette)
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func client_for(supported: bool) -> RefCounted:
	var client := Client.new()
	client.port = 9 # Nobody answers; only the outgoing request matters.
	client.enabled_before = true
	client.phase = "READY"
	client.last_status = 1000.0
	client.state = {"desired_mode": "SIM", "road_cassette_supported": supported}
	return client

func ask(client: RefCounted, road: bool, now: float) -> Dictionary:
	client.pending = {}
	client.road_cassette = road
	client.tick(true, 5.0, 1.0, now)
	return client.pending.get("packet", {})

func _initialize() -> void:
	var client := client_for(true)
	check(ask(client, false, 1000.0).get("cassette") == "track", "Track gears on the boards")
	check(ask(client, false, 1000.3).is_empty(), "Nothing new to send")
	check(ask(client, true, 1000.6).get("cassette") == "road", "Leaving the stadium changes gears at an equal grade")
	check(ask(client, true, 1000.9).is_empty(), "Sent once")
	client.owned = true
	client.release(1001.0)
	check(not client.road_cassette, "The next session starts with track gears")
	var old := client_for(false)
	check(not ask(old, true, 1000.0).has("cassette"), "An older bridge never sees the new field")
	check(ask(old, true, 1000.3).is_empty(), "And is not flooded")
	var scene = load("res://piste_exercise_environment.gd").new()
	var stadium := Stadium.new()
	var ride := Ride.new()
	var source := Source.new()
	scene.game = stadium
	scene._drive_trainer(source, true, true, 0.0)
	scene.tour = ride
	scene._drive_trainer(source, true, true, 0.0)
	ride.outside = true
	scene._drive_trainer(source, true, true, 0.0)
	ride.outside = false
	scene._drive_trainer(source, true, true, 0.0)
	check(source.road == [false, false, true, false], "Road gears only while riding outside %s" % [source.road])
	scene.free(); stadium.free(); ride.free()
	client.socket.close(); old.socket.close()
	print("ROAD_CASSETTE_OK" if failures == 0 else "ROAD_CASSETTE_FAILED %d" % failures)
	quit(failures)
