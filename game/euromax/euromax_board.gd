extends Control
## EuroMax Cycling: uitslagborden in de uitzending van het sprint-omnium, in dezelfde schuine vlakken als de HUD.
##   board  een uitslag, startlijst of klassement (één of twee kolommen)
##   grid   de keirintabel: per ronde een kolom met wedstrijdkaarten
## `u` is 1.0 op groot scherm en groter in de kleine tv, waar het bord zich beperkt tot de kop en de speler.
const S := preload("res://euromax/euromax_style.gd")
const Slab := preload("res://euromax/euromax_slab.gd")
const Flags := preload("res://national_flags.gd")

var u := 1.0
var lines: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func _draw() -> void:
	for line in lines: draw_polyline(PackedVector2Array(line), Color(S.MUTED, 0.7), 2.0 * u, true)

## board: {title, note, rows: [{place, name, country, value, extra, own, out}]}
func build_board(board: Dictionary, unit: float) -> void:
	u = unit
	var rows: Array = board.rows
	if u > 1.0 and rows.size() > 6:
		var own := rows.find_custom(func(row: Dictionary) -> bool: return row.get("own", false))
		var shown := rows.slice(0, 6)
		if own >= 6: shown[5] = rows[own]
		rows = shown
	var columns := 1 if rows.size() <= 6 else 2
	var per_column := ceili(float(rows.size()) / columns)
	var width := minf(size.x, (920.0 if columns == 1 else 1720.0) * minf(u, 1.35))
	var x0 := (size.x - width) * 0.5
	var head_h := 58.0 * u
	var gap := 7.0 * u
	var row_h := minf((size.y - head_h - 10.0 * u) / maxi(1, per_column) - gap, 64.0 * u)
	var top := maxf(0.0, (size.y - head_h - (row_h + gap) * per_column) * 0.32)
	_slab(Rect2(x0, top, width, head_h - 10.0 * u), S.RED, 14.0 * u)
	_text(String(board.title).to_upper(), Rect2(x0 + 28.0 * u, top, width * 0.66, head_h - 10.0 * u), "xb", 25.0 * u, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1)
	_text(String(board.get("note", "")), Rect2(x0 + width * 0.66, top, width * 0.34 - 30.0 * u, head_h - 10.0 * u), "sb", 18.0 * u, S.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	var column_w := (width - 18.0 * u * (columns - 1)) / columns
	for i in rows.size():
		var column := i / per_column
		_row(rows[i], Rect2(x0 + column * (column_w + 18.0 * u), top + head_h + (i % per_column) * (row_h + gap), column_w, row_h))

func _row(row: Dictionary, r: Rect2) -> void:
	var own: bool = row.get("own", false)
	var out: bool = row.get("out", false)
	_slab(r, Color(S.NAVY if own else S.NAVY_DEEP, 0.97 if own else 0.93), 14.0 * u)
	var place := int(row.get("place", 0))
	var chip_w := 66.0 * u
	var fill := S.YELLOW if place == 1 else (S.ICE if place in [2, 3] else S.NAVY)
	_slab(Rect2(r.position.x, r.position.y, chip_w, r.size.y), fill, 14.0 * u, false)
	_text(str(place) if place > 0 else "–", Rect2(r.position.x + 6.0 * u, r.position.y, chip_w - 16.0 * u, r.size.y), "xb", r.size.y * 0.52, S.NAVY if place in [1, 2, 3] else S.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var flag_h := r.size.y * 0.5
	_flag(Rect2(r.position.x + chip_w + 12.0 * u, r.position.y + r.size.y * 0.25, flag_h * 1.6, flag_h), String(row.country))
	var name_x := r.position.x + chip_w + 26.0 * u + flag_h * 1.6
	var extra := String(row.get("extra", ""))
	var extra_w := 96.0 * u if not extra.is_empty() else 0.0
	var value_w := 176.0 * u
	var ink := S.YELLOW if own else (S.MUTED if out else S.WHITE)
	_text(S.display_name(String(row.name)), Rect2(name_x, r.position.y, r.end.x - name_x - value_w - extra_w - 26.0 * u, r.size.y), "xb", r.size.y * 0.44, ink)
	_text(String(row.get("value", "")), Rect2(r.end.x - extra_w - value_w - 24.0 * u, r.position.y, value_w, r.size.y), "xb", r.size.y * 0.44, ink, HORIZONTAL_ALIGNMENT_RIGHT)
	if not extra.is_empty():
		_text(extra, Rect2(r.end.x - extra_w - 16.0 * u, r.position.y, extra_w - 8.0 * u, r.size.y), "xb", r.size.y * 0.40, S.YELLOW, HORIZONTAL_ALIGNMENT_RIGHT)

## grid: {title, columns: [[{id, title, mark ("last"/"next"/""), from: [ids], rows: [{name, country, own, place, through}]}]]}
func build_grid(grid: Dictionary, unit: float) -> void:
	u = unit
	lines.clear()
	var columns: Array = grid.columns
	if u > 1.0 and columns.size() > 2:
		# Kleine tv: de ronde van nu en de volgende.
		var focus := columns.find_custom(func(races: Array) -> bool: return races.any(func(race: Dictionary) -> bool: return race.mark == "next"))
		if focus < 0: focus = columns.size() - 1
		columns = columns.slice(clampi(focus, 0, columns.size() - 2), clampi(focus, 0, columns.size() - 2) + 2)
	var gap_x := 70.0 * u
	var gap_y := 16.0 * u
	var column_w := minf((size.x - gap_x * (columns.size() - 1)) / columns.size(), 560.0 * minf(u, 1.4))
	var x0 := (size.x - column_w * columns.size() - gap_x * (columns.size() - 1)) * 0.5
	var most := 1
	for races: Array in columns: most = maxi(most, races.size())
	var card_h := minf((size.y - gap_y * (most - 1)) / most, 330.0 * u)
	var boxes := {}
	for i in columns.size():
		var races: Array = columns[i]
		var total := races.size() * card_h + (races.size() - 1) * gap_y
		for j in races.size():
			var rect := Rect2(x0 + i * (column_w + gap_x), (size.y - total) * 0.5 + j * (card_h + gap_y), column_w, card_h)
			boxes[races[j].id] = rect
			_grid_card(races[j], rect)
	for races: Array in columns:
		for race: Dictionary in races:
			for source: String in race.from:
				if not boxes.has(source): continue
				var a: Rect2 = boxes[source]
				var b: Rect2 = boxes[race.id]
				var bend := (a.end.x + b.position.x) * 0.5
				lines.append([Vector2(a.end.x, a.get_center().y), Vector2(bend, a.get_center().y), Vector2(bend, b.get_center().y), Vector2(b.position.x, b.get_center().y)])
	queue_redraw()

func _grid_card(race: Dictionary, r: Rect2) -> void:
	var mark := String(race.mark)
	var head_h := r.size.y * 0.16
	var fill := S.YELLOW if mark == "last" else S.RED if mark == "next" else S.NAVY
	_slab(Rect2(r.position, Vector2(r.size.x, head_h - 3.0)), fill, 10.0 * u)
	_text(String(race.title).to_upper(), Rect2(r.position.x + 22.0 * u, r.position.y, r.size.x - 40.0 * u, head_h - 3.0), "xb", head_h * 0.56, S.NAVY if mark == "last" else S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1)
	var body := _slab(Rect2(r.position.x, r.position.y + head_h, r.size.x, r.size.y - head_h), Color(S.NAVY_DEEP, 0.95), 10.0 * u)
	body.shadow = true
	var row_h := (r.size.y - head_h) / 6.0
	for i in 6:
		var y := r.position.y + head_h + i * row_h
		if i >= race.rows.size():
			_text("·", Rect2(r.position.x + 20.0 * u, y, 30.0 * u, row_h), "xb", row_h * 0.6, S.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
			continue
		var row: Dictionary = race.rows[i]
		var through: bool = row.get("through", false)
		if through: _slab(Rect2(r.position.x + 12.0 * u, y + row_h * 0.14, 34.0 * u, row_h * 0.72), S.YELLOW, 6.0 * u, false)
		_text(str(row.place) if int(row.place) > 0 else "–", Rect2(r.position.x + 12.0 * u, y, 34.0 * u, row_h), "xb", row_h * 0.56, S.NAVY if through else S.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		var flag_h := row_h * 0.54
		_flag(Rect2(r.position.x + 58.0 * u, y + row_h * 0.23, flag_h * 1.6, flag_h), String(row.country))
		var name_x := r.position.x + 72.0 * u + flag_h * 1.6
		_text(S.display_name(String(row.name)), Rect2(name_x, y, r.end.x - name_x - 18.0 * u, row_h), "xb", row_h * 0.52, S.YELLOW if row.get("own", false) else S.WHITE)

func _slab(r: Rect2, fill: Color, skew: float, shadow := true) -> Slab:
	var node := Slab.new()
	node.position = r.position; node.size = r.size
	node.fill = fill; node.skew = skew
	node.shadow = shadow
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
	var size_px := maxi(8, roundi(px))
	while size_px > 8 and font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > r.size.x: size_px -= 1
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", col)
	add_child(label)
	label.size = r.size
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
