extends CanvasLayer
const MenuStyle := preload("res://menu_theme.gd")
# Local display preferences; no trainer or gameplay dependencies.
const OPTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const SETTINGS_PATH := "user://config/display_settings.cfg"
const LANGUAGES := ["en", "nl"]
var language_choice: OptionButton
var save_status: Label
var resolution := Vector2i(1920, 1080)
var render_scale := 0.85
var fullscreen := true
var crowd_density := 0.60
var simple_infield := false
var simple_infield_check: CheckButton
var always_show_intro := false
var intro_check: CheckButton
var race_lighting := true
var race_lighting_check: CheckButton
const FPS_LIMITS := [30, 60, 90]
var max_fps := 90
var show_fps := false
var fps_choice: OptionButton
var fps_check: CheckButton
var fps_label: Label
var fps_wait := 0.0
var preset_hint: Label
var crowd_slider: HSlider
var crowd_label: Label
var panel_root: Control
var close_button: Button
var open_button: Button
var sync_page: Control
var sync_client
var resolution_choice: OptionButton
var scale_slider: HSlider
var scale_label: Label
var fullscreen_check: CheckButton
var rider_power_record: Label
var keyboard_settings: Control
var controller_test: Control
var appearance_tabs: TabContainer
var video_settings: VBoxContainer
var ride_tabs: Button
var return_to_devices := false
var return_focus: Control
var resume_race_on_close := false
var restore_pause_menu := false

static func restore_language() -> void:
	var cfg := ConfigFile.new()
	if preload("res://config_paths.gd").load_user(cfg, "display_settings.cfg") == OK:
		var language := str(cfg.get_value("interface", "language", ""))
		if LANGUAGES.has(language):
			TranslationServer.set_locale(language)


func _ready() -> void:
	sync_client = get_node("/root/AccountSync")
	sync_client.configuration_applied.connect(_configuration_applied)
	layer = 110
	_load_settings()
	_apply_display()
	_build_menu()
	_build_fps_label()

func _configuration_applied(field: String) -> void:
	match field:
		"settings:riderPhysiology":
			get_parent().set("player_weight_kg", preload("res://player_profile.gd").new().weight_kg())
		"settings:riderProfile", "settings:riderAppearance":
			var avatar = get_parent().get("player_appearance")
			avatar.load_preferences()
			get_parent().call("apply_player_appearance", true)
		"settings:presentation":
			var cfg := preload("res://atproto_configuration.gd").load_file("display_settings.cfg")
			always_show_intro = bool(cfg.get_value("presentation","always_show_intro",false))
			intro_check.set_pressed_no_signal(always_show_intro)

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	preload("res://config_paths.gd").load_user(cfg, "display_settings.cfg")
	var device := ConfigFile.new()
	device.load(preload("res://player_storage.gd").shared_path("config/display_settings.cfg"))
	var w := int(device.get_value("display", "width", 1920))
	var h := int(device.get_value("display", "height", 1080))
	var candidate := Vector2i(w, h)
	if OPTIONS.has(candidate):
		resolution = candidate
	render_scale = clampf(float(device.get_value("display", "render_scale", 0.85)), 0.5, 1.0)
	fullscreen = bool(device.get_value("display", "fullscreen", true))
	crowd_density = clampf(float(device.get_value("arena", "crowd_density", 0.60)), 0.0, 1.0)
	simple_infield = bool(device.get_value("arena", "simple_infield", false))
	always_show_intro = bool(cfg.get_value("presentation", "always_show_intro", false))
	race_lighting = bool(device.get_value("arena", "race_lighting", true))
	var limit := int(device.get_value("display", "max_fps", 90))
	max_fps = limit if FPS_LIMITS.has(limit) else 90
	show_fps = bool(device.get_value("display", "show_fps", false))

