extends "res://sprint_tournament/sprint_controller.gd"
## Stuurt het sprint-omnium: vijf onderdelen, met rollen, EuroMax-uitzendingen en herhalingen ertussen.
## De basis (sessie, rollen, trainer, Strava, uitbollen, studio) is die van het sprinttornooi; hier staat enkel
## wat anders is: soloritten, wedstrijden met meer dan twee renners en de volgorde van de onderdelen.
##
## state: "recovery" (rollen), "own" (speler rijdt), "ai" (AI-wedstrijd of het vervolg van de eigen wedstrijd),
## "coast" (uitbollen op tv), "save_heat" (opslaan mislukt, opnieuw proberen).

const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")
const Solo := preload("res://sprint_omnium/sprint_omnium_solo.gd")
const Film := preload("res://sprint_omnium/sprint_omnium_film.gd")
const Lines := preload("res://sprint_omnium/sprint_omnium_lines.gd")
const OWN_COAST_SECONDS := 4.0
## Pauze waarin EuroMax de uitslag en het klassement toont voor de volgende wedstrijd vanzelf begint.
const GAP_RACE_SECONDS := 5.0
const GAP_EVENT_SECONDS := 16.0
const MAX_RACE_SECONDS := 900.0
const BURST_USEC := 9000
const TV_KEIRIN_LEAD_IN_M := 400.0
const HYBRID_RIDES := 4

var solo := Solo.new()
var film := Film.new()
var own_left := 0.0
## De speler is klaar (of uitgeschakeld), de anderen rijden nog.
var own_rest := false
## AI-wedstrijd die al loopt maar nog niet in beeld is (ingekorte aanloop).
var prelude := false
var gap_left := 0.0
var introduced := -1
var segment_index := 0
var cutting := false

func _init() -> void:
	session = preload("res://sprint_omnium/sprint_omnium_session.gd").new()

func enter(game: Node, owner_manager) -> bool:
	if enabled() or owner_manager.state.active.is_empty(): return false
	failure = game._piste_start_blocker()
	if not failure.is_empty(): return false
	game._reset()
	manager = owner_manager
	if not manager.resume():
		failure = "SPRINT_SAVE_FAILED"
		return false
	var active: Dictionary = manager.state.active
	if not game._use_venue(active.setup.venue): return false
	game.sprint_controller = self
	var uploads := game.get_node("/root/ActivityUploads")
	var restored := session.restore(uploads)
	if not restored.is_empty():
		manager.link_session(restored)
		_publish_session(game, uploads, restored, true)
	introduced = active.events.size() - 1 if _event_started(active) else active.events.size() - 2
	gap_left = 0.0
	own_rest = false
	prelude = false
	start_requested = false
	session.begin(active, game)
	_recover(game)
	return true

func _event_started(active: Dictionary) -> bool:
	return active.events[-1].races.any(func(race: Dictionary) -> bool: return not race.result.is_empty())

func show_menu(game: Node) -> void:
	if game.setup_panel != null: game.setup_panel.show_sprint_omnium()

# ---------- wedstrijd klaarzetten ----------
func mode_of(game: Node, kind: String) -> int:
	match kind:
		"kilo": return 7
		"lap": return game.FLYING_200_MODE if Rules.lap_is_flying_200(game.LAP) else game.FLYING_LAP_MODE
		"elimination": return 2
		"keirin": return 3
	return game.SPRINT_MODE

## De speler rijdt altijd als renner 0.
func _heat_riders() -> Array:
	var active: Dictionary = manager.state.active
	var ids: Array = heat.riders.duplicate()
	if active.player in ids:
		ids.erase(active.player)
		ids.push_front(active.player)
	return ids.map(func(id: String) -> Dictionary: return active.entrants[id])

