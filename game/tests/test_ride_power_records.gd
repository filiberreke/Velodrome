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
		prior("demo", 0, 1000, {"demo": true}), prior("mixed", 0, 1200, {"power_source": "mixed"}),
		prior("manual", 0, 1300, {"power_source": "manual"}),
		prior("virtual", 0, 500, {"power_source": "manual", "trainer_virtual": true}),
	]:
		book.observe(ride, NOW)
	var periods := book.periods("physical", NOW)
	check(periods[0]["5"].id == "old" and periods[1]["5"].id == "year" and periods[2]["5"].id == "month",
		"Each rolling window finds its own best and a tie preserves the first effort")
	check(book.periods("virtual", NOW)[2]["5"].id == "virtual", "Virtual trainer rides rank in a separate set")
	var next_day := NOW + Book.DAY_SECONDS
	periods = book.periods("physical", next_day)
	check(periods[0]["5"].id == "old" and periods[1]["5"].id == "winter" and periods[2]["5"].id == "tie",
		"Expired winners yield to the next best without a new ride")
	check(book.periods("physical", NOW + 3 * Book.DAY_SECONDS)[2]["5"].id == "future",
		"Future-dated rides enter the rankings when their timestamp arrives")
	book.observe(prior("improved", 0, 550), NOW)
	check(book.periods("physical", NOW)[0]["5"].id == "improved", "An improved ride updates the all-time record")
	book.observe(prior("duration", 0, 200, {"best_power_w": {"30": 200}}), NOW)
	check(book.periods("physical", NOW)[2]["30"].watts == 200 and book.periods("physical", NOW)[2]["5"].watts == 550,
		"An update to one duration preserves records for the other durations")
	book.observe(prior("improved", 0, 250), NOW)
	check(book.periods("physical", NOW)[0]["5"].watts == 450, "Replacing a ride's measurements refreshes a record it used to hold")

	var store := Store.new()
	store.folder = "user://power-record-test-%d" % Time.get_ticks_usec()
	var started := int(Time.get_unix_time_from_system()) - 1000
	var samples: Array[Dictionary] = []
	for second in range(121): samples.append({"time_s": second, "power_w": 320})
	var metadata := {"id":"ride", "kind":"erg_workout", "started_unix": started,
		"power_source": "physical", "fit_eligible": false, "final": false}
	store.prepare_power_records()
	store.capture(metadata, samples)
	check(store.power_records.periods("physical", started + 300)[0].is_empty(), "Saving a workout checkpoint does not set a record")
	metadata.final = true
	var entry := store.capture(metadata, samples)
	var periods_after_capture := store.power_records.periods("physical", started + 300)
	check(entry.best_power_w["120"] == 320 and periods_after_capture[2]["120"].id == "ride",
		"Finalizing the ride immediately checks all its saved durations, independently of FIT export")
	var legacy := entry.duplicate()
	legacy.erase("best_power_w_version")
	legacy.best_power_w = {"5": 320}
	check(store.save(legacy) and store.pending_power_records.has("ride"), "Older ride metadata is queued for backfill")
	store.backfill_power_record("ride")
	var reopened := Store.new()
	reopened.folder = store.folder
	reopened.prepare_power_records()
	check(reopened.pending_power_records.is_empty() and reopened.power_records.periods("physical", started + 300)[1]["120"].watts == 320,
		"Backfilled powers stay in the activity metadata and reconstruct the records after restarting")
	check(FileAccess.file_exists(store.path("ride") + ".bak"), "Updating legacy metadata preserves the previous on-disk copy")
	var directory := DirAccess.open(store.folder)
	for filename in directory.get_files(): directory.remove(filename)
	DirAccess.remove_absolute(store.folder)
	print("RIDE_POWER_RECORDS failures=", failures)
	quit(1 if failures else 0)
