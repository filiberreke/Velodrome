extends VBoxContainer
const MenuStyle := preload("res://menu_theme.gd")
signal changed
const Records := preload("res://pursuit_records.gd")
const Catalog := preload("res://rider_catalog.gd")
var library = Records.new()
var distance_choice: OptionButton
var opponent_choice: OptionButton
var cp_input: SpinBox
var cp_box: VBoxContainer
var ride_box: VBoxContainer
var ride_choice: OptionButton
var rides: Array[Dictionary] = []
var ai_choice: OptionButton
var ai_entries: Array[Dictionary] = []
var picker_button: Button
var active_picker: Control
var opponent_percent := 80.0

func _label(value: String) -> Label:
	var node := Label.new()
	node.text = value
	node.add_theme_font_size_override("font_size", 22)
	node.add_theme_color_override("font_color", MenuStyle.INK)
	return node

func _choice() -> OptionButton:
	var node := OptionButton.new()
	node.custom_minimum_size.y = 46
	node.add_theme_font_size_override("font_size", 22)
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return node

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	add_child(_label("RECORDS_PAGE_DISTANCE"))
	distance_choice = _choice()
	distance_choice.add_item("PURSUIT_1_KM_4_LAPS_2", 1000)
	distance_choice.add_item("PURSUIT_4_KM_16_LAPS_2", 4000)
	add_child(distance_choice)
	add_child(_label("PURSUIT_OPPONENT"))
	opponent_choice = _choice()
	opponent_choice.add_item("AI-tegenstander")
	opponent_choice.add_item("PURSUIT_A_PREVIOUS_RIDE")
	add_child(opponent_choice)
	cp_box = VBoxContainer.new()
	cp_box.add_child(_label(ai_choice_label()))
	ai_choice = _choice()
	cp_box.add_child(ai_choice)
	refresh_ai_choices()
	ai_choice.item_selected.connect(func(_index: int) -> void: _ai_selected())
	cp_box.add_child(_label("PURSUIT_OPPONENT_CP_W"))
	cp_input = SpinBox.new()
	cp_input.min_value = 50
	cp_input.max_value = 800
	cp_input.value = 250
	cp_input.step = 1
	cp_input.custom_minimum_size.y = 52
	cp_input.get_line_edit().add_theme_font_size_override("font_size", 24)
	cp_box.add_child(cp_input)
	if uses_rider_picker():
		picker_button = Button.new()
		picker_button.text = "PURSUIT_VIEW_ALL_RIDER_PROFILES"
		picker_button.custom_minimum_size.y = 44
		cp_box.add_child(picker_button)
		picker_button.pressed.connect(open_picker)
		_ai_selected()
	add_child(cp_box)
	ride_box = VBoxContainer.new()
	ride_box.add_child(_label("PURSUIT_SAVED_RIDE"))
	ride_choice = _choice()
	ride_box.add_child(ride_choice)
	add_child(ride_box)
	distance_choice.item_selected.connect(func(_index: int) -> void: refresh_rides())
	opponent_choice.item_selected.connect(func(_index: int) -> void: refresh_state())
	ride_choice.item_selected.connect(func(_index: int) -> void: changed.emit())
	refresh_rides()

func distance_m() -> int:
	return distance_choice.get_selected_id()

func is_replay() -> bool:
	return opponent_choice.selected == 1

func selected_ride_id() -> String:
	return str(ride_choice.get_item_metadata(ride_choice.selected)) if ride_choice.selected >= 0 and not rides.is_empty() else ""

func can_start() -> bool:
	return not is_replay() or not selected_ride_id().is_empty()

func refresh_rides() -> void:
	var previous: String = selected_ride_id()
	rides = library.list_rides(distance_m())
	ride_choice.clear()
	for ride in rides:
		ride_choice.add_item("%s · %.2f s" % [ride["name"], ride["time_s"]])
		var index: int = ride_choice.item_count - 1
		ride_choice.set_item_metadata(index, ride["id"])
		if ride["id"] == previous:
			ride_choice.select(index)
	if rides.is_empty():
		ride_choice.add_item("PURSUIT_NO_RIDE_SAVED_AT_THIS_DISTANCE_YET")
		ride_choice.disabled = true
	else:
		ride_choice.disabled = false
	refresh_state()

func refresh_state() -> void:
	cp_box.visible = not is_replay()
	ride_box.visible = is_replay()
	changed.emit()

func ai_choice_label() -> String:
	return String(TranslationServer.translate("PURSUIT_CHOOSE_AI_RIDER"))

func available_ai_entries() -> Array[Dictionary]:
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor.has_method("available_pursuit_riders"):
			return ancestor.available_pursuit_riders()
		ancestor = ancestor.get_parent()
	return []

func refresh_ai_choices() -> void:
	ai_entries = available_ai_entries()
	ai_choice.clear()
	for entry in ai_entries:
		preload("res://loading_screen.gd").keep_alive()
		var stars := Catalog.strength_stars(entry)
		ai_choice.add_item("%s · %s" % [entry.name, Catalog.stars_text(stars)] if stars > 0 else String(entry.name))
		if stars > 0:
			ai_choice.set_item_tooltip(ai_choice.item_count - 1, (tr("RIDER_STRENGTH_STARS") % stars) + "\n" + tr("RIDER_STRENGTH_HINT"))

func selected_ai() -> Dictionary:
	return ai_entries[ai_choice.selected].duplicate(true) if ai_choice != null and ai_choice.selected >= 0 and ai_choice.selected < ai_entries.size() else {}

func uses_rider_picker() -> bool:
	return true

func configured_cp() -> float:
	var entry := selected_ai()
	if entry.has("cp_w") and is_equal_approx(cp_input.value, float(roundi(entry.cp_w))):
		return float(entry.cp_w) # Round only the card/control text, not the physiology.
	return cp_input.value

func _ai_selected() -> void:
	var entry := selected_ai()
	if cp_input != null and entry.has("cp_w"): cp_input.value = roundi(entry.cp_w)
	changed.emit()

func open_picker() -> void:
	if is_instance_valid(active_picker): return
	var picker = preload("res://rider_picker.gd").new()
	active_picker = picker
	picker.entries = ai_entries
	var overlay := CanvasLayer.new()
	overlay.layer = 30
	picker.layer = overlay
	get_viewport().add_child(overlay)
	overlay.tree_exited.connect(func(): active_picker = null)
	overlay.add_child(picker)
	picker.selected.connect(func(entry: Dictionary):
		for i in ai_entries.size():
			if ai_entries[i].id == entry.id:
				ai_choice.select(i)
				_ai_selected()
				break)
