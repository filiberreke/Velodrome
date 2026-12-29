extends VBoxContainer
## Standalone ZWO workout editor, embedded in the training menu.
signal back_requested
signal workout_saved(id: String)
signal workout_deleted(id: String)
signal start_requested(id: String)
var library = preload("res://workout_library.gd").new()
var current_id := ""
var workout_choice: OptionButton
var delete_workout_button: Button
var delete_dialog: ConfirmationDialog
var pending_delete_id := ""
const NEW_NAME := "WORKOUT_EDITOR_NEW_TRAINING_SESSION"
var leave_dialog: ConfirmationDialog
var discard_button: Button
var after_leave := Callable()
var saved_state := ""
const Workout := preload("res://zwo_workout.gd")
const MenuStyle := preload("res://menu_theme.gd")
const Intensity := preload("res://workout_intensity.gd")
const DurationField := preload("res://duration_field.gd")
const PANEL := MenuStyle.PAPER
const BLUE := MenuStyle.BLUE
var blocks: Array[Dictionary] = []
var selected := -1
var name_edit: LineEdit
var block_buttons: Array[Button] = []
var action_buttons: Array[Button] = []
var graph: Control
var axis: Control
var inspector: VBoxContainer
var message_edit: LineEdit
var offset_spin: DurationField
var status: Label
var summary: Label
var open_dialog: FileDialog
var save_dialog: FileDialog
var back_button: Button

