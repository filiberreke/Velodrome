extends VBoxContainer
## Every change is saved at once, so nothing gets lost by leaving the settings with Back.
const MenuStyle := preload("res://menu_theme.gd")
var capture
var settings
var enable_button: Button
var enable_hint: Label
var options: VBoxContainer
var save_folder: LineEdit
var resolution_choice: OptionButton
var fps_choice: OptionButton
var hud_check: CheckButton
var sound_check: CheckButton
var shortcut: Button
var filling := false

func _ready() -> void:
	add_theme_constant_override("separation", 18)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuStyle.panel(MenuStyle.ICE, MenuStyle.LINE, 18, 12))
	add_child(card)
	var intro := HBoxContainer.new()
	intro.add_theme_constant_override("separation", 24)
	card.add_child(intro)
	enable_hint = Label.new()
	enable_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	enable_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	enable_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	intro.add_child(enable_hint)
	enable_button = Button.new()
	enable_button.name = "VideoEnable"
	enable_button.custom_minimum_size = Vector2(330, 52)
	enable_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	enable_button.pressed.connect(_toggle_enabled)
	intro.add_child(enable_button)
	options = VBoxContainer.new()
	options.add_theme_constant_override("separation", 10)
	add_child(options)
	var inputs := GridContainer.new()
	inputs.columns = 2
	inputs.add_theme_constant_override("h_separation", 20)
	inputs.add_theme_constant_override("v_separation", 10)
	options.add_child(inputs)
	shortcut = Button.new()
	shortcut.pressed.connect(func():
		settings.keyboard_settings.context_choice.select(0)
		settings.keyboard_settings.refresh()
		settings.appearance_tabs.current_tab = settings.keyboard_settings.get_index()
		settings.keyboard_settings.context_choice.grab_focus()
		settings.keyboard_settings.begin_capture("global", "video_capture"))
	_add_row(inputs, "VIDEO_ACTION", shortcut)
	var ride := Button.new()
	ride.text = "DEVICES_CONTROLS"
	ride.pressed.connect(func():
		settings.appearance_tabs.current_tab = settings.controller_test.get_index()
		settings.controller_test.select_mapping("race", "video_capture"))
	_add_row(inputs, "VIDEO_RIDE_MAPPING", ride)
	var path_row := HBoxContainer.new()
	save_folder = LineEdit.new()
	save_folder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_folder.text_submitted.connect(func(_text): _changed())
	save_folder.focus_exited.connect(_changed)
	path_row.add_child(save_folder)
	var browse := Button.new()
	browse.text = "VIDEO_BROWSE"
	path_row.add_child(browse)
	_add_row(inputs, "VIDEO_FOLDER", path_row)
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	picker.use_native_dialog = true
	add_child(picker)
	browse.pressed.connect(func():
		picker.current_dir = capture.folder
		picker.popup_centered_ratio(0.7))
	picker.dir_selected.connect(func(path):
		save_folder.text = path
		_changed())
	resolution_choice = OptionButton.new()
	resolution_choice.add_item("720p", 720)
	resolution_choice.add_item("1080p", 1080)
	resolution_choice.item_selected.connect(func(_index): _changed())
	_add_row(inputs, "VIDEO_RESOLUTION", resolution_choice)
	fps_choice = OptionButton.new()
	fps_choice.add_item("25", 25)
	fps_choice.add_item("30", 30)
	fps_choice.item_selected.connect(func(_index): _changed())
	_add_row(inputs, "VIDEO_FPS", fps_choice)
	hud_check = CheckButton.new()
	hud_check.toggled.connect(func(_on): _changed())
	_add_row(inputs, "VIDEO_HUD", hud_check)
	sound_check = CheckButton.new()
	sound_check.toggled.connect(func(_on): _changed())
	_add_row(inputs, "VIDEO_SOUND", sound_check)
	var limit := Label.new()
	limit.text = "VIDEO_MAX_DURATION"
	limit.add_theme_color_override("font_color", MenuStyle.MUTED)
	options.add_child(limit)
	refresh()

func _add_row(inputs: GridContainer, caption: String, control: Control) -> void:
	var label := Label.new()
	label.text = caption
	inputs.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inputs.add_child(control)

func refresh_shortcut() -> void:
	shortcut.text = settings.get_parent().keyboard_mapping.caption("global", "video_capture")

func refresh() -> void:
	filling = true
	refresh_shortcut()
	_show_enabled()
	save_folder.text = capture.folder
	resolution_choice.select(resolution_choice.get_item_index(capture.height))
	fps_choice.select(fps_choice.get_item_index(capture.fps))
	hud_check.button_pressed = capture.hud
	sound_check.button_pressed = capture.sound
	filling = false

func _show_enabled() -> void:
	enable_hint.text = "VIDEO_ENABLED_HINT" if capture.enabled else "VIDEO_DISABLED_HINT"
	enable_button.text = "VIDEO_DISABLE" if capture.enabled else "VIDEO_ENABLE"
	options.visible = capture.enabled
	for state in ["normal", "hover", "pressed", "focus"]: enable_button.remove_theme_stylebox_override(state)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: enable_button.remove_theme_color_override(state)
	if not capture.enabled: MenuStyle.primary(enable_button)

func _toggle_enabled() -> void:
	capture.enabled = not capture.enabled
	if capture.save_preferences() != OK:
		capture.enabled = not capture.enabled
		settings.save_status.text = "VIDEO_ERROR_SETTINGS"
		return
	settings.save_status.text = ""
	_show_enabled()
	settings.get_parent()._refresh_video_controls()

func _changed() -> void:
	if filling: return
	settings.save_status.text = error_text(apply())

static func error_text(error: Error) -> String:
	if error == OK: return ""
	return "VIDEO_ERROR_FOLDER" if error == ERR_FILE_BAD_PATH else "VIDEO_ERROR_SETTINGS"

func apply() -> Error:
	if not capture.enabled: return OK
	var path := save_folder.text.strip_edges()
	if not path.is_absolute_path(): return ERR_FILE_BAD_PATH
	var previous := [capture.folder, capture.height, capture.fps, capture.hud, capture.sound]
	capture.folder = path.simplify_path()
	capture.height = resolution_choice.get_selected_id()
	capture.fps = fps_choice.get_selected_id()
	capture.hud = hud_check.button_pressed
	capture.sound = sound_check.button_pressed
	if previous == [capture.folder, capture.height, capture.fps, capture.hud, capture.sound]: return OK
	var error: Error = capture.save_preferences()
	if error != OK:
		capture.folder = previous[0]
		capture.height = previous[1]
		capture.fps = previous[2]
		capture.hud = previous[3]
		capture.sound = previous[4]
	return error
