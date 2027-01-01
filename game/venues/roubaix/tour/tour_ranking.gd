extends VBoxContainer
## Palmares of the roads outside: a map of all of them, how to get there, and the ten fastest
## times on every cobbled sector, every climb and every whole ride. A tab of the free training,
## which stays hidden until the player has found a way out and set a first time.
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
const Roubaix := preload("res://venues/roubaix/tour/tour_route.gd")
const Path := preload("res://venues/roubaix/tour/tour_path.gd")
const Berlin := preload("res://venues/berlin_city/berlin_city_route.gd")
const Flanders := preload("res://venues/flanders/flanders_route.gd")
const Hud := preload("res://venues/roubaix/tour/tour_hud.gd")
const Style := preload("res://menu_theme.gd")
const NAMES := {"crupelandt": "Espace Charles Crupelandt", "arbre": "Carrefour de l'Arbre", "arenberg": "Trouée d'Arenberg",
	"kwaremont": "Oude Kwaremont", "paterberg": "Paterberg", "koppenberg": "Koppenberg", "nokere": "Nokereberg", "tiegem": "Tiegemberg",
	"redoute": "La Redoute", "rosier": "Col du Rosier", "rosier_top": "Col du Rosier · 300 m", "stockeu": "Stockeu", "faucons": "Roche-aux-Faucons", "ambleve": "L'Amblève",
	"juni": "Straße des 17. Juni", "allee": "Karl-Marx-Allee", "charlie": "Checkpoint Charlie"}
const STARS := {"crupelandt": 1, "arbre": 5, "arenberg": 5, "kwaremont": 4, "paterberg": 5, "koppenberg": 5, "nokere": 2, "tiegem": 2, "redoute": 5, "rosier": 4, "rosier_top": 3, "stockeu": 5, "faucons": 4, "ambleve": 1, "juni": 2, "allee": 2, "charlie": 1}
const TITLES := {"roubaix": "TOUR_REGION_ROUBAIX", "flanders": "TOUR_REGION_FLANDERS", "ardennes": "TOUR_REGION_ARDENNES", "berlin_city": "TOUR_REGION_BERLIN", "rides": "TOUR_REGION_RIDES"}
## Whole rides: where they lie, and which way of that place.
const RIDES := {"city": ["roubaix", Roubaix.WAY_CITY], "hell": ["roubaix", Roubaix.WAY_HELL], "gent": ["flanders", 0], "home": ["flanders", 1], "ardennes": ["ardennes", 0], "luik": ["ardennes", 2], "doyenne": ["ardennes", 1], "valley": ["ardennes", 3], "flat": ["ardennes", 5], "hills": ["ardennes", 7], "berlin": ["berlin_city", 0],
	"grand": ["flanders", Flanders.WAY_GRAND], "retour": ["flanders", Flanders.WAY_NORTH], "weerom": ["flanders", Flanders.WAY_CENTRUM], "ronde": ["flanders", Flanders.WAY_ROUND],
	"velodrom": ["berlin_city", Berlin.WAY_VELODROM], "heimweg": ["berlin_city", Berlin.WAY_FROM_HOME], "kiez": ["berlin_city", Berlin.WAY_CIRCLE]}
## Rides that go through more than one place.
const LONG := {"grand": [["roubaix", Roubaix.WAY_GENT], ["flanders", Flanders.WAY_GRAND], ["ardennes", 0]],
	"retour": [["ardennes", 1], ["flanders", Flanders.WAY_NORTH], ["roubaix", Roubaix.WAY_HOME]],
	"weerom": [["roubaix", Roubaix.WAY_GENT], ["flanders", Flanders.WAY_CENTRUM], ["roubaix", Roubaix.WAY_HOME]]}
