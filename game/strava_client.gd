extends Node
const MenuStyle := preload("res://menu_theme.gd")
const AppCredentials := preload("res://strava_credentials.gd")
const CallbackServer := preload("res://strava_callback_server.gd")
# Strava OAuth2 + Uploads API client. Config contains YOUR secrets; never ship a filled-in copy.
signal status_changed(message: String)
signal activity_created(activity_id: String)
const TOKEN_URL := "https://www.strava.com/oauth/token"
const UPLOAD_URL := "https://www.strava.com/api/v3/uploads"
# Holds the secret of Vélodrome's own Strava app, see strava-proxy/ in the repository.
const SERVICE_URL := "https://www.wielerpraat.be/velodrome-strava"
const HTTP_TIMEOUT_SECONDS := 15.0
var upload_path := ""
var upload_name := "Velodrome"
var upload_description := ""
var config := ConfigFile.new()
var tokens := ConfigFile.new()
var pending_dialog: ConfirmationDialog
var oauth_state := ""
# Set while connecting through the shared app; empty with the player's own app.
var service_ticket := ""
var authorizing_client_id := ""
var working := false

func _emit(message: String) -> void:
	message = _redact(message)
	print("Strava: ", message)
	status_changed.emit(message)

# Messages can quote a server response. Keep secrets out of the log and the screen.
func _redact(message: String) -> String:
	for secret in [_config_value("client_secret"), str(config.get_value("strava", "refresh_token", "")),
			str(tokens.get_value("tokens", "refresh_token", "")), str(tokens.get_value("tokens", "access_token", "")),
			service_ticket, invite()]:
		if secret.length() >= 8: message = message.replace(secret, "***")
	return message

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
	load_app_config()
	load_profile_tokens()

func load_app_config() -> void:
	AppCredentials.load_into(config)

func app_configured() -> bool:
	return not _config_value("client_id").is_empty() and not _config_value("client_secret").is_empty()

func save_app(id: String, secret: String) -> Error:
	_remember_issuer()
	var error := AppCredentials.clear() if id.is_empty() and secret.is_empty() else AppCredentials.save(id, secret)
	load_app_config()
	return error

func use_shared_app() -> Error:
	_remember_issuer()
	var error := AppCredentials.use_shared_app()
	load_app_config()
	return error

# Older tokens do not say which app issued them. Record it before switching.
func _remember_issuer() -> void:
	load_app_config()
	load_profile_tokens()
	var previous := _config_value("client_id")
	if not previous.is_empty() and tokens.has_section_key("tokens", "refresh_token") and not tokens.has_section_key("tokens", "client_id"):
		tokens.set_value("tokens", "client_id", previous)
		_store_tokens()

func _store_tokens() -> Error:
	return tokens.save(preload("res://config_paths.gd").user_path("strava_tokens.cfg"))

func invite() -> String:
	return str(tokens.get_value("service", "invite", ""))

func save_invite(code: String) -> Error:
	load_profile_tokens()
	tokens.set_value("service", "invite", code.strip_edges())
	return _store_tokens()

func _refresh_token() -> String:
	var token := str(tokens.get_value("tokens", "refresh_token", ""))
	var issuer := str(tokens.get_value("tokens", "client_id", ""))
	if app_configured():
		if not token.is_empty() and (issuer.is_empty() or issuer == _config_value("client_id")): return token
		return _config_value("refresh_token")
	return token if _via_service() else ""

## Only tokens from the shared app can be refreshed without the player's own secret.
func _via_service() -> bool:
	return not app_configured() and bool(tokens.get_value("tokens", "shared_app", false))

func _service_url() -> String:
	var custom := _config_value("service_url")
	if custom.begins_with("https://") or custom.begins_with("http://127.0.0.1:"): return custom.trim_suffix("/")
	return SERVICE_URL

func _ask_service(route: String, data: Dictionary) -> Dictionary:
	return await _http(HTTPClient.METHOD_POST, _service_url() + route, PackedStringArray(["Content-Type: application/json"]), JSON.stringify(data).to_utf8_buffer())

func _ask_strava(data: Dictionary) -> Dictionary:
	data.merge({"client_id": _config_value("client_id"), "client_secret": _config_value("client_secret")})
	return await _http(HTTPClient.METHOD_POST, TOKEN_URL, PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]), _form(data))

func _renew(refresh: String) -> Dictionary:
	if _via_service(): return await _ask_service("/refresh", {"refresh_token": refresh})
	return await _ask_strava({"refresh_token": refresh, "grant_type": "refresh_token"})

func load_profile_tokens() -> void:
	preload("res://config_paths.gd").load_user(tokens, "strava_tokens.cfg")

func begin_export(path: String, title: String = "Velodrome", description: String = "") -> void:
	load_app_config()
	if working:
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_AN_UPLOAD_IS_ALREADY_IN_PROGRESS")))
		return
	upload_path = path
	upload_name = title.strip_edges() if not title.strip_edges().is_empty() else "Velodrome"
	upload_description = description
	if not FileAccess.file_exists(path):
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_FIT_FILE_MISSING_EXPORT_THE_RIDE_FIRST")))
		return
	var refresh := _refresh_token()
	if refresh.is_empty():
		_authorize()
	else:
		_upload_with_refresh(refresh)

