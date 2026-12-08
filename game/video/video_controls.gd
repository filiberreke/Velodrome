extends CanvasLayer
const MenuStyle := preload("res://menu_theme.gd")
var game
var video
var button: Button
var indicator: Label
var feedback: Label
var feedback_timer: Timer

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
	indicator = Label.new()
	indicator.add_theme_color_override("font_color", Color("ffe9ed"))
	indicator.add_theme_stylebox_override("normal", MenuStyle.panel(Color("8f1934"), Color("d64a60"), 8, 8))
	row.add_child(indicator)
	button = Button.new()
	button.custom_minimum_size = Vector2(120, 44)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(game._toggle_video)
	row.add_child(button)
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
	button.visible = game._video_can_start() or recording
	button.disabled = video.busy() and not recording
	button.text = "VIDEO_STOP" if recording else "VIDEO_RECORD"
	button.tooltip_text = tr("VIDEO_ACTION") + " · " + game.keyboard_mapping.caption("global", "video_capture")
	indicator.visible = recording and video.started >= 0
	set_process(indicator.visible)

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
	var seconds: int = video.elapsed_ms() / 1000
	indicator.text = tr("VIDEO_INDICATOR") % [seconds / 60, seconds % 60]
