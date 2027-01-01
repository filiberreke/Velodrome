extends RefCounted
## Immutable FIT files and atomic, independently recoverable upload receipts.
var folder := "user://activities"
var synced_folder := ""
var error := ""
var indexed_folder := ""
var index: Dictionary = {}
var ordered: Array[Dictionary] = []
var index_dirty := true

const Storage := preload("res://player_storage.gd")
const SyncRide := preload("res://atproto_ride.gd")
const Metrics := preload("res://activity_metrics.gd")
const Analysis := preload("res://ride_analysis.gd")
const PowerRecords := preload("res://ride_power_records.gd")
const PlayerProfile := preload("res://player_profile.gd")
const LoadingScreen := preload("res://loading_screen.gd")
const POWER_RECORD_RESET := "power_records"
var power_records := PowerRecords.new()
var power_records_folder := ""
var pending_power_records := {}
var power_record_reset := {}
var power_profile := PlayerProfile.new()
var power_account := ""
var legacy_power_account := ""
var saved_power_records := {}

func path(id: String, extension: String = "json") -> String:
	if id.is_empty() or id != id.validate_filename() or id.contains(".."): return ""
	var destination := folder
	if id.begins_with("atproto-v-"):
		if synced_folder.is_empty() or id.length() != 74 or not id.substr(10).is_valid_hex_number(): return ""
		destination = synced_folder
	if id.begins_with("atproto-poc-"):
		if synced_folder.is_empty() or id != "atproto-poc-" + synced_folder.get_file(): return ""
		destination = synced_folder
	return destination.path_join(id + "." + extension)

func load_activity(id: String) -> Dictionary:
	var filename := path(id)
	if filename.is_empty() or (not FileAccess.file_exists(filename) and not FileAccess.file_exists(filename + ".bak")): return {}
	for suffix in ["", ".bak"]:
		if not FileAccess.file_exists(filename + suffix): continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename + suffix))
		if data is Dictionary and data.get("version") == 1 and data.get("id") == id:
			if Storage.local_id == Storage.LEGACY and not str(data.get("sync_owner", "")).is_empty(): return {}
			if suffix == ".bak" and data.get("status") not in ["uploaded", "unavailable"] and str(data.get("upload_id", "")).is_empty():
				data.status = "uncertain"
				data["submitted_at"] = FileAccess.get_modified_time(filename + suffix)
			if data.get("trainer_distance_version", 0) == 0 and data.get("kind") in ["erg_workout", "ftp_test"]:
				var rows := _native_samples(id)
				if Metrics.restore_trainer_distances(rows):
					data.distance_m = rows[-1].distance_m
			return data
	return {}

func save(activity: Dictionary) -> bool:
	error = ""
	var filename := path(str(activity.get("id", "")))
	if filename.is_empty(): return false
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(filename.get_base_dir())) != OK: return false
	var file := FileAccess.open(filename + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(activity)); file.flush()
	var result := file.get_error(); file.close()
	if result != OK: return false
	if FileAccess.file_exists(filename):
		var previous := JSON.new()
		if previous.parse(FileAccess.get_file_as_string(filename)) == OK and previous.data is Dictionary:
			if DirAccess.copy_absolute(filename, filename + ".bak") != OK: return false
	if DirAccess.rename_absolute(filename + ".tmp", filename) != OK: return false
	if indexed_folder == folder:
		index[activity.id] = activity.duplicate(true)
		index_dirty = true
	if power_records_folder == folder:
		_observe_power_record(activity, Time.get_unix_time_from_system())
		save_power_records()
	return true