func _setup_race(game: Node, race: Dictionary, riders: Array, ai_only: bool, no_visuals: bool) -> void:
	var kind := String(race.kind)
	var strength := float(manager.state.active.setup.strength)
	game.sprint_event = {
		"riders": riders, "laps": Rules.laps(kind, game.LAP, riders.size()), "seed": int(race.get("seed", 0)),
		"ai_only": ai_only, "no_visuals": no_visuals, "reserves": true,
		"inside": riders[int(race.get("seed", 0)) % 2].id if riders.size() == 2 else "",
	}
	if kind == "elimination": game.sprint_event.interval_m = Rules.elimination_interval(game.LAP)
	if kind == "keirin": game.sprint_event.keirin_percent = strength
	game.race_mode = mode_of(game, kind)
	game.race_laps = game.sprint_event.laps
	game.rider_count = riders.size()
	game.ai_difficulty = strength
	game.flying_lap_with_leadout = false
	game.time_trial_start_type = "standing"
	game.finished = false
	game.clock = 0.0
	game.start_state = "SETUP"
	game.player_lane = 0
	game.boost_left = 0.0
	game.recovery_left = 0.0
	game.baseline_speed = 0.0
	game.player_power_integral = 0.0
	game.player_peak_watts = 0.0
	game.player_samples.clear()
	game.recording_active = false
	game._configure_peloton()
	if kind == "lap": game._prepare_flying_lap()
	elif kind == "kilo": game._prepare_pursuit({}, 0.0)
	if game.finish_overlay != null: game.finish_overlay.hide()
	if game.race_overlay != null:
		game.race_overlay.signals.clear()
		game.race_overlay.developer_enabled = false
	film.clear()

func riding_started(game: Node) -> void:
	if state == "own": session.begin(manager.state.active, game)

func _begin_own(game: Node) -> void:
	_setup_race(game, heat, _heat_riders(), false, false)
	own_left = OWN_COAST_SECONDS
	own_rest = false
	_start_own(game, "own")

func own_tick(game: Node, delta: float) -> bool:
	if state != "own": return false
	session.tick(game, delta, game._riding() and (not game.finished or game._training_distance() > session.previous_race_distance))
	if game._riding(): film.record(game)
	if not game.finished: return false
	if own_left == OWN_COAST_SECONDS: _set_victory(game)
	own_left -= delta
	if own_left > 0.0: return false
	if game.elimination_notice != null: game.elimination_notice.hide()
	if game._all_riders_finished():
		_store_own(game)
		return true
	# Uitgeschakeld of al binnen: van op de rollen volgt de speler de rest van de wedstrijd op EuroMax.
	own_rest = true
	skip = false
	watched_seconds = 0.0
	state = "ai"
	game.trainer_control.arm()
	if not game.trainer_seen: game.watts = 0.0
	_show_recovery(game)
	display.broadcast(game)
	return true

func _store_own(game: Node) -> void:
	result = _result_of(game, "own")
	result.session_id = String(session.metadata.get("id", ""))
	result.watched_s = watched_seconds if own_rest else 0.0
	own_rest = false
	state = "save_heat"
	_save_film(game)
	_commit_result(game)

func _save_film(game: Node) -> void:
	var id := "%s_%d%s_%d" % [manager.state.active.id, int(heat.event), heat.id, int(heat.seed) % 100000]
	if film.write(id, game, heat): result.replay = id

func _result_of(game: Node, method: String) -> Dictionary:
	var indices: Array[int] = []
	for i in game.rider_count: indices.append(i)
	indices.sort_custom(func(a: int, b: int) -> bool: return game._race_better(a, b))
	var order: Array = indices.map(func(i: int) -> String: return String(game.rider_identities[i].id))
	var times := {}
	var reserves := {}
	for i in game.rider_count:
		var id := String(game.rider_identities[i].id)
		times[id] = float(game.finish_times[i])
		if heat.kind in Rules.TIMED: reserves[id] = 1.0 if method == "own" else solo.reserve()
		elif i == 0 and method == "own": reserves[id] = 1.0
		elif i == 0 and heat.kind == "sprint": reserves[id] = clampf(game.sprint_first_ai.wprime[1] / maxf(1.0, game.sprint_first_ai.wmax[1]), 0.0, 1.0)
		else: reserves[id] = clampf(game.x_ai.wprime[i] / maxf(1.0, game.x_ai.wmax[i]), 0.0, 1.0)
	return {"method": method, "order": order, "times": times, "seconds": float(game.finish_times.max()), "reserves": reserves}

