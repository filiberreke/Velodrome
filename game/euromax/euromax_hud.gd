extends Control
## EuroMax Cycling: uitzendgraphics over de tv-feed van het sprinttornooi (live, herhaling en overzicht).
## Het ontwerp is 1920 breed en schaalt mee met dit Control. In de kleine tv (compact) worden de elementen
## groter getekend en vervallen de zijpanelen. Zie docs/euromax-huisstijl.md.
const S := preload("res://euromax/euromax_style.gd")
const Slab := preload("res://euromax/euromax_slab.gd")
const Star := preload("res://euromax/euromax_star.gd")
const Flags := preload("res://national_flags.gd")
const Ticker := preload("res://euromax/euromax_ticker.gd")
const BracketView := preload("res://euromax/euromax_bracket.gd")
const LOGO := preload("res://assets/commentary/textures/euromax_cycling_logo.png")
const Bracket := preload("res://sprint_tournament/sprint_bracket.gd")
const Board := preload("res://euromax/euromax_board.gd")
const DESIGN_W := 1920.0
const COMPACT_BELOW := 1300.0
const TICKER_SPEED := 90.0

## Momentopname van SprintRecovery.euromax_state(); zie daar voor de sleutels.
var state := {}
## Hoogte in schermpixels die de Vélodrome-balk onderaan inneemt (alleen bij volledig scherm).
var reserve_px := 0.0
var canvas: Control
var u := 1.0
var scale_factor := 1.0
var design_h := 1080.0
var built_key := ""
var labels := {}
var ticker_row: Control
var ticker_width := 0.0
var ticker_x := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true

func show_state(new_state: Dictionary, reserve := 0.0) -> void:
	state = new_state
	reserve_px = reserve
	_rebuild()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED: _rebuild()

func _rebuild() -> void:
	if size.x < 8.0 or state.is_empty(): return
	var key := JSON.stringify([state, reserve_px, size])
	if key == built_key: return
	built_key = key
	if is_instance_valid(canvas): canvas.queue_free()
	labels.clear()
	scale_factor = size.x / DESIGN_W
	u = 1.55 if size.x < COMPACT_BELOW else 1.0
	design_h = size.y / scale_factor
	canvas = Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.scale = Vector2(scale_factor, scale_factor)
	canvas.size = Vector2(DESIGN_W, design_h)
	add_child(canvas)
	var mode := String(state.get("mode", "overview"))
	_bug(mode)
	if u == 1.0 and mode != "overview": _progress()
	if u == 1.0 and mode != "overview": _speed_panel()
	if state.get("riders", []).size() == 2: _lower_third(mode)
	if state.get("finish", {}) is Dictionary and not state.get("finish", {}).is_empty() and state.get("riders", []).size() == 2: _finish_panel()
	if int(state.get("order_slots", 0)) > 0: _order_panel(int(state.order_slots))
	if not state.get("podium", []).is_empty(): _podium()
	if not state.get("solo", {}).is_empty(): _solo()
	if not state.get("group_result", {}).is_empty(): _group_result()
	if not state.get("board", {}).is_empty() or not state.get("grid", {}).is_empty(): _board()
	if state.get("bracket", {}) is Dictionary and not state.get("bracket", {}).is_empty(): _bracket()
	if u == 1.0 and mode != "overview": _camera_tag()
	_ticker()
	update_live(null)

# ---------- helpers ----------
func _r(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(x * u, y * u, w * u, h * u)

func _slab(r: Rect2, fill: Color, skew := 14.0, shadow := true) -> Control:
	var node := Slab.new()
	node.position = r.position; node.size = r.size
	node.fill = fill; node.skew = skew * u; node.shadow = shadow
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(node)
	return node

func _text(parent: Node, t: String, r: Rect2, kind: String, px: float, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, tracking := 0, fit := true) -> Label:
	var label := Label.new()
	label.text = t
	label.position = r.position; label.size = r.size
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := S.font(kind, tracking)
	var size_px := roundi(px * u)
	if fit:
		while size_px > 8 and font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > r.size.x:
			size_px -= 1
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", col)
	parent.add_child(label)
	return label

func _text_width(t: String, kind: String, px: float, tracking := 0) -> float:
	return S.font(kind, tracking).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(px * u)).x / u

