extends Node
const MenuStyle := preload("res://menu_theme.gd")
# Strava OAuth2 + Uploads API client. Config contains YOUR secrets; never ship a filled-in copy.
signal status_changed(message: String)
signal activity_created(activity_id: String)
const TOKEN_URL := "https://www.strava.com/oauth/token"
const UPLOAD_URL := "https://www.strava.com/api/v3/uploads"
const CONFIG_PATH := "res://config/strava_config.cfg"
const TOKEN_STORE := "user://config/strava_tokens.cfg"
const HTTP_TIMEOUT_SECONDS := 15.0
var upload_path := ""
var upload_name := "Velodrome"
var upload_description := ""
var config := ConfigFile.new()
var tokens := ConfigFile.new()
var pending_code := ""
var pending_dialog: ConfirmationDialog
var working := false

func _emit(message: String) -> void:
	print("Strava: ", message)
	status_changed.emit(message)

func _http(method: int, url: String, headers: PackedStringArray, payload: PackedByteArray) -> Dictionary:
	var req := HTTPRequest.new()
	add_child(req)
	req.timeout = HTTP_TIMEOUT_SECONDS
	var err: Error = req.request_raw(url, headers, method, payload)
	if err != OK:
		req.queue_free()
		return {"ok": false, "message": String(TranslationServer.translate("STRAVA_CLIENT_NETWORK_REQUEST_FAILED_D")) % err}
	var response: Array = await req.request_completed
	req.queue_free()
	var http_status: int = int(response[1])
	var raw: String = (response[3] as PackedByteArray).get_string_from_utf8()
	var json: Variant = JSON.parse_string(raw)
	var data: Dictionary = json if json is Dictionary else {}
	return {"ok": http_status >= 200 and http_status < 300, "code": http_status, "data": data, "items": json if json is Array else null, "message": raw.left(300)}

func _config_value(name: String) -> String:
	if name == "refresh_token":
		var storage := preload("res://player_storage.gd")
		if storage.selection == "atproto" or not storage.local_id in ["", storage.LEGACY]: return ""
	return str(config.get_value("strava", name, "")).strip_edges()

func _ready() -> void:
	preload("res://config_paths.gd").load_project(config, "strava_config.cfg")
	load_profile_tokens()

func load_profile_tokens() -> void:
	preload("res://config_paths.gd").load_user(tokens, "strava_tokens.cfg")

func begin_export(path: String, title: String = "Velodrome", description: String = "") -> void:
	preload("res://config_paths.gd").load_project(config, "strava_config.cfg")
	if working:
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_AN_UPLOAD_IS_ALREADY_IN_PROGRESS")))
		return
	upload_path = path
	upload_name = title.strip_edges() if not title.strip_edges().is_empty() else "Velodrome"
	upload_description = description
	if not FileAccess.file_exists(path):
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_FIT_FILE_MISSING_EXPORT_THE_RIDE_FIRST")))
		return
	if _config_value("client_id").is_empty() or _config_value("client_secret").is_empty():
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_ENTER_CLIENT_ID_AND_CLIENT_SECRET_IN_CONFIG_STRAVA_CONFIG_CFG_FIRST")))
		return
	var refresh: String = str(tokens.get_value("tokens", "refresh_token", ""))
	if refresh.is_empty():
		refresh = _config_value("refresh_token")
	if refresh.is_empty():
		_show_authorize()
	else:
		_upload_with_refresh(refresh)

# Explicit reauthorization: ignore previously saved read-only refresh tokens.
func reconnect() -> void:
	preload("res://config_paths.gd").load_project(config, "strava_config.cfg")
	if working:
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_WAIT_FOR_THE_CURRENT_STRAVA_REQUEST_TO_FINISH")))
		return
	if _config_value("client_id").is_empty() or _config_value("client_secret").is_empty():
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_ENTER_CLIENT_ID_AND_CLIENT_SECRET_IN_CONFIG_STRAVA_CONFIG_CFG_FIRST")))
		return
	upload_path = ""
	# No tokens are transmitted or shared here. A fresh OAuth approval replaces them.
	_show_authorize()

