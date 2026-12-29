extends SceneTree
## Strava app details in Settings, encrypted local storage and the OAuth listener on localhost.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
class Client extends "res://strava_client.gd":
	var opened: Array[String] = []
	var requests: Array[Dictionary] = []
	var answer := {}
	var service_answer := {}
	func _open_browser(url: String) -> Error:
		opened.append(url)
		return OK
	func _http(_method: int, url: String, _headers: PackedStringArray, payload: PackedByteArray) -> Dictionary:
		requests.append({"url": url, "payload": payload.get_string_from_utf8()})
		return service_answer.get(url.get_file(), answer) if url.begins_with(SERVICE_URL) else answer

const Storage := preload("res://player_storage.gd")
const Credentials := preload("res://strava_credentials.gd")
const Server := preload("res://strava_callback_server.gd")
const SECRET := "0123456789abcdef0123456789abcdef01234567"
const TOKENS := "user://config/strava_tokens.cfg"
const PROJECT_CONFIG := "res://config/strava_config.cfg"
var failures := 0
var statuses: Array[String] = []

func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)

func _initialize() -> void: call_deferred("run")

func fetch(url: String) -> Dictionary:
	var request := HTTPRequest.new()
	request.timeout = 5.0
	root.add_child(request)
	request.request(url)
	var response: Array = await request.request_completed
	request.queue_free()
	return {"result": response[0], "code": response[1], "headers": "\n".join(response[2]), "body": response[3].get_string_from_utf8()}

func query(url: String, name: String) -> String:
	for pair in url.get_slice("?", 1).split("&"):
		if pair.begins_with(name + "="): return pair.substr(name.length() + 1).uri_decode()
	return ""

func settle(frames: int = 4) -> void:
	for i in range(frames): await process_frame

func run() -> void:
	var original_root: String = Storage.original_root
	var folder := ProjectSettings.globalize_path("user://strava_settings_%d" % Time.get_ticks_usec())
	Storage.original_root = folder
	var tokens_before := FileAccess.get_file_as_bytes(TOKENS) if FileAccess.file_exists(TOKENS) else PackedByteArray()
	if FileAccess.file_exists(TOKENS): DirAccess.remove_absolute(TOKENS)
	TranslationServer.set_locale("nl")

	check_storage()
	check_parsing()
	var client := Client.new()
	root.add_child(client)
	client.status_changed.connect(func(message): statuses.append(message))
	await check_connect(client)
	await check_failures(client)
	check_app_switch(client)
	await check_shared_app(client)
	client.free()
	await check_page()

	if tokens_before.is_empty(): DirAccess.remove_absolute(TOKENS)
	else:
		var file := FileAccess.open(TOKENS, FileAccess.WRITE)
		file.store_buffer(tokens_before)
		file.close()
	Credentials.clear()
	DirAccess.remove_absolute(folder.path_join("config"))
	DirAccess.remove_absolute(folder)
	Storage.original_root = original_root
	print("STRAVA_SETTINGS failures=", failures)
	quit(0 if failures == 0 else 1)

