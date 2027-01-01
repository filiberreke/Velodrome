extends RefCounted
const Paths := preload("res://config_paths.gd")
const LoadingScreen := preload("res://loading_screen.gd")
const FILENAME := "riders_config.cfg"
const Countries := preload("res://rennersboxen/race_countries.gd")
const CP := [0.0, 265.0, 240.0, 250.0]
const WPRIME := [0.0, 24120.4, 30638.0, 32658.4]
const PMAX := [0.0, 856.79, 1661.88, 1149.10]
const TYPES := ["SETTINGS_PLAYER_TAB", "RACE_TIME_TRIALLIST", "RACE_SPRINTER", "RACE_ATTACKER"]
const MORPHS := {"shoulder_width":"ShoulderWidth", "torso_mass":"TorsoMass", "hip_width":"HipWidth", "thigh_mass":"ThighMass", "calf_mass":"CalfMass", "arm_mass":"ArmMass"}
const FACTORS := ["cp_factor", "max_power_factor", "w_prime_factor"]
const STRENGTH_THRESHOLDS := [0.75, 0.87, 1.05, 1.10]
const VENUE_IDS := ["velodrome", "gent", "roubaix", "berlin"]
## Record kinds per venue: lap and 200 m with a flying start, 1 km and 4 km from a standstill.
const TIME_RECORD_KINDS := ["lap", "200m", "1000m", "4000m"]
## Calculated by rider_time_records.gd; absent until the rider has been saved or generated.
const TIME_RECORD_KEYS := ["record_lap_velodrome_s", "record_200m_velodrome_s", "record_1000m_velodrome_s", "record_4000m_velodrome_s", "record_lap_gent_s", "record_200m_gent_s", "record_1000m_gent_s", "record_4000m_gent_s", "record_lap_roubaix_s", "record_200m_roubaix_s", "record_1000m_roubaix_s", "record_4000m_roubaix_s", "record_lap_berlin_s", "record_200m_berlin_s", "record_1000m_berlin_s", "record_4000m_berlin_s"]
## Legacy keys stay readable so older catalogues still import; they are no longer shown or edited.
const RECORD_KEYS := ["record_250m_s", "record_1000m_s", "record_4000m_s", "best_5s_w", "best_15s_w", "best_60s_w", "record_lap_velodrome_s", "record_200m_velodrome_s", "record_1000m_velodrome_s", "record_4000m_velodrome_s", "record_lap_gent_s", "record_200m_gent_s", "record_1000m_gent_s", "record_4000m_gent_s", "record_lap_roubaix_s", "record_200m_roubaix_s", "record_1000m_roubaix_s", "record_4000m_roubaix_s", "record_lap_berlin_s", "record_200m_berlin_s", "record_1000m_berlin_s", "record_4000m_berlin_s"]
const METADATA_SECTION := "catalog"
const RETIRED_IDS_KEY := "retired_rider_ids"

static func time_record_key(kind: String, venue_id: String) -> String:
	return "record_%s_%s_s" % [kind, venue_id]

static func load_config(cfg: ConfigFile, path: String = "") -> String:
	if path.is_empty():
		if not preload("res://rider_catalog_delta.gd").prepare(): return "RIDER_DATABASE_SAVE_ERROR"
		path = preload("res://rider_catalog_delta.gd").source_path()
	if path.is_empty():
		cfg.clear()
		return "Rennersconfiguratie ontbreekt: " + FILENAME
	var error := read_config(path, cfg)
	if error.is_empty():
		error = validate(cfg)
	else:
		cfg.clear()
	return "" if error.is_empty() else "%s: %s" % [path, error]

static func entries(config: ConfigFile) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for section in config.get_sections():
		LoadingScreen.keep_alive()
		var slot := rider_slot(section)
		if slot > 0:
			result.append(entry(config, slot, 1 + ((slot - 1) % 3)))
	return result

static func read_config(path: String, cfg: ConfigFile) -> String:
	cfg.clear()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return "Kon configuratie niet openen: " + path
	return parse_config(file.get_as_text(), cfg)

