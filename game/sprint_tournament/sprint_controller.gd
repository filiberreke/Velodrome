extends RefCounted
## Bridges the saved tournament planner to the game's real races and trainer.

const Qualification := preload("res://sprint_tournament/sprint_qualification.gd")
const AIResult := preload("res://sprint_tournament/sprint_ai_result.gd")
const Session := preload("res://sprint_tournament/sprint_session.gd")
const Notice := preload("res://sprint_tournament/sprint_notice.gd")
const Replay := preload("res://sprint_tournament/sprint_replay.gd")
const PresenterSet := preload("res://euromax/presenters/presenter_set.gd")
const Banter := preload("res://euromax/euromax_banter.gd")
const Bracket := preload("res://sprint_tournament/sprint_bracket.gd")
const STEP := 1.0 / 60.0
## Na de streep rollen de renners uit terwijl de camera ze volgt en de uitslag in beeld staat.
const COAST_SECONDS := 6.0
const MAX_HEAT_SECONDS := 300.0

var manager
var session := Session.new()
var replay := Replay.new()
var display: CanvasLayer
var state := ""
var heat := {}
var skip := false
var start_requested := false
var failure := ""
var recovery_buffer := 0.0
var result := {}
var qualification_times := {}
var replay_queue: Array[String] = []
var playback := {}
var playback_index := 0
var playback_time := 0.0
var refresh_left := 0.0
var watched_seconds := 0.0
var coast_left := 0.0
var prep_running := false
## Duel van de laatst afgewerkte manche; EuroMax licht het op in de tornooiboom.
var last_duel := ""

func enabled() -> bool:
	return not state.is_empty()

## Tussen de wedstrijden op de rollen: de trainer blijft aan en schakelen kan.
func on_rollers() -> bool:
	return enabled() and state not in ["preparing", "qualification", "own"]

## Klaar voor de eigen start: de trainer blijft aan, zodat je je versnelling al kan kiezen.
func at_start(game: Node) -> bool:
	return state in ["qualification", "own"] and game.start_state in ["WAIT_STOP", "COUNTDOWN"]

func enter(game: Node, owner_manager) -> bool:
	if enabled() or owner_manager.state.active.is_empty():
		return false
	failure = game._piste_start_blocker()
	if not failure.is_empty():
		return false
	game._reset()
	manager = owner_manager
	if not manager.resume():
		failure = "SPRINT_SAVE_FAILED"
		return false
	var tournament: Dictionary = manager.state.active
	if not game._use_venue(tournament.setup.venue):
		return false
	var uploads := game.get_node("/root/ActivityUploads")
	var restored := session.restore(uploads)
	if not restored.is_empty():
		manager.link_session(restored)
		_publish_session(game, uploads, restored, true)
	if tournament.phase == "qualification":
		state = "preparing"
		_show_recovery(game)
		_prepare_qualification.call_deferred(game)
	else:
		session.begin(tournament, game)
		_recover(game)
	return true

func _prepare_qualification(game: Node) -> void:
	if prep_running: return
	prep_running = true
	var tournament: Dictionary = manager.state.active
	var reference := Qualification.new()
	reference.load_times()
	var simulator: Node
	qualification_times.clear()
	# Instantiate lazily so bundled riders never run a local reference ride.
	for id: String in tournament.entrants:
		if id == tournament.player: continue
		if not enabled() or state != "preparing":
			break
		var rider: Dictionary = tournament.entrants[id]
		var time := reference.estimate(rider, tournament.setup.venue, tournament.setup.discipline, tournament.setup.strength, Callable())
		if time.is_empty():
			if simulator == null:
				simulator = load("res://sprint_tournament/qualification_simulation.gd").new()
				game.add_child(simulator)
			time = reference.estimate(rider, tournament.setup.venue, tournament.setup.discipline, tournament.setup.strength, simulator.measure)
			await game.get_tree().process_frame
		if time.is_empty():
			failure = "SPRINT_QUALIFICATION_FAILED"
			break
		qualification_times[id] = time
	if is_instance_valid(simulator):
		simulator.queue_free()
	prep_running = false
	if not enabled() or state != "preparing" or not failure.is_empty(): return
	# Eerst opent de rechter presentator het tornooi; zonder studio gaat het meteen door.
	var start := func() -> void:
		var mode: int = game.FLYING_200_MODE if tournament.setup.discipline == "flying_200" else game.FLYING_LAP_MODE
		_configure(game, [tournament.entrants[tournament.player]], mode, false, false)
		game._prepare_flying_lap()
		_start_own(game, "qualification")
	if is_instance_valid(display): display.play_studio(String(tr("EUROMAX_STUDIO_OPENING")), start, 1)
	else: start.call()

