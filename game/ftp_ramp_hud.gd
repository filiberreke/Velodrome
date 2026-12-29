extends "res://race_hud.gd"
## FTP test overlay reusing the race metrics and power meter, not the menu sheet.
signal stop_requested
var ftp_page
var workout_name: Label
var workout_progress: Label
var intensity_value: Label
var shown_intensity := 1.0
const CLOCK_ICON := '<circle cx="24" cy="24" r="18" fill="#0a1b49" stroke="#6ecbf4" stroke-width="5"/><path d="M24 13 V24 L32 29" fill="none" stroke="#ffd064" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"/>'
var tile_icons := {"HUD_GEAR": hud_icon(CASSETTE_ICON), "ERG_TIME_LEFT": hud_icon(CLOCK_ICON)}
var live_power_label: Label
var step_panel: PanelContainer
var step_rows: VBoxContainer
var step_scroll: ScrollContainer
var step_caption: Label
var workout_speed_card: PanelContainer
var workout_speed: Label
var timeline := preload("res://erg_step_timeline.gd").new()
var timeline_card: PanelContainer
var timeline_message: Label
var ramp_dial: Control
const RampProtocol := preload("res://ftp_ramp.gd")
var phase_caption: Label
var ftp_panel: PanelContainer
var ftp_value: Label
var best_value: Label
var graph_panel: PanelContainer
var profile_graph: Control
var workout_panel: PanelContainer
var workout_graph: Control
var stop_test: Button
var current_step := -999
var step_labels: Dictionary = {}
var twenty_detail: Label

func reset_for_session() -> void:
	current_step = -999
	step_labels.clear()
	workout_panel.hide()
	if step_rows != null:
		for child in step_rows.get_children():
			step_rows.remove_child(child)
			child.queue_free()

func _ready() -> void:
	super._ready()
	exit_in_corner = true
	for node in [map_panel, nearby_panel, points_panel, team_laps_panel, solo_panel, bottom_bar, developer_panel, signals]:
		node.hide()
	energy_panel.hide()
	slipstream_heading.hide()
	slipstream_bar.hide()
	popup.hide()
	status_panel.hide()
	left_stack.offset_top = 150.0
	left_stack.offset_bottom = 780.0
	power_panel.show()
	var metrics_column: VBoxContainer = power_panel.get_child(0) as VBoxContainer
	live_power_label = _metric(metrics_column, String(TranslationServer.translate("WORKOUT_POWER")), "— W")
	# Standard top-left race panel supplies speed, heart rate, cadence, and gearing.
	# The centre remains the unmodified race power meter with its red target arrow.
	power_meter.show()
	power_meter.exact_target = true
	_build_workout_speed()
	_build_dial()
	_build_ftp()
	_build_steps()
	_build_profile()
	_build_stop()
	_build_timeline()
	workout_panel.visibility_changed.connect(_workout_layout_changed)

func _build_timeline() -> void:
	timeline_card = panel(self, Control.PRESET_LEFT_WIDE, left_stack.offset_left, 112, left_stack.offset_right, workout_panel.offset_top - 12)
	timeline_card.add_theme_stylebox_override("panel", style(Color(MenuStyle.ICE, 0.85)))
	var column := VBoxContainer.new()
	timeline_card.add_child(column)
	workout_name = text("", 22, MenuStyle.NAVY)
	workout_name.add_theme_font_override("font", MenuStyle.display())
	workout_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	workout_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	column.add_child(workout_name)
	workout_progress = text("", 17, MenuStyle.NAVY)
	column.add_child(workout_progress)
	var intensity := HBoxContainer.new()
	column.add_child(intensity)
	var intensity_caption := text("MENU_INTENSITY", 17, MenuStyle.NAVY)
	intensity_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intensity.add_child(intensity_caption)
	_intensity_mark(intensity, "−")
	intensity_value = text("100 %", 20, MenuStyle.NAVY)
	intensity_value.custom_minimum_size.x = 64
	intensity_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intensity.add_child(intensity_value)
	_intensity_mark(intensity, "+")
	timeline.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(timeline)
	timeline_message = text("", 16, MenuStyle.NAVY)
	timeline_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(timeline_message)
	timeline_card.hide()