func capture(metadata: Dictionary, samples: Array[Dictionary], gps: bool = true) -> Dictionary:
	var id := str(metadata.get("id", ""))
	var existing := load_activity(id)
	if not existing.is_empty() and existing.status != "unavailable":
		return existing
	if path(id).is_empty(): return {}
	var activity := existing
	activity.merge(metadata, true)
	activity.merge({"version":1, "status":"unavailable", "upload_id":"", "activity_id":"", "attempts":0, "retry_at":0}, true)
	activity.merge(Metrics.summary(samples))
	if not samples.is_empty():
		if not save_samples(id, samples) and metadata.get("training_history", false): return {}
		activity["has_metrics_summary"] = true
		if activity.get("final", true):
			activity["best_power_w"] = Metrics.best_average_power(samples, Analysis.WINDOWS)
			activity["best_power_w_version"] = Analysis.VERSION
	if not activity.has("ended_unix") and int(activity.get("started_unix", 0)) > 0 and activity.has("duration_s"):
		activity.ended_unix = int(activity.started_unix) + float(activity.duration_s)
	var fit_eligible: bool = metadata.get("fit_eligible", true)
	if (fit_eligible or metadata.get("export_only", false)) and samples.size() >= 2 and int(activity.get("started_unix", 0)) > 0:
		activity["with_gps"] = gps
		if gps and activity.get("location", {}).is_empty():
			activity["location"] = {"latitude":53.0, "longitude":-30.0, "virtual":true}
		var payload := preload("res://fit_export.gd").build(samples, int(activity.started_unix), gps, activity.get("location", {}), _fit_laps(activity))
		if not payload.is_empty() and _write_payload(path(id, "fit"), payload) and fit_eligible:
			activity.status = "pending"
	if not save(activity): return {}
	if PowerRecords.eligible(activity):
		prepare_power_records()
	return activity

## Laps of the trainings on the track; a race keeps one lap.
func _fit_laps(activity: Dictionary) -> Array:
	return activity.get("laps", []) if preload("res://piste_report.gd").covers(activity) else []

