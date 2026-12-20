extends SceneTree

const Ride := preload("res://atproto_ride.gd")
const Configuration := preload("res://atproto_configuration.gd")
const Catalog := preload("res://omnium/omnium_catalog.gd")
const Manager := preload("res://omnium/omnium_manager.gd")
const Venues := preload("res://venues/venue_catalog.gd")
const Storage := preload("res://player_storage.gd")

class TestClient extends "res://account_sync.gd":
	var tournaments: Array = []
	var accepting := true
	var sent: Array[Dictionary] = []
	var pause_messages: Array[bool] = []
	func _omnium_candidates() -> Array:
		return tournaments
	func _request(route: String, data: Variant = null) -> Dictionary:
		if route == "/status": return status.duplicate(true)
		if route == "/change":
			if accepting: sent.append(data.duplicate(true))
			return {"accepted":accepting}
		if route == "/pause":
			pause_messages.append(bool(data.paused))
			return {"accepted":true}
		return {}

var failures := 0

func _initialize() -> void:
	call_deferred("run_test")

func check(condition: bool, message: String) -> void:
	if condition: return
	failures += 1
	push_error(message)

func run_test() -> void:
	var now := int(Time.get_unix_time_from_system())
	var catalog := Catalog.new()
	check(catalog.load_catalog(), "The real rider catalog loads")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var player := {"id":"player","name":"Testrenner","profile":0,"is_player":true,"country":"belgium"}
	var riders := catalog.generate(player,8,"women",rng)
	check(riders.size() == 8, "Omnium has the chosen startlist")
	riders[1].jersey.skin_color = "#885335"
	var manager := Manager.new()
	manager.store.folder = "user://atproto-native-test/first"
	manager.store.save_state(manager.state)
	check(manager.create(riders,"short",85,now,"gent"), "Create a real tournament state")
	var attempt := manager.begin_attempt(now)
	var order := riders.map(func(rider): return rider.id)
	var finish := {}
	var reserves := {}
	for i in range(order.size()):
		finish[order[i]] = 155.012 + i
		if i > 0: reserves[order[i]] = {"reserve":0.654,"timestamp":now+155,"wprime_j":12500.027,"capacity_j":19000.125}
	var result := {"discipline":"scratch","attempt_id":attempt.id,"order":order,"finish_times":finish,
		"lap_credits":{"player":1},"activity_id":"test-local-race"}
	result.merge(Venues.metadata("gent"))
	check(manager.finish_attempt(attempt.id,result,reserves,now+155), "Commit scratch round")
	var ride_entry := {"id":"test-local-race","kind":"race","race_mode":0,"result_final":true,"final":true,
		"power_source":"physical","title":"ATProto test, Gent","started_unix":now,"ended_unix":now+155.012,"duration_s":155.012,
		"distance_m":2345.678,"participants":8,"result":{"rank":1,"lap_credit":1,"finish_seconds":155.012},
		"omnium_id":manager.state.active.id,"attempt_id":attempt.id,"format":"short","difficulty":85,
		"analysis_references":{"weight_kg":72.5,"ftp_w":250,"hr_max_bpm":190}}
	ride_entry.merge(Venues.metadata("gent"))
	check(Ride.eligible(ride_entry),"A finalized measured race is eligible")
	for source in ["manual","mixed","unknown"]:
		var other := ride_entry.duplicate()
		other.power_source = source
		check(not Ride.eligible(other),"Legacy keyboard or unclassified power is excluded")
	var virtual := ride_entry.duplicate()
	virtual.power_source = "manual"
	virtual.trainer_virtual = true
	check(Ride.eligible(virtual),"Legacy virtual trainer rides are eligible")
	var encoded_virtual := Ride.encode(virtual)
	var received_virtual := Ride.decode(encoded_virtual)
	check(encoded_virtual.powerProvenance == "simulated" and encoded_virtual.controlMode == "trainer"
		and received_virtual.trainer_virtual and received_virtual.power_source == "manual",
		"Private records retain virtual provenance without changing trainer eligibility")
	var encoded := Ride.encode(ride_entry)
	encoded.race.omniumStanding = Ride.omnium_race_standing(manager.state.active,ride_entry)
	check(encoded.race.omniumStanding == {"rank":1,"points":40,"participants":8,"completedEvents":1},
		"The race contains the player's omnium standing after this event")
	var snapshot := Ride.omnium_snapshot(manager.state.active,{attempt.id:encoded.id})
	var received := Ride.decode(encoded)
	check(str(encoded.endedAt).ends_with(".012Z"),"Keep millisecond precision for absolute times")
	check(received.venue_id == "gent" and received.result.rank == 1 and received.participants == 8,"Race result and track round trip")
	check(is_equal_approx(received.distance_m,2345.678) and is_equal_approx(received.duration_s,155.012),"Integer scaling retains precision")
	var replica := Manager.new()
	replica.store.folder = "user://atproto-native-test/replica"
	var restored := Ride.restore_omnium(snapshot)
	check(restored.riders[1].jersey.skin_color == "#885335", "Skin colour survives portable Omnium snapshot")
	check(replica.resume_synced(restored,now+180),"Resume downloaded Omnium state")
	check(replica.deadline() == manager.deadline(),"Original deadline is preserved")
	check(replica.state.active.riders[1].name == riders[1].name and is_equal_approx(replica.state.active.riders[1].cp_factor,
		roundf(riders[1].cp_factor * 1000)/1000.0),"Snapshot keeps the opponent's historical identity and performance")
	check(is_equal_approx(replica.recovered_energy(now+180)[order[1]],manager.recovered_energy(now+180)[order[1]]),"Energy recovery continues on the other installation")
	check(replica.begin_attempt(now+181).get("discipline") == "tempo","The second installation starts the next event")
	check(not replica.resume_synced(restored,now+181),"Refuse replacing an in-progress attempt")
	var cfg := Configuration.load_file(Configuration.DISPLAY)
	cfg.set_value("display","render_scale",0.73)
	cfg.set_value("hardware","local_token","must-stay-local")
	cfg.save(preload("res://config_paths.gd").user_path(Configuration.DISPLAY))
	check(Configuration.apply("settings:presentation",{"alwaysShowIntro":true}),"Apply a portable setting")
	var updated := Configuration.load_file(Configuration.DISPLAY)
	check(updated.get_value("display","render_scale") == 0.73 and updated.get_value("hardware","local_token") == "must-stay-local",
		"Applying portable settings preserves unrelated device settings")
	check(Configuration.apply("settings:riderAppearance", {"outfitId":"belgium","helmetId":"white","visorId":"donker"}),
		"Apply built-in appearance to the v0.5 avatar")
	check(Configuration.apply("settings:riderProfile", {"displayName":"Gesynchroniseerde renner"}),
		"Apply the name without replacing appearance")
	var portable := Configuration.snapshot()
	check(portable["settings:riderProfile"].displayName == "Gesynchroniseerde renner"
		and portable["settings:riderAppearance"].outfitId == "belgium"
		and portable["settings:riderAppearance"].helmetId == "white",
		"The v0.5 avatar supplies the synced name and built-in appearance codes")
	check(Configuration.apply("settings:riderAppearance", {"outfitId":"default","helmetId":"configured","visorId":"configured"}),
		"Apply an explicit return to default outfit colours")
	check(Configuration.snapshot()["settings:riderAppearance"].outfitId == "default",
		"The default outfit stays explicit when synchronized back")
	check(not JSON.stringify(portable).contains("must-stay-local"),"Device credentials are excluded from the snapshot")
	await test_automatic_sync(manager.state.active, ride_entry)
	var output := OS.get_environment("VELODROME_TEST_PORTABLE_MANIFEST")
	if not output.is_empty():
		var file := FileAccess.open(output,FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify({"ride":encoded,"omnium":snapshot,"configuration":portable}))
			file.close()
		else: check(false,"Write integration test manifest")
	if failures == 0: print("PASS measured ride, portable configuration and Omnium continuation")
	quit(1 if failures else 0)

