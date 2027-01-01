extends RefCounted
## Portable overrides by stable ID; bundled rows and local asset paths stay on device.
const Storage := preload("res://player_storage.gd")
const Countries := preload("res://rennersboxen/race_countries.gd")
const TYPE := "be.wielerpraat.velodrome.temp.sync.operation#catalogRiderDelta"
const FIELD := "settings:catalogRiderDelta:"
const TEXT := ["name", "profile", "category", "country", "country_kit", "jersey_color", "jersey_secondary", "shorts_color", "helmet_color", "jersey_design", "visor", "hair_style", "hair_color", "skin_color", "bike_frame_color", "bike_accent_color", "bike_disc_color", "skinsuit_png", "helmet_png"]
const NUMBERS := ["number", "cp_factor", "max_power_factor", "w_prime_factor", "shoulder_width", "torso_mass", "hip_width", "thigh_mass", "calf_mass", "arm_mass", "record_250m_s", "record_1000m_s", "record_4000m_s", "best_5s_w", "best_15s_w", "best_60s_w", "record_lap_velodrome_s", "record_200m_velodrome_s", "record_1000m_velodrome_s", "record_4000m_velodrome_s", "record_lap_gent_s", "record_200m_gent_s", "record_1000m_gent_s", "record_4000m_gent_s", "record_lap_roubaix_s", "record_200m_roubaix_s", "record_1000m_roubaix_s", "record_4000m_roubaix_s", "record_lap_berlin_s", "record_200m_berlin_s", "record_1000m_berlin_s", "record_4000m_berlin_s"]
const FLAGS := ["helmet_default"]
const SCALE := 1000000.0
const FIRST_CUSTOM_SLOT := 201
var base_path := "res://config/riders_config.example.cfg"
var config_path := "user://config/riders_config.cfg"
var state_path := "user://config/rider-catalog-sync.json"
var issue := ""

static func source_path() -> String:
	if Storage.selection == "atproto":
		return "user://config/riders_config.cfg" if FileAccess.file_exists("user://config/riders_config.cfg") else "res://config/riders_config.example.cfg"
	return preload("res://config_paths.gd").resolve_project("riders_config.cfg", true)

static func prepare() -> bool:
	if Storage.selection != "atproto" or not FileAccess.file_exists("user://config/rider-catalog-sync.json"): return true
	return not new().snapshot().has("error")

static func empty_delta(id: String, kind: String = "standard") -> Dictionary:
	return {"$type":TYPE, "riderId":id, "kind":kind, "values":[], "cleared":[]}

static func valid_id(id: String) -> bool:
	return not id.is_empty() and id.length() <= 128 and id != "player" and id.to_ascii_buffer().get_string_from_ascii() == id \
		and id.replace("_", "").replace("-", "").is_valid_identifier()

static func relocate_custom(cfg: ConfigFile) -> bool:
	var bundled := ConfigFile.new()
	if bundled.load("res://config/riders_config.example.cfg") != OK: return false
	var standard := {}
	for section in bundled.get_sections():
		if section.begins_with("rider_"): standard[str(bundled.get_value(section, "id", section))] = section
	var changed := false
	var slot := FIRST_CUSTOM_SLOT
	for section in cfg.get_sections():
		if not section.begins_with("rider_") or not section.substr(6).is_valid_int(): continue
		var old_slot := int(section.substr(6))
		var id := str(cfg.get_value(section, "id", section))
		if old_slot >= FIRST_CUSTOM_SLOT or standard.has(id): continue
		while cfg.has_section("rider_%02d" % slot): slot += 1
		var target := "rider_%02d" % slot
		var look := {}
		for key in cfg.get_section_keys(section):
			look[key] = cfg.get_value(section, key)
			cfg.set_value(target, key, look[key])
		cfg.set_value(target, "id", id)
		if not cfg.has_section_key(target, "profile"): cfg.set_value(target, "profile", ["tt", "sprinter", "attacker"][(old_slot - 1) % 3])
		if not cfg.has_section_key(target, "country"):
			var country := Countries.from_kit(look)
			cfg.set_value(target, "country", country if not country.is_empty() else Countries.Box.COUNTRIES[(old_slot - 1) % Countries.Box.COUNTRIES.size()])
		cfg.erase_section(section)
		changed = true
	# Older standard women's rosters occupied 200..223. Keep their IDs and move
	# those sections to the reserved bundled range after freeing custom slots.
	for section in cfg.get_sections():
		if not section.begins_with("rider_") or not section.substr(6).is_valid_int() or int(section.substr(6)) < 200: continue
		var id := str(cfg.get_value(section, "id", section))
		if not standard.has(id): continue
		var target: String = standard[id]
		if target == section or cfg.has_section(target): continue
		for key in cfg.get_section_keys(section): cfg.set_value(target, key, cfg.get_value(section, key))
		cfg.set_value(target, "id", id)
		cfg.erase_section(section)
		changed = true
	return changed

