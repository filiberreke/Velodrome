extends VBoxContainer
## How ERG workouts and the FTP tests work, with the buttons and keys this player has set.
signal back_requested
const Style := preload("res://menu_theme.gd")
const Intensity := preload("res://workout_intensity.gd")
const RideMapping := preload("res://ride_mapping.gd")
const ARROWS := {"UP":"↑", "DOWN":"↓", "LEFT":"←", "RIGHT":"→"}
## An ERG ride listens to the menu profile: caption, handlebar actions, keyboard actions.
const CONTROLS := [
	["ERG_HELP_PAUSE", ["settings"], ["back"]],
	["ERG_HELP_INTENSITY", ["left", "right"], ["left", "right"]],
	["ERG_HELP_CAMERA", ["up", "down"], ["up", "down"]],
	["ERG_HELP_LOOK_BACK", ["back"], []],
]
const ZONE_NAMES := ["< 55", "55–75", "75–90", "90–105", "105–120", "120–150", "> 150"]
var keyboard: RefCounted
var handlebar: RefCounted
var back_button: Button
var columns: HBoxContainer
var table: GridContainer

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	back_button = Button.new()
	back_button.text = "COMMON_BACK"
	back_button.pressed.connect(func(): back_requested.emit())
	add_child(back_button)

## Built anew each time: the language and the buttons can have changed.
func refresh() -> void:
	if columns != null: columns.free()
	columns = HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 20)
	add_child(columns)
	_fill(_column(columns), _column(columns))

func _controls_card(parent: Control, note: String) -> void:
	var controls := _card(parent, "ERG_HELP_CONTROLS")
	table = GridContainer.new()
	table.columns = 3
	table.add_theme_constant_override("h_separation", 24)
	table.add_theme_constant_override("v_separation", 10)
	controls.add_child(table)
	for caption in ["", "Zwift Ride", "ERG_HELP_KEYBOARD"]: _cell(caption, Style.MUTED, 17)
	_fill_table()
	if not note.is_empty(): _text(controls, note, Style.MUTED)

func _fill(left: VBoxContainer, right: VBoxContainer) -> void:
	_controls_card(left, "ERG_HELP_CONTROLS_NOTE")
	_points(_card(left, "ERG_HELP_WORKOUT"), "ERG_HELP_WORKOUT_TEXT")
	_points(_card(right, "MENU_FTP_RAMP_TEST"), "ERG_HELP_RAMP_TEXT")
	_points(_card(right, "MENU_20_MINUTE_FTP_TEST"), "ERG_HELP_TWENTY_TEXT")
	_zones(_card(right, "ERG_HELP_COLOURS"))

func _fill_table() -> void:
	for row in CONTROLS: _control(row[0], " / ".join(row[1].map(_handlebar)), " / ".join(row[2].map(_key)))
	_control("ERG_HELP_SHIFT", "ERG_HELP_SHIFTERS", "")

func _control(caption: String, buttons: String, keys: String) -> void:
	_cell(caption, Style.INK).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for value in [buttons, keys if keyboard.enabled else ""]:
		_cell("—" if value.is_empty() else value, Style.NAVY).add_theme_font_override("font", bold(self))

func _key(action: String, profile: String = "menu") -> String: return keyboard.caption(profile, action)

func _handlebar(action: String, profile: String = "menu") -> String:
	var button: String = handlebar.profiles[profile][action].button
	return "—" if button.is_empty() else ARROWS.get(button, RideMapping.display(button))

## The normal lettering, only heavier.
static func bold(node: Control) -> Font:
	var font := FontVariation.new()
	font.base_font = node.get_theme_default_font()
	font.variation_embolden = 0.9
	return font

func _column(parent: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size.x = 400
	box.add_theme_constant_override("separation", 16)
	parent.add_child(box)
	return box

func _card(parent: Control, caption: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Style.panel(Style.PAPER, Style.LINE, 20))
	parent.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	var title := _text(box, caption, Style.NAVY, 26)
	title.add_theme_font_override("font", Style.display())
	return box

func _text(parent: Control, value: String, colour: Color, size: int = 19) -> Label:
	var node := Label.new()
	node.text = value
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", colour)
	parent.add_child(node)
	return node

func _cell(value: String, colour: Color, size: int = 19) -> Label:
	var node := _text(table, value, colour, size)
	node.autowrap_mode = TextServer.AUTOWRAP_OFF
	node.size_flags_horizontal = Control.SIZE_FILL
	return node

## One line of the translation per point.
func _points(box: Control, key: String) -> void:
	for line in tr(key).split("\n"):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		box.add_child(row)
		var mark := _text(row, "•", Style.LOGO_BLUE)
		mark.size_flags_horizontal = Control.SIZE_FILL
		mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		mark.autowrap_mode = TextServer.AUTOWRAP_OFF
		_text(row, line, Style.INK)

func _zones(box: Control) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 18)
	row.add_theme_constant_override("v_separation", 8)
	box.add_child(row)
	for i in range(ZONE_NAMES.size() + 1):
		var item := HBoxContainer.new()
		row.add_child(item)
		var swatch := ColorRect.new()
		swatch.color = Intensity.ZONE_COLORS[i] if i < ZONE_NAMES.size() else Intensity.FREE
		swatch.custom_minimum_size = Vector2(20, 20)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		item.add_child(swatch)
		var name_label := _text(item, ZONE_NAMES[i] + " %" if i < ZONE_NAMES.size() else "MENU_FREE_RIDING", Style.INK, 18)
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
