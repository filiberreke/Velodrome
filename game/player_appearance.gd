extends RefCounted
## Avatar settings and one-time migration from the old player configuration sources.
const Visual := preload("res://rider_visual.gd")
const Catalog := preload("res://rider_catalog.gd")
const Countries := preload("res://rennersboxen/race_countries.gd")
const Paths := preload("res://config_paths.gd")
const SAVE_PATH := "user://config/player_appearance.cfg"
const KEYS := ["country_kit", "skinsuit_png", "helmet_png", "visor"]
const PROFILE_KEYS := ["name", "country", "category", "country_kit", "skinsuit_png",
	"helmet_png", "helmet_default", "visor", "hair_style", "hair_color", "skin_color"]
const SECTION := "avatar"
const COUNTRY_NAMES := {
	"denmark": "COUNTRY_DENMARK", "portugal": "Portugal", "italy": "COUNTRY_ITALY",
	"great_britain": "COUNTRY_GREAT_BRITAIN", "australia": "COUNTRY_AUSTRALIA",
	"new_zealand": "COUNTRY_NEW_ZEALAND", "germany": "COUNTRY_GERMANY", "france": "COUNTRY_FRANCE",
	"netherlands": "COUNTRY_NETHERLANDS", "united_states": "COUNTRY_UNITED_STATES","spain": "COUNTRY_SPAIN",
"switzerland": "COUNTRY_SWITZERLAND",
"poland": "COUNTRY_POLAND",
"japan": "Japan",
"china": "China",
"czechia": "COUNTRY_CZECHIA",
"austria": "COUNTRY_AUSTRIA",
"kazakhstan": "COUNTRY_KAZAKHSTAN",
"mexico": "Mexico",
"argentina": "COUNTRY_ARGENTINA",
"turkey": "COUNTRY_TURKIYE",
"venezuela": "Venezuela",
"ireland": "COUNTRY_IRELAND",
"colombia": "Colombia",
}
var settings_path: String
var profile: Dictionary = {}
var suit_id := "configured"
var helmet_id := "configured"
var visor_id := "configured"
var suit_options: Array[Dictionary] = []
var helmet_options: Array[Dictionary] = []

func _init(path: String = SAVE_PATH) -> void:
	settings_path = path
	suit_options = [
		{"id": "configured", "label": "APPEARANCE_CURRENT_SELECTION", "path": ""},
		{"id": "default", "label": "APPEARANCE_DEFAULT_COLOURS", "path": ""},
		{"id": "belgium", "label": "RIDER_BELGIUM", "path": "res://assets/riders/national_kits/belgium/skinsuit.png"},
	]
	helmet_options = [
		{"id": "configured", "label": "APPEARANCE_CURRENT_SELECTION", "path": ""},
		{"id": "default", "label": "APPEARANCE_DEFAULT_COLOURS", "path": ""},
		{"id": "white", "label": "APPEARANCE_WHITE", "path": "res://assets/riders/national_kits/denmark/helmet.png"},
		{"id": "belgium", "label": "RIDER_BELGIUM", "path": "res://assets/riders/national_kits/belgium/helmet.png"},
	]
	# Use resource paths directly so exported builds do not depend on raw JSON inclusion.
	for id in COUNTRY_NAMES:
		var suit_path := Visual.national_kit_path(id, "skinsuit")
		if ResourceLoader.exists(suit_path, "Texture2D"):
			suit_options.append({"id": id, "label": COUNTRY_NAMES[id], "path": suit_path})
		# Plain white shells are represented by a single clear option.
		var helmet_path := Visual.national_kit_path(id, "helmet")
		if ResourceLoader.exists(helmet_path, "Texture2D"):
			helmet_options.append({"id": id, "label": COUNTRY_NAMES[id], "path": helmet_path})

func _find(options: Array[Dictionary], id: String) -> Dictionary:
	for option in options:
		if option.id == id: return option
	return options[0]

