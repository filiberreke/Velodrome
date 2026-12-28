extends CanvasLayer
const MenuStyle := preload("res://menu_theme.gd")
var game
var video
var button: Button
var indicator: Label
var feedback: Label
var feedback_timer: Timer
var hud_row: HBoxContainer
## Red Stop button that pulses while a recording runs (one box shared by every button state).
const REC_BRIGHT := Color("e01e3c")
const REC_DARK := Color("6e0d22")
var rec_style: StyleBoxFlat
var rec_styled := false

func _ready() -> void:
	layer = 120
	var screen := Control.new()
	add_child(screen)
	screen.size = Vector2(1920, 1080)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.theme = MenuStyle.create()
	var row := HBoxContainer.new()
	screen.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.offset_top = 104
	row.offset_bottom = 148
	row.offset_left = -192
	row.offset_right = -72
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_END
	# During a race the Record button joins the bottom button row, between settings and exit.
	row.add_to_group(&"hud_toolbar")
	row.set_meta(&"workout_row", 0)
	row.set_meta(&"hud_x", [-196.0, -68.0])
	row.set_meta(&"hud_height", 52.0)
	# Without video capture this place closes up (see race_hud._place_toolbar).
	row.set_meta(&"hud_optional", true)
	hud_row = row
	indicator = Label.new()
	indicator.add_theme_color_override("font_color", Color("ffe9ed"))
	indicator.add_theme_stylebox_override("normal", MenuStyle.panel(Color("8f1934"), Color("d64a60"), 8, 8))
	row.add_child(indicator)
	button = Button.new()
	button.custom_minimum_size = Vector2(120, 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(game._toggle_video)
	row.add_child(button)
	rec_style = MenuStyle.logo_card(REC_BRIGHT, MenuStyle.NAVY, 2, Color("8f1934"), 10, 4, 12)
	feedback = Label.new()
	feedback.add_theme_stylebox_override("normal", MenuStyle.panel(MenuStyle.IVORY, MenuStyle.LINE, 8, 8))
	feedback.add_theme_color_override("font_color", MenuStyle.INK)
	feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(feedback)
	feedback.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	feedback.grow_horizontal = Control.GROW_DIRECTION_BOTH
	feedback.offset_top = 54
	feedback_timer = Timer.new()
	feedback_timer.one_shot = true
	feedback_timer.wait_time = 3.5
	add_child(feedback_timer)
	feedback_timer.timeout.connect(feedback.hide)
	video.changed.connect(_status_changed)
	refresh()
	feedback.hide()

func refresh() -> void:
	var recording: bool = video.busy() and not video.stop_requested
	var available: bool = video.enabled or recording
	if hud_row.visible != available:
		hud_row.visible = available
		for hud in get_tree().get_nodes_in_group(&"race_hud_layouts"):
			if hud is Control and hud.is_visible_in_tree(): hud.call("_place_toolbar")
	button.visible = game._video_can_start() or recording
	button.disabled = video.busy() and not recording
	button.text = "VIDEO_STOP" if recording else "VIDEO_RECORD"
	_style_stop(recording)
	button.tooltip_text = tr("VIDEO_ACTION") + " · " + game.keyboard_mapping.caption("global", "video_capture")
	indicator.visible = recording and video.started >= 0 and not _in_race_row()
	set_process(recording and video.started >= 0)

## In the race button row there is no room for the timer; the Stop button shows it is recording.
func _in_race_row() -> bool:
	return hud_row != null and bool(hud_row.get_meta(&"hud_active", false))

func _style_stop(recording: bool) -> void:
	if recording == rec_styled: return
	rec_styled = recording
	for state in ["normal", "hover", "pressed", "focus"]:
		if recording: button.add_theme_stylebox_override(state, rec_style)
		else: button.remove_theme_stylebox_override(state)
	for colour in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		if recording: button.add_theme_color_override(colour, Color.WHITE)
		else: button.remove_theme_color_override(colour)
	rec_style.bg_color = REC_BRIGHT

func _status_changed() -> void:
	refresh()
	if video.status.is_empty():
		feedback.hide()
		return
	feedback.text = video.status
	feedback.reset_size()
	feedback.show()
	if video.status == "VIDEO_STARTING": feedback_timer.stop()
	else: feedback_timer.start()

func _process(_delta: float) -> void:
	indicator.visible = not _in_race_row()
	# Blink once per second: bright red for the first half, a quick fade to dark red and back.
	var phase: float = fmod(Time.get_ticks_msec() / 1000.0, 1.0)
	var glow: float = 1.0 if phase < 0.5 else 0.5 + 0.5 * cos((phase - 0.5) * 2.0 * TAU)
	rec_style.bg_color = REC_DARK.lerp(REC_BRIGHT, glow)
	var seconds: int = video.elapsed_ms() / 1000
	indicator.text = tr("VIDEO_INDICATOR") % [seconds / 60, seconds % 60]