## Left and right change the intensity, so these are signs and not buttons.
func _intensity_mark(row: Control, sign: String) -> void:
	var mark := text(sign, 24, MenuStyle.NAVY)
	mark.add_theme_font_override("font", preload("res://erg_help.gd").bold(self))
	row.add_child(mark)

func _build_workout_speed() -> void:
	workout_speed_card = panel(self, Control.PRESET_CENTER_TOP, -558, 14, -416, 110)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	workout_speed_card.add_child(column)
	column.add_child(text("HUD_SPEED", 13, MUTED))
	var row := HBoxContainer.new()
	column.add_child(row)
	workout_speed = text("—", 24)
	workout_speed.add_theme_font_override("font", MenuStyle.display())
	row.add_child(workout_speed)
	var unit := text("COMMON_SPEED_UNIT", 14, MUTED)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(unit)
	workout_speed_card.hide()

func _build_dial() -> void:
	ramp_dial = preload("res://ftp_ramp_dial.gd").new()
	var card := panel(left_stack, Control.PRESET_TOP_LEFT, 0, 0, 0, 0)
	card.add_child(ramp_dial)

func _build_steps() -> void:
	step_panel = panel(self, Control.PRESET_TOP_RIGHT, -378, 367, -32, 685)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	step_panel.add_child(column)
	column.add_child(text(String(TranslationServer.translate("WORKOUT_POWER_STEPS")), 20, ACCENT))
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var target_label := text(String(TranslationServer.translate("FTP_RAMP_HUD_TARGET")), 16, MUTED)
	target_label.custom_minimum_size.x = 115
	heading.add_child(target_label)
	var watt_label := text("FTP_RAMP_HUD_AVG_W", 16, MUTED)
	watt_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(watt_label)
	heading.add_child(text(String(TranslationServer.translate("FTP_RAMP_HUD_AVG_HR")), 16, MUTED))
	step_scroll = ScrollContainer.new()
	step_scroll.custom_minimum_size.y = 215
	step_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(step_scroll)
	step_rows = VBoxContainer.new()
	step_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	step_rows.add_theme_constant_override("separation", 5)
	step_scroll.add_child(step_rows)

func _build_ftp() -> void:
	ftp_panel = panel(self, Control.PRESET_TOP_RIGHT, -378, 156, -32, 350)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	ftp_panel.add_child(column)
	column.add_child(text(String(TranslationServer.translate("FTP_RAMP_HUD_ESTIMATED_FTP")), 18, ACCENT))
	ftp_value = text("— W", 49)
	column.add_child(ftp_value)
	best_value = text("FTP_RAMP_HUD_NO_BEST", 19, MUTED)
	column.add_child(best_value)
	twenty_detail = text(String(TranslationServer.translate("FTP_RAMP_HUD_75_OF_BEST_60_SECONDS")), 15, MUTED)
	column.add_child(twenty_detail)
	phase_caption = text("", 19, ACCENT)
	phase_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(phase_caption)

func _build_profile() -> void:
	graph_panel = panel(self, Control.PRESET_BOTTOM_WIDE, 32, -246, -32, -24)
	graph_panel.add_theme_stylebox_override("panel", style())
	var column := VBoxContainer.new()
	graph_panel.add_child(column)
	column.add_child(text(String(TranslationServer.translate("FTP_RAMP_HUD_POWER_PROFILE_TARGET_AND_ACTUAL")), 16, ACCENT))
	profile_graph = preload("res://ftp_ramp_profile_graph.gd").new()
	profile_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(profile_graph)
	var analytics := preload("res://ride_analysis_theme.gd")
	workout_panel = panel(self, Control.PRESET_BOTTOM_WIDE, 32, -246, -32, -24)
	workout_panel.add_theme_stylebox_override("panel", analytics.Menu.panel(analytics.SURFACE, analytics.LINE, 14, 14))
	workout_graph = preload("res://erg_workout_graph.gd").new()
	workout_panel.add_child(workout_graph)
	workout_panel.hide()

