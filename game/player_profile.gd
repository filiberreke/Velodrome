extends RefCounted
const DEFAULT_FTP := 200
const POWER_RECORDS := "power_records"
var path := "user://config/rider_profile.cfg"
func _load() -> ConfigFile:
	var cfg := ConfigFile.new()
	if path == "user://config/rider_profile.cfg": preload("res://config_paths.gd").load_user(cfg,"rider_profile.cfg")
	else: cfg.load(path)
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
	var cfg := _load()
	var value: Variant = cfg.get_value("rider","ftp_w",DEFAULT_FTP)
	if not (value is float or value is int) or not is_finite(float(value)): return DEFAULT_FTP
	return clampi(roundi(value),20,1000)
func set_ftp(watts: float, source: String = "manual") -> Error:
	if not is_finite(watts) or watts < 20 or watts > 1000: return ERR_INVALID_PARAMETER
	var cfg := _load()
	cfg.set_value("rider","ftp_w",roundi(watts))
	cfg.set_value("rider","ftp_source",source)
	cfg.set_value("rider","ftp_updated_at",Time.get_unix_time_from_system())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	return cfg.save(path)
