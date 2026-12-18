extends SceneTree

const FIRST := "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"
const SECOND := "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb"

class Chooser extends "res://player_startup.gd":
	var response := {}

	func _download(url: String, _limit: int) -> PackedByteArray:
		var snapshot := response.duplicate()
		await get_tree().process_frame
		if url.begins_with("https://cdn.bsky.app/"):
			var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
			image.fill(Color.BLUE)
			return image.save_png_to_buffer()
		return JSON.stringify(snapshot).to_utf8_buffer()

var failed := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func run() -> void:
	var sync_client := root.get_node("AccountSync")
	var storage := preload("res://player_storage.gd")
	var original := storage.original_root
	storage.original_root = original.path_join("identity-test-" + Crypto.new().generate_random_bytes(8).hex_encode())
	DirAccess.make_dir_recursive_absolute(storage.original_root)
	sync_client.config_path = storage.shared_path("test.cfg")
	sync_client.local = ConfigFile.new()
	sync_client.platform_available = false
	sync_client.local.set_value("account", "did", FIRST)
	var chooser := Chooser.new()
	chooser.response = {"did":FIRST, "handle":"alice.test", "avatar":"https://cdn.bsky.app/fixture"}
	root.add_child(chooser)
	check(chooser.online_mode.button_pressed, "Offer the connected account on upgrade")
	check(chooser.reauthorize.visible, "Remembered account offers explicit OAuth renewal")
	check(not chooser.progress.visible, "Missing service does not show endless progress")
	sync_client.platform_available = true
	chooser._refresh()
	check(chooser.progress.visible and chooser.loading_label.text == "PLAYER_SERVICE_START", "Show service startup")
	var position_before: float = chooser.progress.distance
	chooser.progress._process(0.1)
	check(chooser.progress.distance > position_before, "The rider moves while the service starts")
	check(not chooser.continue_button.disabled, "Allow offline play while the service starts")
	sync_client.status.error = "ServiceUnavailable"
	chooser._refresh()
	check(chooser.loading_label.text == "PLAYER_SERVICE_RETRY", "Show retry after failed startup")
	sync_client.status.clear()
	sync_client.port = 1
	chooser._refresh()
	check(not chooser.progress.visible and not chooser.progress.is_processing(), "Stop the rider when ready")
	check(not chooser.reauthorize.disabled, "Renewal available from profile selection even while sync is paused")
	sync_client.status["reauthorizing"] = true
	chooser._refresh()
	check(chooser.reauthorize.disabled and chooser.continue_button.disabled, "Wait for browser consent without changing player")
	check(chooser.progress.visible, "Show progress while awaiting browser consent")
	sync_client.platform_available = false
	sync_client.status.erase("reauthorizing")
	sync_client.port = 0
	for i in 4: await process_frame
	check(chooser.account_label.text == "@alice.test", "Public handle without display name or sidecar status")
	check(chooser.avatar.texture != chooser.fallback_avatar, "Public avatar loaded")
	sync_client.status.account = {"did":FIRST, "handle":"alice-updated.test"}
	sync_client.changed.emit()
	check(chooser.account_label.text == "@alice-updated.test", "Use the handle from a delayed service response")
	sync_client.status.clear()
	chooser.response = {"did":FIRST, "displayName":"Alice"}
	chooser._load_public_profile(FIRST)
	sync_client.local.set_value("account", "did", SECOND)
	chooser.response = {"did":SECOND, "displayName":"Bob", "handle":"bob.test", "avatar":"https://cdn.bsky.app/fixture"}
	sync_client.changed.emit()
	check(chooser.avatar.texture == chooser.fallback_avatar, "Clear previous avatar immediately")
	for i in 4: await process_frame
	check(chooser.account_label.text == "Bob" and chooser.account_handle.text == "@bob.test", "Ignore stale profile response")
	chooser.free()
	var player := storage.create_local("Noor")
	check(storage.remember_player("local", player), "Save local selection")
	chooser = Chooser.new()
	root.add_child(chooser)
	check(chooser.local_mode.button_pressed and chooser.names.get_selected_metadata() == player, "Remember local player despite a linked account")
	chooser.free()
	check(storage.remember_player("atproto", SECOND), "Save ATProto selection")
	sync_client.local.clear()
	check(sync_client.local.load(sync_client.config_path) == OK, "Reload saved identity")
	chooser = Chooser.new()
	root.add_child(chooser)
	check(chooser.online_mode.button_pressed and sync_client.choosing_profile and sync_client.gameplay, "Offer ATProto with sync paused")
	check(chooser.account_label.text == "Bob" and chooser.avatar.texture != chooser.fallback_avatar, "Show saved identity immediately")
	for i in 3: await process_frame
	check(chooser.account_label.text == "Bob", "Keep saved name when lookup fails")
	chooser.free()
	sync_client.local.set_value("account", "did", "")
	chooser = Chooser.new()
	root.add_child(chooser)
	check(chooser.local_mode.button_pressed and chooser.names.get_selected_metadata() == player, "Recover last local player after sign-out")
	check(not chooser.reauthorize.visible, "No renewal control when no ATProto account is remembered")
	chooser.free()
	DirAccess.remove_absolute(storage.shared_path(storage.REGISTRY))
	for id in [FIRST, SECOND]:
		var folder := storage.profile_root("atproto", id)
		DirAccess.remove_absolute(folder.path_join("account-avatar.png"))
		DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(storage.shared_path("players"))
	DirAccess.remove_absolute(sync_client.config_path)
	DirAccess.remove_absolute(storage.original_root)
	storage.original_root = original
	if not failed: print("PASS ATProto profile identity")
	quit(1 if failed else 0)
