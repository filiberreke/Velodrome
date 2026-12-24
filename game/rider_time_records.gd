extends RefCounted
## Time records of a catalogue rider, per venue: lap and 200 m with a flying start,
## 1 km and 4 km from a standstill. A record is the rider's base time (sprint_qualification.json
## or the local cache) at 100 % difficulty and the best possible daily form.

const Catalog := preload("res://rider_catalog.gd")
const Qualification := preload("res://sprint_tournament/sprint_qualification.gd")
const Venues := preload("res://venues/venue_catalog.gd")
const BEST_FORM := 1.025
const STRENGTH := 100.0
const DISCIPLINES := {"lap": "flying_lap", "200m": "flying_200", "1000m": "standing_1000", "4000m": "standing_4000"}
const KIND_LABELS := {"lap": "RIDER_RECORD_LAP", "200m": "RIDER_RECORD_200M", "1000m": "RIDER_RECORD_1000M", "4000m": "RIDER_RECORD_4000M"}

## `measure` is the qualification simulation's measure callable; it only runs for a base time
## that is neither bundled nor cached yet. Returns {record key: seconds}; failed times are left out.
static func calculate(rider: Dictionary, measure: Callable = Callable()) -> Dictionary:
	var times := Qualification.new()
	times.load_times()
	return _estimates(rider, times, measure)

static func _estimates(rider: Dictionary, times: Qualification, measure: Callable) -> Dictionary:
	var best := rider.duplicate()
	best.form = BEST_FORM
	var values := {}
	for venue: String in Venues.available_ids():
		for kind: String in Catalog.TIME_RECORD_KINDS:
			var estimate := times.estimate(best, venue, DISCIPLINES[kind], STRENGTH, measure)
			if not estimate.is_empty():
				values[Catalog.time_record_key(kind, venue)] = snappedf(float(estimate.seconds), 0.001)
	return values

static var _bundled: Qualification

## Stored records, completed from the bundled base times for riders whose specs are unchanged.
## This never runs a simulation, so catalogues without stored records still show them.
static func known(rider: Dictionary) -> Dictionary:
	if _bundled == null:
		_bundled = Qualification.new()
		_bundled.load_times()
	var records: Dictionary = rider.get("records", {}).duplicate()
	if not rider.has("cp_w"): return records
	records.merge(_estimates(rider, _bundled, Callable()))
	return records

## Estimated pursuit time (standing start, best tactic) at an opponent strength in percent; 0 when
## unknown. Scales the record with the calibrated exponent, so it needs no simulation. A pursuit has
## no daily form: 100 % is the base time, slightly slower than the record.
static func pursuit_time(rider: Dictionary, venue: String, distance_m: int, percent: float) -> float:
	var kind := "%dm" % distance_m
	if not DISCIPLINES.has(kind) or percent <= 0.0: return 0.0
	var record := float(known(rider).get(Catalog.time_record_key(kind, venue), 0.0))
	if record <= 0.0: return 0.0
	var exponent: float = _bundled.basics.get("calibration", {}).get(venue, {}).get(DISCIPLINES[kind], 1.0 / 3.0)
	return record * pow(clampf(percent, 40.0, 120.0) / STRENGTH / BEST_FORM, -exponent)

static func lines(records: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for venue: String in Catalog.VENUE_IDS:
		var name: String = Venues.find(venue).display_name
		for kind: String in Catalog.TIME_RECORD_KINDS:
			var seconds := float(records.get(Catalog.time_record_key(kind, venue), 0.0))
			if seconds > 0.0:
				result.append("%s · %s: %s" % [name, TranslationServer.translate(KIND_LABELS[kind]), format_time(seconds)])
	return result

static func format_time(seconds: float) -> String:
	if seconds < 60.0: return "%.2f s" % seconds
	return "%d:%05.2f" % [int(seconds / 60.0), fmod(seconds, 60.0)]
