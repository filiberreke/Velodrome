extends Control
## Extra HUD for the ride through Roubaix: sector plate, street map, short messages,
## the final lap and a half, and the cobblestone for the winner.
const MenuStyle := preload("res://menu_theme.gd")
const Route := preload("res://venues/roubaix/tour/tour_route.gd")
const Path := preload("res://venues/roubaix/tour/tour_path.gd")
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
const EuroMax := preload("res://euromax/euromax_style.gd")
const LIME := Color("cedc28")
const DARK := Color("18191b")
const SECTORS := {"crupelandt": ["1", "ESPACE CHARLES CRUPELANDT", 1], "arbre": ["4", "CARREFOUR DE L'ARBRE", 5], "arenberg": ["19", "TROUÉE D'ARENBERG", 5],
	"kwaremont": ["11%", "OUDE KWAREMONT", 4], "paterberg": ["20%", "PATERBERG", 5], "koppenberg": ["22%", "KOPPENBERG", 5], "nokere": ["7%", "NOKEREBERG", 2], "tiegem": ["9%", "TIEGEMBERG", 2],
	"redoute": ["19%", "CÔTE DE LA REDOUTE", 5], "rosier": ["9%", "COL DU ROSIER", 4], "rosier_top": ["9%", "COL DU ROSIER · 300 M", 3], "stockeu": ["18%", "CÔTE DE STOCKEU", 5], "faucons": ["12%", "ROCHE-AUX-FAUCONS", 4], "ambleve": ["0%", "L'AMBLÈVE", 1],
	"juni": ["17", "STRASSE DES 17. JUNI", 2], "allee": ["B1", "KARL-MARX-ALLEE", 2], "charlie": ["C", "CHECKPOINT CHARLIE", 1]}
const LEGS := {"hell": "TOUR_LONG", "city": "TOUR_SHORT", "gent": "TOUR_LEG_GENT_NAME", "home": "TOUR_LEG_HOME_NAME", "ardennes": "TOUR_LEG_ARDENNES_NAME", "luik": "TOUR_LEG_LUIK_NAME", "doyenne": "TOUR_LEG_DOYENNE_NAME", "valley": "TOUR_LEG_VALLEY_NAME", "flat": "TOUR_LEG_FLAT_NAME", "hills": "TOUR_LEG_HILLS_NAME", "berlin": "TOUR_LEG_BERLIN_NAME", "velodrom": "TOUR_LEG_VELODROM_NAME", "heimweg": "TOUR_LEG_HEIMWEG_NAME", "kiez": "TOUR_LEG_KIEZ_NAME", "grand": "TOUR_LEG_GRAND_NAME", "retour": "TOUR_LEG_RETOUR_NAME", "weerom": "TOUR_LEG_WEEROM_NAME", "ronde": "TOUR_LEG_RONDE_NAME"}
const CARD_H := 340.0 ## Of the map, or of the heights of the road ...
const PLAN_H := 176.0 ## ... with the same road from above below them.
const GOLD := Color("face16") ## The climbs of Flanders and the Ardennes.
var tour: Node
var map: Control
var map_line := {}
var plans := {} ## Place -> its roads seen from above.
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
var prize := "stone" ## Or "boar" (Villers Pratte), or "bun" (Berlin).
var trophy_lines: Array[String] = []
var waiting := 0.0
var curtain_level := 0.0 ## 1 = black: a stadium can be swapped without anyone noticing.
var curtain_aim := 0.0
var shade: ColorRect
var shade_text: Label
var shade_track: Control ## The rider lapping the wordmark, as on every loading screen.
var secret := 0.0 ## Progress of the button that opens the tunnel in Ghent.
var dial: Control
var glances := {} ## Side -> marker: there is something to see over there.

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
	dial = _canvas(Control.PRESET_CENTER, Rect2(-90, 40, 180, 180), _draw_dial)
	for side in [-1, 1]:
		glances[side] = _canvas(Control.PRESET_CENTER_LEFT if side < 0 else Control.PRESET_CENTER_RIGHT, Rect2(412 if side < 0 else -582, -120, 170, 92), _draw_glance.bind(side))
		glances[side].hide()
	shade = ColorRect.new()
	shade.color = Color("07090d")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade_text = _line(Control.PRESET_CENTER, -60, 64, 0)
	shade_track = preload("res://loading_track.gd").new()
	add_child(shade_track)
	shade_track.scale = Vector2.ONE * 1.5
	shade_track.set_anchors_preset(Control.PRESET_CENTER)
	shade_track.position = size * 0.5 + Vector2(-shade_track.custom_minimum_size.x * 0.75, 50.0)
	for part in [plate, board, ranking, trophy, voice, banner, tip, map, dial, shade, shade_text, shade_track]: part.hide()