func _ready() -> void:
	theme = MenuStyle.create()
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	var selection := HBoxContainer.new()
	add_child(selection)
	selection.add_child(_caption("WORKOUT_EDITOR_OPEN"))
	workout_choice = OptionButton.new()
	workout_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selection.add_child(workout_choice)
	workout_choice.item_selected.connect(func(index):
		var id := str(workout_choice.get_item_metadata(index))
		if id == current_id: return
		guard(new_workout if id.is_empty() else load_workout.bind(id))
	)
	_button(selection,String(TranslationServer.translate("WORKOUT_EDITOR_NEW_WORKOUT")),guard.bind(new_workout))
	MenuStyle.primary(_button(selection,String(TranslationServer.translate("WORKOUT_EDITOR_SAVE")),save_workout))
	delete_workout_button = _button(selection,String(TranslationServer.translate("WORKOUT_EDITOR_DELETE_WORKOUT")),request_delete_workout)
	MenuStyle.destructive(delete_workout_button)
	delete_dialog = ConfirmationDialog.new()
	delete_dialog.title = String(TranslationServer.translate("WORKOUT_EDITOR_DELETE_WORKOUT_2"))
	delete_dialog.get_ok_button().text = "WORKOUT_EDITOR_DELETE"
	MenuStyle.destructive(delete_dialog.get_ok_button())
	delete_dialog.get_cancel_button().text = "WORKOUT_EDITOR_CANCEL"
	delete_dialog.confirmed.connect(_confirm_delete_workout)
	delete_dialog.canceled.connect(func(): pending_delete_id = "")
	add_child(delete_dialog)
	leave_dialog = ConfirmationDialog.new()
	leave_dialog.title = "WORKOUT_EDITOR_UNSAVED_TITLE"
	leave_dialog.dialog_text = "WORKOUT_EDITOR_UNSAVED"
	leave_dialog.get_ok_button().text = "WORKOUT_EDITOR_SAVE"
	MenuStyle.primary(leave_dialog.get_ok_button())
	discard_button = leave_dialog.add_button("WORKOUT_EDITOR_DISCARD", true, "discard")
	leave_dialog.get_cancel_button().text = "WORKOUT_EDITOR_CANCEL"
	leave_dialog.confirmed.connect(func():
		save_workout()
		if not dirty(): _continue_leaving())
	leave_dialog.custom_action.connect(func(_action):
		leave_dialog.hide()
		if current_id.is_empty(): new_workout()
		else: load_workout(current_id)
		_continue_leaving())
	leave_dialog.canceled.connect(func(): after_leave = Callable(); refresh_workout_choices())
	add_child(leave_dialog)
	var toolbar := HBoxContainer.new()
	add_child(toolbar)
	toolbar.add_child(_caption("WORKOUT_EDITOR_NAME"))
	name_edit = LineEdit.new()
	name_edit.text = tr(NEW_NAME) # A text field does not translate its contents.
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(name_edit)
	_button(toolbar, "MENU_IMPORT_ZWO", guard.bind(_open))
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	add_child(columns)
	var library := _panel(columns, 235)
	library.add_child(_label("WORKOUT_BUILDING_BLOCKS", 23))
	for kind in ["Warmup", "SteadyState", "Recovery", "IntervalsT", "FreeRide", "Cooldown"]:
		_button(library, _display(kind) + "  +", func(): _add(kind))
	var middle := _panel(columns, 660)
	middle.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(_label("WORKOUT", 23))
	middle.add_child(_label("WORKOUT_EDITOR_CLICK_A_BLOCK_TO_EDIT_ITS_DETAILS_ON_THE_RIGHT", 17))
	# The scale stands beside the scrolling part, so it stays in sight.
	var chart := HBoxContainer.new()
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart.add_theme_constant_override("separation", 6)
	middle.add_child(chart)
	axis = Control.new()
	axis.custom_minimum_size.x = 56
	axis.draw.connect(_draw_axis)
	chart.add_child(axis)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	chart.add_child(scroll)
	graph = Control.new()
	graph.name = "WorkoutTimeline"
	graph.custom_minimum_size = Vector2(600, 280)
	graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	graph.draw.connect(_draw_graph)
	graph.resized.connect(_layout_blocks)
	scroll.add_child(graph)
	var controls := HBoxContainer.new()
	middle.add_child(controls)
	action_buttons.append(_button(controls, String(TranslationServer.translate("WORKOUT_EDITOR_LEFT")), func(): _move(-1)))
	action_buttons.append(_button(controls, "WORKOUT_EDITOR_RIGHT", func(): _move(1)))
	action_buttons.append(_button(controls, String(TranslationServer.translate("WORKOUT_EDITOR_DUPLICATE")), _duplicate))
	action_buttons.append(_button(controls, String(TranslationServer.translate("WORKOUT_EDITOR_DELETE")), _remove))
	var right := _panel(columns, 300)
	right.add_child(_label("WORKOUT_EDITOR_SELECTED_BLOCK", 22))
	inspector = VBoxContainer.new()
	right.add_child(inspector)
	var footer := HBoxContainer.new()
	add_child(footer)
	summary = _label("", 18)
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(summary)
	status = _label("", 15)
	footer.add_child(status)
	back_button = _button(footer, String(TranslationServer.translate("WORKOUT_EDITOR_ERG_TRAINING")), leave)
	_button(footer, "WORKOUT_EDITOR_EXPORT_ZWO", _export)
	MenuStyle.primary(_button(footer, "WORKOUT_EDITOR_SAVE_AND_START", save_and_start))
	open_dialog = _dialog(FileDialog.FILE_MODE_OPEN_FILE)
	save_dialog = _dialog(FileDialog.FILE_MODE_SAVE_FILE)
	open_dialog.file_selected.connect(_load_file)
	save_dialog.file_selected.connect(_save_file)
	new_workout()

func refresh_workout_choices() -> void:
	delete_workout_button.visible = not current_id.is_empty()
	workout_choice.clear()
	workout_choice.add_item("WORKOUT_EDITOR_NEW_WORKOUT")
	workout_choice.set_item_metadata(0,"")
	for item in library.all_workouts():
		workout_choice.add_item(item.name)
		workout_choice.set_item_metadata(workout_choice.item_count-1,item.id)
		if item.id == current_id: workout_choice.select(workout_choice.item_count-1)
func new_workout() -> void:
	pending_delete_id = ""
	delete_dialog.hide()
	current_id = ""
	name_edit.text = tr(NEW_NAME) # A text field does not translate its contents.
	blocks.clear()
	for kind in ["Warmup","SteadyState","Recovery","Cooldown"]: blocks.append(_new_block(kind))
	_select(0)
	refresh_workout_choices()
	saved_state = _state()
	status.text = "WORKOUT_EDITOR_NEW_WORKOUT"
