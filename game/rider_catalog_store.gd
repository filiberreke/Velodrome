extends RefCounted
## One validated catalogue per game session. Writers replace the snapshot only after saving.

const Catalog := preload("res://rider_catalog.gd")
const USER_PATH := "user://config/" + Catalog.FILENAME

var config := ConfigFile.new()
var source_path := ""
var error := ""
var _loaded := false
var _source_bytes: PackedByteArray

func ensure_loaded() -> void:
	if not _loaded: reload()

func reload() -> void:
	_loaded = true
	config = ConfigFile.new()
	source_path = Catalog.Paths.resolve_project(Catalog.FILENAME, true)
	var file := FileAccess.open(source_path, FileAccess.READ) if not source_path.is_empty() else null
	if file == null:
		error = source_path if not source_path.is_empty() else Catalog.FILENAME
		return
	_source_bytes = file.get_buffer(file.get_length())
	error = Catalog.parse_config(_source_bytes.get_string_from_utf8(), config)
	if error.is_empty():
		error = Catalog.validate(config)
	else:
		config.clear()

func save_rider(baseline: ConfigFile, slot: int, id: String, changes: Dictionary) -> String:
	if changes.is_empty(): return ""
	var section := "rider_%02d" % slot
	if not _can_edit(baseline) or not _has_rider(section, id):
		return "RIDER_DATABASE_EDIT_CONFLICT"
	if changes.has("id"):
		return "RIDER_DATABASE_SAVE_ERROR"

	var next := _copy_config()
	for key in changes:
		next.set_value(section, key, changes[key])
	return _publish(next)

func add_rider(baseline: ConfigFile, values: Dictionary) -> Dictionary:
	if not _can_edit(baseline):
		return {"error": "RIDER_DATABASE_EDIT_CONFLICT"}
	if str(values.get("name", "")).strip_edges().is_empty():
		return {"error": "AVATAR_NAME_REQUIRED"}

	var taken_ids := {}
	for id in Catalog.retired_ids(config): taken_ids[id] = true
	for section in config.get_sections():
		if Catalog.rider_slot(section) > 0:
			taken_ids[Catalog.stable_id(config, section)] = true
	var crypto := Crypto.new()
	var id := "ai_" + crypto.generate_random_bytes(16).hex_encode()
	while id != "ai_" and taken_ids.has(id):
		id = "ai_" + crypto.generate_random_bytes(16).hex_encode()
	if id == "ai_": return {"error": "RIDER_DATABASE_SAVE_ERROR"}

	var slot := 1
	while config.has_section("rider_%02d" % slot): slot += 1
	var section := "rider_%02d" % slot
	var next := _copy_config()
	for key in values: next.set_value(section, key, values[key])
	next.set_value(section, "id", id)
	var issue := _publish(next)
	return {"error": issue} if not issue.is_empty() else {"error": "", "id": id}

func delete_rider(baseline: ConfigFile, slot: int, id: String) -> String:
	var section := "rider_%02d" % slot
	if not _can_edit(baseline) or not _has_rider(section, id):
		return "RIDER_DATABASE_EDIT_CONFLICT"
	var next := _copy_config()
	next.erase_section(section)
	# Keep recorded IDs reserved even if the vacated slot is filled again.
	var retired := Catalog.retired_ids(config)
	if id not in retired: retired.append(id)
	next.set_value(Catalog.METADATA_SECTION, Catalog.RETIRED_IDS_KEY, retired)
	return _publish(next)

func _can_edit(baseline: ConfigFile) -> bool:
	return baseline == config and error.is_empty() and _source_matches()

func _has_rider(section: String, id: String) -> bool:
	return config.has_section(section) and Catalog.stable_id(config, section) == id

func _copy_config() -> ConfigFile:
	var next := ConfigFile.new()
	for section in config.get_sections():
		for key in config.get_section_keys(section):
			next.set_value(section, key, config.get_value(section, key))
	return next

func _publish(next: ConfigFile) -> String:
	if not Catalog.validate(next).is_empty():
		return "RIDER_DATABASE_SAVE_ERROR"

	var personal := source_path.get_file() == Catalog.FILENAME
	var target := source_path if personal else USER_PATH
	var directory := ProjectSettings.globalize_path(target.get_base_dir())
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return "RIDER_DATABASE_SAVE_ERROR"
	var pending := "%s.%d.%d.tmp" % [target, OS.get_process_id(), Time.get_ticks_usec()]
	var result := next.save(pending)
	var saved_bytes := FileAccess.get_file_as_bytes(pending) if result == OK else PackedByteArray()
	if result == OK and personal:
		result = DirAccess.copy_absolute(target, target + ".bak")
	if result == OK and not _source_matches():
		DirAccess.remove_absolute(pending)
		return "RIDER_DATABASE_EDIT_CONFLICT"
	if result == OK:
		result = DirAccess.rename_absolute(pending, target)
	if result != OK:
		if FileAccess.file_exists(pending): DirAccess.remove_absolute(pending)
		return "RIDER_DATABASE_SAVE_ERROR"

	config = next
	source_path = target
	_source_bytes = saved_bytes
	return ""

func _source_matches() -> bool:
	return source_path == Catalog.Paths.resolve_project(Catalog.FILENAME, true) and FileAccess.get_file_as_bytes(source_path) == _source_bytes
