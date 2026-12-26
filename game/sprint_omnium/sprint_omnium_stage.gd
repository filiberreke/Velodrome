extends "res://sprint_tournament/sprint_recovery.gd"
## De rollen met de tv tijdens het sprint-omnium. Beeld, balk, studio en camerawissel zijn die van het sprinttornooi;
## hier staat wat er op de balk en in de EuroMax-uitzending verschijnt.

const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")
const Lines := preload("res://sprint_omnium/sprint_omnium_lines.gd")
const FieldCamera := preload("res://sprint_omnium/sprint_omnium_camera.gd")
const OmniumOverview := preload("res://sprint_omnium/sprint_omnium_overview.gd")
const PANEL_SECONDS := 8.0

var panel_key := ""
var panel_since := 0

func broadcast(owner_game: Node3D) -> void:
	if DisplayServer.get_name() == "headless": return
	if viewport == null:
		viewport = SubViewport.new()
		viewport.world_3d = owner_game.get_world_3d()
		viewport.msaa_3d = owner_game.get_viewport().msaa_3d
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(viewport)
		broadcast_camera = FieldCamera.new()
		viewport.add_child(broadcast_camera)
	super.broadcast(owner_game)
	refresh()

func update_camera(owner_game: Node3D, seconds: float, delta: float) -> void:
	if not live or owner_game.bikes.is_empty(): return
	render_credit += delta
	if render_credit + 0.000001 < FRAME_INTERVAL: return
	render_credit = fposmod(render_credit + 0.000001, FRAME_INTERVAL)
	var replaying: bool = not controller.playback.is_empty()
	var line := -1.0
	var focus := -1
	if owner_game.race_mode == 2:
		if replaying:
			var segment: Dictionary = controller.playback.segments[controller.segment_index]
			focus = int(segment.get("focus", -1))
			if focus >= 0: line = roundf((owner_game.distances[focus] + 12.0) / float(controller.playback.interval_m)) * float(controller.playback.interval_m)
		elif owner_game.elimination_rules.remaining_count() > 2: line = owner_game.elimination_rules.next_line_m
	broadcast_camera.follow_field(owner_game, seconds, line, focus)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	hud.update_live(owner_game, seconds)
	if hud_state.get("order_slots", 0) > 0: hud.update_order(_live_order(owner_game))

## Korte logo-overgang tussen twee fragmenten van een herhaling; `swap` loopt terwijl het beeld zwart is.
func flash(swap: Callable) -> void:
	if DisplayServer.get_name() == "headless" or not shown:
		swap.call()
		return
	var tween := create_tween()
	tween.tween_method(studio.set_black, 0.0, 1.0, 0.12)
	tween.parallel().tween_method(studio.set_amount, 0.0, 1.0, 0.3)
	tween.tween_interval(0.15)
	tween.tween_callback(swap)
	tween.tween_method(studio.set_amount, 1.0, 0.0, 0.3)
	tween.parallel().tween_method(studio.set_black, 1.0, 0.0, 0.3).set_delay(0.1)

func refresh() -> void:
	if not shown or controller.manager.state.active.is_empty(): return
	var active: Dictionary = controller.manager.state.active
	var next: Dictionary = controller.manager.next_heat()
	var cooldown: bool = active.phase == "cooldown"
	var replaying: bool = not controller.playback.is_empty()
	_refresh_bar(active, next, cooldown)
	hud_state = _broadcast_state(active, next, cooldown, replaying)
	hud.show_state(hud_state, _reserve())
	var error := String(controller.failure)
	bar.status.text = tr(error) if not error.is_empty() else (tr("SPRINT_FINISHING_AI") if controller.state == "ai" and (controller.skip or controller.prelude) else "")
	bar.status.visible = not bar.status.text.is_empty()
	table_button.show()
	start_button.visible = not cooldown or not error.is_empty()
	start_button.disabled = controller.start_requested and error.is_empty()
	if not error.is_empty(): start_button.text = "SPRINT_RETRY"
	elif not next.is_empty() and next.own and controller.state == "recovery": start_button.text = tr("SPRINT_OMNIUM_START_OWN") % _race_title(active, next)
	else: start_button.text = "SPRINT_OMNIUM_TO_OWN" if _own_race_ahead(active) else "SPRINT_OMNIUM_TO_END"
	watch_button.visible = controller.state == "recovery" and not next.is_empty() and not next.own and not replaying
	skip_button.visible = studio_busy or replaying or controller.state == "coast" or (controller.state == "ai" and not controller.skip) or not controller.replay_queue.is_empty() or watch_button.visible
	end_button.text = "SPRINT_END_COOLDOWN" if cooldown else "SPRINT_SAVE_EXIT"

