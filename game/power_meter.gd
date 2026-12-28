extends Control
## Presentation only. Watts and the stable team target are supplied by the race.
const INK := Color("f3f5fa")
const GREEN := Color("86f66c")
const RED := Color("ff343e")
const MenuStyle := preload("res://menu_theme.gd")
## Logo-style tile: the watts in white lettering above a thick zone-coloured bar.
## The bar sits 8 px lower than before so it no longer touches the big wattage.
const BAR_TOP := 70.0
const BAR_HEIGHT := 22.0
const BAR_INSET := 20.0
const COMPACT_HEIGHT := 106.0
const FULL_HEIGHT := 182.0
var watts := 0.0
var target := -1.0
var target_visible := false
var fill_color := Color.WHITE
var value_label: Label
var target_label: Label
var role_label: Label
var limit_label: Label
var power_limit := -1.0
var requested_watts := -1.0
var warning_text := ""
var exact_target := false ## ERG: too much is off target as well.
const OVER := Color("ff922e")

static func energy_warning(reserve: float) -> String:
	if not is_finite(reserve) or reserve < 0.0 or reserve > 0.20: return ""
	if reserve <= 0.0: return "ENERGIE LEEG · vermogen begrensd"
	return ("ENERGIE KRITIEK" if reserve <= 0.10 else "ENERGIE LAAG") + " · %d%% over" % roundi(reserve * 100.0)

static func fraction(power: float) -> float:
	var bounded := clampf(power, 0.0, 1500.0)
	return bounded / 600.0 * 0.9 if bounded <= 600.0 else 0.9 + (bounded - 600.0) / 900.0 * 0.1

static func meets_target(actual: float, goal: float) -> bool:
	return actual >= goal - 20.0

static func zone_color(power: float) -> Color:
	if power <= 100.0: return Color.WHITE
	if power <= 200.0: return GREEN
	if power <= 300.0: return Color("ffe247")
	if power <= 400.0: return Color("ff922e")
	if power <= 600.0: return RED
	return Color("7b1727")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = COMPACT_HEIGHT
	value_label = _label(48)
	value_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	value_label.offset_top = 2.0
	value_label.offset_bottom = BAR_TOP - 10.0
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	MenuStyle.logo_lettering(value_label, 9, 4)
	value_label.add_theme_color_override("font_shadow_color", MenuStyle.NAVY)
	value_label.add_theme_color_override("font_color", INK)
	target_label = _label(20)
	limit_label = _label(18)
	limit_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	limit_label.offset_top = 128.0
	limit_label.offset_bottom = 152.0
	limit_label.add_theme_color_override("font_color", Color("ffbc66"))
	role_label = _label(16)
	role_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	role_label.offset_top = 152.0
	role_label.offset_bottom = 176.0
	role_label.clip_text = true
	resized.connect(_layout_target)
	set_power(0.0)

func _label(font_size: int) -> Label:
	var item := Label.new()
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", INK)
	item.add_theme_constant_override("outline_size", 4)
	item.add_theme_color_override("font_outline_color", MenuStyle.NAVY)
	add_child(item)
	return item

