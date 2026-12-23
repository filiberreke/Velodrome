extends CanvasLayer
## Shared application exit and race pause controls, above every menu overlay.
const MenuStyle := preload("res://menu_theme.gd")
var game
var exit_button: Button
var backdrop: ColorRect
var heading: Label
var detail: Label
var resume_button: Button
var leave_button: Button
var logout_button: Button
var settings_button: Button
var stop_race_button: Button
var confirming_leave := false
var quitting_application := false
var returning_to_menu := false
var resume_race_after_quit := false
var video_results: PanelContainer
var video_session := ""

func setup(owner_game: Node) -> void:
	game = owner_game
	layer = 100
	var screen := Control.new()
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.theme = MenuStyle.create()
	exit_button = Button.new()
	screen.add_child(exit_button)
	exit_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	exit_button.offset_left = -60
	exit_button.offset_right = -8
	exit_button.offset_top = 48
	exit_button.offset_bottom = 100
	exit_button.icon = MenuStyle.icon('<path d="M10 4H4v16h6M14 8l4 4-4 4M8 12h10"/>')
	exit_button.tooltip_text = "EXIT_GAME"
	exit_button.pressed.connect(show_quit)
	exit_button.add_to_group(&"hud_toolbar")
	# In trainings the exit button goes to the top-right corner instead of the bottom row.
	exit_button.set_meta(&"hud_corner", true)
	backdrop = ColorRect.new()
	screen.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.05, 0.10, 0.78)
	var center := CenterContainer.new()
	backdrop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	panel.add_theme_stylebox_override("panel", MenuStyle.sheet(32))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	panel.add_child(box)
	heading = Label.new()
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 30)
	heading.add_theme_font_override("font", MenuStyle.display())
	box.add_child(heading)
	detail = Label.new()
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail.add_theme_color_override("font_color", MenuStyle.MUTED)
	box.add_child(detail)
	video_results = preload("res://video/video_clip_list.gd").new()
	video_results.custom_minimum_size.x = 620
	box.add_child(video_results)
	game.video.saved.connect(func(session):
		if session == video_session: video_results.show_clips(game.video.clips[session]))
	resume_button = Button.new()
	resume_button.custom_minimum_size.y = 60
	MenuStyle.primary(resume_button)
	resume_button.pressed.connect(cancel_or_resume)
	box.add_child(resume_button)
	settings_button = Button.new()
	settings_button.text = "COMMON_SETTINGS"
	settings_button.custom_minimum_size.y = 60
	settings_button.pressed.connect(func(): game.get_node("GameSettings").toggle_menu())
	box.add_child(settings_button)
	stop_race_button = Button.new()
	stop_race_button.text = "EXIT_STOP_RACE"
	stop_race_button.custom_minimum_size.y = 60
	stop_race_button.pressed.connect(func(): game.leave_race_with_videos())
	box.add_child(stop_race_button)
	leave_button = Button.new()
	leave_button.custom_minimum_size.y = 60
	MenuStyle.destructive(leave_button)
	leave_button.pressed.connect(_leave_pressed)
	box.add_child(leave_button)
	logout_button = Button.new()
	logout_button.text = "EXIT_LOGOUT_PLAYER"
	logout_button.custom_minimum_size.y = 60
	logout_button.pressed.connect(game._logout_player)
	box.add_child(logout_button)
	hide_pause()

func set_exit_visible(value: bool) -> void:
	exit_button.visible = value and not backdrop.visible

func show_pause() -> void:
	logout_button.hide()
	quitting_application = false
	confirming_leave = false
	heading.text = "EXIT_PAUSED"
	detail.text = "EXIT_CHOICE"
	resume_button.text = "EXIT_RESUME"
	leave_button.text = "EXIT_LEAVE_RACE"
	settings_button.show()
	stop_race_button.hide()
	backdrop.show()
	exit_button.hide()
	resume_button.grab_focus()

func hide_pause() -> void:
	resume_race_after_quit = false
	video_session = ""
	video_results.hide()
	returning_to_menu = false
	quitting_application = false
	backdrop.hide()
	detail.show()
	leave_button.show()
	logout_button.hide()
	confirming_leave = false
	resume_button.release_focus()
	leave_button.release_focus()

func cancel_or_resume() -> void:
	if game.video_quitting: return
	if quitting_application and resume_race_after_quit:
		game._resume_race()
	elif quitting_application or returning_to_menu:
		hide_pause()
		set_exit_visible(true)
	elif confirming_leave: show_pause()
	else: game._resume_race()

func show_quit() -> void:
	if game.video_quitting: return
	game.video.stop()
	var race_in_progress: bool = not game.finished and game.start_state not in ["SETUP", "INTRO"]
	resume_race_after_quit = race_in_progress and not game.race_paused
	if resume_race_after_quit: game._pause_race(false)
	returning_to_menu = false
	quitting_application = true
	confirming_leave = false
	heading.text = "EXIT_PAUSED" if race_in_progress else "EXIT_CHOICE"
	detail.text = "EXIT_CANNOT_RESUME"
	detail.visible = race_in_progress
	resume_button.text = "COMMON_BACK"
	leave_button.text = "EXIT_GAME"
	logout_button.show()
	stop_race_button.visible = race_in_progress
	settings_button.hide()
	backdrop.show()
	exit_button.hide()
	resume_button.grab_focus()

func show_logging_out() -> void:
	heading.text = "EXIT_LOGGING_OUT"
	detail.hide()
	resume_button.hide()
	leave_button.hide()
	stop_race_button.hide()
	logout_button.hide()

func _leave_pressed() -> void:
	if quitting_application:
		game._quit_application()
		return
	if confirming_leave:
		game.leave_race_with_videos()
		return
	confirming_leave = true
	settings_button.hide()
	heading.text = "EXIT_CONFIRM_RACE"
	detail.text = "SPRINT_LEAVE_LIVE" if game.sprint_controller.enabled() else "EXIT_NO_RESUME"
	resume_button.text = "COMMON_BACK"
	leave_button.text = "EXIT_BACK_OMNIUM" if game.omnium_race.enabled() else "EXIT_MAIN_MENU"
	resume_button.grab_focus()

func show_results_leave() -> void:
	logout_button.hide()
	stop_race_button.hide()
	quitting_application = false
	returning_to_menu = true
	confirming_leave = true
	heading.text = "EXIT_CLOSE_RESULTS"
	detail.text = "EXIT_CONFIRM_OMNIUM" if game.omnium_race.enabled() else "EXIT_CONFIRM_RESULTS"
	resume_button.text = "EXIT_VIEW_RESULTS"
	leave_button.text = "EXIT_BACK_OMNIUM" if game.omnium_race.enabled() else "EXIT_RACE_SELECTION"
	settings_button.hide()
	backdrop.show()
	exit_button.hide()
	resume_button.grab_focus()


func show_video_results(session: String) -> void:
	show_results_leave()
	video_session = session
	heading.text = "VIDEO_RACE_STOPPED"
	detail.hide()
	leave_button.hide()
	resume_button.text = "SETTINGS_CLOSE"
	video_results.show_clips(game.video.clips.get(session, []))
