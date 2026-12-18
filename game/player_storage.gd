extends RefCounted

const REGISTRY := "players.cfg"
const LEGACY := "legacy"
static var original_root := OS.get_user_data_dir()
static var original_custom_dir := bool(ProjectSettings.get_setting("application/config/use_custom_user_dir", false))
static var original_dir_name := str(ProjectSettings.get_setting("application/config/custom_user_dir_name", ""))
static var selection := ""
static var local_id := ""
static var active_name := ""

static func shared_path(relative: String) -> String:
	return original_root.path_join(relative)

static func profiles() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(shared_path(REGISTRY))
	var result := {LEGACY: "PLAYER_EXISTING_LOCAL"}
	if not cfg.has_section("local"): return result
	for id in cfg.get_section_keys("local"):
		if id.length() == 32 and id.is_valid_hex_number(false):
			result[id] = str(cfg.get_value("local", id))
	return result

static func local_name(id: String, name: String) -> String:
	if id != LEGACY: return name
	var cfg := ConfigFile.new()
	cfg.load(shared_path("config/player_appearance.cfg"))
	var rider := str(cfg.get_value("avatar", "name", "")).strip_edges()
	return TranslationServer.translate(name) if rider.is_empty() or rider == "JIJ" else rider

static func create_local(label: String) -> String:
	var name := label.strip_edges()
	if name.is_empty(): return ""
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	return id if register_local(id, name) else ""

static func register_local(id: String, name: String) -> bool:
	var cfg := ConfigFile.new()
	var path := shared_path(REGISTRY)
	var result := cfg.load(path)
	if result != OK and result != ERR_FILE_NOT_FOUND: return false
	cfg.set_value("local", id, name.left(48))
	return cfg.save(path + ".tmp") == OK and DirAccess.rename_absolute(path + ".tmp", path) == OK

static func remember_player(kind: String, id: String) -> bool:
	var cfg := ConfigFile.new()
	var path := shared_path(REGISTRY)
	var result := cfg.load(path)
	if result != OK and result != ERR_FILE_NOT_FOUND: return false
	# AccountSync owns the active DID. Remember only the mode and last local player here.
	cfg.set_value("startup", "mode", kind)
	if kind == "local": cfg.set_value("startup", "local_id", id)
	return cfg.save(path + ".tmp") == OK and DirAccess.rename_absolute(path + ".tmp", path) == OK

static func profile_root(kind: String, id: String) -> String:
	if kind == "local" and id == LEGACY: return original_root
	return shared_path("players").path_join(kind + "-" + id.sha256_text())

static func activate(kind: String, id: String) -> bool:
	if kind == "local" and not profiles().has(id): return false
	if kind == "atproto" and not id.begins_with("did:"): return false
	if kind not in ["local", "atproto"]: return false
	if kind == "atproto" or id != LEGACY:
		var directory := profile_root(kind, id)
		var base := OS.get_data_dir().replace("\\", "/").trim_suffix("/") + "/"
		var normalized := directory.replace("\\", "/")
		if not normalized.begins_with(base) or DirAccess.make_dir_recursive_absolute(directory) != OK: return false
		ProjectSettings.set_setting("application/config/custom_user_dir_name", normalized.trim_prefix(base))
		ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	else:
		ProjectSettings.set_setting("application/config/custom_user_dir_name", original_dir_name)
		ProjectSettings.set_setting("application/config/use_custom_user_dir", original_custom_dir)
	selection = kind
	local_id = id if kind == "local" else ""
	return true

static func clear_selection() -> void:
	ProjectSettings.set_setting("application/config/custom_user_dir_name", original_dir_name)
	ProjectSettings.set_setting("application/config/use_custom_user_dir", original_custom_dir)
	selection = ""
	local_id = ""
	active_name = ""

static func migrate_owned_rides(did: String) -> bool:
	var original := shared_path("activities")
	var directory := DirAccess.open(original)
	if directory == null: return true
	var files := directory.get_files()
	if files.is_empty(): return true
	var current := ProjectSettings.globalize_path("user://activities")
	if DirAccess.make_dir_recursive_absolute(current) != OK: return false
	for file in files:
		if not file.ends_with(".json") or FileAccess.file_exists(current.path_join(file)): continue
		var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(original.path_join(file)))
		if not metadata is Dictionary or metadata.get("sync_owner") != did: continue
		var id := file.get_basename()
		for suffix in [".samples", ".fit", ".json.bak", ".json"]:
			var source := original.path_join(id + suffix)
			if not FileAccess.file_exists(source): continue
			var destination := current.path_join(id + suffix)
			if FileAccess.file_exists(destination): continue
			if DirAccess.copy_absolute(source, destination + ".migrating") != OK or (
					DirAccess.rename_absolute(destination + ".migrating", destination) != OK):
				return false
	return true
