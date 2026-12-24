extends "res://sprint_tournament/sprint_manager.gd"
## Toestand van het sprint-omnium. Opslaan, pauzeren, hervatten en herstel van de reserves komen uit het sprinttornooi.

const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")
const Film := preload("res://sprint_omnium/sprint_omnium_film.gd")

## Op een zesdaagse liggen de sprintnummers verspreid over de avond. Die programmatijd telt op de tornooiklok mee
## voor het herstel van de AI-renners (zelfde herstelcurve als in het omnium en het sprinttornooi):
## na een onderdeel krijgen ze 45 minuten, tussen twee rondes van de keirin 30 minuten.
const EVENT_BREAK_S := 2700.0
const ROUND_BREAK_S := 1800.0

func _init() -> void:
	store = preload("res://sprint_omnium/sprint_omnium_store.gd").new()

func begin(setup: Dictionary, roster: Array, seed: int) -> bool:
	if not state.active.is_empty() or roster.size() not in Rules.COUNTS: return false
	if setup.get("venue") not in Venues.available_ids(): return false
	var strength := float(setup.get("strength", 0))
	if not is_finite(strength) or strength < 40.0 or strength > 120.0: return false
	var rng := RandomNumberGenerator.new()
	rng.seed = seed & 0xFFFFFFFF
	var entrants := {}
	var player := ""
	for rider: Dictionary in roster:
		var id := String(rider.get("id", ""))
		if id.is_empty() or entrants.has(id): return false
		var snapshot := rider.duplicate(true)
		snapshot.form = rng.randf_range(0.975, 1.025)
		snapshot.reserve = 1.0
		if rider.get("is_player", false):
			if not player.is_empty(): return false
			player = id
			snapshot.form = 1.0
		entrants[id] = snapshot
	if player.is_empty(): return false
	var candidate := state.duplicate(true)
	candidate.setup = setup.duplicate(true)
	candidate.active = {
		"id": Crypto.new().generate_random_bytes(16).hex_encode(),
		"status": "active", "phase": "racing", "setup": candidate.setup.duplicate(true),
		"seed": seed & 0xFFFFFFFF, "player": player, "entrants": entrants, "order": entrants.keys(),
		"events": [], "standings": [], "clock": 0.0, "recovery": 0.0, "sessions": [],
		"geometry": Venues.metadata(setup.venue),
	}
	candidate.active.events.append(Rules.build_event(0, candidate.active.order, player, entrants, rng))
	return _commit(candidate)

func event() -> Dictionary:
	return {} if state.active.is_empty() else state.active.events[-1]

## De volgende wedstrijd, met `own` (rijdt de speler mee) en `event` (index van het onderdeel).
func next_heat() -> Dictionary:
	var active: Dictionary = state.active
	if active.get("phase") != "racing": return {}
	var race := Rules.next_race(event())
	if race.is_empty(): return {}
	var result := race.duplicate(true)
	result.own = active.player in race.riders
	result.event = active.events.size() - 1
	return result

func finish_heat(heat: Dictionary, result: Dictionary) -> bool:
	if heat.is_empty() or heat != next_heat(): return false
	var duration := float(result.get("seconds", 0))
	if not is_finite(duration) or duration <= 0.0 or not result.get("order") is Array or not result.get("times") is Dictionary: return false
	var order: Array = result.order
	if order.size() != heat.riders.size() or not heat.riders.all(func(id: String) -> bool: return id in order): return false
	if heat.kind in Rules.TIMED and float(result.times.get(heat.riders[0], 0.0)) <= 0.0: return false
	if (result.get("method") == "own") != heat.own: return false
	var candidate := state.duplicate(true)
	var active: Dictionary = candidate.active
	var current: Dictionary = active.events[-1]
	var saved := result.duplicate(true)
	saved.erase("reserves")
	Rules.race_of(current, heat.id).result = saved
	_advance(active, duration, result.get("reserves", {}))
	if current.kind == "keirin":
		var known := _drawn(current)
		Rules.advance_keirin(current)
		if _drawn(current) > known: _advance(active, ROUND_BREAK_S, {})
	if heat.own: active.recovery = RECOVERY_SECONDS
	else: active.recovery = maxf(0.0, float(active.recovery) - clampf(float(result.get("watched_s", 0.0)), 0.0, duration))
	var ranking := Rules.ranking(current)
	if not ranking.is_empty():
		current.ranking = ranking
		current.done = true
		current.points = Rules.points(current)
		_advance(active, EVENT_BREAK_S, {})
		var standing := Rules.standings(active.order, active.events)
		if active.events.size() == Rules.EVENTS.size():
			active.standings = standing
			active.phase = "cooldown"
			active.status = "completed"
		else:
			var rng := RandomNumberGenerator.new()
			rng.seed = int(active.seed) + active.events.size() * 7919
			active.events.append(Rules.build_event(active.events.size(), standing, active.player, active.entrants, rng))
	return _commit(candidate)

