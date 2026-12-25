extends Control
## Extra HUD for the ride through Roubaix: sector plate, street map, short messages,
## the final lap and a half, and the cobblestone for the winner.
const MenuStyle := preload("res://menu_theme.gd")
const Route := preload("res://venues/roubaix/tour/tour_route.gd")
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
const EuroMax := preload("res://euromax/euromax_style.gd")
const LIME := Color("cedc28")
const DARK := Color("18191b")
const SECTORS := {"crupelandt": ["1", "ESPACE CHARLES CRUPELANDT", 1], "arbre": ["4", "CARREFOUR DE L'ARBRE", 5], "arenberg": ["19", "TROUÉE D'ARENBERG", 5]}
var tour: Node
var map: Control
var map_line := {}
var plate: Control
var board: Control
var trophy: Control
var banner: Label
var tip: Label
var banner_left := 0.0
var tip_left := 0.0
var plate_key := ""
var plate_left := 0.0
var plate_time := -1.0
var plate_note := ""
var ranking: Control
var ranking_key := ""
var ranking_place := 0
var ranking_left := 0.0
var voice: Control
var voice_text := ""
var voice_left := 0.0
var trophy_left := 0.0
var trophy_rank := 0
var trophy_lines: Array[String] = []
var waiting := 0.0

func setup(ride: Node) -> void:
	tour = ride
	name = "TourHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	map = _canvas(Control.PRESET_TOP_RIGHT, Rect2(-400, 288, 368, 340), _draw_map)
	plate = _canvas(Control.PRESET_CENTER_TOP, Rect2(-330, 146, 660, 104), _draw_plate)
	board = _canvas(Control.PRESET_TOP_LEFT, Rect2(24, 578, 360, 212), _draw_board)
	ranking = _canvas(Control.PRESET_TOP_LEFT, Rect2(24, 578, 360, 272), _draw_ranking)
	voice = _canvas(Control.PRESET_CENTER_BOTTOM, Rect2(-520, -172, 1040, 72), _draw_voice)
	trophy = _canvas(Control.PRESET_CENTER, Rect2(-330, -250, 660, 400), _draw_trophy)
	banner = _line(Control.PRESET_CENTER_TOP, 264, 50, 11)
	tip = _line(Control.PRESET_CENTER_BOTTOM, -300, 30, 8)
	for part in [plate, board, ranking, trophy, voice, banner, tip, map]: part.hide()

func _canvas(preset: int, box: Rect2, painter: Callable) -> Control:
	var node := Control.new()
	add_child(node)
	node.set_anchors_preset(preset)
	node.offset_left = box.position.x
	node.offset_top = box.position.y
	node.offset_right = box.end.x
	node.offset_bottom = box.end.y
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.draw.connect(painter)
	return node

func _line(preset: int, top: float, size: int, outline: int) -> Label:
	var node := Label.new()
	add_child(node)
	node.set_anchors_preset(preset)
	node.offset_left = -545
	node.offset_right = 545
	node.offset_top = top
	node.offset_bottom = top + size * 2.6
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	MenuStyle.logo_lettering(node, outline, 4)
	node.add_theme_font_size_override("font_size", size)
	return node

func message(value: String, seconds := 3.0) -> void:
	banner.text = value
	banner.add_theme_font_size_override("font_size", 50 if value.length() < 38 else 36)
	banner_left = seconds
	banner.show()

func hint(value: String) -> void:
	tip.text = value
	tip_left = 0.4
	tip.show()

func sector(key: String) -> void:
	plate_key = key
	plate_time = -1.0
	plate_note = ""
	plate_left = INF

func sector_time(key: String, seconds: float, best: float, place: int) -> void:
	plate_key = key
	plate_time = seconds
	plate_left = 9.0
	ranking_key = key
	ranking_place = place
	ranking_left = 9.0
	if best <= 0.0: plate_note = tr("TOUR_FIRST_TIME")
	elif place == 1: plate_note = tr("TOUR_RECORD") % (best - seconds)
	elif place > 0: plate_note = tr("TOUR_RANK") % [place, seconds - best]
	else: plate_note = tr("TOUR_BEHIND") % (seconds - best)

