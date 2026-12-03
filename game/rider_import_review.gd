extends VBoxContainer

signal closed
signal imported(added: int, replaced: int)

const CfgImport := preload("res://rider_cfg_import.gd")
const Catalog := preload("res://rider_catalog.gd")
const Store := preload("res://rider_catalog_store.gd")
const Passport := preload("res://rider_passport.gd")
const Style := preload("res://menu_theme.gd")
const HEADERS := ["WORKOUT_EDITOR_IMPORT", "RIDER_IMPORT_LINE", "RIDER_DATABASE_NAME", "AVATAR_NATIONALITY",
	"AVATAR_CATEGORY", "RIDER_IMPORT_CHECK"]

var store: Store
var baseline: ConfigFile
var rows: Array[Dictionary] = []
var ignored_fields := PackedStringArray()
var reviewing := false
var existing := {}
var operations: Array[Dictionary] = []
var picker: FileDialog
var open_button: Button
var select_all: CheckBox
var approve_button: Button
var table: Tree
var file_label: Label
var status: Label
var summary: Label
var details: VBoxContainer
var section_label: Label
var name_input: LineEdit
var resolution: OptionButton
var explanation: Label
var values_label: Label
var table_rows: Array[TreeItem] = []

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 16)
	add_child(toolbar)
	open_button = _button(toolbar, "RIDER_IMPORT_OPEN", open_file)
	file_label = _label()
	file_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	file_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	file_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	file_label.size_flags_vertical = Control.SIZE_FILL
	file_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toolbar.add_child(file_label)
	status = _label()
	add_child(status)
	select_all = CheckBox.new()
	select_all.text = "RIDER_IMPORT_SELECT_ALL"
	select_all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	select_all.hide()
	select_all.toggled.connect(_toggle_all)
	add_child(select_all)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	table = Tree.new()
	table.columns = HEADERS.size()
	table.column_titles_visible = true
	table.hide_root = true
	table.select_mode = Tree.SELECT_ROW
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table.size_flags_stretch_ratio = 2.4
	table.custom_minimum_size.y = 230
	Style.catalogue_table(table)
	_translate_columns()
	for col in [0, 1]:
		table.set_column_expand(col, false)
		table.set_column_custom_minimum_width(col, 94 if col == 0 else 46)
	table.set_column_expand_ratio(2, 2)
	table.set_column_expand_ratio(5, 2)
	table.item_selected.connect(_show_current)
	table.item_edited.connect(_toggle_checkbox)
	table.item_activated.connect(_toggle_current)
	body.add_child(table)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size.x = 275
	body.add_child(panel)
	details = VBoxContainer.new()
	details.add_theme_constant_override("separation", 10)
	panel.add_child(details)
	section_label = _label()
	section_label.add_theme_color_override("font_color", Style.MUTED)
	details.add_child(section_label)
	details.add_child(_label("RIDER_IMPORT_NAME"))
	name_input = LineEdit.new()
	name_input.accessibility_name = tr("RIDER_IMPORT_NAME")
	name_input.text_changed.connect(_rename)
	details.add_child(name_input)
	resolution = OptionButton.new()
	resolution.item_selected.connect(_choose_replacement)
	details.add_child(resolution)
	explanation = _label()
	details.add_child(explanation)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details.add_child(scroll)
	values_label = _label()
	values_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	values_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(values_label)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	add_child(actions)
	_button(actions, "WORKOUT_EDITOR_CANCEL", cancel)
	summary = _label()
	summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(summary)
	approve_button = _button(actions, "RIDER_IMPORT_APPROVE", approve)
	Style.primary(approve_button)

	picker = FileDialog.new()
	picker.transient = true
	picker.exclusive = true
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.add_filter("*.cfg, *.CFG", "CFG")
	picker.title = tr("RIDER_IMPORT_OPEN")
	picker.get_cancel_button().text = "WORKOUT_EDITOR_CANCEL"
	picker.file_selected.connect(load_file)
	add_child(picker)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_translate_columns()
		if not rows.is_empty():
			var selected := _current()
			_build_rows()
			if not selected.is_empty():
				for index in rows.size():
					if rows[index].line == selected.line:
						table_rows[index].select(0)
						break
			_show_current()
			if reviewing: _review_notice()

func _translate_columns() -> void:
	for col in HEADERS.size():
		table.set_column_title(col, tr(HEADERS[col]))

