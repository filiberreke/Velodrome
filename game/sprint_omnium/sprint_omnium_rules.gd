extends RefCounted
## Sprint-omnium: onderdelen, puntentelling, keirintabel en klassement. Zuivere functies, zonder spel of schermen.
##
## Puntentelling volgens de Rotterdam Sprint Cup (zesdaagse, tabellen van 2007): zes renners in de punten,
## tijdritten 6-5-4-3-2-1 en wedstrijden man tegen man 10-7-5-3-2-1. Elk onderdeel wordt één keer gereden.
##
## Een onderdeel ("event") bestaat uit wedstrijden ("race"):
##   {id, kind, round, riders: [ids], seed, result: {}}      result leeg = nog te rijden
## Resultaat: {order: [ids in uitslagvolgorde], times: {id: s}, seconds, reserves: {id: 0..1}, method, replay}

const EVENTS := ["kilo", "lap", "elimination", "keirin", "sprint"]
const TIMED := ["kilo", "lap"]
const COUNTS := [12, 18]
const TIME_POINTS := [6, 5, 4, 3, 2, 1]
const RACE_POINTS := [10, 7, 5, 3, 2, 1]
const KILO_M := 1000.0
const KEIRIN_M := 1500.0
const SPRINT_M := 750.0
const KEIRIN_SIZE := 6
## Volgorde van de rondes in de keirintabel; "b" en "c" zijn de finales om plaats 7-12 en 13-18.
const KEIRIN_ROUNDS := ["heat", "c_final", "semi", "b_final", "final"]

static func points_for(kind: String) -> Array:
	return TIME_POINTS if kind in TIMED else RACE_POINTS

static func place_points(kind: String, place: int) -> int:
	var scale := points_for(kind)
	return int(scale[place - 1]) if place >= 1 and place <= scale.size() else 0

## De baanronde is hoogstens 250 m; op langere pistes (Roubaix) wordt het de vliegende 200 m van het sprinttornooi.
static func lap_is_flying_200(lap_length_m: float) -> bool:
	return lap_length_m > 250.5

## Afstand tussen twee afvallingen: elke ronde. Op een piste van 500 m elke halve ronde, anders is de koers niet "verkort".
static func elimination_interval(lap_length_m: float) -> float:
	return lap_length_m * 0.5 if lap_length_m > 333.4 else lap_length_m

## Ronden per onderdeel, afgeleid van de afstand en niet van een vast aantal ronden.
static func laps(kind: String, lap_length_m: float, riders: int) -> int:
	match kind:
		"kilo": return maxi(1, roundi(KILO_M / lap_length_m))
		"lap": return ceili(200.0 / lap_length_m) if lap_is_flying_200(lap_length_m) else 1
		# Per afvallijn gaat er één renner uit; de laatste twee rijden nog twee lijnen verder om de zege.
		"elimination": return ceili((maxi(0, riders - 2) + 2) * elimination_interval(lap_length_m) / lap_length_m - 0.001)
		"keirin": return maxi(3, roundi(KEIRIN_M / lap_length_m))
	return 2 if lap_length_m > 333.4 else 3

