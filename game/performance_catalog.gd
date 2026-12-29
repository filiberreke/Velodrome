extends RefCounted

const Venues := preload("res://venues/venue_catalog.gd")
const Analysis := preload("res://ride_analysis.gd")
const MODES := {
	0:"RACE_MENU_SCRATCH_RACE", 1:"RACE_MENU_POINTS_RACE", 2:"RACE_MENU_ELIMINATION_RACE",
	3:"MENU_KEIRIN", 4:"RACE_MENU_INDIVIDUAL_PURSUIT", 5:"RACE_MENU_TEAM_PURSUIT",
	6:"RACE_MENU_MADISON", 7:"RACE_MENU_TIME_TRIAL", 8:"RACE_MENU_TEMPO_RACE",
	9:"FLYING_LAP_TITLE", 10:"MENU_OMNIUM", 11:"SPRINT_TITLE", 12:"FLYING_200_TITLE"
}
const TRAINING := {
	"derny":"PERFORMANCE_DERNY", "madison":"PERFORMANCE_MADISON_TRAINING",
	"free_ride":"RACE_MENU_FREE_TRAINING", "take_lap":"PERFORMANCE_TAKE_LAP",
	"flying_start":"RACE_MENU_FLYING_START", "ftp_test":"PERFORMANCE_FTP",
	"erg_workout":"MENU_ERG_TRAINING"
}
const OMNIUM_MODES := {"scratch":0, "points":1, "elimination":2, "tempo":8}
const SOURCES := {"physical":"PERFORMANCE_PHYSICAL", "manual":"PERFORMANCE_MANUAL",
	"mixed":"PERFORMANCE_MIXED", "unknown":"PERFORMANCE_UNKNOWN"}
const METRICS := {"finish_seconds":"RECORDS_PAGE_FINISH_TIME", "rank":"PERFORMANCE_RANK", "points":"PERFORMANCE_POINTS",
	"speed_kmh":"PERFORMANCE_BEST_DERNY", "lap_seconds":"RIDES_FASTEST_LAP"}
## Trainings with a record, beside the race modes.
const DERNY_RECORD := 100
const STAYER_RECORD := 101
const FREE_LAP_RECORD := 102
const RULES := {
	0:["rank"], 1:["rank", "points"], 2:["rank"], 3:["rank"], 4:["finish_seconds"],
	5:["finish_seconds"], 6:["rank", "points"], 7:["finish_seconds"],
	8:["rank", "points"], 9:["finish_seconds"], 10:["rank", "points"], 11:["rank"], 12:["finish_seconds"],
	DERNY_RECORD:["speed_kmh"], STAYER_RECORD:["speed_kmh"], FREE_LAP_RECORD:["lap_seconds"]
}

static func source(entry: Dictionary) -> String:
	if Analysis.measured_power(entry): return "physical"
	var value := str(entry.get("power_source", "unknown"))
	return value if SOURCES.has(value) else "unknown"

static func ride_source(entry: Dictionary) -> String:
	return "bridge" if Analysis.measured_power(entry) else source(entry)

static func source_label(code: String) -> String:
	return "PERFORMANCE_BRIDGE_POWER" if code == "bridge" else SOURCES[code]

static func kind(entry: Dictionary) -> String:
	if entry.get("kind") == "race":
		return TranslationServer.translate(MODES.get(int(entry.get("race_mode", -1)), "MENU_RACES"))
	if not str(entry.get("omnium_id", "")).is_empty():
		return TranslationServer.translate("PERFORMANCE_WARMUP")
	return TranslationServer.translate(TRAINING.get(str(entry.get("kind", "")), "PERFORMANCE_TRAINING"))

static func venue(id: String) -> String:
	var profile = Venues.find(id)
	return profile.display_name if profile != null else "—"

static func variant(entry: Dictionary) -> String:
	var parts := PackedStringArray()
	var mode := int(entry.get("race_mode", -1))
	if entry.has("format"):
		parts.append(TranslationServer.translate({"short":"OMNIUM_OMNIUM_PAGE_SHORTENED",
			"men":"OMNIUM_OMNIUM_PAGE_MEN_S_DISTANCES", "women":"OMNIUM_OMNIUM_PAGE_WOMEN_S_DISTANCES"}.get(str(entry.format), "MENU_OMNIUM")))
	if entry.has("leadout"):
		parts.append(TranslationServer.translate("FLYING_LAP_LEADOUT" if entry.leadout else "FLYING_LAP_SOLO"))
	elif entry.has("start_type"):
		parts.append(TranslationServer.translate("RACE_MENU_FLYING_START" if entry.start_type == "flying" else "RACE_MENU_STANDING_START"))
	if entry.get("kind") == "derny":
		parts.append(TranslationServer.translate("DERNY_HEAVY_MOTORBIKE") if entry.get("motor") == "stayer" else "Derny")
	if mode == 5 and entry.has("team_size"):
		parts.append(TranslationServer.translate("PERFORMANCE_TEAM_SIZE") % int(entry.team_size))
	if entry.has("opponent_kind"):
		parts.append(TranslationServer.translate("PERFORMANCE_REPLAY" if entry.opponent_kind == "replay" else "PERFORMANCE_AI"))
	if entry.has("resistance_mode"): parts.append(str(entry.resistance_mode))
	return " · ".join(parts)

static func category(entry: Dictionary) -> String:
	var mode := int(entry.get("race_mode", -1))
	var fields := ["venue_id", "geometry_version", "event_distance_m", "difficulty", "format",
		"participants", "team_size", "start_type", "leadout", "opponent_kind", "resistance_mode"]
	var values := [mode, source(entry), not str(entry.get("omnium_id", "")).is_empty() and mode != 10]
	for field in fields:
		# A missing field stays distinct from a configured competitive setting.
		var value: Variant = entry.get(field)
		values.append(String.num(float(value), 8) if value is int or value is float else value)
	return JSON.stringify(values)

static func record_value(metric: String, value: float) -> String:
	if metric == "speed_kmh": return TranslationServer.translate("PERFORMANCE_KMH_WHOLE") % int(value)
	if metric not in ["finish_seconds", "lap_seconds"]: return str(int(value))
	var centiseconds := roundi(value * 100.0)
	return "%02d:%02d.%02d" % [centiseconds / 6000, (centiseconds / 100) % 60, centiseconds % 100]

static func clock(seconds: float) -> String:
	var total := roundi(seconds)
	return "%d:%02d:%02d" % [total / 3600, total / 60 % 60, total % 60] if total >= 3600 else "%d:%02d" % [total / 60, total % 60]

static func legacy_time(entry: Dictionary, mode: int, origin: String) -> Dictionary:
	var id := str(entry.get("id", JSON.stringify(entry).sha256_text()))
	return {"id":"legacy_%s_%s" % [origin, id], "kind":"race", "race_mode":mode,
		"venue_id":entry.get("venue_id", Venues.DEFAULT_ID), "geometry_version":entry.get("geometry_version", 1),
		"event_distance_m":int(entry.distance_m), "ended_unix":entry.get("finished_at", 0),
		"result":{"finish_seconds":entry.seconds}, "legacy_record":true, "player_name":entry.get("player_name", "")}
