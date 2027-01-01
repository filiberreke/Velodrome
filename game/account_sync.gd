extends Node

signal changed
signal configuration_applied(field: String)
const Ride := preload("res://atproto_ride.gd")
const Configuration := preload("res://atproto_configuration.gd")
const OmniumStore := preload("res://omnium/omnium_store.gd")
const SprintStore := preload("res://sprint_tournament/sprint_store.gd")
const SegmentRecords := preload("res://venues/roubaix/tour/tour_records.gd")
const CONFIG := "user://atproto-sync.cfg"
const Storage := preload("res://player_storage.gd")
var config_path := Storage.shared_path("atproto-sync.cfg")
var choosing_profile := false
var active_profile_did := ""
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
var reauth_request := false
var reauth_error := ""
var reauth_diagnostic := ""
var gameplay := true
var pause_revision := 0
var wanted := false
var platform_available := false
var activity_error := ""
var auto_scan_needed := true
var automatic_retry_at := 0
var omnium_retry_at := 0
var omnium_scan_needed := true
var sprint_scan_needed := true
var segments_seen := "" ## Local file and cloud versions that are known to be the same.
var sprint_retry_at := 0
var auto_candidates: Array[String] = []
var seen_imports := {}
var ride_consent_changing := ""
var ride_consent_revision := 0
## The login screen's check of the saved ATProto permission: "ready", "needed" or not known yet.
var permission := ""
var permission_account := ""
var permission_checking := false
var permission_retry_at := 0

func _ready() -> void:
	uploads = get_node("/root/ActivityUploads")
	local.load(config_path)
	uploads.changed.connect(func(_id: String): notify_local_change())
	_set_initial_ride_account(did())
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
	if Storage.selection == "local": return ""
	if not active_profile_did.is_empty(): return active_profile_did
	return str(local.get_value("account", "did", ""))

func account_handle(id: String) -> String:
	if id.is_empty(): return ""
	var account: Variant = status.get("account")
	if account is Dictionary and account.get("did") == id and not str(account.get("handle", "")).is_empty():
		return str(account.handle)
	return str(local.get_value("account_handles", id, ""))

func _select_activity_account() -> void:
	if uploads == null: return
	var id := did()
	var scoped := "" if id.is_empty() else Storage.shared_path("atproto-imports").path_join(id.sha256_text())
	if uploads.store.synced_folder != scoped:
		uploads.store.synced_folder = scoped
		seen_imports.clear()
		auto_scan_needed = true
		omnium_scan_needed = true
		sprint_scan_needed = true
		automatic_retry_at = 0
		omnium_retry_at = 0
		auto_candidates.clear()
		uploads.store.indexed_folder = ""
		uploads.store.set_power_account(id, str(local.get_value("ride_sync", "initial_account", "")))
		uploads.store.prepare_power_records()
		uploads.changed.emit("")

func enter_profile_selection() -> void:
	active_profile_did = ""
	choosing_profile = true
	permission_account = ""
	wanted = false
	gameplay = true
	if port != 0: _send_pause(true)
	changed.emit()

func enter_player_profile() -> void:
	choosing_profile = false
	active_profile_did = did() if Storage.selection == "atproto" else ""
	wanted = platform_available and not active_profile_did.is_empty()
	if Storage.selection == "local":
		wanted = false
		_clear_child()
		status.clear()
	_select_activity_account()
	if wanted:
		gameplay = false
		wait_until = 0
		if port != 0: _send_pause(false)

func notify_local_change() -> void:
	sprint_scan_needed = true
	if did().is_empty() or choosing_profile: return
	auto_scan_needed = true
	omnium_scan_needed = true
	wait_until = 0

func initialize_online_profile(account: String) -> bool:
	var marker := "user://atproto-profile.initialized"
	if not FileAccess.file_exists(marker):
		var snapshots: Dictionary = local.get_value("configuration_snapshot", account, {})
		for field in snapshots:
			var saved: Dictionary = snapshots[field]
			if saved.get("value") is Dictionary and not Configuration.apply(field, saved.value): return false
		if not _mark_profile_migration(marker, account): return false
	var power_marker := "user://atproto-power.initialized"
	if FileAccess.file_exists(power_marker): return true
	return uploads.store.migrate_profile_power(account, str(local.get_value("ride_sync", "initial_account", ""))) \
		and _mark_profile_migration(power_marker, account)

