extends Control
## Timing and feedback for the Madison hand-sling.
var state: Dictionary = {}
var caption: Label
var hint: Label
var feedback_label: Label
var show_slider := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -320; offset_right = 320
	offset_top = 190; offset_bottom = 390
	caption = Label.new(); caption.position = Vector2(20,10)
	caption.add_theme_font_size_override("font_size",22); add_child(caption)
	hint = Label.new(); hint.position = Vector2(20,112); hint.size = Vector2(600,100)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size",18); add_child(hint)
	feedback_label = Label.new(); feedback_label.position = Vector2(20,190); feedback_label.size = Vector2(600,60)
	feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback_label.add_theme_font_size_override("font_size",19); add_child(feedback_label)

func update_state(value: Dictionary) -> void:
	state = value; visible = not value.is_empty()
	if not visible:
		show_slider = false
		return
	var active: bool = state.active
	var waiting: bool = not state.get("partner_present",true)
	var approaching: bool = not active or state.phase == "APPROACH"
	var positioned: bool = state.get("position_valid",true)
	var pace_ok: bool = state.get("speed_valid",true)
	show_slider = active and positioned and (pace_ok or state.phase != "APPROACH") and state.phase in ["APPROACH","GRAB","SLING"] and not waiting
	caption.text = state.get("caption", "MADISON · %s · %s" % ["Advanced" if state.advanced else "Easy",state.get("progress","")])
	hint.position.y = 112 if show_slider else 55
	var role: String = state.get("role","")
	if not role.is_empty(): role += "\n"
	var grab_key: String = state.get("grab_key","A")
	if waiting:
		hint.text = state.message + " · " + str(state.get("steer_keys","← →")) + String(TranslationServer.translate("MADISON_STEER"))
	elif approaching:
		hint.text = role + str(state.get("instruction",String(TranslationServer.translate("MADISON_FOLLOW_THE_YELLOW_LINE"))))
		if not positioned:
			hint.text += String(TranslationServer.translate("MADISON_EXCHANGE_UNAVAILABLE_DUE_TO_POOR_POSITIONING")) + str(state.get("position_reason",""))
		elif not pace_ok: hint.text += String(TranslationServer.translate("MADISON_EXCHANGE_UNAVAILABLE_DUE_TO_YOUR_SPEED")) + str(state.get("speed_reason",""))
		elif state.can_grab:
			hint.text += "\n" + str(state.get("grab_hint", grab_key + String(TranslationServer.translate("MADISON_GRAB"))))
		else:
			hint.text += String(TranslationServer.translate("MADISON_WAIT_UNTIL_YOUR_TEAMMATE_IS_WITHIN_REACH"))
	elif state.phase in ["GRAB","SLING"]:
		hint.text = role + (String(TranslationServer.translate("MADISON_RELEASE_S_SCORE_D_100")) % [grab_key,roundi(state.get("score",0.0))] if state.advanced else String(TranslationServer.translate("MADISON_AUTOMATIC_SLING_MAXIMUM_MOMENTUM_70")))
	else: hint.text = role + state.message
	if state.has("release_hint"):
		hint.text = state.release_hint
	feedback_label.text = state.get("feedback","")
	feedback_label.position.y = 190 if show_slider else 190 if approaching and (not positioned or not pace_ok) and not waiting else 115
	var height: float = 200 if show_slider else 200 if approaching and (not positioned or not pace_ok) and not waiting else 120
	if not feedback_label.text.is_empty(): height = feedback_label.position.y+60
	offset_bottom = offset_top+height
	queue_redraw()

func _draw() -> void:
	if state.is_empty(): return
	draw_style_box(preload("res://menu_theme.gd").panel(),Rect2(Vector2.ZERO,size))
	if not show_slider: return
	var bar := Rect2(20,57,size.x-40,36)
	draw_rect(bar,Color("c6cbd0"))
	var marker: float = state.get("timing_marker", state.approach_t)
	var width := 4.0
	if state.has("timing_marker"):
		_draw_window(bar, state.grab_window)
		_draw_window(bar, state.release_window)
	else:
		if state.get("grab_window_valid", false):
			_draw_window(bar, Vector2(state.grab_left, state.grab_right))
		width = maxf(width, bar.size.x * 0.35 * float(state.efficiency))
	var centre := bar.position.x + bar.size.x * marker
	var left := clampf(centre - width * 0.5, bar.position.x, bar.end.x - width)
	draw_rect(Rect2(left, bar.position.y, width, bar.size.y), Color("256da5"))
	draw_line(Vector2(centre, 51), Vector2(centre, 99), Color("152b43"), 3.0)

func _draw_window(bar: Rect2, interval: Vector2) -> void:
	var position := bar.position + Vector2(bar.size.x * interval.x, 0)
	var window_size := Vector2(bar.size.x * (interval.y - interval.x), bar.size.y)
	draw_rect(Rect2(position, window_size), Color("8dc799"))