func _flag(r: Rect2, country: String) -> void:
	var texture := Flags.texture(country)
	if texture == null: return
	var edge := ColorRect.new()
	edge.color = S.WHITE
	edge.position = r.position - Vector2(2, 2) * u; edge.size = r.size + Vector2(4, 4) * u
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(edge)
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.position = r.position; node.size = r.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(node)

func _star(center: Vector2, diameter: float, parent: Node = null) -> void:
	var node := Star.new()
	node.position = center - Vector2(diameter, diameter) * 0.5; node.size = Vector2(diameter, diameter)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent != null else canvas).add_child(node)

func _bottom() -> float:
	return design_h - reserve_px / scale_factor

# ---------- elementen ----------
## Logo, live/herhaling-label en ronde-strook linksboven.
func _bug(mode: String) -> void:
	var logo := _slab(_r(-40, 6, 370, 84), S.NAVY, 16.0)
	logo.rule = S.YELLOW; logo.rule_h = 4.0 * u
	var picture := TextureRect.new()
	picture.texture = LOGO
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.position = _r(26, 8, 250, 74).position; picture.size = _r(26, 8, 250, 74).size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(picture)
	var tag_text := String(TranslationServer.translate("SPRINT_LIVE" if mode == "live" else ("SPRINT_REPLAY" if mode == "replay" else "SPRINT_OVERVIEW"))).to_upper()
	var tag_w := _text_width(tag_text, "xb", 24, 2) + 74
	var fill := S.RED if mode == "live" else (S.YELLOW if mode == "replay" else S.NAVY_DEEP)
	var ink := S.WHITE if mode != "replay" else S.NAVY
	_slab(_r(316, 6, tag_w, 42), fill, 12.0)
	if mode == "live":
		var dot := Polygon2D.new()
		var pts := PackedVector2Array()
		for i in 24: pts.append(Vector2(cos(i * TAU / 24.0), sin(i * TAU / 24.0)) * 7.0 * u)
		dot.polygon = pts; dot.position = _r(350, 27, 0, 0).position; dot.color = S.WHITE
		canvas.add_child(dot)
	elif mode == "replay":
		for k in 2:
			var tri := Polygon2D.new()
			tri.polygon = PackedVector2Array([Vector2(0, 8) * u, Vector2(11, 0) * u, Vector2(11, 16) * u])
			tri.position = _r(344 + k * 11, 19, 0, 0).position; tri.color = S.NAVY
			canvas.add_child(tri)
	_text(canvas, tag_text, _r(316 + 52 if mode != "overview" else 316 + 24, 6, tag_w - 56, 42), "xb", 24, ink, HORIZONTAL_ALIGNMENT_LEFT, 2)
	# De strook groeit mee met lange titels, zodat ronde en manche nooit over elkaar vallen.
	var round_text := String(state.get("round_text", "")).to_upper()
	var heat_text := String(state.get("heat_text", "")).to_upper()
	var round_w := _text_width(round_text, "xb", 22, 1) + 8.0
	var heat_w := _text_width(heat_text, "sb", 20, 1) + 8.0
	var strap_w := maxf(460.0, round_w + heat_w + 66.0)
	_slab(_r(316, 50, strap_w, 40), S.ICE, 12.0)
	_text(canvas, round_text, _r(338, 50, round_w, 40), "xb", 22, S.NAVY, HORIZONTAL_ALIGNMENT_LEFT, 1, false)
	_text(canvas, heat_text, _r(316 + strap_w - heat_w - 16.0, 50, heat_w, 40), "sb", 20, S.RED, HORIZONTAL_ALIGNMENT_RIGHT, 1, false)