func _apply_display() -> void:
	# Keep 2D UI at the reference viewport resolution while scaling 3D separately.
	get_window().content_scale_size = Vector2i(1920, 1080)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED if get_viewport() is SubViewport else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_viewport().scaling_3d_scale = render_scale
	Engine.max_fps = max_fps
	if fps_label != null:
		fps_label.visible = show_fps
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(resolution)
		var screen := DisplayServer.window_get_current_screen()
		var usable := DisplayServer.screen_get_usable_rect(screen)
		var pos := usable.position + (usable.size - resolution) / 2
		DisplayServer.window_set_position(pos)

func _save_settings() -> Error:
	var cfg := ConfigFile.new()
	var device_path := preload("res://player_storage.gd").shared_path("config/display_settings.cfg")
	var profile_path := preload("res://config_paths.gd").user_path("display_settings.cfg")
	var device := cfg if ProjectSettings.globalize_path(profile_path) == device_path else ConfigFile.new()
	device.load(device_path)
	cfg.set_value("interface", "language", LANGUAGES[language_choice.selected])
	device.set_value("display", "width", resolution.x)
	device.set_value("display", "height", resolution.y)
	device.set_value("display", "render_scale", render_scale)
	device.set_value("display", "fullscreen", fullscreen)
	device.set_value("display", "max_fps", max_fps)
	device.set_value("display", "show_fps", show_fps)
	device.set_value("arena", "crowd_density", crowd_density)
	device.set_value("arena", "simple_infield", simple_infield)
	device.set_value("arena", "race_lighting", race_lighting)
	cfg.set_value("presentation", "always_show_intro", always_show_intro)
	var err := device.save(device_path)
	if err == OK and device != cfg: err = cfg.save(profile_path)
	if err != OK:
		push_warning(String(TranslationServer.translate("SETTINGS_DISPLAY_SETTINGS_NOT_SAVED_D")) % err)
	return err