func load_workout(id: String) -> void:
	var item: Dictionary = library.get_workout(id)
	if item.is_empty(): status.text = "WORKOUT_EDITOR_WORKOUT_NOT_FOUND"; return
	current_id = id
	name_edit.text = tr(NEW_NAME) if item.name == NEW_NAME else str(item.name)
	blocks.clear()
	for block in item.blocks: blocks.append(block.duplicate(true))
	_select(0)
	refresh_workout_choices()
	saved_state = _state()
	status.text = "WORKOUT_EDITOR_WORKOUT_OPENED"
func _state() -> String: return JSON.stringify([name_edit.text, blocks])
func dirty() -> bool: return _message_changed() or _state() != saved_state

## Run this now, or first ask what to do with unsaved changes.
func guard(action: Callable) -> void:
	if not dirty(): action.call(); return
	after_leave = action
	leave_dialog.popup_centered(Vector2i(620, 200))
	leave_dialog.get_ok_button().grab_focus.call_deferred()

func leave() -> void: guard(back_requested.emit)

func _continue_leaving() -> void:
	var action := after_leave
	after_leave = Callable()
	if action.is_valid(): action.call()

func dialog_open() -> bool: return leave_dialog.visible or delete_dialog.visible

## Handlebar buttons for an open dialog. False when there is none.
func dialog_action(button: String) -> bool:
	for dialog in [leave_dialog, delete_dialog]:
		if not dialog.visible: continue
		var buttons: Array = [dialog.get_ok_button(), dialog.get_cancel_button()]
		if dialog == leave_dialog: buttons.append(discard_button)
		buttons.sort_custom(func(a, b): return a.global_position.x < b.global_position.x)
		var at := buttons.find(dialog.gui_get_focus_owner())
		match button:
			"B": dialog.get_cancel_button().pressed.emit()
			"LEFT", "RIGHT": buttons[posmod(at + (1 if button == "RIGHT" else -1), buttons.size())].grab_focus()
			"A": (buttons[at] if at >= 0 else dialog.get_cancel_button()).pressed.emit()
		return true
	return false

func save_workout() -> void:
	_commit_message()
	var id: String = library.save_workout(current_id,name_edit.text,blocks)
	if id.is_empty(): status.text = library.error; return
	current_id = id
	refresh_workout_choices()
	saved_state = _state()
	status.text = "WORKOUT_EDITOR_WORKOUT_SAVED"
	workout_saved.emit(id)

func save_and_start() -> void:
	save_workout()
	if not dirty(): start_requested.emit(current_id)

func request_delete_workout() -> void:
	var item: Dictionary = library.get_workout(current_id)
	if item.is_empty(): return
	pending_delete_id = current_id
	delete_dialog.dialog_text = tr("WORKOUT_EDITOR_DELETE_CONFIRM") % str(item.name)
	delete_dialog.popup_centered(Vector2i(540,180))
	delete_dialog.get_cancel_button().grab_focus.call_deferred()
func _confirm_delete_workout() -> void:
	var id := pending_delete_id
	pending_delete_id = ""
	if id.is_empty() or id != current_id: return
	if not library.delete_workout(id): status.text = library.error; return
	new_workout()
	status.text = "WORKOUT_EDITOR_WORKOUT_DELETED"
	workout_deleted.emit(id)

