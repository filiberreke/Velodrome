extends VBoxContainer
signal back_requested
signal environment_requested(active: bool)
signal upload_requested(activity: Dictionary)
signal details_requested(id: String)
const Session := preload("res://derny_session.gd")
const Choices := preload("res://track_choices.gd")
var session = Session.new()
var scene: Node3D
var title: Label
var detail: Label
var result: Label
var start_button: Button
var stop_button: Button
var back_button: Button
var upload_button: Button
var result_graph: Control
var report: PanelContainer ## The full result; other exercises keep the short one.
var selected_activity := {}
var upload_status := ""
var start_speed: SpinBox
var start_speed_row: HBoxContainer
var pace_row: HBoxContainer
var pace_choice: OptionButton
var blocks_row: HBoxContainer
var block_count: SpinBox
var block_minutes: SpinBox
var block_rise: SpinBox
var rest_minutes: SpinBox
var waits_choice: CheckButton
var start_hint: Label ## Why the ride cannot start yet, beside the start button.
var game ## Set by the menu; without it there is no trainer to check.
var motor_picker: VBoxContainer
var derny_motor_button: Button
var heavy_motor_button: Button
## "derny" or "stayer" (heavy motorbike with roller); applied to the session at start.
var motor_kind := "derny"
func _ready() -> void:
	add_theme_constant_override("separation", 14)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	title = _label("TRAINING_HISTORY_DERNY_TRAINING", 34)
	detail = _label("DERNY_CHOOSE_YOUR_STARTING_SPEED_YOU_ARE_AUTOMATICALLY_PACED_DURING_THE_LEAD",22)
	motor_picker = VBoxContainer.new()
	motor_picker.add_theme_constant_override("separation", 10)
	add_child(motor_picker)
	var motor_caption := Label.new()
	motor_caption.text = "Motor"
	motor_picker.add_child(motor_caption)
	var motor_row := HBoxContainer.new()
	motor_row.add_theme_constant_override("separation", 14)
	motor_picker.add_child(motor_row)
	derny_motor_button = Button.new()
	derny_motor_button.toggle_mode = true
	derny_motor_button.button_group = ButtonGroup.new()
	derny_motor_button.button_pressed = true
	derny_motor_button.custom_minimum_size = Vector2(263, 220)
	derny_motor_button.pressed.connect(select_motor.bind("derny"))
	motor_row.add_child(derny_motor_button)
	var derny_art := TextureRect.new()
	derny_art.texture = preload("res://motor_choice_art.gd").derny(self)
	derny_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	derny_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_motor_tile(derny_motor_button, "Derny", derny_art, String(TranslationServer.translate("DERNY_UP_TO_60_AERODYNAMIC_BENEFIT_0_65_KM_H")), true)
	derny_motor_button.tooltip_text = "DERNY_SELECTED_PACER_UP_TO_60_AERODYNAMIC_BENEFIT_WHILE_DRAFTING_DEPENDING_O"
	heavy_motor_button = Button.new()
	heavy_motor_button.toggle_mode = true
	heavy_motor_button.button_group = derny_motor_button.button_group
	heavy_motor_button.tooltip_text = "DERNY_STAYER_SELECTED_PACER_UP_TO_75_AERODYNAMIC_BENEFIT_BEHIND_THE_ROLLER"
	heavy_motor_button.custom_minimum_size = Vector2(263, 220)
	heavy_motor_button.pressed.connect(select_motor.bind("stayer"))
	motor_row.add_child(heavy_motor_button)
	var stayer_art := TextureRect.new()
	stayer_art.texture = preload("res://motor_choice_art.gd").stayer(self)
	stayer_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stayer_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_motor_tile(heavy_motor_button, String(TranslationServer.translate("DERNY_HEAVY_MOTORBIKE")), stayer_art, String(TranslationServer.translate("DERNY_STAYER_UP_TO_75_AERODYNAMIC_BENEFIT_0_80_KM_H")), false)
	start_speed_row = HBoxContainer.new()
	start_speed_row.add_theme_constant_override("separation",16)
	add_child(start_speed_row)
	var speed_label := Label.new()
	speed_label.text = "DERNY_START_SPEED_AVERAGE"
	speed_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	start_speed_row.add_child(speed_label)
	start_speed = SpinBox.new()
	start_speed.min_value = Session.MIN_START_KMH
	start_speed.max_value = Session.MAX_START_KMH
	start_speed.step = 1
	start_speed.value = Session.DEFAULT_START_KMH
	start_speed.suffix = String(TranslationServer.translate("COMMON_SPEED_UNIT"))
	start_speed.custom_minimum_size.x = 180
	start_speed_row.add_child(start_speed)
	heavy_motor_button.set_meta("focus_right",start_speed.get_line_edit()) # The first setting of the next column.
	pace_row = HBoxContainer.new()
	pace_row.add_theme_constant_override("separation",16)
	add_child(pace_row)
	var tempo_label := Label.new()
	tempo_label.text = "DERNY_TEMPO"
	tempo_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pace_row.add_child(tempo_label)
	pace_choice = OptionButton.new()
	for caption in ["DERNY_TEMPO_STEPS","DERNY_TEMPO_STEADY","DERNY_TEMPO_BLOCKS"]: pace_choice.add_item(caption)
	pace_choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pace_row.add_child(pace_choice)
	blocks_row = _number_row([["DERNY_BLOCK_COUNT",1,12,4,""],["DERNY_BLOCK_MINUTES",1,20,3,"min"],["DERNY_BLOCK_RISE",1,15,5,"COMMON_SPEED_UNIT"],["DERNY_BLOCK_REST",1,20,2,"min"]])
	var numbers: Array = blocks_row.get_meta("spins")
	block_count = numbers[0]; block_minutes = numbers[1]; block_rise = numbers[2]; rest_minutes = numbers[3]
	waits_choice = CheckButton.new()
	waits_choice.text = "DERNY_WAITS_CHOICE"
	waits_choice.button_pressed = true
	add_child(waits_choice)
	result = _label("", 24)
	start_button = _button("DERNY_START_DERNY_TRAINING", begin)
	result_graph = preload("res://training_graph.gd").new()
	result_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(result_graph)
	report = preload("res://piste_result.gd").new()
	report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	report.details_requested.connect(func(id: String): details_requested.emit(id))
	add_child(report)
	upload_button = _button("PISTE_EXERCISE_PAGE_SAVE_TO_STRAVA",func(): upload_requested.emit(selected_activity))
	stop_button = _button("FTP_RAMP_HUD_STOP_TRAINING", func(): finish(String(TranslationServer.translate("MAIN_STOPPED_MANUALLY"))))
	back_button = _button("TRAINING_HISTORY_TRACK_TRAINING", leave)
	var saved_motor := CheckButton.new()
	Choices.read("derny",{"heavy_motor":saved_motor})
	if saved_motor.button_pressed: select_motor("stayer")
	saved_motor.free()
	Choices.read("derny",_choices())
	_refresh()