func _show_authorize() -> void:
	var redirect: String = _config_value("redirect_uri")
	if redirect.is_empty():
		redirect = "http://localhost"
	# Avoid Godot percent-format collisions with percent-encoded query values (e.g. %2C).
	# Reload config so edits made while the game is running are picked up.
	var client_id: String = _config_value("client_id")
	if not client_id.is_valid_int() or int(client_id) <= 0:
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_CLIENT_ID_IS_MISSING_OR_INVALID_ENTER_THE_NUMERIC_CLIENT_ID_IN_")))
		return
	var params := PackedStringArray([
		"client_id=" + client_id.uri_encode(),
		"redirect_uri=" + redirect.uri_encode(),
		"response_type=code",
		"approval_prompt=force",
		"scope=" + "read,activity:read_all,activity:write".uri_encode(),
	])
	var url: String = "https://www.strava.com/oauth/authorize?" + "&".join(params)
	var open_result: Error = OS.shell_open(url)
	if open_result != OK:
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_CANNOT_OPEN_STRAVA_IN_THE_BROWSER_CHECK_YOUR_DEFAULT_BROWSER")))
		return
	var dialog := _build_authorization_dialog()
	dialog.popup_centered(Vector2i(800, 400))

func _build_authorization_dialog() -> ConfirmationDialog:
	pending_dialog = ConfirmationDialog.new()
	pending_dialog.theme = MenuStyle.create()
	pending_dialog.title = String(TranslationServer.translate("STRAVA_CLIENT_CONNECT_STRAVA"))
	var body := VBoxContainer.new()
	body.custom_minimum_size = Vector2(650, 320)
	body.add_theme_constant_override("separation", 20)
	pending_dialog.add_child(body)
	var instructions := Label.new()
	instructions.text = "STRAVA_1_COPY_CONFIG_STRAVA_CONFIG_EXAMPLE_CFG_TO_CONFIG_STRAVA_CONFIG_CFG_AN"
	body.add_child(instructions)
	pending_dialog.ok_button_text = "STRAVA_CLIENT_CONNECT_AND_UPLOAD"
	pending_dialog.cancel_button_text = "WORKOUT_EDITOR_CANCEL"
	var input := LineEdit.new()
	input.placeholder_text = "STRAVA_CLIENT_AUTHORISATION_CODE_OR_FULL_CALLBACK_URL"
	input.custom_minimum_size = Vector2(650, 48)
	body.add_child(input)
	add_child(pending_dialog)
	pending_dialog.confirmed.connect(func():
		var code: String = input.text.strip_edges()
		if code.contains("code="):
			code = code.get_slice("code=", 1).get_slice("&", 0).uri_decode()
		if code.is_empty():
			_emit(String(TranslationServer.translate("STRAVA_CLIENT_NO_AUTHORISATION_CODE_SUPPLIED")))
		elif input.text.contains("error="):
			_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_PERMISSION_WAS_DENIED_TRY_RECONNECTING")))
		elif input.text.contains("scope=") and not input.text.uri_decode().contains("activity:write"):
			_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_DID_NOT_GRANT_ACTIVITY_WRITE_PERMISSION_RECONNECT_AND_APPROVE_U")))
		else:
			_exchange_code(code)
	)
	MenuStyle.primary(pending_dialog.get_ok_button())
	pending_dialog.confirmed.connect(pending_dialog.queue_free)
	pending_dialog.canceled.connect(pending_dialog.queue_free)
	input.grab_focus.call_deferred()
	return pending_dialog

func _save_tokens(data: Dictionary) -> void:
	if data.has("refresh_token"):
		tokens.set_value("tokens", "refresh_token", str(data["refresh_token"]))
	if data.has("access_token"):
		tokens.set_value("tokens", "access_token", str(data["access_token"]))
	if data.has("expires_at"):
		tokens.set_value("tokens", "expires_at", int(data["expires_at"]))
	if data.get("athlete") is Dictionary:
		tokens.set_value("tokens", "athlete_id", str(data.athlete.get("id", "")))
		tokens.set_value("tokens", "athlete_name", (str(data.athlete.get("firstname", "")) + " " + str(data.athlete.get("lastname", ""))).strip_edges())
	tokens.save(preload("res://config_paths.gd").user_path("strava_tokens.cfg"))

