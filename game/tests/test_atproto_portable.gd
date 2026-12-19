extends SceneTree

const Ride := preload("res://atproto_ride.gd")
const Configuration := preload("res://atproto_configuration.gd")
const Catalog := preload("res://omnium/omnium_catalog.gd")
const Manager := preload("res://omnium/omnium_manager.gd")
const Venues := preload("res://venues/venue_catalog.gd")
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
	var output := OS.get_environment("VELODROME_TEST_PORTABLE_MANIFEST")
	if not output.is_empty():
		var file := FileAccess.open(output,FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify({"ride":encoded,"omnium":snapshot,"configuration":portable}))
			file.close()
		else: check(false,"Write integration test manifest")
	if failures == 0: print("PASS measured ride, portable configuration and Omnium continuation")
	quit(1 if failures else 0)
