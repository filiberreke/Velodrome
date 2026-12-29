extends SceneTree
## Login screen: an ATProto permission that is no longer valid shows before the game opens.
const ACCOUNT := "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"

class Client extends "res://account_sync.gd":
	var answer := {"authorization":"needed"}
	var asked := 0
	func _process(_delta: float) -> void: pass
	func _request(route: String, _data: Variant = null) -> Dictionary:
		await get_tree().process_frame
		match route:
			"/status": return {"paused":true, "account":{"did":ACCOUNT, "handle":"tim.example", "auto":true},
				"reauthorizing":status.get("test_browser", false)}
			"/authorization":
				asked += 1
				return answer
		return {}

class Chooser extends "res://player_startup.gd":
	func _download(_url: String, _limit: int) -> PackedByteArray:
		await get_tree().process_frame
		return PackedByteArray()

var failures := 0
var client: Client

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

func poll() -> void:
	client._poll()
	for i in 6: await process_frame

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var storage := preload("res://player_storage.gd")
	var original: String = storage.original_root
	storage.original_root = original.path_join("permission-test-" + Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(storage.original_root)
	var real := root.get_node("AccountSync")
	root.remove_child(real)
	client = Client.new()
	client.name = "AccountSync"
	client.config_path = storage.shared_path("test.cfg")
	root.add_child(client)
	client.local = ConfigFile.new()
	client.local.set_value("account", "did", ACCOUNT)
	client.local.set_value("account_handles", ACCOUNT, "tim.example")
	client.platform_available = true
	client.port = 1
	var chooser := Chooser.new()
	root.add_child(chooser)
	chooser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 4: await process_frame
	check(not chooser.permission_box.visible, "Nothing to report before the check")
	await poll()
	check(client.asked == 1 and client.permission_needed(), "The login screen checks the permission by itself")
	check(chooser.permission_box.is_visible_in_tree(), "The player sees it before logging in")
	check(not chooser.continue_button.disabled and not chooser.reauthorize.disabled, "Playing and renewing both stay possible")
	for locale in ["en", "nl"]:
		TranslationServer.set_locale(locale)
		for i in 4: await process_frame
		var text: Label = chooser.permission_box.find_children("*", "Label", true, false)[0]
		check(tr("PLAYER_REAUTHENTICATE") in tr(text.text), "The text names the button: " + locale)
		var area := chooser.panel.get_global_rect()
		check(area.position.y >= 0.0 and area.end.y <= 1080.0, "It fits on the screen: " + locale)
		if OS.has_environment("PERMISSION_SHOT"):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_environment("PERMISSION_SHOT") + locale + ".png")
	await poll()
	check(client.asked == 1, "It does not ask again every two seconds")
	chooser._switch_account(true)
	check(not chooser.permission_box.visible, "Not while signing in as someone else")
	chooser._switch_account(false)
	# Renewing: the browser is open, then the permission is valid again.
	client.status["reauthorizing"] = true
	client.status["test_browser"] = true
	client._check_permission()
	chooser._refresh()
	check(not chooser.permission_box.visible, "The browser notice takes over")
	client.status["test_browser"] = false
	client.answer = {"authorization":"ready"}
	await poll()
	await poll()
	check(client.asked == 2 and client.permission == "ready" and not chooser.permission_box.visible, "Renewed: the notice is gone")
	# Offline, or an older sync service.
	for answer in [{"authorization":"unknown"}, {"error":"InvalidRequest"}, {}]:
		client.permission_account = ""
		client.answer = answer
		await poll()
		check(not client.permission_needed() and not chooser.permission_box.visible, "No false alarm: " + str(answer))
	# Logging in before the answer is back.
	client.permission_account = ACCOUNT
	client.permission = "needed"
	chooser.permission_seen = false
	chooser._continue()
	var deadline := Time.get_ticks_msec() + 60000
	while chooser.opening_game and Time.get_ticks_msec() < deadline: await process_frame
	check(not chooser.opening_game and chooser.permission_box.visible and storage.selection.is_empty(), "A quick player still sees it once")
	client.permission_account = ""
	chooser.local_mode.button_pressed = true
	chooser._mode_changed()
	check(not chooser.permission_box.visible, "A local player has no permission to renew")
	chooser.free()
	client.port = 0
	DirAccess.remove_absolute(client.config_path)
	storage.original_root = original
	print("LOGIN_PERMISSION failures=", failures)
	quit(1 if failures else 0)
