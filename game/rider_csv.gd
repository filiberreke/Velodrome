extends RefCounted
## Parse one rider per physical CSV line so a malformed line does not consume later riders.

const Catalog := preload("res://rider_catalog.gd")
const Visual := preload("res://rider_visual.gd")
const ALIASES := {"naam": "name", "rennernaam": "name", "land": "country", "categorie": "category", "specialiteit": "profile"}
const TEXT_FIELDS := ["name", "country", "category", "profile", "country_kit", "skinsuit_png", "helmet_png",
	"helmet_default", "visor", "hair_style", "hair_color", "number", "jersey_color", "jersey_secondary",
	"shorts_color", "helmet_color", "jersey_design", "portrait_path", "portrait_url"]
const CATEGORIES := {"men": "men", "mannen": "men", "women": "women", "vrouwen": "women"}
const PROFILES := {"tt": "tt", "tijdrijder": "tt", "time_trialist": "tt", "sprinter": "sprinter", "aanvaller": "attacker", "attacker": "attacker"}
const VISORS := {"donker": "donker", "dark": "donker", "doorzichtig": "doorzichtig", "clear": "doorzichtig"}

static func name_key(name: String) -> String:
	return " ".join(name.strip_edges().to_lower().replace("\t", " ").split(" ", false))

static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return {"error": "RIDER_CSV_OPEN_ERROR"}
	var lines := file.get_as_text().trim_prefix("\uFEFF").split("\n")
	var header_index := 0
	while header_index < lines.size() and lines[header_index].strip_edges().is_empty(): header_index += 1
	if header_index == lines.size(): return {"error": "RIDER_CSV_MISSING_HEADER"}
	var columns := PackedStringArray()
	var delimiter := ""
	for candidate in [",", ";", "\t"]:
		var header := _cells(lines[header_index].trim_suffix("\r"), candidate)
		var keys := PackedStringArray()
		for cell in header:
			var key := cell.strip_edges().to_lower().replace("-", "_").replace(" ", "_")
			keys.append(ALIASES.get(key, key))
		if "name" in keys and keys.size() > columns.size():
			columns = keys
			delimiter = candidate
	if delimiter.is_empty(): return {"error": "RIDER_CSV_MISSING_HEADER"}

	var ignored := PackedStringArray()
	for key in columns:
		if not key.is_empty() and not _supports(key) and key not in ignored: ignored.append(key)
	var rows: Array[Dictionary] = []
	var checked_pngs := {}
	for index in range(header_index + 1, lines.size()):
		if lines[index].strip_edges().is_empty(): continue
		var cells := _cells(lines[index].trim_suffix("\r"), delimiter)
		var values := {}
		var errors: Array[Array] = []
		var warnings: Array[Array] = []
		var cleared := PackedStringArray()
		if cells.is_empty() or cells.size() > columns.size():
			errors.append(["RIDER_CSV_MALFORMED_ROW"])
		else:
			var seen := {}
			for column in cells.size():
				var key := columns[column]
				var text := cells[column].strip_edges()
				if text.is_empty() or not _supports(key): continue
				if seen.has(key):
					var duplicate := ["RIDER_CSV_DUPLICATE_FIELD", key]
					if key == "name":
						if not errors.has(duplicate): errors.append(duplicate)
					else:
						if not warnings.has(duplicate): warnings.append(duplicate)
						if key not in cleared: cleared.append(key)
					values.erase(key)
					continue
				seen[key] = true
				var value: Variant = _value(key, text, path.get_base_dir(), checked_pngs)
				if value == null:
					warnings.append(["RIDER_CSV_INVALID_FIELD", key])
					cleared.append(key)
				else:
					values[key] = value
			if not values.has("name") and errors.is_empty(): errors.append(["AVATAR_NAME_REQUIRED"])
			if values.has("helmet_png"):
				if values.get("helmet_default", false):
					warnings.append(["RIDER_CSV_HELMET_CONFLICT"])
					values.erase("helmet_png")
					cleared.append("helmet_png")
				elif "helmet_default" not in cleared:
					values["helmet_default"] = false
		rows.append({"line": index + 1, "values": values, "name": values.get("name", ""),
			"errors": errors, "warnings": warnings, "cleared": cleared, "selected": false, "replace_id": ""})
	return {"error": "", "rows": rows, "ignored": ignored}

static func _supports(key: String) -> bool:
	return key in TEXT_FIELDS or key in Catalog.FACTORS or key in Catalog.RECORD_KEYS or Catalog.MORPHS.has(key) or key in Visual.BIKE_COLOR_SURFACES.values()

static func _value(key: String, value: String, folder: String, checked_pngs: Dictionary) -> Variant:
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
		"helmet_default":
			if lower in ["true", "1", "yes", "ja"]: return true
			if lower in ["false", "0", "no", "nee"]: return false
			return null
		"visor": return VISORS.get(lower)
		"hair_style": return lower if lower in Visual.HAIR_STYLES else null
		"hair_color":
			return value if Visual.HAIR_COLORS.has(lower) or value.is_valid_html_color() else null
		"jersey_color", "jersey_secondary", "shorts_color", "helmet_color":
			return value if value.is_valid_html_color() else null
		"number": return int(value) if value.is_valid_int() and int(value) >= 0 else null
		"portrait_path": return _local_path(value, folder)
		"portrait_url": return value if lower.begins_with("https://") else null
	if key in Visual.BIKE_COLOR_SURFACES.values():
		var paint := Visual.normalized_bike_color(value)
		return paint if not paint.is_empty() else null
	if key in Catalog.FACTORS or key in Catalog.RECORD_KEYS or Catalog.MORPHS.has(key):
		var numeric := value.replace(",", ".")
		if not numeric.is_valid_float() or not is_finite(float(numeric)): return null
		var number := float(numeric)
		if key in Catalog.FACTORS: return number if number >= 0.1 and number <= 3.0 else null
		if Catalog.MORPHS.has(key): return number if absf(number) <= 1.0 else null
		return number if number >= 0.0 else null
	return value

static func _local_path(value: String, folder: String) -> String:
	var path := value.replace("\\", "/")
	return (path if path.is_absolute_path() else folder.path_join(path)).simplify_path()

static func _cells(line: String, delimiter: String) -> PackedStringArray:
	var fields := PackedStringArray()
	var field := ""
	var quoted := false
	var closed := false
	var offset := 0
	while offset < line.length():
		var letter := line[offset]
		if quoted:
			if letter == "\"":
				if offset + 1 < line.length() and line[offset + 1] == "\"":
					field += letter
					offset += 1
				else:
					quoted = false
					closed = true
			else:
				field += letter
		elif letter == delimiter:
			fields.append(field)
			field = ""
			closed = false
		elif letter == "\"":
			if closed or not field.strip_edges().is_empty(): return PackedStringArray()
			field = ""
			quoted = true
		elif closed:
			if letter not in [" ", "\t"]: return PackedStringArray()
		else:
			field += letter
		offset += 1
	if quoted: return PackedStringArray()
	fields.append(field)
	return fields
