extends PanelContainer
const Style := preload("res://menu_theme.gd")
const Flags := preload("res://national_flags.gd")
const OUT_BAND := Color(0.62, 0.67, 0.76, 0.30)
const OUT_TEXT := Color("a9b3c6")
var rows: VBoxContainer
var last_key := ""
var abbreviations := {}

func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_left = -304; offset_right = -24; offset_top = 196; offset_bottom = 226
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Navy logo-style surface below the piste-O; light text on dark.
	add_theme_stylebox_override("panel", Style.see_through(Style.logo_card(Color(Style.NAVY, 0.82), Style.NAVY, 3, Style.LOGO_BLUE, 16, 5, 12)))
	Style.card_depth(self)
	theme = Theme.new()
	theme.set_color("font_color", "Label", Color.WHITE)
	rows = VBoxContainer.new(); rows.add_theme_constant_override("separation", 2); add_child(rows)

## `custom_title` vervangt de titel "Virtueel omnium" (bijvoorbeeld in het sprint-omnium).
func update_standings(data: Array[Dictionary], race_title: String = "", custom_title: String = "") -> void:
	var standalone := not race_title.is_empty()
	var key := JSON.stringify([race_title, custom_title, data])
	if key == last_key or rows == null: return
	var show_bonus := not data.is_empty() and data[0].has("bonus")
	var show_race_points := not data.is_empty() and data[0].has("race_points")
	offset_left = -264 if standalone else (-348 if show_race_points else (-346 if show_bonus else -304))
	last_key = key
	for child in rows.get_children(): rows.remove_child(child); child.queue_free()
	var title := Label.new(); title.text = race_title if standalone else (custom_title if not custom_title.is_empty() else String(TranslationServer.translate("OMNIUM_VIRTUAL_OMNIUM"))); title.add_theme_font_size_override("font_size", 18); title.add_theme_font_override("font", Style.display()); rows.add_child(title)
	if show_race_points:
		var headings := HBoxContainer.new(); headings.add_theme_constant_override("separation", 5); rows.add_child(headings)
		for column in [["", 102], [String(TranslationServer.translate("OMNIUM_LAPS")), 85], ["TEMPO", 44], ["OMNIUM", 52]]:
			var heading := Label.new(); heading.text = String(column[0]); heading.custom_minimum_size.x = int(column[1])
			heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			heading.add_theme_font_size_override("font_size", 11); heading.add_theme_color_override("font_color", Style.SKY); headings.add_child(heading)
	if standalone: abbreviations.clear()
	if abbreviations.is_empty():
		var identities: Array = data.duplicate(true)
		identities.sort_custom(func(a: Dictionary, b: Dictionary): return String(a.id) < String(b.id))
		var counts := {}; var initials := {}
		for rider in identities:
			var short := ""
			for word in String(rider.name).split(" ", false): short += word.left(1).to_upper()
			initials[rider.id] = short; counts[short] = int(counts.get(short, 0)) + 1
		var used := {}
		for rider in identities:
			var short: String = initials[rider.id]
			used[short] = int(used.get(short, 0)) + 1
			abbreviations[rider.id] = short + (str(used[short]) if counts[short] > 1 else "")
	for index in range(data.size()):
		var rider: Dictionary = data[index]
		var row := HBoxContainer.new(); row.set_meta("rider_id", String(rider.id)); row.mouse_filter = Control.MOUSE_FILTER_IGNORE; rows.add_child(row)
		row.add_theme_constant_override("separation", 5)
		var rank := Label.new(); rank.text = str(int(rider.get("rank", index + 1))) + "."
		rank.custom_minimum_size.x = 26; rank.add_theme_font_size_override("font_size", 16); row.add_child(rank)
		var flag := TextureRect.new(); flag.texture = Flags.texture(String(rider.country)); flag.custom_minimum_size = Vector2(22, 17)
		flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(flag)
		var name_label := Label.new()
		var short: String = abbreviations[rider.id]
		name_label.text = short; name_label.tooltip_text = rider.name; name_label.custom_minimum_size.x = 44
		name_label.add_theme_font_size_override("font_size", 16)
		if rider.player: name_label.add_theme_color_override("font_color", Style.TRACK_GOLD)
		row.add_child(name_label)
		if not standalone or not show_bonus:
			var laps := Label.new(); var lap_count: int = int(rider.get("laps", 0))
			laps.text = String(TranslationServer.translate("OMNIUM_D_LAP_S")) % [lap_count, "" if absi(lap_count) == 1 else "n"] if lap_count != 0 else ""
			laps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			laps.custom_minimum_size.x = 85; laps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			laps.add_theme_font_size_override("font_size", 16); row.add_child(laps)
			if rider.has("earned"): laps.text = "+%d" % int(rider.earned)
		if show_race_points:
			var race_points := Label.new(); race_points.custom_minimum_size.x = 44
			race_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			race_points.text = str(int(rider.get("race_points", 0)))
			race_points.add_theme_font_size_override("font_size", 16); row.add_child(race_points)
		if show_bonus:
			var bonus := Label.new(); bonus.custom_minimum_size.x = 32
			bonus.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			var value := int(rider.get("bonus", 0)); bonus.text = "%+d" % value if value != 0 else ""
			bonus.add_theme_font_size_override("font_size", 16); bonus.add_theme_color_override("font_color", Style.TRACK_GOLD)
			row.add_child(bonus)

		if not standalone or show_bonus:
			var score := Label.new()
			score.custom_minimum_size.x = 44 if standalone else (52 if show_race_points else 30)
			if standalone: score.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			score.text = str(rider.score)
			score.add_theme_font_size_override("font_size", 16)
			row.add_child(score)
			if not standalone and show_bonus: row.move_child(score, score.get_index() - 1)
		if rider.has("earned"): grey_out(row)

## Grijze lijn voor een afgevallen renner: zijn plaats staat vast.
static func grey_out(row: Control) -> void:
	row.draw.connect(func() -> void: row.draw_rect(Rect2(Vector2(-6, -1), row.size + Vector2(12, 2)), OUT_BAND))
	for cell in row.get_children():
		if cell is Label: cell.add_theme_color_override("font_color", OUT_TEXT)
		else: cell.modulate = Color(0.75, 0.78, 0.84, 0.6)
