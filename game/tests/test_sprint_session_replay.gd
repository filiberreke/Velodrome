extends SceneTree

const Session := preload("res://sprint_tournament/sprint_session.gd")
const Replay := preload("res://sprint_tournament/sprint_replay.gd")
const Venues := preload("res://venues/venue_catalog.gd")

class RiderFeed extends Node:
	var trainer_seen := true
	var connected := true
	var trainer_ready := true
	var trainer_virtual := false
	var trainer_speed_kmh := 36.0
	var cadence := 82.0
	var watts := 170.0
	var trainer_heart_rate_bpm := 127
	var speeds := [10.0, 25.0]
	var clock := 0.0
	var distances := [0.0, 0.0]
	var lane_offsets := [1.18, 2.38]
	var ai_power_w := [0.0, 900.0]
	var finish_times := [23.0, 24.0]
	var coast_distances: Array:
		get: return distances
	var coast_speeds: Array:
		get: return speeds
	var race_laps := 3
	var sprint_event := {}
	var sprint_controller := {"heat": {}}
	var rider_identities := [{"id": "player", "jersey": {"skin_color": "#bd835d"}}, {"id": "opponent"}]
	var venue = Venues.default_venue()
	func _training_distance() -> float: return distances[0]
	func _power_hold_active() -> bool: return false

class Uploads extends Node:
	var uploads := 0
	var activity := {}
	var samples: Array[Dictionary] = []
	func capture(metadata: Dictionary, rows: Array[Dictionary], gps: bool) -> String:
		uploads += 1
		assert(not gps)
		activity = metadata.duplicate(true)
		samples.assign(rows.duplicate(true))
		return metadata.id

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var game := RiderFeed.new()
	var uploads := Uploads.new()
	var session := Session.new()
	session.path = "user://test_sprint_session/" + Crypto.new().generate_random_bytes(5).hex_encode() + ".json"
	var tournament := {"id": "test", "player": "player", "entrants": {"player": {"name": "Test"}}, "setup": {"venue": "gent"}}
	session.begin(tournament, game)
	var activity_id: String = session.metadata.id
	game.distances[0] = 15.0
	session.tick(game, 1.0, true)
	game.watts = 154.0
	session.tick(game, 1.0, false)
	session.tick(game, 1.0, false)
	assert(session.distance == 35.0)
	assert(uploads.uploads == 0 and session.checkpoint())
	var restored := Session.new()
	restored.path = session.path
	assert(restored.restore(uploads) == activity_id and uploads.uploads == 1)
	assert(uploads.activity.duration_s == 3.0 and uploads.samples[-1].distance_m == 35.0)
	assert(uploads.samples[-1].power_w == 154.0 and uploads.samples[-1].heart_rate_bpm == 127)
	assert(restored.restore(uploads).is_empty() and uploads.uploads == 1)
	restored.begin(tournament, game)
	assert(restored.metadata.id != activity_id)
	var replay := Replay.new()
	var id := "test_" + Crypto.new().generate_random_bytes(6).hex_encode()
	for i in range(10):
		game.clock = float(i) / Replay.HZ
		game.distances.assign([game.clock * 10.0, game.clock * 9.0])
		replay.record(game)
	assert(replay.write(id, game))
	var clip := replay.read(id)
	assert(clip.frames.size() == Replay.STRIDE * 10 and clip.riders[0].jersey.skin_color == "#bd835d")
	replay.apply(game, clip.frames, 0.175, 0)
	assert(absf(game.distances[0] - 1.75) < 0.001 and absf(game.distances[1] - 1.575) < 0.001)
	assert(game.finish_times == [23.0, 24.0] and uploads.uploads == 1)
	assert(replay.read("missing").is_empty())
	game.free()
	uploads.free()
	print("PASS sprint session and replay: monotone trainer samples, once-only recovery, interpolation")
	quit()