## Why there may be no time although you rode there.
const NOTES := {"rosier": "TOUR_NOTE_ROSIER", "rosier_top": "TOUR_NOTE_ROSIER_TOP", "flat": "TOUR_NOTE_FLAT", "hills": "TOUR_NOTE_FLAT", "berlin": "TOUR_NOTE_BERLIN", "grand": "TOUR_NOTE_CENTRUM", "weerom": "TOUR_NOTE_CENTRUM", "retour": "TOUR_NOTE_RETOUR", "ronde": "TOUR_NOTE_RONDE", "velodrom": "TOUR_NOTE_VELODROM", "heimweg": "TOUR_NOTE_FROM_VELODROM", "kiez": "TOUR_NOTE_FROM_VELODROM"}
## How each stadium lets you out, and what you can win there.
const DOORS := [["ROUBAIX", "TOUR_DOOR_ROUBAIX", "wins", "stone"], ["TOUR_TOWN_GENT", "TOUR_DOOR_GENT", "wins_gent", "stone"], ["VÉLODROME", "TOUR_DOOR_VELODROME", "wins_velodrome", "boar"], ["TOUR_ARRIVE_BERLIN_CITY", "TOUR_DOOR_BERLIN", "wins_berlin", "bun"]]
const HEADINGS := ["#", "TOUR_COLUMN_TIME", "TOUR_COLUMN_POWER", "TOUR_COLUMN_SPEED", "TOUR_COLUMN_DATE"]
const LIME := Color("cedc28")
const GOLD := Color("face16")
var records := Records.new()
var filled := false ## Known since the last refresh; the page asks every frame.
var mode := ""
var region := ""
var chosen := ""
var cards := {} ## key -> Button
var regions: HBoxContainer
var modes: HBoxContainer
var company: CheckButton ## Riders, motorbikes and the car of the race director: with you, or not.
var list: VBoxContainer
var doors: VBoxContainer
var map: Control
var numbers := {} ## key -> place on the map
var title: Label
var facts: Label
var note: Label
var profile: Control
var headings: HBoxContainer
var rows: VBoxContainer
var _routes := {}

func _ready() -> void:
	name = "Palmares"
	add_theme_constant_override("separation", 12)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	add_child(head)
	map = Control.new()
	map.custom_minimum_size = Vector2(1060, 232)
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.draw.connect(_draw_map)
	map.gui_input.connect(_map_input)
	head.add_child(map)
	var manual := PanelContainer.new()
	manual.custom_minimum_size.x = 640
	manual.add_theme_stylebox_override("panel", Style.logo_card(Style.PAPER, Style.NAVY, 3, Style.LOGO_BLUE, 16, 6, 14))
	head.add_child(manual)
	doors = VBoxContainer.new()
	doors.alignment = BoxContainer.ALIGNMENT_CENTER
	doors.add_theme_constant_override("separation", 6)
	manual.add_child(doors)
	var top := HBoxContainer.new()
	add_child(top)
	regions = HBoxContainer.new()
	regions.add_theme_constant_override("separation", 12)
	top.add_child(regions)
	top.add_spacer(false)
	company = CheckButton.new()
	company.text = "TOUR_COMPANY"
	company.tooltip_text = "TOUR_COMPANY_TIP"
	company.add_theme_font_size_override("font_size", 20)
	company.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	company.toggled.connect(_set_company)
	top.add_child(company)
	var gap := Control.new()
	gap.custom_minimum_size.x = 18
	top.add_child(gap)
	modes = HBoxContainer.new()
	modes.add_theme_constant_override("separation", 12)
	top.add_child(modes)
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	add_child(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 0.71
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	body.add_child(scroll)
	var margin := MarginContainer.new() # Room for the focus ring and the blue edge.
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "top", "right", "bottom"]: margin.add_theme_constant_override("margin_" + side, 6 if side != "right" else 12)
	scroll.add_child(margin)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	margin.add_child(list)
	var frame := MarginContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_constant_override("margin_top", 8)
	frame.add_theme_constant_override("margin_bottom", 10)
	body.add_child(frame)
	var detail := PanelContainer.new()
	detail.add_theme_stylebox_override("panel", Style.logo_card(Style.PAPER, Style.NAVY, 3, Style.LOGO_BLUE, 16, 6, 14))
	frame.add_child(detail)
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 22)
	detail.add_child(halves)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.86
	left.add_theme_constant_override("separation", 4)
	halves.add_child(left)
	title = _label(left, "", 29, Style.NAVY, true)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	facts = _label(left, "", 18, Style.MUTED)
	profile = Control.new()
	profile.custom_minimum_size.y = 92
	profile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	profile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	profile.clip_contents = true
	profile.draw.connect(_draw_profile)
	left.add_child(profile)
	note = _label(left, "", 16, Style.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 3)
	halves.add_child(box)
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", Style.panel(Style.PALE, Color.TRANSPARENT, 2, 8))
	box.add_child(header)
	_row(header, HEADINGS, 17, Style.MUTED)
	headings = header.get_child(0)
	var table := ScrollContainer.new()
	table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	table.focus_mode = Control.FOCUS_NONE
	box.add_child(table)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 0)
	table.add_child(rows)
	refresh()

func _label(parent: Node, text: String, size: int, tint := Style.INK, heavy := false) -> Label:
	var node := Label.new()
	node.text = text
	node.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", tint)
	if heavy: node.add_theme_font_override("font", Style.display())
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

## A toggle in the logo style: blue with white letters when it is on.
func tab_button(caption: String, size := 22, least := Vector2(0, 50)) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = least
	button.add_theme_font_override("font", Style.display())
	button.add_theme_font_size_override("font_size", size)
	dress(button, false)
	return button

