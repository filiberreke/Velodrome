extends AcceptDialog

const Style := preload("res://menu_theme.gd")
const BracketView := preload("res://sprint_tournament/sprint_bracket_view.gd")

signal replay_requested(duel_id: String)

func build(tournament: Dictionary, canvas_size: Vector2, after_qualification: bool) -> void:
	theme = Style.create()
	title = tr("SPRINT_QUALIFICATION_RESULTS" if after_qualification else "SPRINT_OVERVIEW")
	ok_button_text = "SPRINT_BACK_TO_ROLLERS"
	var content := HBoxContainer.new()
	content.custom_minimum_size = Vector2(clampf(canvas_size.x - 100, 820, 1460), clampf(canvas_size.y - 218, 430, 740))
	content.add_theme_constant_override("separation", 16)
	add_child(content)

	var left := _column(content)
	left.custom_minimum_size.x = 345
	left.get_parent().size_flags_horizontal = Control.SIZE_FILL
	var finished: bool = not tournament.standings.is_empty()
	left.add_child(_heading("SPRINT_CLASSIFICATION" if finished else "SPRINT_QUALIFICATION_RESULTS"))
	var highlighted := _label("", 16)
	highlighted.add_theme_color_override("font_color", Style.BLUE)
	left.add_child(highlighted)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)

	if finished:
		highlighted.text = tr("SPRINT_FINAL_RANK") % (tournament.standings.find(tournament.player) + 1)
		for index in tournament.standings.size():
			var id: String = tournament.standings[index]
			_row(list, index + 1, tournament.entrants[id].name, "", id == tournament.player)
	else:
		var player_index: int = tournament.seeds.find(tournament.player)
		if player_index >= 0:
			var own: Dictionary = tournament.qualification[player_index]
			highlighted.text = tr("SPRINT_QUALIFICATION_YOURS") % [int(own.seed), float(own.ms) / 1000.0]
			if own.bye: highlighted.text += "  ·  " + tr("SPRINT_BYE")
		for entry: Dictionary in tournament.qualification:
			var suffix := "%.3f s" % (float(entry.ms) / 1000.0)
			if entry.bye: suffix += "  ·  " + tr("SPRINT_BYE")
			_row(list, int(entry.seed), tournament.entrants[entry.id].name, suffix, entry.id == tournament.player)

	var right := _column(content)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(_heading("SPRINT_BRACKET_TITLE"))
	var bracket_scroll := ScrollContainer.new()
	bracket_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(bracket_scroll)
	if not tournament.duels.is_empty():
		var bracket := BracketView.new()
		bracket.name = "TournamentBracket"
		bracket.tournament = tournament
		bracket.replay_requested.connect(func(duel_id: String): replay_requested.emit(duel_id))
		bracket_scroll.add_child(bracket)

func _column(parent: Node) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", Style.panel(Style.IVORY, Style.LINE, 12, 8))
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	return column

func _heading(text: String) -> Label:
	var label := _label(text, 28)
	label.add_theme_font_override("font", Style.display())
	return label

func _row(parent: Node, rank: int, name: String, time: String, own: bool) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.panel(Style.PALE if own else Style.PAPER, Style.BLUE if own else Style.LINE, 6, 5))
	parent.add_child(panel)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	panel.add_child(line)
	var seed := _label(str(rank), 15)
	seed.custom_minimum_size.x = 25
	line.add_child(seed)
	var rider := _label(name, 15)
	rider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rider.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(rider)
	line.add_child(_label(time, 15))

func _label(text: String, point_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", point_size)
	return label
