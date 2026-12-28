extends "res://derny_training.gd"
const Exercise := preload("res://piste_exercise_session.gd")
const Pacers := preload("res://free_training_pacers.gd")
var kind := "flying_start"
var omnium_origin := ""
var records_store
var records_table: PanelContainer
var results_row: HBoxContainer
var cobble_ranking: VBoxContainer ## Palmares of the roads outside, once the player has ridden there.
var tabs: HBoxContainer
var tab := 0 ## 0 the training, 1 the palmares.
var tempo_row: HBoxContainer
var tempo_input: SpinBox
var limit_row: HBoxContainer
var limit_input: SpinBox
var pacer_box: VBoxContainer
var pacer_inputs: Array = []
func _ready() -> void:
	session = Exercise.new()
	add_theme_constant_override("separation",14)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	title = _label("RACE_MENU_FLYING_START",34)
	detail = _label("",22)
	tempo_row = HBoxContainer.new(); add_child(tempo_row)
	tempo_input = _option(tempo_row,String(TranslationServer.translate("PISTE_EXERCISE_PAGE_CONSTANT_PELOTON_PACE")),15,60,1,30,String(TranslationServer.translate("COMMON_SPEED_UNIT")))
	limit_row = HBoxContainer.new(); add_child(limit_row)
	limit_input = _option(limit_row,String(TranslationServer.translate("PISTE_EXERCISE_PAGE_TIME_LIMIT")),1,30,1,10,"min")
	pacer_box = VBoxContainer.new(); add_child(pacer_box)
	var pacer_caption := Label.new(); pacer_caption.text = "PISTE_PACER_SPEEDS"; pacer_box.add_child(pacer_caption)
	var captions := ["PISTE_PACER_BLUE","PISTE_PACER_GREEN","PISTE_PACER_ORANGE","PISTE_PACER_RED"]
	var pacer_row := _number_row(range(4).map(func(i): return [captions[i],10,70,Pacers.SPEEDS[i],"COMMON_SPEED_UNIT"]),Pacers.COLOURS.map(func(colour): return colour.darkened(.25)))
	pacer_row.reparent(pacer_box)
	pacer_inputs = pacer_row.get_meta("spins")
	result = _label("",24)
	start_button = _button("PISTE_EXERCISE_PAGE_START_TRAINING",begin)
	results_row = HBoxContainer.new(); results_row.size_flags_vertical = Control.SIZE_EXPAND_FILL; results_row.add_theme_constant_override("separation",16); add_child(results_row)
	records_table = preload("res://flying_start_table.gd").new(); records_table.store = records_store; records_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL; results_row.add_child(records_table)
	result_graph = preload("res://training_graph.gd").new()
	result_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	result_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	results_row.add_child(result_graph)
	report = preload("res://piste_result.gd").new()
	report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	report.details_requested.connect(func(id: String): details_requested.emit(id))
	add_child(report)
	upload_button = _button("PISTE_EXERCISE_PAGE_SAVE_TO_STRAVA",func(): upload_requested.emit(selected_activity))
	stop_button = _button("FTP_RAMP_HUD_STOP_TRAINING",func(): finish(String(TranslationServer.translate("MAIN_STOPPED_MANUALLY"))))
	back_button = _button("TRAINING_HISTORY_TRACK_TRAINING",leave)
	cobble_ranking = preload("res://venues/roubaix/tour/tour_ranking.gd").new(); cobble_ranking.size_flags_vertical = Control.SIZE_EXPAND_FILL; cobble_ranking.hide(); add_child(cobble_ranking)
	tabs = HBoxContainer.new(); tabs.add_theme_constant_override("separation",14); tabs.hide(); add_child(tabs)
	for caption in ["TOUR_TAB_TRAINING","TOUR_TAB_PALMARES"]:
		var button := cobble_ranking.tab_button(caption,24,Vector2(230,56)) as Button
		button.pressed.connect(show_tab.bind(tabs.get_child_count())); tabs.add_child(button)
	Choices.read("exercises",_choices())
	configure(kind)
func _choices() -> Dictionary:
	var controls := {"peloton":tempo_input,"limit":limit_input}
	for i in range(pacer_inputs.size()): controls["pacer_%d" % i] = pacer_inputs[i]
	return controls
func _apply_choices() -> void: Choices.write("exercises",_choices())
func pacer_speeds() -> Array: return pacer_inputs.map(func(input): return input.value)
## The training, or the fastest times on the roads outside.
func show_tab(index: int) -> void:
	tab = index if tabs.visible else 0
	if tab == 1: cobble_ranking.refresh()
	for i in tabs.get_child_count(): cobble_ranking.dress(tabs.get_child(i),i == tab)
	_refresh()
func has_palmares() -> bool:
	return kind == "free_ride" and omnium_origin.is_empty() and cobble_ranking.filled and not session.running()
func _option(row: HBoxContainer, caption: String, low: float, high: float, step: float, value: float, suffix: String) -> SpinBox:
	row.add_theme_constant_override("separation",16)
	var label := Label.new(); label.text = caption; label.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(label)
	var input := SpinBox.new(); input.min_value = low; input.max_value = high; input.step = step; input.value = value; input.suffix = suffix; input.custom_minimum_size.x = 180; row.add_child(input)
	return input