func check_storage() -> void:
	check(Credentials.problem("", SECRET) == "STRAVA_APP_BOTH_REQUIRED", "Both fields are required")
	check(Credentials.problem("12a", SECRET) == "STRAVA_APP_ID_INVALID", "Client ID is numeric")
	check(Credentials.problem("123", "short") == "STRAVA_APP_SECRET_INVALID", "Truncated secret is refused")
	check(Credentials.problem("123", SECRET.left(20) + " " + SECRET) == "STRAVA_APP_SECRET_INVALID", "Secret with a space is refused")
	check(Credentials.problem("123", SECRET).is_empty(), "Valid details are accepted")
	var config := ConfigFile.new()
	# Never touch a developer's own strava_config.cfg.
	if not FileAccess.file_exists(PROJECT_CONFIG):
		var legacy := ConfigFile.new()
		legacy.set_value("strava", "client_id", "77")
		legacy.set_value("strava", "client_secret", "legacysecret")
		legacy.set_value("strava", "refresh_token", "legacyrefresh")
		legacy.set_value("strava", "redirect_uri", "http://localhost")
		legacy.save(PROJECT_CONFIG)
		Credentials.load_into(config)
		check(config.get_value("strava", "client_id") == "77" and config.get_value("strava", "refresh_token") == "legacyrefresh", "Existing cfg keeps working")
		Credentials.save("77", SECRET)
		Credentials.load_into(config)
		check(config.get_value("strava", "refresh_token") == "legacyrefresh", "Same app keeps the refresh token from the cfg")
		Credentials.save("88", SECRET)
		Credentials.load_into(config)
		check(config.get_value("strava", "client_id") == "88" and config.get_value("strava", "refresh_token") == "", "Another app does not reuse the old refresh token")
		check(config.get_value("strava", "redirect_uri") == "http://localhost", "Redirect setting survives")
		DirAccess.remove_absolute(PROJECT_CONFIG)
		Credentials.clear()
	check(Credentials.save("4242", SECRET) == OK, "Details are saved")
	Credentials.load_into(config)
	check(config.get_value("strava", "client_id") == "4242" and config.get_value("strava", "client_secret") == SECRET, "Details are restored after restart")
	var raw := FileAccess.get_file_as_bytes(Credentials.path()).hex_encode()
	check(not raw.contains(SECRET.to_utf8_buffer().hex_encode()) and not raw.contains("client_secret".to_utf8_buffer().hex_encode()), "Secret is not readable in the file")
	check(not FileAccess.file_exists(Credentials.path() + ".tmp"), "No temporary copy is left behind")

func check_parsing() -> void:
	check(Server.parse(" abc123 ").code == "abc123", "Bare code is accepted")
	var pasted := Server.parse("http://localhost/?state=s1&code=xyz&scope=read,activity:write,activity:read_all")
	check(pasted.code == "xyz" and pasted.state == "s1" and Server.problem(pasted, "s1").is_empty(), "Pasted address is accepted")
	check(Server.problem(pasted, "other") == "STRAVA_CLIENT_OLD_CALLBACK", "Address of another attempt is refused")
	check(Server.problem(Server.parse("http://localhost/?state=s1&error=access_denied"), "s1") == "STRAVA_CLIENT_STRAVA_PERMISSION_WAS_DENIED_TRY_RECONNECTING", "Refusal is recognised")
	check(Server.problem(Server.parse("?state=s1&code=x&scope=read,activity:read_all"), "s1").begins_with("STRAVA_CLIENT_STRAVA_DID_NOT_GRANT"), "Missing upload permission is recognised")
	check(Server.problem(Server.parse("http://localhost/"), "s1") == "STRAVA_CLIENT_NO_AUTHORISATION_CODE_SUPPLIED", "Address without a code is refused")
	for uri in ["https://localhost", "http://example.com", "http://localhost.example.com", "http://localhost:80@example.com/"]:
		var server := Server.new()
		check(server.start(uri, "s").is_empty() and server.servers.is_empty(), "No listener for " + uri)
		server.free()

