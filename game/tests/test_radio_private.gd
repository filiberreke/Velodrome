extends SceneTree
const Manager := preload("res://radio_manager.gd")
const State := preload("res://radio_private_state.gd")
const Storage := preload("res://player_storage.gd")
const DID := "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"
const OTHER := "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb"
const MEDIA_ID := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const FEED_URL := "https://example.test/podcast.xml"
var failures := 0
class FakeSync extends Node:
	var account := DID
	var status := {"account": {"did": DID}, "paused": false, "mediaReady": true, "mediaAuthorized": true}
	var port := 1
	var gameplay := false
	var choosing_profile := false
	var accepted := false
	var reject_id := ""
	var sent: Array[Dictionary] = []
	func did() -> String: return account
	func action(route: String, data: Dictionary) -> Dictionary:
		if route != "/media-event": return {}
		sent.append(data.event.duplicate(true))
		if data.event.id == reject_id: return {"error": "InvalidMedia"}
		return {"accepted": accepted}
func _initialize() -> void: call_deferred("run_test")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func remote_change(remote, kind: String, fields: Dictionary, timestamp: int) -> void:
	check(remote.record(State.change(kind, fields), timestamp), "Valid remote " + kind)
func run_test() -> void:
	var dir := ProjectSettings.globalize_path("user://media-integration-test-" + str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(dir)
	var cfg := ConfigFile.new()
	cfg.set_value("radio", "volume", 0.6)
	cfg.set_value("radio", "continuous", true)
	cfg.set_value("radio", "feeds", [FEED_URL])
	cfg.set_value("radio", "favourites", {MEDIA_ID: true})
	cfg.set_value("radio", "progress", {MEDIA_ID: {"position": 30.0,"duration": 120.0,"completed": false,"updated_at": 10.0}})
	cfg.save(dir.path_join("state.cfg"))
	var radio := Manager.new()
	radio.storage_root = dir
	radio.media_did = DID
	root.add_child(radio)
	radio.set_process(false)
	check(radio.private_state.outbox.size() == 5, "Migrate pre-existing profile-local settings and progress exactly once")
	check(radio.private_state.events["progress:" + MEDIA_ID].changedAtMs == 10000, "Migration keeps real progress timestamp")
	check(radio.private_state.events["volume"].changedAtMs == 0, "Legacy settings never override newer cloud preferences")
	var remote := State.new()
	remote.configure(DID,{})
	remote_change(remote,"progress",{"mediaId": MEDIA_ID,"positionMs": 120000,"durationMs": 120000,"completed": true},20000)
	remote_change(remote,"favourite",{"mediaId": MEDIA_ID,"enabled": false},20000)
	remote_change(remote,"feed",{"url": FEED_URL,"enabled": false},20000)
	remote_change(remote,"volume",{"permille": 250},20000)
	remote_change(remote,"continuous",{"enabled": false},20000)
	radio._apply_private({"did": OTHER,"events": remote.events.values()})
	check(radio.favourites.has(MEDIA_ID), "Reject another account's snapshot")
	radio._apply_private({"did": DID,"events": remote.events.values()})
	check(radio.progress[MEDIA_ID].completed and radio.progress[MEDIA_ID].position == 120.0, "Remote listened episode applied")
	check(not radio.favourites.has(MEDIA_ID) and not radio.feeds.has(FEED_URL), "Remote removals applied")
	check(radio.media_feed_dirty, "Remote feed edits mark the hidden radio library for refresh")
	check(is_equal_approx(radio.volume,0.25) and not radio.continuous, "Remote settings applied")
	check(radio.private_state.outbox.is_empty(), "Obsolete legacy outbox discarded")
	# Local changes after observing the cloud state become newer events.
	radio.toggle_favourite({"id": MEDIA_ID})
	radio.set_volume(0.7)
	radio.set_continuous(true)
	check(radio.private_state.outbox.size() == 3, "Local mutations queued durably")
	var queued: Dictionary = radio.private_state.outbox["volume"]
	radio.set_volume(0.8)
	radio.private_state.acknowledge(queued)
	check(radio.private_state.outbox.has("volume"), "Old acknowledgement cannot drop newer edit")
	radio.queue_free()
	await process_frame
	var reopened := Manager.new()
	reopened.storage_root = dir
	reopened.media_did = DID
	root.add_child(reopened)
	reopened.set_process(false)
	check(reopened.private_state.outbox.size() == 3 and reopened.favourites.has(MEDIA_ID) and is_equal_approx(reopened.volume,0.8), "Outbox and remote state survive restart")
	var mock := FakeSync.new()
	root.add_child(mock)
	reopened.sync_client = mock
	var old_selection := Storage.selection
	Storage.selection = "atproto"
	mock.gameplay = true
	await reopened._poll_private()
	check(mock.sent.is_empty(), "No IPC while riding")
	mock.gameplay = false
	mock.account = OTHER
	await reopened._poll_private()
	check(mock.sent.is_empty(), "No IPC under another DID")
	mock.account = DID
	await reopened._poll_private()
	check(mock.sent.size() == 1 and reopened.private_state.outbox.size() == 3, "Failed stage keeps local outbox")
	mock.accepted = true
	mock.reject_id = reopened.private_state.outbox["favourite:" + MEDIA_ID].id
	await reopened._poll_private()
	check(reopened.private_state.outbox.size() == 1, "Invalid event stays local without blocking valid events")
	reopened.toggle_favourite({"id": MEDIA_ID})
	await reopened._poll_private()
	check(reopened.private_state.outbox.is_empty(), "Durable sidecar acknowledgement clears only submitted events and replacement can be sent")
	# Independent known hash from SHA-256(UTF-8("show:she rides")); the web
	# player must use this show key, not the episode hash or feed URL.
	const SHOW_ID := "0eb5117fb475930100ca1c0ef0af845a3ef8b9bbb26dffe1aca6d425ef1f07d6"
	check(Manager.show_id("  She Rides  ") == SHOW_ID, "Stable case-insensitive show identity")
	check(SHOW_ID != MEDIA_ID, "Show favourite independent of episode progress")
	remote_change(remote,"favourite",{"mediaId": SHOW_ID,"enabled": true},30000)
	reopened._apply_private({"did": DID,"events": remote.events.values()})
	check(reopened.favourite_show("She Rides") and not reopened.private_state.outbox.has("favourite:" + SHOW_ID), "Remote show favourite applied without echo")
	reopened.toggle_show_favourite("SHE RIDES")
	check(not reopened.favourite_show("She Rides") and not reopened.private_state.outbox["favourite:" + SHOW_ID].change.enabled, "Unfollow emits explicit removal for matching show key")
	await reopened._poll_private()
	check(mock.sent.back().change.mediaId == SHOW_ID and not mock.sent.back().change.enabled, "Send show removal through private media IPC")
	reopened.toggle_show_favourite("She Rides")
	await reopened._poll_private()
	check(mock.sent.back().change.mediaId == SHOW_ID and mock.sent.back().change.enabled, "Send show favourite through private media IPC")
	Storage.selection = old_selection
	reopened.queue_free()
	mock.queue_free()
	await process_frame
	var local := Manager.new()
	local.storage_root = dir + "-local"
	root.add_child(local)
	local.set_volume(0.3)
	check(local.private_state.outbox.is_empty(), "Local players never create private cloud events")
	local.queue_free()
	await process_frame
	print("RADIO_PRIVATE failures=",failures)
	quit(1 if failures else 0)
