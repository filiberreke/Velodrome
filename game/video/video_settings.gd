extends VBoxContainer
var capture
var settings
var save_folder: LineEdit
var resolution_choice: OptionButton
var fps_choice: OptionButton
var hud_check: CheckButton
var sound_check: CheckButton
var shortcut: Button

func _ready() -> void:
	var inputs := GridContainer.new()
	inputs.columns = 2
	inputs.add_theme_constant_override("h_separation", 20)
	inputs.add_theme_constant_override("v_separation", 10)
	add_child(inputs)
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
	picker.dir_selected.connect(func(path): save_folder.text = path)
	resolution_choice = OptionButton.new()
	resolution_choice.add_item("720p", 720)
	resolution_choice.add_item("1080p", 1080)
	_add_row(inputs, "VIDEO_RESOLUTION", resolution_choice)
	fps_choice = OptionButton.new()
	fps_choice.add_item("25", 25)
	fps_choice.add_item("30", 30)
	_add_row(inputs, "VIDEO_FPS", fps_choice)
	hud_check = CheckButton.new()
	_add_row(inputs, "VIDEO_HUD", hud_check)
	sound_check = CheckButton.new()
	_add_row(inputs, "VIDEO_SOUND", sound_check)
	var limit := Label.new()
	limit.text = "VIDEO_MAX_DURATION"
	add_child(limit)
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
	refresh_shortcut()
	save_folder.text = capture.folder
	resolution_choice.select(resolution_choice.get_item_index(capture.height))
	fps_choice.select(fps_choice.get_item_index(capture.fps))
	hud_check.button_pressed = capture.hud
	sound_check.button_pressed = capture.sound

func apply() -> Error:
	var path := save_folder.text.strip_edges()
	if not path.is_absolute_path(): return ERR_FILE_BAD_PATH
	var previous := [capture.folder, capture.height, capture.fps, capture.hud, capture.sound]
	capture.folder = path.simplify_path()
	capture.height = resolution_choice.get_selected_id()
	capture.fps = fps_choice.get_selected_id()
	capture.hud = hud_check.button_pressed
	capture.sound = sound_check.button_pressed
	var error: Error = capture.save_preferences()
	if error != OK:
		capture.folder = previous[0]
		capture.height = previous[1]
		capture.fps = previous[2]
		capture.hud = previous[3]
		capture.sound = previous[4]
	return error