func _build_menu() -> void:
	var toolbar := Control.new()
	toolbar.theme = MenuStyle.create()
	toolbar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	toolbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toolbar)
	open_button = Button.new()
	open_button.text = "COMMON_SETTINGS"
	open_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	open_button.offset_left = -295
	open_button.offset_right = -64
	open_button.offset_top = 48
	open_button.offset_bottom = 100
	open_button.mouse_filter = Control.MOUSE_FILTER_STOP
	open_button.pressed.connect(toggle_menu)
	open_button.add_to_group(&"hud_toolbar")
	open_button.set_meta(&"workout_row", 1)
	open_button.set_meta(&"hud_x", [-431.0, -200.0])
	toolbar.add_child(open_button)

	panel_root = ColorRect.new()
	panel_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel_root.theme = MenuStyle.create()
	panel_root.color = Color(0.07, 0.16, 0.27, 0.46)
	panel_root.mouse_filter = Control.MOUSE_FILTER_STOP
	panel_root.visible = false
	add_child(panel_root)
	var centered := CenterContainer.new()
	centered.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel_root.add_child(centered)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1160, 900)
	var style := StyleBoxFlat.new()
	style.bg_color = MenuStyle.IVORY
	style.border_color = MenuStyle.BLUE
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	centered.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	panel.add_child(outer)
	var title := Label.new()
	title.text = "COMMON_SETTINGS"
	title.add_theme_font_override("font", MenuStyle.display())
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", MenuStyle.INK)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	outer.add_child(header)
	header.add_child(title)
	appearance_tabs = TabContainer.new()
	appearance_tabs.custom_minimum_size = Vector2(0, 620)
	appearance_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(appearance_tabs)
	ride_tabs = Button.new()
	ride_tabs.flat = true
	ride_tabs.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ride_tabs.add_theme_font_size_override("font_size", 17)
	ride_tabs.add_theme_color_override("font_color", MenuStyle.MUTED)
	ride_tabs.text = "SETTINGS_SELECT_TAB_LEFT_RIGHT_DOWN_OPTIONS_B_Z_CLOSE"
	outer.move_child(appearance_tabs, outer.get_child_count() - 1)
	outer.add_child(ride_tabs)
	outer.move_child(ride_tabs, appearance_tabs.get_index())
	var general_tab := VBoxContainer.new()
	general_tab.name = "General"
	appearance_tabs.add_child(general_tab)
	var language_row := HBoxContainer.new()
	language_row.add_theme_constant_override("separation", 14)
	general_tab.add_child(language_row)
	var language_label := Label.new()
	language_label.text = "SETTINGS_LANGUAGE"
	language_row.add_child(language_label)
	language_choice = OptionButton.new()
	language_choice.accessibility_name = tr("SETTINGS_LANGUAGE")
	language_choice.add_item("English")
	language_choice.add_item("Nederlands")
	language_choice.select(maxi(0, LANGUAGES.find(TranslationServer.get_locale())))
	language_row.add_child(language_choice)
	rider_power_record = Label.new()
	general_tab.add_child(rider_power_record)
	var display_tab := HBoxContainer.new()
	display_tab.name = "Beeld"
	display_tab.add_theme_constant_override("separation", 40)
	appearance_tabs.add_child(display_tab)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	display_tab.add_child(box)
	var display_heading := Label.new()
	display_heading.text = "DISPLAY_SETTINGS_DISPLAY_SETTINGS"
	display_heading.add_theme_color_override("font_color", MenuStyle.BLUE)
	box.add_child(display_heading)
	var res_label := Label.new()
	res_label.text = "SETTINGS_WINDOW_RESOLUTION_FULL_SCREEN_USES_THE_DISPLAY_RESOLUTION"
	box.add_child(res_label)
	resolution_choice = OptionButton.new()
	for r in OPTIONS:
		resolution_choice.add_item("%d x %d" % [r.x, r.y])
	resolution_choice.select(maxi(0, OPTIONS.find(resolution)))
	box.add_child(resolution_choice)
	var scale_header := HBoxContainer.new()
	box.add_child(scale_header)
	var label := Label.new()
	label.text = "SETTINGS_INTERNAL_RESOLUTION"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scale_header.add_child(label)
	scale_label = Label.new()
	scale_header.add_child(scale_label)
	scale_slider = HSlider.new()
	scale_slider.min_value = 0.5
	scale_slider.max_value = 1.0
	scale_slider.step = 0.05
	scale_slider.value = render_scale
	scale_slider.custom_minimum_size = Vector2(480, 25)
	scale_slider.value_changed.connect(func(v: float): scale_label.text = "%d%%" % roundi(v * 100.0))
	box.add_child(scale_slider)
	scale_label.text = "%d%%" % roundi(render_scale * 100.0)
	var crowd_header := HBoxContainer.new()
	box.add_child(crowd_header)
	var crowd_heading := Label.new()
	crowd_heading.text = "SETTINGS_CROWD_IN_STANDS_AND_INFIELD_AFTER_RESTART"
	crowd_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crowd_header.add_child(crowd_heading)
	crowd_label = Label.new()
	crowd_header.add_child(crowd_label)
	crowd_slider = HSlider.new()
	crowd_slider.min_value = 0.0
	crowd_slider.max_value = 1.0
	crowd_slider.step = 0.1
	crowd_slider.value = crowd_density
	crowd_slider.value_changed.connect(func(v: float): crowd_label.text = "%d%%" % roundi(v * 100.0))
	box.add_child(crowd_slider)
	crowd_label.text = "%d%%" % roundi(crowd_density * 100.0)
	var preset_button := Button.new()
	preset_button.name = "OudereComputer"
	preset_button.text = "DISPLAY_SETTINGS_SETTINGS_FOR_AN_OLDER_COMPUTER"
	preset_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	preset_button.tooltip_text = "SETTINGS_3D_RESOLUTION_60_NO_CROWD_SIMPLIFIED_GRAPHICS_TRAINING_LIGHTING_AND_A_"
	preset_button.pressed.connect(apply_older_computer_preset)
	box.add_child(preset_button)
	preset_hint = Label.new()
	preset_hint.text = "SETTINGS_SUGGESTED_SETTINGS_SELECTED_CHOOSE_APPLY_AND_SAVE_CROWD_AND_SIMPLIFIED"
	preset_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	preset_hint.custom_minimum_size.x = 480
	preset_hint.add_theme_color_override("font_color", MenuStyle.MUTED)
	preset_hint.visible = false
	box.add_child(preset_hint)
	box = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	display_tab.add_child(box)
	simple_infield_check = CheckButton.new()
	simple_infield_check.name = "EenvoudigMiddenplein"
	simple_infield_check.text = "DISPLAY_SETTINGS_SIMPLIFIED_GRAPHICS_AFTER_RESTART"
	simple_infield_check.button_pressed = simple_infield
	simple_infield_check.tooltip_text = "SETTINGS_SIMPLIFIED_CROWD_IN_THE_STANDS_SIMPLIFIED_TENTS_AND_SUPPORTERS_IN_THE_"
	box.add_child(simple_infield_check)
	fullscreen_check = CheckButton.new()
	fullscreen_check.text = "DISPLAY_SETTINGS_FULL_SCREEN"
	fullscreen_check.button_pressed = fullscreen
	box.add_child(fullscreen_check)
	race_lighting_check = CheckButton.new()
	race_lighting_check.text = "SETTINGS_RACE_LIGHTING"
	race_lighting_check.button_pressed = race_lighting
	race_lighting_check.tooltip_text = "SETTINGS_OFF_USE_THE_SAME_LIGHTING_FOR_RACES_AS_FOR_TRAINING"
	box.add_child(race_lighting_check)
	intro_check = CheckButton.new()
	intro_check.text = "DISPLAY_SETTINGS_SHOW_INTRO_BEFORE_EVERY_RACE"
	intro_check.button_pressed = always_show_intro
	intro_check.tooltip_text = "SETTINGS_OFF_ONLY_BEFORE_THE_FIRST_RACE_OF_THIS_SESSION_ON_BEFORE_EVERY_RACE"
	box.add_child(intro_check)
	var intro_hint := Label.new()
	intro_hint.text = "SETTINGS_OFF_FIRST_RACE_OF_THE_SESSION_ONLY_ON_EVERY_RACE"
	intro_hint.add_theme_color_override("font_color", MenuStyle.MUTED)
	intro_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro_hint.custom_minimum_size.x = 480
	box.add_child(intro_hint)
	fps_check = CheckButton.new()
	fps_check.name = "ToonFPS"
	fps_check.text = "DISPLAY_SETTINGS_SHOW_FPS"
	fps_check.button_pressed = show_fps
	fps_check.tooltip_text = "SETTINGS_SHOWS_A_SMALL_FRAMES_PER_SECOND_COUNTER_AT_THE_TOP_OF_THE_SCREEN"
	box.add_child(fps_check)
	var fps_limit_label := Label.new()
	fps_limit_label.text = "DISPLAY_SETTINGS_MAXIMUM_FRAMES_PER_SECOND"
	box.add_child(fps_limit_label)
	fps_choice = OptionButton.new()
	fps_choice.name = "MaxFPS"
	for limit in FPS_LIMITS:
		fps_choice.add_item("%d" % limit)
	fps_choice.select(FPS_LIMITS.find(max_fps))
	fps_choice.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fps_choice.custom_minimum_size.x = 160
	box.add_child(fps_choice)
	var info := Label.new()
	info.text = "SETTINGS_A_LOWER_3D_RESOLUTION_IMPROVES_PERFORMANCE_MENUS_AND_RESULTS_REMAIN_SH"
	info.add_theme_color_override("font_color", MenuStyle.MUTED)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 480
	box.add_child(info)
	box = VBoxContainer.new()
	box.name = "Strava"
	box.add_theme_constant_override("separation", 18)
	appearance_tabs.add_child(box)
	var account_heading := Label.new()
	account_heading.text = "STRAVA"
	account_heading.add_theme_color_override("font_color", MenuStyle.BLUE)
	box.add_child(account_heading)
	var account_status := Label.new()
	var client = get_parent().get("strava_client")
	var has_account := false
	if client != null:
		has_account = not str(client.tokens.get_value("tokens", "refresh_token", "")).is_empty() or not str(client.config.get_value("strava", "refresh_token", "")).is_empty()
	account_status.text = "DISPLAY_SETTINGS_ACCOUNT_CONNECTED" if has_account else "DISPLAY_SETTINGS_NO_ACCOUNT_CONNECTED_YET"
	account_status.add_theme_font_size_override("font_size", 26)
	box.add_child(account_status)
	var uploads := get_node("/root/ActivityUploads")
	var automatic := CheckBox.new()
	automatic.text = "ACTIVITY_AUTO_UPLOAD"
	automatic.button_pressed = uploads.auto_upload
	automatic.toggled.connect(uploads.set_auto_upload)
	box.add_child(automatic)
	var refresh_account := func(_message: String):
		if not is_instance_valid(account_status): return
		var connected: bool = client.has_account()
		account_status.text = tr("DISPLAY_SETTINGS_ACCOUNT_CONNECTED") if connected else tr("DISPLAY_SETTINGS_NO_ACCOUNT_CONNECTED_YET")
		if connected: account_status.text += " " + str(client.tokens.get_value("tokens", "athlete_name", ""))
	client.status_changed.connect(refresh_account)
	uploads.status_changed.connect(refresh_account)
	refresh_account.call("")

	var account_help := Label.new()
	account_help.text = "SETTINGS_1_COPY_CONFIG_STRAVA_CONFIG_EXAMPLE_CFG_TO_CONFIG_STRAVA_CONFIG_CFG_2_"
	account_help.add_theme_font_size_override("font_size", 19)
	account_help.add_theme_color_override("font_color", MenuStyle.MUTED)
	box.add_child(account_help)
	var reconnect_button := Button.new()
	reconnect_button.text = "DISPLAY_SETTINGS_RECONNECT_STRAVA" if has_account else "DISPLAY_SETTINGS_CONNECT_YOUR_STRAVA_ACCOUNT"
	reconnect_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	MenuStyle.primary(reconnect_button)
	reconnect_button.pressed.connect(func(): get_parent().get("strava_client").call("reconnect"))
	box.add_child(reconnect_button)
	controller_test = preload("res://controller_settings.gd").new()
	controller_test.name = "Besturing"
	appearance_tabs.add_child(controller_test)
	keyboard_settings = preload("res://keyboard_settings.gd").new()
	keyboard_settings.name = "Toetsenbord"
	appearance_tabs.add_child(keyboard_settings)
	video_settings = preload("res://video/video_settings.gd").new()
	video_settings.settings = self
	video_settings.capture = get_parent().video
	appearance_tabs.add_child(video_settings)
	appearance_tabs.set_tab_title(video_settings.get_index(), "VIDEO_SETTINGS")
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 12)
	outer.add_child(actions)
	save_status = Label.new()
	save_status.add_theme_color_override("font_color", MenuStyle.WOOD)
	save_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(save_status)
	var apply_button := Button.new()
	apply_button.text = "DISPLAY_SETTINGS_APPLY_AND_SAVE"
	MenuStyle.primary(apply_button)
	apply_button.custom_minimum_size = Vector2(310, 52)
	apply_button.pressed.connect(_on_apply)
	actions.add_child(apply_button)
	close_button = Button.new()
	close_button.text = "SETTINGS_CLOSE"
	close_button.pressed.connect(_close_settings)
	actions.add_child(close_button)
	close_button.reparent(header)
	header.move_child(close_button, 0)
	close_button.text = "DISPLAY_SETTINGS_BACK"
	close_button.custom_minimum_size = Vector2(210, 48)
	MenuStyle.primary(close_button)
	appearance_tabs.set_tab_title(0, "SETTINGS_GENERAL")
	appearance_tabs.set_tab_title(1, "SETTINGS_DISPLAY")
	appearance_tabs.set_tab_title(3, "DEVICES_CONTROLS")
	appearance_tabs.set_tab_title(4, "SETTINGS_KEYBOARD")
	sync_page = preload("res://account_sync_page.gd").new()
	appearance_tabs.add_child(sync_page)
	appearance_tabs.set_tab_title(sync_page.get_index(), "SYNC_TAB")
	appearance_tabs.tab_changed.connect(_on_settings_tab_changed)