func _write_payload(filename: String, payload: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(filename.get_base_dir())) != OK: return false
	var file := FileAccess.open(filename + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(payload)
	file.flush()
	var result := file.get_error()
	file.close()
	return result == OK and DirAccess.rename_absolute(filename + ".tmp", filename) == OK

func save_samples(id: String, samples: Array) -> bool:
	var filename := path(id, "samples")
	if filename.is_empty(): return false
	var activity := load_activity(id)
	if activity.has("best_power_w_version"):
		# Invalidate the stored curve before replacing its source, including for interrupted writes.
		activity.erase("best_power_w_version")
		if not save(activity): return false
	var written := _write_payload(filename, JSON.stringify(samples).to_utf8_buffer())
	if written and FileAccess.file_exists(path(id, "analysis")): DirAccess.remove_absolute(path(id, "analysis"))
	return written

func _native_samples(id: String) -> Array:
	var filename := path(id, "samples")
	if FileAccess.file_exists(filename):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
		if data is Array: return data
	return []

func samples_for(id: String) -> Array:
	var rows := _native_samples(id)
	if not rows.is_empty():
		if id.begins_with("erg_") or id.begins_with("ftp_"):
			Metrics.restore_trainer_distances(rows)
		return Metrics.filled(rows)
	return Metrics.filled(Metrics.fit_samples(path(id, "fit")))

func best_power_for(entry: Dictionary) -> Dictionary:
	if entry.get("best_power_w_version") == Analysis.VERSION:
		return entry.get("best_power_w", {})
	return analysis_for(entry, null, true).get("curve", {})

func set_power_account(account: String, legacy_account: String) -> void:
	if power_account == account and legacy_power_account == legacy_account: return
	power_account = account
	legacy_power_account = legacy_account
	power_records_folder = ""

func migrate_profile_power(account: String, initial_account: String) -> bool:
	var legacy := PlayerProfile.new()
	legacy.path = Storage.shared_path("config/rider_profile.cfg")
	if not FileAccess.file_exists(legacy.path):
		legacy.path = Storage.shared_path("rider_profile.cfg")
	var old_state := Storage.shared_path("activities/record-resets.state")
	var exclusions: Variant = JSON.parse_string(FileAccess.get_file_as_string(old_state)) if FileAccess.file_exists(old_state) else {}
	var key := POWER_RECORD_RESET + "_" + account.sha256_text()
	var reset: Dictionary = exclusions.get(key, {}) if exclusions is Dictionary else {}
	if reset.is_empty() and account == initial_account and exclusions is Dictionary:
		reset = exclusions.get(POWER_RECORD_RESET, {})
	var reset_ms := maxi(legacy.power_reset_at(account), roundi(float(reset.get("at", 0)) * 1000))
	var records := legacy.all_time_power(account)
	if records.is_empty() and reset_ms == 0: return true
	if reset_ms > 0:
		var scoped := record_exclusions()
		var current: Dictionary = scoped.get(key, {})
		if roundi(float(current.get("at", 0)) * 1000) < reset_ms:
			scoped[key] = {"at":float(reset_ms) / 1000.0, "ids":reset.get("ids", {})}
			if not _write_payload(folder.path_join("record-resets.state"), JSON.stringify(scoped).to_utf8_buffer()):
				return false
	var scoped_reset := roundi(float(record_exclusions().get(key, {}).get("at", 0)) * 1000)
	var profile_reset := power_profile.power_reset_at(account)
	if scoped_reset > reset_ms or profile_reset > reset_ms: return true
	var combined := power_profile.all_time_power(account) if profile_reset == reset_ms else {}
	for duration in records:
		var effort: Dictionary = records[duration]
		var current: Dictionary = combined.get(duration, {})
		if roundi(float(effort.at) * 1000) < reset_ms: continue
		if current.is_empty() or _power_record_precedes(effort, current): combined[duration] = effort
	return power_profile.save_all_time_power(account, combined, reset_ms) == OK

func _power_reset_key() -> String:
	return POWER_RECORD_RESET if power_account.is_empty() else POWER_RECORD_RESET + "_" + power_account.sha256_text()

func prepare_power_records() -> void:
	if power_records_folder == folder: return
	power_records_folder = folder
	power_records = PowerRecords.new()
	pending_power_records.clear()
	saved_power_records = power_profile.all_time_power(power_account)
	var resets := record_exclusions()
	var legacy: Dictionary = resets.get(POWER_RECORD_RESET, {}) if power_account == legacy_power_account else {}
	power_record_reset = resets.get(_power_reset_key(), legacy)
	if power_profile.power_reset_at(power_account) != power_reset_ms():
		saved_power_records.clear()
		power_profile.save_all_time_power(power_account, {}, power_reset_ms())
	var now := Time.get_unix_time_from_system()
	for activity in all():
		LoadingScreen.keep_alive()
		_observe_power_record(activity, now)
	save_power_records()

func save_power_records() -> void:
	var overall: Dictionary = power_records.periods(Time.get_unix_time_from_system())[0]
	_merge_all_time_power(overall)

func power_reset_ms() -> int:
	return roundi(float(power_record_reset.get("at", 0)) * 1000)

func _merge_all_time_power(records: Dictionary) -> bool:
	var highest := saved_power_records.duplicate(true)
	for duration in records:
		var effort: Dictionary = records[duration]
		var current: Dictionary = highest.get(duration, {})
		if roundi(float(effort.at) * 1000) < power_reset_ms(): continue
		if current.is_empty() or _power_record_precedes(effort, current):
			highest[duration] = effort
	if highest == saved_power_records: return true
	if power_profile.save_all_time_power(power_account, highest, power_reset_ms()) != OK: return false
	saved_power_records = highest
	return true

func _power_record_precedes(a: Dictionary, b: Dictionary) -> bool:
	var a_watts := roundi(float(a.watts) * 1000)
	var b_watts := roundi(float(b.watts) * 1000)
	if a_watts != b_watts: return a_watts > b_watts
	var a_at := roundi(float(a.at) * 1000)
	var b_at := roundi(float(b.at) * 1000)
	if a_at != b_at: return a_at < b_at
	var a_id := SyncRide.power_record_ride_id(str(a.id))
	var b_id := SyncRide.power_record_ride_id(str(b.id))
	if a_id != b_id: return a_id < b_id
	var a_date := str(a.get("local_date", "")).left(10)
	var b_date := str(b.get("local_date", "")).left(10)
	return a_date.length() == 10 and (b_date.length() != 10 or a_date < b_date)

func receive_power_records(value: Dictionary) -> bool:
	prepare_power_records()
	var reset_at := int(value.resetAtMs)
	if reset_at < power_reset_ms(): return true
	if reset_at > power_reset_ms():
		var exclusions := record_exclusions()
		exclusions[_power_reset_key()] = {"at":float(reset_at) / 1000.0, "ids":{}}
		if not _write_payload(folder.path_join("record-resets.state"), JSON.stringify(exclusions).to_utf8_buffer()):
			return false
		power_records_folder = ""
		prepare_power_records()
	var rows := {}
	for effort in value.efforts:
		rows[str(int(effort.durationSeconds))] = {
			"watts":float(effort.averagePowerMilliwatts) / 1000.0, "at":float(effort.recordedAtMs) / 1000.0,
			"id":"atproto-" + str(effort.rideId), "local_date":str(effort.get("localDate", ""))}
	return _merge_all_time_power(rows)

func _observe_power_record(activity: Dictionary, now: float) -> void:
	var eligible := power_record_eligible(activity)
	if eligible and activity.get("best_power_w_version") != Analysis.VERSION:
		pending_power_records[activity.id] = true
	else:
		pending_power_records.erase(activity.id)
	if eligible:
		power_records.observe(activity, now)
	else:
		power_records.forget(activity.id)

func power_record_eligible(activity: Dictionary) -> bool:
	if not _belongs_to_power_account(activity): return false
	if not power_record_reset.is_empty():
		if power_record_reset.ids.has(activity.id): return false
		var started: Variant = activity.get("started_unix")
		if not Analysis.number(started) or float(started) <= 0.0:
			started = activity.get("ended_unix")
		if not Analysis.number(started) or float(started) < power_record_reset.at: return false
	return PowerRecords.eligible(activity)

func _belongs_to_power_account(activity: Dictionary) -> bool:
	if activity.get("synced_activity", false): return not power_account.is_empty()
	if activity.has("sync_owner"): return activity.sync_owner == power_account
	return power_account.is_empty() or power_account == legacy_power_account

func reset_power_records() -> bool:
	prepare_power_records()
	var exclusions := record_exclusions()
	var ids: Dictionary = power_record_reset.get("ids", {}).duplicate()
	for activity in all():
		if _belongs_to_power_account(activity): ids[activity.id] = true
	exclusions[_power_reset_key()] = {"at": floorf(Time.get_unix_time_from_system()), "ids": ids}
	if not _write_payload(folder.path_join("record-resets.state"), JSON.stringify(exclusions).to_utf8_buffer()):
		return false
	power_records_folder = ""
	prepare_power_records()
	return true

func backfill_power_record(id: String) -> void:
	if not pending_power_records.has(id): return
	var activity := load_activity(id)
	if activity.is_empty():
		pending_power_records.erase(id)
		return
	activity["best_power_w"] = best_power_for(activity)
	activity["best_power_w_version"] = Analysis.VERSION
	if not save(activity):
		# The calculated measurements are still available for this session.
		_observe_power_record(activity, Time.get_unix_time_from_system())

func analysis_for(entry: Dictionary, samples: Variant = null, with_curve: bool = false) -> Dictionary:
	var id := str(entry.get("id", ""))
	var filename := path(id, "analysis")
	if filename.is_empty(): return {}
	var signature := [Analysis.VERSION, Analysis.references(entry), entry.get("power_source"),
		entry.get("demo", false), entry.get("duration_s"), entry.get("best_power_w", {})]
	if entry.get("kind") in ["erg_workout", "ftp_test"]:
		signature.append("trainer_distance_v1")
	for extension in ["samples", "fit"]:
		var source := path(id, extension)
		if FileAccess.file_exists(source):
			var file := FileAccess.open(source, FileAccess.READ)
			signature.append([FileAccess.get_modified_time(source), file.get_length() if file != null else -1])
		else:
			signature.append(null)
	var key := JSON.stringify(signature).sha256_text()
	var data := {}
	var cached_summary := false
	if FileAccess.file_exists(filename):
		var cached: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
		if cached is Dictionary and cached.get("key") == key and cached.get("data") is Dictionary:
			if not with_curve or cached.data.has("curve"): return cached.data
			data = cached.data
			cached_summary = true
	var readings: Array = samples_for(id) if samples == null else samples
	if not cached_summary: data = Analysis.calculate(entry, readings)
	if with_curve:
		data["curve"] = Metrics.best_average_power(readings, Analysis.WINDOWS)
		data.curve.merge(entry.get("best_power_w", {}))
	_write_payload(filename, JSON.stringify({"key":key, "data":data}).to_utf8_buffer())
	return data

func all() -> Array[Dictionary]:
	if indexed_folder != folder:
		indexed_folder = folder
		index.clear()
		index_dirty = true
		var directory := DirAccess.open(folder)
		if directory != null:
			for filename in directory.get_files():
				if not filename.ends_with(".json") and not filename.ends_with(".json.bak"): continue
				var id := filename.trim_suffix(".bak").get_basename()
				if index.has(id): continue
				LoadingScreen.keep_alive()
				var entry := load_activity(id)
				if not entry.is_empty(): index[id] = entry
		if not synced_folder.is_empty():
			var id := "atproto-poc-" + synced_folder.get_file()
			var entry := load_activity(id)
			if not entry.is_empty(): index[id] = entry
			var remote := DirAccess.open(synced_folder)
			if remote != null:
				var own := {}
				for own_id in index: own["atproto-" + SyncRide.ride_id(own_id)] = true
				for filename in remote.get_files():
					if not filename.begins_with("atproto-v-") or not filename.ends_with(".json"): continue
					var synced_id := filename.get_basename()
					if own.has(synced_id): continue
					LoadingScreen.keep_alive()
					var synced := load_activity(synced_id)
					if not synced.is_empty(): index[synced_id] = synced
	if index_dirty:
		ordered.assign(index.values())
		ordered.sort_custom(func(a, b):
			var first := float(a.get("started_unix", a.get("ended_unix", 0)))
			var second := float(b.get("started_unix", b.get("ended_unix", 0)))
			return first < second if first != second else str(a.id) < str(b.id))
		index_dirty = false
	return ordered.duplicate()

func ensure_trainer_fit(entry: Dictionary) -> bool:
	var id := str(entry.id)
	var filename := path(id, "fit")
	if FileAccess.file_exists(filename): return true
	var original := path(id, "samples")
	if not FileAccess.file_exists(original): return false
	var file := FileAccess.open(original, FileAccess.READ)
	if file == null or file.get_length() > 52428800: return false
	var raw: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not raw is Array or raw.size() < 2: return false
	var samples: Array[Dictionary] = []
	for row in raw:
		if not row is Dictionary or not row.has("time_s") or not row.has("distance_m"): return false
		samples.append(row)
	var gps := bool(entry.get("with_gps", true))
	entry["with_gps"] = gps
	var location: Dictionary = entry.get("location", {})
	if location.is_empty() and entry.has("venue_id"):
		location = preload("res://venues/venue_catalog.gd").location(str(entry.venue_id))
	var payload := preload("res://fit_export.gd").build(samples, int(entry.started_unix), gps, location, _fit_laps(entry))
	return not payload.is_empty() and _write_payload(filename, payload)

func export_fit(id: String, destination: String) -> Error:
	if load_activity(id).is_empty() or not FileAccess.file_exists(path(id, "fit")): return ERR_FILE_NOT_FOUND
	return DirAccess.copy_absolute(path(id, "fit"), destination)

func record_exclusions() -> Dictionary:
	var filename := folder.path_join("record-resets.state")
	if not FileAccess.file_exists(filename): return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
	return data if data is Dictionary else {}
