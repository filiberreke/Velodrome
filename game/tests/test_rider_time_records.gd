extends SceneTree
## godot --headless --path game --script res://tests/test_rider_time_records.gd

const Catalog := preload("res://rider_catalog.gd")
const Records := preload("res://rider_time_records.gd")
const Qualification := preload("res://sprint_tournament/sprint_qualification.gd")
const Venues := preload("res://venues/venue_catalog.gd")
var failures := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for venue in Venues.available_ids():
		check(venue in Catalog.VENUE_IDS, "Venue has record keys: " + venue)
	for venue in Catalog.VENUE_IDS:
		for kind in Catalog.TIME_RECORD_KINDS:
			var key := Catalog.time_record_key(kind, venue)
			check(key in Catalog.TIME_RECORD_KEYS and key in Catalog.RECORD_KEYS, "Registered record key " + key)
	check(Catalog.TIME_RECORD_KEYS.size() == Catalog.VENUE_IDS.size() * Catalog.TIME_RECORD_KINDS.size(), "One key per venue and kind")
	check(Records.format_time(75.5) == "1:15.50" and Records.format_time(12.5) == "12.50 s", "Time format")
	check(Records.lines({"record_lap_gent_s": 11.234, "record_1000m_roubaix_s": 75.5}).size() == 2, "Only known records are listed")

	var cfg := ConfigFile.new()
	Catalog.read_config("res://config/riders_config.example.cfg", cfg)
	var rider := Catalog.entry(cfg, 124, 2)
	var values := Records.calculate(rider)
	var base := Qualification.new()
	base.load_times()
	for venue in Venues.available_ids():
		for kind in ["lap", "200m"]:
			var key := Catalog.time_record_key(kind, venue)
			check(values.has(key), "Bundled base time gives record " + key)
			if values.has(key):
				var plain := base.estimate(rider, venue, Records.DISCIPLINES[kind], 100.0, Callable())
				check(values[key] < plain.seconds, "Best daily form beats the base time " + key)
	print("RIDER_TIME_RECORDS_OK" if failures == 0 else "RIDER_TIME_RECORDS_FAILED")
	quit(1 if failures > 0 else 0)