func curtain(value: String, aim: float, at_once := false) -> void:
	if not value.is_empty(): shade_text.text = value
	curtain_aim = aim
	if at_once: curtain_level = aim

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

func result(rank: int, seconds: float, leg: String, sectors_won := "") -> void:
	trophy_rank = rank
	trophy_left = 9.0
	var town: String = {"gent": "_GENT", "doyenne": "_GENT", "valley": "_GENT", "ardennes": "_VILLERS", "luik": "_VILLERS", "flat": "_VILLERS", "hills": "_VILLERS", "berlin": "_VILLERS", "heimweg": "_VILLERS", "velodrom": "_BERLIN", "kiez": "_BERLIN", "ronde": "_GENT", "grand": "_VILLERS", "weerom": "_VILLERS" if tour.place == "velodrome" else ""}.get(leg, "")
	prize = {"_VILLERS": "boar", "_BERLIN": "bun"}.get(town, "stone")
	trophy_lines = [tr("TOUR_WON" + town) if rank == 1 else tr("TOUR_PLACE" + town) % rank,
		tr("TOUR_WON_BANNER" if town.is_empty() else "TOUR_WON%s_LINE" % town) if rank == 1 else tr("TOUR_NOT_WON" + town), "%s · %s" % [tr(LEGS[leg]), clock(seconds)]]
	if not sectors_won.is_empty(): trophy_lines.append(tr("TOUR_DUEL_TOTAL") % sectors_won)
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
	curtain_level = move_toward(curtain_level, curtain_aim, dt * 2.6)
	for part in [shade, shade_text, shade_track]:
		part.visible = curtain_level > 0.0 and (part != shade_track or tour.passage.lapping)
		part.modulate.a = curtain_level
	dial.visible = secret > 0.0
	if dial.visible: dial.queue_redraw()
	voice.visible = voice_left > 0.0
	voice.modulate.a = clampf(voice_left * 3.0, 0.0, 1.0)
	# Above the graph, once that is back on screen.
	voice.offset_top = -172.0 if tour.outside else -392.0
	voice.offset_bottom = voice.offset_top + 72.0
	banner.visible = banner_left > 0.0
	banner.modulate.a = clampf(banner_left * 2.5, 0.0, 1.0)
	trophy.visible = trophy_left > 0.0 and not tour.outside
	trophy.modulate.a = clampf(trophy_left, 0.0, 1.0)
	map.visible = tour.outside and not tour.indoors()
	map.offset_bottom = map.offset_top + CARD_H + (PLAN_H if tour.place in ["flanders", "ardennes"] else 0.0)
	for side in glances:
		var on: bool = tour.glance(side)
		if on and not glances[side].visible: glances[side].queue_redraw()
		glances[side].visible = on
		glances[side].modulate.a = 0.80 + 0.20 * sin(Time.get_ticks_msec() * 0.006)
	tour.scene.hud.map_panel.visible = not tour.outside
	board.visible = not tour.finale.is_empty()
	ranking.visible = ranking_left > 0.0 and tour.outside and not ranking_key.is_empty()
	if not tour.outside: _gate_hint()
	tip.visible = tip_left > 0.0
	# The plate of a climb stays for as long as you ride it. Whoever stops halfway leaves it behind.
	if plate_left == INF and tour.in_sector != plate_key: plate_left = 0.0
	if tour.outside and plate_left <= 0.0: _next_sector()
	plate.visible = plate_left > 0.0 and not plate_key.is_empty() and (tour.outside or plate_time >= 0.0)
	waiting -= dt
	if waiting > 0.0: return
	waiting = 0.1 # Like the race HUD: ten times a second is plenty.
	for part in [plate, board, ranking, map]:
		if part.visible: part.queue_redraw()

func _gate_hint() -> void:
	var ahead: float = tour.metres_to_gate()
	if tour.indoors():
		if tour.tunnel.open and tour.wants_in and ahead < 170.0: hint(tr("TOUR_TUNNEL_YES") % roundi(ahead))
		elif tour.tunnel.open and ahead < 80.0 and tour.finale.is_empty(): hint(tr("TOUR_TUNNEL_NO") % roundi(ahead))
		return
	# A secret stays a secret: only who already rides high hears of it, in the last seconds.
	if tour.scene.player_lane_offset <= tour.EXIT_ABOVE or ahead > maxf(6.0, tour.scene.player_speed) * 3.5: return
	hint(tr("TOUR_GATE_HIGH") if tour.finale.is_empty() else tr("TOUR_GATE_FINALE"))