static func defaults() -> Dictionary:
	var result := {
		"name": "JIJ", "country": "belgium", "category": "men", "country_kit": "",
		"skinsuit_png": "", "helmet_png": "", "helmet_default": false, "visor": "",
		"hair_style": "low_bun", "hair_color": "", "skin_color": "",
	}
	for key in Visual.BIKE_COLOR_SURFACES.values():
		result[key] = ""
	for key in Catalog.MORPHS:
		result[key] = 0.0
	return result

static func normalize(values: Dictionary) -> Dictionary:
	var result := defaults()
	for key in PROFILE_KEYS:
		if values.get(key) is String:
			result[key] = values[key].strip_edges()
	result.name = result.name if not result.name.is_empty() else "JIJ"
	result.country = Countries.valid_country(result.country)
	if result.country.is_empty(): result.country = "belgium"
	result.category = "women" if result.category.to_lower() == "women" else "men"
	result.helmet_default = values.get("helmet_default", false) == true
	result.visor = result.visor.to_lower()
	if result.visor not in ["donker", "doorzichtig"]: result.visor = ""
	result.skin_color = Visual.normalized_hex_color(result.skin_color)
	result.hair_style = result.hair_style.to_lower()
	if result.hair_style not in Visual.HAIR_STYLES: result.hair_style = "low_bun"
	for key in Visual.BIKE_COLOR_SURFACES.values():
		result[key] = Visual.normalized_bike_color(str(values.get(key, "")))
	for key in Catalog.MORPHS:
		var value: Variant = values.get(key, 0.0)
		if (value is float or value is int) and is_finite(float(value)):
			result[key] = clampf(float(value), -1.0, 1.0)
	return result

static func body_shapes(values: Dictionary) -> Dictionary:
	var result := {}
	for key in Catalog.MORPHS:
		if values.has(key): result[Catalog.MORPHS[key]] = values[key]
	return result

func load_preferences(legacy_player: Dictionary = {}) -> Error:
	var cfg := ConfigFile.new()
	var source := settings_path
	if settings_path == SAVE_PATH and not FileAccess.file_exists(source):
		source = "user://player_appearance.cfg"
	var error := cfg.load(source) if FileAccess.file_exists(source) else ERR_FILE_NOT_FOUND
	var values := legacy_player.duplicate()
	if error == OK and cfg.has_section(SECTION):
		values.clear()
		for key in cfg.get_section_keys(SECTION):
			values[key] = cfg.get_value(SECTION, key)
		_set_profile(normalize(values))
		return OK

	if error == OK:
		values = resolve(values, str(cfg.get_value("appearance", "suit", "configured")),
			str(cfg.get_value("appearance", "helmet", "configured")),
			str(cfg.get_value("appearance", "visor", "configured")))
	if settings_path == SAVE_PATH:
		var profile_cfg := ConfigFile.new()
		var profile_path := Paths.resolve_user("rider_profile.cfg")
		var profile_error := profile_cfg.load(profile_path) if FileAccess.file_exists(profile_path) else ERR_FILE_NOT_FOUND
		if profile_error == OK:
			for key in ["name", "country", "category"]:
				var value: Variant = profile_cfg.get_value("rider", key, "")
				if value is String and not value.strip_edges().is_empty():
					values[key] = value
		elif profile_error != ERR_FILE_NOT_FOUND and error in [OK, ERR_FILE_NOT_FOUND]:
			error = profile_error
	if not values.has("category") and str(values.get("sex", "")).to_lower() == "female":
		values["category"] = "women"
	values["country"] = Countries.from_kit(values)
	_set_profile(normalize(values))
	if error != OK and error != ERR_FILE_NOT_FOUND:
		return error
	# Legacy sources are only read. Save the migrated profile once, retaining
	# the original appearance bytes before adding the canonical section.
	if settings_path == SAVE_PATH:
		return save_profile(profile, cfg)
	return OK