func _own_race_ahead(active: Dictionary) -> bool:
	if active.phase == "cooldown": return false
	if active.events.size() < Rules.EVENTS.size(): return true
	return active.events[-1].races.any(func(race: Dictionary) -> bool: return race.result.is_empty() and active.player in race.riders and race.id != controller.heat.get("id", ""))

func _race_title(active: Dictionary, race: Dictionary) -> String:
	var title := Lines.title(race.kind, float(active.geometry.lap_length_m))
	var round_name := Lines.round_title(race)
	return title if round_name.is_empty() else "%s · %s" % [title, round_name]

func _refresh_bar(active: Dictionary, next: Dictionary, cooldown: bool) -> void:
	var bpm := "—" if game.trainer_heart_rate_bpm == null else str(roundi(game.trainer_heart_rate_bpm))
	var sums := Rules.totals(active.order, active.events)
	var standing: Array = active.standings if cooldown else controller.manager.standing()
	var data := {"heading": tr("SPRINT_COOLDOWN") if cooldown else tr("SPRINT_RECOVERY"), "power": "%.0f" % game.watts,
		"cadence": str(roundi(game.cadence)) if game.cadence >= 0.0 and game.connected else "—", "heart": bpm, "gear": game.trainer_gear}
	if cooldown:
		var champion: Dictionary = active.entrants[standing[0]]
		data.merge({"one_caption": tr("SPRINT_BAR_FINAL_RANK"), "one_value": str(standing.find(active.player) + 1),
			"two_caption": tr("SPRINT_BAR_EVENT"), "two_chip": tr("SPRINT_OMNIUM"),
			"three_caption": String(tr("SPRINT_MEDAL_GOLD")).to_upper(), "three_flags": [champion.country], "three_text": String(champion.name)})
	else:
		var watched: float = controller.watched_seconds if controller.state in ["ai", "coast"] else 0.0
		var countdown := ceili(maxf(0.0, float(active.recovery) - controller.recovery_buffer - watched))
		var current: Dictionary = controller.heat if not controller.heat.is_empty() else next
		data.merge({"one_caption": tr("SPRINT_BAR_REMAINING"), "one_value": "%d:%02d" % [countdown / 60, countdown % 60],
			"two_caption": "%s %d / %d" % [tr("SPRINT_OMNIUM_BAR_EVENT"), active.events.size(), Rules.EVENTS.size()],
			"two_chip": Lines.title(active.events[-1].kind, float(active.geometry.lap_length_m)), "three_flags": [], "three_text": ""})
		if active.events.size() > 1:
			data.three_caption = tr("SPRINT_OMNIUM_BAR_STANDING")
			data.three_text = tr("SPRINT_OMNIUM_BAR_STANDING_VALUE") % [standing.find(active.player) + 1, sums[active.player]]
		elif not current.is_empty():
			data.three_caption = tr("SPRINT_OMNIUM_BAR_ON_TRACK" if not controller.heat.is_empty() else "SPRINT_OMNIUM_BAR_NEXT")
			data.three_text = tr("SPRINT_OMNIUM_BAR_YOU") if current.riders[0] == active.player else _short_name(active, current.riders[0])
	bar.set_data(data)

func _short_name(active: Dictionary, id: String) -> String:
	return EuroMaxStyle.display_name(String(active.entrants[id].name))

# ---------- EuroMax ----------
func _broadcast_state(active: Dictionary, next: Dictionary, cooldown: bool, replaying: bool) -> Dictionary:
	var lap := float(active.geometry.lap_length_m)
	var result := {"mode": "overview", "riders": [], "score": [], "podium": [], "round_text": tr("SPRINT_OMNIUM"), "heat_text": "", "ticker": Lines.ticker(active)}
	if live and replaying:
		var clip: Dictionary = controller.playback
		var segment: Dictionary = clip.segments[mini(controller.segment_index, clip.segments.size() - 1)]
		result.mode = "replay"
		result.round_text = Lines.title(clip.kind, lap)
		result.heat_text = String(tr(String(segment.label))).replace("{n}", EuroMaxStyle.surname(String(segment.arg)) if clip.kind == "elimination" and segment.has("focus") else String(segment.arg)) if not String(segment.label).is_empty() else ""
		_live_layout(result, active, clip.kind, clip.riders, true, clip.get("length_m", 1000.0))
		return result
	if live and not controller.heat.is_empty() and controller.state in ["ai", "coast"]:
		var race: Dictionary = controller.heat
		result.mode = "live"
		result.round_text = Lines.title(race.kind, lap)
		result.heat_text = Lines.round_title(race)
		if race.kind in Rules.TIMED:
			var rides: Array = active.events[-1].races.map(func(other: Dictionary) -> String: return other.id)
			result.heat_text = "%d / %d" % [rides.find(race.id) + 1, rides.size()]
		var riders: Array = controller._heat_riders()
		_live_layout(result, active, race.kind, riders, false, game._race_length())
		if controller.state == "coast" and not controller.result.is_empty(): _finish_layout(result, active, race, riders)
		return result
	_panel(result, active, next, cooldown)
	return result