func _state() -> Dictionary:
	if not FileAccess.file_exists(state_path): return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(state_path))
	if not value is Dictionary or value.get("version") != 1:
		issue = "InvalidCatalogState"
		return {}
	return value

func _write(path: String, content: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir())) != OK: return false
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_string(content)
	file.flush()
	var error := file.get_error()
	file.close()
	return error == OK and DirAccess.rename_absolute(path + ".tmp", path) == OK

func _recover(state: Dictionary) -> bool:
	if not state.has("pending"): return true
	if not _write(config_path, str(state.pending)): return false
	state.erase("pending")
	return _write(state_path, JSON.stringify(state))

func _kit(value: String, key: String) -> String:
	var part := "skinsuit.png" if key == "skinsuit_png" else "helmet.png"
	var prefix := "res://assets/riders/national_kits/"
	if not value.begins_with(prefix) or value.get_file() != part: return ""
	var country := value.trim_prefix(prefix).get_base_dir()
	return country if country.is_valid_identifier() else ""

func _rows(cfg: ConfigFile) -> Dictionary:
	var rows := {}
	for section in cfg.get_sections():
		if not section.begins_with("rider_") or not section.substr(6).is_valid_int(): continue
		var id := str(cfg.get_value(section, "id", section)).strip_edges()
		if not valid_id(id) or rows.has(id):
			issue = "InvalidCatalogId"
			return {}
		var values := {}
		var extras := {}
		for key in cfg.get_section_keys(section):
			var value: Variant = cfg.get_value(section, key)
			if key in TEXT:
				if not value is String or value.to_utf8_buffer().size() > 512:
					issue = "InvalidCatalogValue"
					continue
				if key in ["skinsuit_png", "helmet_png"] and not value.is_empty():
					var kit := _kit(value, key)
					if kit.is_empty():
						extras[key] = value
						continue
					value = kit
				if key == "profile":
					value = {"tijdrijder":"tt", "time_trialist":"tt", "aanvaller":"attacker"}.get(value, value)
				values[key] = value
			elif key in NUMBERS:
				if (value is int or value is float) and is_finite(float(value)) and absf(float(value)) <= 10000000:
					values[key] = roundi(float(value) * SCALE)
				else: issue = "InvalidCatalogValue"
			elif key in FLAGS:
				if value is bool: values[key] = value
				else: issue = "InvalidCatalogValue"
			elif key != "id": extras[key] = value
		rows[id] = {"section":section, "values":values, "extras":extras}
	return rows

func _delta_values(delta: Dictionary) -> Dictionary:
	var values := {}
	for item in delta["values"]:
		values[str(item.key)] = item.get("text", item.get("number", item.get("flag")))
	return values

func _pack(id: String, kind: String, values: Dictionary, cleared: Array) -> Dictionary:
	var delta := empty_delta(id, kind)
	var keys := values.keys()
	keys.sort()
	for key in keys:
		var column := "text" if key in TEXT else ("number" if key in NUMBERS else "flag")
		delta["values"].append({"key":key, column:values[key]})
	cleared.sort()
	delta.cleared = cleared
	return delta

