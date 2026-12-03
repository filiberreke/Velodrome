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
	if baseline != config or not error.is_empty() or not config.has_section(section) or Catalog.stable_id(config, section) != id:
		return "RIDER_DATABASE_EDIT_CONFLICT"
	if changes.has("id"):
		return "RIDER_DATABASE_SAVE_ERROR"
	if not _source_matches():
		return "RIDER_DATABASE_EDIT_CONFLICT"

	var next := ConfigFile.new()
	if next.parse(config.encode_to_text()) != OK:
		return "RIDER_DATABASE_SAVE_ERROR"
	for key in changes:
		next.set_value(section, key, changes[key])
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
