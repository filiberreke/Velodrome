extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run_test")

func check(condition: bool, message: String) -> void:
	if condition: return
	failures += 1
	push_error(message)

func run_test() -> void:
	var game = preload("res://tests/arena_roof_test_game.gd").new()
	root.add_child(game)
	await process_frame
	var settings := game.get_node("GameSettings")
	var client := root.get_node("AccountSync")
	var uploads := root.get_node("ActivityUploads")
	var cloud: Button = game.setup_panel.find_child("AccountCloudStatus", true, false)
	check(cloud != null and cloud.focus_mode == Control.FOCUS_ALL, "Cloud icon is in menu navigation")
	cloud.pressed.emit()
	check(settings.panel_root.visible and settings.appearance_tabs.get_current_tab_control() == settings.sync_page,
		"Cloud opens Account & sync directly under Settings")
	client.status["languageConflict"] = {"local": "nl", "space": "en", "version": "test-version"}
	var account_page: Control = settings.sync_page
	account_page._show_conflict()
	check(account_page.conflict_dialog.visible and account_page.conflict_dialog.dialog_text.contains("Nederlands")
		and account_page.conflict_dialog.dialog_text.contains("English"), "Conflict popup shows both language versions")
	account_page.conflict_dialog.hide()
	client.status.erase("languageConflict")
	if client.platform_available:
		for i in range(120):
			if client.port > 0 and not client.status.is_empty(): break
			await create_timer(0.05).timeout
		check(client.port > 0 and not client.status.is_empty(), "Godot launched the real sidecar and authenticated over loopback")
		game._set_menu_visible(false)
		await process_frame
		await create_timer(0.3).timeout
		var state: Dictionary = await client._request("/status")
		check(state.get("paused", false), "Sidecar pauses outside menus")
		client.wanted = false
	client.set_gameplay(true)
	await create_timer(0.1).timeout
	var fixture := ProjectSettings.globalize_path("res://").path_join("../docs/atproto/examples/blobs")
	var fit := FileAccess.get_file_as_bytes(fixture.path_join("track.fit"))
	var samples := FileAccess.get_file_as_bytes(fixture.path_join("track.samples"))
	check(not fit.is_empty() and not samples.is_empty(), "Synthetic fixture files are available")
	client.local.set_value("account", "did", "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa")
	client._select_activity_account()
	client._import_activity({"ride": {"startedAt": "2026-12-03T10:00:00Z", "endedAt": "2026-12-03T10:00:01Z",
		"durationMs": 1000, "distanceMm": 8350}, "fit": Marshalls.raw_to_base64(fit),
		"samples": Marshalls.raw_to_base64(samples)})
	var id: String = client._activity_id()
	var entry: Dictionary = uploads.store.load_activity(id)
	check(not entry.is_empty() and not uploads.can_upload(entry) and entry.status == "unavailable",
		"Imported ride cannot enter the Strava queue")
	check(uploads.store.all().any(func(row: Dictionary): return row.id == id), "Imported ride is listed in the activity archive")
	check(FileAccess.get_file_as_bytes(uploads.store.path(id, "fit")) == fit, "FIT bytes preserved")
	check(FileAccess.get_file_as_bytes(uploads.store.path(id, "samples")) == samples, "Original samples preserved")
	client.local.set_value("account", "did", "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb")
	client._select_activity_account()
	check(uploads.store.load_activity(id).is_empty(), "Other account cannot see the previous import")
	client.local.set_value("account", "did", "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa")
	client._select_activity_account()
	client._remove_activity()
	check(uploads.store.load_activity(id).is_empty(), "Tombstone removes the local imported ride")
	var ride := preload("res://atproto_ride.gd").encode({
		"id":"test-live-private-race","kind":"race","race_mode":0,"started_unix":1797328800,
		"ended_unix":1797328923,"duration_s":123,"distance_m":2050,"participants":8,"result":{"rank":3},
		"result_final":true,"venue_id":"gent","geometry_version":1,"lap_length_m":500.0/3.0})
	var source: String = client._received().path_join(ride.id)
	check(uploads.store._write_payload(source.path_join("track.fit"),fit),"Stage downloaded measured FIT")
	check(uploads.store._write_payload(source.path_join("track.samples"),samples),"Stage downloaded measured samples")
	check(uploads.store._write_payload(source.path_join("ride.json"),JSON.stringify(ride).to_utf8_buffer()),"Stage downloaded measured metadata")
	client._import_measured()
	client._import_measured()
	var measured_id := "atproto-" + str(ride.id)
	var measured: Dictionary = uploads.store.load_activity(measured_id)
	check(not measured.is_empty() and measured.venue_id == "gent" and measured.result.rank == 3 and measured.participants == 8,
		"Imported measured race retains venue and placing")
	check(not uploads.can_upload(measured),"Private ride import cannot enter the Strava queue")
	check(uploads.store.all().filter(func(row: Dictionary): return row.id == measured_id).size() == 1,
		"Repeated import creates one archived ride")
	check(FileAccess.get_file_as_bytes(uploads.store.path(measured_id,"fit")) == fit,"Keep measured FIT unchanged")
	check(FileAccess.get_file_as_bytes(uploads.store.path(measured_id,"samples")) == samples,"Keep measured samples unchanged")
	client.local.set_value("account","did","did:plc:bbbbbbbbbbbbbbbbbbbbbbbb")
	client._select_activity_account()
	check(uploads.store.load_activity(measured_id).is_empty(),"Sign-in change hides measured imports")
	if failures == 0: print("PASS Account & sync")
	game.free()
	quit(1 if failures else 0)