func _configure(game: Node, riders: Array, mode: int, ai_only: bool, no_visuals: bool) -> void:
	var tournament: Dictionary = manager.state.active
	var laps := 2 if tournament.setup.venue == "roubaix" else 3
	game.sprint_event = {
		"riders": riders, "laps": laps, "seed": int(heat.get("seed", 0)),
		"inside": heat.get("inside", ""), "ai_only": ai_only, "no_visuals": no_visuals,
	}
	game.race_mode = mode
	game.race_laps = ceili(game.FLYING_200_M / game.LAP) if mode == game.FLYING_200_MODE else (1 if mode == game.FLYING_LAP_MODE else laps)
	game.rider_count = riders.size()
	game.ai_difficulty = float(tournament.setup.strength)
	game.flying_lap_with_leadout = false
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
	if game.finish_overlay != null: game.finish_overlay.hide()
	if game.race_overlay != null:
		game.race_overlay.signals.clear()
		game.race_overlay.developer_enabled = false

func _start_own(game: Node, phase: String) -> void:
	state = phase
	session.previous_race_distance = 0.0
	if is_instance_valid(display): display.hide_stage()
	game.demo_launch_watts = float(game.setup_panel.demo_power_input.value)
	game.trainer_control.arm()
	if not game.trainer_seen: game.watts = 0.0
	game.zero_stable = 0.0
	game._set_menu_visible(false)
	game._show_own_bike()
	game.start_state = "WAIT_STOP"
	replay.frames.clear()

func riding_started(game: Node) -> void:
	if state in ["qualification", "own"]:
		session.begin(manager.state.active, game)

func own_tick(game: Node, delta: float) -> bool:
	if state not in ["qualification", "own"]:
		return false
	session.tick(game, delta, game._riding() and (not game.finished or game._training_distance() > session.previous_race_distance))
	if state == "own" and game._riding():
		replay.record(game)
	if not game._all_riders_finished():
		return false
	if state == "qualification":
		var player: String = manager.state.active.player
		qualification_times[player] = {"seconds": game.finish_times[0], "reserve": 1.0,
			"split_ms": roundi((game.finish_times[0] - game.flying_closing_crossing) * 1000.0) if game.flying_closing_crossing >= 0.0 else 0}
		state = "save_qualification"
	else:
		result = _race_result(game, "own")
		result.session_id = String(session.metadata.get("id", ""))
		# Elke eigen manche wordt bewaard; na de ronde toont EuroMax de herhaling.
		var id := "%s_%s_%d_%d" % [manager.state.active.id, heat.duel, heat.number, heat.seed]
		if replay.write(id, game): result.replay = id
		state = "save_heat"
	var played := heat.duplicate()
	_commit_result(game)
	# Na de eigen manche de stand-up van de reporter; na de finale sluit de studio het tornooi af, voor de herhalingen.
	if not played.is_empty() and failure.is_empty():
		_studio_after(game, played)
	return true

func _race_result(game: Node, method: String) -> Dictionary:
	var ids: Array[String] = []
	for rider: Dictionary in game.rider_identities: ids.append(rider.id)
	var reserves := {ids[1]: game.x_ai.wprime[1] / maxf(1.0, game.x_ai.wmax[1])}
	reserves[ids[0]] = 1.0 if game.sprint_first_ai == null else game.sprint_first_ai.wprime[1] / maxf(1.0, game.sprint_first_ai.wmax[1])
	return {"method": method, "winner": ids[game._winner_index()], "seconds": float(game.finish_times.max()),
		"reserves": reserves, "finish": {ids[0]: game.finish_times[0], ids[1]: game.finish_times[1]}}