func open_sync_page() -> void:
	if not panel_root.visible: toggle_menu()
	appearance_tabs.current_tab = sync_page.get_index()
	_on_settings_tab_changed(appearance_tabs.current_tab)
	ride_tabs.grab_focus()

func _on_settings_tab_changed(index: int) -> void:
	if panel_root.visible and sync_page != null and index == sync_page.get_index():
		sync_client.request_service()
	if index == video_settings.get_index(): video_settings.refresh_shortcut()
	get_parent().call("_clear_look_back")
	if controller_test != null:
		controller_test.call("set_testing", controller_test_active())

func controller_test_active() -> bool:
	return panel_root != null and panel_root.visible and controller_test != null and appearance_tabs.current_tab == controller_test.get_index()

func receive_controller_packet(packet: Dictionary) -> void:
	if controller_test != null:
		controller_test.call("receive_packet", packet)

func open_device_mapping() -> void:
	if not panel_root.visible: toggle_menu()
	return_to_devices = true
	close_button.text = "DISPLAY_SETTINGS_BACK_TO_DEVICES"
	keyboard_settings.context_choice.select(get_parent().keyboard_mapping.CONTEXTS.find(get_parent()._keyboard_profile()))
	keyboard_settings.refresh()
	appearance_tabs.current_tab = keyboard_settings.get_index()
	_on_settings_tab_changed(appearance_tabs.current_tab)
	keyboard_settings.context_choice.grab_focus()