func say(value: String, seconds: float) -> void:
	voice_text = value
	voice_left = seconds
	voice.show()
	voice.queue_redraw()

func result(rank: int, seconds: float, hell: bool) -> void:
	trophy_rank = rank
	trophy_left = 9.0
	trophy_lines = [tr("TOUR_WON") if rank == 1 else tr("TOUR_PLACE") % rank,
		tr("TOUR_WON_BANNER") if rank == 1 else tr("TOUR_NOT_WON"),
		"%s · %s" % [tr("TOUR_LONG") if hell else tr("TOUR_SHORT"), clock(seconds)]]
	trophy.show()
	trophy.queue_redraw()

static func clock(seconds: float) -> String: return Records.clock(seconds)

func refresh(dt: float) -> void:
	banner_left -= dt
	tip_left -= dt
	plate_left -= dt
	trophy_left -= dt
	ranking_left -= dt
	voice_left -= dt
	voice.visible = voice_left > 0.0
	voice.modulate.a = clampf(voice_left * 3.0, 0.0, 1.0)
	# Above the graph, once that is back on screen.
	voice.offset_top = -172.0 if tour.outside else -392.0
	voice.offset_bottom = voice.offset_top + 72.0
	banner.visible = banner_left > 0.0
	banner.modulate.a = clampf(banner_left * 2.5, 0.0, 1.0)
	trophy.visible = trophy_left > 0.0 and not tour.outside
	trophy.modulate.a = clampf(trophy_left, 0.0, 1.0)
	map.visible = tour.outside
	tour.scene.hud.map_panel.visible = not tour.outside
	board.visible = not tour.finale.is_empty()
	ranking.visible = ranking_left > 0.0 and tour.outside and not ranking_key.is_empty()
	if not tour.outside: _gate_hint()
	tip.visible = tip_left > 0.0
	if tour.outside and plate_left <= 0.0: _next_sector()
	plate.visible = plate_left > 0.0 and not plate_key.is_empty() and (tour.outside or plate_time >= 0.0)
	waiting -= dt
	if waiting > 0.0: return
	waiting = 0.1 # Like the race HUD: ten times a second is plenty.
	for part in [plate, board, ranking, map]:
		if part.visible: part.queue_redraw()

func _gate_hint() -> void:
	var ahead: float = tour.metres_to_gate()
	if ahead > 130.0 or tour.scene.player_speed < 0.5: return
	var high: bool = tour.scene.player_lane_offset > tour.EXIT_ABOVE
	if not tour.finale.is_empty() and high: hint(tr("TOUR_GATE_FINALE"))
	else: hint(tr("TOUR_GATE_HIGH") % roundi(ahead) if high else tr("TOUR_GATE_LOW") % roundi(ahead))

func _next_sector() -> void:
	plate_key = ""
	for item in tour.sectors():
		if not tour.decided and item[0] != "crupelandt": continue
		var ahead: float = item[1] - tour.progress
		if ahead > 0.0 and ahead < 260.0:
			plate_key = item[0]
			plate_time = -1.0
			var best: float = tour.records.best(tour.ranking(), plate_key)
			plate_note = tr("TOUR_SECTOR_AHEAD") % (roundi(ahead / 10.0) * 10)
			if best > 0.0: plate_note += "  ·  " + tr("TOUR_BEST") % clock(best)
			plate_left = 0.2
			return

# --- drawing ------------------------------------------------------------------------