static func parse_config(source: String, cfg: ConfigFile) -> String:
	cfg.clear()
	source = source.trim_prefix("\uFEFF")
	var error := cfg.parse(source)
	if error != OK:
		cfg.clear()
		return "Ongeldige CFG (%d)" % error
	# ConfigFile merges repeated headers and keys. Check before using its values.
	var section := ""
	var seen := {}
	var keys := {}
	var structure := config_structure(source)
	for raw_line in structure.split("\n"):
		var line := raw_line.strip_edges()
		if line.begins_with("["):
			LoadingScreen.keep_alive()
			var end := line.find("]")
			if end < 0: continue
			var header := line.substr(1, end - 1)
			if not cfg.has_section(header): continue
			if seen.has(header): return "Dubbele sectie [%s]" % header
			section = header
			seen[section] = true
			keys.clear()
		elif not section.is_empty() and not line.begins_with(";"):
			var delimiter := line.find("=")
			if delimiter < 0: continue
			var key := line.left(delimiter).strip_edges()
			if not cfg.has_section_key(section, key): continue
			if keys.has(key): return "Dubbele sleutel %s in [%s]" % [key, section]
			keys[key] = true
	return ""

static func config_structure(source: String) -> String:
	# Mask strings (including multiline values) and comments before scanning keys.
	var quoted_or_comment := RegEx.new()
	quoted_or_comment.compile('("(?:[^"\\\\]|\\\\[\\s\\S])*")|(;)[^\\r\\n]*')
	return quoted_or_comment.sub(source, "$2", true)

static func validate(cfg: ConfigFile) -> String:
	var ids := {}
	for section in cfg.get_sections():
		LoadingScreen.keep_alive()
		if not section.begins_with("rider_"): continue
		var slot := rider_slot(section)
		if slot == 0:
			return "Ongeldige rennersectie [%s] (gebruik rider_01, rider_02, …)" % section
		var category := normalized_category(cfg, section)
		if category not in ["men", "women"]:
			return "Ongeldige categorie in [%s] (verwacht men of women)" % section
		var country: Variant = cfg.get_value(section, "country", "")
		if not country is String or (not country.strip_edges().is_empty() and Countries.valid_country(country).is_empty()):
			return "Ongeldig land in [%s]" % section
		var raw_id: Variant = cfg.get_value(section, "id", section)
		if not raw_id is String:
			return "Ongeldige ID in [%s]" % section
		var id := stable_id(cfg, section)
		if id == "player":
			return "Gereserveerde ID in [%s]: player" % section
		if ids.has(id):
			return "Dubbele ID %s in [%s] en [%s]" % [id, ids[id], section]
		ids[id] = section
	return ""

static func rider_slot(section: String) -> int:
	if not section.begins_with("rider_"): return 0
	var suffix := section.substr(6)
	if not suffix.is_valid_int(): return 0
	var slot := int(suffix)
	return slot if slot > 0 and section == "rider_%02d" % slot else 0

static func stable_id(cfg: ConfigFile, section: String) -> String:
	var id := String(cfg.get_value(section, "id", section)).strip_edges()
	return section if id.is_empty() else id

static func retired_ids(cfg: ConfigFile) -> PackedStringArray:
	var saved: Variant = cfg.get_value(METADATA_SECTION, RETIRED_IDS_KEY, PackedStringArray())
	var result := PackedStringArray()
	if saved is Array or saved is PackedStringArray:
		for id in saved:
			if id is String and not id.is_empty(): result.append(id)
	return result

static func normalized_category(cfg: ConfigFile, section: String) -> String:
	var value: Variant = cfg.get_value(section, "category", "men")
	return value.strip_edges().to_lower() if value is String else ""

static func profile_kind(cfg: ConfigFile, section: String, fallback: int) -> int:
	var value: Variant = cfg.get_value(section, "profile", "")
	if value is String:
		match value.to_lower():
			"tt", "tijdrijder", "time_trialist": return 1
			"sprinter": return 2
			"aanvaller", "attacker": return 3
	return fallback