func dress(button: Button, on: bool, padding := 16) -> void:
	for state in ["normal", "hover", "pressed"]:
		var fill := Style.LOGO_BLUE if on else (Style.ICE if state == "hover" else Style.PAPER)
		var skin := Style.logo_card(fill, Style.NAVY, 3, Style.NAVY if on else Style.LOGO_BLUE, 12, 5, padding)
		skin.content_margin_top = 6
		skin.content_margin_bottom = 6
		button.add_theme_stylebox_override(state, skin)
	button.add_theme_stylebox_override("focus", Style.focus_ring(12))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color.WHITE if on else Style.NAVY)

## Kept with the times, so it follows the player. Counts from the next ride.
func _set_company(on: bool) -> void:
	records.refresh()
	records.data["alone"] = not on
	records.save()

func _ridden(where: String, by: String) -> Array:
	return (Records.RIDES if where == "rides" else Records.REGIONS[where]).filter(func(key: String) -> bool: return not records.times(by, key).is_empty())

func refresh() -> void:
	if list == null: return
	records.refresh()
	filled = records.has_times()
	company.set_pressed_no_signal(not bool(records.data.get("alone", false)))
	for i in HEADINGS.size(): headings.get_child(i).text = tr(HEADINGS[i]) # In the language of today.
	var known := []
	for by in ["trainer", "pc"]:
		if TITLES.keys().any(func(where: String) -> bool: return not _ridden(where, by).is_empty()): known.append(by)
	if mode not in known: mode = known[0] if not known.is_empty() else "trainer"
	_clear(modes)
	if known.size() == 1 and mode == "pc":
		var label := _label(modes, tr("TOUR_RANKING_PC"), 20, Style.MUTED)
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	elif known.size() > 1:
		for by in known:
			var button := tab_button("TOUR_MODE_TRAINER" if by == "trainer" else "TOUR_MODE_PC", 20)
			button.pressed.connect(func(): mode = by; refresh(); _refocus(modes, known.find(by)))
			dress(button, by == mode)
			modes.add_child(button)
	_fill_doors()
	if regions.get_child_count() == 0:
		for where in TITLES:
			var button := tab_button(TITLES[where], 21)
			button.pressed.connect(show_region.bind(where))
			regions.add_child(button)
	if region.is_empty() or _ridden(region, mode).is_empty():
		var there := TITLES.keys().filter(func(where: String) -> bool: return not _ridden(where, mode).is_empty())
		region = there[0] if not there.is_empty() else "roubaix"
	show_region(region)

func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _refocus(row: Node, index: int) -> void:
	if index >= 0 and index < row.get_child_count(): row.get_child(index).grab_focus()

func show_region(where: String) -> void:
	region = where
	_clear(list)
	cards.clear()
	for i in regions.get_child_count(): dress(regions.get_child(i), TITLES.keys()[i] == where)
	var keys: Array = Records.RIDES if where == "rides" else Records.REGIONS[where]
	for key in keys: _card(key)
	var ridden := _ridden(where, mode)
	select(chosen if chosen in keys else (ridden[0] if not ridden.is_empty() else keys[0]))

func _name(key: String) -> String:
	return NAMES[key] if NAMES.has(key) else tr(Hud.LEGS[key])

## One climb, sector or ride: plate, name, stars, and the time to beat.
func _card(key: String) -> void:
	var button := Button.new()
	button.custom_minimum_size.y = 49
	button.tooltip_text = _name(key)
	button.pressed.connect(select.bind(key))
	button.focus_entered.connect(select.bind(key))
	list.add_child(button)
	cards[key] = button
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -16
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	if STARS.has(key): # The number on the map.
		var badge := _canvas(row, Vector2(32, 32))
		badge.draw.connect(func(): _draw_number(badge, Vector2(16, 16), key, 15.0))
	var plate := _canvas(row, Vector2(62, 38))
	plate.draw.connect(_draw_plate.bind(plate, key))
	var caption := _label(row, _name(key), 22, Style.NAVY, true)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if STARS.has(key):
		var stars := _canvas(row, Vector2(92, 20))
		stars.draw.connect(func():
			for i in 5: _star(stars, Vector2(9 + i * 18, 10), 8.5, i < STARS[key], key == chosen))
	else: _label(row, "%s km" % _number(_length(key) / 1000.0, 1), 18, Style.MUTED)
	var times := records.times(mode, key)
	var best := _label(row, "–" if times.is_empty() else Records.clock(float(times[0].seconds)), 25, Style.MUTED if times.is_empty() else Style.LOGO_BLUE, true)
	best.custom_minimum_size.x = 104
	best.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

