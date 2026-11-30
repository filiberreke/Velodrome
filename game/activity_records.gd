extends RefCounted

const Catalog := preload("res://performance_catalog.gd")
const Scores := preload("res://omnium/omnium_scoring.gd")
const Venues := preload("res://venues/venue_catalog.gd")
var store
var pursuit := preload("res://performance_records.gd").new()
var flying := preload("res://flying_lap_records.gd").new()

func _init(activities) -> void:
	store = activities

func candidates(omniums: Array = [], only_mode: int = -1) -> Array:
	var entries: Array = store.all().filter(func(entry): return entry.get("kind") == "race" and (only_mode < 0 or int(entry.get("race_mode", -1)) == only_mode))
	if only_mode == 9:
		entries.append_array(_legacy_flying())
		return entries
	pursuit.import_saved()
	for entry in pursuit._read():
		if not str(entry.get("activity_ref", "")).is_empty() and not store.load_activity(entry.activity_ref).is_empty(): continue
		if not store.load_activity(str(entry.id)).is_empty(): continue
		var legacy := _legacy_time(entry, int(entry.mode), "pursuit")
		if int(entry.mode) == 5: legacy.team_size = int(entry.team_size)
		entries.append(legacy)
	for entry in preload("res://time_trial_records.gd").new().all_rides():
		if not str(entry.get("activity_ref", "")).is_empty() and not store.load_activity(entry.activity_ref).is_empty(): continue
		var legacy := _legacy_time(entry, 7, "time_trial")
		legacy.start_type = str(entry.get("start_type", "standing"))
		entries.append(legacy)
	entries.append_array(_legacy_flying())
	var by_id := {}
	for entry in entries: by_id[entry.id] = entry
	for tournament in omniums:
		var overall := _omnium_record(tournament, by_id)
		if not overall.is_empty(): entries.append(overall)
	return entries

func _legacy_flying() -> Array:
	var entries := []
	for id in Venues.available_ids():
		for leadout in [false, true]:
			var best: float = flying.best(id, leadout)
			if best <= 0: continue
			var entry := {"id":"legacy_flying_%s_%s" % [id, leadout], "kind":"race",
				"race_mode":9, "venue_id":id, "start_type":"flying", "leadout":leadout,
				"event_distance_m":roundi(Venues.resolved(id).lap_length_m), "geometry_version":1,
				"result":{"finish_seconds":best}, "legacy_record":true}
			entries.append(entry)
	return entries

func best(entries: Array) -> Array[Dictionary]:
	var winners := {}
	var excluded: Dictionary = _exclusions()
	for entry in entries:
		var mode := int(entry.get("race_mode", -1))
		var category := Catalog.category(entry)
		var ignored: Dictionary = excluded.get(category, {})
		if ignored.has(entry.id): continue
		var result: Dictionary = entry.get("result", {})
		for metric in Catalog.RULES.get(mode, []):
			if not result.has(metric): continue
			var key: String = category + "/" + metric
			var value := float(result[metric])
			if not is_finite(value) or (metric != "points" and value <= 0): continue
			if not winners.has(key) or _better(entry, value, winners[key], metric):
				winners[key] = {"entry":entry, "metric":metric, "value":value}
	var output: Array[Dictionary] = []
	output.assign(winners.values())
	output.sort_custom(func(a, b):
		var first := Catalog.category(a.entry)
		var second := Catalog.category(b.entry)
		return a.metric < b.metric if first == second else first < second)
	return output

func reset_category(category: String, entries: Array) -> bool:
	var excluded := _exclusions()
	var ids: Dictionary = excluded.get(category, {})
	for entry in entries:
		if Catalog.category(entry) == category: ids[entry.id] = true
	excluded[category] = ids
	# Replacement is atomic. The existing exclusions survive a partial write.
	return store._write_payload(store.folder.path_join("record-resets.state"), JSON.stringify(excluded).to_utf8_buffer())

func _exclusions() -> Dictionary:
	var filename: String = store.folder.path_join("record-resets.state")
	if not FileAccess.file_exists(filename): return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
	return data if data is Dictionary else {}

static func _better(entry: Dictionary, value: float, previous: Dictionary, metric: String) -> bool:
	if value != float(previous.value):
		return value > float(previous.value) if metric == "points" else value < float(previous.value)
	var stamp := float(entry.get("ended_unix", entry.get("started_unix", 0)))
	var previous_stamp := float(previous.entry.get("ended_unix", previous.entry.get("started_unix", 0)))
	return str(entry.id) < str(previous.entry.id) if stamp == previous_stamp else stamp < previous_stamp

static func _legacy_time(entry: Dictionary, mode: int, origin: String) -> Dictionary:
	var id := str(entry.get("id", JSON.stringify(entry).sha256_text()))
	return {"id":"legacy_%s_%s" % [origin, id], "kind":"race", "race_mode":mode,
		"venue_id":entry.get("venue_id", Venues.DEFAULT_ID), "geometry_version":entry.get("geometry_version", 1),
		"event_distance_m":int(entry.distance_m), "ended_unix":entry.get("finished_at", 0),
		"result":{"finish_seconds":entry.seconds}, "legacy_record":true, "player_name":entry.get("player_name", "")}

static func _omnium_record(tournament: Dictionary, by_id: Dictionary) -> Dictionary:
	if tournament.get("status") != "completed" or tournament.get("results", []).size() != 4: return {}
	var player := ""
	for rider in tournament.riders:
		if rider.get("is_player", false): player = str(rider.id)
	if player.is_empty(): return {}
	var totals := Scores.totals(tournament.riders, tournament.results)
	var rank := 1
	for rider in tournament.riders:
		if str(rider.id) != player and Scores.compare(str(rider.id), player, totals, tournament.results) < 0: rank += 1
	var sources := {}
	for i in range(tournament.results.size()):
		var ref := omnium_activity_id(tournament, tournament.results[i], i)
		sources[Catalog.source(by_id.get(ref, {}))] = true
	var source := "unknown"
	if sources.size() == 1: source = str(sources.keys()[0])
	elif sources.has("mixed") or (sources.has("physical") and sources.has("manual")): source = "mixed"
	return {"id":"omnium_" + str(tournament.id), "kind":"race", "race_mode":10,
		"venue_id":tournament.get("venue_id", Venues.DEFAULT_ID), "geometry_version":tournament.get("geometry_version", 1),
		"format":tournament.format, "difficulty":tournament.strength, "participants":tournament.riders.size(),
		"power_source":source, "ended_unix":tournament.get("ended", 0), "result":{"rank":rank, "points":totals[player]},
		"omnium_record":str(tournament.id)}

static func omnium_activity_id(tournament: Dictionary, result: Dictionary, index: int) -> String:
	var ref := str(result.get("activity_id", ""))
	if not ref.is_empty(): return ref
	var key := "%s/%d/%s" % [tournament.id, index, result.get("attempt_id", "")]
	return "omnium_part_" + key.sha256_text()