static func factor(cfg: ConfigFile, section: String, key: String) -> float:
	var value = cfg.get_value(section, key, 1.0)
	if not (value is float or value is int) or not is_finite(float(value)) or float(value) <= 0.0: return 1.0
	return clampf(float(value), 0.1, 3.0)

static func strength_stars(rider: Dictionary) -> int:
	# Compare the rider with the base values for their speciality.
	var profile: Variant = rider.get("profile", 0)
	if rider.get("is_player", false) or not (profile is int or profile is float) or not is_finite(float(profile)):
		return 0
	var kind := int(profile)
	if kind <= 0 or kind >= CP.size(): return 0

	var references := [CP[kind], PMAX[kind], WPRIME[kind]]
	var powers := ["cp_w", "max_power_w", "w_prime_j"]
	var weights := [0.50, 0.25, 0.25]
	var score := 0.0
	for index in FACTORS.size():
		var multiplier: Variant = rider.get(FACTORS[index])
		if multiplier == null:
			# Older rosters can contain the base watts and joules alone.
			var power: Variant = rider.get(powers[index])
			if not (power is int or power is float): return 0
			multiplier = float(power) / references[index]
		if not (multiplier is int or multiplier is float) or not is_finite(float(multiplier)) or multiplier <= 0.0:
			return 0
		score += float(multiplier) * weights[index]
	var stars := 1
	for threshold in STRENGTH_THRESHOLDS:
		if score < threshold and not is_equal_approx(score, threshold): break
		stars += 1
	return stars

static func stars_text(stars: int) -> String:
	return "★".repeat(stars) + "☆".repeat(5 - stars) if stars in range(1, 6) else ""

static func entry(cfg: ConfigFile, index: int, default_profile: int) -> Dictionary:
	var section := "rider_%02d" % index
	var kind := profile_kind(cfg, section, default_profile)
	var outfit := {}
	for key in ["country", "number", "jersey_color", "jersey_secondary", "shorts_color", "helmet_color", "jersey_design", "country_kit", "skinsuit_png", "helmet_png", "helmet_default", "visor", "hair_style", "hair_color", "skin_color", "bike_frame_color", "bike_accent_color", "bike_disc_color"]:
		if cfg.has_section_key(section, key): outfit[key] = cfg.get_value(section, key)
	var country := Countries.from_kit(outfit)
	if country.is_empty(): country = Countries.Box.COUNTRIES[(index - 1) % Countries.Box.COUNTRIES.size()]
	outfit["country"] = country
	var shapes := {}
	for key in MORPHS:
		if cfg.has_section_key(section, key):
			var value = cfg.get_value(section, key, 0.0)
			if (value is float or value is int) and is_finite(float(value)): shapes[MORPHS[key]] = clampf(float(value), -1.0, 1.0)
	var cp := factor(cfg, section, "cp_factor")
	var peak := factor(cfg, section, "max_power_factor")
	var reserve := factor(cfg, section, "w_prime_factor")
	var category := normalized_category(cfg, section)
	outfit["category"] = category
	var name := String(cfg.get_value(section, "name", String(TranslationServer.translate(TYPES[kind])).capitalize() + " %02d" % index)).strip_edges()
	var id := stable_id(cfg, section)
	var records := {}
	for key in RECORD_KEYS:
		var value = cfg.get_value(section, key, 0.0)
		if (value is float or value is int) and is_finite(float(value)) and float(value) > 0: records[key] = float(value)
	return {"id":id, "slot":index, "outfit_version":1, "name":name if not name.is_empty() else String(TranslationServer.translate(TYPES[kind])).capitalize(), "profile":kind, "category":category, "country":country, "jersey":outfit, "morphs":shapes,
		"cp_factor":cp, "max_power_factor":peak, "w_prime_factor":reserve, "cp_w":CP[kind]*cp, "max_power_w":maxf(CP[kind]*cp+1.0, PMAX[kind]*peak), "w_prime_j":WPRIME[kind]*reserve,
		"portrait_path":String(cfg.get_value(section, "portrait_path", "")), "portrait_url":String(cfg.get_value(section, "portrait_url", "")), "records":records}
