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

func refresh() -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	if not error.is_empty(): body.add_child(menu.label(error, 18))
	if not result.is_empty():
		_button("COMMON_BACK", func(): result.clear(); refresh())
		preload("res://sprint_tournament/sprint_table.gd").fill(body, result)
		return
	_render_cloud()
	if not manager.state.active.is_empty():
		_active()
		return
	if settings.is_empty():
		settings = {"venue": menu.venue_id, "strength": float(menu.difficulty_slider.value), "count": 16,
			"preset": "worlds", "wins": Bracket.formats("worlds"), "ai_mode": "hybrid",
			"discipline": "flying_200", "category": "men", "random": false}
		settings.merge(manager.state.setup.duplicate(true), true)
	_setup()
	if not manager.state.archive.is_empty() or not manager.orphan_replays().is_empty():
		_button("SPRINT_CLEANUP", _cleanup)
	if not manager.state.archive.is_empty():
		_button("SPRINT_PREVIOUS", _use_previous)
		for tournament: Dictionary in manager.state.archive:
			var details := "%s  ·  %d  ·  %s" % [Venues.resolved(tournament.setup.venue).display_name,
				tournament.entrants.size(), tr("SPRINT_ARCHIVE_" + String(tournament.status).to_upper())]
			_button(details, func(): result = tournament.duplicate(true); refresh())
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
	var options := HBoxContainer.new()
	body.add_child(options)
	var venue_titles: Array = []
	for id: String in Venues.available_ids(): venue_titles.append(Venues.resolved(id).display_name)
	_options(options, "SPRINT_VENUE", venue_titles, Venues.available_ids().find(settings.venue), func(i: int):
		settings.venue = Venues.available_ids()[i])
	_options(options, "SPRINT_RIDERS", ["8", "16", "28"], DRAFT_COUNTS.find(int(settings.count)), func(i: int):
		settings.count = DRAFT_COUNTS[i]; roster.clear(); refresh())
	_options(options, "SPRINT_QUALIFICATION", ["FLYING_200_TITLE", "FLYING_LAP_TITLE"], DISCIPLINES.find(settings.discipline), func(i: int):
		settings.discipline = DISCIPLINES[i])
	_options(options, "SPRINT_FORMAT", ["SPRINT_WORLDS", "SPRINT_SHORT", "SPRINT_BEST_OF_THREE", "SPRINT_CUSTOM"], PRESETS.find(settings.preset), func(i: int):
		if PRESETS[i] != "custom":
			settings.preset = PRESETS[i]; settings.wins = Bracket.formats(settings.preset)
		refresh())
	var strength := HSlider.new()
	strength.min_value = 40
	strength.max_value = 120
	strength.step = 5
	strength.value = settings.strength
	strength.custom_minimum_size = Vector2(280, 30)
	var strength_title: Label = menu.label(tr("RACE_AI_STRENGTH") % int(settings.strength), 18)
	body.add_child(strength_title)
	body.add_child(strength)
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
	body.add_child(menu.label(tr("SPRINT_HEAT_RANGE") % [heats_min, heats_max], 18, Style.MUTED))
	_button(("▾ " if advanced else "▸ ") + tr("SPRINT_ADVANCED"), func(): advanced = not advanced; refresh())
	if advanced:
		_advanced_options()
	var source := HBoxContainer.new()
	body.add_child(source)
	_options(source, "SPRINT_CATEGORY", ["OMNIUM_CATEGORY_MEN", "OMNIUM_CATEGORY_WOMEN", "OMNIUM_CATEGORY_MIXED"], ["men", "women", "mixed"].find(settings.category), func(i: int):
		settings.category = ["men", "women", "mixed"][i])
	_options(source, "SPRINT_SELECTION", ["SPRINT_BEST", "SPRINT_RANDOM"], int(settings.random), func(i: int):
		settings.random = i == 1)
	_button("SPRINT_GENERATE", _generate)
	var start := _button("SPRINT_START_QUALIFICATION", _start)
	start.disabled = not roster.is_empty() and roster.size() != int(settings.count)

func _advanced_options() -> void:
	var row := HFlowContainer.new()
	body.add_child(row)
	for round_id: String in _applicable():
		_options(row, "SPRINT_ROUND_" + round_id.to_upper(), ["SPRINT_ONE_HEAT", "SPRINT_BEST_OF_THREE"], int(settings.wins[round_id]) - 1, func(i: int):
			settings.wins[round_id] = i + 1
			settings.preset = "custom"
			refresh())
	_options(row, "SPRINT_AI", ["SPRINT_HYBRID", "SPRINT_FAST", "SPRINT_REALISTIC"], AI_MODES.find(settings.ai_mode), func(i: int):
		settings.ai_mode = AI_MODES[i])

func _applicable() -> Array[String]:
	var count := int(settings.count)
	var result_ids: Array[String] = []
	for id: String in Bracket.ROUNDS:
		if (id == "sixteenth" and count != 28) or (id == "eighth" and count == 8):
			continue
		result_ids.append(id)
	return result_ids

func _active() -> void:
	var active: Dictionary = manager.state.active
	var callback := "SPRINT_START_QUALIFICATION" if active.phase == "qualification" else "SPRINT_RESUME"
	_button(callback, _enter)
	_button("SPRINT_STOP" if active.status != "completed" else "SPRINT_ARCHIVE", _confirm_archive)
	body.add_child(menu.label("%s  ·  %d  ·  %d%%" % [Venues.resolved(active.setup.venue).display_name,
		active.entrants.size(), int(active.setup.strength)], 20))
	preload("res://sprint_tournament/sprint_table.gd").fill(body, active)

func _confirm_archive() -> void:
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = tr("SPRINT_STOP_CONFIRM" if manager.state.active.status != "completed" else "SPRINT_ARCHIVE_CONFIRM")
	dialog.confirmed.connect(func():
		if not manager.archive(): error = "SPRINT_SAVE_FAILED"
		roster.clear()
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
	_enter()

func _enter() -> void:
	if menu.avatar_game.sprint_controller.enter(menu.avatar_game, manager): return
	error = menu.avatar_game.sprint_controller.failure
	refresh()

func _back() -> void:
	if not result.is_empty():
		result.clear()
		refresh()
	else:
		error = ""
		menu.show_tournaments()

func _button(title: String, action: Callable, parent: Node = null) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 42
	button.pressed.connect(action)
	(body if parent == null else parent).add_child(button)
	return button

func _options(parent: Node, title: String, labels: Array, selected: int, change: Callable) -> void:
	var column := VBoxContainer.new()
	parent.add_child(column)
	column.add_child(menu.label(title, 17))
	var list := OptionButton.new()
	for text: String in labels: list.add_item(tr(text))
	list.select(clampi(selected, 0, labels.size() - 1))
	list.item_selected.connect(change)
	column.add_child(list)