func _mark_profile_migration(marker: String, account: String) -> bool:
	var file := FileAccess.open(marker + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_string(account)
	file.flush()
	var error := file.get_error()
	file.close()
	return error == OK and DirAccess.rename_absolute(marker + ".tmp", marker) == OK

func clear_startup_account() -> void:
	if not choosing_profile: return
	local.set_value("account", "did", "")
	local.save(config_path)
	status["account"] = null

func request_service() -> void:
	if Storage.selection == "local": return
	wanted = platform_available
	wait_until = 0
	changed.emit()

func set_gameplay(active: bool) -> void:
	if active == gameplay or (choosing_profile and not active): return
	gameplay = active
	wait_until = 0
	if port != 0:
		_send_pause(choosing_profile or Storage.selection == "local")
	changed.emit()

func _send_pause(active: bool) -> void:
	pause_revision += 1
	var revision := pause_revision
	var payload := {"paused": active, "revision": revision}
	if not active and not active_profile_did.is_empty(): payload.did = active_profile_did
	for attempt in range(3):
		var result := await _request("/pause", payload)
		if result.get("accepted", false) or result.get("error") == "SignInAgain" or revision != pause_revision or port == 0: break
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
	if child.is_empty() and now >= wait_until:
		_start()
	if child.is_empty(): return
	if port == 0:
		if FileAccess.file_exists(ready_file):
			var value := FileAccess.get_file_as_string(ready_file).strip_edges()
			if value.is_valid_int() and int(value) > 0 and int(value) <= 65535:
				port = int(value)
				_send_pause(choosing_profile or Storage.selection == "local")
		if port == 0 and now >= timeout_at:
			_clear_child()
			wait_until = now + 5000
			status.error = "ServiceUnavailable"
			changed.emit()
	if port != 0 and not polling and now >= wait_until:
		_poll()

func _start() -> void:
	var crypto := Crypto.new()
	token = crypto.generate_random_bytes(32).hex_encode()
	var root := Storage.shared_path("atproto-sync")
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
	http.timeout = 60.0 if route == "/reauthorize" else (20.0 if route in ["/signin", "/authorization"] else 4.0)
	http.body_size_limit = 2097152 # Bounded status response, including individual catalogue overrides.
	add_child(http)
	var headers := PackedStringArray(["Authorization: Bearer " + token, "Content-Type: application/json"])
	var method := HTTPClient.METHOD_GET if data == null else HTTPClient.METHOD_POST
	if http.request("http://127.0.0.1:%d%s" % [port, route], headers, method,
			"" if data == null else JSON.stringify(data)) != OK:
		http.queue_free()
		return {"error":"ServiceUnavailable", "diagnostic":{"phase":"LocalService","reason":"RequestFailed"}} if route == "/reauthorize" else {}
	var response: Array = await http.request_completed
	http.queue_free()
	var parsed: Variant = JSON.parse_string(response[3].get_string_from_utf8())
	if route == "/reauthorize" and (response[0] != HTTPRequest.RESULT_SUCCESS or not parsed is Dictionary):
		return {"error":"ServiceUnavailable", "diagnostic":{"phase":"LocalService","reason":"TransportResult" + str(response[0]),"httpStatus":response[1]}}
	return parsed if parsed is Dictionary else {}

func action(route: String, fields: Dictionary = {}) -> Dictionary:
	var payload := fields.duplicate()
	payload.did = did()
	var result := await _request(route, payload)
	wait_until = 0
	return result

# Same-account OAuth renewal. Do not clear the selected player's DID, settings
# or durable outboxes; the sidecar verifies the returned identity.
func reauthorizing() -> bool:
	return reauth_request or bool(status.get("reauthorizing", false))

## True on the login screen once this account has to authorize ATProto again before it can sync.
func permission_needed() -> bool:
	return permission == "needed" and not permission_checking and not did().is_empty() and permission_account == did()

func _check_permission() -> void:
	if permission_checking: return
	if permission_account != did():
		permission_account = did()
		permission = ""
		permission_retry_at = 0
	if reauthorizing():
		# Keep the notice; the answer can change as soon as the browser is done.
		permission_retry_at = 0
		return
	if Time.get_ticks_msec() < permission_retry_at: return
	permission_checking = true
	var account := permission_account
	var result := await action("/authorization")
	permission_checking = false
	if account != did() or permission_account != account or reauthorizing(): return
	var answer := str(result.get("authorization", ""))
	if answer in ["ready", "needed"]:
		permission = answer
		permission_retry_at = Time.get_ticks_msec() + 3600000
	else:
		# Offline, busy or an older sync service: say nothing and ask again later.
		permission_retry_at = Time.get_ticks_msec() + 15000
	changed.emit()

func _remember_reauth_failure(result: Dictionary) -> void:
	reauth_error = str(result.get("error", "SignInFailed"))
	if reauth_error == "InvalidRequest" and not status.get("reauthorizeSupported", false):
		reauth_error = "SyncServiceOutdated"
	var diagnostic: Variant = result.get("diagnostic", {})
	reauth_diagnostic = ""
	if diagnostic is Dictionary:
		var parts: PackedStringArray = []
		for field in ["phase", "reason"]:
			var part := str(diagnostic.get(field, ""))
			if not part.is_empty(): parts.append(part)
		if int(diagnostic.get("httpStatus", 0)) > 0: parts.append("HTTP " + str(int(diagnostic.httpStatus)))
		reauth_diagnostic = " · ".join(parts)

func reauth_message() -> String:
	if reauth_request: return tr("SYNC_REAUTH_PREPARING")
	if not reauth_error.is_empty():
		var explanation: String = {
			"SyncServiceOutdated": "SYNC_REAUTH_OLD_SERVICE",
			"BrowserOpenFailed": "SYNC_REAUTH_BROWSER_FAILED",
			"MissingPermission": "SYNC_PERMISSION",
			"Offline": "SYNC_OFFLINE",
			"SyncBusy": "SYNC_WORKING",
			"ServiceUnavailable": "SYNC_SERVICE_MISSING",
			"WrongAccount": "SYNC_SIGN_IN_FAILED"
		}.get(reauth_error, "SYNC_REAUTH_FAILED")
		var code := reauth_error if reauth_diagnostic.is_empty() else reauth_error + " · " + reauth_diagnostic
		return tr(explanation) + " (" + code + ")"
	if status.get("reauthorizing", false): return tr("SYNC_BROWSER_PENDING")
	return ""

func _open_authorization(url: String) -> bool:
	return url.begins_with("https://") and OS.shell_open(url) == OK

func reauthorize() -> bool:
	if did().is_empty() or port == 0 or (gameplay and not choosing_profile) or reauthorizing(): return false
	var owner := did()
	reauth_request = true
	reauth_error = ""
	reauth_diagnostic = ""
	changed.emit()
	var response := await action("/reauthorize")
	var url := str(response.get("url", ""))
	var opened := did() == owner and _open_authorization(url)
	if not opened and not url.is_empty() and not response.has("error"):
		# A failed OS browser launch should not leave a five-minute pending request.
		await _request("/cancel-reauthorize", {"did":owner})
	reauth_request = false
	if opened:
		status["reauthorizing"] = true
	else:
		if not url.is_empty() and not response.has("error"):
			response = {"error":"BrowserOpenFailed","diagnostic":{"phase":"OpenBrowser","reason":"ShellOpenFailed"}}
		_remember_reauth_failure(response)
	changed.emit()
	return opened

func _operation_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0,8), hex.substr(8,4), hex.substr(12,4), hex.substr(16,4), hex.substr(20)]

