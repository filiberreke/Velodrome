extends RefCounted

const Venues := preload("res://venues/venue_catalog.gd")
var path := "user://flying_lap_records.cfg"

static func for_two_hundred() -> RefCounted:
	var records := new()
	records.path = "user://flying_200_records.cfg"
	return records

func best(venue_id: String, with_leadout: bool) -> float:
	var records := ConfigFile.new()
	records.load(path)
	return _best(records, venue_id, with_leadout)

func record(venue_id: String, with_leadout: bool, seconds: float) -> bool:
	if not is_finite(seconds) or seconds <= 0.0:
		return false
	var records := ConfigFile.new()
	var error := records.load(path)
	if error not in [OK, ERR_FILE_NOT_FOUND]:
		return false
	var previous := _best(records, venue_id, with_leadout)
	if previous > 0.0 and previous <= seconds:
		return false
	records.set_value(_section(venue_id), _category(with_leadout), seconds)
	if records.save(path + ".tmp") != OK:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path)) == OK

func _best(records: ConfigFile, venue_id: String, with_leadout: bool) -> float:
	var seconds: Variant = records.get_value(_section(venue_id), _category(with_leadout), 0.0)
	return float(seconds) if (seconds is float or seconds is int) and is_finite(float(seconds)) and float(seconds) > 0.0 else 0.0

func _section(venue_id: String) -> String:
	var venue := Venues.metadata(venue_id)
	return "%s_v%d" % [venue.venue_id, venue.geometry_version]

func _category(with_leadout: bool) -> String:
	return "leadout" if with_leadout else "solo"