func _live_layout(result: Dictionary, active: Dictionary, kind: String, riders: Array, replaying: bool, length_m: float) -> void:
	if kind in Rules.TIMED:
		var rider: Dictionary = riders[0]
		var best := {} if replaying else Lines.best_time(active.events[-1])
		result.solo = {"name": rider.name, "country": rider.country, "subline": _subline(active, rider), "length_m": length_m,
			"best_name": active.entrants[best.id].name if not best.is_empty() else "", "best_text": Lines.time_text(best.seconds) if not best.is_empty() else "", "best_s": best.get("seconds", 0.0)}
	elif riders.size() == 2:
		for rider: Dictionary in riders:
			result.riders.append({"name": rider.name, "short": EuroMaxStyle.display_name(String(rider.name)), "country": rider.country, "code": "", "seed": 0, "subline": _subline(active, rider)})
	else: result.order_slots = 6

func _subline(active: Dictionary, rider: Dictionary) -> String:
	var country := String(rider.get("country", ""))
	var code: Variant = Countries.CODES.find_key(country)
	if active.events.size() < 2 or not active.entrants.has(rider.get("id", "")): return String(code) if code != null else country
	var sums := Rules.totals(active.order, active.events)
	var place: int = active.events[-1].start.find(rider.id) + 1
	return "%s · %s" % [code if code != null else country, tr("SPRINT_OMNIUM_BAR_STANDING_VALUE") % [place, sums[rider.id]]]

func _finish_layout(result: Dictionary, active: Dictionary, race: Dictionary, riders: Array) -> void:
	var outcome: Dictionary = controller.result
	if race.kind in Rules.TIMED:
		var seconds := float(outcome.times[race.riders[0]])
		var best := Lines.best_time(active.events[-1])
		var place := 1
		for other: Dictionary in active.events[-1].races:
			if not other.result.is_empty() and float(other.result.times[other.riders[0]]) < seconds: place += 1
		var gap := "" if best.is_empty() else ("%s%s" % ["+" if seconds >= float(best.seconds) else "−", EuroMaxStyle.decimal(absf(seconds - float(best.seconds)), 3)])
		result.solo.finish = {"seconds": seconds, "text": Lines.time_text(seconds), "place": place, "gap": gap}
	elif riders.size() == 2:
		var times: Array = []
		for rider: Dictionary in riders: times.append(float(outcome.times[rider.id]))
		result.finish = {"times": times, "winner": 0 if outcome.order[0] == riders[0].id else 1}
	else:
		result.order_slots = 0
		result.group_result = {"title": tr("SPRINT_OMNIUM_RESULT_OF") % (Lines.round_title(race) if race.kind == "keirin" else Lines.title(race.kind)), "rows": _result_rows(active, race, outcome, 6)}

func _result_rows(active: Dictionary, race: Dictionary, outcome: Dictionary, limit: int) -> Array:
	var rows: Array = []
	var best := float(outcome.times[outcome.order[0]])
	for i in mini(limit, outcome.order.size()):
		var id: String = outcome.order[i]
		var value := Lines.time_text(best) if i == 0 else "+" + EuroMaxStyle.decimal(maxf(0.0, float(outcome.times[id]) - best), 3)
		if race.kind == "elimination": value = Lines.time_text(best) if i == 0 else ("+" + EuroMaxStyle.decimal(maxf(0.0, float(outcome.times[id]) - best), 3) if i == 1 else tr("SPRINT_OMNIUM_OUT"))
		# Keirin: het klassement volgt de tijden, dus elke renner toont zijn eigen tijd.
		if race.kind == "keirin": value = Lines.time_text(float(outcome.times[id]))
		rows.append({"place": i + 1, "name": active.entrants[id].name, "country": active.entrants[id].country, "value": value, "own": id == active.player, "through": i == 0})
	return rows