func _commit_result(game: Node) -> void:
	var played := heat.duplicate()
	if not played.is_empty(): last_duel = String(played.duel)
	var just_qualified := state == "save_qualification"
	var saved: bool = manager.finish_qualification(qualification_times, String(session.metadata.get("id", ""))) if just_qualified else manager.finish_heat(heat, result)
	if not saved:
		failure = "SPRINT_SAVE_FAILED"
		_show_recovery(game)
		return
	failure = ""
	session.checkpoint()
	result.clear()
	heat.clear()
	skip = false
	_recover(game)
	if just_qualified: display.show_qualification_results()
	elif manager.state.active.get("phase") != "cooldown": _queue_round_replays(played)

func _recover(game: Node) -> void:
	state = "recovery"
	game.running = false
	game.finished = false
	game.start_state = "SETUP"
	game._set_race_hud_visible(false)
	game.trainer_control.arm()
	game.trainer_road_grade = 0.0
	if not game.trainer_seen: game.watts = 0.0
	game.trainer_grade_filter.reset()
	_show_recovery(game)
	if manager.state.active.phase == "cooldown":
		start_requested = false
		_queue_replays()

func _show_recovery(game: Node) -> void:
	if not is_instance_valid(display):
		display = load("res://sprint_tournament/sprint_recovery.gd").new()
		game.add_child(display)
		display.setup(game, self)
	game._set_menu_visible(false)
	game._set_race_hud_visible(false)
	display.show_stage()
	display.refresh()

func recovery_tick(game: Node, delta: float) -> bool:
	if not enabled() or state in ["qualification", "own"]:
		return false
	# Na een kort signaalverlies laat de koppeling de trainer los; op de rollen pikt ze vanzelf weer in.
	var trainer = game.trainer_control
	if on_rollers() and game.trainer_ready and not trainer.armed and trainer.error.is_empty() and trainer.phase != "RELEASING":
		trainer.arm()
	# Eén gemist pakket is nog geen signaalverlies: laat de weerstand en de versnelling dan staan.
	trainer.tick(state != "preparing" and (game.trainer_ready or game.trainer_gap_is_brief()), 0.0, 1.0, game._now_s())
	session.tick(game, delta, false)
	if on_rollers():
		# Op tv rijdt iedereen mee: ook wie zelf in POV reed, of in een vorige herhaling uitgeschakeld was.
		for i in mini(game.rider_count, game.bikes.size()): game.bikes[i].show()
	if is_instance_valid(display):
		refresh_left -= delta
		if refresh_left <= 0.0:
			refresh_left = 0.20
			display.refresh()
			display._offer_focus()
	if is_instance_valid(display) and display.studio_busy:
		# Studioshot: de speler recupereert op de rollen, maar er start niets nieuws.
		if state == "recovery": recovery_buffer += delta
		return true
	if not failure.is_empty() or state in ["preparing", "save_heat", "save_qualification"]:
		return true
	if not playback.is_empty():
		_advance_replay(game, delta)
	elif state == "ai":
		_advance_ai(game, delta)
	elif state == "coast":
		_advance_coast(game, delta)
	elif state == "recovery":
		recovery_buffer += delta
		if not replay_queue.is_empty():
			_next_replay(game)
		elif not _flush_recovery(false):
			failure = "SPRINT_SAVE_FAILED"
		elif not display.is_overview_open():
			_plan(game)
	return true