func queue_change(fields: Dictionary) -> bool:
	if did().is_empty(): return false
	var key := did()
	var pending: Array = local.get_value("outbox", key, [])
	var row := fields.duplicate()
	if not row.has("id"): row.id = _operation_id()
	local.set_value("outbox", key, pending + [row])
	if local.save(config_path) != OK:
		local.set_value("outbox", key, pending)
		return false
	wait_until = 0
	return true

func configuration_enabled() -> bool:
	return not did().is_empty()

func catalog_enabled() -> bool:
	return not did().is_empty()

func _sync_configuration(account: String, pending: Array) -> void:
	if (not configuration_enabled() and not catalog_enabled()) or status.get("paused",true): return
	if not status.get("spaceReady", false) or status.get("syncing", false) or not str(status.get("error", "")).is_empty(): return
	var snapshot := Configuration.snapshot() if configuration_enabled() else {}
	var known: Dictionary = local.get_value("configuration_snapshot",account,{})
	var remote: Dictionary = status.get("configuration",{})
	if configuration_enabled():
		_sync_power_configuration(remote.get(Configuration.POWER_FIELD, {}), pending)
		_sync_segment_times(remote)
	if catalog_enabled():
		var catalog := Configuration.CatalogDelta.new().snapshot()
		if catalog.has("error"):
			activity_error = str(catalog.error)
		else:
			snapshot.merge(catalog)
			for field in remote:
				if field.begins_with(Configuration.CatalogDelta.FIELD) and not snapshot.has(field) and remote[field].get("value") is Dictionary:
					var value: Dictionary = remote[field].value
					if Configuration.apply(field, value):
						snapshot[field] = value
						configuration_applied.emit(field)
	var updated := false
	var blocked: Dictionary = local.get_value("configuration_rejected",account,{})
	for field in snapshot:
		if pending.any(func(row): return Configuration.field_for(row.get("configuration",{})) == field): continue
		# Godot's JSON parser represents numbers as floats. Compare both sides as received JSON.
		var candidate: Dictionary = JSON.parse_string(JSON.stringify(snapshot[field]))
		var failed: Variant = blocked.get(field, blocked.get(candidate["$type"]))
		if failed is Dictionary and JSON.stringify(failed) == JSON.stringify(candidate): continue
		var published: Dictionary = remote.get(field,{})
		var previous: Dictionary = known.get(field,{})
		if Storage.selection == "atproto" and previous.is_empty() and published.get("value") is Dictionary and not field.begins_with(Configuration.CatalogDelta.FIELD):
			if not Configuration.apply(field, published.value): continue
			known[field] = {"value":published.value, "basis":published.get("basis", [])}
			configuration_applied.emit(field)
			updated = true
			continue
		if previous.is_empty() or JSON.stringify(candidate) != JSON.stringify(previous.value):
			var base: Array = [] if previous.is_empty() else previous.get("basis",[])
			if JSON.stringify(candidate) != JSON.stringify(published.get("value")):
				if not queue_change({"configuration":candidate,"basis":base}): continue
			else:
				base = published.get("basis",[])
			known[field] = {"value":candidate,"basis":base}
			updated = true
		elif published.get("value") is Dictionary:
			var value: Dictionary = published.value
			var new_basis: Array = published.get("basis",[])
			var different := JSON.stringify(candidate) != JSON.stringify(value)
			if different and not Configuration.apply(field,value): continue
			known[field] = {"value":value,"basis":new_basis}
			updated = updated or different or previous.get("basis",[]) != new_basis
			if different: configuration_applied.emit(field)
	if updated:
		local.set_value("configuration_snapshot",account,known)
		local.save(config_path)

