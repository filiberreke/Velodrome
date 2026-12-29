extends "res://sprint_tournament/sprint_store.gd"
## Zelfde veilige opslag als het sprinttornooi (tijdelijk bestand + .bak), met een eigen map en controle.

const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")

func _init() -> void:
	folder = "user://sprint_omnium"

func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not value is Dictionary or value.get("version") != 1 or not value.get("active") is Dictionary or not value.get("archive") is Array or not value.get("setup") is Dictionary: return {}
	if not value.active.is_empty() and not valid_omnium(value.active): return {}
	if not value.archive.all(valid_omnium): return {}
	return value

static func valid_omnium(value: Variant) -> bool:
	if not value is Dictionary: return false
	var id := String(value.get("id", ""))
	if id.length() != 32 or not id.is_valid_hex_number(false): return false
	if value.get("phase") not in ["racing", "cooldown"] or value.get("status") not in ["active", "paused", "stopped", "completed"]: return false
	for key in ["setup", "entrants", "geometry"]:
		if not value.get(key) is Dictionary: return false
	for key in ["events", "standings", "sessions"]:
		if not value.get(key) is Array: return false
	var entrants: Dictionary = value.entrants
	if entrants.size() not in Rules.COUNTS or not entrants.has(value.get("player")): return false
	var venue := String(value.setup.get("venue", ""))
	if venue not in Venues.available_ids() or not Venues.compatible(value.geometry, venue): return false
	for rider_id: String in entrants:
		var rider: Variant = entrants[rider_id]
		if not rider is Dictionary or rider.get("id") != rider_id or not rider.get("name") is String or not _bounded_number(rider.get("reserve"), 0.0, 1.0): return false
	if not _bounded_number(value.get("clock"), 0.0, 1e9) or not _bounded_number(value.get("recovery"), 0.0, 600.0): return false
	if value.events.is_empty() or value.events.size() > Rules.EVENTS.size(): return false
	for i in value.events.size():
		var event: Variant = value.events[i]
		if not event is Dictionary or event.get("kind") != Rules.EVENTS[i] or not event.get("races") is Array or event.races.is_empty(): return false
		if not event.get("ranking") is Array or not event.get("points") is Dictionary: return false
		for race in event.races:
			if not race is Dictionary or not race.get("riders") is Array or not race.get("result") is Dictionary: return false
			if not race.riders.all(func(rider: Variant) -> bool: return entrants.has(rider)): return false
			if race.result.is_empty(): continue
			if not race.result.get("order") is Array or not race.result.get("times") is Dictionary or race.result.order.size() != race.riders.size(): return false
			if not race.result.order.all(func(rider: Variant) -> bool: return rider in race.riders): return false
		if bool(event.get("done")) != (not event.ranking.is_empty()): return false
		if event.done and event.ranking.size() != entrants.size(): return false
	var completed: bool = value.phase == "cooldown"
	return completed == (value.status == "completed") and (not completed or value.standings.size() == entrants.size())