# Explicit reauthorization: ignore previously saved read-only refresh tokens.
func reconnect() -> void:
	load_app_config()
	if working:
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_WAIT_FOR_THE_CURRENT_STRAVA_REQUEST_TO_FINISH")))
		return
	upload_path = ""
	# A fresh OAuth approval replaces the saved tokens.
	_authorize()

func _authorize() -> void:
	service_ticket = ""
	if app_configured():
		_show_authorize(_config_value("client_id"))
		return
	load_profile_tokens()
	if invite().is_empty():
		_emit(String(TranslationServer.translate("STRAVA_INVITE_REQUIRED")))
		return
	working = true
	_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_CONNECTING_ACCOUNT")))
	var result := await _ask_service("/start", {"invite": invite()})
	working = false
	var ticket := str(result.get("data", {}).get("ticket", ""))
	if not result.ok or ticket.is_empty():
		_emit(_service_error(result))
		return
	service_ticket = ticket
	_show_authorize(str(result.data.get("client_id", "")))

func _show_authorize(client_id: String) -> void:
	if is_instance_valid(pending_dialog): pending_dialog.free()
	authorizing_client_id = client_id
	if not client_id.is_valid_int() or int(client_id) <= 0:
		_emit(String(TranslationServer.translate("STRAVA_APP_ID_INVALID")))
		return
	var redirect: String = _config_value("redirect_uri")
	if redirect.is_empty():
		redirect = "http://localhost"
	oauth_state = Crypto.new().generate_random_bytes(16).hex_encode()
	var server := CallbackServer.new()
	var listening := server.start(redirect, oauth_state)
	if not listening.is_empty(): redirect = listening
	# Avoid Godot percent-format collisions with percent-encoded query values (e.g. %2C).
	var url: String = "https://www.strava.com/oauth/authorize?" + "&".join(PackedStringArray([
		"client_id=" + client_id.uri_encode(),
		"redirect_uri=" + redirect.uri_encode(),
		"response_type=code",
		"approval_prompt=force",
		"scope=" + "read,activity:read_all,activity:write".uri_encode(),
		"state=" + oauth_state,
	]))
	if _open_browser(url) != OK:
		server.free()
		_emit(String(TranslationServer.translate("STRAVA_CLIENT_CANNOT_OPEN_STRAVA_IN_THE_BROWSER_CHECK_YOUR_DEFAULT_BROWSER")))
		return
	var dialog := _build_authorization_dialog(url, not listening.is_empty())
	# The dialog owns the listener: closing or freeing it always closes the port.
	dialog.add_child(server)
	server.received.connect(_on_callback)
	dialog.popup_centered(Vector2i(800, 400))

func _open_browser(url: String) -> Error:
	return OS.shell_open(url)

func _build_authorization_dialog(url: String = "", automatic: bool = false) -> ConfirmationDialog:
	pending_dialog = ConfirmationDialog.new()
	pending_dialog.theme = MenuStyle.create()
	pending_dialog.title = String(TranslationServer.translate("STRAVA_CLIENT_CONNECT_STRAVA"))
	pending_dialog.dialog_hide_on_ok = false
	pending_dialog.ok_button_text = "STRAVA_CLIENT_CONNECT" if upload_path.is_empty() else "STRAVA_CLIENT_CONNECT_AND_UPLOAD"
	pending_dialog.cancel_button_text = "WORKOUT_EDITOR_CANCEL"
	var body := VBoxContainer.new()
	body.custom_minimum_size = Vector2(720, 300)
	body.add_theme_constant_override("separation", 16)
	pending_dialog.add_child(body)
	var instructions := Label.new()
	instructions.text = "STRAVA_CONNECT_AUTOMATIC" if automatic else "STRAVA_CONNECT_MANUAL"
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instructions.custom_minimum_size.x = 720
	body.add_child(instructions)
	var input := LineEdit.new()
	input.placeholder_text = "STRAVA_CLIENT_AUTHORISATION_CODE_OR_FULL_CALLBACK_URL"
	input.custom_minimum_size = Vector2(720, 48)
	body.add_child(input)
	var issue := Label.new()
	issue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	issue.custom_minimum_size.x = 720
	issue.add_theme_color_override("font_color", MenuStyle.WOOD)
	issue.hide()
	body.add_child(issue)
	add_child(pending_dialog)
	var again := pending_dialog.add_button("STRAVA_CONNECT_OPEN_AGAIN", false)
	again.disabled = url.is_empty()
	again.pressed.connect(func(): _open_browser(url))
	var connect_button := pending_dialog.get_ok_button()
	MenuStyle.primary(connect_button)
	connect_button.disabled = true
	input.text_changed.connect(func(text: String): connect_button.disabled = text.strip_edges().is_empty())
	pending_dialog.confirmed.connect(func():
		var result := CallbackServer.parse(input.text)
		var key := CallbackServer.problem(result, oauth_state)
		issue.text = key
		issue.visible = not key.is_empty()
		if key.is_empty(): _on_callback(result))
	pending_dialog.canceled.connect(pending_dialog.queue_free)
	if automatic: again.grab_focus.call_deferred()
	else: input.grab_focus.call_deferred()
	return pending_dialog