func _set_profile(values: Dictionary) -> void:
	profile = values
	suit_id = "configured"
	helmet_id = "default" if profile.helmet_default else "configured"
	visor_id = profile.visor if not profile.visor.is_empty() else "configured"
	for option in suit_options:
		if option.id == profile.country_kit and profile.skinsuit_png in ["", option.path]:
			suit_id = option.id
			break
	if not profile.helmet_default and not profile.helmet_png.is_empty():
		for option in helmet_options:
			if option.path == profile.helmet_png:
				helmet_id = option.id
				break

func save_choices(suit: String, helmet: String, visor: String, rider_name: Variant = null) -> Error:
	var values := resolve(profile, suit, helmet, visor)
	if rider_name is String: values["name"] = rider_name
	return save_profile(values)

func save_profile(values: Dictionary, migration_source: ConfigFile = null) -> Error:
	var cfg := migration_source if migration_source != null else ConfigFile.new()
	var exists := FileAccess.file_exists(settings_path)
	if exists and migration_source == null:
		var load_error := cfg.load(settings_path)
		if load_error != OK: return load_error
	var location := ProjectSettings.globalize_path(settings_path)
	if settings_path == SAVE_PATH:
		var directory_error := DirAccess.make_dir_recursive_absolute(location.get_base_dir())
		if directory_error != OK: return directory_error
	if exists:
		var backup := location + (".pre-avatar.bak" if not cfg.has_section(SECTION) else ".bak")
		if not backup.ends_with(".pre-avatar.bak") or not FileAccess.file_exists(backup):
			var backup_error := DirAccess.copy_absolute(location, backup)
			if backup_error != OK: return backup_error
	var next := normalize(values)
	for key in next:
		cfg.set_value(SECTION, key, next[key])
	var pending := "%s.%d.%d.tmp" % [location, OS.get_process_id(), Time.get_ticks_usec()]
	var error := cfg.save(pending)
	if error == OK: error = DirAccess.rename_absolute(pending, location)
	if error != OK:
		if FileAccess.file_exists(pending): DirAccess.remove_absolute(pending)
		return error
	_set_profile(next)
	return OK

func resolve(base: Dictionary, suit: String = "", helmet: String = "", visor: String = "") -> Dictionary:
	if suit.is_empty(): suit = suit_id if profile.is_empty() else "configured"
	if helmet.is_empty(): helmet = helmet_id if profile.is_empty() else "configured"
	if visor.is_empty(): visor = visor_id if profile.is_empty() else "configured"
	var result := base.duplicate(true)
	var selected_suit := _find(suit_options, suit)
	if selected_suit.id != "configured":
		result["country_kit"] = "" if selected_suit.id == "default" else selected_suit.id
		result["skinsuit_png"] = selected_suit.path
	var selected_helmet := _find(helmet_options, helmet)
	if selected_helmet.id != "configured":
		result["helmet_png"] = selected_helmet.path
		result["helmet_default"] = selected_helmet.id == "default"
	if visor in ["donker", "doorzichtig", "default"]: result["visor"] = "" if visor == "default" else visor
	return result

static func prepare_rider(rider: Node, config: Dictionary) -> void:
	var appearance: Dictionary = rider.get_meta("jersey_config", {}).duplicate()
	appearance.merge(config, true)
	rider.set_meta("jersey_config", appearance)
	var shapes := body_shapes(config)
	if not shapes.is_empty(): rider.set_meta("body_shapes", shapes)

static func apply_to_rider(rider: Node, config: Dictionary, apply_shapes: bool = false) -> void:
	rider.call("apply_outfit", config)
	if apply_shapes:
		rider.call("apply_body_shapes", body_shapes(config))
	if rider.get("female"):
		if config.has("hair_style"): rider.call("set_hair_style", str(config.hair_style))
		if config.has("hair_color"): rider.call("set_hair_color", str(config.hair_color))
