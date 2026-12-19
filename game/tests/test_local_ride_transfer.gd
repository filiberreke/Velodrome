extends SceneTree

const Storage := preload("res://player_storage.gd")
const Transfer := preload("res://local_ride_transfer.gd")
const Store := preload("res://activity_store.gd")
const Ride := preload("res://atproto_ride.gd")
const FIRST := "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"
const SECOND := "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb"

class Client extends "res://account_sync.gd":
	var online := false
	var accepted := false
	var sent: Array[Dictionary] = []
	var consent := {"mode":"manual"}
	func _request(route: String, data: Variant = null) -> Dictionary:
		if route == "/status":
			return {"paused":false, "account":{"did":FIRST,"handle":"rider.example","auto":true} if online else null,
				"error":"" if online else "Offline", "rideConsent":consent}
		if route == "/change":
			sent.append(data)
			return {"accepted":accepted}
		return {}

class Startup extends "res://player_startup.gd":
	func _download(_url: String, _limit: int) -> PackedByteArray: return PackedByteArray()

func _initialize() -> void:
	run.call_deferred()

func check_dialog_layout(dialog: ConfirmationDialog) -> void:
	var saved_size := root.size
	var saved_scale := root.content_scale_size
	var saved_mode := root.content_scale_mode
	var locale := TranslationServer.get_locale()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for language in ["en", "nl"]:
		TranslationServer.set_locale(language)
		for dimensions in [Vector2i(1280, 720), Vector2i(800, 600), Vector2i(640, 360)]:
			root.size = dimensions
			dialog.open_for_current_account()
			# Exercise the long summary that made the original window grow offscreen.
			dialog.outcome.text = tr("SYNC_LOCAL_RIDES_RESULT") % [8, 0, 0]
			for frame in range(5): await process_frame
			assert(dialog.size.x <= dimensions.x and dialog.size.y <= dimensions.y,
				"Import dialog fits the viewport in %s at %s" % [language, dimensions])
			assert(dialog.position.y >= 0 and dialog.position.y + dialog.size.y <= dimensions.y,
				"Import dialog stays inside the viewport after showing results")
			for button in [dialog.get_cancel_button(), dialog.get_ok_button()]:
				assert(button.get_global_rect().end.y <= dialog.size.y, "Import action buttons remain visible")
	root.size = saved_size
	root.content_scale_size = saved_scale
	root.content_scale_mode = saved_mode
	TranslationServer.set_locale(locale)
	for frame in range(5): await process_frame

func fixture(store: RefCounted, id: String, changes: Dictionary = {}) -> Dictionary:
	var metadata := {"id":id,"kind":"free_ride","started_unix":1797328800,"duration_s":10,
		"power_source":"physical","final":true}
	metadata.merge(changes, true)
	var samples: Array[Dictionary] = [{"time_s":0,"distance_m":0,"power_w":180},
		{"time_s":10,"distance_m":90,"power_w":210}]
	return store.capture(metadata, samples)

