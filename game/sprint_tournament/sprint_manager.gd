extends RefCounted

const Bracket := preload("res://sprint_tournament/sprint_bracket.gd")
const Store := preload("res://sprint_tournament/sprint_store.gd")
const Recovery := preload("res://omnium/energy_recovery.gd")
const Venues := preload("res://venues/venue_catalog.gd")
const Replay := preload("res://sprint_tournament/sprint_replay.gd")
const RECOVERY_SECONDS := 180.0

var store := Store.new()
var state: Dictionary = {"version": 1, "active": {}, "archive": [], "setup": {}}

func load_session() -> void:
	state = store.load_state()

func _commit(candidate: Dictionary) -> bool:
	if not store.save(candidate):
		return false
	state = candidate
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		var sync_client := tree.root.get_node_or_null("AccountSync")
		if sync_client != null: sync_client.notify_local_change()
	return true

func begin(setup: Dictionary, roster: Array, seed: int) -> bool:
	if not state.active.is_empty() or roster.size() not in [8, 16, 28]:
		return false
	if setup.get("venue") not in preload("res://venues/venue_catalog.gd").available_ids() or setup.get("discipline") not in ["flying_200", "flying_lap"]:
		return false
	if not setup.get("wins") is Dictionary:
		return false
	for round_id: String in Bracket.ROUNDS:
		if float(setup.wins.get(round_id, 0.0)) != 1.0 and float(setup.wins.get(round_id, 0.0)) != 2.0:
			return false
	var strength := float(setup.get("strength", 0))
	if not is_finite(strength) or strength < 40.0 or strength > 120.0:
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = seed & 0xFFFFFFFF
	var entrants := {}
	var player := ""
	for rider: Dictionary in roster:
		var id := String(rider.get("id", ""))
		if id.is_empty() or entrants.has(id):
			return false
		var snapshot := rider.duplicate(true)
		snapshot.form = rng.randf_range(0.975, 1.025)
		snapshot.reserve = 1.0
		if rider.get("is_player", false):
			if not player.is_empty():
				return false
			player = id
			snapshot.form = 1.0
		entrants[id] = snapshot
	if player.is_empty():
		return false
	var candidate := state.duplicate(true)
	candidate.setup = setup.duplicate(true)
	candidate.active = {
		"id": Crypto.new().generate_random_bytes(16).hex_encode(),
		"status": "active", "phase": "qualification", "setup": candidate.setup.duplicate(true),
		"seed": seed & 0xFFFFFFFF, "player": player, "entrants": entrants, "qualification": [],
		"seeds": [], "duels": {}, "standings": [], "clock": 0.0, "recovery": 0.0, "sessions": [],
		"geometry": Venues.metadata(setup.venue), "journal": [JSON.stringify([setup, roster, seed]).sha256_text()],
	}
	return _commit(candidate)