func _sync_power_configuration(remote: Dictionary, pending: Array) -> void:
	var store = uploads.store
	store.prepare_power_records()
	var published: Variant = remote.get("value")
	if published is Dictionary and not store.receive_power_records(published): return
	# Backfill older local ride curves incrementally, without waiting for the records screen.
	if not store.pending_power_records.is_empty():
		store.backfill_power_record(str(store.pending_power_records.keys()[0]))
	var candidate := Configuration.power_snapshot(store.saved_power_records, store.power_reset_ms())
	if pending.any(func(row): return row.get("configuration", {}).get("$type") == candidate["$type"]): return
	var blocked: Dictionary = local.get_value("configuration_rejected", did(), {})
	if JSON.stringify(blocked.get(candidate["$type"])) == JSON.stringify(candidate): return
	var basis: Array = remote.get("basis", [])
	if published == null and candidate.efforts.is_empty() and candidate.resetAtMs == 0: return
	if basis.size() > 1 or JSON.stringify(candidate) != JSON.stringify(published):
		queue_change({"configuration":candidate, "basis":basis})

## Segment times are added together: every computer keeps its own rides and gets those of the others.
func _sync_segment_times(remote: Dictionary) -> void:
	var path := SegmentRecords.PATH
	var seen := [did(), FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0]
	for field in remote:
		if field.begins_with(Configuration.SEGMENT_FIELD): seen.append([field, remote[field].get("basis", [])])
	if JSON.stringify(seen) == segments_seen: return # The menu asks every other second.
	var records := SegmentRecords.new()
	var received: Array[String] = []
	for field in remote:
		var value: Variant = remote[field].get("value")
		if field.begins_with(Configuration.SEGMENT_FIELD) and value is Dictionary and Configuration.receive_segment(records, value): received.append(field)
	if not received.is_empty():
		if not records.save(): return
		configuration_applied.emit(received[0])
		return # Next time with what has just been saved.
	var pending: Array = local.get_value("outbox", did(), [])
	var blocked: Dictionary = local.get_value("configuration_rejected", did(), {})
	var complete := true
	for segment in SegmentRecords.SECTORS + SegmentRecords.RIDES:
		var field: String = Configuration.SEGMENT_FIELD + segment
		var snapshot := Configuration.segment_snapshot(records, segment)
		if snapshot.is_empty(): continue
		if pending.any(func(row): return Configuration.field_for(row.get("configuration", {})) == field):
			complete = false
			continue
		var candidate: Dictionary = JSON.parse_string(JSON.stringify(snapshot))
		if JSON.stringify(blocked.get(field)) == JSON.stringify(candidate): continue
		var published: Dictionary = remote.get(field, {})
		var basis: Array = published.get("basis", [])
		if basis.size() <= 1 and JSON.stringify(candidate) == JSON.stringify(published.get("value")): continue
		complete = false
		if not queue_change({"configuration":candidate, "basis":basis}): return
	if complete: segments_seen = JSON.stringify(seen)

func _set_initial_ride_account(account: String) -> void:
	if account.is_empty() or local.has_section_key("ride_sync", "initial_account"): return
	local.set_value("ride_sync", "initial_account", account)
	local.save(config_path)

func ride_consent() -> Dictionary:
	var account: Variant = status.get("account")
	if not account is Dictionary or account.get("did") != did() or did().is_empty(): return {"mode":"unset"}
	return status.get("rideConsent", {"mode":"all"})

func _remember_completion_policy(account: String, consent: Dictionary) -> void:
	var token := str(consent.get("token", "")) if consent.get("mode") == "new" else ""
	if local.get_value("ride_completion_policy", account, "") == token: return
	local.set_value("ride_completion_policy", account, token)
	local.save(config_path)

func ride_completion_proof() -> String:
	if did().is_empty() or ride_consent_changing == did(): return ""
	return str(local.get_value("ride_completion_policy", did(), ""))