func check_connect(client: Client) -> void:
	client.answer = {"ok": true, "code": 200, "data": {"access_token": "accesstoken1", "refresh_token": "refreshtoken1", "expires_at": 1, "athlete": {"id": 9, "firstname": "Test", "lastname": "Rider"}}, "message": ""}
	client.reconnect()
	await settle()
	var url: String = client.opened[-1]
	var redirect := query(url, "redirect_uri")
	var state := query(url, "state")
	check(redirect.begins_with("http://localhost:") and redirect.ends_with("/strava/callback"), "Strava redirects to the listener: " + redirect)
	check(state.length() == 32 and not url.contains(SECRET), "State is random and the secret stays out of the address")
	check(client.pending_dialog.get_ok_button().disabled, "Pasting is optional")
	# An idle browser connection must not block the real answer.
	var idle := StreamPeerTCP.new()
	idle.connect_to_host("127.0.0.1", int(redirect.get_slice(":", 2).get_slice("/", 0)))
	await settle()
	var icon := await fetch(redirect.replace("/strava/callback", "/favicon.ico"))
	check(icon.code == 404, "Other pages are refused")
	var forged := await fetch(redirect + "?code=evil&scope=activity:write&state=wrong")
	check(forged.code == 400 and client.requests.is_empty() and is_instance_valid(client.pending_dialog), "Forged answer is refused and the wait continues")
	var page := await fetch(redirect + "?state=" + state + "&code=goodcode&scope=read,activity:write,activity:read_all")
	check(page.code == 200 and page.body.contains("Toestemming ontvangen") and not page.body.contains("goodcode"), "Browser shows a translated confirmation without the code")
	check(page.headers.contains("no-store"), "Browser does not cache the answer")
	await settle()
	check(client.requests.size() == 1 and client.requests[0].payload.contains("code=goodcode"), "Code is exchanged without pasting")
	check(not is_instance_valid(client.pending_dialog), "Dialog closes by itself")
	check(client.has_account() and client.tokens.get_value("tokens", "athlete_name") == "Test Rider", "Account is connected")
	var after := await fetch(redirect + "?state=" + state + "&code=again&scope=activity:write")
	check(after.result != HTTPRequest.RESULT_SUCCESS, "Port is closed after the answer")

func check_failures(client: Client) -> void:
	client.requests.clear()
	client.reconnect()
	await settle()
	var redirect := query(client.opened[-1], "redirect_uri")
	var denied := await fetch(redirect + "?state=" + query(client.opened[-1], "state") + "&error=access_denied")
	await settle()
	check(denied.body.contains("Niet gekoppeld") and client.requests.is_empty() and statuses[-1].contains("geweigerd"), "Refusal is explained in browser and game")
	client.reconnect()
	await settle()
	redirect = query(client.opened[-1], "redirect_uri")
	client.pending_dialog.canceled.emit()
	await settle()
	check((await fetch(redirect)).result != HTTPRequest.RESULT_SUCCESS, "Cancel closes the port")
	# All preferred ports taken: fall back to pasting.
	var blockers: Array[TCPServer] = []
	for port in Server.PORTS:
		var blocker := TCPServer.new()
		blocker.listen(port, "127.0.0.1")
		blockers.append(blocker)
	client.reconnect()
	await settle()
	check(not query(client.opened[-1], "redirect_uri").contains(":1"), "Original redirect is used without a listener")
	var body: Control = client.pending_dialog.get_child(0)
	check(body.get_child(0).text == "STRAVA_CONNECT_MANUAL", "Manual instructions are shown")
	var input: LineEdit = body.get_child(1)
	input.text = "http://localhost/?state=old&code=x&scope=activity:write"
	client.pending_dialog.confirmed.emit()
	check(is_instance_valid(client.pending_dialog) and body.get_child(2).visible and client.requests.is_empty(), "Wrong address keeps the dialog open with an explanation")
	input.text = "http://localhost/?state=" + query(client.opened[-1], "state") + "&code=pasted&scope=read,activity:write"
	client.pending_dialog.confirmed.emit()
	await settle()
	check(client.requests.size() == 1 and client.requests[0].payload.contains("code=pasted"), "Pasted address still connects")
	for blocker in blockers: blocker.stop()
	var cases := {"Application": "herkent je Client ID", "AuthorizationCode": "verlopen", "RefreshToken": "niet meer geldig"}
	for resource in cases:
		client.answer = {"ok": false, "code": 400, "data": {"message": "Bad Request", "errors": [{"resource": resource, "field": "", "code": "invalid"}]}, "message": "raw"}
		await client._exchange_code("x")
		check(statuses[-1].contains(cases[resource]), "Understandable message for " + resource)
	client.answer = {"ok": false, "code": 403, "data": {}, "message": "Error 403: Limit of connected athletes exceeded"}
	await client._exchange_code("x")
	check(statuses[-1].contains("maximale aantal"), "Capacity is explained")
	client.answer = {"ok": false, "code": 500, "data": {}, "message": "echo " + SECRET + " refreshtoken1"}
	await client._exchange_code("x")
	check(not statuses[-1].contains(SECRET) and not statuses[-1].contains("refreshtoken1"), "Secrets are removed from messages and logs")

