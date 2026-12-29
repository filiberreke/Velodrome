extends RefCounted

const Storage := preload("res://player_storage.gd")
const MAX_BYTES := 100 * 1024 * 1024
const FILES := ["personal_records.json", "time_trial_history.json", "flying_lap_records.cfg",
	"config/rider_profile.cfg", "config/player_appearance.cfg", "config/race_difficulty.cfg",
	"config/opponent_selection.cfg", "config/madison_progress.cfg"]
const FOLDERS := ["activities", "training_sessions", "workouts", "omnium", "sprint_omnium",
	"pursuit_rides", "team_pursuit_3_rides", "team_pursuit_4_rides"]

static func _allowed(path: String) -> bool:
	if path in FILES: return true
	var parts := path.split("/")
	return (parts.size() == 2 and parts[0] in FOLDERS and not parts[1].is_empty()
		and parts[1] == parts[1].validate_filename() and not parts[1].begins_with(".")
		and not parts[1].contains("..") and not parts[1].contains("\\") and not parts[1].contains(":")
		and not parts[1].ends_with(".tmp") and not parts[1].ends_with(".migrating"))

static func save_local(id: String, destination: String) -> bool:
	var registry := Storage.profiles()
	if not registry.has(id) or FileAccess.file_exists(destination): return false
	var source := Storage.profile_root("local", id)
	var candidates: Array[String] = []
	for filename in FILES:
		if FileAccess.file_exists(source.path_join(filename)): candidates.append(filename)
	var owned_rides := {}
	if id == Storage.LEGACY:
		for file in _files_in(source.path_join("activities")):
			if not file.ends_with(".json"): continue
			var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(source.path_join("activities").path_join(file)))
			if metadata is Dictionary and not str(metadata.get("sync_owner", "")).is_empty():
				owned_rides[file.get_basename()] = true
	for folder in FOLDERS:
		for file in _files_in(source.path_join(folder)):
			if folder == "activities" and owned_rides.has(file.trim_suffix(".bak").get_basename()): continue
			var candidate := str(folder).path_join(file)
			if _allowed(candidate): candidates.append(candidate)
	var files := {}
	var total := 0
	for candidate in candidates:
		var file := FileAccess.open(source.path_join(candidate), FileAccess.READ)
		if file == null: return false
		var size := file.get_length()
		total += size
		if total > MAX_BYTES: return false
		var payload := file.get_buffer(size)
		if payload.size() != size: return false
		if id == Storage.LEGACY and candidate == "config/rider_profile.cfg":
			var profile := ConfigFile.new()
			if profile.parse(payload.get_string_from_utf8()) != OK: return false
			for section in ["power_records", "power_record_resets"]:
				if not profile.has_section(section): continue
				for key in profile.get_section_keys(section):
					if key != "local": profile.erase_section_key(section, key)
			payload = profile.encode_to_text().to_utf8_buffer()
		elif id == Storage.LEGACY and candidate == "activities/record-resets.state":
			var exclusions: Variant = JSON.parse_string(payload.get_string_from_utf8())
			if not exclusions is Dictionary: return false
			for key in exclusions.keys():
				if str(key).begins_with("power_records_"): exclusions.erase(key)
			payload = JSON.stringify(exclusions).to_utf8_buffer()
		files[candidate] = Marshalls.raw_to_base64(payload)
	var out := FileAccess.open(destination + ".tmp", FileAccess.WRITE)
	if out == null: return false
	var name := "Velodrome" if id == Storage.LEGACY else str(registry[id])
	out.store_string(JSON.stringify({"format":"velodrome-local-profile", "version":1, "name":name, "files":files}))
	var error := out.get_error()
	out.close()
	return error == OK and DirAccess.rename_absolute(destination + ".tmp", destination) == OK

static func _files_in(path: String) -> PackedStringArray:
	var directory := DirAccess.open(path)
	return directory.get_files() if directory != null else PackedStringArray()

static func restore_local(filename: String) -> String:
	var file := FileAccess.open(filename, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES * 2: return ""
	var archive: Variant = JSON.parse_string(file.get_as_text())
	if (not archive is Dictionary or archive.get("format") != "velodrome-local-profile"
			or archive.get("version") != 1 or not archive.get("files") is Dictionary): return ""
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	var root := Storage.profile_root("local", id)
	var total := 0
	for relative in archive.files:
		var encoded: Variant = archive.files[relative]
		if not _allowed(relative) or not encoded is String: return ""
		var bytes := Marshalls.base64_to_raw(encoded)
		total += bytes.size()
		if total > MAX_BYTES or Marshalls.raw_to_base64(bytes) != encoded: return ""
		var path := root.path_join(relative)
		if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK: return ""
		var output := FileAccess.open(path, FileAccess.WRITE)
		if output == null: return ""
		output.store_buffer(bytes)
		if output.get_error() != OK: return ""
	var name := str(archive.get("name", "")).strip_edges()
	if name.is_empty(): name = "Velodrome"
	# Only publish the profile in the chooser once its files are complete.
	return id if Storage.register_local(id, name) else ""
