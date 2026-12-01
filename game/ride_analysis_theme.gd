extends RefCounted

const Menu := preload("res://menu_theme.gd")
const INK := Color("102841")
const MUTED := Color("51677b")
const ACCENT := Color("005eaa")
const CANVAS := Color("f5f8fc")
const SURFACE := Color("ffffff")
const LINE := Color("d6e0ea")
const GRID := Color("e4ecf4")
const SELECTED := Color("e8f2fe")
const POWER := Color("0065c9")
const POWER_ZONE_COLORS := preload("res://workout_intensity.gd").BAR_COLORS + [Color("aa263f"), Color("751a34")]
const POWER_COMPARISON_BANDS := [60, 75, 85, 95, 100, 105]
const HEART := Color("b82e58")
const SPEED := Color("007966")
const CADENCE := Color("7352ac")

static var _sans: SystemFont
static var _strong: SystemFont
static var _numbers: SystemFont
static var _theme: Theme

static func power_comparison_color(percent: float) -> Color:
	if percent < 0.0: return MUTED
	for i in range(POWER_COMPARISON_BANDS.size()):
		if percent < POWER_COMPARISON_BANDS[i]: return POWER_ZONE_COLORS[i]
	return POWER_ZONE_COLORS[-1]

static func sans() -> Font:
	if _sans == null:
		_sans = SystemFont.new()
		_sans.font_names = PackedStringArray(["Inter", "Segoe UI", "DejaVu Sans"])
	return _sans

static func strong() -> Font:
	if _strong == null:
		_strong = sans().duplicate()
		_strong.font_weight = 650
	return _strong

static func numbers() -> Font:
	if _numbers == null:
		_numbers = SystemFont.new()
		_numbers.font_names = PackedStringArray(["IBM Plex Mono", "Cascadia Mono", "DejaVu Sans Mono", "Courier New"])
	return _numbers

static func create() -> Theme:
	if _theme != null: return _theme
	_theme = Menu.create().duplicate()
	_theme.default_font = sans()
	_theme.default_font_size = 17
	for kind in ["Button", "OptionButton", "Label", "LineEdit", "CheckButton", "PopupMenu", "AcceptDialog"]:
		_theme.set_color("font_color", kind, INK)
		_theme.set_color("font_hover_color", kind, ACCENT)
		_theme.set_color("font_focus_color", kind, ACCENT)
		_theme.set_color("font_disabled_color", kind, MUTED.darkened(0.05))
	for kind in ["Button", "OptionButton", "LineEdit"]:
		_theme.set_stylebox("normal", kind, Menu.panel(SURFACE, LINE, 9, 7))
		_theme.set_stylebox("hover", kind, Menu.panel(CANVAS, ACCENT, 9, 7))
		_theme.set_stylebox("pressed", kind, Menu.panel(SELECTED, ACCENT, 9, 7))
		_theme.set_stylebox("disabled", kind, Menu.panel(CANVAS, LINE, 9, 7))
		_theme.set_stylebox("focus", kind, Menu.focus_ring(7))
		_theme.set_color("font_pressed_color", kind, ACCENT)
	_theme.set_color("font_placeholder_color", "LineEdit", MUTED)
	_theme.set_color("font_uneditable_color", "LineEdit", MUTED)
	_theme.set_color("font_selected_color", "PopupMenu", INK)
	_theme.set_stylebox("hover", "PopupMenu", Menu.panel(SELECTED, Color.TRANSPARENT, 7, 5))
	return _theme

static func quiet_button(button: Button) -> void:
	button.theme = create()
	button.add_theme_font_override("font", strong())
	button.add_theme_color_override("font_color", ACCENT)
	button.add_theme_color_override("font_focus_color", ACCENT)
	button.add_theme_color_override("font_pressed_color", ACCENT)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var fill := SELECTED if state in ["hover", "pressed"] else Color.TRANSPARENT
		button.add_theme_stylebox_override(state, Menu.panel(fill, Color.TRANSPARENT, 8, 6))

static func tab_button(button: Button) -> void:
	quiet_button(button)
	button.add_theme_color_override("font_color", MUTED)
	var active := Menu.panel(CANVAS, ACCENT, 8, 0)
	active.set_border_width_all(0)
	active.border_width_bottom = 3
	button.add_theme_stylebox_override("pressed", active)

static func divider() -> HSeparator:
	var separator := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = LINE
	line.thickness = 1
	separator.add_theme_stylebox_override("separator", line)
	return separator