func check_app_switch(client: Client) -> void:
	check(client.has_account(), "Account belongs to the current app")
	client.save_app("5151", SECRET)
	check(not client.has_account(), "Another app needs a new connection")
	client.save_app("4242", SECRET)
	check(client.has_account(), "Returning to the first app restores the connection")
	client.tokens.erase_section_key("tokens", "client_id")
	client.tokens.save(TOKENS)
	check(client.has_account(), "Tokens from an older version stay valid")
	client.save_app("5151", SECRET)
	check(not client.has_account(), "Older tokens are tied to the app that issued them")
	client.save_app("4242", SECRET)

func check_shared_app(client: Client) -> void:
	client.requests.clear()
	check(client.use_shared_app() == OK and not client.app_configured() and not client.has_account(), "Shared app does not reuse tokens of the own app")
	check(Credentials.own_app() == {"id": "4242", "secret": SECRET}, "Own details are kept for later")
	client.reconnect()
	await settle()
	check(client.requests.is_empty() and statuses[-1].contains("uitnodigingscode"), "Shared app asks for an invitation code first")
	client.save_invite(" ABCD-EFGH-JKLM ")
	client.service_answer = {"start": {"ok": false, "code": 403, "data": {"error": "invite_invalid"}, "message": ""}}
	client.reconnect()
	await settle()
	check(not is_instance_valid(client.pending_dialog) and statuses[-1].contains("niet geldig"), "Refused code is explained before Strava opens")
	client.service_answer = {"start": {"ok": false, "code": 0, "message": ""}}
	client.reconnect()
	await settle()
	check(statuses[-1].contains("internetverbinding"), "Unreachable service is explained")
	client.service_answer = {"start": {"ok": true, "code": 200, "data": {"client_id": "999", "ticket": "ticket12345"}, "message": ""},
		"token": {"ok": true, "code": 200, "data": {"access_token": "sharedaccess", "refresh_token": "sharedrefresh", "athlete": {"id": 3, "firstname": "Shared", "lastname": "Rider"}}, "message": ""},
		"refresh": {"ok": true, "code": 200, "data": {"access_token": "sharedaccess2", "refresh_token": "sharedrefresh2"}, "message": ""}}
	client.requests.clear()
	client.reconnect()
	await settle()
	var url: String = client.opened[-1]
	check(query(url, "client_id") == "999", "Strava opens with the shared app")
	await fetch(query(url, "redirect_uri") + "?state=" + query(url, "state") + "&code=sharedcode&scope=read,activity:write,activity:read_all")
	await settle()
	var sent := client.requests.map(func(request): return request.url.trim_prefix(client.SERVICE_URL))
	check(sent == ["/start", "/token"], "Code is exchanged by the service: " + str(sent))
	check(JSON.parse_string(client.requests[1].payload) == {"ticket": "ticket12345", "code": "sharedcode"}, "Service receives only ticket and code")
	check(client.has_account() and client.tokens.get_value("tokens", "client_id") == "999", "Shared account is connected")
	client.requests.clear()
	await client._renew(client._refresh_token())
	check(client.requests[0].url.ends_with("/refresh") and JSON.parse_string(client.requests[0].payload) == {"refresh_token": "sharedrefresh"}, "Tokens are renewed by the service")
	for request in client.requests: check(not request.payload.contains(SECRET), "Own secret never reaches the service")
	client.answer = {"ok": false, "code": 502, "data": {"error": "misconfigured"}, "message": "{}"}
	check(client._token_error(client.answer, "").contains("lukt nu niet"), "Service failure is not blamed on the player")
	client.load_profile_tokens()
	check(client.invite() == "ABCD-EFGH-JKLM", "Invitation code is remembered")
	# Own app again: the shared tokens cannot be refreshed with it.
	client.save_app("4242", SECRET)
	check(not client.has_account(), "Own app does not reuse shared tokens")
	client.tokens.set_value("tokens", "client_id", "4242")
	client.tokens.set_value("tokens", "shared_app", false)
	client.tokens.set_value("tokens", "athlete_name", "Test Rider")
	client._store_tokens()

