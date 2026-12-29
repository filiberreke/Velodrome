extends CanvasLayer

const Style := preload("res://menu_theme.gd")
const RollerRoom := preload("res://sprint_tournament/sprint_roller_room.gd")
const BroadcastCamera := preload("res://sprint_tournament/sprint_broadcast_camera.gd")
const Overview := preload("res://sprint_tournament/sprint_overview.gd")
const RecoveryBar := preload("res://sprint_tournament/sprint_recovery_bar.gd")
const EuroMaxHud := preload("res://euromax/euromax_hud.gd")
const EuroMaxStudio := preload("res://euromax/euromax_studio.gd")
const PresenterSet := preload("res://euromax/presenters/presenter_set.gd")
const EuroMaxTicker := preload("res://euromax/euromax_ticker.gd")
const EuroMaxStyle := preload("res://euromax/euromax_style.gd")
const Bracket := preload("res://sprint_tournament/sprint_bracket.gd")
const Countries := preload("res://rennersboxen/race_countries.gd")
const Navigation := preload("res://ride_navigation.gd")
const SIDES := {"LEFT": SIDE_LEFT, "RIGHT": SIDE_RIGHT, "UP": SIDE_TOP, "DOWN": SIDE_BOTTOM}
const CAPTURE_SIZE := Vector2i(1280, 720)
const TV_SIZE := Vector2i(960, 540)
const FRAME_INTERVAL := 1.0 / 30.0

var game: Node3D
var controller
var root: Control
var picture: TextureRect
var tv: Control
var feed: TextureRect
var bar: RecoveryBar
var hud: EuroMaxHud
var hud_state := {}
var studio: EuroMaxStudio
## Studioshot (cabine + presentator) of logo-overgang bezig: de controller wacht dan met verder gaan.
var studio_busy := false
var studio_on := false
var studio_tween: Tween
var studio_callback := Callable()
var studio_callback_pending := false
var studio_suite: Node3D
## Eigen wereld met enkel de presentatoren voor een gebakken cabine; de piste wordt tijdens de studio niet getekend.
var presenter_set: PresenterSet
var watch_button: Button
var start_button: Button
var skip_button: Button
var end_button: Button
var table_button: Button
var viewport: SubViewport
var broadcast_camera: BroadcastCamera
var overview: AcceptDialog
var capture_in_progress := false
var capture_key := ""
var screen_box := Rect2(0.26, 0.06, 0.48, 0.48)
var pov := false
var shown := false
## Kader al eens op "Start volgende manche" gezet sinds de speler op de rollen kwam.
var focus_offered := false
var live := false
var render_credit := 0.0

func setup(owner_game: Node3D, owner_controller) -> void:
	game = owner_game
	controller = owner_controller
	layer = 12
	root = Control.new()
	root.theme = Style.create()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var matte := ColorRect.new()
	matte.color = Color("101829")
	matte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(matte)
	picture = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	root.add_child(picture)
	tv = Control.new()
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tv)
	var bezel := ColorRect.new()
	bezel.color = Color("071421")
	tv.add_child(bezel)
	bezel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	feed = TextureRect.new()
	feed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	feed.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tv.add_child(feed)
	feed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud = EuroMaxHud.new()
	tv.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	studio = EuroMaxStudio.new()
	tv.add_child(studio)
	studio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar = RecoveryBar.new()
	root.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_left = 20
	bar.offset_right = -20
	bar.offset_top = -18
	bar.offset_bottom = -18
	var actions := bar.actions
	start_button = _button(actions, "SPRINT_START_NEXT", func(): controller.request_start(game))
	watch_button = _button(actions, "SPRINT_WATCH", func(): controller.watch(game))
	skip_button = _button(actions, "SPRINT_SKIP", func(): controller.request_skip(game))
	_button(actions, "SPRINT_CAMERA", switch_camera)
	table_button = _button(actions, "SPRINT_OVERVIEW", _show_table)
	end_button = _button(actions, "SPRINT_SAVE_EXIT", _exit_stage)
	root.resized.connect(_layout)
	hide_stage()