func snapshot() -> Dictionary:
	issue = ""
	var state := _state()
	if not issue.is_empty() or not _recover(state): return {"error":"InvalidCatalogState"}
	var base := ConfigFile.new()
	if base.load(base_path) != OK: return {"error":"MissingCatalogBase"}
	var current := ConfigFile.new()
	if current.load(config_path if FileAccess.file_exists(config_path) else base_path) != OK: return {"error":"InvalidCatalog"}
	var defaults := _rows(base)
	var actual := _rows(current)
	if not issue.is_empty(): return {"error":issue}
	var previous: Dictionary = state.get("visible", defaults)
	var deltas: Dictionary = state.get("deltas", {})
	for retired in current.get_value("catalog", "retired_rider_ids", PackedStringArray()):
		if valid_id(str(retired)) and not actual.has(retired) and not deltas.has(retired): deltas[retired] = empty_delta(retired, "deleted")
	var ids := previous.keys()
	for id in actual:
		if not id in ids: ids.append(id)
	for id in ids:
		if not actual.has(id):
			if previous.has(id): deltas[id] = empty_delta(id, "deleted")
			continue
		var row: Dictionary = actual[id]
		var old: Dictionary = previous.get(id, {}).get("values", {})
		var baseline: Dictionary = defaults.get(id, {}).get("values", {})
		var delta: Dictionary = deltas.get(id, empty_delta(id, "standard" if defaults.has(id) else "custom"))
		var values := _delta_values(delta)
		var cleared: Array = delta.cleared.duplicate()
		var keys := old.keys()
		for key in row["values"]:
			if not key in keys: keys.append(key)
		var changed := not previous.has(id)
		for key in keys:
			if row.extras.has(key) or row["values"].get(key) == old.get(key): continue
			changed = true
			values.erase(key)
			cleared.erase(key)
			if row["values"].has(key) and (not baseline.has(key) or row["values"][key] != baseline[key]): values[key] = row["values"][key]
			elif not row["values"].has(key) and baseline.has(key): cleared.append(key)
		if changed:
			# Custom rows cannot depend on the receiving device's allocated slot.
			if not defaults.has(id):
				values["profile"] = row["values"].get("profile", ["tt", "sprinter", "attacker"][(int(row.section.substr(6)) - 1) % 3])
				var look := {}
				for key in current.get_section_keys(row.section): look[key] = current.get_value(row.section, key)
				var country := Countries.from_kit(look)
				values["country"] = country if not country.is_empty() else Countries.Box.COUNTRIES[(int(row.section.substr(6)) - 1) % Countries.Box.COUNTRIES.size()]
			deltas[id] = _pack(id, "standard" if defaults.has(id) else "custom", values, cleared)
	for delta in deltas.values():
		if not validate(delta): return {"error":"InvalidCatalogDelta"}
	if not _publish(state, base, actual, deltas): return {"error":"CatalogSaveFailed"}
	var result := {}
	for id in deltas: result[FIELD + id] = deltas[id]
	return result

func _publish(state: Dictionary, base: ConfigFile, local_rows: Dictionary, deltas: Dictionary) -> bool:
	var old := ConfigFile.new()
	if old.load(config_path) == OK:
		for section in old.get_sections():
			if section.begins_with("rider_") or section == "catalog": continue
			for key in old.get_section_keys(section): base.set_value(section, key, old.get_value(section, key))
	var sections := {}
	for section in base.get_sections():
		if section.begins_with("rider_"): sections[str(base.get_value(section, "id", section))] = section
	var retired := PackedStringArray()
	var ids := deltas.keys()
	ids.sort()
	for id in ids:
		var delta: Dictionary = deltas[id]
		var section: String = sections.get(id, "")
		if delta.kind == "deleted":
			if not section.is_empty(): base.erase_section(section)
			retired.append(id)
			continue
		if section.is_empty():
			if delta.kind == "standard": continue # Unknown/removed bundled rider: retain the override for a later version.
			var slot := FIRST_CUSTOM_SLOT
			while base.has_section("rider_%02d" % slot): slot += 1
			section = "rider_%02d" % slot
			sections[id] = section
		base.set_value(section, "id", id)
		for key in delta.cleared:
			if base.has_section_key(section, key): base.erase_section_key(section, key)
		for item in delta["values"]:
			var key := str(item.key)
			var value: Variant = item.get("text", item.get("number", item.get("flag")))
			if key in NUMBERS: value = float(value) / SCALE
			if key in ["skinsuit_png", "helmet_png"] and not str(value).is_empty():
				value = "res://assets/riders/national_kits/%s/%s" % [value, "skinsuit.png" if key == "skinsuit_png" else "helmet.png"]
			base.set_value(section, key, value)
	# Preserve nonportable fields only on the originating device.
	for id in local_rows:
		var section: String = sections.get(id, "")
		if section.is_empty() or not base.has_section(section): continue
		for key in local_rows[id].extras: base.set_value(section, key, local_rows[id].extras[key])
	base.set_value("catalog", "retired_rider_ids", retired)
	state.version = 1
	state.deltas = deltas
	state.visible = _rows(base)
	if not issue.is_empty(): return false
	var text := base.encode_to_text()
	if state.get("pending", "") == text and FileAccess.get_file_as_string(config_path) == text: return true
	if FileAccess.file_exists(state_path) and FileAccess.get_file_as_string(state_path) == JSON.stringify(state) and FileAccess.file_exists(config_path) and FileAccess.get_file_as_string(config_path) == text: return true
	state.pending = text
	if not _write(state_path, JSON.stringify(state)) or not _recover(state): return false
	return true

