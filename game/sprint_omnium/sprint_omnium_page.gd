extends "res://sprint_tournament/sprint_page.gd"
## Hoofdpagina, instellingen en uitslagen van het sprint-omnium, in dezelfde opbouw als het sprinttornooi.

const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")
const Lines := preload("res://sprint_omnium/sprint_omnium_lines.gd")
const Table := preload("res://sprint_omnium/sprint_omnium_table.gd")
const EVENT_ART := {"kilo": 7, "elimination": 5, "keirin": 6}

func _init() -> void:
	manager = preload("res://sprint_omnium/sprint_omnium_manager.gd").new()

func _cloud_changed() -> void:
	pass # Het sprint-omnium wordt (nog) enkel lokaal bewaard.

func refresh() -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	if not error.is_empty(): body.add_child(menu.label(error, 18))
	if not result.is_empty():
		back_button.text = "SPRINT_RESULTS_TITLE"
		_result_page()
		return
	if view == "new" and not manager.state.active.is_empty(): view = "main"
	back_button.text = "SPRINT_OMNIUM" if view != "main" else "MENU_TOURNAMENTS"
	match view:
		"results": _results()
		"new": _new_tournament()
		_: _main()

func show_result(tournament: Dictionary) -> void:
	result = tournament.duplicate(true)
	view = "results"
	# De zichtbaarheidshook van de pagina zet zichzelf uitgesteld terug op de hoofdpagina; daarna pas tonen.
	(func():
		result = tournament.duplicate(true)
		view = "results"
		refresh()).call_deferred()

func _main() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var archive: Array = manager.state.archive
	var lines: Array[String] = []
	for tournament: Dictionary in archive.slice(0, 3): lines.append(_summary(tournament))
	if lines.is_empty(): lines.append(tr("SPRINT_OMNIUM_RESULTS_NONE"))
	_tile(row, "SPRINT_OMNIUM_RESULTS_CAPTION", "SPRINT_RESULTS_TITLE", lines, func(): view = "results"; refresh(), tr("SPRINT_RESULTS_COUNT") % archive.size())
	var active: Dictionary = manager.state.active
	if active.is_empty():
		_tile(row, "SPRINT_OMNIUM_FIELD", "SPRINT_OMNIUM_TILE_NEW", [tr("SPRINT_OMNIUM_TILE_DESCRIPTION")], func(): view = "new"; refresh(), tr("SPRINT_NEW_ACTION"))
		_programme(String(menu.venue_id), 12, {})
		return
	var detail: Array[String] = ["%s  ·  %d  ·  %d%%" % [Venues.resolved(active.setup.venue).display_name, active.entrants.size(), int(active.setup.strength)]]
	if active.phase == "cooldown": detail.append(tr("SPRINT_PHASE_COOLDOWN"))
	else:
		detail.append(tr("SPRINT_OMNIUM_TILE_PROGRESS") % [active.events.size(), Lines.title(active.events[-1].kind, float(active.geometry.lap_length_m))])
		if active.events.size() > 1:
			var sums := Rules.totals(active.order, active.events)
			detail.append("%s: %s" % [tr("SPRINT_OMNIUM_STANDING"), tr("SPRINT_OMNIUM_BAR_STANDING_VALUE") % [manager.standing().find(active.player) + 1, sums[active.player]]])
	_tile(row, "SPRINT_OMNIUM_CURRENT_CAPTION", "SPRINT_OMNIUM_CURRENT_TITLE", detail, _enter, tr("SPRINT_RESUME" if _started(active) else "SPRINT_OMNIUM_START"))
	_programme(String(active.setup.venue), active.entrants.size(), active)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	_button("SPRINT_STOP" if active.status != "completed" else "SPRINT_ARCHIVE", _confirm_archive, actions)

func _started(active: Dictionary) -> bool:
	return active.events[0].races.any(func(race: Dictionary) -> bool: return not race.result.is_empty())

