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
	await process_frame
	check(settings.panel_root.visible and settings.appearance_tabs.get_current_tab_control() == settings.sync_page,
		"Cloud opens Account & sync directly under Settings")
	var account_page: Control = settings.sync_page
	var original_state: Dictionary = client.status.duplicate()
	var original_port: int = client.port
	var original_gameplay: bool = client.gameplay
	client.port = 1
	client.gameplay = false
	client.status["account"] = null
	account_page.refresh()
	check(account_page.handle.visible and account_page.sign_in.visible and not account_page.sign_out.visible,
		"Signed-out accounts show the handle and browser sign-in")
	account_page.handle.grab_focus()
	client.status["account"] = {"did":"did:plc:aaaaaaaaaaaaaaaaaaaaaaaa","handle":"rider.example","auto":true}
	account_page.refresh()
	check(not account_page.handle.visible and not account_page.sign_in.visible and account_page.sign_out.visible,
		"Signed-in accounts show only the sign-out control")
	check(account_page.auto_rides.visible and account_page.auto_rides.button_pressed, "Trainer ride autosync is on by default")
	check(account_page.sign_out.has_focus(), "Focus moves from the hidden handle to sign-out")
	client.status["account"] = null
	account_page.refresh()
	check(account_page.handle.has_focus() and account_page.sign_in.visible and not account_page.sign_out.visible,
		"Signing out returns focus to the handle and hides sign-out")
	client.status = original_state
	client.port = original_port
	client.gameplay = original_gameplay
	account_page.refresh()
	client.status["languageConflict"] = {"local": "nl", "space": "en", "version": "test-version"}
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
		"result_final":true,"power_source":"physical","venue_id":"gent","geometry_version":1,"lap_length_m":500.0/3.0})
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
	var actor := "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"
	client.local.set_value("account", "did", actor)
	client._select_activity_account()
	client._set_initial_ride_account(actor)
	var training: Array[Dictionary] = [
		{"time_s":0,"distance_m":0,"power_w":190,"power_virtual":true},
		{"time_s":10,"distance_m":90,"power_w":210,"power_virtual":true}]
	var virtual := {"id":"beta-trainer-ride","kind":"free_ride","started_unix":1797328800,
		"duration_s":10,"distance_m":90,"power_source":"manual","trainer_virtual":true}
	var local_ride: String = uploads.capture(virtual, training)
	DirAccess.remove_absolute(uploads.store.path(local_ride, "fit"))
	client.status = {"account":{"did":actor,"handle":"rider.example","auto":true}, "autoRides":false}
	client._queue_next_automatic_ride()
	check(client.ride_share_state(local_ride).is_empty(), "Unchecked autosync leaves the local trainer ride alone")
	client.status.autoRides = true
	client._queue_next_automatic_ride()
	var outbox: Array = client.local.get_value("outbox", actor, [])
	var key := preload("res://atproto_ride.gd").ride_id(local_ride)
	check(outbox.size() == 1 and outbox[0].automatic and outbox[0].rideId == key,
		"Autosync queues a legacy virtual trainer ride with its stable ID")
	check(FileAccess.file_exists(uploads.store.path(local_ride, "fit")), "Missing FIT is rebuilt from the original samples")
	var performance: Control = game.setup_panel.performance_page
	var icon := Label.new()
	performance._update_ride_sync_icon(local_ride, icon)
	check(icon.text == "↻" and icon.get_theme_color("font_color") == Color("#1867b5"), "Queued ride shows a blue icon")
	client.status["rideFailures"] = [key]
	performance._update_ride_sync_icon(local_ride, icon)
	check(icon.text == "!" and icon.get_theme_color("font_color") == Color("#bd2e2e"), "Failed ride shows a red icon")
	client.status.autoRides = false
	check(client.queue_ride(local_ride) and not client.local.get_value("outbox", actor, [])[0].automatic,
		"Explicit retry can push a queued ride with autosync turned off")
	var receipt: String = client._received().path_join(key).path_join("ride.json")
	check(uploads.store._write_payload(receipt, "{}".to_utf8_buffer()), "A private receipt is available")
	performance._update_ride_sync_icon(local_ride, icon)
	check(icon.text == "✓" and icon.get_theme_color("font_color") == Color("#16804c"), "Confirmed ride shows a green icon")
	icon.free()
	client.local.set_value("account", "did", "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb")
	client.status = {"account":{"did":client.did(),"handle":"second.example","auto":true}}
	client._select_activity_account()
	client._queue_next_automatic_ride()
	check(client.local.get_value("outbox", client.did(), []).is_empty(), "A second account cannot autosync the first account's rides")
	if failures == 0: print("PASS Account & sync")
	game.free()
	quit(1 if failures else 0)
