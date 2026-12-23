extends AcceptDialog
## Menu om oude tornooien op te ruimen: herhalingen wissen of het hele tornooi verwijderen.

const Style := preload("res://menu_theme.gd")
const Venues := preload("res://venues/venue_catalog.gd")

signal cleaned

var manager
var checks := {}
var orphan_check: CheckBox
var list: VBoxContainer

func build(owner_manager) -> void:
	manager = owner_manager
	theme = Style.create()
	title = tr("SPRINT_CLEANUP")
	ok_button_text = "COMMON_BACK"
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(760, 420)
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	column.add_child(_label(tr("SPRINT_CLEANUP_HELP"), 16, Style.MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	_fill()
	var actions := HFlowContainer.new()
	column.add_child(actions)
	_button(actions, "SPRINT_CLEANUP_ALL", _select_all)
	_button(actions, "SPRINT_CLEANUP_REPLAYS", func(): _confirm("SPRINT_CLEANUP_REPLAYS_CONFIRM", _strip))
	_button(actions, "SPRINT_CLEANUP_DELETE", func(): _confirm("SPRINT_CLEANUP_DELETE_CONFIRM", _delete))

func _fill() -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	checks.clear()
	orphan_check = null
	for tournament: Dictionary in manager.state.archive:
		var id := String(tournament.id)
		var replays: Array[String] = manager.replays_of(id)
		var check := CheckBox.new()
		check.text = _describe(tournament, replays)
		check.add_theme_font_size_override("font_size", 16)
		list.add_child(check)
		checks[id] = check
	var orphans: Array[String] = manager.orphan_replays()
	if not orphans.is_empty():
		orphan_check = CheckBox.new()
		orphan_check.text = tr("SPRINT_CLEANUP_ORPHANS") % [orphans.size(), _megabytes(orphans)]
		orphan_check.add_theme_font_size_override("font_size", 16)
		list.add_child(orphan_check)
	if checks.is_empty() and orphan_check == null:
		list.add_child(_label(tr("SPRINT_CLEANUP_EMPTY"), 18, Style.MUTED))

func _describe(tournament: Dictionary, replays: Array[String]) -> String:
	var when := ""
	if tournament.has("archived_at"):
		when = Time.get_datetime_string_from_unix_time(int(tournament.archived_at)).substr(0, 10) + "  ·  "
	return "%s%s  ·  %d  ·  %s  ·  %s" % [when, Venues.resolved(tournament.setup.venue).display_name, tournament.entrants.size(),
		tr("SPRINT_ARCHIVE_" + String(tournament.status).to_upper()), tr("SPRINT_CLEANUP_REPLAY_COUNT") % [replays.size(), _megabytes(replays)]]

func _megabytes(ids: Array) -> String:
	return "%.1f MB" % (float(preload("res://sprint_tournament/sprint_replay.gd").bytes_of(ids)) / 1048576.0)

func _selected() -> Array:
	var result := []
	for id: String in checks:
		if checks[id].button_pressed: result.append(id)
	return result

func _select_all() -> void:
	var everything := _selected().size() == checks.size() and (orphan_check == null or orphan_check.button_pressed)
	for id: String in checks: checks[id].button_pressed = not everything
	if orphan_check != null: orphan_check.button_pressed = not everything

func _confirm(text: String, action: Callable) -> void:
	if _selected().is_empty() and (orphan_check == null or not orphan_check.button_pressed): return
	var dialog := ConfirmationDialog.new()
	dialog.dialog_text = tr(text)
	dialog.confirmed.connect(func():
		action.call()
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()

func _strip() -> void:
	manager.strip_replays(_selected())
	if orphan_check != null and orphan_check.button_pressed: manager.purge_orphan_replays()
	_fill()
	cleaned.emit()

func _delete() -> void:
	manager.remove_archived(_selected())
	if orphan_check != null and orphan_check.button_pressed: manager.purge_orphan_replays()
	_fill()
	cleaned.emit()

func _button(parent: Node, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)

func _label(text: String, point_size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", point_size)
	if color != Color.WHITE: label.add_theme_color_override("font_color", color)
	return label