func _commit_result(game: Node) -> void:
	var played := heat.duplicate(true)
	var events_before: int = manager.state.active.events.filter(func(event: Dictionary) -> bool: return event.done).size()
	if not manager.finish_heat(heat, result):
		failure = "SPRINT_SAVE_FAILED"
		_show_recovery(game)
		return
	failure = ""
	session.checkpoint()
	var was_live: bool = result.method in ["live", "own"]
	result.clear()
	heat.clear()
	skip = false
	last_duel = String(played.id)
	var active: Dictionary = manager.state.active
	var event_done: bool = active.events[int(played.event)].done and active.events.filter(func(event: Dictionary) -> bool: return event.done).size() > events_before
	gap_left = GAP_EVENT_SECONDS if event_done else (GAP_RACE_SECONDS if was_live else 0.0)
	if event_done: _queue_own_films(int(played.event))
	if start_requested and not event_done:
		_recover(game)
		return
	if start_requested and active.phase != "cooldown":
		# De speler wil meteen verder: geen studio of herhalingen meer afwachten.
		replay_queue.clear()
		_recover(game)
		return
	_recover(game)
	_studio_after(game, played)

func _show_recovery(game: Node) -> void:
	if not is_instance_valid(display):
		display = load("res://sprint_omnium/sprint_omnium_stage.gd").new()
		game.add_child(display)
		display.setup(game, self)
	super._show_recovery(game)

func _recover(game: Node) -> void:
	super._recover(game)
	prelude = false

func _queue_replays() -> void:
	pass

func _queue_own_films(event_index: int) -> void:
	var active: Dictionary = manager.state.active
	for race: Dictionary in active.events[event_index].races:
		if active.player in race.riders and Film.exists(String(race.result.get("replay", ""))): replay_queue.append(String(race.result.replay))

# ---------- planning ----------
func _plan(game: Node) -> void:
	var next: Dictionary = manager.next_heat()
	if next.is_empty(): return
	if not start_requested and gap_left > 0.0:
		gap_left -= game.get_physics_process_delta_time()
		return
	if introduced < int(next.event):
		introduced = int(next.event)
		if not start_requested:
			var follow := Lines.intro_follow(manager.state.active)
			display.play_studio(Lines.intro(manager.state.active), func(): display.end_broadcast(), Lines.intro_speaker(manager.state.active), follow)
			if display.studio_busy: return
	if next.own and not start_requested: return
	if not _flush_recovery(true):
		failure = "SPRINT_SAVE_FAILED"
		return
	heat = next
	if next.own:
		start_requested = false
		_begin_own(game)
		return
	_start_ai(game, not start_requested and _on_television(next))

## Welke AI-wedstrijden vanzelf op tv komen, volgens dezelfde drie AI-modi als het sprinttornooi.
func _on_television(race: Dictionary) -> bool:
	match String(manager.state.active.setup.get("ai_mode", "hybrid")):
		"realistic": return true
		"fast": return false
	match String(race.kind):
		"kilo", "lap":
			var others: Array = manager.event().races.filter(func(other: Dictionary) -> bool: return manager.state.active.player not in other.riders)
			return others.map(func(other: Dictionary) -> String: return other.id).find(race.id) >= others.size() - HYBRID_RIDES
		"keirin": return true
	return int(race.get("place", 99)) <= 3

