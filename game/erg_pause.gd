extends ColorRect
## Shown over the ERG HUD: a paused workout, or the question whether to stop an FTP test.
const Style := preload("res://menu_theme.gd")
var workout_page
var test_page
var asking := false ## An FTP test cannot pause, so this only asks for confirmation.
var card: PanelContainer
var heading: Label
var detail: Label
var resume_button: Button
var skip_button: Button
var stop_button: Button

func _ready() -> void:
	theme = Style.create()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(Style.NAVY, 0.45)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	card = PanelContainer.new()
	card.custom_minimum_size.x = 560
	card.add_theme_stylebox_override("panel", Style.sheet(32))
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	card.add_child(box)
	heading = _label(box, 30, Style.INK)
	heading.add_theme_font_override("font", Style.display())
	detail = _label(box, 20, Style.MUTED)
	resume_button = _button(box, cancel)
	Style.primary(resume_button)
	skip_button = _button(box, _skip)
	skip_button.text = "ERG_SKIP_STEP"
	stop_button = _button(box, _stop)
	Style.destructive(stop_button)
	hide()

func _label(box: Control, size: int, colour: Color) -> Label:
	var node := Label.new()
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", colour)
	box.add_child(node)
	return node

func _button(box: Control, action: Callable) -> Button:
	var node := Button.new()
	node.custom_minimum_size.y = 60
	node.pressed.connect(action)
	box.add_child(node)
	return node

func _test_running() -> bool: return test_page.test.running() or test_page.twenty_warmup

func ask() -> void:
	if workout_page.active_environment: workout_page.pause()
	elif _test_running(): asking = true
	refresh()

func cancel() -> void:
	asking = false
	if workout_page.paused: workout_page.resume()
	refresh()

func _stop() -> void:
	asking = false
	var page = workout_page if workout_page.active_environment else test_page
	page.finish(String(TranslationServer.translate("MAIN_STOPPED_MANUALLY")))
	refresh()

func _skip() -> void: workout_page.skip_step()

func refresh() -> void:
	var pausing: bool = workout_page.active_environment and workout_page.paused
	asking = asking and _test_running()
	var wanted: bool = pausing or asking
	if wanted:
		heading.text = "ERG_PAUSED" if pausing else "ERG_STOP_TEST_QUESTION"
		detail.text = ("ERG_PAUSED_IDLE" if workout_page.pause_reason == "idle" else "ERG_PAUSED_DETAIL") if pausing else "ERG_TEST_KEEPS_RUNNING"
		resume_button.text = "ERG_RESUME" if pausing else "ERG_CONTINUE_TEST"
		stop_button.text = "FTP_RAMP_HUD_STOP_TRAINING" if pausing else "FTP_RAMP_HUD_STOP_TEST"
		skip_button.visible = pausing
	if wanted == visible: return
	visible = wanted
	if wanted: resume_button.grab_focus()
	elif get_viewport() != null and is_ancestor_of_focus(): get_viewport().gui_release_focus()

func is_ancestor_of_focus() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	return focused != null and is_ancestor_of(focused)
