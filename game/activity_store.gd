extends RefCounted
## Immutable FIT files and atomic, independently recoverable upload receipts.
var folder := "user://activities"
var error := ""
var indexed_folder := ""
var index: Dictionary = {}
var ordered: Array[Dictionary] = []
var index_dirty := true
var ride_summary_folder := ""
var ride_summaries := {}

const Metrics := preload("res://activity_metrics.gd")
const RIDE_FIELDS := ["distance_m", "avg_power_w", "max_power_w", "avg_heart_rate_bpm"]

func path(id: String, extension: String = "json") -> String:
	if id.is_empty() or id != id.validate_filename() or id.contains(".."): return ""
	return folder.path_join(id + "." + extension)

func load_activity(id: String) -> Dictionary:
	var filename := path(id)
	if filename.is_empty() or (not FileAccess.file_exists(filename) and not FileAccess.file_exists(filename + ".bak")): return {}
	for suffix in ["", ".bak"]:
		if not FileAccess.file_exists(filename + suffix): continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename + suffix))
		if data is Dictionary and data.get("version") == 1 and data.get("id") == id:
			if suffix == ".bak" and data.get("status") not in ["uploaded", "unavailable"] and str(data.get("upload_id", "")).is_empty():
				data.status = "uncertain"
				data["submitted_at"] = FileAccess.get_modified_time(filename + suffix)
			return data
	return {}

func save(activity: Dictionary) -> bool:
	error = ""
	var filename := path(str(activity.get("id", "")))
	if filename.is_empty(): return false
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK: return false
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
		activity["has_metrics_summary"] = true
		if activity.get("final", true):
			activity["best_power_w"] = Metrics.best_average_power(samples)
	if not activity.has("ended_unix") and int(activity.get("started_unix", 0)) > 0 and activity.has("duration_s"):
		activity.ended_unix = int(activity.started_unix) + float(activity.duration_s)
	var fit_eligible: bool = metadata.get("fit_eligible", true)
	if (fit_eligible or metadata.get("export_only", false)) and samples.size() >= 2 and int(activity.get("started_unix", 0)) > 0:
		activity["with_gps"] = gps
		if gps and activity.get("location", {}).is_empty():
			activity["location"] = {"latitude":53.0, "longitude":-30.0, "virtual":true}
		var payload := preload("res://fit_export.gd").build(samples, int(activity.started_unix), gps, activity.get("location", {}))
		if not payload.is_empty() and _write_payload(path(id, "fit"), payload) and fit_eligible:
			activity.status = "pending"
	return activity if save(activity) else {}

func _write_payload(filename: String, payload: PackedByteArray) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder)) != OK: return false
	var file := FileAccess.open(filename + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(payload)
	file.flush()
	var result := file.get_error()
	file.close()
	return result == OK and DirAccess.rename_absolute(filename + ".tmp", filename) == OK

func save_samples(id: String, samples: Array) -> bool:
	ride_summaries.erase(id)
	return _write_payload(path(id, "samples"), JSON.stringify(samples).to_utf8_buffer())

func samples_for(id: String) -> Array:
	if FileAccess.file_exists(path(id, "samples")):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path(id, "samples")))
		if data is Array: return data
	return Metrics.fit_samples(path(id, "fit"))

func ride_summary(entry: Dictionary) -> Dictionary:
	if entry.get("has_metrics_summary", false) or RIDE_FIELDS.all(func(field): return entry.has(field)):
		return entry
	if ride_summary_folder != folder:
		ride_summary_folder = folder
		ride_summaries.clear()
	var id := str(entry.id)
	if not ride_summaries.has(id):
		var measured := Metrics.summary(samples_for(id))
		var metrics := {}
		for field in RIDE_FIELDS:
			if measured.has(field): metrics[field] = measured[field]
		ride_summaries[id] = metrics
	var result: Dictionary = ride_summaries[id].duplicate()
	result.merge(entry, true)
	return result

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
				var entry := load_activity(id)
				if not entry.is_empty(): index[id] = entry
	if index_dirty:
		ordered.assign(index.values())
		ordered.sort_custom(func(a, b):
			var first := float(a.get("started_unix", a.get("ended_unix", 0)))
			var second := float(b.get("started_unix", b.get("ended_unix", 0)))
			return first < second if first != second else str(a.id) < str(b.id))
		index_dirty = false
	return ordered.duplicate()

func export_fit(id: String, destination: String) -> Error:
	if load_activity(id).is_empty() or not FileAccess.file_exists(path(id, "fit")): return ERR_FILE_NOT_FOUND
	return DirAccess.copy_absolute(path(id, "fit"), destination)

func record_exclusions() -> Dictionary:
	var filename := folder.path_join("record-resets.state")
	if not FileAccess.file_exists(filename): return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
	return data if data is Dictionary else {}
