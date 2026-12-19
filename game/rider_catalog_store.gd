extends RefCounted
## One validated catalogue per game session. Writers replace the snapshot only after saving.

const Catalog := preload("res://rider_catalog.gd")
const Delta := preload("res://rider_catalog_delta.gd")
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
	if not Delta.prepare():
		error = "RIDER_DATABASE_SAVE_ERROR"
		return
	source_path = Delta.source_path()
	var file := FileAccess.open(source_path, FileAccess.READ) if not source_path.is_empty() else null
	if file == null:
		error = source_path if not source_path.is_empty() else Catalog.FILENAME
		return
	_source_bytes = file.get_buffer(file.get_length())
	error = Catalog.parse_config(_source_bytes.get_string_from_utf8(), config)
	if error.is_empty():
		error = Catalog.validate(config)
		if error.is_empty():
			var migrated := _copy_config()
			if Delta.relocate_custom(migrated): error = _publish(migrated)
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
	var batch := _write_batch(baseline, [{"values": values}])
	return {"error": batch.error} if not batch.error.is_empty() else {"error": "", "id": batch.ids[0]}

func import_riders(baseline: ConfigFile, operations: Array[Dictionary]) -> String:
	if operations.is_empty(): return "RIDER_IMPORT_SELECT_REQUIRED"
	return _write_batch(baseline, operations).error

func _write_batch(baseline: ConfigFile, operations: Array[Dictionary]) -> Dictionary:
	if not _can_edit(baseline):
		return {"error": "RIDER_DATABASE_EDIT_CONFLICT"}

	var taken_ids := {}
	var sections := {}
	for id in Catalog.retired_ids(config): taken_ids[id] = true
	for section in config.get_sections():
		if Catalog.rider_slot(section) <= 0: continue
		var id := Catalog.stable_id(config, section)
		sections[id] = section
		taken_ids[id] = true
	var crypto := Crypto.new()
	var slot := Delta.FIRST_CUSTOM_SLOT
	var next := _copy_config()
	var ids := PackedStringArray()
	var replaced := {}
	for operation in operations:
		var values: Dictionary = operation.values
		var cleared: PackedStringArray = operation.get("cleared", PackedStringArray())
		if str(values.get("name", "")).strip_edges().is_empty():
			return {"error": "AVATAR_NAME_REQUIRED"}
		var id: String = operation.get("replace_id", "")
		var section: String
		if id.is_empty():
			id = "ai_" + crypto.generate_random_bytes(16).hex_encode()
			while id != "ai_" and taken_ids.has(id):
				id = "ai_" + crypto.generate_random_bytes(16).hex_encode()
			if id == "ai_": return {"error": "RIDER_DATABASE_SAVE_ERROR"}
			taken_ids[id] = true
			while next.has_section("rider_%02d" % slot): slot += 1
			section = "rider_%02d" % slot
		else:
			if not sections.has(id) or replaced.has(id):
				return {"error": "RIDER_DATABASE_EDIT_CONFLICT"}
			replaced[id] = true
			section = sections[id]
			var kit_updated := values.has("country_kit") or values.has("skinsuit_png") or "country_kit" in cleared or "skinsuit_png" in cleared
			if kit_updated and not values.has("country") and "country" not in cleared and str(config.get_value(section, "country", "")).strip_edges().is_empty():
				# Changing a kit should not change an existing rider's inferred nationality.
				var old_slot := Catalog.rider_slot(section)
				var old_entry := Catalog.entry(config, old_slot, 1 + ((old_slot - 1) % 3))
				next.set_value(section, "country", old_entry.country)
		for key in values:
			if key != "id": next.set_value(section, key, values[key])
		for key in cleared:
			if key not in ["id", "name"] and next.has_section_key(section, key):
				next.erase_section_key(section, key)
		next.set_value(section, "id", id)
		ids.append(id)
	var issue := _publish(next)
	return {"error": issue, "ids": ids}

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
	var target := USER_PATH if preload("res://player_storage.gd").selection == "atproto" else (source_path if personal else USER_PATH)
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
	return source_path == Delta.source_path() and FileAccess.get_file_as_bytes(source_path) == _source_bytes