func _canvas(parent: Node, least: Vector2) -> Control:
	var node := Control.new()
	node.custom_minimum_size = least
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

## Selected: white letters on blue, and the ten best on the right.
func select(key: String) -> void:
	if not cards.has(key): return
	chosen = key
	for other in cards:
		var on: bool = other == key
		dress(cards[other], on)
		for label in cards[other].find_children("*", "Label", true, false):
			if not label.has_meta("tint"): label.set_meta("tint", label.get_theme_color("font_color"))
			label.add_theme_color_override("font_color", Color.WHITE if on else label.get_meta("tint"))
		for drawing in cards[other].find_children("*", "Control", true, false): drawing.queue_redraw()
	title.text = _name(key)
	var length := _length(key)
	if STARS.has(key) and region == "berlin_city": facts.text = "%d m" % roundi(length) # Flat, and proud of it.
	elif STARS.has(key) and region != "roubaix":
		var slope := _slope(key)
		facts.text = "%d m   ·   " % roundi(length) + tr("TOUR_FACTS_CLIMB") % [_number(slope.x, 1), _number(slope.y, 0)]
	elif STARS.has(key): facts.text = tr("TOUR_FACTS_COBBLES") % roundi(length)
	else: facts.text = "%s km" % _number(length / 1000.0, 1) + ("   ·   " + tr("TOUR_FACTS_RIDE") % roundi(_climbing(key)) if RIDES[key][0] != "roubaix" else "")
	note.text = tr(NOTES[key]) if NOTES.has(key) else ""
	note.visible = not note.text.is_empty()
	profile.queue_redraw()
	map.queue_redraw()
	_clear(rows)
	var times := records.times(mode, key)
	for i in times.size():
		var entry: Dictionary = times[i]
		var kmh := float(entry.get("kmh", length / maxf(1.0, float(entry.seconds)) * 3.6))
		var line := PanelContainer.new()
		line.add_theme_stylebox_override("panel", Style.panel(Style.GOLD if i == 0 else Color.TRANSPARENT, Color.TRANSPARENT, 0, 8))
		rows.add_child(line)
		_row(line, ["%d" % (i + 1), Records.clock(float(entry.seconds)), "%.0f W" % float(entry.get("watts", 0.0)), "%s km/%s" % [_number(kmh, 1), "u" if TranslationServer.get_locale().begins_with("nl") else "h"], Records.date(entry) + Records.remarks(entry)], 18, Style.INK)
	if times.is_empty():
		var nothing := _label(rows, tr("TOUR_RANKING_EMPTY"), 20, Style.MUTED)
		nothing.custom_minimum_size.y = 44
		nothing.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _row(parent: Node, values: Array, size: int, tint: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	for i in values.size():
		var cell := _label(row, values[i], size, tint, i == 1 and size > 17)
		cell.custom_minimum_size.x = [30, 92, 78, 104, 0][i]
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if i < 4 else HORIZONTAL_ALIGNMENT_LEFT
		cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if i == 4:
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.clip_text = true

## Four stadiums, four secrets. Whoever reads this has found the first one alone.
func _fill_doors() -> void:
	_clear(doors)
	_label(doors, tr("TOUR_DOORS"), 23, Style.NAVY, true)
	for item in DOORS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		doors.add_child(row)
		var years := records.victories(item[2])
		var icon := _canvas(row, Vector2(46, 42))
		icon.draw.connect(func():
			if years.is_empty():
				_draw_track(icon, Vector2(23, 21))
				return
			icon.draw_set_transform(Vector2(23, 21 if item[3] == "boar" else 17), 0.0, Vector2.ONE * 0.225)
			Hud.draw_prize(item[3], icon, Vector2.ZERO))
		var words := VBoxContainer.new()
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.add_theme_constant_override("separation", -3)
		row.add_child(words)
		var top := HBoxContainer.new()
		words.add_child(top)
		_label(top, tr(item[0]), 18, Style.LOGO_BLUE, true)
		top.add_spacer(false)
		if not years.is_empty(): _label(top, tr("TOUR_RANKING_WINS") % years, 15, Style.MUTED)
		_label(words, tr(item[1]), 16, Style.INK).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

# --- the roads themselves -----------------------------------------------------------

func _route(place: String) -> Path:
	if not _routes.has(place): _routes[place] = Roubaix.new(1.9, deg_to_rad(12.0)) if place == "roubaix" else load("res://venues/%s/%s_route.gd" % [place, place]).new()
	return _routes[place]

func _place(key: String) -> String:
	if RIDES.has(key) and not STARS.has(key): return RIDES[key][0]
	for where in Records.REGIONS: if key in Records.REGIONS[where]: return where
	return "roubaix"

func _span(key: String) -> Dictionary:
	for item in _route(_place(key)).sectors: if item.key == key: return item
	return {}

func _length(key: String) -> float:
	if key in ["flat", "hills"]: return _route("ardennes").progress_of(4, _route("ardennes").gate_s, RIDES[key][1]) # Up to the sign.
	if key == "berlin": return _route("berlin_city").round_m # One lap.
	if not STARS.has(key): return _parts(key).reduce(func(sum: float, part: Array) -> float: return sum + _route(part[0]).total(part[1]), 0.0)
	var item := _span(key)
	return item.to - item.from

func _parts(key: String) -> Array: return LONG.get(key, [RIDES[key]] if RIDES.has(key) else [])

## Height along a climb or a whole ride.
func _level(key: String, s: float) -> float:
	var route := _route(_place(key))
	if STARS.has(key):
		var item := _span(key)
		return route.roads[item.road].y(clampf(item.from + s, item.from, item.to))
	if LONG.has(key): # Where one place ends the next one begins, at the same height.
		var shift := 0.0
		for part in LONG[key]:
			var land := _route(part[0])
			var size := land.total(part[1])
			var there := func(at: float) -> float:
				var spot := land.locate(clampf(at, 0.0, size - 0.01), part[1])
				return land.roads[spot.road].y(spot.s)
			if s <= size or part == LONG[key][-1]: return there.call(s) + shift - there.call(0.0)
			shift += there.call(size) - there.call(0.0)
			s -= size
	if key == "berlin": s += route.in_m
	var spot := route.locate(clampf(s, 0.0, route.total(RIDES[key][1]) - 0.01), RIDES[key][1])
	return route.roads[spot.road].y(spot.s)

## Average and steepest, in %.
func _slope(key: String) -> Vector2:
	var length := _length(key)
	var steepest := 0.0
	for s in int(length) - 10: steepest = maxf(steepest, (_level(key, s + 10.0) - _level(key, float(s))) * 10.0)
	return Vector2((_level(key, length) - _level(key, 0.0)) / length * 100.0, steepest)

func _climbing(key: String) -> float:
	var up := 0.0
	for s in range(0, int(_length(key)), 5): up += maxf(0.0, _level(key, s + 5.0) - _level(key, float(s)))
	return up

func _number(value: float, decimals: int) -> String:
	var text := String.num(value, decimals).pad_decimals(decimals)
	return text.replace(".", ",") if TranslationServer.get_locale().begins_with("nl") else text

# --- drawing ------------------------------------------------------------------------

func _star(on: Control, centre: Vector2, radius: float, full: bool, bright: bool) -> void:
	var points := PackedVector2Array()
	for i in 10: points.append(centre + Vector2.from_angle(-PI / 2 + i * PI / 5) * (radius if i % 2 == 0 else radius * 0.45))
	on.draw_colored_polygon(points, (Style.TRACK_GOLD if bright else Color("e2a412")) if full else (Color(1, 1, 1, 0.28) if bright else Style.LINE))

## Blue once you have a time there, gold when it is the one you look at.
func _draw_number(on: Control, centre: Vector2, key: String, radius: float) -> void:
	var ridden := not records.times(mode, key).is_empty()
	var here := key == chosen
	on.draw_circle(centre, radius, Style.NAVY, true, -1.0, true)
	on.draw_circle(centre, radius - 2.5, Style.TRACK_GOLD if here else (Style.LOGO_BLUE if ridden else Color.WHITE), true, -1.0, true)
	var size := roundi(radius * 1.2)
	on.draw_string(Style.display(), centre + Vector2(-radius, size * 0.36), str(Records.SECTORS.find(key) + 1), HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0 - 1.0, size, Color.WHITE if ridden and not here else Style.NAVY)

func _draw_track(on: Control, centre: Vector2) -> void:
	for ring in [[22.0, Style.NAVY], [19.5, Color("d9a45e")], [10.5, Style.NAVY], [9.0, Color("5f9a63")]]:
		var oval := PackedVector2Array()
		for i in 28: oval.append(centre + Vector2(cos(TAU * i / 28.0) * ring[0], sin(TAU * i / 28.0) * ring[0] * 0.62))
		on.draw_colored_polygon(oval, ring[1])

## A road laid between two places on the map: its own bends, turned and scaled. `bow` keeps
## the way there and the way back apart.
func _lay(place: String, road: int, a: Vector2, b: Vector2, bow: float, squeeze := 1.0) -> PackedVector2Array:
	var line := PackedVector2Array()
	var path: Path.Road = _route(place).roads[road]
	var from := path.at(0.0)
	var along := path.at(path.length) - from
	var across := Vector2(-along.y, along.x)
	const PARTS := 140
	for i in PARTS + 1:
		var p := path.at(path.length * i / PARTS) - from
		var t := p.dot(along) / along.length_squared()
		var u := p.dot(across) / along.length_squared()
		line.append(a + (b - a) * t + Vector2(-(b - a).y, (b - a).x) * u * squeeze + Vector2(0, bow * 4.0 * t * (1.0 - t)))
	return line

func _on_line(line: PackedVector2Array, share: float) -> Vector2:
	var at := clampf(share, 0.0, 1.0) * (line.size() - 1)
	return line[int(at)].lerp(line[mini(int(at) + 1, line.size() - 1)], at - int(at))

## From the west to the east: Roubaix, Ghent, Villers Pratte. Not to scale, but every bend is real.
func _survey(size: Vector2) -> Dictionary:
	var lines := {}
	var home := Vector2(58, size.y * 0.30)
	var ghent := Vector2(size.x * 0.53, size.y * 0.46)
	var pratte := Vector2(size.x - 248, size.y * 0.44)
	var city := _route("roubaix")
	var by := size.y * 0.80 / 1000.0
	for road in [Roubaix.CITY, Roubaix.HELL, Roubaix.TO_GENT, Roubaix.FROM_GENT]: # North is on the right here.
		var line := PackedVector2Array()
		for i in 141:
			var p: Vector2 = city.roads[road].at(city.roads[road].length * i / 140.0)
			line.append(home + Vector2(-p.y, p.x) * by + Vector2(14, 0))
		lines["roubaix %d" % road] = line
	var out: PackedVector2Array = lines["roubaix %d" % Roubaix.TO_GENT]
	var back: PackedVector2Array = lines["roubaix %d" % Roubaix.FROM_GENT]
	lines["flanders 0"] = _lay("flanders", 0, back[0], ghent + Vector2(-20, -5), -34.0, 0.7) # Two tunnels side by side.
	lines["flanders 1"] = _lay("flanders", 1, ghent + Vector2(-20, 7), out[-1], 38.0, 0.7)
	# Around the track, and back to the start before the border.
	var flanders := _route("flanders")
	var on := func(road: int, s: float) -> Vector2: return _on_line(lines["flanders %d" % road], s / flanders.roads[road].length)
	var past := PackedVector2Array()
	var leaves: Vector2 = on.call(0, flanders.city_s)
	var joins: Vector2 = on.call(1, flanders.city_join_s)
	for i in 41: # Above the name of the town, and down on the other side.
		var t := i / 40.0
		past.append(leaves.bezier_interpolate(ghent + Vector2(-34, -62), ghent + Vector2(64, -58), joins, t))
	lines["flanders 4"] = past
	lines["flanders 7"] = PackedVector2Array([on.call(1, flanders.again_s), lines["flanders 0"][0]])
	lines["ardennes 0"] = _lay("ardennes", 0, ghent + Vector2(20, -5), pratte + Vector2(-16, -10), -38.0, 0.8)
	lines["flanders 3"] = PackedVector2Array([on.call(1, flanders.south_s), lines["ardennes 0"][0]])
	var north := _piece(lines["flanders 0"], 0.0, flanders.city_s / flanders.roads[0].length) # All of that, the other way.
	north.append_array(past)
	north.append_array(_piece(lines["flanders 1"], flanders.city_join_s / flanders.roads[1].length, flanders.south_s / flanders.roads[1].length))
	north.append(lines["flanders 3"][1])
	north.reverse()
	lines["flanders 8"] = north
	lines["ardennes 1"] = _lay("ardennes", 1, pratte + Vector2(-16, 10), ghent + Vector2(20, 7), 26.0, 0.6)
	var hills := _route("ardennes")
	var share := func(road: int, s: float) -> Vector2: return _on_line(lines["ardennes %d" % road], s / hills.roads[road].length)
	lines["ardennes 2"] = _lay("ardennes", 2, share.call(1, hills.fork_s), share.call(0, hills.join_s), 0.0, 0.7)
	lines["ardennes 3"] = _lay("ardennes", 3, share.call(1, hills.valley_s), share.call(1, hills.valley_join_s), 10.0, 0.52)
	lines["ardennes 4"] = _lay("ardennes", 4, share.call(1, hills.flat_s), share.call(1, hills.lap_in), 0.0, 0.46)
	lines["ardennes 5"] = PackedVector2Array([share.call(4, hills.gate_s), pratte + Vector2(0, 8)])
	# Through the metro to Berlin: the streets of the round, north at the top. The tunnels are left
	# out: the metro ends where the round is nearest.
	var berlin := _route("berlin_city")
	var there := Vector2(size.x - 98, size.y * 0.50)
	var streets := PackedVector2Array()
	for i in 141: streets.append(there + (berlin.roads[1].at(berlin.roads[1].length * i / 140.0) - Vector2(240, 45)) * 0.082)
	var west := Vector2(INF, 0)
	for point in streets: if point.x < west.x: west = point
	lines["berlin_city 1"] = streets
	var hall: Vector2 = there + (berlin.HALL - Vector2(240, 45)) * 0.082
	for item in [[Berlin.VELODROM, berlin.velodrom_s], [Berlin.FROM_VELODROM, berlin.join_s]]: # The two halves of one drive.
		var end := _on_line(streets, item[1] / berlin.roads[1].length)
		lines["berlin_city %d" % item[0]] = PackedVector2Array([end, hall]) if item[0] == Berlin.VELODROM else PackedVector2Array([hall, end])
	for road in [9, 10]: lines["ardennes %d" % road] = PackedVector2Array([pratte + Vector2(18, 0), west]) # The same line, there and back.
	for road in [0, 2]: lines["berlin_city %d" % road] = PackedVector2Array([west - Vector2(0, 1), west + Vector2(0, 1)])
	return {"lines": lines, "stadiums": [[home, "ROUBAIX", -20], [ghent, tr("TOUR_TOWN_GENT"), -22], [pratte, "VILLERS PRATTE", -42], [hall, "", 0]], "city": [there + Vector2(-32, -20), tr("TOUR_ARRIVE_BERLIN_CITY")]}

func _draw_map() -> void:
	var skin := Style.logo_card(Color("e4efdc"), Style.NAVY, 3, Style.LOGO_BLUE, 16, 6)
	map.draw_style_box(skin, Rect2(Vector2.ZERO, map.size))
	var plan := _survey(map.size)
	var lit := []
	if not chosen.is_empty() and not STARS.has(chosen):
		for item in _parts(chosen):
			for part in _route(item[0]).ways[item[1]]: lit.append([item[0], part])
	for wide in [[9.0, Style.NAVY], [5.0, Color.WHITE]]:
		for key in plan.lines: map.draw_polyline(plan.lines[key], wide[1], wide[0], true)
	for key in lit: # A whole ride: only the parts of each road that belong to it.
		var path: Path.Road = _route(key[0]).roads[key[1][0]]
		map.draw_polyline(_piece(plan.lines["%s %d" % [key[0], key[1][0]]], key[1][1] / path.length, key[1][2] / path.length), Style.TRACK_GOLD, 6.0, true)
	numbers.clear()
	for key in Records.SECTORS:
		var item := _span(key)
		var line: PackedVector2Array = plan.lines["%s %d" % [_place(key), item.road]]
		var length: float = _route(_place(key)).roads[item.road].length
		map.draw_polyline(_piece(line, item.from / length, item.to / length), Style.TRACK_GOLD if key == chosen else (Color("93a800") if _place(key) == "roubaix" else Color("d6502c")), 7.0 if key == chosen else 5.0, true)
		numbers[key] = _on_line(line, (item.from + item.to) * 0.5 / length)
	for stadium in plan.stadiums:
		_draw_track(map, stadium[0])
		map.draw_string_outline(Style.display(), stadium[0] + Vector2(-90, stadium[2]), stadium[1], HORIZONTAL_ALIGNMENT_CENTER, 180, 18, 8, Color("e4efdc"))
		map.draw_string(Style.display(), stadium[0] + Vector2(-90, stadium[2]), stadium[1], HORIZONTAL_ALIGNMENT_CENTER, 180, 18, Style.NAVY)
	map.draw_string(Style.display(), plan.city[0] + Vector2(-90, 0), plan.city[1], HORIZONTAL_ALIGNMENT_CENTER, 180, 18, Style.NAVY)
	for key in numbers: if key != chosen: _draw_number(map, numbers[key], key, 12.0)
	if numbers.has(chosen): _draw_number(map, numbers[chosen], chosen, 15.0)

func _piece(line: PackedVector2Array, from: float, to: float) -> PackedVector2Array:
	var part := PackedVector2Array([_on_line(line, from)])
	for i in line.size():
		var share := float(i) / (line.size() - 1)
		if share > from and share < to: part.append(line[i])
	part.append(_on_line(line, to))
	return part

## A click on a number opens that climb.
func _map_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT: return
	for key in numbers:
		if event.position.distance_to(numbers[key]) > 17.0: continue
		chosen = key
		show_region(_place(key))
		map.accept_event()
		return

func _draw_plate(on: Control, key: String) -> void:
	var skin := StyleBoxFlat.new()
	skin.bg_color = (LIME if key in Records.REGIONS.roubaix else GOLD) if STARS.has(key) else Style.SKY
	skin.border_color = Style.NAVY
	skin.set_border_width_all(3)
	skin.set_corner_radius_all(9)
	on.draw_style_box(skin, Rect2(Vector2.ZERO, on.size))
	if STARS.has(key):
		var text: String = Hud.SECTORS[key][0]
		on.draw_string(Style.display(), Vector2(0, 27), text, HORIZONTAL_ALIGNMENT_CENTER, on.size.x, 21, Style.NAVY)
		return
	# A road that winds away.
	var line := PackedVector2Array()
	for i in 21: line.append(Vector2(31 + sin(i * 0.32) * lerpf(14, 4, i / 20.0), lerpf(33, 6, i / 20.0)))
	on.draw_polyline(line, Style.NAVY, 7.0, true)
	on.draw_polyline(line, Color.WHITE, 2.0, true)

func _draw_profile() -> void:
	if chosen.is_empty(): return
	var box := Rect2(Vector2.ZERO, profile.size)
	var skin := StyleBoxFlat.new()
	skin.bg_color = Style.ICE
	skin.set_corner_radius_all(10)
	profile.draw_style_box(skin, box)
	if _place(chosen) == "roubaix":
		if STARS.has(chosen): _draw_cobbles(box.grow(-10))
		else: _draw_plan(box.grow(-12))
		return
	var length := _length(chosen)
	var area := box.grow_individual(-14, -16, -14, -10)
	var levels := PackedFloat32Array()
	const STEPS := 120
	for i in STEPS + 1: levels.append(_level(chosen, length * i / STEPS))
	var low := INF
	var high := -INF
	for value in levels:
		low = minf(low, value)
		high = maxf(high, value)
	high = maxf(high, low + (30.0 if STARS.has(chosen) else 45.0))
	var place := func(i: int) -> Vector2: return Vector2(lerpf(area.position.x, area.end.x, float(i) / STEPS), lerpf(area.end.y - 12.0, area.position.y, (levels[i] - low) / (high - low)))
	for i in STEPS:
		var a: Vector2 = place.call(i)
		var b: Vector2 = place.call(i + 1)
		var steep := (levels[i + 1] - levels[i]) / (length / STEPS) * 100.0
		var color := Color("7fa3cf") if steep <= 2.0 else GOLD.lerp(Color("d6202c"), smoothstep(5.0, 17.0, steep))
		profile.draw_colored_polygon(PackedVector2Array([a, b, Vector2(b.x, area.end.y), Vector2(a.x, area.end.y)]), color)
		profile.draw_line(a, b, Style.NAVY, 3.0, true)

## Setts in a staggered bond, some with mud in between.
func _draw_cobbles(area: Rect2) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash(chosen)
	profile.draw_rect(area, Color("6d655a"))
	var y := area.position.y + 3.0
	var row := 0
	while y < area.end.y - 6.0:
		var x := area.position.x + 3.0 - (13.0 if row % 2 else 0.0)
		while x < area.end.x - 3.0:
			var wide := r.randf_range(22.0, 30.0)
			var stone := Rect2(x, y + r.randf_range(-0.8, 0.8), wide, 16.0).intersection(area.grow(-3.0))
			var skin := StyleBoxFlat.new()
			skin.bg_color = Color("a9a499").lerp(Color("7f7a72"), r.randf())
			skin.set_corner_radius_all(5)
			if stone.size.x > 4.0 and stone.size.y > 4.0: profile.draw_style_box(skin, stone)
			x += wide + 3.0
		y += 19.0
		row += 1

## The streets of Roubaix from above, cobbles in green.
func _draw_plan(area: Rect2) -> void:
	var route := _route("roubaix")
	var way: int = RIDES[chosen][1]
	var points := PackedVector2Array()
	var rough := []
	var s := 0.0
	while s <= route.total(way):
		var spot := route.locate(s, way)
		var p: Vector2 = route.roads[spot.road].at(spot.s)
		points.append(Vector2(p.y, p.x)) # North on the left: this panel is wide.
		rough.append(route.crr(spot.road, spot.s) > 0.0)
		s += 8.0
	var bounds := Rect2(points[0], Vector2.ZERO)
	for p in points: bounds = bounds.expand(p)
	var by := minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y)
	for i in points.size(): points[i] = area.get_center() + (points[i] - bounds.get_center()) * by
	profile.draw_polyline(points, Style.NAVY, 7.0, true)
	profile.draw_polyline(points, Color.WHITE, 3.0, true)
	for i in points.size() - 1: if rough[i]: profile.draw_line(points[i], points[i + 1], Color("93a800"), 6.0, true)
	profile.draw_circle(points[0], 7.0, Style.NAVY)
	profile.draw_circle(points[0], 4.5, Style.TRACK_GOLD)