func _form(data: Dictionary) -> PackedByteArray:
	var parts := PackedStringArray()
	for key in data:
		parts.append("%s=%s" % [str(key).uri_encode(), str(data[key]).uri_encode()])
	return "&".join(parts).to_utf8_buffer()

func _exchange_code(code: String) -> void:
	working = true
	_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_CONNECTING_ACCOUNT")))
	var result: Dictionary = await _http(HTTPClient.METHOD_POST, TOKEN_URL, PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]), _form({"client_id": _config_value("client_id"), "client_secret": _config_value("client_secret"), "code": code, "grant_type": "authorization_code"}))
	if not result["ok"]:
		working = false
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_CONNECTION_FAILED_HTTP_D_S")) % [result.get("code", 0), result["message"]])
		return
	_save_tokens(result["data"])
	working = false
	if not upload_path.is_empty(): _upload_with_refresh(str(result["data"].get("refresh_token", "")))
	else: _emit(tr("DISPLAY_SETTINGS_ACCOUNT_CONNECTED"))

func _upload_with_refresh(refresh: String) -> void:
	working = true
	_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_REFRESHING_ACCESS_TOKEN")))
	var result: Dictionary = await _http(HTTPClient.METHOD_POST, TOKEN_URL, PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]), _form({"client_id": _config_value("client_id"), "client_secret": _config_value("client_secret"), "refresh_token": refresh, "grant_type": "refresh_token"}))
	if not result["ok"]:
		working = false
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_TOKEN_REJECTED_HTTP_D_S")) % [result.get("code", 0), result["message"]])
		return
	_save_tokens(result["data"])
	var token: String = str(result["data"].get("access_token", ""))
	if token.is_empty():
		working = false
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_NO_ACCESS_TOKEN_RECEIVED")))
		return
	await _send_fit(token)
	working = false

func _send_fit(access_token: String) -> void:
	var file := FileAccess.open(upload_path, FileAccess.READ)
	if file == null:
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_CANNOT_OPEN_FIT_FILE")))
		return
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	file.close()
	var boundary := "----Velodrome250FITUploadBoundary"
	var body := PackedByteArray()
	var form_parts := {"data_type": "fit", "sport_type": "VirtualRide", "name": upload_name, "description": upload_description}
	for key in form_parts:
		body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % [boundary, key, form_parts[key]]).to_utf8_buffer())
	body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"velodrome250.fit\"\r\nContent-Type: application/octet-stream\r\n\r\n" % boundary).to_utf8_buffer())
	body.append_array(bytes)
	body.append_array(("\r\n--%s--\r\n" % boundary).to_utf8_buffer())
	_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_UPLOADING_FIT_FILE")))
	var result: Dictionary = await _http(HTTPClient.METHOD_POST, UPLOAD_URL, PackedStringArray(["Authorization: Bearer " + access_token, "Content-Type: multipart/form-data; boundary=" + boundary]), body)
	if not result["ok"]:
		if int(result.get("code", 0)) in [401, 403] and "activity:write_permission" in str(result["message"]):
			_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_LACKS_ACTIVITY_WRITE_PERMISSION_CLICK_RECONNECT_STRAVA_BELOW_TH")))
		else:
			_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_UPLOAD_REJECTED_HTTP_D_S")) % [result.get("code", 0), result["message"]])
		return
	var upload_id: int = int(result["data"].get("id", 0))
	if upload_id == 0:
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_UPLOAD_RECEIVED_BUT_STRAVA_DID_NOT_RETURN_AN_UPLOAD_ID")))
		return
	_emit(String(TranslationServer.translate("STRAVA_CLIENT_UPLOAD_RECEIVED_STRAVA_IS_PROCESSING_THE_ACTIVITY")))
	for attempt in range(8):
		await get_tree().create_timer(2.0).timeout
		var state: Dictionary = await _http(HTTPClient.METHOD_GET, UPLOAD_URL + "/" + str(upload_id), PackedStringArray(["Authorization: Bearer " + access_token]), PackedByteArray())
		if not state["ok"]:
			_emit(String(TranslationServer.translate("STRAVA_CLIENT_STATUS_CHECK_FAILED_HTTP_D")) % state.get("code", 0))
			return
		var data: Dictionary = state["data"]
		# Strava returns activity_id: null while the upload is processing.
		# Dictionary.get defaults only apply to missing keys, not explicit nulls.
		var activity_value: Variant = data.get("activity_id")
		if (activity_value is int or activity_value is float) and activity_value > 0:
			var activity_id: String = str(int(activity_value))
			_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_ACTIVITY_POSTED_ID")) + activity_id)
			activity_created.emit(activity_id)
			return
		var upload_error: Variant = data.get("error")
		if upload_error != null and not str(upload_error).is_empty():
			_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_COULD_NOT_PROCESS_THE_RIDE")) + str(upload_error))
			return
	_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_IS_STILL_PROCESSING_CHECK_YOUR_ACTIVITY_LIST_LATER")))

