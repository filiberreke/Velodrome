extends Control
const Style := preload("res://menu_theme.gd")
var kmh := 0.0
var fraction := 0.0
var plan := "" ## What the motor does next, inside the circle.
var gap_text := ""
var gap_colour := Style.ICE
var caption := "Derny"
var card: StyleBoxFlat
func _ready() -> void:
	custom_minimum_size = Vector2(0,260)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
func update_dial(speed: float, progress: float, text: String) -> void:
	kmh = speed; fraction = clampf(progress,0,1); plan = text
	queue_redraw()
func _draw() -> void:
	# Same navy see-through card with the blue extrusion as the other HUD cards.
	if card == null:
		card = Style.see_through(Style.logo_card(Color(Style.NAVY, 0.82), Style.NAVY, 3, Style.LOGO_BLUE, 16, 5, 0))
	draw_style_box(card.get_meta(&"card_depth"), Rect2(Vector2(0, 5), size))
	draw_style_box(card, Rect2(Vector2.ZERO, size))
	var font := get_theme_default_font()
	var display := Style.display()
	draw_string(font, Vector2(18, 30), caption.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Style.SKY)
	if not gap_text.is_empty():
		draw_string(display, Vector2(size.x-128, 66), gap_text, HORIZONTAL_ALIGNMENT_RIGHT, 110, 22, gap_colour)
		draw_string(font, Vector2(size.x-128, 84), tr("DERNY_DIAL_TO_MOTOR"), HORIZONTAL_ALIGNMENT_RIGHT, 110, 13, Style.SKY)
	var center := Vector2(size.x*.5, 140)
	var radius := 78.0
	draw_arc(center, radius, 0, TAU, 96, Color(Style.SKY, 0.25), 12, true)
	if fraction > .001:
		draw_arc(center, radius, -PI/2, -PI/2+TAU*fraction, 96, Style.NAVY, 16, true)
		draw_arc(center, radius, -PI/2, -PI/2+TAU*fraction, 96, Style.TRACK_GOLD, 10, true)
	var value := "%.1f" % kmh
	var value_width := display.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	var unit := " " + tr("COMMON_SPEED_UNIT")
	var unit_width := font.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var left := center.x - (value_width + unit_width) * .5
	draw_string_outline(display, Vector2(left, center.y+8), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, 6, Style.NAVY)
	draw_string(display, Vector2(left, center.y+8), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.WHITE)
	draw_string(font, Vector2(left + value_width, center.y+8), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Style.ICE)
	draw_string(font, Vector2(center.x-90, center.y+32), plan, HORIZONTAL_ALIGNMENT_CENTER, 180, 16, Style.SKY)
	for i in range(2):
		var x := center.x-70+i*100
		draw_string(font, Vector2(x, size.y-29), "−" if i == 0 else "+", HORIZONTAL_ALIGNMENT_CENTER, 40, 24, Color.WHITE)
		draw_string(font, Vector2(x, size.y-9), "←" if i == 0 else "→", HORIZONTAL_ALIGNMENT_CENTER, 40, 20, Style.ICE)