## Voortgang door het tornooi, midden boven (alleen volledig scherm).
func _progress() -> void:
	var rounds: Array = state.get("rounds", [])
	var current := rounds.find(state.get("round_id", ""))
	if current < 0: return
	var order := [current]
	if current > 0: order.push_front(current - 1)
	if current + 1 < rounds.size(): order.append(current + 1)
	var x := 788.0
	var budget := 340.0
	for index: int in order:
		var label := String(TranslationServer.translate("SPRINT_ROUND_" + String(rounds[index]).to_upper())).to_upper()
		if index < current: label = "✓ " + label
		var w := _text_width(label, "xb", 14, 1) + 36
		if index != current and w + 3 > budget: continue
		budget -= w + 3
		var fill: Color = S.RED if index == current else (S.NAVY if index < current else Color(S.NAVY_DEEP, 0.78))
		_slab(_r(x, 12, w, 34), fill, 10.0)
		_text(canvas, label, _r(x + 8, 12, w - 12, 34), "xb", 14, S.MUTED if index > current else S.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 1)
		x += w + 3

## Rechts: ronde, tijd, actuele snelheid van beide renners en de voorsprong.
func _speed_panel() -> void:
	var riders: Array = state.get("riders", [])
	if riders.size() != 2: return
	var x := DESIGN_W - 358.0
	_slab(_r(x, 126, 358, 36), S.RED, 12.0)
	labels.lap = _text(canvas, "", _r(x + 26, 126, 190, 36), "xb", 17, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1, false)
	labels.clock = _text(canvas, "", _r(x + 220, 126, 110, 36), "xb", 21, S.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 0, false)
	_slab(_r(x, 164, 358, 128), Color(S.NAVY_DEEP, 0.9), 12.0)
	for i in 2:
		var y := 170.0 + i * 60.0
		var rider: Dictionary = riders[i]
		_flag(_r(x + 28, y + 10, 50, 28), String(rider.country))
		_text(canvas, S.surname(String(rider.name)), _r(x + 90, y, 98, 42), "xb", 19, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1)
		labels["speed%d" % i] = _text(canvas, "", _r(x + 190, y - 4, 90, 46), "xb", 36, S.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 0, false)
		_text(canvas, String(TranslationServer.translate("EUROMAX_SPEED_UNIT")), _r(x + 284, y + 8, 56, 28), "sb", 15, S.MUTED)
		var track := ColorRect.new()
		track.color = Color(1, 1, 1, 0.16)
		track.position = _r(x + 30, y + 44, 280, 5).position; track.size = _r(x + 30, y + 44, 280, 5).size
		canvas.add_child(track)
		var fill := ColorRect.new()
		fill.position = track.position; fill.size = Vector2(0, track.size.y)
		canvas.add_child(fill)
		labels["bar%d" % i] = fill
	_slab(_r(x, 294, 358, 32), S.ICE, 12.0)
	_text(canvas, String(TranslationServer.translate("EUROMAX_GAP")).to_upper(), _r(x + 26, 294, 130, 32), "sb", 15, S.NAVY, HORIZONTAL_ALIGNMENT_LEFT, 2)
	labels.gap = _text(canvas, "", _r(x + 130, 294, 190, 32), "xb", 18, S.RED, HORIZONTAL_ALIGNMENT_RIGHT, 0, false)