func _build_stop() -> void:
	stop_test = Button.new()
	stop_test.text = "FTP_RAMP_HUD_STOP_TEST"
	stop_test.focus_mode = Control.FOCUS_NONE
	stop_test.custom_minimum_size = Vector2(260, 48)
	stop_test.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	stop_test.offset_left = -310
	stop_test.offset_right = -32
	stop_test.offset_top = 702
	stop_test.offset_bottom = 752
	stop_test.pressed.connect(_stop_ramp)
	add_child(stop_test)

func _workout_layout_changed() -> void:
	timeline_card.visible = workout_panel.visible
	left_stack.visible = not workout_panel.visible
	workout_speed_card.visible = workout_panel.visible
	power_panel.visible = not workout_panel.visible
	if workout_panel.is_visible_in_tree():
		place_workout_button(stop_test, 3)
	else:
		stop_test.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		stop_test.offset_left = -310
		stop_test.offset_right = -32
		stop_test.offset_top = 702
		stop_test.offset_bottom = 752
	_place_toolbar()

func place_workout_button(button: Control, row: int) -> void:
	if not workout_panel.is_visible_in_tree(): return
	# The radio bar takes the lowest row of the stack, the buttons move up one.
	if radio_bar_shown(): row += 1
	if not record_shown(): row = maxi(0, row - 1)
	button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	button.offset_right = workout_panel.offset_right
	button.offset_left = button.offset_right - 278
	button.offset_bottom = workout_panel.offset_top - 12 - row * 60
	button.offset_top = button.offset_bottom - 52

func _place_toolbar() -> void:
	super._place_toolbar()
	# Stop is not a toolbar button, but it shares the stack (and moves with Radio).
	if workout_panel != null and workout_panel.is_visible_in_tree(): place_workout_button(stop_test, 3)

## Vélodrome Radio sits under the button stack, right above the workout profile.
func place_radio_dock(radio_bar: Control) -> void:
	if not workout_panel.is_visible_in_tree(): return
	radio_bar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	radio_bar.offset_right = workout_panel.offset_right
	radio_bar.offset_left = radio_bar.offset_right - 460
	radio_bar.offset_bottom = workout_panel.offset_top - 12
	radio_bar.offset_top = radio_bar.offset_bottom - 52

func _stop_ramp() -> void:
	stop_requested.emit()

func _make_step_row(key: int) -> Dictionary:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 5)
	step_rows.add_child(line)
	var label := text(String(TranslationServer.translate("WORKOUT_EDITOR_WARM_UP")) if key == -1 else "%d W" % (100+20*key), 17)
	label.custom_minimum_size.x = 115
	line.add_child(label)
	var watts := text("—", 17)
	watts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(watts)
	var hr := text("—", 17)
	hr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(hr)
	return {"row":line,"label":label,"watts":watts,"hr":hr}

