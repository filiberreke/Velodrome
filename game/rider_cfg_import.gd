extends RefCounted
## Read each CFG rider section independently and keep row-level diagnostics.

const Catalog := preload("res://rider_catalog.gd")
const Visual := preload("res://rider_visual.gd")
const TEXT_FIELDS := ["name", "country", "category", "profile", "country_kit", "skinsuit_png", "helmet_png",
	"helmet_default", "visor", "hair_style", "hair_color", "skin_color", "number", "jersey_color", "jersey_secondary",
	"shorts_color", "helmet_color", "jersey_design", "portrait_path", "portrait_url"]
const CATEGORIES := {"men": "men", "mannen": "men", "women": "women", "vrouwen": "women"}
const PROFILES := {"tt": "tt", "tijdrijder": "tt", "time_trialist": "tt", "sprinter": "sprinter", "aanvaller": "attacker", "attacker": "attacker"}
const VISORS := {"donker": "donker", "dark": "donker", "doorzichtig": "doorzichtig", "clear": "doorzichtig"}

static func name_key(name: String) -> String:
	return " ".join(name.strip_edges().to_lower().replace("\t", " ").split(" ", false))

static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return {"error": "RIDER_IMPORT_OPEN_ERROR"}
	var source := file.get_as_text().trim_prefix("\uFEFF")
	var sections := _sections(source)
	var section_counts := {}
	for section in sections:
		var name: String = section.name
		section_counts[name] = int(section_counts.get(name, 0)) + 1
	var rows: Array[Dictionary] = []
	var ignored := PackedStringArray()
	var checked_pngs := {}
	for index in sections.size():
		var section := sections[index]
		if not String(section.name).begins_with("rider_"): continue
		var end: int = sections[index + 1].start if index + 1 < sections.size() else source.length()
		var block := source.substr(section.start, end - section.start)
		var row := _read_rider(block, section, path.get_base_dir(), checked_pngs, ignored)
		if int(section_counts[section.name]) > 1:
			row.errors.append(["RIDER_IMPORT_DUPLICATE_SECTION", section.name])
		rows.append(row)
	return {"error": "", "rows": rows, "ignored": ignored}

static func _sections(source: String) -> Array[Dictionary]:
	# Skip quoted values and comments so literal header text inside them is not a section.
	# A closing quote must be followed by a CFG token boundary. This also helps recover
	# subsequent sections after an unterminated value.
	var token := RegEx.new()
	token.compile(r'(?m)"(?:[^"\\]|\\[\s\S])*"(?=[ \t]*(?:[;,\]\)}:]|\r?$))|;[^\r\n]*|^[ \t]*\[([\p{L}_][^\]\r\n]*)\][ \t]*(?:;[^\r\n]*)?\r?$|^[ \t]*\[(rider_[^\r\n]*)')
	var result: Array[Dictionary] = []
	var previous := 0
	var line := 1
	for match_token in token.search_all(source):
		var name := match_token.get_string(1)
		if name.is_empty(): name = match_token.get_string(2)
		if name.is_empty(): continue
		var start := match_token.get_start()
		if start > previous: line += source.count("\n", previous, start)
		previous = start
		result.append({"name": name, "line": line, "start": start})
	return result