func finish_qualification(times: Dictionary, session_id: String = "") -> bool:
	var tournament: Dictionary = state.active
	if tournament.get("phase") != "qualification" or times.size() != tournament.entrants.size():
		return false
	var candidate := state.duplicate(true)
	tournament = candidate.active
	var rng := RandomNumberGenerator.new()
	rng.seed = int(tournament.seed)
	var rows: Array[Dictionary] = []
	var ids: Array = tournament.entrants.keys()
	ids.sort()
	for id: String in ids:
		var time: Variant = times.get(id)
		if not time is Dictionary:
			return false
		var seconds := float(time.get("seconds", 0))
		var reserve := float(time.get("reserve", 1))
		if not is_finite(seconds) or seconds < 0.001 or not is_finite(reserve) or reserve < 0.0 or reserve > 1.0:
			return false
		rows.append({"id": id, "ms": roundi(seconds * 1000.0), "split_ms": int(time.get("split_ms", 0)), "draw": rng.randi()})
		tournament.entrants[id].reserve = reserve
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.ms < b.ms if a.ms != b.ms else a.draw < b.draw)
	# Compare the closing split only when every tied rider has a comparable one.
	var start := 0
	while start < rows.size():
		var end := start + 1
		while end < rows.size() and rows[end].ms == rows[start].ms:
			end += 1
		var group := rows.slice(start, end)
		if group.all(func(row: Dictionary) -> bool: return row.split_ms > 0):
			group.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return a.split_ms < b.split_ms if a.split_ms != b.split_ms else a.draw < b.draw)
			for i in group.size():
				rows[start + i] = group[i]
		start = end
	tournament.qualification = rows
	if not session_id.is_empty(): tournament.qualification_session = session_id
	for i in rows.size():
		rows[i].seed = i + 1
		rows[i].bye = rows.size() == 28 and i < 4
		tournament.seeds.append(rows[i].id)
	tournament.duels = Bracket.build(tournament.seeds, tournament.setup.wins, rng)
	tournament.phase = "knockout"
	tournament.journal.append(JSON.stringify(rows).sha256_text())
	tournament.recovery = RECOVERY_SECONDS
	return _commit(candidate)

func next_heat() -> Dictionary:
	var tournament: Dictionary = state.active
	if tournament.get("phase") != "knockout":
		return {}
	return Bracket.next_heat(tournament.duels, tournament.seeds, tournament.player)

func finish_heat(heat: Dictionary, result: Dictionary) -> bool:
	if heat.is_empty() or heat != next_heat():
		return false
	var duration := float(result.get("seconds", 0))
	var reserves: Variant = result.get("reserves")
	var field: Array[String] = []
	field.assign(heat.riders)
	if not is_finite(duration) or duration <= 0.0 or result.get("winner") not in field or not reserves is Dictionary:
		return false
	for id: String in field:
		var reserve := float(reserves.get(id, -1.0))
		if not is_finite(reserve) or reserve < 0.0 or reserve > 1.0:
			return false
	if result.get("method") not in ["own", "live", "simulated", "calculated"] or (result.method == "own") != heat.own:
		return false
	var candidate := state.duplicate(true)
	var tournament: Dictionary = candidate.active
	var saved := result.duplicate(true)
	saved.inside = heat.inside
	saved.seed = heat.seed
	Bracket.record(tournament.duels[heat.duel], field, saved)
	tournament.journal.append(JSON.stringify([heat.duel, heat.number, result.winner, duration, reserves]).sha256_text())
	_advance(tournament, duration, reserves)
	if heat.own:
		tournament.recovery = RECOVERY_SECONDS
	else:
		tournament.recovery = maxf(0.0, float(tournament.recovery) - clampf(float(result.get("watched_s", 0.0)), 0.0, duration))
	tournament.standings = Bracket.standings(tournament.duels, tournament.seeds)
	if not tournament.standings.is_empty():
		tournament.phase = "cooldown"
		tournament.status = "completed"
	return _commit(candidate)

func recover(seconds: float) -> bool:
	if state.active.get("phase") not in ["knockout", "cooldown"] or not is_finite(seconds) or seconds <= 0.0:
		return false
	var candidate := state.duplicate(true)
	_advance(candidate.active, seconds, {})
	candidate.active.recovery = maxf(0.0, float(candidate.active.recovery) - seconds)
	return _commit(candidate)

func _advance(tournament: Dictionary, seconds: float, finish_reserves: Dictionary) -> void:
	tournament.clock += seconds
	for id: String in tournament.entrants:
		var rider: Dictionary = tournament.entrants[id]
		if finish_reserves.has(id):
			rider.reserve = float(finish_reserves[id])
		elif id != tournament.player:
			rider.reserve = Recovery.recovered_reserve(float(rider.reserve), seconds)

func pause() -> bool:
	if state.active.is_empty() or state.active.status != "active":
		return true
	var candidate := state.duplicate(true)
	candidate.active.status = "paused"
	return _commit(candidate)