func _live_order(owner_game: Node3D) -> Array:
	var indices: Array[int] = []
	for i in owner_game.rider_count:
		if owner_game.race_mode != 2 or owner_game.finish_times[i] < 0.0: indices.append(i)
	if indices.is_empty(): return []
	indices.sort_custom(func(a: int, b: int) -> bool: return FieldCamera.progress_of(owner_game, a) > FieldCamera.progress_of(owner_game, b))
	if not controller.playback.is_empty() and owner_game.race_mode == 2:
		indices.assign(indices.filter(func(i: int) -> bool: return owner_game.bikes[i].visible))
	var rows: Array = []
	for rank in mini(6, indices.size()):
		var identity: Dictionary = owner_game.rider_identities[indices[rank]]
		var gap := FieldCamera.progress_of(owner_game, indices[0]) - FieldCamera.progress_of(owner_game, indices[rank])
		rows.append({"name": EuroMaxStyle.surname(String(identity.name)), "country": String(identity.country), "gap": "" if rank == 0 or roundi(gap) == 0 else "-%d m" % roundi(gap)})
	return rows

## Tussen twee wedstrijden wisselen uitslag, klassement en keirintabel elkaar af.
func _panel(result: Dictionary, active: Dictionary, next: Dictionary, cooldown: bool) -> void:
	var lap := float(active.geometry.lap_length_m)
	var key := "%s/%d" % [controller.last_duel, active.events.size()]
	if key != panel_key:
		panel_key = key
		panel_since = Time.get_ticks_msec()
	var event: Dictionary = active.events[-1]
	var panels: Array[Callable] = []
	var started: bool = event.races.any(func(race: Dictionary) -> bool: return not race.result.is_empty())
	if cooldown:
		panels.append(func(): result.board = standing_board(active))
		panels.append(func(): result.board = event_board(active, event))
	elif started:
		if event.kind == "keirin": panels.append(func(): result.grid = keirin_grid(active, event, String(next.get("id", ""))))
		else: panels.append(func(): result.board = event_board(active, event))
		if active.events.size() > 1: panels.append(func(): result.board = standing_board(active))
	else:
		if active.events.size() > 1:
			panels.append(func(): result.board = event_board(active, active.events[-2]))
			panels.append(func(): result.board = standing_board(active))
		if event.kind == "keirin": panels.append(func(): result.grid = keirin_grid(active, event, String(next.get("id", ""))))
		else: panels.append(func(): result.board = event_board(active, event))
	var index := int((Time.get_ticks_msec() - panel_since) / 1000.0 / PANEL_SECONDS) % panels.size()
	panels[index].call()
	result.round_text = Lines.title(event.kind, lap) if not cooldown else tr("SPRINT_OMNIUM")
	result.heat_text = tr("EUROMAX_FINAL_STANDINGS") if cooldown else "%d / %d" % [active.events.size(), Rules.EVENTS.size()]

static func standing_board(active: Dictionary) -> Dictionary:
	var sums := Rules.totals(active.order, active.events)
	var rows: Array = []
	var order := Rules.standings(active.order, active.events)
	for i in order.size():
		var id: String = order[i]
		rows.append({"place": i + 1, "name": active.entrants[id].name, "country": active.entrants[id].country, "own": id == active.player,
			"value": "%d %s" % [sums[id], TranslationServer.translate("SPRINT_OMNIUM_POINTS_SHORT")]})
	var done: int = active.events.filter(func(event: Dictionary) -> bool: return event.done).size()
	return {"title": TranslationServer.translate("SPRINT_OMNIUM_STANDING"), "note": "%d / %d" % [done, Rules.EVENTS.size()], "rows": rows}

## Uitslag, tussenstand of startlijst van een onderdeel.
static func event_board(active: Dictionary, event: Dictionary) -> Dictionary:
	var lap := float(active.geometry.lap_length_m)
	var title := Lines.title(event.kind, lap)
	var rows := event_rows(active, event)
	var started: bool = event.races.any(func(race: Dictionary) -> bool: return not race.result.is_empty())
	var key := "SPRINT_OMNIUM_RESULT_OF" if event.done else ("SPRINT_OMNIUM_PROVISIONAL" if started else "SPRINT_OMNIUM_STARTLIST")
	return {"title": String(TranslationServer.translate(key)) % title, "note": "", "rows": rows}

