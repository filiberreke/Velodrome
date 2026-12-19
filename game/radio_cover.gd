extends Control
## A podcast cover: the feed's artwork when it is loaded, otherwise a drawn
## cover in the Vélodrome palette with the show's name (or initials when small).
const Style := preload("res://menu_theme.gd")
const MIC := preload("res://assets/radio/wielerpraat-mic.png")
const PALETTE := [
	[Color("e94e77"), Color.WHITE], [Color("ffd064"), Color("0a1b49")], [Color("08b9f5"), Color("0a1b49")],
	[Color("dc140c"), Color.WHITE], [Color("0a1b49"), Color("ffd064")], [Color("2fb36d"), Color("0a1b49")],
	[Color("f9f7f1"), Color("0a1b49")], [Color("0062c5"), Color.WHITE]]
var show := ""
var art_url := ""
var art: Node
var rim := 3

func setup(show_name: String, url: String, art_cache: Node) -> void:
	show = show_name
	art_url = url
	if art != art_cache:
		if art != null and art.art_ready.is_connected(_art_ready): art.art_ready.disconnect(_art_ready)
		art = art_cache
		if art != null: art.art_ready.connect(_art_ready)
	queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	# The piste motif runs off the right edge; keep it inside the cover.
	clip_contents = true

func _art_ready(url: String) -> void:
	if url == art_url: queue_redraw()

static func wielerpraat(name_text: String) -> bool:
	return name_text.strip_edges().to_lower().replace(" ", "") == "wielerpraat"

static func colours(name_text: String) -> Array:
	if wielerpraat(name_text): return [Color("0a58b3"), Color.WHITE]
	return PALETTE[absi(name_text.strip_edges().to_lower().hash()) % PALETTE.size()]

static func initials(name_text: String) -> String:
	var words := name_text.strip_edges().split(" ", false)
	var skip := ["de", "het", "la", "le", "the", "in", "van", "a"]
	var letters := ""
	for word in words:
		if letters.length() < 2 and (not skip.has(word.to_lower()) or words.size() <= 2): letters += word.left(1).to_upper()
	return letters if not letters.is_empty() else "?"

func _draw() -> void:
	var side := minf(size.x, size.y)
	if side <= 2.0: return
	var box := Rect2(Vector2.ZERO, Vector2(side, side))
	var radius := int(round(side * 0.12))
	var pair := colours(show)
	var face := StyleBoxFlat.new()
	face.bg_color = pair[0]
	face.set_corner_radius_all(radius)
	face.anti_aliasing = true
	draw_style_box(face, box)
	var texture: Texture2D = art.texture(art_url) if art != null else null
	if texture != null:
		var inset := float(rim)
		draw_texture_rect(texture, box.grow(-inset), false)
	elif wielerpraat(show):
		if side >= 100:
			var mic := side * 0.5
			draw_texture_rect(MIC, Rect2(Vector2(side - mic - side * 0.08, side * 0.08), Vector2(mic, mic)), false)
			_name(side, pair[1])
		else:
			var mic := side * 0.72
			draw_texture_rect(MIC, Rect2(Vector2.ONE * (side - mic) * 0.5, Vector2(mic, mic)), false)
	else:
		_motif(side, Color(pair[1], 0.35))
		if side >= 100: _name(side, pair[1])
		else:
			var font := Style.display()
			var text := initials(show)
			var font_size := int(side * 0.38)
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(font, Vector2((side - width) * 0.5, side * 0.5 + font_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, pair[1])
	var outline := StyleBoxFlat.new()
	outline.draw_center = false
	outline.border_color = Style.NAVY
	outline.set_border_width_all(rim if side >= 60 else 2)
	outline.set_corner_radius_all(radius)
	outline.anti_aliasing = true
	draw_style_box(outline, box)

func _motif(side: float, colour: Color) -> void:
	# A piste oval, like the logo's "o": the shared mark of every drawn cover.
	var centre := Vector2(side * 0.72, side * 0.3) if side >= 100 else Vector2(side * 0.5, side * 0.5)
	var w := side * (0.7 if side >= 100 else 0.8)
	var h := w * 0.52
	var points := PackedVector2Array()
	for i in range(49):
		var t := TAU * i / 48.0
		var p := Vector2(cos(t), sin(t))
		var straight := (w - h) * 0.5
		points.append(centre + Vector2(p.x * h * 0.5 + signf(p.x) * straight, p.y * h * 0.5))
	draw_polyline(points, colour, maxf(2.0, side * 0.05), true)

func _name(side: float, colour: Color) -> void:
	var font := Style.display()
	var words := show.to_upper().split(" ", false)
	var longest := 1
	for word in words: longest = maxi(longest, word.length())
	var font_size := int(minf(side * 0.15, side * 0.84 / (longest * 0.66)))
	var lines: Array[String] = []
	var line := ""
	for word in words:
		var attempt := word if line.is_empty() else line + " " + word
		if font.get_string_size(attempt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > side * 0.84 and not line.is_empty():
			lines.append(line); line = word
		else: line = attempt
	if not line.is_empty(): lines.append(line)
	lines = lines.slice(maxi(0, lines.size() - 3))
	var y := side * 0.93 - (lines.size() - 1) * font_size * 0.95
	for text in lines:
		draw_string(font, Vector2(side * 0.08, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
		y += font_size * 0.95
