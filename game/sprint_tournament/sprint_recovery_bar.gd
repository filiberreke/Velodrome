extends PanelContainer
## Onderbalk van de sprintrecuperatie en cooling-down in de Vélodrome-HUD-stijl (zoals de race-HUD):
## doorzichtige navykaart met blauwe diepteband, Saira Black Italic, lichtblauwe bijschriften en een gouden chip.
const Style := preload("res://menu_theme.gd")
const Flags := preload("res://national_flags.gd")

var heading: Label
var status: Label
var actions: HFlowContainer
var tile_one: VBoxContainer
var tile_two: VBoxContainer
var tile_three: VBoxContainer
var power: Label
var cadence: Label
var heart: Label
var gear: Label
var shown_key := ""

func _init() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(Style.NAVY, 0.86)
	box.border_color = Style.NAVY
	box.set_border_width_all(3)
	box.set_corner_radius_all(16)
	box.set_content_margin_all(16)
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	Style.see_through(box)
	add_theme_stylebox_override("panel", box)
	Style.card_depth(self)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 34)
	add_child(row)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	heading = _value("", 28)
	info.add_child(heading)
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 32)
	info.add_child(tiles)
	tile_one = VBoxContainer.new()
	tile_two = VBoxContainer.new()
	tile_three = VBoxContainer.new()
	for tile in [tile_one, tile_two, tile_three]:
		tile.add_theme_constant_override("separation", 0)
		tiles.add_child(tile)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 16)
	status.add_theme_color_override("font_color", Style.TRACK_GOLD)
	status.hide()
	info.add_child(status)
	row.add_child(VSeparator.new())
	var sensors := HBoxContainer.new()
	sensors.add_theme_constant_override("separation", 26)
	row.add_child(sensors)
	power = _sensor(sensors, "SPRINT_BAR_POWER", "W")
	cadence = _sensor(sensors, "SPRINT_BAR_CADENCE", "rpm")
	heart = _sensor(sensors, "SPRINT_BAR_HEART", "bpm")
	gear = _sensor(sensors, "HUD_GEAR", "")
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	actions = HFlowContainer.new()
	actions.custom_minimum_size = Vector2(560, 0)
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_theme_constant_override("h_separation", 12)
	actions.add_theme_constant_override("v_separation", 10)
	row.add_child(actions)

func _caption(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Style.SKY)
	return label

func _value(text: String, size: int = 32, colour: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", Style.display())
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	return label

func _sensor(parent: Node, caption_key: String, unit_text: String) -> Label:
	var tile := VBoxContainer.new()
	tile.add_theme_constant_override("separation", 0)
	parent.add_child(tile)
	var caption := _caption(String(TranslationServer.translate(caption_key)))
	caption.set_meta(&"key", caption_key)
	tile.add_child(caption)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	tile.add_child(line)
	var value := _value("—")
	line.add_child(value)
	var unit := Label.new()
	unit.text = unit_text
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	unit.add_theme_font_size_override("font_size", 16)
	unit.add_theme_color_override("font_color", Style.SKY)
	line.add_child(unit)
	return value

func _clear(tile: Control) -> void:
	for child in tile.get_children():
		tile.remove_child(child)
		child.queue_free()

func _flag(country: String) -> TextureRect:
	var node := TextureRect.new()
	node.texture = Flags.texture(country)
	node.custom_minimum_size = Vector2(46, 26)
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_SCALE
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return node

## data: heading, one_caption/one_value, two_caption/two_chip (gouden chip), three_caption + three_flags (Array van landen)
## + three_text; power, cadence, heart, gear zijn al opgemaakte tekst.
func set_data(data: Dictionary) -> void:
	heading.text = String(data.heading)
	power.text = String(data.power)
	cadence.text = String(data.cadence)
	heart.text = String(data.heart)
	gear.text = String(data.gear)
	var key := JSON.stringify([data.get("one_caption"), data.get("one_value"), data.get("two_caption"), data.get("two_chip"), data.get("three_caption"), data.get("three_flags"), data.get("three_text")])
	if key == shown_key: return
	shown_key = key
	_clear(tile_one); _clear(tile_two); _clear(tile_three)
	tile_one.add_child(_caption(String(data.one_caption)))
	tile_one.add_child(_value(String(data.one_value), 30))
	tile_two.add_child(_caption(String(data.two_caption)))
	var chip := PanelContainer.new()
	var gold := Style.logo_card(Style.TRACK_GOLD, Style.NAVY, 2, Style.LOGO_BLUE, 10, 3, 10)
	gold.content_margin_top = 2
	gold.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", gold)
	chip.add_child(_value(String(data.two_chip), 20, Style.NAVY))
	tile_two.add_child(chip)
	tile_three.add_child(_caption(String(data.three_caption)))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	var flags: Array = data.get("three_flags", [])
	if not flags.is_empty(): line.add_child(_flag(String(flags[0])))
	line.add_child(_value(String(data.three_text), 30))
	if flags.size() > 1: line.add_child(_flag(String(flags[1])))
	tile_three.add_child(line)
	tile_two.visible = not String(data.two_chip).is_empty()
	tile_three.visible = not String(data.three_text).is_empty()