func _close_settings() -> void:
	keyboard_settings.cancel_capture()
	panel_root.hide()
	var game := get_parent()
	game._refresh_video_controls()
	if resume_race_on_close:
		game.call("_resume_race")
	elif restore_pause_menu:
		game.exit_menu.backdrop.show()
	resume_race_on_close = false
	restore_pause_menu = false
	close_button.text = "DISPLAY_SETTINGS_BACK"
	if controller_test != null:
		controller_test.call("set_testing", false)
	if is_instance_valid(return_focus) and return_focus.is_visible_in_tree(): return_focus.grab_focus()
	get_parent().call("_clear_look_back")
	if return_to_devices:
		return_to_devices = false
		get_parent().bridge_devices.open_page()

func _on_apply() -> void:
	var video_error: Error = video_settings.apply()
	if video_error != OK:
		save_status.text = "VIDEO_ERROR_FOLDER" if video_error == ERR_FILE_BAD_PATH else "VIDEO_ERROR_SETTINGS"
		return
	resolution = OPTIONS[resolution_choice.selected]
	render_scale = float(scale_slider.value)
	fullscreen = fullscreen_check.button_pressed
	always_show_intro = intro_check.button_pressed
	race_lighting = race_lighting_check.button_pressed
	crowd_density = float(crowd_slider.value)
	simple_infield = simple_infield_check.button_pressed
	show_fps = fps_check.button_pressed
	max_fps = FPS_LIMITS[maxi(0, fps_choice.selected)]
	preset_hint.visible = false
	_apply_display()
	if _save_settings() != OK:
		save_status.text = "DISPLAY_SETTINGS_YOUR_SELECTION_COULD_NOT_BE_SAVED_PLEASE_TRY_AGAIN"
		return
	var selected_locale: String = LANGUAGES[language_choice.selected]
	if selected_locale != TranslationServer.get_locale():
		TranslationServer.set_locale(selected_locale)
		sync_client.queue_change({"locale": selected_locale})
	_close_settings()