func configure(mode: String) -> void:
	if mode != kind:
		selected_activity = {}; upload_status = ""; session.phase = "IDLE"
	kind = mode
	title.text = Exercise.title(kind)
	if kind == "free_ride":
		detail.text = "TRAINING_RIDE_FREELY_ON_THE_TRACK_FOR_AS_LONG_AS_YOU_LIKE_TIME_DISTANCE_AND_EVE"
	elif kind == "flying_start":
		detail.text = "TRAINING_ONE_PREPARATION_LAP_FROM_THE_RED_PURSUIT_LINE_EACH_ATTEMPT_STARTS_AT_3"
	else:
		detail.text = "TRAINING_A_COMPACT_PELOTON_OF_EIGHT_RIDERS_MAINTAINS_A_CONSTANT_GROUP_PACE_ROTA"
	if kind == "flying_start": records_table.refresh()
	if kind == "free_ride" and not session.running(): cobble_ranking.refresh()
	_refresh()
	show_tab(0)
func _refresh() -> void:
	if start_button == null: return
	var running: bool = session.running()
	var has_result := not selected_activity.is_empty()
	tabs.visible = has_palmares()
	if not tabs.visible: tab = 0
	cobble_ranking.visible = tab == 1
	start_button.visible = not running and tab == 0; stop_button.hide()
	report.visible = has_report() and not running and tab == 0
	result.visible = tab == 0 and not has_report()
	start_button.text = ("PISTE_NEW_TRAINING" if kind == "free_ride" else "PISTE_EXERCISE_PAGE_TRY_AGAIN") if has_result else "PISTE_EXERCISE_PAGE_START_TRAINING"
	detail.visible = not running and not has_result
	records_table.visible = not running and kind == "flying_start"
	results_row.visible = not running and tab == 0 and (has_result and not has_report() or kind == "flying_start")
	tempo_row.visible = not running and kind == "take_lap"
	limit_row.visible = not running and kind == "take_lap"
	pacer_box.visible = not running and kind == "free_ride"
	_refresh_start()
	result_graph.visible = has_result; upload_button.visible = has_result and tab == 0 and not has_report()
	upload_button.disabled = selected_activity.get("samples",[]).size() < 2
	if has_result:
		var duration: float = selected_activity.get("duration_s",0)
		result.text = "%s · %d:%02d\n" % [selected_activity.get("reason",String(TranslationServer.translate("PISTE_EXERCISE_PAGE_SAVED_BEFORE_COMPLETION"))),int(duration)/60,int(duration)%60]
		if kind == "flying_start":
			result.text += String(TranslationServer.translate("TRAINING_SPEED_AT_THE_LINE_2F_KM_H_AVERAGE_POWER_0F_W_MAXIMUM_POWER_0F_W")) % [selected_activity.get("entry_speed_kmh",0),selected_activity.get("mean_power_w",0),selected_activity.get("peak_power_w",0)] if selected_activity.get("exercise_success",false) else String(TranslationServer.translate("TRAINING_NO_COMPLETED_PASSAGE_ACROSS_THE_START_LINE"))
		elif kind == "free_ride":
			result.text += String(TranslationServer.translate("TRAINING_DISTANCE_3F_KM_D_COMPLETED_LAPS_AVERAGE_POWER_0F_W_MAXIMUM_POWER_0F_W")) % [float(selected_activity.get("distance_m",0))/1000,selected_activity.get("laps",[]).size(),selected_activity.get("mean_power_w",0),selected_activity.get("peak_power_w",0)]
		else:
			var length := preload("res://venues/venue_catalog.gd").lap_length_label(float(selected_activity.get("lap_length_m", 250.0)))
			result.text += String(TranslationServer.translate("TRAINING_PELOTON_0F_KM_H_1F_250_M_GAINED_PEAK_POWER_0F_W_AVERAGE_0F_W")) % [selected_activity.get("peloton_kmh",30),selected_activity.get("gained_m",0),length,selected_activity.get("peak_power_w",0),selected_activity.get("mean_power_w",0)]
		result.text += upload_status
		if selected_activity.get("demo",false): result.text += String(TranslationServer.translate("TRAINING_PC_TEST_RIDE_SIMULATED_ACTIVITY"))
	elif session.phase == "RESULT": result.text = session.reason
	else: result.text = _saved_hint()

func show_activity(activity: Dictionary, message: String = "TRAINING_ACTIVITY_SAVED") -> void:
	if kind == "free_ride": cobble_ranking.refresh()
	super.show_activity(activity,message)
	show_tab(0)
	if kind == "flying_start": records_table.set_venue(String(activity.get("venue_id", "velodrome")))

func prepare_new_training() -> void:
	super.prepare_new_training()
	back_button.text = "TRAINING_HISTORY_TRACK_TRAINING" if omnium_origin.is_empty() else "RACE_MENU_OMNIUM"
