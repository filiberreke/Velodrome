extends SceneTree

const Book := preload("res://ride_power_records.gd")
const Store := preload("res://activity_store.gd")
const NOW := 1893456000.0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	if condition: return
	failures += 1
	push_error(message)

func prior(id: String, days_ago: int, watts: float, extra := {}) -> Dictionary:
	var ride := {"id": id, "ended_unix": NOW - days_ago * Book.DAY_SECONDS,
		"power_source": "physical", "best_power_w": {"5": watts}}
	ride.merge(extra, true)
	return ride

func run() -> void:
	var book := Book.new()
	for ride in [
		prior("old", 400, 450), prior("year", 364, 400), prior("winter", 40, 350),
		prior("month", 29, 300), prior("recent", 1, 280), prior("tie", 0, 300),
		prior("future", -3, 600), prior("paused", 0, 900, {"final": false}),
		prior("demo", 0, 1000, {"demo": true}), prior("mixed_demo", 0, 1200, {"power_source": "mixed", "demo": true}),
		prior("manual", 0, 1300, {"power_source": "manual"}),
		prior("virtual", 0, 290, {"power_source": "manual", "trainer_virtual": true}),
	]:
		book.observe(ride, NOW)
	var periods := book.periods(NOW)
	check(periods[0]["5"].id == "old" and periods[1]["5"].id == "year" and periods[2]["5"].id == "month",
		"Each rolling window finds its own best and a tie preserves the first effort")
	var next_day := NOW + Book.DAY_SECONDS
	periods = book.periods(next_day)
	check(periods[0]["5"].id == "old" and periods[1]["5"].id == "winter" and periods[2]["5"].id == "tie",
		"Expired winners yield to the next best without a new ride")
	check(book.periods(NOW + 3 * Book.DAY_SECONDS)[2]["5"].id == "future",
		"Future-dated rides enter the rankings when their timestamp arrives")
	book.observe(prior("improved", 0, 550), NOW)
	check(book.periods(NOW)[0]["5"].id == "improved", "An improved ride updates the all-time record")
	book.observe(prior("duration", 0, 200, {"best_power_w": {"30": 200}}), NOW)
	check(book.periods(NOW)[2]["30"].watts == 200 and book.periods(NOW)[2]["5"].watts == 550,
		"An update to one duration preserves records for the other durations")
	book.observe(prior("improved", 0, 250), NOW)
	check(book.periods(NOW)[0]["5"].watts == 450, "Replacing a ride's measurements refreshes a record it used to hold")
	book.observe(prior("virtual_best", 0, 560, {"power_source": "manual", "trainer_virtual": true}), NOW)
	check(book.periods(NOW).all(func(period): return period["5"].id == "virtual_best"),
		"A virtual bridge effort can beat a physical trainer record in each period")
	book.observe(prior("physical_best", 0, 580), NOW)
	check(book.periods(NOW).all(func(period): return period["5"].id == "physical_best"),
		"A physical trainer effort can beat a virtual bridge record in each period")

	var store := Store.new()
	store.folder = "user://power-record-test-%d" % Time.get_ticks_usec()
	store.power_profile.path = store.folder.path_join("rider.cfg")
	var started := int(Time.get_unix_time_from_system()) - 1000
	var samples: Array[Dictionary] = []
	for second in range(121): samples.append({"time_s": second, "power_w": 320})
	var metadata := {"id":"ride", "kind":"erg_workout", "started_unix": started,
		"power_source": "physical", "fit_eligible": false, "final": false}
	store.prepare_power_records()
	store.capture(metadata, samples)
	check(store.power_records.periods(started + 300)[0].is_empty(), "Saving a workout checkpoint does not set a record")
	check(store.power_profile.set_ftp(250) == OK, "The rider has existing physiology settings")
	metadata.final = true
	var entry := store.capture(metadata, samples)
	var periods_after_capture := store.power_records.periods(started + 300)
	check(entry.best_power_w["120"] == 320 and periods_after_capture[2]["120"].id == "ride",
		"Finalizing the ride immediately checks all its saved durations, independently of FIT export")
	# A long interruption must preserve the valid runs on either side.
	var interrupted: Array[Dictionary] = []
	for second in range(128):
		if second <= 60 or second >= 67: interrupted.append({"time_s":second, "power_w":400 if second <= 60 else 500})
	interrupted.insert(61, {"time_s":60.5, "power_w":2000, "power_held":true})
	var mixed := metadata.duplicate()
	mixed.id = "mixed_ride"
	mixed.power_source = "mixed"
	var mixed_entry := store.capture(mixed, interrupted)
	check(mixed_entry.best_power_w["60"] == 500 and not mixed_entry.best_power_w.has("90"),
		"Mixed rides keep valid efforts but never span a dropout of more than five seconds")
	check(store.power_records.periods(started + 300)[2]["60"].id == "mixed_ride"
		and store.power_records.periods(started + 300)[2]["120"].id == "ride",
		"An interruption permits shorter records without replacing longer measured records")
	var mixed_reopened := Store.new()
	mixed_reopened.folder = store.folder
	mixed_reopened.power_profile.path = store.power_profile.path
	mixed_reopened.prepare_power_records()
	check(mixed_reopened.power_records.periods(started + 300)[0]["60"].watts == 500,
		"Mixed ride records survive restarting")
	mixed_entry.erase("best_power_w_version")
	check(mixed_reopened.save(mixed_entry) and mixed_reopened.pending_power_records.has("mixed_ride"),
		"Historical mixed rides are queued for backfill")
	mixed_reopened.backfill_power_record("mixed_ride")
	check(mixed_reopened.load_activity("mixed_ride").best_power_w["60"] == 500,
		"Backfill recovers valid efforts from saved mixed ride samples")
	check(store.power_profile.all_time_power()["120"].watts == 320 and store.power_profile.ftp() == 250,
		"The overall record is saved with the rider settings and preserves physiology")
	var legacy := entry.duplicate()
	legacy.erase("best_power_w_version")
	legacy.best_power_w = {"5": 320}
	check(store.save(legacy) and store.pending_power_records.has("ride"), "Older ride metadata is queued for backfill")
	store.backfill_power_record("ride")
	var reopened := Store.new()
	reopened.folder = store.folder
	reopened.power_profile.path = store.power_profile.path
	reopened.prepare_power_records()
	check(reopened.pending_power_records.is_empty() and reopened.power_records.periods(started + 300)[1]["120"].watts == 320,
		"Backfilled powers stay in the activity metadata and reconstruct the records after restarting")
	check(FileAccess.file_exists(store.path("ride") + ".bak"), "Updating legacy metadata preserves the previous on-disk copy")
	var shadow := entry.duplicate()
	shadow.id = "virtual"
	shadow.power_source = "manual"
	shadow.trainer_virtual = true
	check(reopened.save(shadow), "Save virtual trainer records in the same archive")
	reopened.set_power_account("first", "first")
	reopened.prepare_power_records()
	check(reopened.power_profile.all_time_power("first")["120"].watts == 320, "The first rider inherits eligible local history")
	reopened.set_power_account("second", "first")
	reopened.prepare_power_records()
	check(reopened.power_profile.all_time_power("second").is_empty(), "A second account does not inherit the first rider's records")
	var other := entry.duplicate()
	other.id = "second_rider"
	other["sync_owner"] = "second"
	other.best_power_w = {"120":420}
	check(reopened.save(other) and reopened.power_profile.all_time_power("second")["120"].watts == 420,
		"The second rider's overall record is persisted separately")
	check(reopened.reset_power_records() and reopened.power_profile.all_time_power("second").is_empty()
		and reopened.power_profile.all_time_power("first")["120"].watts == 320, "Resetting one rider leaves the other rider's records unchanged")
	reopened.set_power_account("", "first")
	reopened.prepare_power_records()
	var future := entry.duplicate()
	future.id = "incorrect_clock"
	future.started_unix = Time.get_unix_time_from_system() + 600
	future.ended_unix = future.started_unix + 120
	check(reopened.save(future), "Save an activity recorded with an incorrect clock")
	var reset_path := reopened.folder.path_join("record-resets.state")
	check(reopened._write_payload(reset_path, JSON.stringify({"race_category":{"race_id":true}}).to_utf8_buffer()),
		"Save a separate race records reset")
	check(reopened.reset_power_records(), "Reset power records successfully")
	check(reopened.record_exclusions().race_category.has("race_id"), "Power reset preserves the race reset")
	var clean := Store.new()
	clean.folder = store.folder
	clean.power_profile.path = store.power_profile.path
	clean.prepare_power_records()
	var after_reset := Time.get_unix_time_from_system() + 900
	check(clean.power_records.periods(after_reset).all(func(period): return period.is_empty()),
		"Restarting and future dates cannot bring back previous bridge records")
	check(clean.power_profile.all_time_power().is_empty(), "A reset clears the persisted overall records")
	check(clean.samples_for("ride").size() == 121 and clean.load_activity("virtual").best_power_w["120"] == 320,
		"Resetting the record projections preserves the activity and raw samples")
	var imported := legacy.duplicate()
	imported.id = "old_import"
	check(clean.save(imported) and not clean.pending_power_records.has("old_import"), "Backfilled records from before the reset stay excluded")
	var next_ride := entry.duplicate()
	next_ride.id = "next_player"
	next_ride.started_unix = clean.power_record_reset.at
	next_ride.ended_unix = next_ride.started_unix + 120
	check(clean.save(next_ride) and clean.power_records.periods(after_reset)[2]["120"].id == "next_player",
		"A new activity, including one starting in the reset second, starts a new record")
	var remote_id := "v-" + "c".repeat(64)
	var new_reset := clean.power_reset_ms() + 2000
	var remote := {"resetAtMs":new_reset, "efforts":[{"durationSeconds":5, "averagePowerMilliwatts":400125,
		"recordedAtMs":new_reset + 3000, "rideId":remote_id, "localDate":"2026-12-16"}]}
	check(clean.receive_power_records(remote), "Apply a synced record and reset without its original ride")
	check(clean.power_profile.all_time_power()["5"].watts == 400.125, "Keep synced watts with milliwatt precision")
	var after_restart := Store.new()
	after_restart.folder = store.folder
	after_restart.power_profile.path = store.power_profile.path
	after_restart.prepare_power_records()
	check(after_restart.power_reset_ms() == new_reset and after_restart.saved_power_records.has("5"),
		"Restart keeps the synced record without an activity file")
	var power := preload("res://atproto_configuration.gd").power_snapshot(after_restart.saved_power_records, new_reset)
	check(power.efforts.front().rideId == remote_id and power.efforts.front().averagePowerMilliwatts == 400125,
		"Export the persisted record with its stable private ID and exact units")
	var directory := DirAccess.open(store.folder)
	for filename in directory.get_files(): directory.remove(filename)
	DirAccess.remove_absolute(store.folder)
	print("RIDE_POWER_RECORDS failures=", failures)
	quit(1 if failures else 0)