func _plan(game: Node) -> void:
	var next: Dictionary = manager.next_heat()
	if next.is_empty(): return
	if next.own:
		if not start_requested: return
		if not _flush_recovery(true):
			failure = "SPRINT_SAVE_FAILED"
			return
		start_requested = false
		heat = next
		_configure(game, _heat_riders(), game.SPRINT_MODE, false, false)
		_start_own(game, "own")
		return
	if not _flush_recovery(true):
		failure = "SPRINT_SAVE_FAILED"
		return
	heat = next
	var tournament: Dictionary = manager.state.active
	var mode: String = tournament.setup.get("ai_mode", "hybrid")
	var visible: bool = not start_requested and (heat.linked or mode == "realistic")
	var calculated: bool = mode == "fast" or (mode == "hybrid" and not heat.linked and heat.round in ["sixteenth", "eighth"])
	# Fast mode waits for the watch/skip choice on the relevant duels.
	if mode == "fast" and heat.linked and not start_requested and not skip:
		return
	if calculated:
		result = AIResult.calculated(tournament, heat)
		state = "save_heat"
		_commit_result(game)
	else:
		_start_ai(game, visible)

func _heat_riders() -> Array:
	var tournament: Dictionary = manager.state.active
	var ids: Array = heat.riders.duplicate()
	if ids[1] == tournament.player: ids.reverse()
	return ids.map(func(id: String) -> Dictionary: return tournament.entrants[id])

func watch(game: Node) -> void:
	var next: Dictionary = manager.next_heat()
	if is_instance_valid(display) and display.studio_busy: return
	if state != "recovery" or next.is_empty() or next.own or not _flush_recovery(true):
		return
	heat = next
	skip = false
	_start_ai(game, true)

func _start_ai(game: Node, visible: bool) -> void:
	if visible and is_instance_valid(display):
		display.play_studio(String(tr("EUROMAX_STUDIO_BEFORE")), func(): _begin_ai(game, true))
		return
	_begin_ai(game, visible)

func _begin_ai(game: Node, visible: bool) -> void:
	if state != "recovery" or heat.is_empty(): return
	watched_seconds = 0.0
	skip = not visible
	_configure(game, _heat_riders(), game.SPRINT_MODE, true, skip)
	game.start_state = "RACING"
	state = "ai"
	if not skip: display.broadcast(game)

func _advance_ai(game: Node, delta: float) -> void:
	var start := Time.get_ticks_usec()
	var burst := skip or start_requested
	var step_count := maxi(1, roundi(delta / STEP))
	if burst and is_instance_valid(display):
		skip = true
		display.end_broadcast()
	while true:
		game.clock += STEP
		game._advance_race(STEP)
		if game._all_riders_finished() or game.clock >= MAX_HEAT_SECONDS:
			break
		step_count -= 1
		if (not burst and step_count <= 0) or (burst and Time.get_ticks_usec() - start >= 5000):
			break
	if not burst:
		watched_seconds += delta
		# De winnaar rolt al uit terwijl de tweede nog naar de meet rijdt.
		game._update_coasting(delta)
		game._update_visuals(delta)
		display.update_camera(game, game.clock, delta)
	if game._all_riders_finished():
		result = _race_result(game, "simulated" if burst else "live")
		result.watched_s = watched_seconds
		if not burst and is_instance_valid(display):
			state = "coast"
			coast_left = COAST_SECONDS
			display.refresh()
			return
		state = "save_heat"
		var played := heat.duplicate()
		_commit_result(game)
		if not burst and failure.is_empty(): _studio_after(game, played)
	elif game.clock >= MAX_HEAT_SECONDS:
		failure = "SPRINT_SIMULATION_FAILED"

## Uitbollen na de finish: de renners rollen visueel door, de camera blijft volgen en de uitslag staat in beeld.
func _advance_coast(game: Node, delta: float) -> void:
	watched_seconds += delta
	game._update_coasting(delta)
	game._update_visuals(delta)
	display.update_camera(game, game.clock, delta)
	coast_left -= delta
	if coast_left <= 0.0 or skip:
		_finish_coast(game)

func _finish_coast(game: Node) -> void:
	result.watched_s = watched_seconds
	state = "save_heat"
	skip = false
	var played := heat.duplicate()
	_commit_result(game)
	if failure.is_empty(): _studio_after(game, played)

func _flush_recovery(force: bool) -> bool:
	if recovery_buffer <= 0.0 or (not force and recovery_buffer < 5.0):
		return true
	if not manager.recover(recovery_buffer):
		return false
	recovery_buffer = 0.0
	return true