func _drawn(event: Dictionary) -> int:
	return event.races.filter(func(race: Dictionary) -> bool: return not race.riders.is_empty()).size()

func recover(seconds: float) -> bool:
	if state.active.get("phase") not in ["racing", "cooldown"] or not is_finite(seconds) or seconds <= 0.0: return false
	var candidate := state.duplicate(true)
	_advance(candidate.active, seconds, {})
	candidate.active.recovery = maxf(0.0, float(candidate.active.recovery) - seconds)
	return _commit(candidate)

func standing() -> Array:
	return Rules.standings(state.active.order, state.active.events)

func set_replay(event_index: int, race_id: String, film_id: String) -> bool:
	var candidate := state.duplicate(true)
	var race := Rules.race_of(candidate.active.events[event_index], race_id)
	if race.is_empty() or race.result.is_empty(): return false
	race.result.replay = film_id
	return _commit(candidate)

## Bij het afsluiten blijven, net als in het sprinttornooi, enkel de opnames van de finales bewaard.
func archive() -> bool:
	if state.active.is_empty(): return false
	var candidate := state.duplicate(true)
	var closing: Dictionary = candidate.active
	if closing.status != "completed": closing.status = "stopped"
	closing.archived_at = int(Time.get_unix_time_from_system())
	var keep: Array[String] = []
	for event: Dictionary in closing.events:
		for race: Dictionary in event.races:
			var id := String(race.result.get("replay", ""))
			if id.is_empty(): continue
			if closing.status == "completed" and race.kind in ["keirin", "sprint"] and race.round == "final": keep.append(id)
			else: race.result.erase("replay")
	candidate.archive.push_front(closing)
	candidate.active = {}
	if not _commit(candidate): return false
	Film.delete_ids(Film.ids_for(String(closing.id)).filter(func(id: String) -> bool: return id not in keep))
	return true

func orphan_replays() -> Array[String]:
	var known: Array[String] = []
	if not state.active.is_empty(): known.append(String(state.active.id))
	for tournament: Dictionary in state.archive: known.append(String(tournament.id))
	var result: Array[String] = []
	for id in Film.all_ids():
		if known.all(func(tournament_id: String) -> bool: return not id.begins_with(tournament_id + "_")): result.append(id)
	return result

func replays_of(tournament_id: String) -> Array[String]:
	return Film.ids_for(tournament_id)

func replay_bytes(ids: Array) -> int:
	return Film.bytes_of(ids)

func strip_replays(tournament_ids: Array) -> bool:
	var candidate := state.duplicate(true)
	for tournament: Dictionary in candidate.archive:
		if String(tournament.id) not in tournament_ids: continue
		for event: Dictionary in tournament.events:
			for race: Dictionary in event.races: race.result.erase("replay")
	if not _commit(candidate): return false
	for tournament_id in tournament_ids: Film.delete_ids(Film.ids_for(String(tournament_id)))
	return true

func remove_archived(tournament_ids: Array) -> bool:
	var candidate := state.duplicate(true)
	candidate.archive = candidate.archive.filter(func(tournament: Dictionary) -> bool: return String(tournament.id) not in tournament_ids)
	if not _commit(candidate): return false
	for tournament_id in tournament_ids: Film.delete_ids(Film.ids_for(String(tournament_id)))
	return true

func purge_orphan_replays() -> void:
	Film.delete_ids(orphan_replays())
