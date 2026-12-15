extends Node

signal changed
const CONFIG := "user://atproto-sync.cfg"
const Paths := preload("res://config_paths.gd")
var status: Dictionary = {}
var uploads
var local := ConfigFile.new()
var child: Dictionary = {}
var port := 0
var token := ""
var ready_file := ""
var timeout_at := 0
var wait_until := 0
var polling := false
var gameplay := true
var pause_revision := 0
var wanted := false
var platform_available := false

func _ready() -> void:
	uploads = get_node("/root/ActivityUploads")
	local.load(CONFIG)
	platform_available = FileAccess.file_exists(_entry()) and FileAccess.file_exists(_node())
	wanted = platform_available and not did().is_empty()
	_select_activity_account()

func _layout() -> String:
	var base := OS.get_executable_path().get_base_dir()
	if OS.get_name() == "macOS":
		base = base.path_join("../Resources")
	return base.path_join("sync-service")

func _entry() -> String:
	var custom := OS.get_environment("VELODROME_SYNC_ENTRY")
	return custom if not custom.is_empty() else _layout().path_join("dist/server.js")

func _node() -> String:
	var custom := OS.get_environment("VELODROME_SYNC_NODE")
	if not custom.is_empty(): return custom
	return _layout().path_join("node.exe" if OS.get_name() == "Windows" else "node")

func did() -> String:
	return str(local.get_value("account", "did", ""))

func _select_activity_account() -> void:
	if uploads == null: return
	var id := did()
	var scoped := "" if id.is_empty() else "user://atproto-imports".path_join(id.sha256_text())
	if uploads.store.synced_folder != scoped:
		uploads.store.synced_folder = scoped
		uploads.store.indexed_folder = ""
		uploads.changed.emit("")

func request_service() -> void:
	wanted = platform_available
	wait_until = 0
	changed.emit()

func set_gameplay(active: bool) -> void:
	if active == gameplay: return
	gameplay = active
	wait_until = 0
	if port != 0:
		_send_pause(active)
	changed.emit()

func _send_pause(active: bool) -> void:
	pause_revision += 1
	var revision := pause_revision
	for attempt in range(3):
		var result := await _request("/pause", {"paused": active, "revision": revision})
		if result.get("accepted", false) or revision != pause_revision or port == 0: break
		await get_tree().create_timer(0.1).timeout
	wait_until = 0

func _process(_delta: float) -> void:
	if not wanted: return
	var now := Time.get_ticks_msec()
	if not child.is_empty() and not OS.is_process_running(int(child.pid)):
		_clear_child()
		wait_until = now + 5000
		status.error = "ServiceUnavailable"
		changed.emit()
	if child.is_empty() and not gameplay and now >= wait_until:
		_start()
	if child.is_empty(): return
	if port == 0:
		if FileAccess.file_exists(ready_file):
			var value := FileAccess.get_file_as_string(ready_file).strip_edges()
			if value.is_valid_int() and int(value) > 0 and int(value) <= 65535:
				port = int(value)
				_send_pause(gameplay)
		if port == 0 and now >= timeout_at:
			_clear_child()
			wait_until = now + 5000
			status.error = "ServiceUnavailable"
			changed.emit()
	if port != 0 and not gameplay and not polling and now >= wait_until:
		_poll()

func _start() -> void:
	var crypto := Crypto.new()
	token = crypto.generate_random_bytes(32).hex_encode()
	var root := ProjectSettings.globalize_path("user://atproto-sync")
	DirAccess.make_dir_recursive_absolute(root)
	ready_file = root.path_join(crypto.generate_random_bytes(16).hex_encode() + ".port")
	child = OS.execute_with_pipe(_node(), [_entry(), "--serve", root, ready_file], false)
	if child.is_empty():
		wait_until = Time.get_ticks_msec() + 5000
		status.error = "ServiceUnavailable"
		changed.emit()
		return
	var pipe: FileAccess = child.stdio
	pipe.store_string(token + "\n")
	pipe.flush()
	timeout_at = Time.get_ticks_msec() + 10000

func _clear_child() -> void:
	if not child.is_empty():
		var pipe: FileAccess = child.stdio
		pipe.close()
		var stderr: FileAccess = child.stderr
		stderr.close()
		child.clear()
	if not ready_file.is_empty() and FileAccess.file_exists(ready_file):
		DirAccess.remove_absolute(ready_file)
	port = 0
	token = ""

func _exit_tree() -> void:
	_clear_child()

