extends RefCounted
## What you chose for your last track training, so it is still there after a restart.
const Paths := preload("res://config_paths.gd")
const FILE := "track_training.cfg"

static func read(section: String, controls: Dictionary) -> void:
	var saved := ConfigFile.new()
	if Paths.load_user(saved, FILE) != OK: return
	for key in controls:
		var value: Variant = saved.get_value(section, key, null)
		if not (value is int or value is float or value is bool): continue
		var control: Control = controls[key]
		if control is OptionButton: control.select(clampi(int(value), 0, control.item_count-1))
		elif control is SpinBox: control.value = float(value)
		else: control.set_pressed_no_signal(bool(value))

static func write(section: String, controls: Dictionary) -> void:
	var saved := ConfigFile.new()
	Paths.load_user(saved, FILE)
	for key in controls:
		var control: Control = controls[key]
		saved.set_value(section, key, control.selected if control is OptionButton else control.value if control is SpinBox else control.button_pressed)
	saved.save(Paths.user_path(FILE))
