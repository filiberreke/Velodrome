extends VBoxContainer

const Style := preload("res://menu_theme.gd")
const Roster := preload("res://sprint_tournament/sprint_roster.gd")
const Bracket := preload("res://sprint_tournament/sprint_bracket.gd")
const Venues := preload("res://venues/venue_catalog.gd")
const PRESETS := ["worlds", "short", "best_of_three", "custom"]
const DISCIPLINES := ["flying_200", "flying_lap"]
const DRAFT_COUNTS := [8, 16, 28]
const AI_MODES := ["hybrid", "fast", "realistic"]

var menu
var manager := preload("res://sprint_tournament/sprint_manager.gd").new()
var catalog := preload("res://omnium/omnium_catalog.gd").new()
var settings := {}
var roster: Array[Dictionary] = []
var body: VBoxContainer
var back_button: Button
var advanced := false
var result := {}
var error := ""
var picker_layer: CanvasLayer
var cloud_digest := ""
## "main", "results" of "new".
var view := "main"

func _ready() -> void:
	manager.load_session()
	get_node("/root/AccountSync").changed.connect(_cloud_changed)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	add_child(scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	back_button = _button("MENU_TOURNAMENTS", _back, self)
	visibility_changed.connect(func():
		if is_visible_in_tree() and (view != "main" or not result.is_empty()):
			view = "main"
			result.clear()
			refresh.call_deferred())

func refresh() -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	if not error.is_empty(): body.add_child(menu.label(error, 18))
	if not result.is_empty():
		back_button.text = "SPRINT_RESULTS_TITLE"
		preload("res://sprint_tournament/sprint_table.gd").fill(body, result)
		return
	var active: bool = not manager.state.active.is_empty()
	if view == "new" and active: view = "main"
	back_button.text = "SPRINT_TOURNAMENT" if view != "main" else "MENU_TOURNAMENTS"
	match view:
		"results": _results()
		"new": _new_tournament()
		_: _main()

## Hoofdpagina: twee tegels, de uitslagen en het huidige (of een nieuw) tornooi.
func _main() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var archive: Array = manager.state.archive
	var finished := archive.size()
	var lines: Array[String] = []
	for tournament: Dictionary in archive.slice(0, 3): lines.append(_summary(tournament))
	if lines.is_empty(): lines.append(tr("SPRINT_RESULTS_NONE"))
	_tile(row, "SPRINT_RESULTS_CAPTION", "SPRINT_RESULTS_TITLE", lines, func(): view = "results"; refresh(), tr("SPRINT_RESULTS_COUNT") % finished)
	var active: Dictionary = manager.state.active
	if active.is_empty():
		_tile(row, "SPRINT_TILE_FIELD", "SPRINT_TILE_NEW", [tr("SPRINT_TILE_DESCRIPTION")], func(): view = "new"; refresh(), tr("SPRINT_NEW_ACTION"))
	else:
		var phase: String = active.phase
		var detail: Array[String] = ["%s  ·  %d  ·  %d%%" % [Venues.resolved(active.setup.venue).display_name, active.entrants.size(), int(active.setup.strength)]]
		var next: Dictionary = manager.next_heat()
		if phase == "qualification": detail.append(tr("SPRINT_PHASE_QUALIFICATION"))
		elif phase == "cooldown": detail.append(tr("SPRINT_PHASE_COOLDOWN"))
		elif not next.is_empty(): detail.append(tr("SPRINT_NEXT_UP") % [tr("SPRINT_ROUND_" + String(next.round).to_upper()), tr("SPRINT_HEAT"), int(next.number)])
		_tile(row, "SPRINT_CURRENT_CAPTION", "SPRINT_CURRENT_TITLE", detail, _enter, tr("SPRINT_START_QUALIFICATION" if phase == "qualification" else "SPRINT_RESUME"))
		var actions := HBoxContainer.new()
		body.add_child(actions)
		_button("SPRINT_STOP" if active.status != "completed" else "SPRINT_ARCHIVE", _confirm_archive, actions)
	_render_cloud()

func _summary(tournament: Dictionary) -> String:
	var text := "%s  ·  %d  ·  %s" % [Venues.resolved(tournament.setup.venue).display_name, tournament.entrants.size(), tr("SPRINT_ARCHIVE_" + String(tournament.status).to_upper())]
	if not tournament.standings.is_empty():
		var rank: int = tournament.standings.find(tournament.player) + 1
		if rank > 0: text += "  ·  " + tr("SPRINT_FINAL_RANK") % rank
	return text

## Grote tegel in dezelfde stijl als de tornooitegels in het hoofdmenu.
func _tile(parent: Node, caption: String, title: String, lines: Array, action: Callable, footer: String) -> Button:
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(0, 330)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus"]:
		tile.add_theme_stylebox_override(state, Style.panel(Style.PAPER if state == "normal" else Style.PALE, Style.LINE if state == "normal" else Style.BLUE, 20, 16))
	tile.pressed.connect(action)
	parent.add_child(tile)
	var content := VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 26; content.offset_top = 22; content.offset_right = -26; content.offset_bottom = -22
	content.add_theme_constant_override("separation", 14)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(content)
	content.add_child(menu.label(tr(caption), 16, Style.MUTED))
	var heading: Label = menu.label(tr(title) + " →", 44)
	heading.add_theme_font_override("font", Style.display())
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(heading)
	for line: String in lines:
		var label: Label = menu.label(line, 21)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(label)
	content.add_child(menu.label(footer, 21, Style.BLUE))
	return tile

## Lijst van afgeronde tornooien.
func _results() -> void:
	if not manager.state.archive.is_empty() or not manager.orphan_replays().is_empty():
		_button("SPRINT_CLEANUP", _cleanup)
	if manager.state.archive.is_empty():
		body.add_child(menu.label("SPRINT_RESULTS_NONE", 22, Style.MUTED))
		return
	for tournament: Dictionary in manager.state.archive:
		var date := ""
		if tournament.has("archived_at"):
			date = Time.get_datetime_string_from_unix_time(int(tournament.archived_at)).substr(0, 10) + "  ·  "
		var row := _button(date + _summary(tournament), func(): result = tournament.duplicate(true); refresh())
		row.custom_minimum_size.y = 64

## Instellingen van een nieuw tornooi, met keuzetegels zoals bij de andere wedstrijden.
func _new_tournament() -> void:
	if settings.is_empty():
		settings = {"venue": menu.venue_id, "strength": float(menu.difficulty_slider.value), "count": 16,
			"preset": "worlds", "wins": Bracket.formats("worlds"), "ai_mode": "hybrid",
			"discipline": "flying_200", "category": "men", "random": false}
		settings.merge(manager.state.setup.duplicate(true), true)
	_setup()
	if not roster.is_empty():
		_edit_roster()

func _cloud_changed() -> void:
	if not is_visible_in_tree() or is_instance_valid(picker_layer): return
	var remote: Array = get_node("/root/AccountSync").synced_sprints()
	var digest := JSON.stringify(remote).sha256_text()
	if digest != cloud_digest: refresh()

func _render_cloud() -> void:
	var remote: Array = get_node("/root/AccountSync").synced_sprints()
	cloud_digest = JSON.stringify(remote).sha256_text()
	for entry: Dictionary in remote:
		var snapshot: Dictionary = entry.snapshot
		if snapshot == manager.state.active or snapshot in manager.state.archive:
			continue
		var text := tr("SPRINT_SYNC_CHECKPOINT") % [Venues.resolved(snapshot.setup.venue).display_name,
			maxi(0, snapshot.journal.size() - 2)]
		if int(entry.branches) > 1:
			text += "  ·  " + tr("SPRINT_SYNC_DIVERGED")
		_button(text, _choose_cloud.bind(snapshot))
	for snapshot: Dictionary in manager.state.get("branches", []):
		if snapshot != manager.state.active:
			_button(tr("SPRINT_LOCAL_CHECKPOINT") % maxi(0, snapshot.journal.size() - 2), _choose_cloud.bind(snapshot))

func _choose_cloud(snapshot: Dictionary) -> void:
	if snapshot.status == "stopped":
		result = snapshot.duplicate(true)
		refresh()
		return
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = tr("SPRINT_SYNC_CHOOSE")
	dialog.confirmed.connect(func():
		if not manager.adopt(snapshot): error = "SPRINT_SAVE_FAILED"
		dialog.queue_free()
		refresh())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()

func _setup() -> void:
	body.add_child(menu.label("SPRINT_NEW_TITLE", 30))
	var venues := preload("res://venues/venue_selector.gd").new()
	venues.tile_size = Vector2(300, 200)
	venues.selected_id = String(settings.venue)
	body.add_child(venues)
	venues.selected.connect(func(id: String): settings.venue = id)
	_choice("SPRINT_RIDERS", [["8", ""], ["16", ""], ["28", "SPRINT_BYE_NOTE"]], DRAFT_COUNTS.find(int(settings.count)), func(i: int):
		settings.count = DRAFT_COUNTS[i]; roster.clear(); refresh())
	_choice("SPRINT_QUALIFICATION", [["FLYING_200_TITLE", ""], ["FLYING_LAP_TITLE", ""]], DISCIPLINES.find(settings.discipline), func(i: int):
		settings.discipline = DISCIPLINES[i])
	_choice("SPRINT_FORMAT", [["SPRINT_WORLDS", "SPRINT_WORLDS_DETAIL"], ["SPRINT_SHORT", "SPRINT_SHORT_DETAIL"], ["SPRINT_BEST_OF_THREE", "SPRINT_BEST_OF_THREE_DETAIL"], ["SPRINT_CUSTOM", "SPRINT_CUSTOM_DETAIL"]], PRESETS.find(settings.preset), func(i: int):
		if PRESETS[i] != "custom":
			settings.preset = PRESETS[i]; settings.wins = Bracket.formats(settings.preset)
		refresh())
	var strength_panel := PanelContainer.new()
	strength_panel.add_theme_stylebox_override("panel", Style.panel(Style.PAPER, Style.LINE, 16, 12))
	body.add_child(strength_panel)
	var strength_box := VBoxContainer.new()
	strength_panel.add_child(strength_box)
	var strength := HSlider.new()
	strength.min_value = 40
	strength.max_value = 120
	strength.step = 5
	strength.value = settings.strength
	strength.custom_minimum_size = Vector2(280, 30)
	var strength_title: Label = menu.label(tr("RACE_AI_STRENGTH") % int(settings.strength), 20)
	strength_box.add_child(strength_title)
	strength_box.add_child(strength)
	strength.value_changed.connect(func(value: float):
		settings.strength = value
		strength_title.text = tr("RACE_AI_STRENGTH") % int(value))
	var heats_min := 0
	var heats_max := 0
	for key: String in _applicable():
		if key in ["bronze", "gold"]: continue
		var required: int = int(settings.wins[key])
		heats_min += required
		heats_max += required * 2 - 1
	heats_min += mini(int(settings.wins.bronze), int(settings.wins.gold))
	heats_max += maxi(int(settings.wins.bronze), int(settings.wins.gold)) * 2 - 1
	heats_min -= int(settings.wins.sixteenth) if int(settings.count) == 28 else 0
	strength_box.add_child(menu.label(tr("SPRINT_HEAT_RANGE") % [heats_min, heats_max], 18, Style.MUTED))
	_button(("▾ " if advanced else "▸ ") + tr("SPRINT_ADVANCED"), func(): advanced = not advanced; refresh())
	if advanced:
		_advanced_options()
	_choice("SPRINT_CATEGORY", [["OMNIUM_CATEGORY_MEN", ""], ["OMNIUM_CATEGORY_WOMEN", ""], ["OMNIUM_CATEGORY_MIXED", ""]], ["men", "women", "mixed"].find(settings.category), func(i: int):
		settings.category = ["men", "women", "mixed"][i])
	_choice("SPRINT_SELECTION", [["SPRINT_BEST", "SPRINT_BEST_DETAIL"], ["SPRINT_RANDOM", "SPRINT_RANDOM_DETAIL"]], int(settings.random), func(i: int):
		settings.random = i == 1)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	body.add_child(actions)
	_button("SPRINT_GENERATE", _generate, actions)
	if not manager.state.archive.is_empty(): _button("SPRINT_PREVIOUS", _use_previous, actions)
	var start := _button("SPRINT_START_QUALIFICATION", _start, actions)
	Style.primary(start)
	start.custom_minimum_size = Vector2(310, 60)
	start.disabled = not roster.is_empty() and roster.size() != int(settings.count)

## Rij keuzetegels met een kop; de gekozen tegel krijgt dezelfde blauwe omlijsting als de pistekeuze.
func _choice(title: String, options: Array, selected: int, change: Callable) -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	body.add_child(column)
	column.add_child(menu.label(title, 22))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var group := ButtonGroup.new()
	var tiles: Array[Button] = []
	for index in options.size():
		var tile := Button.new()
		tile.toggle_mode = true
		tile.button_group = group
		tile.custom_minimum_size = Vector2(190, 78)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.add_child(tile)
		var content := VBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 12; content.offset_top = 8; content.offset_right = -12; content.offset_bottom = -8
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(content)
		var caption: Label = menu.label(tr(String(options[index][0])), 22)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(caption)
		if not String(options[index][1]).is_empty():
			var detail: Label = menu.label(tr(String(options[index][1])), 15, Style.MUTED)
			detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content.add_child(detail)
		tiles.append(tile)
		tile.pressed.connect(func():
			_style_choice(tiles, index)
			change.call(index))
	_style_choice(tiles, clampi(selected, 0, options.size() - 1))
	tiles[clampi(selected, 0, options.size() - 1)].set_pressed_no_signal(true)

func _style_choice(tiles: Array[Button], selected: int) -> void:
	for index in tiles.size():
		var active := index == selected
		var panel := Style.panel(Style.PALE if active else Color("e4e4e4"), Style.BLUE if active else Color("a4a4a4"), 10, 8)
		panel.set_border_width_all(3 if active else 1)
		for state in ["normal", "hover", "pressed"]: tiles[index].add_theme_stylebox_override(state, panel)
		tiles[index].add_theme_stylebox_override("focus", Style.focus_ring(10))

func _advanced_options() -> void:
	for round_id: String in _applicable():
		_choice("SPRINT_ROUND_" + round_id.to_upper(), [["SPRINT_ONE_HEAT", ""], ["SPRINT_BEST_OF_THREE", ""]], int(settings.wins[round_id]) - 1, func(i: int):
			settings.wins[round_id] = i + 1
			settings.preset = "custom"
			refresh())
	_choice("SPRINT_AI", [["SPRINT_HYBRID", "SPRINT_HYBRID_DETAIL"], ["SPRINT_FAST", "SPRINT_FAST_DETAIL"], ["SPRINT_REALISTIC", "SPRINT_REALISTIC_DETAIL"]], AI_MODES.find(settings.ai_mode), func(i: int):
		settings.ai_mode = AI_MODES[i])

func _applicable() -> Array[String]:
	var count := int(settings.count)
	var result_ids: Array[String] = []
	for id: String in Bracket.ROUNDS:
		if (id == "sixteenth" and count != 28) or (id == "eighth" and count == 8):
			continue
		result_ids.append(id)
	return result_ids

func _confirm_archive() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = tr("SPRINT_STOP_CONFIRM" if manager.state.active.status != "completed" else "SPRINT_ARCHIVE_CONFIRM")
	dialog.confirmed.connect(func():
		if not manager.archive(): error = "SPRINT_SAVE_FAILED"
		roster.clear()
		view = "main"
		dialog.queue_free()
		refresh())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()

func _cleanup() -> void:
	var dialog := preload("res://sprint_tournament/sprint_cleanup.gd").new()
	dialog.build(manager)
	dialog.cleaned.connect(refresh)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()

func _use_previous() -> void:
	var previous: Dictionary = manager.state.archive[0]
	roster.clear()
	roster.append(menu.avatar_game.player_avatar_entry())
	for rider: Dictionary in previous.entrants.values():
		if not rider.get("is_player", false): roster.append(rider.duplicate(true))
	settings = previous.setup.duplicate(true)
	settings.count = roster.size()
	view = "new"
	refresh()

func _generate() -> void:
	if not _load_catalog(): return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	roster = Roster.generate(catalog.entries, menu.avatar_game.player_avatar_entry(), int(settings.count), settings.category, rng, settings.random)
	error = "SPRINT_NOT_ENOUGH_RIDERS" if roster.is_empty() else ""
	refresh()

func _load_catalog() -> bool:
	catalog.store = menu.avatar_game.rider_catalog_store
	if catalog.load_catalog(): return true
	error = catalog.error
	refresh()
	return false

func _edit_roster() -> void:
	body.add_child(menu.label("SPRINT_START_LIST", 24))
	for i in roster.size():
		var rider := roster[i]
		var line := HBoxContainer.new()
		body.add_child(line)
		var label: Label = menu.label("%s  ·  %s" % [rider.name, tr("RACE_SPRINTER") if int(rider.profile) == 2 else tr("RACE_TIME_TRIALLIST") if int(rider.profile) == 1 else tr("RACE_ATTACKER") if int(rider.profile) == 3 else tr("SETTINGS_PLAYER_TAB")], 17)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(label)
		if i == 0: continue
		_button("SPRINT_REPLACE", _pick.bind(i), line)
		_button("SPRINT_REMOVE", func(): roster.remove_at(i); refresh(), line)
	if roster.size() < int(settings.count):
		_button("SPRINT_ADD", _pick.bind(-1))

func _pick(index: int) -> void:
	if is_instance_valid(picker_layer) or not _load_catalog(): return
	var picker := preload("res://rider_picker.gd").new()
	var ids := {}
	for i in roster.size():
		if i != index: ids[roster[i].id] = true
	picker.entries = catalog.entries.filter(func(rider: Dictionary) -> bool: return not ids.has(rider.id))
	picker_layer = CanvasLayer.new()
	picker_layer.layer = 30
	picker.layer = picker_layer
	get_viewport().add_child(picker_layer)
	picker.selected.connect(func(entry: Dictionary):
		if index < 0: roster.append(entry.duplicate(true))
		else: roster[index] = entry.duplicate(true)
		refresh())
	picker_layer.add_child(picker)

func _start() -> void:
	if roster.is_empty(): _generate()
	if roster.size() != int(settings.count): return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	if not manager.begin(settings, roster, rng.randi()):
		error = "SPRINT_SAVE_FAILED"
		refresh()
		return
	view = "main"
	_enter()

func _enter() -> void:
	if menu.avatar_game.sprint_controller.enter(menu.avatar_game, manager): return
	error = menu.avatar_game.sprint_controller.failure
	refresh()

func _back() -> void:
	error = ""
	if not result.is_empty():
		result.clear()
		refresh()
	elif view != "main":
		view = "main"
		refresh()
	else:
		menu.show_tournaments()

func _button(title: String, action: Callable, parent: Node = null) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 42
	button.pressed.connect(action)
	(body if parent == null else parent).add_child(button)
	return button