func _request(route: String, data: Variant = null) -> Dictionary:
	if port == 0: return {}
	var http := HTTPRequest.new()
	http.timeout = 20.0 if route == "/signin" else 4.0
	http.body_size_limit = 24576
	add_child(http)
	var headers := PackedStringArray(["Authorization: Bearer " + token, "Content-Type: application/json"])
	var method := HTTPClient.METHOD_GET if data == null else HTTPClient.METHOD_POST
	if http.request("http://127.0.0.1:%d%s" % [port, route], headers, method,
			"" if data == null else JSON.stringify(data)) != OK:
		http.queue_free()
		return {}
	var response: Array = await http.request_completed
	http.queue_free()
	var parsed: Variant = JSON.parse_string(response[3].get_string_from_utf8())
	return parsed if parsed is Dictionary else {}

func action(route: String, fields: Dictionary = {}) -> Dictionary:
	var payload := fields.duplicate()
	payload.did = did()
	var result := await _request(route, payload)
	wait_until = 0
	return result

func resolve_language_conflict(version: String, choice: String) -> Dictionary:
	return await action("/language-conflict", {"version": version, "choice": choice, "id": _operation_id()})

func _operation_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0,8), hex.substr(8,4), hex.substr(12,4), hex.substr(16,4), hex.substr(20)]

func queue_change(fields: Dictionary) -> void:
	if did().is_empty(): return
	var key := did()
	var pending: Array = local.get_value("outbox", key, [])
	var row := fields.duplicate()
	row.id = _operation_id()
	pending.append(row)
	local.set_value("outbox", key, pending)
	local.save(CONFIG)
	wait_until = 0

func _poll() -> void:
	polling = true
	wait_until = Time.get_ticks_msec() + 2000
	var snapshot := await _request("/status")
	if snapshot.has("paused"):
		status = snapshot
		var account: Variant = status.get("account")
		var current := str(account.did) if account is Dictionary else ""
		if current != did():
			local.set_value("account", "did", current)
			local.save(CONFIG)
			_select_activity_account()
		if not gameplay and not current.is_empty():
			var pending: Array = local.get_value("outbox", current, [])
			if not pending.is_empty():
				var payload: Dictionary = pending[0].duplicate()
				payload.did = current
				var result := await _request("/change", payload)
				if result.get("accepted", false):
					var latest: Array = local.get_value("outbox", current, [])
					if not latest.is_empty() and latest[0].id == payload.id:
						latest.pop_front()
						local.set_value("outbox", current, latest)
						local.save(CONFIG)
					wait_until = 0
			else:
				_apply_language(str(status.get("language", "")))
			var activity := str(status.get("activity", ""))
			if current == did() and not gameplay:
				if activity == "deleted":
					_remove_activity()
				elif activity == "ready" and uploads.store.load_activity(_activity_id()).is_empty():
					var imported := await _request("/activity")
					if imported.get("did", "") == did() and not gameplay: _import_activity(imported)
		changed.emit()
	polling = false

func _apply_language(locale: String) -> void:
	if locale not in ["en", "nl"] or TranslationServer.get_locale() == locale: return
	var cfg := ConfigFile.new()
	Paths.load_user(cfg, "display_settings.cfg")
	cfg.set_value("interface", "language", locale)
	if cfg.save(Paths.user_path("display_settings.cfg")) == OK:
		TranslationServer.set_locale(locale)

func _activity_id() -> String:
	return "atproto-poc-" + did().sha256_text()

func _import_activity(data: Dictionary) -> void:
	var ride: Dictionary = data.ride
	var store = uploads.store
	var id := _activity_id()
	var fit := Marshalls.base64_to_raw(str(data.fit))
	var samples := Marshalls.base64_to_raw(str(data.samples))
	if fit.is_empty() or samples.is_empty(): return
	if not store._write_payload(store.path(id, "fit"), fit): return
	if not store._write_payload(store.path(id, "samples"), samples): return
	var entry := {
		"id": id, "version": 1, "status": "unavailable", "synced_test_activity": true,
		"kind": "free_ride", "title": tr("SYNC_TEST_RIDE"), "training_title": tr("SYNC_TEST_RIDE"),
		"training_history": true, "final": true, "with_gps": false, "power_source": "manual",
		"trainer_virtual": true, "training_upload": false, "fit_eligible": false,
		"started_unix": Time.get_unix_time_from_datetime_string(str(ride.startedAt).trim_suffix("Z")),
		"ended_unix": Time.get_unix_time_from_datetime_string(str(ride.endedAt).trim_suffix("Z")),
		"duration_s": float(ride.durationMs) / 1000.0, "distance_m": float(ride.distanceMm) / 1000.0,
	}
	if store.save(entry): uploads.changed.emit(id)

func _remove_activity() -> void:
	var store = uploads.store
	var id := _activity_id()
	var changed_files := false
	for extension in ["json", "json.bak", "fit", "samples", "analysis"]:
		var filename: String = store.path(id, extension)
		if FileAccess.file_exists(filename):
			changed_files = DirAccess.remove_absolute(filename) == OK or changed_files
	if changed_files:
		store.indexed_folder = ""
		uploads.changed.emit(id)