func watch(game: Node) -> void:
	var next: Dictionary = manager.next_heat()
	if state != "recovery" or next.is_empty() or next.own or not playback.is_empty() or (is_instance_valid(display) and display.studio_busy) or not _flush_recovery(true): return
	replay_queue.clear()
	gap_left = 0.0
	introduced = int(next.event)
	heat = next
	_start_ai(game, true)

func _start_ai(game: Node, visible: bool) -> void:
	var line := Lines.before(manager.state.active, heat, game) if visible else ""
	if visible and not line.is_empty() and is_instance_valid(display):
		display.play_studio(line, func(): _begin_ai(game, true))
		return
	_begin_ai(game, visible)

func _begin_ai(game: Node, visible: bool) -> void:
	if state != "recovery" or heat.is_empty(): return
	watched_seconds = 0.0
	skip = not visible
	own_rest = false
	_setup_race(game, heat, _heat_riders(), true, skip)
	if heat.kind in Rules.TIMED:
		solo.prepare(game, manager.state.active.entrants[heat.riders[0]], heat.kind, float(manager.state.active.setup.strength), int(heat.seed))
		solo.begin(game)
	elif heat.kind == "keirin": game.keirin.begin(game)
	else: game.start_state = "RACING"
	state = "ai"
	prelude = visible and _still_waiting(game)
	if visible:
		display.end_broadcast()
		if not prelude: display.broadcast(game)

## De saaie aanloop (vliegende start, eerste ronden achter de derny) wordt buiten beeld versneld.
func _still_waiting(game: Node) -> bool:
	if heat.kind == "lap": return solo.before_broadcast(game)
	return heat.kind == "keirin" and game.keirin.phase == "PACED" and game.keirin.distance < game.keirin.EXIT_M - TV_KEIRIN_LEAD_IN_M

func _step(game: Node, dt: float) -> void:
	if heat.kind in Rules.TIMED:
		solo.step(game, dt)
	else:
		game.clock += dt
		if heat.kind == "elimination": game._update_race(dt)
		else: game._advance_race(dt)
	# Ook in een versneld gereden wedstrijd rolt wie binnen is uit, zodat de herhaling klopt.
	if game.start_state == "RACING": game._update_coasting(dt)
	film.record(game)

func _expired(game: Node) -> bool:
	return solo.timed_out() if heat.kind in Rules.TIMED else game.clock >= MAX_RACE_SECONDS

func _advance_ai(game: Node, delta: float) -> void:
	var start := Time.get_ticks_usec()
	var burst := skip or start_requested or prelude
	if (skip or start_requested) and is_instance_valid(display):
		skip = true
		prelude = false
		display.end_broadcast()
	var steps := maxi(1, roundi(delta / STEP))
	while true:
		_step(game, STEP)
		if game._all_riders_finished() or _expired(game): break
		if prelude and not _still_waiting(game):
			prelude = false
			display.broadcast(game)
			game._update_visuals(0.0)
			return
		steps -= 1
		if (not burst and steps <= 0) or (burst and Time.get_ticks_usec() - start >= BURST_USEC): break
	if not burst:
		watched_seconds += delta
		game._update_visuals(delta)
		display.update_camera(game, game.clock, delta)
	if game._all_riders_finished():
		if own_rest:
			if burst: _store_own(game)
			else: _roll_out(game, "own")
		elif burst:
			result = _result_of(game, "simulated")
			result.watched_s = watched_seconds
			state = "save_heat"
			if heat.kind not in Rules.TIMED: _save_film(game)
			_commit_result(game)
		else: _roll_out(game, "live")
	elif _expired(game):
		failure = "SPRINT_SIMULATION_FAILED"

## In een tijdrit gaan de armen enkel omhoog bij een nieuwe beste tijd.
func _set_victory(game: Node) -> void:
	if heat.kind not in Rules.TIMED: return
	var best := Lines.best_time(manager.event())
	game.sprint_event.victory = best.is_empty() or float(game.finish_times[0]) < float(best.seconds)