func resume() -> bool:
	if state.active.get("status") != "paused":
		return true
	var candidate := state.duplicate(true)
	candidate.active.status = "active"
	return _commit(candidate)

func adopt(snapshot: Dictionary) -> bool:
	if not Store.valid_tournament(snapshot):
		return false
	var candidate := state.duplicate(true)
	if not candidate.active.is_empty() and candidate.active != snapshot:
		if not candidate.has("branches"): candidate.branches = []
		candidate.branches.push_front(candidate.active)
	candidate.active = snapshot.duplicate(true)
	return _commit(candidate)

func link_session(id: String) -> bool:
	if state.active.is_empty() or id.is_empty():
		return false
	if id in state.active.sessions:
		return true
	var candidate := state.duplicate(true)
	candidate.active.sessions.append(id)
	return _commit(candidate)

func archive() -> bool:
	if state.active.is_empty():
		return false
	var candidate := state.duplicate(true)
	if candidate.active.status != "completed":
		candidate.active.status = "stopped"
	candidate.active.archived_at = int(Time.get_unix_time_from_system())
	# Alleen de herhaling van de finale blijft bewaard; een afgebroken tornooi houdt er geen.
	var keep: Array[String] = []
	var completed: bool = candidate.active.status == "completed"
	for duel: Dictionary in candidate.active.duels.values():
		for heat: Dictionary in duel.heats:
			if heat.get("replay", "") is String and not String(heat.get("replay", "")).is_empty():
				if completed and duel.round == "gold": keep.append(String(heat.replay))
				else: heat.erase("replay")
	var tournament_id := String(candidate.active.id)
	candidate.archive.push_front(candidate.active)
	candidate.active = {}
	if not _commit(candidate): return false
	Replay.delete_ids(Replay.ids_for(tournament_id).filter(func(id: String) -> bool: return id not in keep))
	return true

## Herhalingen die bij geen enkel bewaard tornooi meer horen (bijv. na synchronisatie of een gewist tornooi).
func orphan_replays() -> Array[String]:
	var known: Array[String] = []
	if not state.active.is_empty(): known.append(String(state.active.id))
	for tournament: Dictionary in state.archive: known.append(String(tournament.id))
	for tournament: Dictionary in state.get("branches", []): known.append(String(tournament.id))
	var result: Array[String] = []
	for id in Replay.all_ids():
		if known.all(func(tournament_id: String) -> bool: return not id.begins_with(tournament_id + "_")): result.append(id)
	return result

func replay_bytes(ids: Array) -> int:
	return Replay.bytes_of(ids)

func replays_of(tournament_id: String) -> Array[String]:
	return Replay.ids_for(tournament_id)

## Wist de herhalingen (ook van de finale) van bewaarde tornooien; het tornooi zelf blijft in de lijst.
func strip_replays(tournament_ids: Array) -> bool:
	var candidate := state.duplicate(true)
	for tournament: Dictionary in candidate.archive:
		if String(tournament.id) not in tournament_ids: continue
		for duel: Dictionary in tournament.duels.values():
			for heat: Dictionary in duel.heats: heat.erase("replay")
	if not _commit(candidate): return false
	for tournament_id in tournament_ids: Replay.delete_ids(Replay.ids_for(String(tournament_id)))
	return true

## Verwijdert bewaarde tornooien uit de lijst, met al hun herhalingen.
func remove_archived(tournament_ids: Array) -> bool:
	var candidate := state.duplicate(true)
	candidate.archive = candidate.archive.filter(func(tournament: Dictionary) -> bool: return String(tournament.id) not in tournament_ids)
	if not _commit(candidate): return false
	for tournament_id in tournament_ids: Replay.delete_ids(Replay.ids_for(String(tournament_id)))
	return true

func purge_orphan_replays() -> void:
	Replay.delete_ids(orphan_replays())