func set_power(actual: float, goal: float = -1.0, show_goal: bool = false, role: String = "", ceiling: float = -1.0, requested: float = -1.0, reserve: float = -1.0) -> void:
	watts = maxf(0.0, actual) if is_finite(actual) else 0.0
	power_limit = ceiling if is_finite(ceiling) else -1.0
	requested_watts = requested if is_finite(requested) else -1.0
	warning_text = energy_warning(reserve)
	target = goal if is_finite(goal) else -1.0
	target_visible = show_goal and target >= 0.0
	fill_color = (GREEN if meets_target(watts, target) else RED) if target_visible else zone_color(watts)
	if exact_target and target_visible and watts > target + maxf(20.0, target * 0.1): fill_color = OVER
	if value_label != null:
		value_label.text = "%.0f W" % watts
		target_label.text = "%.0f W" % target if target_visible else ""
		target_label.visible = target_visible
		role_label.text = role
		if not warning_text.is_empty():
			role_label.text = warning_text + (" · " + role if not role.is_empty() else "")
		role_label.add_theme_color_override("font_color", (RED if reserve <= 0.10 else Color("ffbc66")) if not warning_text.is_empty() else INK)
		limit_label.visible = power_limit >= 0.0
		limit_label.text = "MAX %.0f W" % power_limit if power_limit >= 0.0 else ""
		if power_limit >= 0.0 and requested_watts > power_limit + 0.5:
			limit_label.text += " · gevraagd %.0f W" % requested_watts
		# Keep a possible team target at its marker, and the PC ceiling on the right.
		limit_label.horizontal_alignment = (HORIZONTAL_ALIGNMENT_LEFT if fraction(target) > 0.5 else HORIZONTAL_ALIGNMENT_RIGHT) if target_visible else HORIZONTAL_ALIGNMENT_CENTER
		_layout_target()
		# Grow the tile only while a target, ceiling or role line needs the room.
		var lines_bottom := COMPACT_HEIGHT
		if target_visible: lines_bottom = 134.0
		if limit_label.visible: lines_bottom = 158.0
		if not role_label.text.is_empty(): lines_bottom = FULL_HEIGHT
		custom_minimum_size.y = lines_bottom
	queue_redraw()

func _layout_target() -> void:
	if target_label == null: return
	var label_width := minf(144.0, size.x)
	target_label.position = Vector2(clampf(_bar_x(target) - label_width * 0.5, 0.0, maxf(0.0, size.x - label_width)), 104.0)
	target_label.size = Vector2(label_width, 22.0)

func _bar_x(power: float) -> float:
	return BAR_INSET + (size.x - 2.0 * BAR_INSET) * fraction(power)

func _draw() -> void:
	var tile := MenuStyle.logo_card(MenuStyle.LOGO_BLUE, MenuStyle.NAVY, 3, MenuStyle.NAVY, 16, 6)
	tile.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
	var span := size.x - 2.0 * BAR_INSET
	var track := StyleBoxFlat.new()
	track.bg_color = MenuStyle.NAVY
	track.set_corner_radius_all(int(BAR_HEIGHT * 0.5))
	track.draw(get_canvas_item(), Rect2(BAR_INSET, BAR_TOP, span, BAR_HEIGHT))
	var width := span * fraction(watts)
	if width > 0.0:
		var fill := StyleBoxFlat.new()
		fill.bg_color = fill_color
		fill.set_corner_radius_all(int(BAR_HEIGHT * 0.5) - 2)
		fill.draw(get_canvas_item(), Rect2(BAR_INSET + 3.0, BAR_TOP + 3.0, maxf(BAR_HEIGHT - 6.0, width - 6.0), BAR_HEIGHT - 6.0))
	if power_limit >= 0.0:
		var cap_x := _bar_x(power_limit)
		draw_rect(Rect2(cap_x, BAR_TOP + 3.0, BAR_INSET + span - cap_x - 3.0, BAR_HEIGHT - 6.0), Color(0.16, 0.18, 0.21, 0.80))
		draw_line(Vector2(cap_x, BAR_TOP), Vector2(cap_x, BAR_TOP + BAR_HEIGHT), Color("ffbc66"), 3.0)
		draw_colored_polygon(PackedVector2Array([Vector2(cap_x, BAR_TOP + BAR_HEIGHT + 2), Vector2(cap_x - 7, BAR_TOP + BAR_HEIGHT + 12), Vector2(cap_x + 7, BAR_TOP + BAR_HEIGHT + 12)]), Color("ffbc66"))
	if target_visible:
		var x := _bar_x(target)
		draw_colored_polygon(PackedVector2Array([Vector2(x, BAR_TOP + BAR_HEIGHT + 2), Vector2(x - 10, BAR_TOP + BAR_HEIGHT + 14), Vector2(x + 10, BAR_TOP + BAR_HEIGHT + 14)]), RED)