func _panel(parent: Node, min_width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = min_width
	panel.add_theme_stylebox_override("panel", _style())
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	return column

func _style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = PANEL
	s.set_corner_radius_all(10)
	s.set_content_margin_all(12)
	return s

func _label(value: String, size: int) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", MenuStyle.INK)
	return l

func _caption(value: String) -> Label:
	var node := _label(value, 18)
	node.custom_minimum_size.x = 92
	return node

func _button(parent: Node, title: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size.y = 40
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _display(kind: String) -> String:
	match kind:
		"Warmup": return String(TranslationServer.translate("WORKOUT_EDITOR_WARM_UP"))
		"Recovery": return String(TranslationServer.translate("WORKOUT_EDITOR_RECOVERY"))
		"SteadyState": return String(TranslationServer.translate("WORKOUT_EDITOR_CONSTANT_POWER"))
		"IntervalsT": return tr("ERG_INTERVAL")
		"FreeRide": return tr("WORKOUT_FREE_RIDING")
		"Cooldown": return tr("ERG_COOLDOWN")
		"Ramp": return tr("ERG_RAMP")
	return kind

func _new_block(kind: String) -> Dictionary:
	var power := 0.55 if kind == "Recovery" else 0.88
	if kind == "Warmup" or kind == "Cooldown": power = 0.5
	return {"kind":kind, "duration":600.0 if kind in ["Warmup", "Cooldown"] else 180.0,
		"power_low":power, "power_high":0.75 if kind == "Warmup" else power,
		"events":[], "repeat":3, "on_duration":60.0, "off_duration":60.0,
		"on_power":1.1, "off_power":0.55}

func _add(kind: String) -> void:
	_commit_message()
	blocks.append(_new_block(kind))
	_select(blocks.size() - 1)

func _select(index: int) -> void:
	selected = index
	_refresh()

func _refresh() -> void:
	var restore_focus := graph.is_ancestor_of(get_viewport().gui_get_focus_owner()) if get_viewport().gui_get_focus_owner() != null else false
	for button in block_buttons:
		graph.remove_child(button)
		button.queue_free()
	block_buttons.clear()
	for i in range(blocks.size()):
		var button := Button.new()
		button.name = "Block_%d" % i
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		button.add_theme_stylebox_override("hover", MenuStyle.panel(Color(1, 1, 1, .16), BLUE, 0, 2))
		button.add_theme_stylebox_override("pressed", MenuStyle.panel(Color(1, 1, 1, .25), BLUE, 0, 2))
		button.add_theme_stylebox_override("focus", MenuStyle.focus_ring(2))
		button.pressed.connect(func(): _commit_message(); _select(i))
		graph.add_child(button)
		block_buttons.append(button)
	for child in inspector.get_children():
		inspector.remove_child(child)
		child.queue_free()
	if selected >= 0 and selected < blocks.size(): _build_inspector()
	else: inspector.add_child(_label("WORKOUT_EDITOR_ADD_A_BUILDING_BLOCK_ON_THE_LEFT", 16))
	_update_timeline()
	if restore_focus and selected >= 0: block_buttons[selected].grab_focus.call_deferred()

func _update_timeline() -> void:
	var total := 0.0
	for block in blocks: total += _duration(block)
	summary.text = String(TranslationServer.translate("WORKOUT_EDITOR_D_BLOCKS_S_TOTAL")) % [blocks.size(), _clock(total)]
	var effort: Dictionary = library.expected_effort(blocks)
	if effort.power >= 0: summary.text += "  ·  %s %s  ·  %s" % [tr("WORKOUT_EDITOR_EXPECTED"), library.tss_text(effort), tr(Intensity.LABELS[library.intensity_level(effort.power)])]
	action_buttons[0].disabled = selected <= 0
	action_buttons[1].disabled = selected < 0 or selected >= blocks.size() - 1
	for i in [2, 3]: action_buttons[i].disabled = selected < 0
	var width := 0.0
	for block in blocks: width += maxf(72.0, 600.0 * _duration(block) / maxf(total, 1.0))
	graph.custom_minimum_size.x = width
	_layout_blocks()

func _block_widths() -> Array[float]:
	var total := 0.0
	for block in blocks: total += _duration(block)
	var widths: Array[float] = []
	var used := 0.0
	for block in blocks:
		var width := maxf(72.0, 600.0 * _duration(block) / maxf(total, 1.0))
		widths.append(width)
		used += width
	for i in range(widths.size()): widths[i] *= graph.size.x / maxf(used, 1.0)
	return widths

func _layout_blocks() -> void:
	var x := 0.0
	var widths := _block_widths()
	for i in range(block_buttons.size()):
		block_buttons[i].position = Vector2(x, 0)
		block_buttons[i].size = Vector2(widths[i], graph.size.y)
		block_buttons[i].tooltip_text = "%d · %s · %s" % [i + 1, _display(blocks[i].kind), _clock(_duration(blocks[i]))]
		x += widths[i]
	graph.queue_redraw()
	axis.queue_redraw()

func _duration(block: Dictionary) -> float:
	if block.kind == "IntervalsT":
		return float(block.repeat) * (float(block.on_duration) + float(block.off_duration))
	return float(block.duration)

func _clock(seconds: float) -> String:
	var t := roundi(seconds)
	return "%d:%02d" % [t / 60, t % 60]

func _spin(parent: Node, caption: String, value: float, minimum: float, maximum: float, step: float, callback: Callable, beside: bool = false) -> SpinBox:
	# An interval has many fields. Beside their caption the short ones save a row.
	if beside:
		var row := HBoxContainer.new()
		parent.add_child(row)
		parent = row
	var title := _label(caption, 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(title)
	var s := SpinBox.new()
	s.min_value = minimum
	s.max_value = maximum
	s.step = step
	s.value = value
	s.value_changed.connect(callback)
	parent.add_child(s)
	return s

## Minutes and seconds below the caption, or beside it.
func _time(parent: Node, caption: String, seconds: float, minimum: float, maximum: float, callback: Callable, beside: bool = false) -> DurationField:
	if beside:
		var row := HBoxContainer.new()
		parent.add_child(row)
		parent = row
	parent.add_child(_label(caption, 16))
	var field := DurationField.new(minimum, maximum, seconds)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.value_changed.connect(callback)
	parent.add_child(field)
	return field

func _build_inspector() -> void:
	var block := blocks[selected]
	inspector.add_child(_label(_display(block.kind), 20))
	if block.kind == "IntervalsT":
		_spin(inspector, String(TranslationServer.translate("WORKOUT_EDITOR_REPETITIONS")), block.repeat, 1, 100, 1, func(v): _set_block_value("repeat", int(v)), true)
		for key in ["on_duration", "off_duration"]:
			_time(inspector, tr("WORKOUT_EDITOR_EFFORT" if key == "on_duration" else "WORKOUT_EDITOR_RECOVERY"), block[key], 1, 3600, func(v): _set_block_value(key, v))
		for key in ["on_power", "off_power"]:
			_spin(inspector, (String(TranslationServer.translate("WORKOUT_EDITOR_EFFORT")) if key == "on_power" else String(TranslationServer.translate("WORKOUT_EDITOR_RECOVERY"))) + " (% FTP)", float(block[key]) * 100, 0, 300, 1, func(v): _set_block_value(key, v / 100.0))
	else:
		_time(inspector, tr("WORKOUT_EDITOR_DURATION"), block.duration, 1, 86400, func(v): _set_block_value("duration", v))
		if block.kind != "FreeRide":
			_spin(inspector, tr("WORKOUT_EDITOR_STARTING_POWER_FTP" if block.kind in ["Warmup", "Cooldown", "Ramp"] else "WORKOUT_EDITOR_POWER_FTP"), float(block.power_low) * 100, 0, 300, 1, func(v): _set_block_value("power_low", v / 100.0))
			if block.kind in ["Warmup", "Cooldown", "Ramp"]:
				_spin(inspector, String(TranslationServer.translate("WORKOUT_EDITOR_ENDING_POWER_FTP")), float(block.power_high) * 100, 0, 300, 1, func(v): _set_block_value("power_high", v / 100.0))
	inspector.add_child(_label("WORKOUT_EDITOR_TEXT_MESSAGE", 18))
	message_edit = LineEdit.new()
	message_edit.placeholder_text = "WORKOUT_EDITOR_INSTRUCTION_FOR_THE_RIDER"
	if not block.events.is_empty(): message_edit.text = str(block.events[0].message)
	inspector.add_child(message_edit)
	offset_spin = _time(inspector, tr("WORKOUT_EDITOR_AFTER_SECONDS"), float(block.events[0].time) if not block.events.is_empty() else 0.0, 0, _duration(block), func(_v): pass, true)

func _set_block_value(key: String, value: Variant) -> void:
	if selected < 0: return
	blocks[selected][key] = value
	# Keep focus and pending instruction text while refreshing the chart.
	_update_timeline()
	if is_instance_valid(offset_spin): offset_spin.max_value = _duration(blocks[selected])

func _save_message() -> void:
	if selected < 0: return
	_commit_message()
	_refresh()

func _message_changed() -> bool:
	if selected < 0 or selected >= blocks.size() or not is_instance_valid(message_edit): return false
	var events: Array = blocks[selected].events
	var message := message_edit.text.strip_edges()
	if events.is_empty(): return not message.is_empty()
	return message != str(events[0].message).strip_edges() or not is_equal_approx(offset_spin.value, roundf(float(events[0].time)))

## Called when another block is chosen and when saving, so a message needs no button of its own.
## The editor shows the first message of a block. Any others from a .zwo stay.
func _commit_message() -> void:
	if not _message_changed(): return
	var events: Array = blocks[selected].events
	var message := message_edit.text.strip_edges()
	if not events.is_empty(): events.pop_front()
	if not message.is_empty(): events.append({"time":offset_spin.value, "message":message})
	events.sort_custom(func(a, b): return float(a.time) < float(b.time))

func _move(direction: int) -> void:
	var target := selected + direction
	if selected < 0 or target < 0 or target >= blocks.size(): return
	_commit_message()
	var item := blocks[selected]
	blocks.remove_at(selected)
	blocks.insert(target, item)
	_select(target)

func _duplicate() -> void:
	if selected < 0: return
	_commit_message()
	blocks.insert(selected + 1, blocks[selected].duplicate(true))
	_select(selected + 1)

func _remove() -> void:
	if selected < 0: return
	blocks.remove_at(selected)
	_select(mini(selected, blocks.size() - 1))

func _peak() -> float:
	var peak := 1.5
	for block in blocks:
		var powers: Array = [block.get("on_power", 0), block.get("off_power", 0)] if block.kind == "IntervalsT" else [block.power_low, block.power_high]
		for power in powers: peak = maxf(peak, float(power))
	return peak

func _level_y(power: float) -> float:
	var h := graph.size.y - 54.0
	return h - power / _peak() * (h - 28)

func _draw_axis() -> void:
	var font := get_theme_default_font()
	axis.draw_string(font, Vector2(0, 14), "% FTP", HORIZONTAL_ALIGNMENT_RIGHT, axis.size.x, 14, MenuStyle.MUTED)
	for level in range(0, floori(_peak() * 2.0) + 1):
		axis.draw_string(font, Vector2(0, _level_y(level * 0.5) + 5), "%d" % (level * 50), HORIZONTAL_ALIGNMENT_RIGHT, axis.size.x, 15, MenuStyle.INK)

func _draw_graph() -> void:
	var h := graph.size.y - 54.0
	var widths := _block_widths()
	var peak := _peak()
	for level in range(1, floori(peak * 2.0) + 1):
		var y := _level_y(level * 0.5)
		graph.draw_line(Vector2(0, y), Vector2(graph.size.x, y), MenuStyle.LINE, 1)
	var x := 0.0
	var font := get_theme_default_font()
	for i in range(blocks.size()):
		var block := blocks[i]
		var width := widths[i]
		var low := float(block.power_low)
		var high := float(block.power_high) if block.kind in ["Warmup", "Cooldown", "Ramp"] else low
		var free: bool = block.kind == "FreeRide"
		if free: low = .45; high = .45
		if block.kind == "IntervalsT":
			var duration := _duration(block)
			var cursor := x
			for rep in range(int(block.repeat)):
				for pair in [[block.on_duration, block.on_power], [block.off_duration, block.off_power]]:
					var part := width * float(pair[0]) / duration
					Intensity.draw_step(graph, Rect2(cursor, 28, part, h - 28), float(pair[1]), float(pair[1]), peak)
					cursor += part
		else: Intensity.draw_step(graph, Rect2(x, 28, width, h - 28), low, high, peak, free)
		graph.draw_line(Vector2(x, 0), Vector2(x, graph.size.y), MenuStyle.LINE, 1)
		if i == selected: graph.draw_rect(Rect2(x + 2, 2, width - 4, graph.size.y - 4), BLUE, false, 3)
		graph.draw_string(font, Vector2(x + 8, h + 22), "%d · %s" % [i + 1, _display(block.kind)], HORIZONTAL_ALIGNMENT_LEFT, width - 16, 14, MenuStyle.INK)
		graph.draw_string(font, Vector2(x + 8, h + 42), _clock(_duration(block)), HORIZONTAL_ALIGNMENT_LEFT, width - 16, 14, MenuStyle.MUTED)
		x += width
	if blocks.is_empty(): graph.draw_string(font, Vector2(20, 60), String(TranslationServer.translate("WORKOUT_EDITOR_ADD_A_BUILDING_BLOCK_ON_THE_LEFT")), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, MenuStyle.MUTED)

func _dialog(mode: FileDialog.FileMode) -> FileDialog:
	var d := FileDialog.new()
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.file_mode = mode
	d.title = String(TranslationServer.translate("WORKOUT_EDITOR_IMPORT_WORKOUT")) if mode == FileDialog.FILE_MODE_OPEN_FILE else String(TranslationServer.translate("WORKOUT_EDITOR_EXPORT_WORKOUT"))
	d.get_ok_button().text = "WORKOUT_EDITOR_IMPORT" if mode == FileDialog.FILE_MODE_OPEN_FILE else "WORKOUT_EDITOR_EXPORT"
	d.get_cancel_button().text = "WORKOUT_EDITOR_CANCEL"
	MenuStyle.primary(d.get_ok_button())
	d.add_filter("*.zwo", "Zwift Workout")
	add_child(d)
	return d

func _open() -> void:
	open_dialog.popup_centered_ratio(0.75)

func _export() -> void:
	save_dialog.popup_centered_ratio(0.75)

func _load_file(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		status.text = "WORKOUT_EDITOR_FAILED_TO_OPEN"
		return
	var workout := Workout.new()
	if not workout.parse(file.get_as_text()):
		status.text = workout.error
		return
	current_id = ""
	name_edit.text = workout.name
	blocks = workout.blocks.duplicate(true)
	_select(0)
	save_workout() # An imported workout belongs in the list right away.
	if current_id.is_empty(): return
	status.text = tr("WORKOUT_EDITOR_ZWO_IMPORTED")
	if not workout.skipped.is_empty(): status.text += " · " + tr("WORKOUT_EDITOR_ZWO_SKIPPED") % ", ".join(workout.skipped)

func _escape(value: String) -> String:
	return value.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;").replace("'", "&apos;")

func _save_file(path: String) -> void:
	_commit_message()
	if not path.to_lower().ends_with(".zwo"): path += ".zwo"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		status.text = "WORKOUT_EDITOR_FAILED_TO_SAVE"
		return
	file.store_line('<?xml version="1.0" encoding="UTF-8"?>')
	file.store_line("<workout_file><author>Velodrome</author><name>%s</name><description></description><sportType>bike</sportType><workout>" % _escape(name_edit.text))
	for block in blocks:
		var kind := str(block.kind)
		if kind == "Recovery": kind = "SteadyState"
		var attrs := ""
		if kind == "IntervalsT":
			attrs = ' Repeat="%d" OnDuration="%s" OffDuration="%s" OnPower="%s" OffPower="%s"' % [block.repeat, block.on_duration, block.off_duration, block.on_power, block.off_power]
		elif kind in ["Warmup", "Cooldown", "Ramp"]:
			attrs = ' Duration="%s" PowerLow="%s" PowerHigh="%s"' % [block.duration, block.power_low, block.power_high]
		elif kind == "FreeRide":
			attrs = ' Duration="%s"' % block.duration
		else:
			attrs = ' Duration="%s" Power="%s"' % [block.duration, block.power_low]
		for cadence in [["cadence", "Cadence"], ["on_cadence", "Cadence"], ["off_cadence", "CadenceResting"]]:
			if block.has(cadence[0]): attrs += ' %s="%d"' % [cadence[1], int(block[cadence[0]])]
		file.store_line("<%s%s>" % [kind, attrs])
		for event in block.events:
			file.store_line('<textevent timeoffset="%s" message="%s"/>' % [event.time, _escape(str(event.message))])
		file.store_line("</%s>" % kind)
	file.store_line("</workout></workout_file>")
	file.close()
	save_workout()
	if not current_id.is_empty(): status.text = String(TranslationServer.translate("WORKOUT_EDITOR_SAVED_FILE")) + path.get_file()