func _next_sector() -> void:
	plate_key = ""
	for item in tour.sectors():
		if not tour.decided and item[0] in ["arbre", "arenberg"]: continue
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
	var paint: Color = LIME if tour.place == "roubaix" else GOLD
	_card(plate, Rect2(Vector2.ZERO, size - Vector2(0, 6)), paint, DARK)
	plate.draw_rect(Rect2(14, 12, 84, 74), DARK)
	_text(plate, Vector2(14, 66 if info[0].length() < 3 else 60), info[0], 50 if info[0].length() < 3 else 33, paint, HORIZONTAL_ALIGNMENT_CENTER, 84)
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
	if tour.place == "berlin_city":
		_draw_berlin()
		return
	if tour.place != "roubaix":
		if tour.open_land(): _draw_profile()
		return
	var route: Route = tour.route
	if map_line.is_empty():
		var bounds := Rect2(_map_point(route.roads[0].at(0.0)), Vector2.ZERO)
		var lines := {}
		for road in [Route.CITY, Route.HELL, Route.TO_GENT, Route.FROM_GENT]:
			var line := PackedVector2Array()
			var s := 0.0
			while s <= route.roads[road].length:
				var q := _map_point(route.roads[road].at(s))
				if road == Route.CITY or tour.hell or (road == Route.HELL and _open_choice(Route.HELL)): bounds = bounds.expand(q)
				line.append(q)
				s += 8.0
			lines[road] = line
		map_line = {"bounds": bounds, "lines": lines}
	var area := Rect2(Vector2(24, 50), map.size - Vector2(48, 78))
	var bounds: Rect2 = map_line.bounds
	var scale_by := minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y)
	var place := func(q: Vector2) -> Vector2: return area.get_center() + (q - bounds.get_center()) * scale_by
	_card(map, Rect2(Vector2.ZERO, map.size - Vector2(0, 8)), Color(MenuStyle.NAVY, 0.86))
	var total: float = route.total(tour.way)
	_text(map, Vector2(18, 34), "ROUBAIX", 24, Color.WHITE)
	_text(map, Vector2(map.size.x - 218, 34), "%.1f km" % (maxf(0.0, total - tour.progress) / 1000.0), 24, MenuStyle.TRACK_GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	for road in [Route.HELL, Route.TO_GENT, Route.FROM_GENT, Route.CITY]:
		if road != Route.CITY and not _on_way(road) and not _open_choice(road): continue
		var line := PackedVector2Array()
		for q in map_line.lines[road]: line.append(place.call(q))
		map.draw_polyline(line, Color("9db4cc") if not _on_way(road) else Color.WHITE, 5.0, true)
	for span in [[Route.CITY, route.strip], [Route.HELL, route.arbre], [Route.HELL, route.arenberg]]:
		if span[0] == Route.HELL and not tour.hell and not _open_choice(Route.HELL): continue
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
	_me(func(at: float) -> Vector2: return _map_spot(place, at))
	if tour.way == Route.WAY_GENT: _text(map, Vector2(18, 60), "→ GENT", 22, GOLD)
	if tour.bidons > 0: _text(map, Vector2(map.size.x - 168, map.size.y - 24), "%d× bidon" % tour.bidons, 20, MenuStyle.SKY, HORIZONTAL_ALIGNMENT_RIGHT, 150)

func _on_way(road: int) -> bool:
	for part in tour.route.ways[tour.way]:
		if part[0] == road: return true
	return false

## An eye that looks to the side, and the button to do the same.
func _draw_glance(side: int) -> void:
	var node: Control = glances[side]
	_card(node, Rect2(Vector2.ZERO, node.size), Color(MenuStyle.NAVY, 0.86))
	var c := Vector2(108 if side < 0 else 62, 46)
	var lid := PackedVector2Array()
	for i in 21: lid.append(c + Vector2(lerpf(-32, 32, i / 20.0), -20.0 * sin(PI * i / 20.0)))
	for i in 19: lid.append(c + Vector2(lerpf(32, -32, (i + 1) / 20.0), 20.0 * sin(PI * (i + 1) / 20.0)))
	node.draw_colored_polygon(lid, Color.WHITE)
	node.draw_circle(c + Vector2(side * 11, 0), 13.0, MenuStyle.SKY)
	node.draw_circle(c + Vector2(side * 13, 0), 6.5, DARK)
	var x := 42.0 if side < 0 else 128.0
	node.draw_colored_polygon(PackedVector2Array([Vector2(x + side * 26, 30), Vector2(x + side * 8, 16), Vector2(x + side * 8, 44)]), GOLD)
	_text(node, Vector2(x - 30, 76), tour.look_button(side), 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 60)

## Roads that can still be chosen are drawn in grey.
func _open_choice(road: int) -> bool:
	for i in range(tour.forks_passed, tour.route.forks.size()):
		var fork: Dictionary = tour.route.forks[i]
		if fork.way != tour.way: continue
		for part in tour.route.ways[fork.to]:
			if part[0] == road: return true
	return false

## Berlin is nearly flat: a street map, north at the top, with the timed streets in gold. The slope is there
## for the Oberbaumbrücke and Prenzlauer Berg.
func _draw_berlin() -> void:
	var route: Path = tour.route
	if map_line.is_empty():
		var bounds := Rect2(route.roads[1].at(0.0), Vector2.ZERO)
		var lines := []
		for road in 5:
			var line := PackedVector2Array()
			var s := 0.0
			while s <= route.roads[road].length:
				line.append(route.roads[road].at(s))
				bounds = bounds.expand(line[-1])
				s += 8.0
			lines.append(line)
		map_line = {"bounds": bounds, "lines": lines}
	var area := Rect2(Vector2(24, 96), map.size - Vector2(48, 168))
	var bounds: Rect2 = map_line.bounds
	var scale_by := minf(area.size.x / bounds.size.x, area.size.y / bounds.size.y)
	var place := func(q: Vector2) -> Vector2: return area.get_center() + (q - bounds.get_center()) * scale_by
	var home: bool = tour.way in [1, 4]
	var goal := "VILLERS PRATTE" if home else "VELODROM" if tour.way == 2 else ""
	var left: float = route.total(tour.way) - tour.progress if not goal.is_empty() else fposmod(route.lap_start(tour.way) + route.round_m + route.line_s - tour.progress, route.round_m)
	_card(map, Rect2(Vector2.ZERO, map.size - Vector2(0, 8)), Color(MenuStyle.NAVY, 0.86))
	_text(map, Vector2(18, 34), tr("TOUR_MAP_TO") % goal if not goal.is_empty() else "BERLIN  ·  " + tr("TOUR_ROUND") % (tour.laps + 1), 22, Color.WHITE)
	_text(map, Vector2(18, 64), "%.1f km" % (left / 1000.0), 24, MenuStyle.TRACK_GOLD)
	_draw_slope(Vector2(map.size.x - 218, 80), HORIZONTAL_ALIGNMENT_RIGHT, 200.0)
	for road in [0, 2, 3, 4, 1]:
		var line := PackedVector2Array()
		for q in map_line.lines[road]: line.append(place.call(q))
		map.draw_polyline(line, Color.WHITE if road == 1 or road == 2 and home or road == 3 and tour.way == 2 else Color("9db4cc"), 5.0, true)
	for item in route.sectors:
		var line := PackedVector2Array()
		var s: float = item.from
		while s <= item.to:
			line.append(place.call(route.roads[1].at(s)))
			s += 8.0
		map.draw_polyline(line, GOLD, 7.0, true)
	# What everybody comes for: the column, the gate, the tower and the hall.
	for item in [[route.STERN, Color("f2c552"), 5.0], [Vector2.ZERO, Color("e8d7a8"), 6.0], [route.TOWER, Color("d9e2ea"), 6.0]]:
		map.draw_circle(place.call(item[0]), item[2] + 2.0, MenuStyle.NAVY)
		map.draw_circle(place.call(item[0]), item[2], item[1])
	map.draw_circle(place.call(route.HALL), route.HALL_R * scale_by, MenuStyle.TRACK_GOLD)
	for rider in tour.convoy.rivals:
		if not rider.away: _city_dot(place, rider.progress, Color("ef8a2f"), 5.0)
	_me(func(at: float) -> Vector2: return _city_point(place, at))
	var next: Array = []
	for item in tour.sectors():
		if item[2] > tour.progress:
			next = item
			break
	if not next.is_empty():
		var ahead: float = next[1] - tour.progress
		_text(map, Vector2(18, map.size.y - 22), "%s  ·  %s" % [SECTORS[next[0]][1], tr("TOUR_SECTOR_AHEAD") % roundi(ahead) if ahead > 0.0 else tr("TOUR_SECTOR_LEFT") % roundi(next[2] - tour.progress)], 17, MenuStyle.SKY if ahead > 0.0 else GOLD, HORIZONTAL_ALIGNMENT_LEFT, map.size.x - 30.0)
	if tour.bidons > 0: _text(map, Vector2(18, 88), "%d× bidon" % tour.bidons, 18, MenuStyle.SKY)

## You on a street map: a red arrow with a white edge in the direction you ride, and a ring that keeps widening.
func _me(spot: Callable) -> void:
	var p: Vector2 = spot.call(tour.progress)
	var along: Vector2 = spot.call(tour.progress + 15.0) - spot.call(maxf(0.0, tour.progress - 15.0))
	var ahead := along.normalized() if along.length() > 0.1 else Vector2.UP
	var wave := fposmod(Time.get_ticks_msec() * 0.001, 1.5) / 1.5
	map.draw_arc(p, lerpf(12.0, 30.0, wave), 0.0, TAU, 40, Color(1, 1, 1, 0.85 * (1.0 - wave)), 3.0, true)
	for layer in [[MenuStyle.NAVY, 10.0], [Color.WHITE, 5.5], [Color("f0283c"), 0.0]]:
		var shape := PackedVector2Array()
		for corner in [Vector2(17, 0), Vector2(-11, 11), Vector2(-5, 0), Vector2(-11, -11)]: shape.append(p + corner.rotated(ahead.angle()))
		if layer[1] > 0.0:
			shape.append(shape[0])
			shape.append(shape[1]) # Once around and on, or the nose stays open.
			map.draw_polyline(shape, layer[0], layer[1], true)
		else: map.draw_colored_polygon(shape, layer[0])

func _city_point(place: Callable, at: float) -> Vector2:
	var here: Dictionary = tour.route.locate(clampf(at, 0.0, tour.route.total(tour.way)), tour.way)
	return place.call(tour.route.roads[here.road].at(here.s))

func _city_dot(place: Callable, at: float, color: Color, radius: float) -> void:
	var p := _city_point(place, at)
	map.draw_circle(p, radius + 2.5, MenuStyle.NAVY)
	map.draw_circle(p, radius, color)

## Slope under the wheels, in figures.
func _draw_slope(at: Vector2, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var climb: float = tour.climb
	var color := Color.WHITE if climb < 3.0 else GOLD.lerp(Color("ff5a4a"), smoothstep(8.0, 18.0, climb))
	_text(map, at, "%+.1f %%" % climb if absf(climb) > 0.25 else "0 %", 44, color, align, width)

## Heights of the road instead of a map: what matters here is what goes up.
func _draw_profile() -> void:
	var route: Path = tour.route
	var lap: bool = tour.place == "ardennes" and tour.way in [4, 6] # Around and around: up to the sign before the gate.
	var length: float = route.progress_of(4, route.gate_s, tour.way) if lap else route.total(tour.way)
	var level := func(s: float) -> float:
		var spot: Dictionary = route.locate(clampf(s, 0.0, length - 0.01), tour.way)
		return route.roads[spot.road].y(spot.s)
	var town: String = [tr("TOUR_TOWN_GENT"), "ROUBAIX", "VILLERS PRATTE", tr("TOUR_TOWN_CENTRUM"), tr("TOUR_TOWN_AGAIN"), "", "", "ROUBAIX"][tour.way] if tour.place == "flanders" else (tr("TOUR_TOWN_GENT") if tour.way in [1, 3] else "BERLIN" if tour.way == 8 else "VILLERS PRATTE")
	var goal: String = tr("TOUR_ROUND") % (tour.laps + 1) if town == "VILLERS PRATTE" and (tour.laps > 0 or lap) else tr("TOUR_MAP_TO") % town
	var ahead_m := maxf(0.0, length - tour.progress + (route.lap(tour.way) if lap and tour.progress > length else 0.0))
	if tour.place == "flanders":
		if tour.way == 2: ahead_m += 5344.0 # And then the Ardennes.
		elif tour.way == 3: ahead_m = maxf(0.0, route.forks[1].s - tour.progress) # As far as the signpost.
		if tour.laps > 0 and tour.way in [0, 3, 4]: goal = tr("TOUR_ROUND") % (tour.laps + 1)
	_card(map, Rect2(Vector2.ZERO, map.size - Vector2(0, 8)), Color(MenuStyle.NAVY, 0.86))
	_text(map, Vector2(18, 34), goal, 22, Color.WHITE)
	_text(map, Vector2(map.size.x - 218, 34), "%.1f km" % (ahead_m / 1000.0), 24, MenuStyle.TRACK_GOLD, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	var area := Rect2(18, 128, map.size.x - 36, CARD_H - 176)
	if map_line.is_empty():
		var low := INF
		var high := -INF
		for i in 200:
			var value: float = level.call(length * i / 199.0)
			low = minf(low, value)
			high = maxf(high, value)
		map_line = {"low": low - 4.0, "high": maxf(high, low + 45.0)}
	var place := func(s: float) -> Vector2:
		return Vector2(area.position.x + area.size.x * clampf(s / length, 0.0, 1.0), area.end.y - area.size.y * (level.call(s) - map_line.low) / (map_line.high - map_line.low))
	var steps := 110
	for i in steps:
		var s0 := length * i / steps
		var s1 := length * (i + 1) / steps
		var a: Vector2 = place.call(s0)
		var b: Vector2 = place.call(s1)
		var steep: float = (level.call(s1) - level.call(s0)) / (s1 - s0) * 100.0
		var color := Color("5f7fb0")
		if steep > 3.5: color = GOLD.lerp(Color("d6202c"), smoothstep(5.0, 17.0, steep))
		if s1 < tour.progress: color = color.darkened(0.45)
		map.draw_colored_polygon(PackedVector2Array([a, b, Vector2(b.x, area.end.y + 6), Vector2(a.x, area.end.y + 6)]), color)
		map.draw_line(a, b, Color.WHITE, 2.5, true)
	for rider in tour.convoy.rivals:
		if rider.away or rider.progress > length: continue
		map.draw_circle(place.call(rider.progress), 5.0, Color("ef8a2f"))
	var here: Vector2 = place.call(tour.progress)
	map.draw_line(here, Vector2(here.x, area.end.y + 6), Color("ffdc46"), 2.0)
	map.draw_circle(here, 9.5, MenuStyle.NAVY)
	map.draw_circle(here, 7.0, Color("ffdc46"))
	_draw_slope(Vector2(18, 88))
	_text(map, Vector2(map.size.x - 178, 84), "↑ %d m" % roundi(tour.climbed), 24, MenuStyle.SKY, HORIZONTAL_ALIGNMENT_RIGHT, 160)
	var next: Array = []
	for item in tour.sectors():
		if item[2] > tour.progress:
			next = item
			break
	if not next.is_empty():
		# The graph is the whole road ahead. What comes next is marked on it and announced quietly;
		# only the climb you are on is written in gold.
		var ahead: float = next[1] - tour.progress
		var paint: Color = MenuStyle.SKY if ahead > 0.0 else GOLD
		var peak := INF
		for i in 9: peak = minf(peak, place.call(lerpf(next[1], next[2], i / 8.0)).y)
		var mark := Vector2(place.call((next[1] + next[2]) * 0.5).x, peak - 8.0)
		map.draw_colored_polygon(PackedVector2Array([mark, mark + Vector2(-8, -12), mark + Vector2(8, -12)]), paint)
		_text(map, Vector2(18, CARD_H - 22), "%s  ·  %s" % [SECTORS[next[0]][1], tr("TOUR_SECTOR_AHEAD") % roundi(ahead) if ahead > 0.0 else tr("TOUR_SECTOR_LEFT") % roundi(next[2] - tour.progress)], 17, paint, HORIZONTAL_ALIGNMENT_LEFT, map.size.x - 30.0)
	if tour.bidons > 0: _text(map, Vector2(map.size.x - 168, 110), "%d× bidon" % tour.bidons, 18, MenuStyle.SKY, HORIZONTAL_ALIGNMENT_RIGHT, 150)
	_draw_plan(Rect2(16, CARD_H - 4, map.size.x - 32, PLAN_H - 18))

## The same road from above, with everybody on it: where are you? Turned so that it fills the card.
func _draw_plan(area: Rect2) -> void:
	var route: Path = tour.route
	if not plans.has(tour.place): plans[tour.place] = _survey(route, [0, 1, 4, 3, 7] if tour.place == "flanders" else [0, 1, 2, 3, 4, 5, 9])
	var plan: Dictionary = plans[tour.place]
	map.draw_line(area.position, Vector2(area.end.x, area.position.y), Color(1, 1, 1, 0.25), 2.0)
	area = area.grow_individual(-10, -14, -10, -6)
	var by := minf(area.size.x / plan.bounds.size.x, area.size.y / plan.bounds.size.y)
	var place := func(p: Vector2) -> Vector2: return area.get_center() + (p.rotated(plan.turn) - plan.bounds.get_center()) * by
	var draw_road := func(road: int, from: float, to: float, color: Color, wide: float) -> void:
		var line := PackedVector2Array()
		var count := maxi(2, ceili((to - from) / 30.0))
		for i in count + 1: line.append(place.call(route.roads[road].at(lerpf(from, to, float(i) / count))))
		map.draw_polyline(line, color, wide, true)
	for road in plan.roads: draw_road.call(road, 0.0, route.roads[road].length, Color("6f8bab"), 3.0)
	for part in route.ways[tour.way]: draw_road.call(part[0], part[1], part[2], Color.WHITE, 4.0)
	for item in route.sectors: if item.road in plan.roads: draw_road.call(item.road, item.from, item.to, GOLD, 5.0)
	var town: Vector2 = place.call(route.roads[1].at(0.0)) # Where the way back begins: the stadium.
	map.draw_circle(town, 7.0, MenuStyle.NAVY)
	map.draw_circle(town, 5.0, MenuStyle.TRACK_GOLD)
	for rider in tour.convoy.rivals: if not rider.away: _city_dot(place, rider.progress, Color("ef8a2f"), 3.5)
	_me(func(at: float) -> Vector2: return _city_point(place, at))

func _survey(route: Path, roads: Array) -> Dictionary:
	var points := PackedVector2Array()
	for road in roads:
		for i in int(route.roads[road].length / 60.0) + 1: points.append(route.roads[road].at(i * 60.0))
	var best := {"fit": 0.0}
	for i in 12:
		var turn := deg_to_rad(i * 15.0 - 90.0)
		var bounds := Rect2(points[0].rotated(turn), Vector2.ZERO)
		for p in points: bounds = bounds.expand(p.rotated(turn))
		var fit := minf(316.0 / bounds.size.x, 138.0 / bounds.size.y)
		if fit > best.fit: best = {"fit": fit, "turn": turn, "bounds": bounds, "roads": roads}
	return best

func _draw_dial() -> void:
	var c := dial.size * 0.5
	dial.draw_circle(c, 66.0, Color(MenuStyle.NAVY, 0.82))
	dial.draw_arc(c, 54.0, -PI * 0.5, -PI * 0.5 + TAU * secret, 48, GOLD, 13.0, true)
	_text(dial, c + Vector2(-60, 17), "%d" % ceili(2.0 * (1.0 - secret)) if secret < 1.0 else "!", 50, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 120)

func _map_spot(place: Callable, at: float) -> Vector2:
	var here: Dictionary = tour.route.locate(clampf(at, 0.0, tour.route.total(tour.way)), tour.way)
	return place.call(_map_point(tour.route.roads[here.road].at(here.s)))

func _map_dot(place: Callable, at: float, color: Color, radius: float) -> void:
	var p := _map_spot(place, at)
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
	while type > 13 and font.get_string_size(voice_text, HORIZONTAL_ALIGNMENT_LEFT, -1, type).x > size.x - 250.0: type -= 1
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
	draw_prize(prize, trophy, c, trophy_rank == 1)
	_trophy_text()

static func draw_prize(kind: String, on: Control, c: Vector2, won := true) -> void:
	match kind:
		"boar": draw_boar(on, c, won)
		"bun": draw_bun(on, c, won)
		_: draw_stone(on, c, won)

## The prize of Berlin: a golden Berliner bol, which over there is called something else.
static func draw_bun(on: Control, c: Vector2, won := true) -> void:
	var gold := [Color("f4c14a"), Color("d08a22"), Color("9a5c12"), Color("fbe6b0")] if won else [Color("a9b3bf"), Color("8793a1"), Color("5d6977"), Color("cfd6de")]
	var shape := func(centre: Vector2, wide: float, tall: float, color: Color, from := 0.0, to := TAU) -> void:
		var line := PackedVector2Array()
		for i in 41: line.append(centre + Vector2(cos(lerpf(from, to, i / 40.0)) * wide, sin(lerpf(from, to, i / 40.0)) * tall))
		on.draw_colored_polygon(line, color)
	shape.call(c + Vector2(0, 6), 78.0, 52.0, gold[2])
	shape.call(c + Vector2(0, 2), 78.0, 52.0, gold[1])
	shape.call(c + Vector2(0, 4), 80.0, 15.0, gold[3]) # The pale ring where it floated in the oil.
	shape.call(c + Vector2(0, -4), 76.0, 50.0, gold[0], PI, TAU)
	shape.call(c + Vector2(-6, -30), 50.0, 20.0, Color("fdfaf2") if won else gold[3]) # Sugar ...
	for drop in [Vector2(-46, -24), Vector2(-20, -14), Vector2(14, -13), Vector2(36, -22)]: shape.call(c + drop, 11.0, 11.0, Color("fdfaf2") if won else gold[3])
	shape.call(c + Vector2(52, -14), 11.0, 8.0, Color("a81830")) # ... and jam.
	shape.call(c + Vector2(60, 0), 5.0, 12.0, Color("a81830"))
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(-60, 56), c + Vector2(60, 56), c + Vector2(76, 92), c + Vector2(-76, 92)]), Color("2b2e33"))
	on.draw_rect(Rect2(c + Vector2(-44, 64), Vector2(88, 20)), gold[0])
	on.draw_string(MenuStyle.display(), c + Vector2(-44, 80), "BERLIN", HORIZONTAL_ALIGNMENT_CENTER, 88, 15, DARK)

