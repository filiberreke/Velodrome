extends Button
## Brede tegel voor het sprint-omnium op de tornooipagina, onder het omnium en het sprinttornooi:
## links de titel en de stand, rechts de vijf onderdelen als een doorlopend programma.

const Style := preload("res://menu_theme.gd")
const LocalizedText := preload("res://localized_text.gd")
const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")
const TIME_TRIAL_INDEX := 7
const ELIMINATION_INDEX := 5
const KEIRIN_INDEX := 6

var menu
var manager

func _ready() -> void:
	name = "SprintOmniumTile"
	custom_minimum_size = Vector2(0, 252)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus"]:
		add_theme_stylebox_override(state, Style.panel(Style.PAPER if state == "normal" else Style.PALE, Style.LINE if state == "normal" else Style.BLUE, 20, 16))
	var content := HBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 26; content.offset_top = 18; content.offset_right = -26; content.offset_bottom = -18
	content.add_theme_constant_override("separation", 26)
	add_child(content)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.size_flags_stretch_ratio = 0.42
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 8)
	content.add_child(copy)
	copy.add_child(menu.label("SPRINT_OMNIUM_TILE_CAPTION", 16, Style.MUTED))
	var title: Label = menu.label("", 44)
	title.add_theme_font_override("font", Style.display())
	copy.add_child(title)
	LocalizedText.bind(title, &"text", func(): return tr("SPRINT_OMNIUM") + " →")
	var active: Dictionary = manager.state.active if manager != null else {}
	var description: Label = menu.label("SPRINT_OMNIUM_TILE_DESCRIPTION", 19)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(description)
	var action: Label = menu.label("", 21, Style.BLUE)
	copy.add_child(action)
	LocalizedText.bind(action, &"text", func():
		if active.is_empty(): return tr("SPRINT_OMNIUM_TILE_NEW")
		if active.phase == "cooldown": return tr("SPRINT_PHASE_COOLDOWN")
		return tr("SPRINT_OMNIUM_TILE_PROGRESS") % [active.events.size(), tr("SPRINT_OMNIUM_" + String(active.events[-1].kind).to_upper())])
	var programme := HBoxContainer.new()
	programme.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	programme.add_theme_constant_override("separation", 8)
	content.add_child(programme)
	var art := [TIME_TRIAL_INDEX, menu.FLYING_LAP_INDEX, ELIMINATION_INDEX, KEIRIN_INDEX, menu.SPRINT_INDEX]
	for i in Rules.EVENTS.size():
		var done: bool = not active.is_empty() and i < active.events.size() and active.events[i].done
		var current: bool = not active.is_empty() and i == active.events.size() - 1 and not done
		programme.add_child(_postcard(i + 1, "SPRINT_OMNIUM_" + String(Rules.EVENTS[i]).to_upper(), art[i], done, current))
	_ignore(content)

func _postcard(number: int, title: String, preview: int, done: bool, current: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := Style.panel(Style.PALE if current else Style.IVORY, Style.BLUE if current else Style.LINE, 8, 6)
	if current: box.set_border_width_all(3)
	panel.add_theme_stylebox_override("panel", box)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var picture := TextureRect.new()
	picture.texture = menu.previews[preview].get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.custom_minimum_size = Vector2(120, 130)
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(picture)
	var caption := HBoxContainer.new()
	caption.add_theme_constant_override("separation", 6)
	column.add_child(caption)
	caption.add_child(menu.label("✓" if done else str(number), 18, Style.BLUE))
	var label: Label = menu.label(title, 17)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.add_child(label)
	return panel

func _ignore(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child is Control: _ignore(child)
