extends RefCounted
## Client ID and Client Secret of the player's own Strava app, entered in Settings.
## Saved once per computer, outside the game folder and outside account sync. The
## file is encrypted with a key tied to this device: a copy or backup is useless
## elsewhere, but it is no protection against software running as the same user.
## config/strava_config.cfg keeps working while nothing is saved here. Without an own
## app, or when the player switched it off, Vélodrome's shared app is used instead.
const ConfigPaths := preload("res://config_paths.gd")
const Storage := preload("res://player_storage.gd")
const LEGACY_FILE := "strava_config.cfg"

static func path() -> String:
	return Storage.shared_path("config/strava_app.cfg")

static func _key() -> String:
	return ("velodrome-strava|" + OS.get_unique_id()).sha256_text()

## Fills config with the settings in use: the saved app wins over the .cfg file.
static func load_into(config: ConfigFile) -> void:
	ConfigPaths.load_project(config, LEGACY_FILE)
	var saved := _load()
	if saved == null: return
	if not bool(saved.get_value("strava", "use_own_app", true)):
		for name in ["client_id", "client_secret", "refresh_token"]: config.set_value("strava", name, "")
		return
	_overlay(config, saved)

static func _load() -> ConfigFile:
	if not FileAccess.file_exists(path()): return null
	var saved := ConfigFile.new()
	if saved.load_encrypted_pass(path(), _key()) == OK: return saved
	push_warning("Strava app settings cannot be read on this computer; enter them again.")
	return null

static func _overlay(config: ConfigFile, saved: ConfigFile) -> void:
	var id := str(saved.get_value("strava", "client_id", ""))
	if id.is_empty(): return
	# A refresh token only works with the app that issued it.
	if id != str(config.get_value("strava", "client_id", "")).strip_edges():
		config.set_value("strava", "refresh_token", "")
	config.set_value("strava", "client_id", id)
	config.set_value("strava", "client_secret", str(saved.get_value("strava", "client_secret", "")))

## The player's own app details, also while they are switched off.
static func own_app() -> Dictionary:
	var config := ConfigFile.new()
	ConfigPaths.load_project(config, LEGACY_FILE)
	var saved := _load()
	if saved != null: _overlay(config, saved)
	return {"id": str(config.get_value("strava", "client_id", "")).strip_edges(), "secret": str(config.get_value("strava", "client_secret", "")).strip_edges()}

## Returns the translation key of the problem, or an empty string.
static func problem(id: String, secret: String) -> String:
	if id.is_empty() or secret.is_empty(): return "STRAVA_APP_BOTH_REQUIRED"
	if not id.is_valid_int() or int(id) <= 0: return "STRAVA_APP_ID_INVALID"
	var pattern := RegEx.create_from_string("^[A-Za-z0-9]{20,}$")
	return "" if pattern.search(secret) != null else "STRAVA_APP_SECRET_INVALID"

static func save(id: String, secret: String) -> Error:
	var saved := ConfigFile.new()
	saved.set_value("strava", "client_id", id)
	saved.set_value("strava", "client_secret", secret)
	return _store(saved)

## Switches to the shared app, but keeps the player's own details for later.
static func use_shared_app() -> Error:
	var saved := _load()
	if saved == null: saved = ConfigFile.new()
	saved.set_value("strava", "use_own_app", false)
	return _store(saved)

static func _store(saved: ConfigFile) -> Error:
	var error := DirAccess.make_dir_recursive_absolute(path().get_base_dir())
	if error != OK: return error
	error = saved.save_encrypted_pass(path() + ".tmp", _key())
	return error if error != OK else DirAccess.rename_absolute(path() + ".tmp", path())

static func clear() -> Error:
	return DirAccess.remove_absolute(path()) if FileAccess.file_exists(path()) else OK