## The controls whose last value is kept.
func _choices() -> Dictionary:
	return {"start_speed":start_speed,"tempo":pace_choice,"block_count":block_count,"block_minutes":block_minutes,"block_rise":block_rise,"rest_minutes":rest_minutes,"waits":waits_choice}
func _apply_choices() -> void:
	session.configure_motor(motor_kind)
	session.tempo = Session.TEMPOS[pace_choice.selected]
	session.block_count = int(block_count.value)
	session.block_minutes = int(block_minutes.value)
	session.block_rise_kmh = int(block_rise.value)
	session.rest_minutes = int(rest_minutes.value)
	session.waits = waits_choice.button_pressed
	Choices.write("derny",_choices().merged({"heavy_motor":heavy_motor_button}))
func _label(text: String, font_size: int) -> Label:
	var node := Label.new()
	node.text = text
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size", font_size)
	add_child(node)
	return node
## Numbers side by side under their captions: [caption, lowest, highest, value, unit].
func _number_row(items: Array, colours: Array = []) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	add_child(row)
	var spins := []
	for i in range(items.size()):
		var item: Array = items[i]
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation",2)
		row.add_child(cell)
		var caption := Label.new()
		caption.text = item[0]
		caption.add_theme_font_size_override("font_size",16)
		caption.add_theme_color_override("font_color",colours[i] if i < colours.size() else preload("res://menu_theme.gd").MUTED)
		cell.add_child(caption)
		var spin := SpinBox.new()
		spin.min_value = item[1]; spin.max_value = item[2]; spin.value = item[3]
		spin.suffix = String(TranslationServer.translate(item[4])) if not item[4].is_empty() else ""
		cell.add_child(spin)
		spins.append(spin)
		spin.set_meta("row_spins",spins) # Left and right change the value, so up and down walk along the row.
	row.set_meta("spins",spins)
	return row
func _button(text: String, action: Callable) -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size.y = 48
	node.pressed.connect(action)
	add_child(node)
	return node

func _motor_tile(button: Button, caption: String, artwork: Control, stats: String, selected: bool) -> void:
	var style := preload("res://menu_theme.gd")
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, style.panel(style.PALE if selected else style.IVORY, style.BLUE if selected else style.LINE, 12, 10))
	button.add_theme_stylebox_override("focus", style.focus_ring(10))
	var content := VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 14; content.offset_right = -14; content.offset_top = 12; content.offset_bottom = -12
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 8)
	button.add_child(content)
	var heading := Label.new()
	heading.text = caption
	heading.add_theme_font_override("font", style.display())
	heading.add_theme_font_size_override("font_size", 22)
	heading.add_theme_color_override("font_color", style.BLUE if selected else style.MUTED)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(heading)
	button.set_meta("heading", heading)
	artwork.custom_minimum_size.y = 100
	artwork.size_flags_vertical = Control.SIZE_EXPAND_FILL
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(artwork)
	var description := Label.new()
	description.text = stats
	description.add_theme_font_size_override("font_size", 18)
	description.add_theme_color_override("font_color", style.INK if selected else style.MUTED)
	description.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(description)
	button.set_meta("description", description)