func _roll_out(game: Node, method: String) -> void:
	_set_victory(game)
	result = _result_of(game, method)
	_save_film(game)
	state = "coast"
	coast_left = COAST_SECONDS
	display.refresh()

func _finish_coast(game: Node) -> void:
	result.watched_s = watched_seconds
	if own_rest: result.session_id = String(session.metadata.get("id", ""))
	own_rest = false
	state = "save_heat"
	skip = false
	display.end_broadcast()
	_commit_result(game)

# ---------- knoppen ----------
func request_start(game: Node) -> void:
	if state == "save_heat": _commit_result(game)
	elif not failure.is_empty():
		failure = ""
		state = "recovery"
		heat.clear()
	else:
		start_requested = true
		gap_left = 0.0
		if is_instance_valid(display) and display.studio_busy: display.skip_studio()
		if not playback.is_empty():
			playback.clear()
			display.end_broadcast()
		replay_queue.clear()

func request_skip(game: Node) -> void:
	if is_instance_valid(display) and display.studio_busy: display.skip_studio()
	elif not playback.is_empty():
		playback.clear()
		cutting = false
		display.end_broadcast()
	elif state == "recovery" and not replay_queue.is_empty(): replay_queue.pop_front()
	elif state == "recovery" and gap_left > 0.0: gap_left = 0.0
	elif state == "coast": skip = true
	elif state == "ai": skip = true
	elif state == "recovery":
		# De volgende AI-wedstrijd zonder uitzending afwerken.
		var next: Dictionary = manager.next_heat()
		if next.is_empty() or next.own or not _flush_recovery(true): return
		introduced = int(next.event)
		heat = next
		_begin_ai(game, false)

func request_replay(_game: Node, film_id: String) -> bool:
	if state != "recovery" or not playback.is_empty() or (is_instance_valid(display) and display.studio_busy) or not Film.exists(film_id): return false
	replay_queue.push_front(film_id)
	return true

func player_eliminated() -> bool:
	return false

# ---------- HUD ----------
## Naam van de lopende wedstrijd voor de HUD: {head: "SPRINT-OMNIUM 2/5", name: "Keirintornooi · Reeks 2"}, of leeg.
func hud_event(game: Node) -> Dictionary:
	if heat.is_empty() or manager.state.active.is_empty() or not playback.is_empty(): return {}
	var head := "%s %d/%d" % [String(TranslationServer.translate("SPRINT_OMNIUM")).to_upper(), int(heat.event) + 1, Rules.EVENTS.size()]
	var name := Lines.title(String(heat.kind), game.LAP)
	var round_text := Lines.round_title(heat)
	if not round_text.is_empty(): name += " · " + round_text
	return {"head": head, "name": name}

## Tussenstand van het omnium tijdens de afvalling: de punten van vóór dit onderdeel plus die van de huidige plaats.
## Wie al uitgeschakeld is, heeft zijn plaats en punten vast ("earned").
func hud_standings(game: Node) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if heat.is_empty() or String(heat.kind) != "elimination" or manager.state.active.is_empty() or game.rider_identities.size() < game.rider_count: return rows
	var active: Dictionary = manager.state.active
	var totals := Rules.totals(active.order, active.events)
	var indices: Array[int] = []
	for i in game.rider_count: indices.append(i)
	indices.sort_custom(func(a: int, b: int) -> bool: return game._race_better(a, b))
	for place in indices.size():
		var i: int = indices[place]
		var rider: Dictionary = game.rider_identities[i]
		var id := String(rider.id)
		var earned := Rules.place_points("elimination", place + 1)
		var row := {"id": id, "name": rider.name, "country": rider.country, "score": int(totals.get(id, 0)) + earned, "player": i == 0, "laps": 0, "place": place}
		if i in game.elimination_rules.eliminated: row["earned"] = earned
		rows.append(row)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.place < b.place if a.score == b.score else a.score > b.score)
	return rows