static func event_rows(active: Dictionary, event: Dictionary) -> Array:
	var rows: Array = []
	var make := func(id: String, place: int, value: String) -> Dictionary:
		var gained := int(event.points.get(id, 0))
		return {"id": id, "place": place, "name": active.entrants[id].name, "country": active.entrants[id].country, "own": id == active.player,
			"value": value, "extra": "+%d" % gained if event.done and gained > 0 else ("0" if event.done else "")}
	if event.kind in Rules.TIMED:
		var ridden: Array = event.races.filter(func(race: Dictionary) -> bool: return not race.result.is_empty())
		ridden.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.result.times[a.riders[0]]) < float(b.result.times[b.riders[0]]))
		if event.done:
			ridden.clear()
			for id: String in event.ranking:
				for race: Dictionary in event.races:
					if race.riders[0] == id: ridden.append(race)
		var best := 0.0
		for i in ridden.size():
			var time := float(ridden[i].result.times[ridden[i].riders[0]])
			if i == 0: best = time
			rows.append(make.call(ridden[i].riders[0], i + 1, Lines.time_text(time) if i == 0 else "+" + EuroMaxStyle.decimal(time - best, 3)))
		for race: Dictionary in event.races:
			if race.result.is_empty(): rows.append(make.call(race.riders[0], 0, ""))
		return rows
	if event.kind == "keirin":
		# Eén klassement op gereden tijd over alle reeksen; wie nog moet rijden staat onderaan.
		var times := {}
		for race: Dictionary in event.races:
			for id: String in race.result.get("order", []): times[id] = float(race.result.times[id])
		var ranked: Array = event.ranking.duplicate() if event.done else times.keys()
		if not event.done: ranked.sort_custom(func(a: String, b: String) -> bool: return times[a] < times[b])
		for i in ranked.size():
			var time: float = times[ranked[i]]
			rows.append(make.call(ranked[i], i + 1, Lines.time_text(time) if i == 0 else "+" + EuroMaxStyle.decimal(time - float(times[ranked[0]]), 3)))
		for id: String in event.start:
			if not times.has(id): rows.append(make.call(id, 0, ""))
		return rows
	if event.done:
		for i in event.ranking.size(): rows.append(make.call(event.ranking[i], i + 1, _race_value(event, event.ranking[i])))
		return rows
	if event.kind == "sprint":
		for i in range(event.races.size() - 1, -1, -1):
			var race: Dictionary = event.races[i]
			var ids: Array = race.riders if race.result.is_empty() else race.result.order
			for j in 2: rows.append(make.call(ids[j], int(race.place) + j if not race.result.is_empty() else 0, "" if not race.result.is_empty() else Lines.round_title(race)))
		return rows
	for id: String in event.start: rows.append(make.call(id, 0, ""))
	return rows

static func _race_value(event: Dictionary, id: String) -> String:
	for i in range(event.races.size() - 1, -1, -1):
		var race: Dictionary = event.races[i]
		if race.result.is_empty() or id not in race.result.order: continue
		var place: int = race.result.order.find(id)
		if event.kind == "elimination" and place > 1: return String(TranslationServer.translate("SPRINT_OMNIUM_OUT"))
		return Lines.time_text(float(race.result.times[id])) if place == 0 else "+" + EuroMaxStyle.decimal(maxf(0.0, float(race.result.times[id]) - float(race.result.times[race.result.order[0]])), 3)
	return ""

func keirin_grid(active: Dictionary, event: Dictionary, next_id: String) -> Dictionary:
	var by_round := {}
	for race: Dictionary in event.races:
		var rows: Array = []
		var ids: Array = race.riders if race.result.is_empty() else race.result.order
		for i in ids.size():
			var id: String = ids[i]
			rows.append({"name": active.entrants[id].name, "country": active.entrants[id].country, "own": id == active.player,
				"place": i + 1 if not race.result.is_empty() else 0, "through": not race.result.is_empty() and i == 0})
		if not by_round.has(0): by_round[0] = []
		by_round[0].append({"id": race.id, "title": Lines.round_title(race), "mark": "next" if race.id == next_id else ("last" if race.id == controller.last_duel else ""), "from": [], "rows": rows})
	return {"title": Lines.title("keirin"), "columns": [by_round[0]] if by_round.has(0) else []}

# ---------- overzicht en verlaten ----------
func _show_table(_after_qualification: bool = false) -> void:
	if is_overview_open(): return
	overview = OmniumOverview.new()
	overview.build_omnium(controller.manager.state.active, root.size)
	root.add_child(overview)
	overview.replay_requested.connect(func(film_id: String):
		if controller.request_replay(game, film_id): _close_overview())
	overview.confirmed.connect(_close_overview)
	overview.canceled.connect(_close_overview)
	overview.close_requested.connect(_close_overview)
	overview.popup_centered()

func _exit_stage() -> void:
	var archive: bool = controller.manager.state.active.phase == "cooldown"
	if controller.state != "ai" or controller.own_rest:
		controller.leave(game, archive)
		return
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = tr("SPRINT_OMNIUM_LEAVE_OWN")
	root.add_child(dialog)
	dialog.confirmed.connect(func(): dialog.queue_free(); controller.leave(game, archive))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()
