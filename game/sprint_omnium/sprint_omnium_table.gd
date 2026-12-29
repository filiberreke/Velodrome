extends RefCounted
## Klassement en uitslagen in de Vélodrome-stijl, voor het overzicht op de rollen en voor de uitslagenpagina.

const Style := preload("res://menu_theme.gd")
const Flags := preload("res://national_flags.gd")
const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")
const Lines := preload("res://sprint_omnium/sprint_omnium_lines.gd")
const Film := preload("res://sprint_omnium/sprint_omnium_film.gd")
const TvIcon := preload("res://sprint_tournament/sprint_tv_icon.gd")
const S := preload("res://euromax/euromax_style.gd")

## Matrix: renner, punten per onderdeel en totaal.
static func standing(active: Dictionary) -> Control:
	var order := Rules.standings(active.order, active.events)
	var sums := Rules.totals(active.order, active.events)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 4)
	var head := _line(column, false, true)
	_cell(head, "", 34)
	_cell(head, "", 0, 15, Style.MUTED)
	for kind: String in Rules.EVENTS: _cell(head, _tr("SPRINT_OMNIUM_SHORT_" + kind.to_upper()), 62, 15, Style.MUTED, true)
	_cell(head, _tr("SPRINT_OMNIUM_TOTAL"), 66, 15, Style.INK, true)
	for i in order.size():
		var id: String = order[i]
		var line := _line(column, id == active.player)
		_cell(line, str(i + 1), 34, 18, Style.BLUE if i < 3 else Style.INK)
		_rider(line, active.entrants[id], 17)
		for event in Rules.EVENTS.size():
			var text := "–"
			if event < active.events.size() and active.events[event].done: text = str(int(active.events[event].points.get(id, 0)))
			_cell(line, text, 62, 17, Style.INK if text not in ["–", "0"] else Style.MUTED, true)
		var total := _cell(line, str(int(sums[id])), 66, 21, Style.BLUE, true)
		total.add_theme_font_override("font", Style.display())
	return column

## Eén onderdeel: titel, wedstrijden en (als het gereden is) de punten. `watch` krijgt het id van de opname.
static func event_card(active: Dictionary, event: Dictionary, watch: Callable) -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", Style.panel(Style.PAPER, Style.LINE, 12, 10))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var heading := _label(Lines.title(event.kind, float(active.geometry.lap_length_m)), 24, Style.INK)
	heading.add_theme_font_override("font", Style.display())
	column.add_child(heading)
	if event.kind in Rules.TIMED:
		_timed(column, active, event, watch)
		return panel
	for i in range(event.races.size() - 1, -1, -1):
		var race: Dictionary = event.races[i]
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 10)
		column.add_child(bar)
		var name := Lines.round_title(race)
		if race.result.is_empty(): name = (name + "  ·  " + _tr("SPRINT_OMNIUM_NOT_RIDDEN")).trim_prefix("  ·  ")
		if not name.is_empty(): bar.add_child(_label(name, 17, Style.BLUE))
		_icon(bar, race, watch)
		if race.riders.is_empty(): continue
		var grid := GridContainer.new()
		grid.columns = 2
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 14)
		column.add_child(grid)
		var ids: Array = race.riders if race.result.is_empty() else race.result.order
		for place in ids.size():
			var row := HBoxContainer.new()
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_theme_constant_override("separation", 8)
			grid.add_child(row)
			_cell(row, str(place + 1) if not race.result.is_empty() else "·", 26, 16, Style.MUTED)
			_rider(row, active.entrants[ids[place]], 16, ids[place] == active.player)
			if race.kind == "keirin" and not race.result.is_empty():
				_cell(row, Lines.time_text(float(race.result.times[ids[place]])) + " s", 90, 16, Style.INK, true)
			if event.done and event.ranking.find(ids[place]) < 6 and (race.kind == "keirin" or race.round in ["final", "race", "places"]) and int(event.points.get(ids[place], 0)) > 0:
				_cell(row, "+%d" % int(event.points[ids[place]]), 40, 16, Style.BLUE, true)
	return panel

static func _timed(column: VBoxContainer, active: Dictionary, event: Dictionary, watch: Callable) -> void:
	var races: Array = event.races.filter(func(race: Dictionary) -> bool: return not race.result.is_empty())
	races.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if event.done: return event.ranking.find(a.riders[0]) < event.ranking.find(b.riders[0])
		return float(a.result.times[a.riders[0]]) < float(b.result.times[b.riders[0]]))
	for i in races.size():
		var id: String = races[i].riders[0]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		column.add_child(row)
		_cell(row, str(i + 1), 26, 16, Style.MUTED)
		_rider(row, active.entrants[id], 16, id == active.player)
		_icon(row, races[i], watch)
		_cell(row, Lines.time_text(float(races[i].result.times[id])) + " s", 100, 16, Style.INK, true)
		_cell(row, "+%d" % int(event.points.get(id, 0)) if event.done and int(event.points.get(id, 0)) > 0 else "", 40, 16, Style.BLUE, true)
	var waiting: int = event.races.size() - races.size()
	if waiting > 0: column.add_child(_label("%d %s" % [waiting, _tr("SPRINT_OMNIUM_NOT_RIDDEN")], 15, Style.MUTED))

static func _icon(parent: Node, race: Dictionary, watch: Callable) -> void:
	var id := String(race.result.get("replay", ""))
	if not watch.is_valid() or not Film.exists(id): return
	var icon := TvIcon.new()
	icon.tooltip_text = "SPRINT_OMNIUM_REPLAY_TOOLTIP"
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.pressed.connect(func(): watch.call(id))
	parent.add_child(icon)

static func _line(parent: Node, own: bool, plain: bool = false) -> HBoxContainer:
	var panel := PanelContainer.new()
	var box := Style.panel(Style.PALE if own else Style.PAPER, Style.BLUE if own else Style.LINE, 8, 6)
	if plain:
		box.bg_color = Color.TRANSPARENT
		box.border_color = Color.TRANSPARENT
	panel.add_theme_stylebox_override("panel", box)
	parent.add_child(panel)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	panel.add_child(line)
	return line

static func _rider(parent: Node, rider: Dictionary, size: int, own: bool = false) -> void:
	var flag := TextureRect.new()
	flag.texture = Flags.texture(String(rider.country))
	flag.custom_minimum_size = Vector2(28, 18)
	flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flag.stretch_mode = TextureRect.STRETCH_SCALE
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(flag)
	var label := _label(String(rider.name), size, Style.BLUE if own else Style.INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)

static func _cell(parent: Node, text: String, width: float, size: int = 17, ink: Color = Style.INK, right: bool = false) -> Label:
	var label := _label(text, size, ink)
	if width > 0.0: label.custom_minimum_size.x = width
	else: label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if right: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(label)
	return label

static func _label(text: String, size: int, ink: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", ink)
	return label

static func _tr(key: String) -> String:
	return String(TranslationServer.translate(key))