func choose_ride_consent(account: String, mode: String) -> bool:
	if account.is_empty() or account != did() or not ride_consent_changing.is_empty(): return false
	ride_consent_changing = account
	ride_consent_revision += 1
	var result := await action("/ride-consent", {"mode":mode})
	ride_consent_revision += 1
	ride_consent_changing = ""
	auto_scan_needed = true
	if not result.get("accepted", false) or not result.get("rideConsent") is Dictionary: return false
	_remember_completion_policy(account, result.rideConsent)
	if account == did(): status.rideConsent = result.rideConsent
	changed.emit()
	return account == did()

func _automatic_ride_allowed(proof: String) -> bool:
	var consent := ride_consent()
	return ride_consent_changing != did() and (consent.mode == "all" or
		(consent.mode == "new" and not proof.is_empty() and proof == consent.get("token")))

func _automatic_entry_allowed(entry: Dictionary) -> bool:
	var owner: String = entry.get("sync_owner", local.get_value("ride_sync", "initial_account", ""))
	return owner == did() and _automatic_ride_allowed(str(entry.get("ride_completion_proof", "")))

func _outbox_can_send(row: Dictionary) -> bool:
	return not row.get("automatic", false) or _automatic_ride_allowed(str(row.get("rideConsentProof", "")))

func ride_runs_automatically(id: String) -> bool:
	var account: Variant = status.get("account")
	if not account is Dictionary or not account.get("auto", false): return false
	var key := Ride.ride_id(id)
	var pending: Array = local.get_value("outbox", did(), [])
	for row in pending:
		if row.get("rideId") == key: return _outbox_can_send(row)
	return _automatic_entry_allowed(uploads.store.load_activity(id))

func can_share_ride(id: String) -> bool:
	return not did().is_empty() and uploads != null and Ride.eligible(uploads.store.load_activity(id))

func import_local_rides(source: String, account: String) -> Dictionary:
	if account.is_empty() or account != did(): return {"copied":0, "existing":0, "failed":1}
	var result := preload("res://local_ride_transfer.gd").copy_rides(source, account)
	if uploads != null and Storage.selection == "atproto":
		uploads.store.indexed_folder = ""
		uploads.store.power_records_folder = ""
		uploads.changed.emit("")
	auto_scan_needed = true
	wait_until = 0
	changed.emit()
	return result

func _queue_next_requested_ride() -> void:
	var pending: Array = local.get_value("outbox", did(), [])
	var submitted: Dictionary = local.get_value("submitted_rides", did(), {})
	for entry in uploads.store.all():
		if not entry.get("private_sync_requested", false) or entry.get("sync_owner") != did(): continue
		var id := str(entry.id)
		var key := Ride.ride_id(id)
		if submitted.has(id) or pending.any(func(row): return row.get("rideId") == key): continue
		if ride_share_state(id) == "SYNC_MEASURED_SHARED": continue
		# The transfer dialog is explicit consent for these existing rides only.
		queue_ride(id)
		break

func ride_share_state(id: String) -> String:
	if did().is_empty(): return ""
	if id.begins_with("atproto-v-") and uploads.store.load_activity(id).get("synced_activity", false):
		return "SYNC_MEASURED_SHARED"
	var key := Ride.ride_id(id)
	if FileAccess.file_exists(_received().path_join(key).path_join("ride.json")): return "SYNC_MEASURED_SHARED"
	var failed: Array = local.get_value("ride_failures", did(), [])
	if key in failed or key in status.get("rideFailures", []): return "SYNC_MEASURED_FAILED"
	var pending: Array = local.get_value("outbox", did(), [])
	var acknowledged: Dictionary = local.get_value("submitted_rides", did(), {})
	if acknowledged.has(id) or pending.any(func(row): return row.get("rideId") == key):
		return "SYNC_MEASURED_QUEUED" if status.get("error", "") in ["", "Offline", "ServiceUnavailable"] else "SYNC_MEASURED_FAILED"
	var entry: Dictionary = uploads.store.load_activity(id)
	if entry.get("private_sync_requested", false) and entry.get("sync_owner") == did(): return "SYNC_MEASURED_QUEUED"
	return ""

func _remember_ride_failure(key: String, failed: bool) -> void:
	var failures: Array = local.get_value("ride_failures", did(), [])
	if failures.has(key) == failed: return
	if failed: failures.append(key)
	else: failures.erase(key)
	local.set_value("ride_failures", did(), failures)
	local.save(config_path)
	changed.emit()

func _queue_next_automatic_ride() -> void:
	var account: Variant = status.get("account")
	if not account is Dictionary or not account.get("auto", false) or ride_consent().mode not in ["new", "all"]: return
	var now := Time.get_ticks_msec()
	if now >= automatic_retry_at:
		auto_scan_needed = true
		automatic_retry_at = now + 5000
	if auto_scan_needed:
		auto_scan_needed = false
		auto_candidates.clear()
		for entry in uploads.store.all():
			if _automatic_entry_allowed(entry) and Ride.eligible(entry):
				auto_candidates.append(str(entry.id))
	while not auto_candidates.is_empty():
		var id: String = auto_candidates.pop_back()
		if ride_share_state(id) in ["SYNC_MEASURED_SHARED", "SYNC_MEASURED_QUEUED"]: continue
		queue_ride(id, true)
		break