## Fills in the lightest settings; nothing is stored until Apply.
func apply_older_computer_preset() -> void:
	scale_slider.value = 0.6
	crowd_slider.value = 0.0
	simple_infield_check.button_pressed = true
	race_lighting_check.button_pressed = false
	fps_choice.select(FPS_LIMITS.find(60))
	preset_hint.visible = true

func _build_fps_label() -> void:
	# Small and unobtrusive, top centre, above menus and HUD.
	fps_label = Label.new()
	fps_label.name = "FPS"
	fps_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	fps_label.offset_left = -60
	fps_label.offset_right = 60
	fps_label.offset_top = 6
	fps_label.offset_bottom = 30
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.add_theme_font_size_override("font_size", 16)
	fps_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.78))
	fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	fps_label.add_theme_constant_override("outline_size", 4)
	fps_label.visible = show_fps
	add_child(fps_label)

func _update_fps_label(delta: float) -> void:
	if fps_label == null or not fps_label.visible:
		return
	fps_wait -= delta
	if fps_wait > 0.0:
		return
	fps_wait = 0.5
	fps_label.text = "%d FPS" % Engine.get_frames_per_second()

func toggle_menu() -> void:
	if panel_root.visible:
		_close_settings()
	else:
		return_focus = get_viewport().gui_get_focus_owner()
		get_parent().call("_clear_look_back")
		var game := get_parent()
		game.video.stop()
		video_settings.refresh()
		var best: Dictionary = preload("res://player_profile.gd").new().all_time_power(sync_client.did()).get("1", {})
		var power := tr("PERFORMANCE_WATTS") % float(best.watts) if best.has("watts") else "—"
		rider_power_record.text = tr("POWER_RECORDS_PLAYER_BEST") % power
		restore_pause_menu = game.exit_menu.backdrop.visible
		game.exit_menu.backdrop.hide()
		resume_race_on_close = not game.race_paused and game.start_state not in ["SETUP", "INTRO"] and not game.finished
		if resume_race_on_close: game.call("_pause_race", false)
		language_choice.select(maxi(0, LANGUAGES.find(TranslationServer.get_locale())))
		save_status.text = ""
		intro_check.button_pressed = always_show_intro
		race_lighting_check.button_pressed = race_lighting
		fps_check.button_pressed = show_fps
		fps_choice.select(FPS_LIMITS.find(max_fps))
		preset_hint.visible = false
		panel_root.show()
		game._refresh_video_controls()
		_on_settings_tab_changed(appearance_tabs.current_tab)
		ride_tabs.grab_focus()