func _on_callback(result: Dictionary) -> void:
	pending_dialog.queue_free()
	get_window().request_attention()
	var key := CallbackServer.problem(result, oauth_state)
	oauth_state = ""
	if key.is_empty(): _exchange_code(result.code)
	else: _emit(String(TranslationServer.translate(key)))

func _service_error(result: Dictionary) -> String:
	var key := "STRAVA_SERVICE_UNAVAILABLE"
	match str(result.get("data", {}).get("error", "")):
		"invite_invalid": key = "STRAVA_INVITE_INVALID"
		"ticket_invalid": key = "STRAVA_ERROR_CODE_EXPIRED"
	return String(TranslationServer.translate(key))

## Turns Strava's error response into something the player can act on.
func _token_error(result: Dictionary, fallback: String) -> String:
	var data: Dictionary = result.get("data", {})
	var resource := ""
	if data.get("errors") is Array and not data.errors.is_empty() and data.errors[0] is Dictionary:
		resource = str(data.errors[0].get("resource", ""))
	var key := ""
	if data.has("error"): return _service_error(result)
	if "limit of connected athletes" in str(result.get("message", "")).to_lower():
		key = "STRAVA_ERROR_CAPACITY" if app_configured() else "STRAVA_SERVICE_FULL"
	elif int(result.get("code", 0)) == 0: key = "STRAVA_ERROR_NETWORK"
	elif resource == "Application": key = "STRAVA_ERROR_APP_REJECTED"
	elif resource == "AuthorizationCode": key = "STRAVA_ERROR_CODE_EXPIRED"
	elif resource == "RefreshToken": key = "STRAVA_ERROR_RECONNECT"
	if not key.is_empty(): return String(TranslationServer.translate(key))
	return String(TranslationServer.translate(fallback)) % [result.get("code", 0), result.get("message", "")]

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
	_store_tokens()

func _form(data: Dictionary) -> PackedByteArray:
	var parts := PackedStringArray()
	for key in data:
		parts.append("%s=%s" % [str(key).uri_encode(), str(data[key]).uri_encode()])
	return "&".join(parts).to_utf8_buffer()

func _exchange_code(code: String) -> void:
	working = true
	_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_CONNECTING_ACCOUNT")))
	var result: Dictionary = await _ask_service("/token", {"ticket": service_ticket, "code": code}) if not service_ticket.is_empty() else await _ask_strava({"code": code, "grant_type": "authorization_code"})
	if not result["ok"]:
		working = false
		_emit(_token_error(result, "STRAVA_CLIENT_STRAVA_CONNECTION_FAILED_HTTP_D_S"))
		return
	# Remember which app issued the tokens: only that app can refresh them.
	tokens.set_value("tokens", "client_id", authorizing_client_id if not service_ticket.is_empty() else _config_value("client_id"))
	tokens.set_value("tokens", "shared_app", not service_ticket.is_empty())
	service_ticket = ""
	_save_tokens(result["data"])
	working = false
	if not upload_path.is_empty(): _upload_with_refresh(str(result["data"].get("refresh_token", "")))
	else: _emit(tr("DISPLAY_SETTINGS_ACCOUNT_CONNECTED"))

func _upload_with_refresh(refresh: String) -> void:
	working = true
	_emit(String(TranslationServer.translate("STRAVA_CLIENT_STRAVA_REFRESHING_ACCESS_TOKEN")))
	var result: Dictionary = await _renew(refresh)
	if not result["ok"]:
		working = false
		_emit(_token_error(result, "STRAVA_CLIENT_STRAVA_TOKEN_REJECTED_HTTP_D_S"))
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
	load_app_config()
	preload("res://config_paths.gd").load_user(tokens, "strava_tokens.cfg")
	return not _refresh_token().is_empty()

# Queue requests never open OAuth windows. Receipts are committed before each
# potentially irreversible POST and immediately when Strava returns an upload ID.
func archive_step(entry: Dictionary, path: String, checkpoint: Callable) -> void:
	if working: return
	working = true
	upload_path = path
	await _archive_step(entry, path, checkpoint)
	working = false

func _archive_step(entry: Dictionary, path: String, checkpoint: Callable) -> void:
	load_app_config()
	preload("res://config_paths.gd").load_user(tokens, "strava_tokens.cfg")
	var refresh := _refresh_token()
	var auth := await _renew(refresh)
	if not auth.ok:
		# Strava answers 400 to a refresh token of another app or a revoked one.
		if int(auth.get("code", 0)) == 400: auth["code"] = 401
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