func _omnium_candidates() -> Array:
	var state := OmniumStore.new().load_state()
	var options: Array = state.archive.duplicate()
	if not state.active.is_empty(): options.append(state.active)
	return options

func _omnium_manifest(tournament: Dictionary, selected: Dictionary = {}) -> Dictionary:
	var shared := {}
	var submitted: Dictionary = local.get_value("submitted_rides",did(),{})
	for local_id in submitted:
		var candidate: Dictionary = submitted[local_id]
		if candidate.get("omnium") == str(tournament.id) and not str(candidate.get("attempt","")).is_empty():
			shared[candidate.attempt] = Ride.ride_id(local_id)
	if not selected.is_empty() and not str(selected.get("attempt_id","")).is_empty():
		shared[str(selected.attempt_id)] = Ride.ride_id(str(selected.id))
	return Ride.omnium_snapshot(tournament,shared)

func queue_ride(id: String, automatic: bool = false) -> bool:
	if not can_share_ride(id): return false
	var store = uploads.store
	var entry: Dictionary = store.load_activity(id)
	if automatic and not _automatic_entry_allowed(entry): return false
	var key := Ride.ride_id(id)
	if ride_share_state(id) == "SYNC_MEASURED_SHARED": return true
	var pending: Array = local.get_value("outbox", did(), [])
	for row in pending:
		if row.get("rideId") != key: continue
		if not automatic and row.get("automatic", false):
			row.automatic = false
			local.set_value("outbox", did(), pending)
			wait_until = 0
			return local.save(config_path) == OK
		return true
	var submitted: Dictionary = local.get_value("submitted_rides", did(), {})
	if submitted.has(id):
		if not automatic: action("/retry-ride", {"rideId": key})
		return true

	if not FileAccess.file_exists(store.path(id, "samples")) or not store.ensure_trainer_fit(entry):
		_remember_ride_failure(key, true)
		return false
	var ride := Ride.encode(entry)
	var manifest := {"ride":ride}
	var omnium := str(entry.get("omnium_id",""))
	if not omnium.is_empty():
		for candidate in _omnium_candidates():
			if str(candidate.id) != omnium or candidate.results.is_empty(): continue
			manifest.omnium = _omnium_manifest(candidate,entry)
			if ride.has("race"):
				var standing := Ride.omnium_race_standing(candidate,entry)
				if not standing.is_empty(): ride.race.omniumStanding = standing
			break

	var request := _operation_id()
	var directory := _stage(request)
	var staged := true
	for extension in ["fit","samples"]:
		var source: String = store.path(id,extension)
		var file := FileAccess.open(source,FileAccess.READ)
		if file == null:
			staged = false
			break
		var within_limit := file.get_length() <= 52428800
		file.close()
		if not within_limit or DirAccess.copy_absolute(source,directory.path_join("track."+extension)) != OK:
			staged = false
			break
	if staged:
		staged = store._write_payload(directory.path_join("ride.json"),JSON.stringify(manifest).to_utf8_buffer())
	var queued := staged and queue_change({"id":request,"rideId":key,"localId":id,"omniumId":omnium,
		"attemptId":str(entry.get("attempt_id","")),"automatic":automatic,
		"rideConsentProof":str(entry.get("ride_completion_proof", "")) if automatic else ""})
	_remember_ride_failure(key, not queued)
	if queued: changed.emit()
	else: _clear_stage(directory)
	return queued

func _stage(request: String) -> String:
	var directory := Storage.shared_path("atproto-sync/staging").path_join(did().sha256_text()).path_join(request)
	DirAccess.make_dir_recursive_absolute(directory)
	return directory

func _received() -> String:
	return Storage.shared_path("atproto-sync/received").path_join(did().sha256_text())

func follow_omnium(tournament: Dictionary) -> bool:
	if did().is_empty() or not tournament.get("attempt",{}).is_empty(): return false
	var id := str(tournament.id)
	var followed: Dictionary = local.get_value("omniums",did(),{})
	followed[id] = ""
	local.set_value("omniums",did(),followed)
	return _queue_omnium(tournament,followed,true)

func _queue_omnium(tournament: Dictionary, followed: Dictionary, manual: bool = false) -> bool:
	var manifest := _omnium_manifest(tournament)
	var content := JSON.stringify(manifest)
	var digest := content.sha256_text()
	var id := str(tournament.id)
	if followed.get(id) == digest: return true
	var request := _operation_id()
	var filename := _stage(request).path_join("omnium.json")
	if not uploads.store._write_payload(filename, content.to_utf8_buffer()): return false
	if not queue_change({"id":request,"omnium":true,"manual":manual}): return false
	followed[id] = digest
	local.set_value("omniums",did(),followed)
	return local.save(config_path) == OK

