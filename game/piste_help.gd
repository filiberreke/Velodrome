extends "res://erg_help.gd"
## The same page for the trainings on the track: what each one is for, how it goes and some advice.
const TITLES := {"derny":"TRAINING_HISTORY_DERNY_TRAINING", "free_ride":"RACE_MENU_FREE_TRAINING", "flying_start":"RACE_MENU_FLYING_START", "take_lap":"RACE_MENU_GAIN_A_LAP", "madison":"MENU_MADISON_EXCHANGE_TRAINING"}
var topic := "" ## One training, or empty for all of them.

func _fill(left: VBoxContainer, right: VBoxContainer) -> void:
	if topic.is_empty():
		_controls_card(left, "PISTE_HELP_MORE")
		for kind in TITLES: _text(_card(left if kind == "derny" else right, TITLES[kind]), _key_for("GOAL", kind), Style.INK)
		return
	_text(_card(left, "PISTE_HELP_GOAL"), _key_for("GOAL", topic), Style.INK, 21)
	_points(_card(left, "PISTE_HELP_HOW"), _key_for("HOW", topic))
	_points(_card(right, "PISTE_HELP_TIPS"), _key_for("TIPS", topic))
	_controls_card(right, "")

static func _key_for(part: String, kind: String) -> String: return "PISTE_%s_%s" % [part, kind.to_upper()]

func _fill_table() -> void:
	var keys := "madison_race" if topic == "madison" else "race"
	_control("PISTE_HELP_PAUSE", _handlebar("pause", "race"), _key("pause", keys))
	if topic in ["", "derny"]: _control("PISTE_HELP_TEMPO", "← / →", _pair("tempo_down", "tempo_up"))
	_control("PISTE_HELP_LINE", "PISTE_HELP_PADDLES" if topic in ["", "derny"] else tr("PISTE_HELP_PADDLES")+"  ← / →", _pair("steer_left", "steer_right", keys))
	_control("PISTE_HELP_SHIFT", "ERG_HELP_SHIFTERS", _pair("shift_down", "shift_up", keys))
	_control("ERG_HELP_CAMERA", _handlebar("camera_previous", "race")+" / "+_handlebar("camera_next", "race"), _pair("camera_previous", "camera_next", keys))
	_control("ERG_HELP_LOOK_BACK", _handlebar("look_back", "race"), _key("look_back", keys))
	if topic in ["", "madison"]: _control("PISTE_HELP_GRAB", "A", _key("madison_grab", "madison_race"))

func _pair(first: String, second: String, profile: String = "race") -> String: return _key(first, profile)+" / "+_key(second, profile)