func player_eliminated() -> bool:
	var event: Dictionary = manager.state.active
	for duel: Dictionary in event.duels.values():
		if duel.round in ["sixteenth", "eighth", "quarter"] and duel.loser == event.player:
			return true
	return false

func request_start(game: Node) -> void:
	if state in ["save_qualification", "save_heat"]:
		_commit_result(game)
	elif state == "preparing" and not prep_running:
		failure = ""
		_prepare_qualification.call_deferred(game)
	elif not failure.is_empty():
		failure = ""
		state = "recovery"
	else:
		start_requested = true

## Zendt de opgenomen manches van een duel opnieuw uit (mini-tv in de tornooiboom).
func request_replay(game: Node, duel_id: String) -> bool:
	if state != "recovery" or not playback.is_empty() or (is_instance_valid(display) and display.studio_busy): return false
	var duel: Dictionary = manager.state.active.duels.get(duel_id, {})
	var ids: Array[String] = []
	for item: Dictionary in duel.get("heats", []):
		var id := String(item.get("replay", ""))
		if Replay.exists(id): ids.append(id)
	if ids.is_empty(): return false
	ids.append_array(replay_queue)
	replay_queue = ids
	return true

func request_skip(game: Node) -> void:
	if is_instance_valid(display) and display.studio_busy:
		display.skip_studio()
	elif not playback.is_empty():
		playback.clear()
		display.end_broadcast()
	elif state == "recovery" and not replay_queue.is_empty():
		replay_queue.pop_front()
	else:
		skip = true
		if state == "recovery" and manager.state.active.setup.get("ai_mode") == "fast":
			_plan(game)

## Zodra alle duels van een ronde beslist zijn, komen de eigen manches van die ronde automatisch als herhaling.
func _queue_round_replays(played: Dictionary) -> void:
	if played.is_empty(): return
	var duels: Dictionary = manager.state.active.duels
	var stage := mini(Bracket.ROUNDS.find(played.round), 4)
	for duel: Dictionary in duels.values():
		if mini(Bracket.ROUNDS.find(duel.round), 4) == stage and String(duel.winner).is_empty():
			return
	for duel: Dictionary in duels.values():
		if mini(Bracket.ROUNDS.find(duel.round), 4) != stage: continue
		for item: Dictionary in duel.heats:
			var id := String(item.get("replay", ""))
			if not id.is_empty(): replay_queue.append(id)

func _queue_replays() -> void:
	replay_queue.clear()
	for duel_id in ["E1", "E2"]:
		for item: Dictionary in manager.state.active.duels[duel_id].heats:
			var id := String(item.get("replay", ""))
			if not id.is_empty(): replay_queue.append(id)

func _next_replay(game: Node) -> void:
	while not replay_queue.is_empty():
		var entry := replay.read(replay_queue.pop_front())
		if entry.is_empty() or entry.venue != game.venue.id: continue
		playback = entry
		_configure(game, entry.riders, game.SPRINT_MODE, false, false)
		game.start_state = "RACING"
		playback_index = 0
		playback_time = 0.0
		display.broadcast(game)
		return

func _advance_replay(game: Node, delta: float) -> void:
	recovery_buffer += delta
	var finish: float = minf(playback.finish[0], playback.finish[1])
	playback_time += delta * (0.4 if absf(playback_time - finish) < 1.3 else 1.0)
	var data: PackedFloat32Array = playback.frames
	if playback_time >= data[-Replay.STRIDE]:
		playback.clear()
		display.end_broadcast()
		return
	playback_index = replay.apply(game, data, playback_time, playback_index)
	game._update_visuals(delta)
	display.update_camera(game, playback_time, delta)

