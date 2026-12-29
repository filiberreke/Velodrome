extends Control
## EuroMax Cycling: de tornooiboom in de uitzending, tussen twee wedstrijden.
## De afgelopen wedstrijd is geel gemarkeerd, de volgende rood. Gebouwd in ontwerpeenheden van het scherm
## (zelfde schaal als EuroMaxHud); `u` is 1.0 op groot scherm en groter in de kleine tv.
const S := preload("res://euromax/euromax_style.gd")
const Slab := preload("res://euromax/euromax_slab.gd")
const Flags := preload("res://national_flags.gd")
const Bracket := preload("res://sprint_tournament/sprint_bracket.gd")
const ROW_SPACE := 74.0

var data := {}
var u := 1.0
var rows := {}
var columns: Array[String] = []
var next_row := 0.0
var cards := {}
var lines: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

## data: duels, seeds, entrants {id: {name, country}}, player, last (duel-id), next (duel-id).
func build(new_data: Dictionary, unit: float) -> void:
	data = new_data
	u = unit
	for child in get_children(): child.queue_free()
	rows.clear(); columns.clear(); cards.clear(); lines.clear(); next_row = 0.0
	var duels: Dictionary = data.duels
	if duels.is_empty() or not duels.has("E2"): return
	for round_id: String in Bracket.ROUNDS:
		if round_id == "bronze": continue
		if duels.values().any(func(duel: Dictionary) -> bool: return duel.round == round_id): columns.append(round_id)
	_place("E2")
	rows.E1 = minf(float(rows.E2) + ROW_SPACE + 10.0, next_row - ROW_SPACE * 0.5)
	# Kleine tv: drie rondes rond de huidige; groot scherm: de hele boom.
	var focus_id := String(data.get("next", ""))
	if focus_id.is_empty() or not duels.has(focus_id): focus_id = String(data.get("last", ""))
	var focus := 0
	if duels.has(focus_id): focus = columns.find("gold" if duels[focus_id].round == "bronze" else duels[focus_id].round)
	var shown := columns.size() if u <= 1.0 else mini(3, columns.size())
	var first := clampi(focus - (shown - 1) / 2, 0, columns.size() - shown)
	var visible_ids: Array[String] = []
	for id: String in rows:
		var column := _column_of(id)
		if column >= first and column < first + shown: visible_ids.append(id)
	var top_y := 1e9
	var bottom_y := -1e9
	for id in visible_ids:
		top_y = minf(top_y, rows[id]); bottom_y = maxf(bottom_y, rows[id])
	var legend_h := 66.0 * u
	var avail := size.y - legend_h - 8.0
	var scale := minf(avail / (bottom_y - top_y + ROW_SPACE), 1.5 * u)
	var card_h := ROW_SPACE * 0.9 * scale
	var gap := 28.0 * u
	var col_w := minf((size.x - gap * (shown - 1)) / shown, 400.0 * u)
	var total_w := col_w * shown + gap * (shown - 1)
	var x0 := (size.x - total_w) * 0.5
	_legend(x0)
	for index in shown:
		var round_id := columns[first + index]
		var heading := _text(String(TranslationServer.translate("SPRINT_ROUND_" + round_id.to_upper())).to_upper(), Rect2(x0 + index * (col_w + gap), legend_h - 28.0 * u, col_w, 22.0 * u), "xb", 15.0 * u, S.MUTED, HORIZONTAL_ALIGNMENT_CENTER, 1)
		heading.name = "Heading"
	for id in visible_ids:
		var rect := Rect2(x0 + (_column_of(id) - first) * (col_w + gap), legend_h + (rows[id] - top_y) * scale + 4.0, col_w, card_h)
		cards[id] = rect
		_card(data.duels[id], rect)
	for id in cards:
		for source: String in data.duels[id].sources:
			if cards.has(source):
				var from: Rect2 = cards[source]
				var to: Rect2 = cards[id]
				var pivot := (from.end.x + to.position.x) * 0.5
				lines.append([Vector2(from.end.x, from.get_center().y), Vector2(pivot, from.get_center().y), Vector2(pivot, to.get_center().y), Vector2(to.position.x, to.get_center().y)])
	queue_redraw()

func _column_of(id: String) -> int:
	var round_id: String = data.duels[id].round
	return columns.find("gold" if round_id == "bronze" else round_id)

func _place(id: String) -> float:
	var duel: Dictionary = data.duels[id]
	var sources: Array[float] = []
	for source: String in duel.sources:
		if data.duels.has(source): sources.append(_place(source))
	var y: float
	if sources.is_empty():
		y = next_row
		next_row += ROW_SPACE
	else:
		y = (sources[0] + sources[-1]) * 0.5
	rows[id] = y
	return y