func _label(text: String = "") -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _button(parent: Container, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 46
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func begin() -> void:
	baseline = null
	rows.clear()
	ignored_fields.clear()
	reviewing = false
	existing.clear()
	file_label.text = ""
	file_label.tooltip_text = ""
	_build_rows()
	status.text = "RIDER_IMPORT_HINT"

func open_file() -> void:
	picker.popup_centered_ratio(0.7)

func load_file(path: String) -> void:
	begin()
	file_label.text = path.get_file()
	file_label.tooltip_text = path
	var result := CfgImport.read(path)
	if not result.error.is_empty():
		status.text = result.error
		return
	baseline = store.config
	for rider in Catalog.entries(baseline):
		var key := CfgImport.name_key(rider.name)
		if not existing.has(key): existing[key] = []
		existing[key].append(rider)
	rows = result.rows
	ignored_fields = result.ignored
	_build_rows()
	if rows.is_empty():
		status.text = "RIDER_IMPORT_EMPTY"
	else:
		reviewing = true
		_review_notice()
		table.grab_focus.call_deferred()

func _review_notice() -> void:
	status.text = tr("RIDER_IMPORT_REVIEW_HINT")
	if not ignored_fields.is_empty():
		status.text += "\n" + (tr("RIDER_IMPORT_IGNORED_FIELDS") % ", ".join(ignored_fields))

func _build_rows() -> void:
	table.clear()
	table_rows.clear()
	var root := table.create_item()
	for index in rows.size():
		var row := rows[index]
		var item := table.create_item(root)
		item.set_metadata(0, index)
		item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		item.set_editable(0, row.errors.is_empty())
		item.set_text(1, str(row.line))
		item.set_tooltip_text(1, row.section)
		item.set_text(3, Passport.country_name(row.values.country) if row.values.has("country") else "—")
		var category: String = row.values.get("category", "")
		item.set_text(4, "—" if category.is_empty() else tr("OMNIUM_CATEGORY_WOMEN" if category == "women" else "OMNIUM_CATEGORY_MEN"))
		table_rows.append(item)
	if not table_rows.is_empty(): table_rows[0].select(0)
	_update_plan()
	_show_current()

func _current() -> Dictionary:
	var item := table.get_selected()
	return rows[int(item.get_metadata(0))] if item != null else {}

func _show_current() -> void:
	var row := _current()
	details.visible = not row.is_empty()
	if row.is_empty(): return
	section_label.text = tr("RIDER_IMPORT_SECTION") % row.section
	name_input.editable = row.errors.is_empty()
	name_input.text = row.name
	var lines := PackedStringArray()
	for key in row.values:
		if key != "name": lines.append("%s · %s" % [key, row.values[key]])
	for key in row.cleared:
		lines.append("%s · %s" % [key, tr("RIDER_IMPORT_EMPTY_VALUE")])
	values_label.text = "\n".join(lines)
	_update_current()

func _update_current() -> void:
	var row := _current()
	if row.is_empty(): return
	var matches: Array = existing.get(CfgImport.name_key(row.name), [])
	resolution.clear()
	resolution.visible = not matches.is_empty() and row.errors.is_empty()
	if resolution.visible:
		resolution.add_item(tr("RIDER_IMPORT_RENAME"))
		resolution.set_item_metadata(0, "")
		for match_rider in matches:
			resolution.add_item(tr("RIDER_IMPORT_REPLACE_OPTION") % [match_rider.name, match_rider.id])
			var index := resolution.item_count - 1
			resolution.set_item_metadata(index, match_rider.id)
			if match_rider.id == row.replace_id: resolution.select(index)
	var messages := PackedStringArray()
	for issue in row.errors:
		messages.append(_message(issue))
	if messages.is_empty():
		if row.warnings.is_empty() or resolution.visible:
			messages.append(table.get_selected().get_text(5))
		if resolution.visible:
			messages.append(tr("RIDER_IMPORT_REPLACE_HINT"))
	for warning in row.warnings:
		messages.append("%s · %s" % [tr("RIDER_IMPORT_WARNING"), _message(warning)])
	if not row.warnings.is_empty() and row.errors.is_empty():
		messages.append(tr("RIDER_IMPORT_WARNING_HINT"))
	explanation.text = "\n".join(messages)

func _rename(value: String) -> void:
	var row := _current()
	if row.is_empty() or not row.errors.is_empty(): return
	if CfgImport.name_key(row.name) != CfgImport.name_key(value): row.replace_id = ""
	row.name = value.strip_edges()
	_update_plan()
	_update_current()

func _choose_replacement(index: int) -> void:
	_current().replace_id = resolution.get_item_metadata(index)
	_update_plan()
	_update_current()

func _toggle_checkbox() -> void:
	var item := table.get_edited()
	if item == null or table.get_edited_column() != 0: return
	var row := rows[int(item.get_metadata(0))]
	if not row.errors.is_empty(): return
	row.selected = item.is_checked(0)
	item.select(0)
	_update_plan()
	_show_current()

func _toggle_current() -> void:
	var row := _current()
	if row.is_empty() or not row.errors.is_empty(): return
	row.selected = not row.selected
	_update_plan()
	_update_current()

func _toggle_all(checked: bool) -> void:
	for row in rows:
		row.selected = checked and row.errors.is_empty()
	_update_plan()
	_update_current()

func _message(issue: Array) -> String:
	var message := tr(issue[0])
	return message % issue[1] if issue.size() > 1 else message

func _update_plan() -> void:
	operations.clear()
	var names := {}
	var selected := 0
	var selectable := 0
	for row in rows:
		if not row.errors.is_empty():
			row.selected = false
			continue
		selectable += 1
		if not row.selected: continue
		selected += 1
		var key := CfgImport.name_key(row.name)
		names[key] = int(names.get(key, 0)) + 1
	for index in rows.size():
		var row := rows[index]
		var item := table_rows[index]
		var key := CfgImport.name_key(row.name)
		var matches: Array = existing.get(key, [])
		var replacement := matches.any(func(rider: Dictionary): return rider.id == row.replace_id)
		var issue := ""
		if not row.errors.is_empty():
			issue = _message(row.errors[0])
		elif key.is_empty():
			issue = tr("AVATAR_NAME_REQUIRED")
		elif row.selected and int(names.get(key, 0)) > 1:
			issue = tr("RIDER_IMPORT_DUPLICATE_SELECTION")
		elif not matches.is_empty() and not replacement:
			issue = tr("RIDER_IMPORT_NAME_CONFLICT")
		item.set_checked(0, row.selected)
		item.set_text(2, row.name if not row.name.is_empty() else "—")
		var check := issue if not issue.is_empty() else tr("RIDER_IMPORT_REPLACING" if replacement else "RIDER_IMPORT_READY")
		if not row.warnings.is_empty():
			check = check + " · " + tr("RIDER_IMPORT_WARNING") if not issue.is_empty() else "%s · %s" % [tr("RIDER_IMPORT_WARNING"), _message(row.warnings[0])]
		item.set_text(5, check)
		item.set_tooltip_text(5, item.get_text(5))
		if not row.selected or not issue.is_empty(): continue
		var values: Dictionary = row.values.duplicate()
		values["name"] = row.name
		operations.append({"values": values, "replace_id": row.replace_id if replacement else "", "cleared": row.cleared})
	select_all.visible = not rows.is_empty()
	select_all.disabled = selectable == 0
	select_all.set_pressed_no_signal(selectable > 0 and selected == selectable)
	approve_button.disabled = operations.is_empty() or operations.size() != selected
	summary.text = tr("RIDER_IMPORT_SUMMARY") % [selected, rows.size(), selected - operations.size()] if not rows.is_empty() else ""

func approve() -> void:
	_update_plan()
	if approve_button.disabled: return
	var issue := store.import_riders(baseline, operations)
	if not issue.is_empty():
		reviewing = false
		status.text = issue
		return
	var replaced := operations.filter(func(operation: Dictionary): return not operation.replace_id.is_empty()).size()
	var added := operations.size() - replaced
	begin()
	imported.emit(added, replaced)

func cancel() -> void:
	picker.hide()
	begin()
	closed.emit()

func handle_picker_navigation(button: String) -> bool:
	if not picker.visible: return false
	if button == "B":
		picker.hide()
		open_button.grab_focus()
	var action: String = {"A": "ui_accept", "UP": "ui_up", "DOWN": "ui_down", "LEFT": "ui_left", "RIGHT": "ui_right"}.get(button, "")
	if not action.is_empty():
		for pressed in [true, false]:
			var event := InputEventAction.new()
			event.action = action
			event.pressed = pressed
			picker.push_input(event)
	return true
