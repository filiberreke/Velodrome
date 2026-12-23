extends Control

const Bracket := preload("res://sprint_tournament/sprint_bracket.gd")
const Style := preload("res://menu_theme.gd")
const Replay := preload("res://sprint_tournament/sprint_replay.gd")
const TvIcon := preload("res://sprint_tournament/sprint_tv_icon.gd")
const ROUND_WIDTH := 154.0
const ROUND_GAP := 25.0
const CARD_HEIGHT := 63.0
const ROW_SPACE := 74.0
const HEADER_HEIGHT := 38.0

signal replay_requested(duel_id: String)

var tournament: Dictionary
var icons := {}
var cards := {}
var rows := {}
var columns: Array[String] = []
var headings: Array[Label] = []
var next_row := 0.0

func _ready() -> void:
	for round_id: String in Bracket.ROUNDS:
		if round_id == "bronze": continue
		if tournament.duels.values().any(func(duel: Dictionary) -> bool: return duel.round == round_id):
			columns.append(round_id)
	for i in columns.size():
		var heading := _label("SPRINT_ROUND_" + columns[i].to_upper(), 15)
		heading.add_theme_color_override("font_color", Style.MUTED)
		heading.position = Vector2(i * (ROUND_WIDTH + ROUND_GAP), 0)
		heading.size = Vector2(ROUND_WIDTH, HEADER_HEIGHT)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(heading)
		headings.append(heading)

	_place("E2")
	rows.E1 = minf(float(rows.E2) + ROW_SPACE + 10.0, next_row - ROW_SPACE * 0.5)
	for id: String in rows:
		_add_card(tournament.duels[id])
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(columns.size() * ROUND_WIDTH + (columns.size() - 1) * ROUND_GAP,
		HEADER_HEIGHT + next_row)
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	var width := clampf((size.x - (columns.size() - 1) * ROUND_GAP) / columns.size(), ROUND_WIDTH, 220.0)
	for i in columns.size():
		headings[i].position.x = i * (width + ROUND_GAP)
		headings[i].size.x = width
	for id: String in cards:
		var card: PanelContainer = cards[id]
		var round_id: String = tournament.duels[id].round
		var column := columns.find("gold" if round_id == "bronze" else round_id)
		card.position.x = column * (width + ROUND_GAP)
		card.size.x = width
		if icons.has(id): icons[id].position = Vector2(card.position.x + width - 32.0, card.position.y + 4.0)
	queue_redraw()

func _place(id: String) -> float:
	var duel: Dictionary = tournament.duels[id]
	var sources: Array[float] = []
	for source: String in duel.sources:
		if tournament.duels.has(source):
			sources.append(_place(source))
	var y: float
	if sources.is_empty():
		y = next_row
		next_row += ROW_SPACE
	else:
		y = (sources[0] + sources[-1]) * 0.5
	rows[id] = y
	return y

func _add_card(duel: Dictionary) -> void:
	var riders := Bracket.riders(duel, tournament.duels, tournament.seeds)
	var own: bool = tournament.player in riders
	var medal: bool = duel.round in ["bronze", "gold"]
	var column := columns.find("gold" if medal else duel.round)
	var card := PanelContainer.new()
	var fill := Style.GOLD if medal else Style.PALE if own else Style.PAPER
	card.add_theme_stylebox_override("panel", Style.panel(fill, Style.BLUE if own else Style.LINE, 5, 6))
	card.position = Vector2(column * (ROUND_WIDTH + ROUND_GAP), HEADER_HEIGHT + rows[duel.id])
	card.size = Vector2(ROUND_WIDTH, CARD_HEIGHT)
	add_child(card)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	card.add_child(list)
	var caption := _label("SPRINT_ROUND_BRONZE" if duel.round == "bronze" else "SPRINT_ROUND_GOLD" if medal else duel.id, 11)
	caption.add_theme_color_override("font_color", Style.MUTED)
	list.add_child(caption)
	for seat in 2:
		var row := HBoxContainer.new()
		list.add_child(row)
		var rider := riders[seat]
		var name := _label(_seat_text(rider, duel.sources[seat]), 13)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if (not rider.is_empty() and rider == duel.winner) or rider == tournament.player:
			name.add_theme_color_override("font_color", Style.BLUE)
		row.add_child(name)
		var score := _label(str(int(duel.score[seat])) if not rider.is_empty() else "–", 13)
		row.add_child(score)
	cards[duel.id] = card
	var recorded := false
	for heat: Dictionary in duel.heats:
		if Replay.exists(String(heat.get("replay", ""))): recorded = true
	if recorded:
		var icon := TvIcon.new()
		icon.pressed.connect(func(): replay_requested.emit(duel.id))
		add_child(icon)
		icons[duel.id] = icon

func _seat_text(rider: String, source: String) -> String:
	if not rider.is_empty():
		return str(tournament.entrants[rider].name)
	if source.begins_with("-"):
		return tr("SPRINT_BRACKET_LOSER") % source.substr(1)
	return tr("SPRINT_BRACKET_WINNER") % source

func _draw() -> void:
	for id: String in cards:
		var to: Rect2 = cards[id].get_rect()
		for source: String in tournament.duels[id].sources:
			if not cards.has(source): continue
			var from: Rect2 = cards[source].get_rect()
			var pivot := (from.end.x + to.position.x) * 0.5
			draw_polyline(PackedVector2Array([Vector2(from.end.x, from.get_center().y),
				Vector2(pivot, from.get_center().y), Vector2(pivot, to.get_center().y),
				Vector2(to.position.x, to.get_center().y)]), Style.MUTED, 1.4, true)

func _label(text: String, point_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", point_size)
	return label