func bridge_action(button: String, from_keyboard: bool = false) -> void:
	if controller_test_active() and not from_keyboard:
		if button in ["B", "Z"] and return_to_devices:
			_close_settings()
			return
		if button == "Z":
			appearance_tabs.current_tab = 0
			ride_tabs.grab_focus()
		return
	if button in ["B", "Z"]:
		_close_settings()
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused == ride_tabs or focused is TabBar:
		if button in ["LEFT", "RIGHT"]:
			appearance_tabs.current_tab = posmod(appearance_tabs.current_tab + (-1 if button == "LEFT" else 1), appearance_tabs.get_tab_count())
			ride_tabs.grab_focus()
			return
	# A controller test can only be left through Z, so no gameplay input escapes.
	get_parent().ride_navigation.navigate(panel_root, button, ride_tabs, true)

func _process(delta: float) -> void:
	_update_fps_label(delta)
	var game := get_parent()
	var in_menu: bool = game.setup_panel != null and game.setup_panel.visible
	var training: bool = (game.training_environment != null and game.training_environment.active) or (game.piste_training != null and game.piste_training.active)
	sync_client.set_gameplay(not in_menu or training)
	open_button.text = String(TranslationServer.translate("SETTINGS_SHORTCUT")) % get_parent().keyboard_mapping.caption("global", "settings")
	ride_tabs.text = String(TranslationServer.translate("SETTINGS_TAB_LEFT_RIGHT_CONTROLLER_B_Z_TO_CLOSE_KEYBOARD")) + get_parent().keyboard_mapping.caption("menu","back") + String(TranslationServer.translate("SETTINGS_TO_CLOSE"))
	if open_button != null:
		open_button.visible = not panel_root.visible and (get_parent().get("bridge_devices") == null or not get_parent().bridge_devices.panel_root.visible)