func apply(delta: Dictionary) -> bool:
	if not validate(delta): return false
	var captured := snapshot()
	if captured.has("error"): return false
	var state := _state()
	var base := ConfigFile.new()
	if base.load(base_path) != OK: return false
	var current := ConfigFile.new()
	if current.load(config_path if FileAccess.file_exists(config_path) else base_path) != OK: return false
	var deltas: Dictionary = state.get("deltas", {})
	deltas[str(delta.riderId)] = delta
	return _publish(state, base, _rows(current), deltas)

static func validate(delta: Dictionary) -> bool:
	for key in delta:
		if key not in ["$type", "riderId", "kind", "values", "cleared"]: return false
	if delta.get("$type") != TYPE or not valid_id(str(delta.get("riderId", ""))) or delta.get("kind") not in ["standard", "custom", "deleted"]: return false
	if not delta.get("values") is Array or not delta.get("cleared") is Array or delta["values"].size() > 36 or delta.cleared.size() > 36: return false
	if delta.kind == "deleted" and (not delta["values"].is_empty() or not delta.cleared.is_empty()): return false
	var seen := {}
	for key in delta.cleared:
		if key not in TEXT + NUMBERS + FLAGS or seen.has(key): return false
		seen[key] = true
	for item in delta["values"]:
		if not item is Dictionary: return false
		var key: Variant = item.get("key")
		if key not in TEXT + NUMBERS + FLAGS or seen.has(key) or item.size() != 2: return false
		seen[key] = true
		if key in TEXT:
			if not item.get("text") is String or item.text.to_utf8_buffer().size() > 512: return false
			if key in ["skinsuit_png", "helmet_png", "country_kit"] and not item.text.is_empty() and not item.text.is_valid_identifier(): return false
			if key == "profile" and item.text not in ["tt", "sprinter", "attacker"]: return false
			if key == "category" and item.text not in ["men", "women"]: return false
			if key == "country" and not item.text.is_empty() and Countries.valid_country(item.text).is_empty(): return false
			if key in ["jersey_color", "jersey_secondary", "shorts_color", "helmet_color", "hair_color", "skin_color", "bike_frame_color", "bike_accent_color", "bike_disc_color"] and not item.text.is_empty() and not Color.html_is_valid(item.text): return false
		elif key in NUMBERS:
			if not (item.get("number") is int or item.get("number") is float) or not is_finite(float(item.number)) or float(item.number) != roundf(float(item.number)) or absf(float(item.number)) > 10000000000000: return false
			var value := float(item.number) / SCALE
			if key in ["cp_factor", "max_power_factor", "w_prime_factor"] and (value < 0.1 or value > 3.0): return false
			if key in ["shoulder_width", "torso_mass", "hip_width", "thigh_mass", "calf_mass", "arm_mass"] and absf(value) > 1.0: return false
			if (key == "number" or key.begins_with("record_") or key.begins_with("best_")) and value < 0: return false
		elif not item.get("flag") is bool: return false
	if delta.kind == "custom":
		var fields := {}
		for item in delta["values"]: fields[item.key] = item.get("text")
		if str(fields.get("name", "")).strip_edges().is_empty() or fields.get("profile") not in ["tt", "sprinter", "attacker"] or Countries.valid_country(str(fields.get("country", ""))).is_empty(): return false
	return true