func check_page() -> void:
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	await settle()
	var settings = game.get_node("GameSettings")
	settings.toggle_menu()
	var page = settings.strava_settings
	settings.appearance_tabs.current_tab = page.get_index()
	await settle()
	check(page.id_input.text == "4242" and page.secret_input.text == SECRET and page.secret_input.secret, "Saved details are shown with a masked secret")
	check(page.account_status.text.contains("Test Rider"), "Connected athlete is shown")
	page.reveal_button.pressed.emit()
	check(not page.secret_input.secret, "Secret can be shown on request")
	page.id_input.text = "wrong"
	settings._on_apply()
	check(settings.panel_root.visible and page.app_message.text == "STRAVA_APP_ID_INVALID", "Apply explains invalid details and stays open")
	page.id_input.text = " 6161 "
	page.save_button.pressed.emit()
	check(page.app_message.text == "STRAVA_APP_SAVED_CONNECT" and page.id_input.text == "6161" and page.secret_input.secret, "Save trims, confirms and masks again")
	check(not page.account_status.text.contains("Test Rider"), "Changed app asks for a new connection")
	page.own_app.button_pressed = false
	check(page.invite_box.visible and not page.own_box.visible and page.invite_input.text == "ABCD-EFGH-JKLM", "Switch shows the invitation code")
	check(not game.strava_client.app_configured(), "Switch is effective at once")
	page.invite_input.text = "NEWC-ODEX-2345"
	check(page.apply() and game.strava_client.invite() == "NEWC-ODEX-2345", "Edited code is saved")
	settings._close_settings()
	settings.toggle_menu()
	check(not page.own_app.button_pressed, "Choice is remembered")
	page.own_app.button_pressed = true
	check(page.own_box.visible and page.id_input.text == "6161" and game.strava_client.app_configured(), "Own app returns with its details")
	page.guide_button.pressed.emit()
	await settle()
	check(page.guide.visible and not page.overview.visible and page.guide_back.has_focus(), "Guide opens")
	var view := root.get_visible_rect()
	check(view.encloses(settings.close_button.get_global_rect()) and view.encloses(settings.save_status.get_parent().get_global_rect()), "Settings still fit the screen")
	settings._close_settings()
	settings.toggle_menu()
	check(page.overview.visible, "Settings reopen on the overview")
	if not FileAccess.file_exists(PROJECT_CONFIG):
		page.id_input.text = ""
		page.secret_input.text = ""
		page.save_button.pressed.emit()
		check(page.account_message.text == "STRAVA_APP_REMOVED" and page.invite_box.visible and not FileAccess.file_exists(Credentials.path()), "Empty fields remove the saved details")
		page.invite_input.text = ""
		page.connect_button.pressed.emit()
		check(page.account_message.text.contains("uitnodigingscode"), "Connecting without a code explains what to do")
		page.own_app.button_pressed = true
		page.connect_button.pressed.emit()
		check(page.app_message.text == "STRAVA_APP_BOTH_REQUIRED", "Connecting without app details explains what to do")
	settings._close_settings()
	game.free()