func test_automatic_sync(tournament: Dictionary, ride_entry: Dictionary) -> void:
	var client := TestClient.new()
	client.uploads = root.get_node("ActivityUploads")
	var original_store = client.uploads.store
	client.uploads.store = preload("res://activity_store.gd").new()
	client.uploads.store.folder = "user://automatic-sync-" + str(tournament.id)
	client.config_path = "user://automatic-sync-test.cfg"
	var account := "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"
	client.local.set_value("account", "did", account)
	client._set_initial_ride_account(account)
	var selection := Storage.selection
	Storage.selection = "atproto"
	check(client.configuration_enabled() and client.catalog_enabled(), "Sign-in enables personal data sync by default")
	client.local.set_value("configuration_enabled", account, false)
	client.local.set_value("catalog_enabled", account, false)
	check(client.configuration_enabled() and client.catalog_enabled(), "Old opt-in flags no longer block personal sync")
	var outfit := portable_outfit("belgium", "white", "donker")
	client.status = {"paused":false, "spaceReady":false, "syncing":false,
		"account":{"did":account,"auto":true},
		"configuration":{"settings:riderAppearance":{"value":outfit,"basis":["cloud-outfit"]}}}
	check(client.ride_consent().mode == "all", "A signed-in account needs no ride consent prompt")
	client._sync_configuration(account, [])
	check(client.local.get_value("outbox", account, []).is_empty(), "Wait for cloud data before publishing local defaults")
	client.status.spaceReady = true
	client.status.syncing = true
	client._sync_configuration(account, [])
	check(client.local.get_value("outbox", account, []).is_empty(), "Do not publish during the initial cloud pull")
	client.status.syncing = false
	client.status.error = "Offline"
	client._sync_configuration(account, [])
	check(client.local.get_value("outbox", account, []).is_empty(), "A failed pull cannot publish local defaults")
	client.status.error = ""
	client._sync_configuration(account, [])
	check(Configuration.snapshot()["settings:riderAppearance"] == outfit,
		"A second laptop downloads the cloud outfit before considering a local upload")
	var pending: Array = client.local.get_value("outbox", account, [])
	check(not pending.any(func(row): return row.get("configuration", {}).get("$type") == outfit["$type"]),
		"First sync does not push the second laptop's old outfit")
	client.local.set_value("outbox", account, [])
	check(Configuration.apply("settings:riderAppearance", portable_outfit("default", "configured", "configured")),
		"Change the outfit after downloading the cloud profile")
	client._sync_configuration(account, [])
	pending = client.local.get_value("outbox", account, [])
	check(pending.any(func(row): return row.get("configuration", {}).get("outfitId") == "default"),
		"An intentional outfit change after initial sync is queued for upload")
	client.local.set_value("outbox", account, [])
	client.local.erase_section("configuration_snapshot")
	client.status.configuration = {}
	client._sync_configuration(account, [])
	pending = client.local.get_value("outbox", account, [])
	check(pending.any(func(row): return row.get("configuration", {}).get("outfitId") == "default"),
		"Without a cloud outfit the existing local outfit is uploaded")
	client.local.set_value("outbox", account, [])
	var race_field := "settings:racePreferences"
	var cloud_race := {"$type":Configuration.PREFIX + "racePreferences", "venueId":"velodrome",
		"aiDifficultyPermille":700, "keirinDernyPermille":800}
	client.status.configuration[race_field] = {"value":cloud_race, "basis":["cloud-race"], "conflict":null}
	var known: Dictionary = client.local.get_value("configuration_snapshot", account, {})
	known.erase(race_field)
	client.local.set_value("configuration_snapshot", account, known)
	client._sync_configuration(account, [])
	check(Configuration.snapshot()[race_field] == cloud_race,
		"A new laptop restores the cloud track and difficulty before publishing defaults")
	var chosen_race := cloud_race.duplicate()
	chosen_race.merge({"venueId":"roubaix", "aiDifficultyPermille":900, "keirinDernyPermille":950}, true)
	check(Configuration.apply(race_field, chosen_race), "Save new local track and difficulty choices")
	client._sync_configuration(account, [])
	pending = client.local.get_value("outbox", account, [])
	var race_changes: Array = pending.filter(func(row): return row.get("configuration", {}).get("$type") == chosen_race["$type"])
	check(race_changes.size() == 1 and race_changes[0].configuration == JSON.parse_string(JSON.stringify(chosen_race)),
		"Changed track, AI difficulty and Derny tempo are queued together for automatic upload")
	client._sync_configuration(account, pending)
	check(Configuration.snapshot()[race_field] == chosen_race,
		"An older cloud snapshot cannot replace local choices while their upload is pending")
	client.local.set_value("outbox", account, [])
	client.status.configuration[race_field] = {"value":chosen_race, "basis":["saved-race"], "conflict":null}
	client._sync_configuration(account, [])
	check(client.configuration_conflict().is_empty(), "Automatically resolved race preferences show no conflict dialog")
	check(client.local.get_value("outbox", account, []).is_empty(), "Accepted choices do not trigger repeated uploads")
	client.tournaments = [tournament]
	client._sync_followed_omniums()
	pending = client.local.get_value("outbox", account, [])
	check(pending.size() == 1 and pending[0].get("omnium", false), "Omnium progress syncs without manual enrollment")
	client._sync_followed_omniums()
	check(client.local.get_value("outbox", account, []).size() == 1, "Unchanged omnium progress is queued only once")
	var samples: Array[Dictionary] = [{"time_s":0,"distance_m":0,"power_w":190},
		{"time_s":10,"distance_m":90,"power_w":210}]
	ride_entry.sync_owner = account
	var id: String = client.uploads.capture(ride_entry, samples)
	client._queue_next_automatic_ride()
	pending = client.local.get_value("outbox", account, [])
	var queued := pending.filter(func(row): return row.get("localId") == id)
	check(queued.size() == 1 and queued[0].get("automatic", false), "A completed ride is queued without extra consent")
	if queued.size() == 1:
		var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string(client._stage(queued[0].id).path_join("ride.json")))
		check(manifest is Dictionary and manifest.has("omnium"), "Automatic omnium rides include tournament progress")
	client.gameplay = false
	client.port = 1
	client.set_gameplay(true)
	check(client.pause_messages == [false], "Racing does not pause the selected player's background sync")
	client.accepting = false
	client.status.error = "Offline"
	await client._poll()
	check(client.local.get_value("outbox", account, []).size() == 2,
		"An offline attempt retains the ride and omnium in the durable queue")
	var reopened := TestClient.new()
	reopened.uploads = client.uploads
	reopened.config_path = client.config_path
	check(reopened.local.load(reopened.config_path) == OK, "Reload the offline queue after restarting")
	reopened.tournaments = client.tournaments
	reopened.status = client.status.duplicate(true)
	reopened.status.error = ""
	check(reopened.gameplay, "Exercise automatic retry while a race is active")
	await reopened._poll()
	await reopened._poll()
	check(reopened.sent.size() == 2 and reopened.local.get_value("outbox", account, []).is_empty(),
		"Reconnecting after restart automatically drains both queued changes without a sync action")
	var repairable := ride_entry.duplicate(true)
	repairable.id = "repairable-" + str(tournament.id)
	var repair_id: String = client.uploads.capture(repairable, samples)
	var sample_path: String = client.uploads.store.path(repair_id, "samples")
	var saved_samples := FileAccess.get_file_as_bytes(sample_path)
	DirAccess.remove_absolute(sample_path)
	reopened.auto_scan_needed = true
	reopened._queue_next_automatic_ride()
	check(reopened.ride_share_state(repair_id) == "SYNC_MEASURED_FAILED", "Retain a recoverable staging failure")
	check(client.uploads.store._write_payload(sample_path, saved_samples), "Restore the unavailable local ride data")
	reopened.automatic_retry_at = 0
	reopened._queue_next_automatic_ride()
	check(reopened.ride_share_state(repair_id) == "SYNC_MEASURED_QUEUED",
		"A recoverable ride failure retries automatically without a retry button")
	var stored := preload("res://omnium/omnium_store.gd").new()
	stored.folder = "user://offline-omnium-" + str(tournament.id)
	var offline := tournament.duplicate(true)
	offline.attempt = {"id":"unfinished-offline-event"}
	check(stored.save_state({"version":1,"active":offline,"archive":[]}), "Save an offline omnium before it could be queued")
	var discovered := TestClient.new()
	discovered.uploads = client.uploads
	discovered.config_path = "user://discovered-offline-omnium.cfg"
	discovered.local.set_value("account", "did", account)
	discovered.tournaments = [stored.load_state().active]
	discovered._sync_followed_omniums()
	var recovered: Array = discovered.local.get_value("outbox", account, [])
	check(recovered.size() == 1 and recovered[0].get("omnium", false),
		"A previously unqueued offline omnium is discovered automatically even with an unfinished event")
	discovered.free()
	reopened.free()
	client.local.set_value("account", "did", "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb")
	client.status.account.did = client.did()
	client._queue_next_automatic_ride()
	check(client.local.get_value("outbox", client.did(), []).is_empty(), "A second account cannot upload the first player's rides")
	Storage.selection = "local"
	check(not client.configuration_enabled() and not client.catalog_enabled(), "Local players remain local")
	Storage.selection = selection
	client.uploads.store = original_store
	client.free()

func portable_outfit(outfit: String, helmet: String, visor: String) -> Dictionary:
	return {"$type":Configuration.PREFIX + "riderAppearance", "outfitId":outfit, "helmetId":helmet, "visorId":visor}