func _style_tile(button: Button, selected: bool) -> void:
	var style := preload("res://menu_theme.gd")
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, style.panel(style.PALE if selected else style.IVORY, style.BLUE if selected else style.LINE, 12, 10))
	(button.get_meta("heading") as Label).add_theme_color_override("font_color", style.BLUE if selected else style.MUTED)
	(button.get_meta("description") as Label).add_theme_color_override("font_color", style.INK if selected else style.MUTED)
func select_motor(kind: String) -> void:
	if session.running(): return
	motor_kind = "stayer" if kind == "stayer" else "derny"
	# Piste exercises and the madison reuse this page with a session that has no motor.
	if session.has_method("configure_motor"): session.configure_motor(motor_kind)
	derny_motor_button.set_pressed_no_signal(motor_kind == "derny")
	heavy_motor_button.set_pressed_no_signal(motor_kind == "stayer")
	_style_tile(derny_motor_button, motor_kind == "derny")
	_style_tile(heavy_motor_button, motor_kind == "stayer")
	start_speed.max_value = session.max_start_kmh()
	start_button.text = "DERNY_START_STAYER_TRAINING" if motor_kind == "stayer" else "DERNY_START_DERNY_TRAINING"
func begin() -> void:
	if session.running(): return
	_apply_choices()
	prepare_new_training()
	environment_requested.emit(true)
	if session.running() and is_inside_tree(): get_viewport().gui_release_focus() # Enter must not press Stop.

func prepare_new_training() -> void:
	if session.running(): return
	selected_activity = {}
	upload_status = ""
	session.phase = "IDLE"
	result_graph.set_samples([])
	if report != null: report.clear()
	_refresh()
func finish(reason: String) -> void:
	if is_instance_valid(scene) and scene.active: scene.finish_session(reason)
	else: session.stop(reason)
	_refresh()
func leave() -> void:
	if session.running(): finish(String(TranslationServer.translate("MAIN_LEAVE_TRAINING")))
	environment_requested.emit(false)
	back_requested.emit()
func show_activity(activity: Dictionary, message: String = "TRAINING_ACTIVITY_SAVED") -> void:
	selected_activity = activity
	upload_status = String(tr(message))
	result_graph.show_ride(activity)
	if has_report(): _present_report(activity)
	_refresh()
func has_report() -> bool: return report != null and preload("res://piste_report.gd").covers(selected_activity)

func _present_report(activity: Dictionary) -> void:
	var saved: bool = not activity.get("demo",false) and not get_node("/root/ActivityUploads").store.load_activity(str(activity.get("id",""))).is_empty()
	var reason := str(activity.get("reason",""))
	report.present(reason if not reason.is_empty() else "DERNY_TRAINING_SAVED_BEFORE_COMPLETION",activity,saved)

func _process(_dt: float) -> void: _refresh()
func _refresh() -> void:
	if start_button == null: return
	var running := session.running()
	var has_result := not selected_activity.is_empty()
	start_speed_row.visible = not running
	pace_row.visible = not running
	blocks_row.visible = not running and Session.TEMPOS[pace_choice.selected] == "blocks"
	waits_choice.visible = not running
	_refresh_start()
	start_speed.editable = not running
	start_button.visible = not running
	stop_button.hide()
	detail.visible = not running and not has_result
	result_graph.visible = has_result and not has_report()
	upload_button.visible = has_result and not has_report()
	report.visible = has_report() and not running
	result.visible = not has_report()
	upload_button.disabled = selected_activity.get("samples",[]).size() < 2
	if has_result:
		var duration: int = int(selected_activity.get("duration_s",0))
		result.text = String(TranslationServer.translate("DERNY_S_D_02D_2F_KM_STARTING_SPEED_D_KM_H_HIGHEST_COMPLETED_STEP_D_KM_H_S")) % [selected_activity.get("reason","") if not str(selected_activity.get("reason","")).is_empty() else String(TranslationServer.translate("DERNY_TRAINING_SAVED_BEFORE_COMPLETION")),duration/60,duration%60,float(selected_activity.get("distance_m",0))/1000,int(selected_activity.get("start_speed_kmh",Session.DEFAULT_START_KMH)),int(selected_activity.get("completed_kmh",0)),upload_status]
		if selected_activity.get("demo",false): result.text += String(TranslationServer.translate("TRAINING_PC_TEST_RIDE_SIMULATED_ACTIVITY"))
	elif session.phase == "RESULT": result.text = session.reason
	else: result.text = _saved_hint()

## The start button waits for the trainer and says why.
func _refresh_start() -> void:
	var blocker: String = game._piste_start_blocker() if game != null and not session.running() else ""
	start_button.disabled = not blocker.is_empty()
	if start_hint == null: return
	start_hint.text = blocker
	start_hint.visible = start_button.visible and start_button.disabled

func _saved_hint() -> String:
	return "PISTE_PC_RIDE_NOT_SAVED" if game != null and not game.trainer_seen else "PISTE_EXERCISE_PAGE_EVERY_TRAINING_SESSION_IS_SAVED_LOCALLY_YOU_CAN_UPLOAD_TO_STRAVA_AFTER"