## The cobblestone of Roubaix and Ghent on its wooden foot; also on the page with the palmares.
static func draw_stone(on: Control, c: Vector2, won := true) -> void:
	var stone := [Color("c9c4b8"), Color("a29c90"), Color("827c72")] if won else [Color("8d99a8"), Color("748190"), Color("5d6977")]
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(-74, -34), c + Vector2(-8, -72), c + Vector2(76, -50), c + Vector2(14, -10)]), stone[0])
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(-74, -34), c + Vector2(14, -10), c + Vector2(8, 62), c + Vector2(-66, 34)]), stone[1])
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(14, -10), c + Vector2(76, -50), c + Vector2(70, 20), c + Vector2(8, 62)]), stone[2])
	var r := RandomNumberGenerator.new()
	r.seed = 1896
	for i in 34:
		var p := c + Vector2(r.randf_range(-56, 2), r.randf_range(-16, 34))
		on.draw_circle(p, r.randf_range(1.0, 2.4), Color(stone[r.randi_range(0, 2)], 0.8))
	on.draw_colored_polygon(PackedVector2Array([c + Vector2(-60, 58), c + Vector2(60, 58), c + Vector2(76, 92), c + Vector2(-76, 92)]), Color("3a2a1e"))
	on.draw_rect(Rect2(c + Vector2(-34, 66), Vector2(68, 18)), Color("d9b75a"))

