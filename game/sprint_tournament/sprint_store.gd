extends RefCounted

const Venues := preload("res://venues/venue_catalog.gd")
const Bracket := preload("res://sprint_tournament/sprint_bracket.gd")

var folder := "user://sprint_tournament"

func save(state: Dictionary) -> bool:
	var path := ProjectSettings.globalize_path(folder.path_join("state.json"))
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(state, "", false, true))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		return false
	if FileAccess.file_exists(path) and not _read(path).is_empty():
		if DirAccess.copy_absolute(path, path + ".bak.tmp") != OK:
			return false
		if DirAccess.rename_absolute(path + ".bak.tmp", path + ".bak") != OK:
			return false
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

func load_state() -> Dictionary:
	var path := ProjectSettings.globalize_path(folder.path_join("state.json"))
	for suffix in ["", ".bak"]:
		var state := _read(path + suffix)
		if not state.is_empty():
			return state
	return {"version": 1, "active": {}, "archive": [], "setup": {}}

func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if value is Dictionary and value.get("version") == 1 and value.get("active") is Dictionary and value.get("archive") is Array and value.get("setup") is Dictionary:
		if not value.active.is_empty() and not valid_tournament(value.active): return {}
		if not value.archive.all(valid_tournament): return {}
		return value
	return {}

static func valid_tournament(value: Variant) -> bool:
	if not value is Dictionary: return false
	var id := String(value.get("id", ""))
	if id.length() != 32 or not id.is_valid_hex_number(false): return false
	if value.get("phase") not in ["qualification", "knockout", "cooldown"] or value.get("status") not in ["active", "paused", "stopped", "completed"]: return false
	if not value.get("setup") is Dictionary or not value.get("entrants") is Dictionary or not value.get("geometry") is Dictionary:
		return false
	var entrants: Dictionary = value.entrants
	var count := entrants.size()
	if count not in [8, 16, 28] or not entrants.has(value.get("player")): return false
	var setup: Dictionary = value.setup
	if setup.get("venue") not in Venues.available_ids() or not Venues.compatible(value.geometry, setup.venue):
		return false
	if setup.get("discipline") not in ["flying_200", "flying_lap"] or not setup.get("wins") is Dictionary:
		return false
	for round_id: String in Bracket.ROUNDS:
		if not _bounded_number(setup.wins.get(round_id), 1, 2) or int(setup.wins[round_id]) != float(setup.wins[round_id]): return false
	for rider_id: String in entrants:
		var rider: Variant = entrants[rider_id]
		if not rider is Dictionary or rider.get("id") != rider_id or not rider.get("name") is String or not rider.get("jersey", {}) is Dictionary:
			return false
		if not _bounded_number(rider.get("reserve"), 0.0, 1.0): return false
	if not _bounded_number(value.get("clock"), 0.0, 1e9) or not _bounded_number(value.get("recovery"), 0.0, 600.0):
		return false
	if not value.get("sessions") is Array or not value.get("journal") is Array or not value.get("seeds") is Array or not value.get("duels") is Dictionary or not value.get("qualification") is Array or not value.get("standings") is Array:
		return false
	if value.journal.is_empty() or value.journal.size() > 86: return false
	for revision in value.journal:
		if not revision is String or revision.length() != 64 or not revision.is_valid_hex_number(false): return false
	if value.phase == "qualification":
		return value.qualification.is_empty() and value.seeds.is_empty() and value.duels.is_empty() and value.standings.is_empty() and value.journal.size() == 1
	if value.seeds.size() != count or value.qualification.size() != count:
		return false
	var seen := {}
	for i in count:
		var seeded: Variant = value.seeds[i]
		var row: Variant = value.qualification[i]
		if seen.has(seeded) or not entrants.has(seeded) or not row is Dictionary or row.get("id") != seeded or not _bounded_number(row.get("ms"), 1, 300000):
			return false
		seen[seeded] = true
	var expected := Bracket.build(value.seeds, setup.wins, RandomNumberGenerator.new())
	if value.duels.size() != expected.size(): return false
	var heats := 0
	for key: String in expected:
		var duel: Variant = value.duels.get(key)
		var schema: Dictionary = expected[key]
		if not duel is Dictionary or duel.get("id") != key or duel.get("round") != schema.round or duel.get("sources") != schema.sources or duel.get("needed") != schema.needed:
			return false
		if not duel.get("heats") is Array or not duel.get("score") is Array or duel.score.size() != 2 or not duel.get("winner") is String or not duel.get("loser") is String:
			return false
		if not duel.get("inside") is Array or duel.inside.size() != 3 or not duel.get("heat_seeds") is Array or duel.heat_seeds.size() != 3:
			return false
		for i in range(3):
			if not _bounded_number(duel.inside[i], 0, 1) or int(duel.inside[i]) != float(duel.inside[i]) or not _bounded_number(duel.heat_seeds[i], 0, 4294967295.0): return false
		if duel.heats.size() > duel.needed * 2 - 1: return false
		for heat in duel.heats:
			if not heat is Dictionary or not entrants.has(heat.get("winner")) or not _bounded_number(heat.get("seconds"), 0.001, 3600.0): return false
		heats += duel.heats.size()
	if value.journal.size() != 2 + heats: return false
	var completed: bool = value.phase == "cooldown"
	if (value.status == "completed") != completed: return false
	if completed: return value.standings.size() == count and value.standings == Bracket.standings(value.duels, value.seeds)
	return value.standings.is_empty()

static func _bounded_number(value: Variant, lower: float, upper: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value) >= lower and float(value) <= upper