func has_account() -> bool:
	preload("res://config_paths.gd").load_project(config, "strava_config.cfg")
	preload("res://config_paths.gd").load_user(tokens, "strava_tokens.cfg")
	return not str(tokens.get_value("tokens", "refresh_token", _config_value("refresh_token"))).is_empty()

# Queue requests never open OAuth windows. Receipts are committed before each
# potentially irreversible POST and immediately when Strava returns an upload ID.
func archive_step(entry: Dictionary, path: String, checkpoint: Callable) -> void:
	if working: return
	working = true
	upload_path = path
	await _archive_step(entry, path, checkpoint)
	working = false

func _archive_step(entry: Dictionary, path: String, checkpoint: Callable) -> void:
	preload("res://config_paths.gd").load_project(config, "strava_config.cfg")
	preload("res://config_paths.gd").load_user(tokens, "strava_tokens.cfg")
	var refresh := str(tokens.get_value("tokens", "refresh_token", _config_value("refresh_token")))
	var auth := await _http(HTTPClient.METHOD_POST, TOKEN_URL, PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]), _form({"client_id":_config_value("client_id"), "client_secret":_config_value("client_secret"), "refresh_token":refresh, "grant_type":"refresh_token"}))
	if not auth.ok:
		_archive_failure(entry, auth, checkpoint); return
	_save_tokens(auth.data)
	entry["needs_auth"] = false
	var token := str(auth.data.get("access_token", ""))
	if token.is_empty():
		_archive_failure(entry, {"code":401}, checkpoint); return
	var athlete := str(tokens.get_value("tokens", "athlete_id", ""))
	if not str(entry.get("athlete_id", "")).is_empty() and entry.athlete_id != athlete:
		entry["error"] = "account_changed"; entry.status = "failed"; checkpoint.call(entry); return
	entry["athlete_id"] = athlete
	var headers := PackedStringArray(["Authorization: Bearer " + token])
	if not str(entry.get("upload_id", "")).is_empty():
		var state := await _http(HTTPClient.METHOD_GET, UPLOAD_URL + "/" + str(entry.upload_id), headers, PackedByteArray())
		if state.ok: _archive_response(entry, state.data, checkpoint)
		else: _archive_failure(entry, state, checkpoint)
		return
	if entry.status in ["uncertain", "submitting"]:
		# A timed-out POST may have succeeded. Enumerate the entire time window,
		# using activity:read_all, before considering the identical FIT again.
		entry.status = "uncertain"
		for page in range(1, 101):
			var url := "https://www.strava.com/api/v3/athlete/activities?after=%d&before=%d&per_page=100&page=%d" % [int(entry.started_unix)-86400, int(entry.started_unix)+86400, page]
			var response := await _http(HTTPClient.METHOD_GET, url, headers, PackedByteArray())
			var activities: Variant = response.get("items")
			if not response.ok or not activities is Array:
				_archive_failure(entry, response, checkpoint); return
			for activity in activities:
				if str(activity.get("external_id", "")) == str(entry.id) + ".fit":
					entry.activity_id = str(int(activity.id)); entry.status = "uploaded"; checkpoint.call(entry); return
			if activities.size() < 100:
				# Allow asynchronous processing to settle before retrying an identical
				# file. Strava also detects duplicate FIT data server-side.
				if Time.get_unix_time_from_system() - float(entry.get("submitted_at", 0)) < 600:
					entry.retry_at = Time.get_unix_time_from_system() + 60; checkpoint.call(entry); return
				entry.status = "pending"; break
		if entry.status == "uncertain": checkpoint.call(entry); return
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty(): entry.status = "failed"; checkpoint.call(entry); return
	var boundary := "----VelodromeActivityBoundary"
	var body := PackedByteArray()
	var fields := {"data_type":"fit", "sport_type":"VirtualRide", "name":entry.title, "description":entry.get("description", ""), "external_id":str(entry.id)+".fit"}
	for key in fields:
		body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % [boundary, key, fields[key]]).to_utf8_buffer())
	body.append_array(("--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"%s.fit\"\r\nContent-Type: application/octet-stream\r\n\r\n" % [boundary, entry.id]).to_utf8_buffer())
	body.append_array(bytes); body.append_array(("\r\n--%s--\r\n" % boundary).to_utf8_buffer())
	entry.status = "submitting"; entry["submitted_at"] = Time.get_unix_time_from_system(); entry.attempts = int(entry.attempts) + 1
	if not checkpoint.call(entry): return
	var upload_headers := headers.duplicate(); upload_headers.append("Content-Type: multipart/form-data; boundary=" + boundary)
	var result := await _http(HTTPClient.METHOD_POST, UPLOAD_URL, upload_headers, body)
	if result.ok:
		_archive_response(entry, result.data, checkpoint)
	elif _archive_duplicate(entry, str(result.get("message", ""))):
		checkpoint.call(entry)
	else:
		if int(result.get("code", 0)) == 0 or int(result.get("code", 0)) >= 500: entry.status = "uncertain"
		else: entry.status = "pending"
		_archive_failure(entry, result, checkpoint)