func leave(game: Node, archive: bool = false, return_to_menu: bool = true) -> bool:
	if not enabled(): return true
	if state == "coast":
		result.watched_s = watched_seconds
		state = "save_heat"
		skip = false
		_commit_result(game)
	if state in ["save_qualification", "save_heat"]:
		_commit_result(game)
		if state in ["save_qualification", "save_heat"]: return false
	if state == "ai":
		recovery_buffer += watched_seconds
		watched_seconds = 0.0
	if not _flush_recovery(true) or not session.checkpoint():
		failure = "SPRINT_SAVE_FAILED"
		return false
	var uploads := game.get_node("/root/ActivityUploads")
	var had_session: bool = not session.metadata.is_empty()
	var id := session.finish(uploads)
	if not session.metadata.is_empty() or (not id.is_empty() and not manager.link_session(id)):
		failure = "SPRINT_SAVE_FAILED"
		return false
	_publish_session(game, uploads, id, had_session)
	if not (manager.archive() if archive else manager.pause()):
		failure = "SPRINT_SAVE_FAILED"
		return false
	state = ""
	failure = ""
	replay_queue.clear()
	playback.clear()
	heat.clear()
	last_duel = ""
	skip = false
	start_requested = false
	if is_instance_valid(display):
		display.hide_stage()
		display.queue_free()
		display = null
	game.sprint_event.clear()
	game.sprint_first_ai = null
	if return_to_menu:
		game._reset()
		show_menu(game)
	return true

func show_menu(game: Node) -> void:
	if game.setup_panel != null: game.setup_panel.show_sprint_tournament()

## Zet de afgesloten tornooisessie op Strava (bij pauzeren, verlaten of afronden)
## en toont daarover een melding. Zonder vermogensdata is er geen activiteit.
func _publish_session(game: Node, uploads: Node, id: String, had_session: bool) -> void:
	if not had_session: return
	if id.is_empty():
		Notice.show_message(game, uploads, "SPRINT_STRAVA_NODATA")
		return
	# Zonder gekoppeld account blijft de vraag bij de rit staan; ze vertrekt zodra Strava gekoppeld is.
	uploads.request_upload(id, false)
	Notice.show_message(game, uploads, "SPRINT_STRAVA_QUEUED" if uploads.client.has_account() else "SPRINT_STRAVA_LATER")

# ---------- studio-zinnen (EuroMax Cycling) ----------
## De zin na een manche, afhankelijk van de stand in de reeks: de stand-up van de reporter, of na de finale het slot
## van de linker presentator in de studio.
func _studio_after(game: Node, played: Dictionary) -> void:
	if not is_instance_valid(display) or played.is_empty(): return
	var event: Dictionary = manager.state.active
	var duel: Dictionary = event.duels[played.duel]
	var decided := not String(duel.winner).is_empty()
	var key := "EUROMAX_STUDIO_FIRST"
	if decided:
		if duel.round == "gold": key = "EUROMAX_STUDIO_FINAL"
		elif duel.heats.size() <= 1: key = "EUROMAX_STUDIO_SINGLE"
		elif duel.heats.size() == 2: key = "EUROMAX_STUDIO_SWEEP"
		else: key = "EUROMAX_STUDIO_THIRD"
	elif duel.heats.size() >= 2:
		key = "EUROMAX_STUDIO_SECOND"
	if key == "EUROMAX_STUDIO_FIRST" and event.player in Bracket.riders(duel, event.duels, event.seeds):
		key += "_WON" if String(duel.heats[0].winner) == String(event.player) else "_LOST"
	var line := String(tr(key))
	var replays := not replay_queue.is_empty()
	if replays:
		# Na de finale eerst de herhaling aankondigen: het afscheid blijft het laatste woord.
		if key == "EUROMAX_STUDIO_FINAL": line = String(tr("EUROMAX_STUDIO_REPLAY")) + " " + line
		else:
			line += " " + String(tr("EUROMAX_STUDIO_REPLAY"))
			if event.phase != "cooldown": line += " " + String(tr("EUROMAX_STUDIO_NEXT_ROUND"))
	# Een beslist duel of een 1-1 is soms een gesprekje tussen de studio en de reporter.
	var turns: Array = Banter.exchange(line) if key != "EUROMAX_STUDIO_FINAL" and (decided or key == "EUROMAX_STUDIO_SECOND") else []
	display.play_studio(line, func(): display.end_broadcast(), 0 if key == "EUROMAX_STUDIO_FINAL" else PresenterSet.REPORTER, "", turns)
