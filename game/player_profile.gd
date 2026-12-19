extends RefCounted

const Paths := preload("res://config_paths.gd")
const FILE_NAME := "rider_profile.cfg"
const SAVE_PATH := "user://config/" + FILE_NAME
const DEFAULT_FTP := 200
const POWER_RECORDS := "power_records"
const DEFAULTS := {"weight_kg": 75.0, "ftp_w": DEFAULT_FTP, "hr_max_bpm": 0}
const EDITOR_RANGES := {
	"weight_kg": Vector3(35, 180, 0.5),
	"ftp_w": Vector3(20, 1000, 1),
	"hr_max_bpm": Vector3(0, 250, 1),
}

var path := SAVE_PATH

func _read(cfg: ConfigFile) -> Error:
	return Paths.load_user(cfg, FILE_NAME) if path == SAVE_PATH else cfg.load(path)

func _load() -> ConfigFile:
	var cfg := ConfigFile.new()
	_read(cfg)
	return cfg

func analysis_references() -> Dictionary:
	var cfg := _load()
	var result := {}
	for field in [["ftp_w", 20, 1000], ["weight_kg", 35, 180], ["hr_max_bpm", 60, 250]]:
		var value: Variant = cfg.get_value("rider", field[0], 0)
		if (value is int or value is float) and is_finite(float(value)) and float(value) >= field[1] and float(value) <= field[2]:
			result[field[0]] = float(value)
	return result

func all_time_power(account: String = "") -> Dictionary:
	var key := "local" if account.is_empty() else account.sha256_text()
	return _load().get_value(POWER_RECORDS, key, {})

func power_reset_at(account: String = "") -> int:
	var key := "local" if account.is_empty() else account.sha256_text()
	return int(_load().get_value("power_record_resets", key, 0))

func save_all_time_power(account: String, records: Dictionary, reset_at: int = 0) -> Error:
	var key := "local" if account.is_empty() else account.sha256_text()
	var cfg := _load()
	if cfg.get_value(POWER_RECORDS, key, {}) == records and cfg.get_value("power_record_resets", key, 0) == reset_at: return OK
	cfg.set_value(POWER_RECORDS, key, records)
	if reset_at > 0:
		cfg.set_value("power_record_resets", key, reset_at)
	elif cfg.has_section_key("power_record_resets", key):
		cfg.erase_section_key("power_record_resets", key)
	var temporary := path + ".tmp"
	var error := cfg.save(temporary)
	return DirAccess.rename_absolute(temporary, path) if error == OK else error

func ftp() -> int:
	return _ftp_from(_load())

func _ftp_from(cfg: ConfigFile) -> int:
	var value: Variant = cfg.get_value("rider", "ftp_w", DEFAULT_FTP)
	if not (value is float or value is int) or not is_finite(float(value)): return DEFAULT_FTP
	return clampi(roundi(value), 20, 1000)

func weight_kg() -> float:
	return _weight_from(_load())

func _weight_from(cfg: ConfigFile) -> float:
	var value: Variant = cfg.get_value("rider", "weight_kg", DEFAULTS.weight_kg)
	if not str(value).is_valid_float() or not is_finite(float(value)): return DEFAULTS.weight_kg
	return clampf(float(value), EDITOR_RANGES.weight_kg.x, EDITOR_RANGES.weight_kg.y)

func editor_values() -> Dictionary:
	var cfg := _load()
	var max_hr: Variant = cfg.get_value("rider", "hr_max_bpm", 0)
	if not (max_hr is float or max_hr is int) or not is_finite(float(max_hr)) or max_hr < 60 or max_hr > 250:
		max_hr = 0
	return {"weight_kg": _weight_from(cfg), "ftp_w": _ftp_from(cfg), "hr_max_bpm": roundi(max_hr)}

func set_ftp(watts: float, source: String = "manual") -> Error:
	return save_editor_values({"ftp_w": watts}, source)

func save_editor_values(changes: Dictionary, ftp_source: String = "manual") -> Error:
	if changes.is_empty(): return OK
	var cfg := ConfigFile.new()
	var error := _read(cfg)
	if error != OK and error != ERR_FILE_NOT_FOUND: return error
	for key in changes:
		if not EDITOR_RANGES.has(key): return ERR_INVALID_PARAMETER
		var raw: Variant = changes[key]
		if not (raw is int or raw is float): return ERR_INVALID_PARAMETER
		var value := float(raw)
		var limits: Vector3 = EDITOR_RANGES[key]
		if not is_finite(value) or value < limits.x or value > limits.y: return ERR_INVALID_PARAMETER
		if key == "hr_max_bpm" and value > 0.0 and value < 60.0: return ERR_INVALID_PARAMETER
		cfg.set_value("rider", key, value if key == "weight_kg" else roundi(value))
	if changes.has("ftp_w"):
		cfg.set_value("rider", "ftp_source", ftp_source)
		cfg.set_value("rider", "ftp_updated_at", Time.get_unix_time_from_system())
	var location := ProjectSettings.globalize_path(path)
	error = DirAccess.make_dir_recursive_absolute(location.get_base_dir())
	if error != OK: return error
	if FileAccess.file_exists(location):
		error = DirAccess.copy_absolute(location, location + ".bak")
		if error != OK: return error
	var pending := "%s.%d.%d.tmp" % [location, OS.get_process_id(), Time.get_ticks_usec()]
	error = cfg.save(pending)
	if error == OK: error = DirAccess.rename_absolute(pending, location)
	if error != OK and FileAccess.file_exists(pending): DirAccess.remove_absolute(pending)
	return error