func _trophy_text() -> void:
	var size := trophy.size
	var up := 10.0 if trophy_lines.size() > 3 else 0.0
	_text(trophy, Vector2(0, 278 - up), trophy_lines[0], 44, LIME if trophy_rank == 1 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	_text(trophy, Vector2(20, 318 - up * 1.4), trophy_lines[1], 23, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x - 40)
	_text(trophy, Vector2(0, 360 - up * 2.1), trophy_lines[2], 26, MenuStyle.TRACK_GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if up > 0.0: _text(trophy, Vector2(0, 371), trophy_lines[3], 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x)

## The prize of Villers Pratte: a golden boar at full gallop, on a slab of slate.
static func draw_boar(on: Control, c: Vector2, won := true) -> void:
	var gold := [Color("f6cf4a"), Color("d29a22"), Color("8f6414")] if won else [Color("a9b3bf"), Color("7f8b99"), Color("5d6977")]
	var shape := func(points: Array, color: Color) -> void:
		var line := PackedVector2Array()
		for p in points: line.append(c + p)
		on.draw_colored_polygon(line, color)
	for leg in [[Vector2(-50, 14), Vector2(-88, 40), Vector2(-84, 48), Vector2(-34, 28)], [Vector2(22, 20), Vector2(66, 44), Vector2(72, 38), Vector2(44, 10)]]: shape.call(leg, gold[2])
	shape.call([Vector2(-78, -14), Vector2(-60, -38), Vector2(-18, -52), Vector2(26, -56), Vector2(56, -40), Vector2(94, -8), Vector2(100, 4), Vector2(92, 12), Vector2(62, 14), Vector2(34, 26), Vector2(-20, 26), Vector2(-62, 18)], gold[1])
	shape.call([Vector2(-74, -16), Vector2(-60, -38), Vector2(-18, -52), Vector2(26, -56), Vector2(50, -42), Vector2(18, -22), Vector2(-34, -14)], gold[0])
	for i in 13: # Bristles.
		var x := -58.0 + i * 7.4
		var y := -38.0 - 18.0 * sin(clampf((x + 60.0) / 96.0, 0.0, 1.0) * PI * 0.62)
		shape.call([Vector2(x, y + 5), Vector2(x - 7, y - 11), Vector2(x + 9, y + 4)], gold[2])
	shape.call([Vector2(34, -48), Vector2(24, -72), Vector2(48, -52)], gold[2]) # Ear.
	for leg in [[Vector2(-58, 8), Vector2(-66, 46), Vector2(-56, 48), Vector2(-36, 22)], [Vector2(30, 18), Vector2(82, 30), Vector2(84, 22), Vector2(48, 6)]]: shape.call(leg, gold[1])
	shape.call([Vector2(80, 6), Vector2(84, -12), Vector2(90, 4)], Color("fbf6e6")) # Tusk.
	on.draw_circle(c + Vector2(62, -20), 3.6, Color("22180a"))
	on.draw_arc(c + Vector2(-82, -14), 8.0, 0.4, 5.2, 14, gold[2], 4.0, true)
	shape.call([Vector2(-96, 52), Vector2(96, 52), Vector2(108, 92), Vector2(-108, 92)], Color("3b444d"))
	on.draw_rect(Rect2(c + Vector2(-66, 61), Vector2(132, 22)), gold[0])
	on.draw_string(MenuStyle.display(), c + Vector2(-66, 78), "VILLERS PRATTE", HORIZONTAL_ALIGNMENT_CENTER, 132, 14, DARK)