func _draw() -> void:
	for line in lines:
		draw_polyline(PackedVector2Array(line), Color(S.MUTED, 0.7), 2.0 * u, true)

func _legend(x: float) -> void:
	var items := [[S.YELLOW, "EUROMAX_BRACKET_LAST"], [S.RED, "EUROMAX_BRACKET_NEXT"]]
	var cursor := x
	for item in items:
		var label := String(TranslationServer.translate(item[1])).to_upper()
		var w := S.font("xb", 1).get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(14.0 * u)).x + 52.0 * u
		_slab(Rect2(cursor, 4.0 * u, w, 26.0 * u), item[0], 10.0 * u)
		_text(label, Rect2(cursor + 16.0 * u, 4.0 * u, w - 20.0 * u, 26.0 * u), "xb", 14.0 * u, S.NAVY if item[0] == S.YELLOW else S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1)
		cursor += w + 8.0 * u

func _card(duel: Dictionary, rect: Rect2) -> void:
	var is_last: bool = duel.id == String(data.get("last", ""))
	var is_next: bool = duel.id == String(data.get("next", ""))
	var fill := S.YELLOW if is_last else S.RED if is_next else Color(S.NAVY_DEEP, 0.94)
	var ink := S.NAVY if is_last else S.WHITE
	var muted := Color(S.NAVY, 0.7) if is_last else Color(S.WHITE, 0.6)
	var slab := _slab(rect, fill, 10.0 * u)
	if not is_last and not is_next:
		slab.rule = S.NAVY if duel.round not in ["bronze", "gold"] else (S.YELLOW if duel.round == "gold" else S.BRONZE)
		slab.rule_h = 3.0 * u
	var riders := Bracket.riders(duel, data.duels, data.seeds)
	var row_h := rect.size.y / 2.0
	for seat in 2:
		var rider: String = riders[seat]
		var y := rect.position.y + seat * row_h
		var won: bool = not rider.is_empty() and rider == String(duel.winner)
		var mine: bool = rider == String(data.player)
		var color := ink
		if mine and not is_last: color = S.YELLOW
		var flag_h := minf(row_h * 0.58, 22.0 * u)
		var flag_x := rect.position.x + 16.0 * u
		if not rider.is_empty():
			_flag(Rect2(flag_x, y + (row_h - flag_h) * 0.5, flag_h * 1.5, flag_h), String(data.entrants[rider].country))
		var name_x := flag_x + flag_h * 1.5 + 10.0 * u
		var text := ""
		if rider.is_empty():
			var source: String = duel.sources[seat]
			text = String(TranslationServer.translate("SPRINT_BRACKET_LOSER" if source.begins_with("-") else "SPRINT_BRACKET_WINNER")) % source.trim_prefix("-")
			color = muted
		else:
			text = S.surname(String(data.entrants[rider].name))
		var score_w := 34.0 * u
		var label := _text(text, Rect2(name_x, y, rect.end.x - name_x - score_w - 16.0 * u, row_h), "xb" if won or not rider.is_empty() else "m", minf(row_h * 0.56, 24.0 * u), color, HORIZONTAL_ALIGNMENT_LEFT, 1 if not rider.is_empty() else 0)
		if won: label.add_theme_color_override("font_color", ink)
		if not rider.is_empty():
			_text(str(int(duel.score[seat])), Rect2(rect.end.x - score_w - 14.0 * u, y, score_w, row_h), "xb", minf(row_h * 0.64, 28.0 * u), ink if (won or is_last) else muted, HORIZONTAL_ALIGNMENT_RIGHT)

func _slab(r: Rect2, fill: Color, skew: float) -> Slab:
	var node := Slab.new()
	node.position = r.position; node.size = r.size
	node.fill = fill; node.skew = skew
	node.shadow = true
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node

func _text(t: String, r: Rect2, kind: String, px: float, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, tracking := 0) -> Label:
	var label := Label.new()
	label.text = t
	label.position = r.position; label.size = r.size
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := S.font(kind, tracking)
	var size_px := roundi(px)
	while size_px > 8 and font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > r.size.x:
		size_px -= 1
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", col)
	add_child(label)
	return label

func _flag(r: Rect2, country: String) -> void:
	var texture := Flags.texture(country)
	if texture == null: return
	var edge := ColorRect.new()
	edge.color = S.WHITE
	edge.position = r.position - Vector2(1.5, 1.5); edge.size = r.size + Vector2(3, 3)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(edge)
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.position = r.position; node.size = r.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
