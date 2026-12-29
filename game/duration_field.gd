extends HBoxContainer
## A duration in minutes and seconds. Seconds beyond 59 or below 0 move on into the minutes.
signal value_changed(seconds: float)
var min_value := 1.0
var max_value := 86400.0:
	set(limit):
		max_value = limit
		if value > limit: value = limit
var value := 0.0:
	set(seconds):
		var kept := clampf(roundf(seconds), min_value, max_value)
		var changed := kept != value
		value = kept
		_show()
		if changed: value_changed.emit(value)
var minutes := SpinBox.new()
var seconds_box := SpinBox.new()

func _init(lowest: float, highest: float, start: float) -> void:
	min_value = lowest
	max_value = maxf(lowest, highest)
	value = start
	for part in [[minutes, "min"], [seconds_box, "s"]]:
		var box: SpinBox = part[0]
		box.allow_greater = true
		box.allow_lesser = true
		box.max_value = 1440 if box == minutes else 59
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.value_changed.connect(_edited)
		add_child(box)
		var unit := Label.new()
		unit.text = part[1]
		unit.add_theme_font_size_override("font_size", 16)
		add_child(unit)
	seconds_box.custom_arrow_step = 5
	_show()

func get_line_edit() -> LineEdit: return minutes.get_line_edit()

func _edited(_value: float) -> void: value = minutes.value * 60.0 + seconds_box.value

func _show() -> void:
	minutes.set_value_no_signal(floorf(value / 60.0))
	seconds_box.set_value_no_signal(fmod(value, 60.0))