func _sync_sprint_tournaments() -> void:
	if did().is_empty() or not sprint_scan_needed or Time.get_ticks_msec() < sprint_retry_at:
		return
	sprint_scan_needed = false
	sprint_retry_at = Time.get_ticks_msec() + 15000
	var loaded := SprintStore.new().load_state()
	var tournaments: Array = loaded.archive.duplicate()
	if not loaded.active.is_empty(): tournaments.push_front(loaded.active)
	var known: Dictionary = local.get_value("sprints", did(), {})
	for snapshot: Dictionary in tournaments:
		var encoded := JSON.stringify(snapshot, "", false, true)
		var digest := encoded.sha256_text()
		if known.get(snapshot.id) == digest: continue
		var progress := {
			"$type": Ride.NS + "sync.operation#sprintProgress",
			"id": Ride.stable_id(["legacy", "race.sprintTournament", snapshot.id]),
			"version": 1, "journal": snapshot.journal, "stateJson": encoded,
		}
		var request := _operation_id()
		var filename := _stage(request).path_join("sprint.json")
		if not uploads.store._write_payload(filename, JSON.stringify(progress).to_utf8_buffer()) or not queue_change({"id": request, "sprint": true}):
			sprint_scan_needed = true
			return
		known[snapshot.id] = digest
		local.set_value("sprints", did(), known)
		local.save(config_path)

func synced_sprints() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if did().is_empty(): return results
	var folder := _received().path_join("sprint")
	var directory := DirAccess.open(folder)
	if directory == null: return results
	for filename in directory.get_files():
		if not filename.ends_with(".json"): continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(filename)))
		if not data is Dictionary or not data.get("checkpoints") is Array: continue
		for row in data.checkpoints:
			if not row is Dictionary or row.get("version") != 1 or not row.get("stateJson") is String: continue
			var snapshot: Variant = JSON.parse_string(row.stateJson)
			if not SprintStore.valid_tournament(snapshot): continue
			if row.get("id") != Ride.stable_id(["legacy", "race.sprintTournament", snapshot.id]) or row.get("journal") != snapshot.journal:
				continue
			results.append({"snapshot": snapshot, "branches": data.checkpoints.size()})
	return results

func synced_omniums() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	if did().is_empty(): return results
	var folder := _received().path_join("omnium")
	var directory := DirAccess.open(folder)
	if directory == null: return results
	for filename in directory.get_files():
		if not filename.ends_with(".json"): continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(filename)))
		if data is Dictionary and data.get("standings") is Array:
			for standing in data.standings:
				if standing is Dictionary:
					results.append({"snapshot":standing,"branches":data.standings.size()})
	return results

func _sync_followed_omniums() -> void:
	if did().is_empty() or not omnium_scan_needed or Time.get_ticks_msec() < omnium_retry_at: return
	omnium_scan_needed = false
	var followed: Dictionary = local.get_value("omniums",did(),{})
	for tournament in _omnium_candidates():
		# Only completed events are serialized; an active attempt stays on its laptop.
		if not _queue_omnium(tournament,followed):
			omnium_scan_needed = true
			omnium_retry_at = Time.get_ticks_msec() + 5000

func _remove_pending(request: String, account: String) -> void:
	var pending: Array = local.get_value("outbox", account, [])
	local.set_value("outbox", account, pending.filter(func(row): return row.id != request))

func _finish_outbox(payload: Dictionary, account: String) -> void:
	if payload.has("rideId"):
		var submitted: Dictionary = local.get_value("submitted_rides",account,{})
		submitted[str(payload.localId)] = {"omnium":payload.get("omniumId",""),"attempt":payload.get("attemptId","")}
		local.set_value("submitted_rides",account,submitted)
	_remove_pending(payload.id, account)
	if local.save(config_path) != OK: return
	_clear_stage(Storage.shared_path("atproto-sync/staging").path_join(account.sha256_text()).path_join(str(payload.id)))

func _clear_stage(directory: String) -> void:
	for name in ["track.fit","track.samples","ride.json","omnium.json","sprint.json"]:
		var filename := directory.path_join(name)
		if FileAccess.file_exists(filename): DirAccess.remove_absolute(filename)
	if DirAccess.dir_exists_absolute(directory): DirAccess.remove_absolute(directory)

func _import_measured() -> void:
	var folder := _received()
	var directory := DirAccess.open(folder)
	if directory == null: return
	var store = uploads.store
	var receipts := directory.get_directories()
	var pending := []
	for id in receipts:
		if seen_imports.has(id) or not id.begins_with("v-") or id.length() != 66: continue
		pending.append(id)
	if pending.is_empty(): return
	var existing := {}
	for entry in store.all():
		if not entry.get("synced_activity",false): existing[Ride.ride_id(str(entry.id))] = true
	for id in pending:
		if existing.has(id):
			seen_imports[id] = true
			continue
		var source := folder.path_join(id)
		var filename := source.path_join("ride.json")
		if not FileAccess.file_exists(filename): continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(filename))
		if not data is Dictionary or data.get("id") != id or not Ride.KINDS.values().has(data.get("kind")): continue
		var entry := Ride.decode(data)
		if store.load_activity(entry.id).is_empty():
			var fit: String = store.path(entry.id,"fit")
			if DirAccess.make_dir_recursive_absolute(fit.get_base_dir()) != OK: continue
			if DirAccess.copy_absolute(source.path_join("track.fit"),fit) != OK: continue
			if DirAccess.copy_absolute(source.path_join("track.samples"),store.path(entry.id,"samples")) != OK: continue
			entry["best_power_w"] = store.best_power_for(entry)
			entry["best_power_w_version"] = store.Analysis.VERSION
			if not store.save(entry): continue
			uploads.changed.emit(entry.id)
		seen_imports[id] = true