func update_ftp(page) -> void:
	ftp_page = page
	if not page.test.running() and not page.twenty_warmup: return
	workout_panel.hide()
	graph_panel.show()
	ftp_panel.show()
	stop_test.text = "FTP_RAMP_HUD_STOP_TEST"
	var twenty: bool = page.twenty_mode
	var now: float = page.now_s()
	var clock: float = page.session_now(now)
	var fresh: bool = page.live(now)
	speed_label.text = "%.1f" % page.last_speed_kmh if fresh else "—"
	live_power_label.text = "%.0f W" % page.measured if fresh else "— W"
	heart_label.text = "%d bpm" % roundi(page.heart_rate_bpm) if fresh and page.heart_rate_bpm > 0 else "— bpm"
	cadence_label.text = page.cadence_text()
	_gear_caption("HUD_GEAR")
	gear_label.text = str(page.gear) if fresh and page.gear > 0 else "—"
	power_meter.set_power(page.measured if fresh else 0.0, float(page.test.target(clock)) if not twenty else 0.0, not twenty and page.test.phase == "RAMP", "")
	var elapsed: float = maxf(0.0, clock - page.ramp_chart_start)
	var ramp_at: float = float(page.test.ramp_at) if not twenty else -1.0
	var profile_ramp_at: float = ramp_at-page.ramp_chart_start if ramp_at >= 0.0 else RampProtocol.WARMUP_SECONDS
	if twenty: profile_graph.update_twenty(page.ramp_samples,elapsed,page.twenty_reference_w, RampProtocol.WARMUP_SECONDS)
	else: profile_graph.update_profile(page.ramp_samples, elapsed, profile_ramp_at, true)
	var current_w: int = int(page.test.target(clock)) if page.test.phase == "RAMP" else 0
	var next_w: int = RampProtocol.START_W if page.test.phase != "RAMP" else mini(RampProtocol.MAX_W, current_w + RampProtocol.STEP_W)
	var remaining_s: float = 0.0
	if page.test.phase == "WARMUP":
		remaining_s = maxf(0.0, RampProtocol.WARMUP_SECONDS - (clock - page.test.started_at))
	elif page.test.phase == "RAMP":
		remaining_s = maxf(0.0, RampProtocol.STEP_SECONDS - fposmod(clock - ramp_at, RampProtocol.STEP_SECONDS))
	ramp_dial.update_step(current_w, next_w, remaining_s, page.test.phase)
	if twenty:
		var left_s: float = maxf(0.0,RampProtocol.WARMUP_SECONDS - (clock-page.twenty_warmup_at)) if page.twenty_warmup else maxf(0.0,1200.0-(clock-page.test.start_at))
		ramp_dial.update_step(0,roundi(page.twenty_reference_w),left_s,"WARMUP20" if page.twenty_warmup else "TWENTY")
	if twenty:
		step_panel.hide()
		twenty_detail.text = "FTP_RAMP_HUD_95_OF_AVERAGE_POWER"
		var avg: float = page.test.energy / page.test.covered if page.test.covered > 0.0 else 0.0
		ftp_value.text = "%.0f W" % (avg*0.95) if page.test.covered > 0.0 else "— W"
		best_value.text = tr("FTP_RAMP_HUD_AVERAGE") % avg if page.test.covered > 0.0 else String(TranslationServer.translate("FTP_RAMP_HUD_WARM_UP_NO_FTP_MEASUREMENT"))
		var remaining_t: int = ceili(maxf(0.0,RampProtocol.WARMUP_SECONDS-(clock-page.twenty_warmup_at))) if page.twenty_warmup else ceili(maxf(0.0,1200.0-(clock-page.test.start_at)))
		phase_caption.text = String(TranslationServer.translate("FTP_RAMP_HUD_S_02D_02D_REMAINING")) % [String(TranslationServer.translate("WORKOUT_EDITOR_WARM_UP")) if page.twenty_warmup else tr("ERG_DIAL_TWENTY"),remaining_t/60,remaining_t%60]
		return
	step_panel.show()
	twenty_detail.text = "FTP_RAMP_HUD_75_OF_BEST_60_SECONDS"
	ftp_value.text = "%.0f W" % page.test.ftp() if page.test.best_60 > 0 else "— W"
	best_value.text = tr("FTP_RAMP_HUD_BEST") % page.test.best_60 if page.test.best_60 > 0 else "FTP_RAMP_HUD_NO_BEST"
	var step_key: int = -1 if page.test.phase == "WARMUP" else int(maxf(0.0,clock-ramp_at)/60.0) if ramp_at >= 0.0 else -2
	if page.test.phase == "WARMUP":
		var seconds: int = ceili(maxf(0.0,300.0-(clock-page.test.started_at)))
		phase_caption.text = String(TranslationServer.translate("FTP_RAMP_HUD_FREE_WARM_UP_D_02D_REMAINING")) % [seconds/60,seconds%60]
	elif page.test.phase == "CONNECTING":
		phase_caption.text = "FTP_RAMP_HUD_WAITING_FOR_ERG_CONFIRMATION"
	else:
		var left: int = ceili(maxf(0.0,60.0-fposmod(clock-ramp_at,60.0)))
		phase_caption.text = String(TranslationServer.translate("FTP_RAMP_HUD_TARGET_D_W_D_S_REMAINING")) % [page.test.target(clock),left]
	if step_key != current_step:
		current_step = step_key
		for child in step_rows.get_children():
			step_rows.remove_child(child)
			child.queue_free()
		step_labels.clear()
		for key in range(step_key,-2,-1):
			if key < -1: continue
			step_labels[key] = _make_step_row(key)
		step_scroll.set_deferred("scroll_vertical",0)
	for key in step_labels:
		var row: Dictionary = step_labels[key]
		var stat: Dictionary = page.ramp_step_stats.get(key,{})
		var duration: float = float(stat.get("seconds",0.0))
		var hr_duration: float = float(stat.get("hr_seconds",0.0))
		row.watts.text = "%.0f W" % (float(stat.get("energy",0.0))/duration) if duration > 0.0 else "—"
		row.hr.text = "%.0f" % (float(stat.get("hr_total",0.0))/hr_duration) if hr_duration > 0.0 else "—"
		row.label.add_theme_color_override("font_color", ACCENT if key == step_key else INK)