func run() -> void:
	assert(not FileAccess.file_exists(Storage.shared_path(Storage.REGISTRY)), "Use isolated XDG_DATA_HOME")
	root.gui_embed_subwindows = true
	var uploads := root.get_node("ActivityUploads")
	var actual := root.get_node("AccountSync")
	actual.wanted = false
	actual.local.set_value("account", "did", FIRST)
	actual.local.set_value("account_handles", FIRST, "rider.example")
	# A service with no account must not erase the cached identity in the chooser.
	var client := Client.new()
	client.uploads = uploads
	client.local.set_value("account", "did", FIRST)
	client.config_path = Storage.shared_path("transfer-test.cfg")
	client.choosing_profile = true
	await client._poll()
	assert(client.did() == FIRST, "Cached DID survives missing service session")
	var startup := Startup.new()
	root.add_child(startup)
	await process_frame
	assert(startup.online_mode.button_pressed and not startup.continue_button.disabled,
		"Cached ATProto player can continue without service or internet")
	assert(startup.local_rides.visible, "Local transfer is available before entering the game")
	startup.free()
	actual.wanted = false
	Storage.clear_selection()

	var source := Store.new()
	source.folder = Storage.profile_root("local", Storage.LEGACY).path_join("activities")
	assert(not fixture(source, "legacy-ride").is_empty())
	assert(not fixture(source, "owned-ride", {"sync_owner":FIRST}).is_empty())
	assert(not fixture(source, "foreign-ride", {"sync_owner":SECOND}).is_empty())
	assert(not fixture(source, "keyboard-ride", {"power_source":"manual"}).is_empty())
	assert(not fixture(source, "unfinished", {"final":false}).is_empty())
	assert(not fixture(source, "missing-samples").is_empty())
	DirAccess.remove_absolute(source.path("missing-samples", "samples"))
	var originals := {}
	for extension in ["json", "fit", "samples"]:
		originals[extension] = FileAccess.get_file_as_bytes(source.path("legacy-ride", extension))
	assert(Transfer.candidates(Storage.LEGACY, FIRST).size() == 2, "Only this player's completed trainer rides qualify")
	var dialog := preload("res://local_ride_transfer_dialog.gd").new()
	dialog.theme = preload("res://menu_theme.gd").create()
	root.add_child(dialog)
	dialog.open_for_current_account()
	assert(dialog.visible and FIRST in dialog.explanation.text and not dialog.get_ok_button().disabled,
		"Transfer preview identifies the destination account and offers the selected local profile")
	await check_dialog_layout(dialog)
	dialog.hide()
	assert(not FileAccess.file_exists(Storage.profile_root("atproto", FIRST).path_join("activities/legacy-ride.json")),
		"Canceling the preview copies nothing")
	dialog.open_for_current_account()
	actual.local.set_value("account", "did", SECOND)
	actual.changed.emit()
	assert(not dialog.visible, "Changing account closes stale transfer confirmation")
	dialog._transfer()
	assert(not FileAccess.file_exists(Storage.profile_root("atproto", FIRST).path_join("activities/legacy-ride.json")),
		"A stale confirmation cannot transfer to the former account")
	dialog.queue_free()
	await process_frame
	actual.local.set_value("account", "did", FIRST)
	var outcome := client.import_local_rides(Storage.LEGACY, FIRST)
	assert(outcome.copied == 2 and outcome.failed == 0)
	assert(Transfer.copy_rides("missing-profile", FIRST).copied == 0, "Unregistered local profiles are excluded")
	for extension in originals:
		assert(FileAccess.get_file_as_bytes(source.path("legacy-ride", extension)) == originals[extension], "Source unchanged")
	assert(Storage.activate("atproto", FIRST))
	uploads.load_player_profile()
	client.choosing_profile = false
	client.active_profile_did = FIRST
	client._select_activity_account()
	client.gameplay = false
	var copied: Dictionary = uploads.store.load_activity("legacy-ride")
	assert(copied.sync_owner == FIRST and copied.private_sync_requested and not uploads.can_upload(copied),
		"Copied ride belongs to DID, is durably requested and cannot upload to Strava")
	for extension in ["fit", "samples"]:
		assert(FileAccess.get_file_as_bytes(uploads.store.path("legacy-ride", extension)) == originals[extension])
	assert(uploads.store.load_activity("foreign-ride").is_empty())
	assert(client.ride_share_state("legacy-ride") == "SYNC_MEASURED_QUEUED")
	assert(Transfer.copy_rides(Storage.LEGACY, FIRST).existing == 2, "Repeated transfer creates no duplicates")
	# Restart before contacting the sidecar: the copied metadata itself is the durable intent.
	client.free()
	client = Client.new()
	client.uploads = uploads
	client.local.set_value("account", "did", FIRST)
	client.config_path = Storage.shared_path("transfer-test.cfg")
	client.active_profile_did = FIRST
	client.gameplay = false
	await client._poll()
	assert(client.did() == FIRST and client.sent.is_empty(), "Offline polling leaves profile and files usable")
	client.online = true
	await client._poll()
	assert(client.sent.size() == 1 and not client.sent[0].automatic, "Reconnection stages explicit transfers despite manual-only consent")
	var pending: Array = client.local.get_value("outbox", FIRST, [])
	assert(pending.size() == 1 and FileAccess.file_exists(client._stage(pending[0].id).path_join("track.fit")),
		"Interrupted IPC preserves staged bytes and the outbox")
	var request_id: String = pending[0].id
	client.free()
	client = Client.new()
	client.uploads = uploads
	client.config_path = Storage.shared_path("transfer-test.cfg")
	assert(client.local.load(client.config_path) == OK)
	client.active_profile_did = FIRST
	client.gameplay = false
	client.online = true
	client.accepted = true
	await client._poll()
	assert(client.sent[0].id == request_id, "Retry after restart uses the same operation ID")
	await client._poll()
	await client._poll()
	assert(client.local.get_value("submitted_rides", FIRST, {}).size() == 2)
	assert(client.local.get_value("outbox", FIRST, []).is_empty(), "Accepted jobs drain the outbox")
	assert(client.sent.size() == 2, "Each transferred ride is submitted once")
	client.status.error = "Offline"
	assert(client.ride_share_state("legacy-ride") == "SYNC_MEASURED_QUEUED", "Offline transport keeps pending rides queued")
	# Continue recording locally under the same cached DID without an internet session.
	actual.active_profile_did = FIRST
	actual.local.set_value("ride_completion_policy", FIRST, "11111111-1111-4111-8111-111111111111")
	var samples: Array[Dictionary] = [{"time_s":0,"distance_m":0,"power_w":180},
		{"time_s":10,"distance_m":90,"power_w":210}]
	assert(uploads.capture({"id":"offline-new","kind":"free_ride","started_unix":1797328900,
		"power_source":"physical","final":true}, samples) == "offline-new")
	var recorded: Dictionary = uploads.store.load_activity("offline-new")
	assert(recorded.sync_owner == FIRST and not recorded.ride_completion_proof.is_empty(), "Offline finish retains owner and new-rides consent")
	client.online = false
	await client._poll()
	assert(client.sent.size() == 2, "An offline finish needs no successful network call")
	client.online = true
	client.consent = {"mode":"new", "token":recorded.ride_completion_proof}
	await client._poll()
	assert(client.sent.size() == 3 and client.sent.back().automatic and client.sent.back().localId == "offline-new",
		"The offline ride synchronizes automatically on reconnection under the saved new-rides consent")
	var imported: Dictionary = uploads.store.load_activity("legacy-ride")
	assert(Storage.activate("atproto", SECOND))
	uploads.load_player_profile()
	client.active_profile_did = SECOND
	client.local.set_value("account", "did", SECOND)
	assert(uploads.store.load_activity("legacy-ride").is_empty(), "Other DID has separate activity storage")
	assert(client.local.get_value("outbox", SECOND, []).is_empty(), "Other DID cannot reuse the first queue")
	assert(client.import_local_rides(Storage.LEGACY, FIRST).failed == 1, "Import rejects a different selected account")
	# A conflicting ID is reported without replacing existing recordings.
	var target := Store.new()
	target.folder = Storage.profile_root("atproto", FIRST).path_join("activities")
	var alternate := Storage.create_local("Second local rider")
	var other := Store.new()
	other.folder = Storage.profile_root("local", alternate).path_join("activities")
	assert(not fixture(other, "legacy-ride", {"started_unix":1797329999}).is_empty())
	assert(other.save_samples("legacy-ride", [{"time_s":0,"power_w":999}]));
	assert(Transfer.copy_rides(alternate, FIRST).failed == 1)
	assert(target.load_activity("legacy-ride").started_unix == imported.started_unix)
	# Resume a copy interrupted before the metadata was published.
	assert(not fixture(other, "interrupted-copy").is_empty())
	assert(DirAccess.copy_absolute(other.path("interrupted-copy", "samples"), target.path("interrupted-copy", "samples")) == OK)
	var resumed := Transfer.copy_rides(alternate, FIRST)
	assert(resumed.copied == 1 and resumed.failed == 1, "A partial copy resumes; the independent collision remains reported")
	assert(target.load_activity("interrupted-copy").private_sync_requested)
	# A previously downloaded copy already represents the same stable ride ID.
	assert(not fixture(other, "already-downloaded").is_empty())
	target.synced_folder = Storage.shared_path("atproto-imports").path_join(FIRST.sha256_text())
	assert(target.save(Ride.decode(Ride.encode(other.load_activity("already-downloaded")))))
	var deduplicated := Transfer.copy_rides(alternate, FIRST)
	assert(deduplicated.copied == 0 and deduplicated.existing == 2 and deduplicated.failed == 1)
	assert(not FileAccess.file_exists(target.path("already-downloaded")), "Cloud download and original do not become duplicate activities")
	client.free()
	actual.active_profile_did = ""
	Storage.clear_selection()
	print("PASS local ride transfer, offline profile, restart, retry and account isolation")
	quit()