func _text(on: Control, at: Vector2, value: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	on.draw_string(MenuStyle.display(), at, value, align, width, size, color)

func _star(on: Control, centre: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 10: points.append(centre + Vector2.from_angle(-PI / 2 + i * PI / 5) * (radius if i % 2 == 0 else radius * 0.42))
	on.draw_colored_polygon(points, color)

func _card(on: Control, box: Rect2, fill: Color, border := MenuStyle.NAVY) -> void:
	var skin := StyleBoxFlat.new()
	skin.bg_color = fill
	skin.border_color = border
	skin.set_border_width_all(3)
	skin.set_corner_radius_all(14)
	skin.shadow_color = MenuStyle.LOGO_BLUE
	skin.shadow_size = 1
	skin.shadow_offset = Vector2(0, 5)
	on.draw_style_box(skin, box)

func _draw_plate() -> void:
	if plate_key.is_empty(): return
	var info: Array = SECTORS[plate_key]
	var size := plate.size
	_card(plate, Rect2(Vector2.ZERO, size - Vector2(0, 6)), LIME, DARK)
	plate.draw_rect(Rect2(14, 12, 84, 74), DARK)
	_text(plate, Vector2(14, 66), info[0], 50, LIME, HORIZONTAL_ALIGNMENT_CENTER, 84)
	_text(plate, Vector2(112, 40), info[1], 28, DARK)
	for i in int(info[2]): _star(plate, Vector2(124 + i * 26, 64), 11, DARK)
	var right := size.x - 18
	if plate_time >= 0.0:
		_text(plate, Vector2(262, 78), clock(plate_time), 34, DARK)
		_text(plate, Vector2(right - 270, 76), plate_note, 23, DARK, HORIZONTAL_ALIGNMENT_RIGHT, 270)
	elif tour.in_sector == plate_key:
		var length: float = tour.sector_length(plate_key)
		var ridden: float = clampf(tour.progress - tour.sector_from, 0.0, length)
		var gap: float = tour.sector_gap()
		_text(plate, Vector2(right - 150, 40), clock(tour.sector_clock), 27, DARK, HORIZONTAL_ALIGNMENT_RIGHT, 150)
		if is_finite(gap) and ridden > 8.0:
			_text(plate, Vector2(right - 240, 75), "%+.1f s" % gap, 27, Color("9d1019") if gap > 0.0 else Color("0c5f2c"), HORIZONTAL_ALIGNMENT_RIGHT, 150)
		var bar := Rect2(266, 56, 138 if is_finite(gap) else right - 266 - 96, 16)
		plate.draw_rect(bar, Color(DARK, 0.25))
		plate.draw_rect(Rect2(bar.position, Vector2(bar.size.x * ridden / length, bar.size.y)), DARK)
		_text(plate, Vector2(right - 90, 73), "%d m" % roundi(length - ridden), 24, DARK, HORIZONTAL_ALIGNMENT_RIGHT, 90)
	else: _text(plate, Vector2(right - 330, 74), plate_note, 24, DARK, HORIZONTAL_ALIGNMENT_RIGHT, 330)

func redraw_map() -> void: map_line.clear()

func _map_point(p: Vector2) -> Vector2:
	# As on the street map: north-west side of the city on the left.
	var turned := Vector2(-p.x * 0.557 + p.y * 0.830, -p.x * 0.830 - p.y * 0.557)
	return turned

func _draw_map() -> void:
	var route: Route = tour.route
	if map_line.is_empty():
		var bounds := Rect2(_map_point(route.roads[0].at(0.0)), Vector2.ZERO)
		var lines := {}
		for road in [Route.CITY, Route.HELL]:
			var line := PackedVector2Array()
			var s := 0.0
			while s <= route.roads[road].length:
				var q := _map_point(route.roads[road].at(s))
				if road == Route.CITY or tour.hell or not tour.decided: bounds = bounds.expand(q)
				line.append(q)
				s += 8.0
			lines[road] = line
		map_line = {"bounds": bounds, "lines": lines}
	var area := Rect2(Vector2(24, 50), map.size - Vector2(48, 78))
	var bounds: Rect2 = map_line.bounds
	var scale_by := minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y)
	var place := func(q: Vector2) -> Vector2: return area.get_center() + (q - bounds.get_center()) * scale_by
	_card(map, Rect2(Vector2.ZERO, map.size - Vector2(0, 8)), Color(MenuStyle.NAVY, 0.86))
	var total: float = route.total(tour.hell)
	_text(map, Vector2(18, 34), "ROUBAIX", 24, Color.WHITE)
	_text(map, Vector2(map.size.x - 218, 34), "%.1f km" % (maxf(0.0, total - tour.progress) / 1000.0), 24, MenuStyle.TRACK_GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	for road in [Route.HELL, Route.CITY]:
		if road == Route.HELL and tour.decided and not tour.hell: continue
		var line := PackedVector2Array()
		for q in map_line.lines[road]: line.append(place.call(q))
		map.draw_polyline(line, Color("9db4cc") if road == Route.HELL and not tour.hell else Color.WHITE, 5.0, true)
	for span in [[Route.CITY, route.strip], [Route.HELL, route.arbre], [Route.HELL, route.arenberg]]:
		if span[0] == Route.HELL and tour.decided and not tour.hell: continue
		var line := PackedVector2Array()
		var s: float = span[1].x
		while s <= span[1].y:
			line.append(place.call(_map_point(route.roads[span[0]].at(s))))
			s += 6.0
		map.draw_polyline(line, LIME, 7.0, true)
	# The track itself.
	var oval := PackedVector2Array()
	for i in 41:
		var a := TAU * i / 40.0
		oval.append(place.call(_map_point(Vector2(cos(a) * 100.0, -58.0 + sin(a) * 56.0))))
	map.draw_colored_polygon(oval.slice(0, 40), MenuStyle.TRACK_GOLD)
	map.draw_polyline(oval, MenuStyle.NAVY, 2.0, true)
	for rider in tour.convoy.rivals:
		if rider.away: continue
		_map_dot(place, rider.progress, Color("ef8a2f"), 5.0)
	_map_dot(place, tour.progress, Color("ffdc46"), 8.0)
	if tour.bidons > 0: _text(map, Vector2(map.size.x - 168, map.size.y - 24), "%d× bidon" % tour.bidons, 20, MenuStyle.SKY, HORIZONTAL_ALIGNMENT_RIGHT, 150)

func _map_dot(place: Callable, at: float, color: Color, radius: float) -> void:
	var here: Dictionary = tour.route.locate(clampf(at, 0.0, tour.route.total(tour.hell)), tour.hell)
	var p: Vector2 = place.call(_map_point(tour.route.roads[here.road].at(here.s)))
	map.draw_circle(p, radius + 2.5, MenuStyle.NAVY)
	map.draw_circle(p, radius, color)

## Five fastest rides on the sector just finished, with today's among them.
func _draw_ranking() -> void:
	var list: Array = tour.records.times(tour.ranking(), ranking_key)
	_card(ranking, Rect2(Vector2.ZERO, ranking.size - Vector2(0, 8)), Color(MenuStyle.NAVY, 0.90), LIME)
	_text(ranking, Vector2(18, 35), SECTORS[ranking_key][1], 19, LIME, HORIZONTAL_ALIGNMENT_LEFT, 330)
	var shown := []
	for i in mini(5, list.size()): shown.append(i)
	if ranking_place > 5: shown[-1] = ranking_place - 1
	for i in shown.size():
		var entry: Dictionary = list[shown[i]]
		var y := 74.0 + i * 37.0
		var mine: bool = shown[i] == ranking_place - 1
		if mine: ranking.draw_rect(Rect2(10, y - 27, ranking.size.x - 20, 35), Color(LIME, 0.24))
		var color := Color("ffdc46") if mine else Color.WHITE
		_text(ranking, Vector2(14, y), "%d" % (shown[i] + 1), 25, color, HORIZONTAL_ALIGNMENT_RIGHT, 34)
		_text(ranking, Vector2(62, y), clock(float(entry.seconds)), 25, color)
		_text(ranking, Vector2(162, y), "%.0f W" % float(entry.get("watts", 0)), 21, color, HORIZONTAL_ALIGNMENT_RIGHT, 78)
		_text(ranking, Vector2(248, y), Records.date(entry), 18, Color(color, 0.8), HORIZONTAL_ALIGNMENT_RIGHT, 96)

## Subtitle bar in the house style of EuroMax Cycling: straight cuts, red block, yellow star.
func _draw_voice() -> void:
	var size := voice.size
	var cut := 18.0
	var slab := func(x0: float, x1: float, color: Color, lift := Vector2.ZERO) -> void:
		voice.draw_colored_polygon(PackedVector2Array([Vector2(x0 + cut, 0) + lift, Vector2(x1 + cut, 0) + lift, Vector2(x1 - cut + cut, size.y) + lift - Vector2(cut, 0), Vector2(x0, size.y) + lift]), color)
	slab.call(0.0, size.x - cut, EuroMax.SHADOW, Vector2(0, 6))
	slab.call(0.0, size.x - cut, EuroMax.NAVY)
	slab.call(0.0, 176.0, EuroMax.RED)
	voice.draw_string(EuroMax.font("xb"), Vector2(26, 34), "EUROMAX", HORIZONTAL_ALIGNMENT_LEFT, 150, 25, Color.WHITE)
	voice.draw_string(EuroMax.font("xb"), Vector2(18, 58), "CYCLING LIVE", HORIZONTAL_ALIGNMENT_LEFT, 150, 16, EuroMax.YELLOW)
	var font: Font = EuroMax.font("sb")
	var type := 25
	while type > 15 and font.get_string_size(voice_text, HORIZONTAL_ALIGNMENT_LEFT, -1, type).x > size.x - 250.0: type -= 1
	voice.draw_string(font, Vector2(212, size.y * 0.5 + type * 0.36), voice_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 240.0, type, Color.WHITE)

func _draw_board() -> void:
	if tour.finale.is_empty(): return
	_card(board, Rect2(Vector2.ZERO, board.size - Vector2(0, 8)), Color(MenuStyle.NAVY, 0.86))
	_text(board, Vector2(18, 36), tr("TOUR_FINISH_IN") % maxi(0, roundi(tour.finale.finish - tour.scene.distance)), 24, MenuStyle.TRACK_GOLD)
	var rows: Array = tour.standings()
	for i in rows.size():
		var y := 72.0 + i * 33.0
		var color := Color("ffdc46") if rows[i].player else Color.WHITE
		_text(board, Vector2(18, y), "%d" % (i + 1), 25, color)
		_text(board, Vector2(54, y), String(rows[i].name).to_upper(), 25, color, HORIZONTAL_ALIGNMENT_LEFT, 190)
		if i > 0: _text(board, Vector2(board.size.x - 118, y), "+%d m" % roundi(rows[0].progress - rows[i].progress), 22, color, HORIZONTAL_ALIGNMENT_RIGHT, 100)

## The prize of Paris-Roubaix: a sett on a plinth.
func _draw_trophy() -> void:
	var size := trophy.size
	_card(trophy, Rect2(Vector2.ZERO, size - Vector2(0, 8)), Color(MenuStyle.NAVY, 0.93), LIME if trophy_rank == 1 else MenuStyle.SKY)
	var c := Vector2(size.x * 0.5, 128)
	var stone := [Color("c9c4b8"), Color("a29c90"), Color("827c72")] if trophy_rank == 1 else [Color("8d99a8"), Color("748190"), Color("5d6977")]
	trophy.draw_colored_polygon(PackedVector2Array([c + Vector2(-74, -34), c + Vector2(-8, -72), c + Vector2(76, -50), c + Vector2(14, -10)]), stone[0])
	trophy.draw_colored_polygon(PackedVector2Array([c + Vector2(-74, -34), c + Vector2(14, -10), c + Vector2(8, 62), c + Vector2(-66, 34)]), stone[1])
	trophy.draw_colored_polygon(PackedVector2Array([c + Vector2(14, -10), c + Vector2(76, -50), c + Vector2(70, 20), c + Vector2(8, 62)]), stone[2])
	var r := RandomNumberGenerator.new()
	r.seed = 1896
	for i in 34:
		var p := c + Vector2(r.randf_range(-56, 2), r.randf_range(-16, 34))
		trophy.draw_circle(p, r.randf_range(1.0, 2.4), Color(stone[r.randi_range(0, 2)], 0.8))
	trophy.draw_colored_polygon(PackedVector2Array([c + Vector2(-60, 58), c + Vector2(60, 58), c + Vector2(76, 92), c + Vector2(-76, 92)]), Color("3a2a1e"))
	trophy.draw_rect(Rect2(c + Vector2(-34, 66), Vector2(68, 18)), Color("d9b75a"))
	_text(trophy, Vector2(0, 278), trophy_lines[0], 44, LIME if trophy_rank == 1 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(trophy, Vector2(20, 318), trophy_lines[1], 23, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x - 40)
	_text(trophy, Vector2(0, 360), trophy_lines[2], 26, MenuStyle.TRACK_GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