## One tile for two values: the gear, or the time left in a step with a target.
func _gear_caption(key: String) -> void:
	var column := gear_label.get_parent()
	column.get_child(0).text = key
	column.get_parent().get_child(0).texture = tile_icons[key]

static func _clock(seconds: float) -> String:
	var total := maxi(0, ceili(seconds))
	return "%d:%02d:%02d" % [total / 3600, total / 60 % 60, total % 60] if total >= 3600 else "%d:%02d" % [total / 60, total % 60]

func _progress(run, index: int) -> String:
	if run.intervals.size() > 1:
		for i in range(run.intervals.size()):
			if run.intervals[i] == index: return tr("ERG_INTERVAL_OF") % [i + 1, run.intervals.size()]
			if run.intervals[i] > index: return tr("ERG_NEXT_INTERVAL") % [i + 1, run.intervals.size()]
	return tr("ERG_STEP_OF") % [index + 1, run.blocks.size()]

func update_workout(page) -> void:
	ftp_page = page
	if not page.test.running(): return
	ftp_panel.hide()
	step_panel.hide()
	stop_test.text = "ERG_PAUSE_OR_STOP"
	var fresh: bool = page.live(page.now_s())
	workout_speed.text = "%.1f" % page.last_speed_kmh if fresh else "—"
	heart_label.text = "%d bpm" % roundi(page.heart_rate_bpm) if fresh and page.heart_rate_bpm > 0 else "— bpm"
	cadence_label.text = page.cadence_text()
	var target: int = page.test.target(page.now_s())
	var left := _clock(page.test.duration() - page.test.elapsed)
	# ERG has no gears, so that tile shows the time to go. Free riding does have them.
	_gear_caption("HUD_GEAR" if target <= 0 else "ERG_TIME_LEFT")
	gear_label.text = left if target > 0 else str(page.gear) if fresh and page.gear > 0 else "—"
	power_meter.set_power(page.measured if fresh else 0.0,float(target),target > 0,"")
	if not workout_panel.visible:
		shown_intensity = page.test.intensity
		workout_name.text = str(page.item.get("name", ""))
		workout_name.tooltip_text = workout_name.text
		timeline.prepare(page.test)
		workout_graph.prepare(page.test.blocks, page.test.ftp_w, page.test.duration())
		workout_panel.show()
	graph_panel.hide()
	if not is_equal_approx(shown_intensity, page.test.intensity):
		shown_intensity = page.test.intensity
		workout_graph.rescale(page.test.blocks, page.test.ftp_w * shown_intensity, page.test.elapsed)
	intensity_value.text = "%d %%" % roundi(shown_intensity * 100)
	workout_graph.update_live(page.ramp_samples, page.test.elapsed)
	var part: Dictionary = page.test.current()
	if part.is_empty(): return
	var remaining: float = float(part.block.duration)-float(part.seconds)
	workout_progress.text = _progress(page.test, int(part.index)) + ("" if target > 0 else " · " + tr("ERG_LEFT") % left)
	timeline.update_step(int(part.index), target, remaining)
	timeline_message.text = page.hud_message()
	timeline_message.visible = not timeline_message.text.is_empty()