func _poll() -> void:
	polling = true
	wait_until = Time.get_ticks_msec() + 2000
	var consent_revision := ride_consent_revision
	var snapshot := await _request("/status")
	if Storage.selection == "local":
		polling = false
		return
	if snapshot.has("paused"):
		var account: Variant = snapshot.get("account")
		var current := str(account.did) if account is Dictionary else ""
		var failure: Variant = snapshot.get("renewalFailure")
		if not reauth_request and failure is Dictionary and failure.get("did") == did():
			_remember_reauth_failure(failure)
		elif not reauth_request and snapshot.get("reauthorizing", false) and reauth_error != "BrowserOpenFailed":
			reauth_error = ""
			reauth_diagnostic = ""
		if not active_profile_did.is_empty() and current != active_profile_did:
			status = {"paused": true, "error": "SignInAgain", "reauthorizing": snapshot.get("reauthorizing", false)}
			changed.emit()
			polling = false
			return
		if consent_revision != ride_consent_revision and current == did():
			snapshot.rideConsent = ride_consent()
		if status.get("rideConsent") != snapshot.get("rideConsent"): auto_scan_needed = true
		status = snapshot
		var handle := str(account.get("handle", "")) if account is Dictionary else ""
		if not handle.is_empty() and handle != local.get_value("account_handles", current, ""):
			local.set_value("account_handles", current, handle)
			local.save(config_path)
		if current != did():
			# An unavailable/restoring service is not an explicit account switch.
			# Keep the cached DID so its local profile remains playable offline.
			if not current.is_empty():
				local.set_value("account", "did", current)
				_set_initial_ride_account(current)
				local.save(config_path)
				if not choosing_profile: _select_activity_account()
		if choosing_profile and not current.is_empty() and current == did(): _check_permission()
		if not choosing_profile and not current.is_empty():
			_set_initial_ride_account(current)
			if ride_consent_changing.is_empty(): _remember_completion_policy(current, ride_consent())
			var pending: Array = local.get_value("outbox", current, [])
			# Apply downloaded settings and large ride files only outside gameplay.
			if not gameplay: _sync_configuration(current,pending)
			_sync_followed_omniums()
			_sync_sprint_tournaments()
			_queue_next_requested_ride()
			_queue_next_automatic_ride()
			pending = local.get_value("outbox", current, []).filter(_outbox_can_send)
			if not pending.is_empty():
				var payload: Dictionary = pending[0].duplicate()
				payload.did = current
				var result := await _request("/change", payload)
				if result.get("accepted", false):
					activity_error = ""
					var overridden: bool = payload.get("automatic", false) and local.get_value("outbox", current, []).any(
						func(row): return row.id == payload.id and not row.get("automatic", false))
					_finish_outbox(payload,current)
					if overridden: await _request("/retry-ride", {"did":current,"rideId":payload.rideId})
					wait_until = 0
				elif result.get("error") in ["InvalidStage","InvalidConfiguration","RecordCollision",
					"OperationCollision","BlobIntegrity","StorageLimit"]:
					activity_error = str(result.error)
					# Keep the rejected payload for diagnosis without blocking the rest of the outbox.
					if payload.has("rideId"): _remember_ride_failure(str(payload.rideId), true)
					if payload.get("omnium", false):
						local.erase_section_key("omniums", current)
						omnium_scan_needed = true
						omnium_retry_at = Time.get_ticks_msec() + 5000
					if payload.get("sprint", false):
						local.erase_section_key("sprints", current)
						sprint_scan_needed = true
						sprint_retry_at = Time.get_ticks_msec() + 15000
					if payload.has("configuration"):
						var blocked: Dictionary = local.get_value("configuration_rejected",current,{})
						blocked[Configuration.field_for(payload.configuration)] = payload.configuration
						local.set_value("configuration_rejected",current,blocked)
					var rejected: Array = local.get_value("rejected",current,[])
					rejected.append(payload)
					local.set_value("rejected",current,rejected)
					_remove_pending(payload.id, current)
					local.save(config_path)
			elif not gameplay:
				_apply_language(str(status.get("language", "")))
			var activity := str(status.get("activity", ""))
			if current == did() and not gameplay:
				_import_measured()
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
