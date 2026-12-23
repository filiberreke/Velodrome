extends Button
## Shared tournament card with discipline previews and a tournament summary.
const Style := preload("res://menu_theme.gd")
const LocalizedText := preload("res://localized_text.gd")
const DISCIPLINE_KEYS := [
	"RACE_MENU_SCRATCH_RACE",
	"RACE_MENU_TEMPO_RACE",
	"RACE_MENU_ELIMINATION_RACE",
	"RACE_MENU_POINTS_RACE",
]
var menu
var manager
var is_sprint := false

func _ready() -> void:
	name = String(TranslationServer.translate("SPRINT_TOURNAMENT" if is_sprint else "MENU_OMNIUM"))
	custom_minimum_size = Vector2(0, 490)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "focus"]:
		add_theme_stylebox_override(state, Style.panel(Style.PAPER if state == "normal" else Style.PALE, Style.LINE if state == "normal" else Style.BLUE, 20, 16))
	var content := HBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 26; content.offset_top = 22
	content.offset_right = -26; content.offset_bottom = -22
	content.add_theme_constant_override("separation", 30)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.size_flags_stretch_ratio = 0.85
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 16)
	content.add_child(copy)
	if is_sprint:
		_sprint_layout(copy, content)
		ignore_children(content)
		return
	copy.add_child(menu.label("OMNIUM_FOUR_DISCIPLINES", 16, Style.MUTED))
	var title: Label = menu.label("Omnium →", 44)
	title.add_theme_font_override("font", Style.display())
	copy.add_child(title)
	var active: Dictionary = manager.state.active
	if active.is_empty():
		var description: Label = menu.label(String(TranslationServer.translate("OMNIUM_TILE_DESCRIPTION")), 22)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		copy.add_child(description)
		copy.add_child(menu.label("Nieuw omnium samenstellen", 22, Style.BLUE))
	else:
		var completed: int = active.results.size()
		var rider_count: int = active.riders.size()
		var progress: Label = menu.label("", 22, Style.BLUE)
		copy.add_child(progress)
		LocalizedText.bind(progress, &"text", func(): return tr("OMNIUM_TILE_PROGRESS") % [completed, rider_count])
		var next_race: Label = menu.label("", 22)
		copy.add_child(next_race)
		LocalizedText.bind(next_race, &"text", func(): return tr("OMNIUM_TILE_NEXT_RACE") % tr(DISCIPLINE_KEYS[mini(completed, DISCIPLINE_KEYS.size() - 1)]))
		if manager.deadline() > 0:
			var date := Time.get_datetime_dict_from_unix_time(manager.deadline())
			copy.add_child(menu.label(String(TranslationServer.translate("OMNIUM_END_DATE")) % [date.day, date.month, int(date.year) % 100], 22, Style.BLUE))
		else:
			copy.add_child(menu.label(String(TranslationServer.translate("OMNIUM_DEADLINE_START")), 19, Style.MUTED))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_stretch_ratio = 1.25
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	content.add_child(grid)
	var preview_indices := [0, 8, 5, 3]
	for i in DISCIPLINE_KEYS.size():
		grid.add_child(_postcard(DISCIPLINE_KEYS[i], preview_indices[i], Vector2(220, 150), 20))
	ignore_children(content)

func _sprint_layout(copy: VBoxContainer, content: HBoxContainer) -> void:
	copy.add_child(menu.label("SPRINT_TILE_FIELD", 16, Style.MUTED))
	var title: Label = menu.label("", 44)
	title.name = "SprintTitle"
	title.add_theme_font_override("font", Style.display())
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(title)
	LocalizedText.bind(title, &"text", func(): return tr("SPRINT_TOURNAMENT"))

	var description: Label = menu.label("SPRINT_TILE_DESCRIPTION", 22)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(description)
	var action := "SPRINT_TILE_NEW" if manager == null or manager.state.active.is_empty() else "SPRINT_RESUME"
	var action_label: Label = menu.label("", 22, Style.BLUE)
	action_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(action_label)
	LocalizedText.bind(action_label, &"text", func(): return tr(action) + " →")

	var stages := VBoxContainer.new()
	stages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stages.size_flags_stretch_ratio = 1.25
	stages.alignment = BoxContainer.ALIGNMENT_CENTER
	stages.add_theme_constant_override("separation", 10)
	content.add_child(stages)
	stages.add_child(menu.label("SPRINT_QUALIFICATION", 17, Style.MUTED))

	var qualifiers := HBoxContainer.new()
	qualifiers.name = "QualificationCards"
	qualifiers.add_theme_constant_override("separation", 8)
	stages.add_child(qualifiers)
	qualifiers.add_child(_postcard("FLYING_200_TITLE", menu.FLYING_200_INDEX, Vector2(120, 94), 17))
	qualifiers.add_child(_postcard("FLYING_LAP_TITLE", menu.FLYING_LAP_INDEX, Vector2(120, 94), 17))

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.panel(Style.IVORY, Style.LINE, 12, 8))
	stages.add_child(panel)
	var bracket_column := VBoxContainer.new()
	bracket_column.add_theme_constant_override("separation", 8)
	panel.add_child(bracket_column)
	var caption := HBoxContainer.new()
	bracket_column.add_child(caption)
	var heading: Label = menu.label("SPRINT_TILE_H2H", 19, Style.INK)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.add_child(heading)
	caption.add_child(menu.label("SPRINT_TILE_BRACKET_EXAMPLE", 14, Style.MUTED))
	var bracket := MiniBracket.new()
	bracket.name = "SprintBracket"
	bracket_column.add_child(bracket)