func _archive_duplicate(entry: Dictionary, message: String) -> bool:
	var regex := RegEx.new(); regex.compile("duplicate of activity ([0-9]+)")
	var match := regex.search(message)
	if match == null: return false
	entry.activity_id = match.get_string(1); entry.status = "uploaded"
	return true

func _archive_response(entry: Dictionary, data: Dictionary, checkpoint: Callable) -> void:
	if data.get("id") != null: entry.upload_id = str(data.get("id_str", str(int(data.id))))
	if data.get("activity_id") != null and int(data.activity_id) > 0:
		entry.activity_id = str(int(data.activity_id)); entry.status = "uploaded"
	elif data.get("error") != null and not str(data.error).is_empty():
		if not _archive_duplicate(entry, str(data.error)):
			entry.status = "failed"; entry["error"] = str(data.error)
	elif not str(entry.upload_id).is_empty(): entry.status = "processing"
	else: entry.status = "uncertain"
	entry.retry_at = Time.get_unix_time_from_system() + 30
	checkpoint.call(entry)

func _archive_failure(entry: Dictionary, result: Dictionary, checkpoint: Callable) -> void:
	var code := int(result.get("code", 0))
	# Preserve uncertainty/processing: failure to query never authorizes another POST.
	if entry.status not in ["uncertain", "processing", "submitting"]:
		entry.status = "retry" if code == 0 or code == 429 or code >= 500 else "failed"
	elif entry.status == "submitting": entry.status = "uncertain"
	entry["error"] = str(code)
	entry["needs_auth"] = code in [401, 403]
	entry.retry_at = Time.get_unix_time_from_system() + (900 if code == 429 else 60)
	checkpoint.call(entry)
