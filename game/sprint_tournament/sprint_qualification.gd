extends RefCounted

const Venues := preload("res://venues/venue_catalog.gd")
const VERSION := 1
const REFERENCE_STRENGTH := 100.0
const BASICS_PATH := "res://config/sprint_qualification.json"
const CACHE_PATH := "user://sprint_tournament/qualification.cfg"
## Flying start (sprint tournament) and standing start (1 km / 4 km pursuit pacer).
const DISCIPLINES := ["flying_200", "flying_lap", "standing_1000", "standing_4000"]

var basics := {}
var cache := ConfigFile.new()

func load_times() -> void:
	if FileAccess.file_exists(BASICS_PATH):
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASICS_PATH))
		if value is Dictionary and value.get("version") == VERSION and value.get("reference_strength") == REFERENCE_STRENGTH:
			basics = value
	cache.load(CACHE_PATH)

static func fingerprint(rider: Dictionary, venue: String, discipline: String) -> String:
	return JSON.stringify([
		VERSION, REFERENCE_STRENGTH, Venues.metadata(venue), discipline,
		int(rider.profile), snappedf(float(rider.cp_w), 0.00001),
		snappedf(float(rider.max_power_w), 0.00001), snappedf(float(rider.w_prime_j), 0.00001),
	]).sha256_text()

func estimate(rider: Dictionary, venue: String, discipline: String, strength: float, simulator: Callable) -> Dictionary:
	var key := fingerprint(rider, venue, discipline)
	var reference := _lookup(rider, venue, discipline, key)
	if not _is_valid(reference):
		if not simulator.is_valid(): return {}
		reference = simulator.call(rider, venue, discipline, REFERENCE_STRENGTH, 1.0)
		if not _is_valid(reference):
			return {}
		_store(key, reference)
	var exponent: float = basics.get("calibration", {}).get(venue, {}).get(discipline, 1.0 / 3.0)
	var relative := strength / REFERENCE_STRENGTH * float(rider.get("form", 1.0))
	var factor := pow(relative, -exponent)
	return {
		"seconds": float(reference.ms) * factor / 1000.0,
		"split_ms": roundi(float(reference.split_ms) * factor),
		"reserve": float(reference.reserve),
	}

func _lookup(rider: Dictionary, venue: String, discipline: String, key: String) -> Dictionary:
	var reference: Dictionary = basics.get("riders", {}).get(rider.id, {}).get(venue, {}).get(discipline, {})
	if reference.get("fingerprint") != key:
		reference = cache.get_value("reference", key, {})
	return reference

func _store(key: String, reference: Dictionary) -> bool:
	cache.set_value("reference", key, reference)
	return _save_cache()

func _save_cache() -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_PATH.get_base_dir())) != OK:
		return false
	if cache.save(CACHE_PATH + ".tmp") != OK:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(CACHE_PATH + ".tmp"), ProjectSettings.globalize_path(CACHE_PATH)) == OK

## Measures and stores the base time of one rider on every venue and discipline,
## so a new or edited rider is ready before a tournament starts. References that
## are still valid (unchanged specs) are not measured again. Riders with equal specs share
## a reference, so outdated ones are kept. `progress` is called with (done, total) before each measurement.
func refresh_rider(rider: Dictionary, simulator: Callable, progress: Callable = Callable()) -> bool:
	cache.load(CACHE_PATH)
	var jobs := []
	for venue: String in Venues.available_ids():
		for discipline: String in DISCIPLINES:
			var key := fingerprint(rider, venue, discipline)
			if not _is_valid(_lookup(rider, venue, discipline, key)):
				jobs.append([venue, discipline, key])
	var complete := true
	for index in jobs.size():
		if progress.is_valid(): await progress.call(index, jobs.size())
		var reference: Dictionary = simulator.call(rider, jobs[index][0], jobs[index][1], REFERENCE_STRENGTH, 1.0)
		if _is_valid(reference):
			cache.set_value("reference", jobs[index][2], reference)
		else:
			complete = false
	return _save_cache() and complete

func _is_valid(reference: Dictionary) -> bool:
	var ms := float(reference.get("ms", 0))
	var split := float(reference.get("split_ms", -1))
	var reserve := float(reference.get("reserve", -1))
	return is_finite(ms) and ms > 0 and split >= 0 and split <= ms and reserve >= 0.0 and reserve <= 1.0