func _postcard(title: String, preview_index: int, art_size: Vector2, caption_size: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", Style.panel(Style.IVORY, Style.LINE, 8, 6))
	var column := VBoxContainer.new()
	panel.add_child(column)
	var art := TextureRect.new()
	art.texture = menu.previews[preview_index].get_texture()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.custom_minimum_size = art_size
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(art)
	column.add_child(menu.label(title, caption_size))
	return panel

func ignore_children(node: Control) -> void:
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child is Control: ignore_children(child)


class MiniBracket extends Control:
	const ROUND_LABELS := ["SPRINT_TILE_QUARTERS", "SPRINT_TILE_SEMIS", "SPRINT_ROUND_GOLD"]
	const MATCH_LABELS := [["1 vs 8", "4 vs 5", "2 vs 7", "3 vs 6"], ["SPRINT_TILE_SEMI_ONE", "SPRINT_TILE_SEMI_TWO"], ["SPRINT_MEDAL_GOLD"]]
	const GAP := 18.0
	const NODE_HEIGHT := 27.0
	const ROW_HEIGHT := 32.0
	const HEADER_HEIGHT := 27.0
	var headings: Array[Label] = []
	var rounds: Array[Array] = []

	func _ready() -> void:
		custom_minimum_size = Vector2(0, HEADER_HEIGHT + 4.0 * ROW_HEIGHT)
		for index in ROUND_LABELS.size():
			var heading := _label(ROUND_LABELS[index], 14, Style.MUTED)
			add_child(heading)
			headings.append(heading)
			var matches: Array[PanelContainer] = []
			for title: String in MATCH_LABELS[index]:
				var card := PanelContainer.new()
				var final := index == ROUND_LABELS.size() - 1
				card.add_theme_stylebox_override("panel", Style.panel(Style.GOLD if final else Style.PAPER, Style.WOOD if final else Style.LINE, 2, 6))
				card.add_child(_label(title, 15, Style.INK))
				add_child(card)
				matches.append(card)
			rounds.append(matches)
		resized.connect(_layout)
		_layout()

	func _label(title: String, point_size: int, ink: Color) -> Label:
		var label := Label.new()
		label.text = title
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", point_size)
		label.add_theme_color_override("font_color", ink)
		return label

	func _layout() -> void:
		var width := maxf(0.0, (size.x - 2.0 * GAP) / 3.0)
		for i in rounds.size():
			var x := i * (width + GAP)
			headings[i].position = Vector2(x, 0)
			headings[i].size = Vector2(width, HEADER_HEIGHT)
			var row_span := ROW_HEIGHT * 4.0 / rounds[i].size()
			for j in rounds[i].size():
				var card: PanelContainer = rounds[i][j]
				card.position = Vector2(x, HEADER_HEIGHT + (j + 0.5) * row_span - NODE_HEIGHT * 0.5)
				card.size = Vector2(width, NODE_HEIGHT)
		queue_redraw()

	func _draw() -> void:
		for i in range(rounds.size() - 1):
			for j in rounds[i].size():
				var source: Rect2 = rounds[i][j].get_rect()
				var target: Rect2 = rounds[i + 1][j >> 1].get_rect()
				var from := Vector2(source.end.x, source.get_center().y)
				var to := Vector2(target.position.x, target.get_center().y)
				var bend := (from.x + to.x) * 0.5
				draw_polyline(PackedVector2Array([from, Vector2(bend, from.y), Vector2(bend, to.y), to]), Style.SLATE, 1.5, true)