## De vijf onderdelen met afstand en punten; wat gereden is krijgt de winnaar.
func _programme(venue: String, riders: int, active: Dictionary) -> void:
	var lap := float(Venues.resolved(venue).lap_length_m)
	body.add_child(menu.label("SPRINT_OMNIUM_PROGRAMME", 22))
	var row := HBoxContainer.new()
	row.name = "Programme"
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	for i in Rules.EVENTS.size():
		var kind: String = Rules.EVENTS[i]
		var done: bool = not active.is_empty() and i < active.events.size() and active.events[i].done
		var current: bool = not active.is_empty() and active.phase != "cooldown" and i == active.events.size() - 1
		var panel := PanelContainer.new()
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := Style.panel(Style.PALE if current else Style.PAPER, Style.BLUE if current else Style.LINE, 12, 10)
		if current: box.set_border_width_all(3)
		panel.add_theme_stylebox_override("panel", box)
		row.add_child(panel)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 5)
		panel.add_child(column)
		var art := TextureRect.new()
		art.texture = menu.previews[int(EVENT_ART.get(kind, menu.FLYING_LAP_INDEX if kind == "lap" else menu.SPRINT_INDEX))].get_texture()
		art.custom_minimum_size = Vector2(150, 118)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		column.add_child(art)
		var heading: Label = menu.label("%s  %s" % ["✓" if done else str(i + 1), Lines.title(kind, lap)], 21)
		heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(heading)
		var detail: Label = menu.label(_event_detail(kind, lap, riders), 16, Style.MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(detail)
		if done: column.add_child(menu.label("1. %s" % active.entrants[active.events[i].ranking[0]].name, 17, Style.BLUE))
		else: column.add_child(menu.label(tr("SPRINT_OMNIUM_POINTS_LINE") % "-".join(Rules.points_for(kind)), 16, Style.BLUE))
	var note: Label = menu.label("SPRINT_OMNIUM_POINTS_SOURCE", 16, Style.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(note)

func _event_detail(kind: String, lap: float, riders: int) -> String:
	var text := tr("SPRINT_OMNIUM_DETAIL_" + kind.to_upper())
	match kind:
		"lap": return text % (200 if Rules.lap_is_flying_200(lap) else roundi(lap))
		"elimination": return (text if Rules.elimination_interval(lap) == lap else tr("SPRINT_OMNIUM_DETAIL_ELIMINATION_HALF")) % Rules.laps(kind, lap, riders)
		"keirin": return text % roundi(Rules.laps(kind, lap, riders) * lap)
	return text

func _results() -> void:
	if not manager.state.archive.is_empty() or not manager.orphan_replays().is_empty(): _button("SPRINT_CLEANUP", _cleanup)
	if manager.state.archive.is_empty():
		body.add_child(menu.label("SPRINT_OMNIUM_RESULTS_NONE", 22, Style.MUTED))
		return
	for tournament: Dictionary in manager.state.archive:
		var date := ""
		if tournament.has("archived_at"): date = Time.get_datetime_string_from_unix_time(int(tournament.archived_at)).substr(0, 10) + "  ·  "
		var row := _button(date + _summary(tournament), func(): result = tournament.duplicate(true); refresh())
		row.custom_minimum_size.y = 64

func _result_page() -> void:
	body.add_child(menu.label(_summary(result), 24))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	body.add_child(columns)
	var left := Table.standing(result)
	left.size_flags_stretch_ratio = 1.05
	columns.add_child(left)
	var events := VBoxContainer.new()
	events.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	events.add_theme_constant_override("separation", 10)
	columns.add_child(events)
	# Kopie: de pagina wist `result` zodra ze opnieuw zichtbaar wordt.
	var shown := result.duplicate(true)
	for i in range(result.events.size() - 1, -1, -1):
		events.add_child(Table.event_card(result, result.events[i], func(film_id: String): menu.play_sprint_omnium_film(film_id, shown)))

func _new_tournament() -> void:
	if settings.is_empty():
		settings = {"venue": menu.venue_id, "strength": float(menu.difficulty_slider.value), "count": 12, "ai_mode": "hybrid", "category": "men", "random": false}
		settings.merge(manager.state.setup.duplicate(true), true)
	_setup()
	if not roster.is_empty(): _edit_roster()

func _setup() -> void:
	body.add_child(menu.label("SPRINT_OMNIUM_TILE_NEW", 30))
	var venues := preload("res://venues/venue_selector.gd").new()
	venues.tile_size = Vector2(300, 200)
	venues.selected_id = String(settings.venue)
	body.add_child(venues)
	venues.selected.connect(func(id: String): settings.venue = id; refresh.call_deferred())
	_choice("SPRINT_RIDERS", [["12", "SPRINT_OMNIUM_COUNT_12"], ["18", "SPRINT_OMNIUM_COUNT_18"]], Rules.COUNTS.find(int(settings.count)), func(i: int):
		settings.count = Rules.COUNTS[i]; roster.clear(); refresh())
	_programme(String(settings.venue), int(settings.count), {})
	_strength()
	_choice("SPRINT_AI", [["SPRINT_HYBRID", "SPRINT_OMNIUM_AI_HYBRID"], ["SPRINT_FAST", "SPRINT_OMNIUM_AI_FAST"], ["SPRINT_REALISTIC", "SPRINT_OMNIUM_AI_REALISTIC"]], AI_MODES.find(settings.ai_mode), func(i: int):
		settings.ai_mode = AI_MODES[i])
	_choice("SPRINT_CATEGORY", [["OMNIUM_CATEGORY_MEN", ""], ["OMNIUM_CATEGORY_WOMEN", ""], ["OMNIUM_CATEGORY_MIXED", ""]], ["men", "women", "mixed"].find(settings.category), func(i: int):
		settings.category = ["men", "women", "mixed"][i]; roster.clear())
	_choice("SPRINT_SELECTION", [["SPRINT_BEST", "SPRINT_BEST_DETAIL"], ["SPRINT_RANDOM", "SPRINT_RANDOM_DETAIL"]], int(settings.random), func(i: int):
		settings.random = i == 1; roster.clear())
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	body.add_child(actions)
	_button("SPRINT_GENERATE", _generate, actions)
	if not manager.state.archive.is_empty(): _button("SPRINT_PREVIOUS", _use_previous, actions)
	var start := _button("SPRINT_OMNIUM_START", _start, actions)
	Style.primary(start)
	start.custom_minimum_size = Vector2(310, 60)
	start.disabled = not roster.is_empty() and roster.size() != int(settings.count)

func _strength() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.panel(Style.PAPER, Style.LINE, 16, 12))
	body.add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var title: Label = menu.label(tr("RACE_AI_STRENGTH") % int(settings.strength), 20)
	column.add_child(title)
	var slider := HSlider.new()
	slider.min_value = 40
	slider.max_value = 120
	slider.step = 5
	slider.value = settings.strength
	slider.custom_minimum_size = Vector2(280, 30)
	column.add_child(slider)
	slider.value_changed.connect(func(value: float):
		settings.strength = value
		title.text = tr("RACE_AI_STRENGTH") % int(value))

func _enter() -> void:
	var game = menu.avatar_game
	if game.sprint_omnium_controller.enter(game, manager): return
	error = game.sprint_omnium_controller.failure
	refresh()