func _button(parent: Node, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	# De gekozen knop wordt blauw met een gouden rand, zoals de tegels in het hoofdmenu: goed te zien vanop de fiets.
	var lit := Style.logo_card(Style.LOGO_BLUE, Style.TRACK_GOLD, 4, Style.NAVY, 10, 4, 12)
	for state in ["hover", "pressed", "focus"]: button.add_theme_stylebox_override(state, lit)
	for state in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	parent.add_child(button)
	return button

func show_stage() -> void:
	shown = true
	focus_offered = false
	root.show()
	end_broadcast()
	game.get_viewport().disable_3d = true
	if DisplayServer.get_name() != "headless" and presenter_set == null and not game.arena.simple_infield: PresenterSet.request()
	_build_picture()
	_layout()

func hide_stage() -> void:
	abort_studio(false)
	shown = false
	root.hide()
	_close_overview()
	end_broadcast()
	game.get_viewport().disable_3d = false

func _layout() -> void:
	if not is_instance_valid(root):
		return
	var ratio := minf(root.size.x / CAPTURE_SIZE.x, root.size.y / CAPTURE_SIZE.y)
	picture.size = Vector2(CAPTURE_SIZE) * ratio
	picture.position = (root.size - picture.size) * 0.5
	picture.visible = not pov
	var rect := Rect2(Vector2.ZERO, root.size) if pov else Rect2(picture.position + picture.size * screen_box.position, picture.size * screen_box.size)
	tv.position = rect.position
	tv.size = rect.size
	if is_instance_valid(studio):
		studio.reserve_px = _reserve()
		studio._rebuild(false)
	if is_instance_valid(hud) and not hud_state.is_empty():
		hud.show_state(hud_state, _reserve())
	_resize_broadcast()
	if shown:
		_build_picture()

func _reserve() -> float:
	return bar.get_combined_minimum_size().y + 28.0 if pov else 0.0

func switch_camera() -> void:
	pov = not pov
	_layout()

# ---------- knoppen van de Zwift Ride ----------
## Pijltjes verplaatsen het gele kader, A bevestigt, B sluit een venster.
func ride_action(key: String) -> void:
	var dialog := _open_dialog()
	if dialog != null and key == "B":
		dialog.hide()
		dialog.canceled.emit()
		return
	var items: Array[Control] = Navigation.controls(dialog if dialog != null else bar.actions)
	if dialog != null:
		for button: Button in [dialog.get_ok_button(), dialog.get_cancel_button() if dialog is ConfirmationDialog else null]:
			if button != null and button.visible and button not in items: items.append(button)
	if items.is_empty(): return
	var focused: Control = (dialog if dialog != null else get_viewport()).gui_get_focus_owner()
	if focused not in items: # De eerste druk toont enkel waar je staat.
		(dialog.get_ok_button() if dialog != null else _first_button()).grab_focus()
	elif SIDES.has(key):
		_next_button(focused, items, SIDES[key]).grab_focus()
	elif key == "A": focused.pressed.emit()

func _open_dialog() -> AcceptDialog:
	for i in range(root.get_child_count() - 1, -1, -1):
		var child := root.get_child(i)
		if child is AcceptDialog and child.visible and not child.is_queued_for_deletion(): return child
	return null

## Op dezelfde rij, en links of rechts voorbij het einde naar de vorige of volgende rij.
func _next_button(from: Control, items: Array[Control], side: int) -> Control:
	var next: Control = game.ride_navigation.neighbor(from, items, side)
	if next != from or side in [SIDE_TOP, SIDE_BOTTOM]: return next
	return items[clampi(items.find(from) + (1 if side == SIDE_RIGHT else -1), 0, items.size() - 1)]

## Verdwijnt de gekozen knop, dan gaat het kader naar een knop die niets start: een dubbele druk mag geen manche beginnen.
func _first_button() -> Button:
	if not focus_offered and start_button.visible and not start_button.disabled:
		focus_offered = true
		return start_button
	return table_button if table_button.visible else end_button.get_parent().get_child(end_button.get_index() - 2)

func _offer_focus() -> void:
	if not game.trainer_seen or not bar.is_visible_in_tree() or game._ride_context() != "rollers" or _open_dialog() != null: return
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not focused.is_visible_in_tree() or focused is BaseButton and focused.disabled: _first_button().grab_focus()

func broadcast(owner_game: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if viewport == null:
		viewport = SubViewport.new()
		viewport.world_3d = owner_game.get_world_3d()
		viewport.msaa_3d = owner_game.get_viewport().msaa_3d
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(viewport)
		broadcast_camera = BroadcastCamera.new()
		viewport.add_child(broadcast_camera)
	live = true
	render_credit = FRAME_INTERVAL
	# De arena laat beide presentatoren standaard praten; buiten de studiozinnen blijven ze stil.
	studio_suite = owner_game.arena.get_node_or_null("EuroMaxCyclingCommentaryBox") if owner_game.arena != null else null
	_studio_silence()
	_resize_broadcast()
	feed.texture = viewport.get_texture()

func _resize_broadcast() -> void:
	if not is_instance_valid(viewport):
		return
	var fullscreen_width := clampi(game.get_window().size.x, 1280, 1920)
	var width := fullscreen_width - posmod(fullscreen_width, 16)
	var quality := Vector2i(width, width * 9 / 16) if pov else TV_SIZE
	if viewport.size != quality:
		viewport.size = quality
		if live and not studio_on: viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	if is_instance_valid(presenter_set): presenter_set.resize(quality)

func end_broadcast() -> void:
	live = false
	if is_instance_valid(viewport): viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if is_instance_valid(feed): feed.texture = null

func update_camera(owner_game: Node3D, seconds: float, delta: float) -> void:
	if not live or owner_game.bikes.size() < 2: return
	render_credit += delta
	if render_credit + 0.000001 < FRAME_INTERVAL: return
	render_credit = fposmod(render_credit + 0.000001, FRAME_INTERVAL)
	broadcast_camera.follow_race(owner_game, seconds, not controller.playback.is_empty())
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	hud.update_live(owner_game, seconds)

func _build_picture() -> void:
	if DisplayServer.get_name() == "headless" or capture_in_progress or not shown:
		return
	var tournament: Dictionary = controller.manager.state.active
	if tournament.is_empty(): return
	var snapshot: Dictionary = tournament.entrants[tournament.player]
	var msaa: Viewport.MSAA = game.get_viewport().msaa_3d
	var key := "%s/%s/%s" % [game.venue.id, msaa, JSON.stringify([snapshot.jersey, snapshot.morphs])]
	if key == capture_key: return
	capture_in_progress = true
	var still := SubViewport.new()
	still.size = CAPTURE_SIZE
	still.own_world_3d = true
	still.msaa_3d = msaa
	still.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(still)
	var room := RollerRoom.new()
	still.add_child(room)
	room.build(game.venue.id, snapshot)
	still.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := still.get_texture().get_image()
	var projected := room.screen_rect(Vector2(still.size))
	if is_instance_valid(picture) and image != null and not image.is_empty():
		picture.texture = ImageTexture.create_from_image(image)
		if projected.has_area() and Rect2(Vector2.ZERO, Vector2.ONE).encloses(projected):
			screen_box = projected
	capture_key = key
	still.queue_free()
	capture_in_progress = false
	_layout()

func refresh() -> void:
	if not shown or controller.manager.state.active.is_empty(): return
	var event: Dictionary = controller.manager.state.active
	var next: Dictionary = controller.manager.next_heat()
	var cooldown: bool = event.phase == "cooldown"
	var bpm := "—" if game.trainer_heart_rate_bpm == null else str(roundi(game.trainer_heart_rate_bpm))
	var data := {"heading": tr("SPRINT_COOLDOWN") if cooldown else tr("SPRINT_RECOVERY"),
		"power": "%.0f" % game.watts, "cadence": str(roundi(game.cadence)) if game.cadence >= 0.0 and game.connected else "—", "heart": bpm, "gear": game.trainer_gear}
	if cooldown:
		var champion: Dictionary = event.entrants[event.standings[0]]
		data.merge({"one_caption": tr("SPRINT_BAR_FINAL_RANK"), "one_value": str(event.standings.find(event.player) + 1),
			"two_caption": tr("SPRINT_BAR_EVENT"), "two_chip": tr("SPRINT_TOURNAMENT"),
			"three_caption": String(tr("SPRINT_MEDAL_GOLD")).to_upper(), "three_flags": [champion.country], "three_text": String(champion.name)})
	else:
		var watched: float = controller.watched_seconds if controller.state in ["ai", "coast"] else 0.0
		var countdown := ceili(maxf(0.0, float(event.recovery) - controller.recovery_buffer - watched))
		data.merge({"one_caption": tr("SPRINT_BAR_REMAINING"), "one_value": "%d:%02d" % [countdown / 60, countdown % 60],
			"two_caption": tr("SPRINT_BAR_ROUND"), "two_chip": "", "three_caption": tr("SPRINT_BAR_SCORE"), "three_flags": [], "three_text": ""})
		if not next.is_empty():
			var own: Dictionary = event.duels[next.duel]
			data.two_chip = "%s · %s %d" % [tr("SPRINT_ROUND_" + String(next.round).to_upper()), tr("SPRINT_HEAT"), next.number]
			data.three_flags = next.riders.map(func(id: String) -> String: return String(event.entrants[id].country))
			data.three_text = "%d – %d" % [own.score[0], own.score[1]]
	bar.set_data(data)
	var error := String(controller.failure)
	bar.status.text = tr(error) if not error.is_empty() else (tr("SPRINT_PREPARING_QUALIFICATION") if controller.state == "preparing" else (tr("SPRINT_FINISHING_AI") if controller.state == "ai" and controller.skip else ""))
	bar.status.visible = not bar.status.text.is_empty()
	table_button.visible = not event.qualification.is_empty()
	var has_replay: bool = not controller.playback.is_empty()
	hud_state = _euromax_state(event, next, cooldown, has_replay)
	hud.show_state(hud_state, _reserve())
	start_button.visible = not cooldown and (event.phase == "knockout" or not error.is_empty())
	start_button.text = "SPRINT_RETRY" if not error.is_empty() else ("SPRINT_FINISH_REMAINING" if controller.player_eliminated() else "SPRINT_START_NEXT")
	start_button.disabled = controller.start_requested and error.is_empty()
	watch_button.visible = controller.state == "recovery" and not next.is_empty() and not next.own
	skip_button.visible = controller.state == "ai" and not controller.skip or controller.state == "coast" or watch_button.visible or has_replay or not controller.replay_queue.is_empty()
	end_button.text = "SPRINT_END_COOLDOWN" if cooldown else "SPRINT_SAVE_EXIT"

## Gegevens voor de EuroMax-uitzending: wat er nu in beeld is (live, herhaling of overzicht) en het nieuws.
func _euromax_state(event: Dictionary, next: Dictionary, cooldown: bool, has_replay: bool) -> Dictionary:
	var rounds: Array = []
	for round_id: String in Bracket.ROUNDS:
		for duel: Dictionary in event.duels.values():
			if duel.round == round_id:
				rounds.append(round_id)
				break
	var qualification := {}
	for row: Dictionary in event.qualification: qualification[row.id] = row
	var result := {"mode": "overview", "rounds": rounds, "riders": [], "score": [], "podium": [], "round_id": "", "round_text": tr("SPRINT_TOURNAMENT"), "heat_text": ""}
	var riders: Array = []
	var score: Array = []
	var round_id := ""
	var heat_number := 0
	if live and has_replay:
		var clip: Dictionary = controller.playback
		result.mode = "replay"
		round_id = String(clip.get("round", ""))
		heat_number = int(clip.get("heat", 0))
		for rider: Dictionary in clip.riders: riders.append(_euromax_rider(rider, qualification))
	elif live and not controller.heat.is_empty():
		result.mode = "live"
		var ids: Array = controller.heat.riders.duplicate()
		if ids[1] == event.player: ids.reverse()
		var duel: Dictionary = event.duels[controller.heat.duel]
		if controller.state == "coast" and controller.result.has("finish"):
			var times: Array = []
			for id: String in ids: times.append(float(controller.result.finish.get(id, -1.0)))
			result.finish = {"times": times, "winner": ids.find(String(controller.result.winner))}
		round_id = String(duel.round)
		heat_number = int(controller.heat.number)
		for id: String in ids:
			riders.append(_euromax_rider(event.entrants[id], qualification))
			score.append(duel.score[controller.heat.riders.find(id)])
	elif not cooldown and not next.is_empty():
		var duel: Dictionary = event.duels[next.duel]
		round_id = String(next.round)
		heat_number = int(next.number)
		for k in 2:
			riders.append(_euromax_rider(event.entrants[next.riders[k]], qualification))
			score.append(duel.score[k])
	if not round_id.is_empty():
		result.round_id = round_id
		result.round_text = tr("SPRINT_ROUND_" + round_id.to_upper())
		result.heat_text = "%s %d" % [tr("SPRINT_HEAT"), heat_number]
	if riders.size() == 2:
		result.riders = riders
		if result.mode != "replay": result.score = score
	var context := {"laps": 2 if event.setup.venue == "roubaix" else 3}
	if not event.qualification.is_empty():
		var fastest: Dictionary = event.qualification[0]
		context.fastest = event.entrants[fastest.id].name
		context.fastest_t = EuroMaxStyle.decimal(fastest.ms / 1000.0, 3)
	if cooldown:
		for i in mini(3, event.standings.size()):
			var entrant: Dictionary = event.entrants[event.standings[i]]
			result.podium.append({"name": entrant.name, "country": entrant.country})
		result.round_text = tr("SPRINT_TOURNAMENT")
		result.heat_text = tr("EUROMAX_FINAL_STANDINGS")
		context.winner = event.entrants[event.standings[0]].name
	elif riders.size() == 2:
		context.merge({"a": riders[0].short, "b": riders[1].short, "ca": riders[0].code, "cb": riders[1].code, "ra": riders[0].seed, "rb": riders[1].seed,
			"round": result.round_text, "n": heat_number})
		if score.size() == 2: context.merge({"sa": score[0], "sb": score[1]})
		if riders[0].seed == 0: context.erase("ra")
	result.ticker = EuroMaxTicker.lines(context)
	# Tussen twee wedstrijden toont de uitzending de tornooiboom met de afgelopen en de volgende wedstrijd.
	if result.mode == "overview" and not cooldown and not event.duels.is_empty():
		var names := {}
		for id: String in event.entrants: names[id] = {"name": event.entrants[id].name, "country": event.entrants[id].country}
		result.bracket = {"duels": event.duels, "seeds": event.seeds, "entrants": names, "player": event.player,
			"last": controller.last_duel, "next": String(next.get("duel", ""))}
	return result

func _euromax_rider(rider: Dictionary, qualification: Dictionary) -> Dictionary:
	var country := String(rider.get("country", ""))
	var code := String(Countries.CODES.find_key(country) if Countries.CODES.find_key(country) != null else "")
	var row: Dictionary = qualification.get(String(rider.get("id", "")), {})
	var subline := code
	if not row.is_empty():
		subline = String(tr("EUROMAX_QUALIFICATION")).replace("{code}", code).replace("{t}", EuroMaxStyle.decimal(row.ms / 1000.0, 3)).replace("{r}", str(row.seed))
	return {"name": String(rider.name), "short": EuroMaxStyle.display_name(String(rider.name)), "country": country, "code": code, "seed": int(row.get("seed", 0)), "subline": subline}

func _rider_caption(rider: Dictionary) -> String:
	var codes: Dictionary = preload("res://rennersboxen/race_countries.gd").CODES
	var country: Variant = codes.find_key(rider.country)
	return String(rider.name) if country == null else "%s · %s" % [rider.name, country]

func is_overview_open() -> bool:
	return is_instance_valid(overview) and overview.visible

func show_qualification_results() -> void:
	_show_table(true)

func _show_table(after_qualification: bool = false) -> void:
	if is_overview_open(): return
	overview = Overview.new()
	overview.build(controller.manager.state.active, root.size, after_qualification)
	root.add_child(overview)
	overview.replay_requested.connect(func(duel_id: String):
		if controller.request_replay(game, duel_id): _close_overview())
	overview.confirmed.connect(_close_overview)
	overview.canceled.connect(_close_overview)
	overview.close_requested.connect(_close_overview)
	overview.popup_centered()

func _close_overview() -> void:
	if not is_instance_valid(overview): return
	overview.hide()
	overview.queue_free()
	overview = null

func _exit_stage() -> void:
	var archive: bool = controller.manager.state.active.phase == "cooldown"
	if controller.state == "ai":
		var dialog := ConfirmationDialog.new()
		dialog.dialog_text = tr("SPRINT_LEAVE_LIVE")
		root.add_child(dialog)
		dialog.confirmed.connect(func(): controller.leave(game, archive); dialog.queue_free())
		dialog.canceled.connect(dialog.queue_free)
		dialog.popup_centered()
	else:
		controller.leave(game, archive)

# ---------- studioshots ----------
## Speelt een korte studio-overgang: logo-swirl op zwart, kort de hele cabine, dan de spreker in close-up die de zin
## zegt, en weer logo-swirl terug. `on_done` start wat daarna komt (bijv. de manche) terwijl de sluier nog wegtrekt.
## `speaker`: 0 = linker presentator, 1 = rechter, PresenterSet.REPORTER = stand-up in de mixed zone.
## `follow`: een tweede zin van de linker presentator, meteen erachter in dezelfde uitzending.
## `turns`: een gesprekje als [[zin, spreker], ...]; vervangt dan `line` en `speaker`.
func play_studio(line: String, on_done: Callable, speaker := 0, follow := "", turns: Array = []) -> void:
	studio_suite = game.arena.get_node_or_null("EuroMaxCyclingCommentaryBox") if game.arena != null else null
	if DisplayServer.get_name() == "headless" or not shown or not is_instance_valid(studio_suite) or game.arena.simple_infield or studio_busy:
		on_done.call()
		return
	studio_busy = true
	studio_callback = on_done
	studio_callback_pending = true
	if not live: broadcast(game)
	_prepare_set()
	if not turns.is_empty():
		line = turns[0][0]
		speaker = turns[0][1]
	var rest: Array = turns.slice(1)
	if not follow.is_empty(): rest.append([follow, 0])
	var speak := clampf(float(line.split(" ", false).size()) / 2.6 + 0.9, 2.8, 16.0)
	studio_tween = create_tween()
	_veil_in(studio_tween)
	studio_tween.tween_callback(_studio_enter.bind(line, speak, speaker))
	_veil_out(studio_tween)
	studio_tween.tween_interval(speak)
	studio_tween.tween_callback(_studio_silence)
	for turn: Array in rest:
		var next := clampf(float(String(turn[0]).split(" ", false).size()) / 2.6 + 0.9, 2.8, 16.0)
		studio_tween.tween_callback(_studio_follow.bind(turn[0], next, turn[1]))
		studio_tween.tween_interval(next)
		studio_tween.tween_callback(_studio_silence)
	_veil_in(studio_tween)
	studio_tween.tween_callback(_studio_exit)
	_veil_out(studio_tween)

func _veil_in(t: Tween) -> void:
	t.tween_method(studio.set_black, studio.get_black(), 1.0, 0.12)
	t.tween_method(studio.set_amount, 0.0, 1.0, 0.5)
	t.tween_interval(0.25)

func _veil_out(t: Tween) -> void:
	t.tween_method(studio.set_amount, 1.0, 0.0, 0.5)
	t.parallel().tween_method(studio.set_black, 1.0, 0.0, 0.4).set_delay(0.15)

## Laadt de set pas bij de eerste studiozin, zodat een tornooi zonder tv-beeld er niets voor betaalt.
func _prepare_set() -> void:
	if presenter_set == null:
		presenter_set = PresenterSet.new()
		add_child(presenter_set)
		presenter_set.build(viewport.size, viewport.msaa_3d)
	presenter_set.resize(viewport.size)

func _studio_enter(line: String, seconds: float, speaker: int) -> void:
	studio_on = true
	hud.visible = false
	studio.show_studio(line, speaker == PresenterSet.REPORTER)
	render_credit = 0.0
	# De sluier heeft vooraan nog ~0,5 s nodig; de zin loopt door tot het einde van de spreektijd.
	presenter_set.direct(line, seconds + 0.35, speaker)
	feed.texture = presenter_set.texture()

## Zonder sluier of totaalshot: het beeld snijdt meteen naar de volgende spreker.
func _studio_follow(line: String, seconds: float, speaker: int) -> void:
	studio.show_studio(line, speaker == PresenterSet.REPORTER)
	render_credit = 0.0
	presenter_set.direct(line, seconds, speaker, false)

func _studio_silence() -> void:
	if is_instance_valid(presenter_set): presenter_set.silence()
	if not is_instance_valid(studio_suite): return
	studio_suite.set_speaking(0, false)
	studio_suite.set_speaking(1, false)

## Terug naar het beeld van de piste.
func _studio_release() -> void:
	studio_on = false
	if is_instance_valid(presenter_set): presenter_set.stop()
	if live and is_instance_valid(feed) and is_instance_valid(viewport): feed.texture = viewport.get_texture()

func _studio_exit() -> void:
	_studio_release()
	hud.visible = true
	studio.hide_studio()
	studio_busy = false
	_studio_call_back()

func _studio_call_back() -> void:
	if not studio_callback_pending: return
	studio_callback_pending = false
	var action := studio_callback
	studio_callback = Callable()
	action.call()

## Slaat de studio over (Overslaan-knop): meteen door naar wat erna komt.
func skip_studio() -> void:
	abort_studio(true)

func abort_studio(run_callback: bool) -> void:
	if not studio_busy and not studio_on: return
	if studio_tween != null and studio_tween.is_valid(): studio_tween.kill()
	_studio_silence()
	_studio_release()
	studio_busy = false
	if is_instance_valid(hud): hud.visible = true
	if is_instance_valid(studio):
		studio.hide_studio()
		studio.set_amount(0.0)
		studio.set_black(0.0)
	if run_callback: _studio_call_back()
	else:
		studio_callback_pending = false
		studio_callback = Callable()

func _process(delta: float) -> void:
	if not studio_on or not live or not is_instance_valid(presenter_set): return
	render_credit += delta
	if render_credit + 0.000001 < FRAME_INTERVAL: return
	var elapsed := render_credit
	render_credit = fposmod(render_credit + 0.000001, FRAME_INTERVAL)
	presenter_set.advance(elapsed - render_credit)