static func build_event(index: int, standing: Array, player: String, entrants: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var kind: String = EVENTS[index]
	var event := {"kind": kind, "start": standing.duplicate(), "races": [], "ranking": [], "points": {}, "done": false}
	match kind:
		"kilo":
			# Nog geen klassement: de speler opent, daarna komen de renners van licht naar zwaar kaliber.
			var order: Array = standing.filter(func(id: String) -> bool: return id != player)
			order.sort_custom(func(a: String, b: String) -> bool: return _rating(entrants[a]) < _rating(entrants[b]))
			order.push_front(player)
			for id: String in order: event.races.append(_race("K%02d" % (event.races.size() + 1), kind, "ride", [id], rng))
		"lap":
			# Omgekeerde volgorde van het klassement, de leider rijdt als laatste.
			for i in range(standing.size() - 1, -1, -1):
				event.races.append(_race("R%02d" % (event.races.size() + 1), kind, "ride", [standing[i]], rng))
		"elimination":
			var field: Array = standing.duplicate()
			field.erase(player)
			field.push_front(player)
			event.races.append(_race("A01", kind, "race", field, rng))
		"keirin":
			var heats := standing.size() / KEIRIN_SIZE
			var groups: Array = []
			for i in heats: groups.append([])
			# Slangverdeling volgens het klassement: 1-4-5-8... tegen 2-3-6-7...
			for i in standing.size():
				var row := i / heats
				var column := i % heats
				groups[column if row % 2 == 0 else heats - 1 - column].append(standing[i])
			for i in heats: event.races.append(_race("H%d" % (i + 1), kind, "heat", groups[i], rng))
			if standing.size() == 18:
				event.races.append(_race("C1", kind, "c_final", [], rng))
				event.races.append(_race("S1", kind, "semi", [], rng))
				event.races.append(_race("S2", kind, "semi", [], rng))
			event.races.append(_race("B1", kind, "b_final", [], rng))
			event.races.append(_race("F1", kind, "final", [], rng))
		"sprint":
			# Plaats 1 tegen 2 om de zege, 3 tegen 4 om plaats 3, enzovoort; de hoogste finale komt laatst.
			for pair in range(standing.size() / 2 - 1, -1, -1):
				var race := _race("P%02d" % (pair + 1), kind, "final" if pair == 0 else "places", [standing[pair * 2], standing[pair * 2 + 1]], rng)
				race.place = pair * 2 + 1
				event.races.append(race)
	return event

static func _race(id: String, kind: String, round_id: String, riders: Array, rng: RandomNumberGenerator) -> Dictionary:
	return {"id": id, "kind": kind, "round": round_id, "riders": riders.duplicate(), "seed": rng.randi(), "result": {}}

static func _rating(rider: Dictionary) -> float:
	return float(rider.get("cp_w", 250.0)) + float(rider.get("w_prime_j", 25000.0)) / 60.0 + 0.10 * float(rider.get("max_power_w", 1000.0))

static func race_of(event: Dictionary, id: String) -> Dictionary:
	for race: Dictionary in event.races:
		if race.id == id: return race
	return {}

static func next_race(event: Dictionary) -> Dictionary:
	for race: Dictionary in event.races:
		if race.result.is_empty(): return race
	return {}

## Vult na een uitslag de volgende rondes van de keirintabel in.
static func advance_keirin(event: Dictionary) -> void:
	var heats: Array = event.races.filter(func(race: Dictionary) -> bool: return race.round == "heat")
	var semis: Array = event.races.filter(func(race: Dictionary) -> bool: return race.round == "semi")
	if heats.any(func(race: Dictionary) -> bool: return race.result.is_empty()): return
	if semis.is_empty():
		_fill(race_of(event, "F1"), _places(heats, 0, 3))
		_fill(race_of(event, "B1"), _places(heats, 3, 6))
		return
	# Drie reeksen: de eerste vier naar de halve finales, de rest rijdt om plaats 13 tot 18.
	_fill(race_of(event, "C1"), _places(heats, 4, 6))
	var qualified := _places(heats, 0, 4)
	var first: Array = []
	var second: Array = []
	for i in qualified.size():
		(first if (i / 2 + i) % 2 == 0 else second).append(qualified[i])
	_fill(semis[0], first)
	_fill(semis[1], second)
	if semis.any(func(race: Dictionary) -> bool: return race.result.is_empty()): return
	_fill(race_of(event, "F1"), _places(semis, 0, 3))
	_fill(race_of(event, "B1"), _places(semis, 3, 6))

## Renners van plaats `from` tot `until` uit elke reeks, plaats per plaats.
static func _places(races: Array, from: int, until: int) -> Array:
	var result: Array = []
	for place in range(from, until):
		for race: Dictionary in races: result.append(race.result.order[place])
	return result

static func _fill(race: Dictionary, riders: Array) -> void:
	if race.riders.is_empty(): race.riders = riders

## Hoeveel renners van deze wedstrijd naar de volgende ronde gaan (0 = finale).
static func qualifiers(event: Dictionary, race: Dictionary) -> int:
	if race.kind != "keirin": return 0
	if race.round == "heat": return 4 if event.races.any(func(other: Dictionary) -> bool: return other.round == "semi") else 3
	return 3 if race.round == "semi" else 0

## Eindstand van een onderdeel zodra alle wedstrijden gereden zijn.
static func ranking(event: Dictionary) -> Array:
	if not next_race(event).is_empty(): return []
	var result: Array = []
	match event.kind:
		"kilo", "lap":
			var rows: Array = event.races.map(func(race: Dictionary) -> Dictionary:
				return {"id": race.riders[0], "ms": roundi(float(race.result.times[race.riders[0]]) * 1000.0)})
			var start: Array = event.start
			rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return a.ms < b.ms if a.ms != b.ms else start.find(a.id) < start.find(b.id))
			for row: Dictionary in rows: result.append(row.id)
		"elimination": result = event.races[0].result.order.duplicate()
		"keirin":
			for id in ["F1", "B1", "C1"]:
				var race := race_of(event, id)
				if not race.is_empty(): result.append_array(race.result.order)
		"sprint":
			for i in range(event.races.size() - 1, -1, -1): result.append_array(event.races[i].result.order)
	return result

static func points(event: Dictionary) -> Dictionary:
	var result := {}
	for i in event.ranking.size(): result[event.ranking[i]] = place_points(event.kind, i + 1)
	return result

static func totals(entrants: Array, events: Array) -> Dictionary:
	var result := {}
	for id: String in entrants: result[id] = 0
	for event: Dictionary in events:
		for id: String in event.points: result[id] = int(result.get(id, 0)) + int(event.points[id])
	return result

## Klassement: punten, bij gelijke stand de beste plaats in het laatst gereden onderdeel (en zo verder terug).
static func standings(entrants: Array, events: Array) -> Array:
	var sums := totals(entrants, events)
	var finished: Array = events.filter(func(event: Dictionary) -> bool: return event.done)
	var result: Array = entrants.duplicate()
	result.sort_custom(func(a: String, b: String) -> bool:
		if sums[a] != sums[b]: return sums[a] > sums[b]
		for i in range(finished.size() - 1, -1, -1):
			var left: int = finished[i].ranking.find(a)
			var right: int = finished[i].ranking.find(b)
			if left != right: return left < right
		return entrants.find(a) < entrants.find(b))
	return result