# ---------- herhalingen ----------
func _next_replay(game: Node) -> void:
	while not replay_queue.is_empty():
		var entry := Film.read(replay_queue.pop_front())
		if entry.is_empty() or entry.venue != game.venue.id: continue
		_setup_race(game, entry, entry.riders, false, false)
		if int(entry.mode) == 3: game.keirin.hide()
		game.start_state = "RACING"
		playback = entry
		cutting = false
		_open_segment(0)
		display.broadcast(game)
		return

func _open_segment(number: int) -> void:
	segment_index = number
	playback_index = int(playback.segments[number].first)
	playback_time = playback.frames[playback_index * int(playback.stride)]

func _advance_replay(game: Node, delta: float) -> void:
	recovery_buffer += delta
	var segment: Dictionary = playback.segments[segment_index]
	var ending: float = playback.frames[int(segment.last) * int(playback.stride)]
	if not cutting:
		playback_time += delta * _replay_speed()
		if playback_time >= ending:
			playback_time = ending
			if segment_index + 1 >= playback.segments.size():
				playback.clear()
				display.end_broadcast()
				return
			cutting = true
			display.flash(func():
				if playback.is_empty(): return
				_open_segment(segment_index + 1)
				cutting = false
				display.refresh())
	playback_index = Film.apply(game, playback, playback.segments[segment_index], playback_time, playback_index)
	_hide_eliminated(game)
	game._update_visuals(delta)
	display.update_camera(game, playback_time, delta)

## Slow motion rond de finish van een keirin of sprint, zoals in het sprinttornooi.
func _replay_speed() -> float:
	if playback.kind not in ["keirin", "sprint"]: return 1.0
	var best := INF
	for time in playback.finish:
		if float(time) >= 0.0: best = minf(best, float(time))
	return 0.4 if absf(playback_time - best) < 1.3 else 1.0

func _hide_eliminated(game: Node) -> void:
	if playback.kind != "elimination": return
	for i in game.bikes.size():
		var out := float(playback.finish[i])
		game.bikes[i].visible = out < 0.0 or playback_time < out + 2.5

# ---------- afsluiten ----------
func leave(game: Node, archive: bool = false, return_to_menu: bool = true) -> bool:
	if not enabled(): return true
	if state == "ai" and own_rest:
		# De eigen uitslag staat al vast; werk de rest van de wedstrijd nog af zodat die niet verloren gaat.
		while not game._all_riders_finished() and not _expired(game): _step(game, STEP)
		if game._all_riders_finished(): _store_own(game)
	elif state == "own" and game.finished and game._all_riders_finished(): _store_own(game)
	if not super.leave(game, archive, false): return false
	own_rest = false
	prelude = false
	cutting = false
	gap_left = 0.0
	introduced = -1
	film.clear()
	game.sprint_controller = game.sprint_tournament_controller
	if return_to_menu:
		game._reset()
		show_menu(game)
	return true

# ---------- studio ----------
func _studio_after(_game: Node, played: Dictionary) -> void:
	if not is_instance_valid(display) or played.is_empty(): return
	var line := Lines.after(manager.state.active, played, not replay_queue.is_empty())
	if line.is_empty(): return
	# Vlak na een wedstrijd doet de reporter de stand-up; enkel het slot van het omnium komt uit de studio.
	var speaker := 0 if manager.state.active.phase == "cooldown" else PresenterSet.REPORTER
	# Is het onderdeel afgelopen, dan praat de studio soms even met de reporter.
	var finished: bool = manager.state.active.events[int(played.event)].done
	var turns: Array = Banter.exchange(line) if speaker == PresenterSet.REPORTER and finished else []
	display.play_studio(line, func(): display.end_broadcast(), speaker, "", turns)
