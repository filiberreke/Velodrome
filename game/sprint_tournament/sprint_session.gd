extends RefCounted

const Venues := preload("res://venues/venue_catalog.gd")

var path := "user://sprint_tournament/session.json"
var metadata := {}
var samples: Array[Dictionary] = []
var elapsed := 0.0
var distance := 0.0
var previous_race_distance := 0.0
var power_mask := 0
var next_checkpoint := 5.0

func begin(tournament: Dictionary, game: Node) -> void:
	if not metadata.is_empty():
		return
	metadata = {
		"id": "sprint_" + Crypto.new().generate_random_bytes(16).hex_encode(),
		"kind": "free_ride", "sprint_tournament_id": tournament.id,
		"title": String(TranslationServer.translate("SPRINT_TOURNAMENT")),
		"started_unix": int(Time.get_unix_time_from_system()),
		"started_local": Time.get_datetime_string_from_system(false, true),
		"player_name": tournament.entrants[tournament.player].name,
		"analysis_references": preload("res://player_profile.gd").new().analysis_references(),
		"training_history": true,
	}
	metadata.merge(Venues.metadata(tournament.setup.venue))
	metadata.location = Venues.location(tournament.setup.venue)
	elapsed = 0.0
	distance = 0.0
	previous_race_distance = 0.0
	power_mask = 0
	next_checkpoint = 5.0
	samples.clear()
	_sample(game, 0.0, false)

func tick(game: Node, delta: float, own: bool) -> void:
	if metadata.is_empty(): return
	elapsed += delta
	var speed := 0.0
	if own:
		var progress: float = game._training_distance()
		distance += maxf(0.0, progress - previous_race_distance)
		previous_race_distance = progress
		speed = float(game.speeds[0]) * 3.6
	elif game.connected and game.trainer_ready:
		speed = maxf(0.0, game.trainer_speed_kmh)
		distance += speed * delta / 3.6
	if samples.is_empty() or elapsed - float(samples[-1].time_s) >= 1.0:
		_sample(game, speed, own)
	if elapsed >= next_checkpoint:
		if checkpoint():
			next_checkpoint = elapsed + 5.0

func _sample(game: Node, speed: float, own: bool) -> void:
	var real := bool(game.trainer_seen) and ((bool(game.connected) and bool(game.trainer_ready)) or bool(game._power_hold_active()))
	if not real and game.trainer_seen:
		samples.append({"time_s": elapsed, "distance_m": distance, "game_speed_kmh": speed, "dropout": true})
		return
	power_mask |= (2 if game.trainer_virtual else 1) if real else 4
	samples.append({
		"time_s": elapsed, "distance_m": distance, "power_w": float(game.watts) if real or own else 0.0,
		"game_speed_kmh": speed, "trainer_speed_kmh": float(game.trainer_speed_kmh) if real else -1.0,
		"cadence_rpm": float(game.cadence) if real else -1.0, "heart_rate_bpm": game.trainer_heart_rate_bpm if real else null,
		"power_virtual": real and game.trainer_virtual, "power_held": real and game._power_hold_active(),
	})

func checkpoint() -> bool:
	if metadata.is_empty() or power_mask & 3 == 0:
		return true
	var filename := ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(filename.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(filename + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": 1, "metadata": metadata, "samples": samples, "mask": power_mask}))
	file.flush()
	var error := file.get_error()
	file.close()
	return error == OK and DirAccess.rename_absolute(filename + ".tmp", filename) == OK

func restore(uploads: Node) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("version") != 1 or not data.get("metadata") is Dictionary or not data.get("samples") is Array:
		return ""
	metadata = data.metadata
	samples.assign(data.samples)
	power_mask = int(data.get("mask", 0))
	if not samples.is_empty():
		elapsed = float(samples[-1].time_s)
		distance = float(samples[-1].distance_m)
	return finish(uploads)

func finish(uploads: Node) -> String:
	if metadata.is_empty():
		return ""
	var id := ""
	if power_mask & 3 != 0 and samples.size() >= 2:
		metadata["duration_s"] = elapsed
		metadata["distance_m"] = distance
		metadata["final"] = true
		metadata["ended_unix"] = int(metadata.started_unix) + roundi(elapsed)
		metadata["control_mode"] = "trainer"
		metadata["power_source"] = "physical" if power_mask == 1 else "mixed" if power_mask & 1 else "manual"
		metadata["trainer_virtual"] = power_mask & 2 != 0
		metadata["fit_eligible"] = true
		id = uploads.capture(metadata, samples, false)
		if id.is_empty():
			return ""
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	metadata.clear()
	samples.clear()
	return id
