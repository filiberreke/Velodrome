extends RefCounted

const Paths := preload("res://config_paths.gd")
const Appearance := preload("res://player_appearance.gd")
const PREFIX := "be.wielerpraat.velodrome.temp.sync.operation#"
const RIDER := "rider_profile.cfg"
const DISPLAY := "display_settings.cfg"
const RACE := "race_difficulty.cfg"
const OPPONENT := "opponent_selection.cfg"
const MADISON := "madison_progress.cfg"
const POWER_FIELD := "settings:riderPowerRecords"
const SEGMENT_FIELD := "settings:riderSegmentTimes:"
const SEGMENT_TYPE := PREFIX + "riderSegmentTimes"
const CatalogDelta := preload("res://rider_catalog_delta.gd")

static func field_for(value: Dictionary) -> String:
	if value.get("$type") == SEGMENT_TYPE: return SEGMENT_FIELD + str(value.get("segmentId", ""))
	return CatalogDelta.FIELD + str(value.get("riderId", "")) if value.get("$type") == CatalogDelta.TYPE else "settings:" + str(value.get("$type", "")).get_slice("#", 1)

static func load_file(filename: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	Paths.load_user(cfg, filename)
	return cfg

static func _text(value: Variant, fallback: String, max_bytes: int = 256) -> String:
	var safe := preload("res://atproto_ride.gd").safe_text(value, max_bytes)
	return fallback if safe.is_empty() else safe

static func _int(cfg: ConfigFile, section: String, key: String, fallback: int, low: int, high: int, scale: float = 1.0) -> int:
	var value: Variant = cfg.get_value(section,key,float(fallback)/scale)
	return clampi(roundi(float(value) * scale),low,high) if (value is int or value is float) and is_finite(float(value)) else fallback

static func _pursuit_side(cfg: ConfigFile, section: String) -> Dictionary:
	return {
		"opponent":"replay" if int(cfg.get_value(section,"kind",0)) == 1 else "ai",
		"aiStrengthPermille":_int(cfg,section,"ai_percent",800,400,1200,10.0),
		"replayStrengthPermille":_int(cfg,section,"replay_percent",800,400,1200,10.0),
		"aiRiderId":_text(cfg.get_value(section,"ai_id",""),"",128),
	}

static func snapshot() -> Dictionary:
	var rider := load_file(RIDER)
	var physiology := {
		"weightGrams":_int(rider,"rider","weight_kg",75000,35000,180000,1000.0),
		"ftpMilliwatts":_int(rider,"rider","ftp_w",200000,20000,1000000,1000.0),
		"maxHeartRateBpm":_int(rider,"rider","hr_max_bpm",0,0,250),
		"ftpSource":str(rider.get_value("rider","ftp_source","")),
	}
	if physiology.ftpSource not in ["manual","ramp_test","twenty_minute_test"]: physiology.ftpSource = ""
	var changed := int(rider.get_value("rider","ftp_updated_at",0))
	if changed > 0: physiology.ftpUpdatedAt = preload("res://atproto_ride.gd").date(changed)
	var appearance := Appearance.new()
	appearance.load_preferences()
	var outfit := appearance.suit_id
	if appearance.profile.get("country_kit", "") == "" and appearance.profile.get("skinsuit_png", "") == "":
		outfit = "default"
	var visor := appearance.visor_id
	var race := load_file(RACE)
	var pursuit := load_file(OPPONENT)
	var progress := load_file(MADISON)
	var attempts := _int(progress,"progress","last_attempts",0,0,20)
	var groups := {
		"riderProfile":{"displayName":_text(str(appearance.profile.get("name","JIJ")).strip_edges(),"JIJ")},
		"riderPhysiology":physiology,
		"riderAppearance":{"outfitId":outfit, "helmetId":appearance.helmet_id,
			"visorId":visor if visor in ["configured","donker","doorzichtig"] else "configured"},
		"presentation":{"alwaysShowIntro":bool(load_file(DISPLAY).get_value("presentation","always_show_intro",false))},
		"racePreferences":{"aiDifficultyPermille":_int(race,"race","ai",800,400,1200,10.0),
			"keirinDernyPermille":_int(race,"race","derny",800,400,1200,10.0),
			"venueId":_text(race.get_value("race","venue_id","velodrome"),"velodrome",96)},
		"pursuitPreferences":{"individualDistanceMm":_int(pursuit,"individual","distance",0,0,10000000,1000.0),
			"teamDistanceMm":_int(pursuit,"team","distance",0,0,10000000,1000.0),
			"teamSize":clampi(int(pursuit.get_value("team","size",0)),3,4) if pursuit.has_section_key("team","size") else 0,
			"individual":_pursuit_side(pursuit,"individual"),"teamThree":_pursuit_side(pursuit,"team_3"),
			"teamFour":_pursuit_side(pursuit,"team_4")},
		"madisonProgress":{"progress":{"advancedUnlocked":bool(progress.get_value("progress","advanced_unlocked",false)),
			"lastAttempts":attempts,"lastSuccesses":_int(progress,"progress","last_successes",0,0,attempts)}},
	}
	var fields := {}
	for name in groups:
		groups[name]["$type"] = PREFIX + name
		fields["settings:" + name] = groups[name]
	return fields

static func power_snapshot(records: Dictionary, reset_at_ms: int) -> Dictionary:
	var efforts: Array[Dictionary] = []
	for seconds in preload("res://ride_analysis.gd").WINDOWS:
		var record: Dictionary = records.get(str(seconds), {})
		if record.is_empty(): continue
		var effort := {
			"durationSeconds":seconds, "averagePowerMilliwatts":clampi(roundi(float(record.watts) * 1000), 0, 10000000),
			"recordedAtMs":maxi(0, roundi(float(record.at) * 1000)),
			"rideId":preload("res://atproto_ride.gd").power_record_ride_id(str(record.id))}
		var local_date := str(record.get("local_date", "")).left(10)
		if local_date.length() == 10: effort.localDate = local_date
		efforts.append(effort)
	return {"$type":PREFIX + "riderPowerRecords", "resetAtMs":reset_at_ms, "efforts":efforts}

## The ranking of one segment outside, ridden with a trainer; {} without a time.
static func segment_snapshot(records: RefCounted, segment: String) -> Dictionary:
	var rides: Array[Dictionary] = []
	for entry: Dictionary in records.times("trainer", segment):
		var ride := {"durationMs":clampi(roundi(float(entry.seconds) * 1000.0), 1, 86400000), "recordedAtMs":maxi(0, int(entry.get("unix", 0))) * 1000,
			"averagePowerMilliwatts":clampi(roundi(float(entry.get("watts", 0.0)) * 1000.0), 0, 10000000),
			"bidon":bool(entry.get("bidon", false)), "wet":bool(entry.get("wet", false))}
		if entry.has("kmh"): ride.averageSpeedMmPerSecond = clampi(roundi(float(entry.kmh) / 3.6 * 1000.0), 0, 100000)
		rides.append(ride)
	if rides.is_empty(): return {}
	var splits := []
	for seconds in records.data.get("splits", {}).get("trainer", {}).get(segment, []):
		splits.append(clampi(roundi(float(seconds) * 1000.0), splits[-1] if not splits.is_empty() else 0, 86400000))
	return {"$type":SEGMENT_TYPE, "segmentId":segment, "times":rides, "bestSplitsMs":splits if splits.size() <= 400 else []}

## Takes over the rides of another computer. True when the ranking changed.
static func receive_segment(records: RefCounted, value: Dictionary) -> bool:
	var rides := []
	for ride: Dictionary in value.get("times", []):
		var entry := {"seconds":float(ride.durationMs) / 1000.0, "watts":roundf(float(ride.averagePowerMilliwatts) / 1000.0),
			"unix":int(float(ride.recordedAtMs) / 1000.0), "bidon":bool(ride.get("bidon", false)), "wet":bool(ride.get("wet", false))}
		if ride.has("averageSpeedMmPerSecond"): entry.kmh = snappedf(float(ride.averageSpeedMmPerSecond) * 3.6 / 1000.0, 0.01)
		rides.append(entry)
	return records.receive("trainer", str(value.get("segmentId", "")), rides, value.get("bestSplitsMs", []).map(func(ms): return float(ms) / 1000.0))

static func apply(field: String, value: Dictionary) -> bool:
	if field.begins_with(CatalogDelta.FIELD):
		return field == field_for(value) and CatalogDelta.new().apply(value)
	var filename := ""
	var sections := {}
	match field.trim_prefix("settings:"):
		"riderProfile":
			var appearance := Appearance.new()
			if appearance.load_preferences() != OK: return false
			var profile := appearance.profile.duplicate(true)
			profile.name = value.displayName
			return appearance.save_profile(profile) == OK
		"riderPhysiology":
			filename = RIDER
			sections.rider = {"weight_kg":float(value.weightGrams)/1000.0,"ftp_w":float(value.ftpMilliwatts)/1000.0,
				"hr_max_bpm":int(value.maxHeartRateBpm),"ftp_source":value.ftpSource,
				"ftp_updated_at":preload("res://atproto_ride.gd").unix(value.ftpUpdatedAt) if value.has("ftpUpdatedAt") else null}
		"riderAppearance":
			var appearance := Appearance.new()
			if appearance.load_preferences() != OK: return false
			return appearance.save_choices(value.outfitId, value.helmetId, value.visorId) == OK
		"presentation":
			filename = DISPLAY
			sections.presentation = {"always_show_intro":value.alwaysShowIntro}
		"racePreferences":
			filename = RACE
			sections.race = {"ai":float(value.aiDifficultyPermille)/10.0,"derny":float(value.keirinDernyPermille)/10.0,
				"venue_id":value.venueId}
		"pursuitPreferences":
			filename = OPPONENT
			sections.individual = {"distance":int(float(value.individualDistanceMm)/1000.0) if value.individualDistanceMm > 0 else null}
			sections.team = {"distance":int(float(value.teamDistanceMm)/1000.0) if value.teamDistanceMm > 0 else null,
				"size":int(value.teamSize) if value.teamSize > 0 else null}
			for keys in [["individual","individual"],["teamThree","team_3"],["teamFour","team_4"]]:
				var side: Dictionary = value[keys[0]]
				if not sections.has(keys[1]): sections[keys[1]] = {}
				sections[keys[1]].merge({"kind":1 if side.opponent == "replay" else 0,
					"ai_percent":float(side.aiStrengthPermille)/10.0,
					"replay_percent":float(side.replayStrengthPermille)/10.0,"ai_id":side.aiRiderId})
		"madisonProgress":
			filename = MADISON
			sections.progress = {"advanced_unlocked":value.progress.advancedUnlocked,
				"last_attempts":int(value.progress.lastAttempts),"last_successes":int(value.progress.lastSuccesses)}
	if filename.is_empty(): return false
	var cfg := load_file(filename)
	for section in sections:
		for key in sections[section]:
			cfg.set_value(section,key,sections[section][key])
	var target := Paths.user_path(filename)
	var temporary := target + ".sync-tmp"
	return cfg.save(temporary) == OK and DirAccess.rename_absolute(temporary,target) == OK