## Onder: beide renners met vlag, kwalificatie en stand in de reeks.
func _lower_third(mode: String) -> void:
	var riders: Array = state.riders
	var ticker_y := _bottom() - 42.0 * u
	var body_y := ticker_y - 82.0 * u
	var score: Array = state.get("score", [])
	_slab(Rect2(-40 * u, body_y, 1140 * u, 76 * u), Color(S.NAVY, 0.96), 16.0)
	for i in 2:
		var rider: Dictionary = riders[i]
		var x0 := 24.0 if i == 0 else 632.0
		_flag(Rect2((x0) * u, body_y + 14 * u, 66 * u, 38 * u), String(rider.country))
		_text(canvas, S.display_name(String(rider.name)), Rect2((x0 + 76) * u, body_y + 4 * u, 340 * u, 44 * u), "xb", 31, S.WHITE)
		var sub := String(rider.get("subline", ""))
		if not sub.is_empty(): _text(canvas, sub, Rect2((x0 + 78) * u, body_y + 38 * u, 360 * u, 28 * u), "m", 17, S.MUTED)
	if score.size() == 2 and mode != "replay":
		_slab(Rect2(452 * u, body_y - 32 * u, 150 * u, 30 * u), S.RED, 10.0)
		_text(canvas, String(TranslationServer.translate("EUROMAX_SCORE_LABEL")), Rect2(468 * u, body_y - 32 * u, 134 * u, 30 * u), "xb", 15, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1)
		for i in 2:
			var leads: bool = int(score[i]) > int(score[1 - i])
			var box_x := 462.0 + i * 68.0
			_slab(Rect2(box_x * u, body_y + 6 * u, 62 * u, 64 * u), S.YELLOW if leads else S.WHITE, 10.0, false)
			_text(canvas, str(int(score[i])), Rect2(box_x * u, body_y + 6 * u, 62 * u, 64 * u), "xb", 42, S.NAVY, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_slab(Rect2(480 * u, body_y, 90 * u, 76 * u), S.YELLOW, 14.0, false)
		_text(canvas, "VS", Rect2(480 * u, body_y, 90 * u, 76 * u), "xb", 34, S.NAVY, HORIZONTAL_ALIGNMENT_CENTER)

## Uitslag van de manche, in beeld terwijl de renners uitbollen.
func _finish_panel() -> void:
	var info: Dictionary = state.finish
	var riders: Array = state.riders
	var times: Array = info.times
	var winner := int(info.winner)
	if winner < 0 or times.size() != 2: return
	var body_y := _bottom() - 42.0 * u - 82.0 * u
	var panel_h := 132.0 * u
	var top := body_y - 46.0 * u - panel_h
	_slab(Rect2(-40 * u, top, 700 * u, panel_h), Color(S.NAVY_DEEP, 0.96), 16.0)
	_slab(Rect2(-40 * u, top - 32 * u, 250 * u, 32 * u), S.YELLOW, 10.0, false)
	_text(canvas, String(TranslationServer.translate("EUROMAX_RESULT")), Rect2(-4 * u, top - 32 * u, 210 * u, 32 * u), "xb", 17, S.NAVY, HORIZONTAL_ALIGNMENT_LEFT, 1)
	var order := [winner, 1 - winner]
	for row in 2:
		var index: int = order[row]
		var rider: Dictionary = riders[index]
		var y := top + (10.0 + row * 58.0) * u
		_slab(Rect2(-10 * u, y, 62 * u, 50 * u), S.YELLOW if row == 0 else S.WHITE, 10.0, false)
		_text(canvas, str(row + 1), Rect2(-10 * u, y, 62 * u, 50 * u), "xb", 32, S.NAVY, HORIZONTAL_ALIGNMENT_CENTER)
		_flag(Rect2(70 * u, y + 7 * u, 60 * u, 36 * u), String(rider.country))
		_text(canvas, S.display_name(String(rider.name)), Rect2(144 * u, y, 330 * u, 50 * u), "xb", 29, S.WHITE)
		var seconds := float(times[index])
		var label := S.decimal(seconds, 3) if row == 0 else "+%s" % S.decimal(maxf(0.0, seconds - float(times[winner])), 3)
		_text(canvas, label, Rect2(470 * u, y, 170 * u, 50 * u), "xb", 29, S.YELLOW if row == 0 else S.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)

## Tornooiboom tussen twee wedstrijden, met de afgelopen en de volgende wedstrijd gemarkeerd.
func _bracket() -> void:
	var top := 106.0 * u
	var view := BracketView.new()
	view.position = Vector2(40.0 * u, top)
	view.size = Vector2((DESIGN_W - 80.0) - 0.0, _bottom() - 42.0 * u - 14.0 - top)
	if u != 1.0: view.size.x = DESIGN_W - 80.0
	canvas.add_child(view)
	view.build(state.bracket, u)

## Eindstand na het tornooi.
func _podium() -> void:
	var podium: Array = state.podium
	var fills := [S.YELLOW, S.ICE, S.BRONZE]
	var widths := [620.0, 560.0, 500.0]
	var captions := ["SPRINT_MEDAL_GOLD", "SPRINT_MEDAL_SILVER", "SPRINT_MEDAL_BRONZE"]
	for i in mini(3, podium.size()):
		var y := (108.0 + i * 100.0) * u + (0.0 if u == 1.0 else 0.0)
		_slab(Rect2(-30 * u, y, (widths[i] + 30) * u, 88 * u), Color(S.NAVY_DEEP, 0.96), 16.0)
		_slab(Rect2(-30 * u, y, 150 * u, 88 * u), fills[i], 16.0, false)
		_text(canvas, str(i + 1), Rect2(20 * u, y - 6 * u, 60 * u, 88 * u), "xb", 58, S.NAVY, HORIZONTAL_ALIGNMENT_CENTER)
		_text(canvas, String(TranslationServer.translate(captions[i])).to_upper(), Rect2(14 * u, y + 58 * u, 90 * u, 22 * u), "xb", 12, S.NAVY, HORIZONTAL_ALIGNMENT_CENTER, 1)
		_flag(Rect2(146 * u, y + 22 * u, 72 * u, 41 * u), String(podium[i].country))
		_text(canvas, S.display_name(String(podium[i].name)), Rect2(238 * u, y, 380 * u, 88 * u), "xb", 36, S.WHITE)

func _camera_tag() -> void:
	var y := _bottom() - 42.0 - 48.0
	_slab(Rect2(DESIGN_W - 536, y, 200, 40), S.RED, 12.0)
	_text(canvas, String(TranslationServer.translate("EUROMAX_CAMERA")), Rect2(DESIGN_W - 516, y, 170, 40), "xb", 19, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1)
	_slab(Rect2(DESIGN_W - 348, y, 360, 40), S.NAVY, 12.0)
	_text(canvas, String(TranslationServer.translate("EUROMAX_CAMERA_INSIDE")), Rect2(DESIGN_W - 326, y, 330, 40), "xb", 19, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1)

## Rechts: de eerste renners van een massastart (omnium-opnames). update_order vult de rijen.
func _order_panel(slots: int) -> void:
	var x := DESIGN_W - 358.0
	_slab(_r(x, 126, 358, 36), S.RED, 12.0)
	_text(canvas, String(TranslationServer.translate("EUROMAX_ORDER")).to_upper(), _r(x + 26, 126, 300, 36), "xb", 17, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1, false)
	_slab(_r(x, 164, 358, 12 + slots * 44), Color(S.NAVY_DEEP, 0.9), 12.0)
	for i in slots:
		var y := 170.0 + i * 44.0
		labels["rank%d" % i] = _text(canvas, str(i + 1), _r(x + 22, y, 34, 40), "xb", 20, S.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 0, false)
		var flag := TextureRect.new()
		flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flag.stretch_mode = TextureRect.STRETCH_SCALE
		flag.position = _r(x + 64, y + 10, 32, 22).position; flag.size = _r(x + 64, y + 10, 32, 22).size
		flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas.add_child(flag)
		labels["flag%d" % i] = flag
		labels["name%d" % i] = _text(canvas, "", _r(x + 106, y, 170, 40), "xb", 19, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 0, true)
		labels["gap%d" % i] = _text(canvas, "", _r(x + 270, y, 80, 40), "m", 16, S.MUTED, HORIZONTAL_ALIGNMENT_RIGHT, 0, true)

func update_order(rows: Array) -> void:
	var i := 0
	while labels.has("name%d" % i):
		var has_row := i < rows.size()
		labels["rank%d" % i].visible = has_row
		labels["flag%d" % i].visible = has_row
		labels["name%d" % i].text = String(rows[i].name).to_upper() if has_row else ""
		labels["gap%d" % i].text = String(rows[i].gap) if has_row else ""
		if has_row: labels["flag%d" % i].texture = Flags.texture(String(rows[i].country))
		i += 1

## Tijdrit: renner, lopende klok, beste tijd en snelheid. Na de finish ook de plaats en het verschil.
## state.solo: {name, country, subline, best_name, best_s, length_m, finish: {seconds, place, gap}}
func _solo() -> void:
	var solo: Dictionary = state.solo
	var ticker_y := _bottom() - 42.0 * u
	var y := ticker_y - 92.0 * u
	_slab(Rect2(-40 * u, y, 640 * u, 84 * u), Color(S.NAVY, 0.96), 16.0)
	_flag(Rect2(24 * u, y + 20 * u, 74 * u, 43 * u), String(solo.country))
	_text(canvas, S.display_name(String(solo.name)), Rect2(116 * u, y + 6 * u, 440 * u, 48 * u), "xb", 34, S.WHITE)
	_text(canvas, String(solo.get("subline", "")), Rect2(118 * u, y + 48 * u, 440 * u, 28 * u), "m", 17, S.MUTED)
	var finish: Dictionary = solo.get("finish", {})
	_slab(Rect2(604 * u, y, 268 * u, 84 * u), S.YELLOW if finish.is_empty() or int(finish.place) == 1 else S.WHITE, 16.0)
	labels.solo_clock = _text(canvas, "", Rect2(618 * u, y, 232 * u, 84 * u), "xb", 46, S.NAVY, HORIZONTAL_ALIGNMENT_CENTER, 0, false)
	if not finish.is_empty():
		labels.solo_clock.text = String(finish.text)
		_slab(Rect2(876 * u, y, 190 * u, 84 * u), S.RED, 16.0)
		_text(canvas, String(TranslationServer.translate("SPRINT_OMNIUM_PLACE_NOW")), Rect2(896 * u, y + 6 * u, 90 * u, 72 * u), "xb", 17, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1)
		_text(canvas, str(int(finish.place)), Rect2(980 * u, y, 66 * u, 84 * u), "xb", 52, S.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		if not String(finish.get("gap", "")).is_empty():
			_slab(Rect2(604 * u, y - 42 * u, 268 * u, 38 * u), S.NAVY_DEEP, 12.0)
			_text(canvas, String(finish.gap), Rect2(618 * u, y - 42 * u, 232 * u, 38 * u), "xb", 24, S.YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	elif u == 1.0:
		_slab(Rect2(876, y, 410, 40), S.NAVY_DEEP, 12.0)
		_text(canvas, String(TranslationServer.translate("SPRINT_OMNIUM_SPEED")), Rect2(900, y, 130, 40), "sb", 16, S.MUTED, HORIZONTAL_ALIGNMENT_LEFT, 1)
		labels.solo_speed = _text(canvas, "", Rect2(1030, y, 230, 40), "xb", 24, S.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 0, false)
		_slab(Rect2(870, y + 44, 410, 40), S.NAVY_DEEP, 12.0)
		labels.solo_go_title = _text(canvas, "", Rect2(894, y + 44, 130, 40), "sb", 16, S.MUTED, HORIZONTAL_ALIGNMENT_LEFT, 1)
		labels.solo_go = _text(canvas, "", Rect2(1024, y + 44, 230, 40), "xb", 24, S.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 0, false)
	if not String(solo.get("best_name", "")).is_empty() and finish.is_empty():
		_slab(Rect2(-40 * u, y - 44 * u, 560 * u, 40 * u), S.ICE, 12.0)
		_text(canvas, String(TranslationServer.translate("SPRINT_OMNIUM_BEST")), Rect2(24 * u, y - 44 * u, 150 * u, 40 * u), "xb", 16, S.RED, HORIZONTAL_ALIGNMENT_LEFT, 1)
		_text(canvas, "%s   %s" % [S.surname(String(solo.best_name)), String(solo.best_text)], Rect2(176 * u, y - 44 * u, 320 * u, 40 * u), "xb", 20, S.NAVY)

func _update_solo(game: Node, seconds: float) -> void:
	if not state.solo.get("finish", {}).is_empty(): return
	var run_up: bool = game.start_state == "RUN_UP"
	labels.solo_clock.text = "0,0" if run_up and TranslationServer.get_locale().begins_with("nl") else ("0.0" if run_up else (S.decimal(seconds, 1) if seconds < 60.0 else S.clock_text(seconds)))
	if not labels.has("solo_speed"): return
	labels.solo_speed.text = "%s %s" % [S.decimal(maxf(0.0, game.speeds[0] * 3.6)), String(TranslationServer.translate("EUROMAX_SPEED_UNIT"))]
	labels.solo_go_title.text = String(TranslationServer.translate("SPRINT_OMNIUM_RUN_UP" if run_up else "SPRINT_OMNIUM_TO_GO"))
	var left: float = (game.flying_start.length_m if run_up else float(state.solo.length_m)) - game.distances[0]
	labels.solo_go.text = "%d m" % maxi(0, ceili(left))

## Uitslag van een wedstrijd met meer dan twee renners, terwijl ze uitbollen. state.group_result: {title, rows}
func _group_result() -> void:
	var info: Dictionary = state.group_result
	var rows: Array = info.rows
	var row_h := 46.0 * u
	var height := (row_h + 5.0 * u) * rows.size() + 48.0 * u
	var top := maxf(110.0 * u, _bottom() - 42.0 * u - 26.0 * u - height)
	_slab(Rect2(-40 * u, top, 640 * u, 42 * u), S.YELLOW, 12.0)
	_text(canvas, String(info.title).to_upper(), Rect2(24 * u, top, 550 * u, 42 * u), "xb", 21, S.NAVY, HORIZONTAL_ALIGNMENT_LEFT, 1)
	for i in rows.size():
		var y := top + 48.0 * u + i * (row_h + 5.0 * u)
		var row: Dictionary = rows[i]
		_slab(Rect2(-40 * u, y, 620 * u, row_h), Color(S.NAVY if row.get("own", false) else S.NAVY_DEEP, 0.95), 12.0)
		_slab(Rect2(-40 * u, y, 104 * u, row_h), S.YELLOW if row.get("through", i == 0) else S.ICE, 12.0, false)
		_text(canvas, str(int(row.place)), Rect2(12 * u, y, 42 * u, row_h), "xb", 27, S.NAVY, HORIZONTAL_ALIGNMENT_CENTER)
		_flag(Rect2(78 * u, y + 10 * u, 44 * u, 26 * u), String(row.country))
		_text(canvas, S.display_name(String(row.name)), Rect2(136 * u, y, 290 * u, row_h), "xb", 22, S.YELLOW if row.get("own", false) else S.WHITE)
		_text(canvas, String(row.value), Rect2(420 * u, y, 140 * u, row_h), "xb", 20, S.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)

## Uitslagbord of keirintabel tussen twee wedstrijden.
func _board() -> void:
	var top := 112.0 * u
	var view := Board.new()
	view.position = Vector2(40.0, top)
	view.size = Vector2(DESIGN_W - 80.0, _bottom() - 42.0 * u - 16.0 - top)
	canvas.add_child(view)
	if not state.get("grid", {}).is_empty(): view.build_grid(state.grid, u)
	else: view.build_board(state.board, u)

## Nieuwsbalk met doorlopende tekst.
func _ticker() -> void:
	var lines: PackedStringArray = state.get("ticker", PackedStringArray())
	if lines.is_empty(): return
	var y := _bottom() - 42.0 * u
	_slab(Rect2(-40 * u, y, (DESIGN_W + 80) * u, 36 * u), Color(S.NAVY_DEEP, 0.95), 10.0)
	var label := String(TranslationServer.translate("EUROMAX_NEWS")).to_upper()
	var label_w := _text_width(label, "xb", 18, 1) + 70
	var clip := Control.new()
	clip.clip_contents = true
	clip.position = Vector2((label_w + 20) * u, y); clip.size = Vector2((DESIGN_W - label_w - 20) * u, 36 * u)
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(clip)
	ticker_row = Control.new()
	ticker_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(ticker_row)
	var x := 0.0
	for round in 2:
		for line in lines:
			var width := _text_width(line, "m", 18)
			_text(ticker_row, line, Rect2(x * u, 0, (width + 4) * u, 36 * u), "m", 18, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 0, false)
			x += width + 26
			_star(Vector2(x * u, 18 * u), 14 * u, ticker_row)
			x += 26
		if round == 0: ticker_width = x
	ticker_x = clip.size.x / u * 0.0
	ticker_row.position.x = 0.0
	_slab(Rect2(-40 * u, y, (label_w + 40) * u, 36 * u), S.RED, 10.0)
	_text(canvas, label, Rect2(22 * u, y, (label_w - 20) * u, 36 * u), "xb", 18, S.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 1)

func _process(delta: float) -> void:
	if not is_instance_valid(ticker_row) or ticker_width <= 0.0: return
	ticker_x -= TICKER_SPEED * delta
	if ticker_x <= -ticker_width: ticker_x += ticker_width
	ticker_row.position.x = ticker_x * u

## Snel verversen tijdens de race: klok, ronde, snelheden en voorsprong. game mag null zijn (leeg tonen).
func update_live(game: Node, seconds := 0.0) -> void:
	if labels.is_empty(): return
	if labels.has("solo_clock"):
		if game != null and not game.speeds.is_empty(): _update_solo(game, seconds)
		return
	if not labels.has("speed0"): return
	if game == null or game.speeds.size() < 2 or game.distances.size() < 2:
		for i in 2:
			if labels.has("speed%d" % i): labels["speed%d" % i].text = "–"
		return
	var laps := maxi(1, int(game.race_laps))
	var lead_distance := maxf(game.distances[0], game.distances[1])
	var lap := clampi(floori(lead_distance / maxf(1.0, game.LAP)) + 1, 1, laps)
	if labels.has("lap"):
		labels.lap.text = String(TranslationServer.translate("EUROMAX_LAP")).replace("{n}", str(lap)).replace("{m}", str(laps))
		labels.clock.text = S.clock_text(seconds)
	for i in 2:
		var kmh: float = maxf(0.0, (game.coast_speeds[i] if game.finish_times[i] >= 0.0 else game.speeds[i]) * 3.6)
		labels["speed%d" % i].text = S.decimal(kmh)
		labels["speed%d" % i].add_theme_color_override("font_color", S.YELLOW if game.distances[i] > game.distances[1 - i] else S.WHITE)
		var bar: ColorRect = labels["bar%d" % i]
		bar.size.x = 280.0 * u * clampf(kmh / 80.0, 0.0, 1.0)
		bar.color = S.YELLOW if game.distances[i] > game.distances[1 - i] else S.WHITE
	var leader := 0 if game.distances[0] >= game.distances[1] else 1
	var gap_m: float = absf(game.distances[0] - game.distances[1])
	var ref_speed: float = maxf(game.speeds[leader], 1.0)
	var riders: Array = state.get("riders", [])
	if labels.has("gap"):
		labels.gap.text = "" if gap_m < 0.05 or riders.size() < 2 else "%s  %s s" % [S.surname(String(riders[leader].name)).capitalize(), S.decimal(gap_m / ref_speed, 2)]