static func _read_rider(block: String, section: Dictionary, folder: String, checked_pngs: Dictionary, ignored: PackedStringArray) -> Dictionary:
	var values := {}
	var errors: Array[Array] = []
	var warnings: Array[Array] = []
	var cleared := PackedStringArray()
	var key: String = section.name
	var config := ConfigFile.new()
	if Catalog.rider_slot(key) == 0 or config.parse(block) != OK or config.get_sections().size() > 1:
		errors.append(["RIDER_IMPORT_MALFORMED_ROW"])
	elif config.has_section(key):
		var duplicates := _duplicate_keys(block)
		for field in duplicates:
			if field == "name":
				errors.append(["RIDER_IMPORT_DUPLICATE_FIELD", field])
			elif _supports(field):
				warnings.append(["RIDER_IMPORT_DUPLICATE_FIELD", field])
				cleared.append(field)
		for field in config.get_section_keys(key):
			if not _supports(field):
				if field not in ignored: ignored.append(field)
				continue
			if field in duplicates: continue
			var raw: Variant = config.get_value(key, field)
			if raw is String and raw.strip_edges().is_empty(): continue
			var value: Variant = _value(field, raw, folder, checked_pngs)
			if value == null:
				if field == "name":
					errors.append(["RIDER_IMPORT_INVALID_FIELD", field])
				else:
					warnings.append(["RIDER_IMPORT_INVALID_FIELD", field])
					cleared.append(field)
			else:
				values[field] = value
		if values.has("helmet_png"):
			if values.get("helmet_default", false):
				warnings.append(["RIDER_IMPORT_HELMET_CONFLICT"])
				values.erase("helmet_png")
				cleared.append("helmet_png")
			elif "helmet_default" not in cleared:
				values["helmet_default"] = false
	if not values.has("name") and errors.is_empty(): errors.append(["AVATAR_NAME_REQUIRED"])
	return {"line": section.line, "section": key, "values": values, "name": values.get("name", ""),
		"errors": errors, "warnings": warnings, "cleared": cleared, "selected": false, "replace_id": ""}

static func _duplicate_keys(block: String) -> Dictionary:
	var seen := {}
	var duplicates := {}
	for raw_line in Catalog.config_structure(block).split("\n"):
		var line := raw_line.strip_edges()
		if line.begins_with("["): continue
		var delimiter := line.find("=")
		if delimiter < 1: continue
		var key := line.left(delimiter).strip_edges()
		if seen.has(key): duplicates[key] = true
		seen[key] = true
	return duplicates

static func _supports(key: String) -> bool:
	return key in TEXT_FIELDS or key in Catalog.FACTORS or key in Catalog.RECORD_KEYS or Catalog.MORPHS.has(key) or key in Visual.BIKE_COLOR_SURFACES.values()

static func _value(key: String, raw: Variant, folder: String, checked_pngs: Dictionary) -> Variant:
	if key == "helmet_default": return raw if raw is bool else null
	if key == "number": return raw if raw is int and raw >= 0 else null
	if key in Catalog.FACTORS or key in Catalog.RECORD_KEYS or Catalog.MORPHS.has(key):
		if not (raw is int or raw is float) or not is_finite(float(raw)): return null
		var number := float(raw)
		if key in Catalog.FACTORS: return number if number >= 0.1 and number <= 3.0 else null
		if Catalog.MORPHS.has(key): return number if absf(number) <= 1.0 else null
		return number if number >= 0.0 else null
	if not raw is String: return null
	var value: String = raw.strip_edges()
	var lower := value.to_lower()
	match key:
		"country":
			var country := Catalog.Countries.valid_country(value)
			return country if not country.is_empty() else null
		"category": return CATEGORIES.get(lower)
		"profile": return PROFILES.get(lower)
		"country_kit":
			var kit := Catalog.Countries.valid_country(value)
			return kit if not kit.is_empty() and ResourceLoader.exists(Visual.national_kit_path(kit, "skinsuit"), "Texture2D") else null
		"skinsuit_png", "helmet_png":
			var png := _local_path(value, folder)
			if not checked_pngs.has(png):
				checked_pngs[png] = Visual.load_outfit_png(png) != null
			return png if checked_pngs[png] else null
		"visor": return VISORS.get(lower)
		"hair_style": return lower if lower in Visual.HAIR_STYLES else null
		"hair_color":
			return value if Visual.HAIR_COLORS.has(lower) or value.is_valid_html_color() else null
		"jersey_color", "jersey_secondary", "shorts_color", "helmet_color":
			return value if value.is_valid_html_color() else null
		"portrait_path": return _local_path(value, folder)
		"portrait_url": return value if lower.begins_with("https://") else null
	if key == "skin_color" or key in Visual.BIKE_COLOR_SURFACES.values():
		var paint := Visual.normalized_hex_color(value)
		return paint if not paint.is_empty() else null
	return value

static func _local_path(value: String, folder: String) -> String:
	var path := value.replace("\\", "/")
	return (path if path.is_absolute_path() else folder.path_join(path)).simplify_path()
