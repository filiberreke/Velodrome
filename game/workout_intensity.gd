extends HBoxContainer
## Cumulative intensity bars shared by workout tiles, ride analysis and filters.
const Style := preload("res://menu_theme.gd")
const Library := preload("res://workout_library.gd")
const LABELS := ["WORKOUT_FREE_RIDING", "WORKOUT_VERY_EASY", "WORKOUT_EASY", "WORKOUT_MODERATE", "WORKOUT_HARD", "WORKOUT_VERY_HARD"]
const BAR_COLORS := [Color("1971d4"), Color("17874b"), Color("edbd2c"), Color("ed811e"), Color("d33545")]
const INACTIVE := Color("dce3eb")
const ICON_SIZE := Vector2i(45, 24)
const BAR_HEIGHTS := [6, 10, 14, 18, 22]
## Coggan zones as fractions of FTP, the same as in the analysis pages.
const ZONE_LIMITS := [0.55, 0.75, 0.90, 1.05, 1.20, 1.50]
const ZONE_COLORS := BAR_COLORS + [Color("aa263f"), Color("751a34")]
const FREE := Color("8b9bab")
static var textures: Dictionary = {}

## One colour for one effort, wherever a workout is drawn.
static func zone_color(fraction: float) -> Color:
	for i in range(ZONE_LIMITS.size()):
		if fraction < ZONE_LIMITS[i]: return ZONE_COLORS[i]
	return ZONE_COLORS[-1]

## A step or ramp under its power line, cut where it passes into another zone.
static func draw_step(canvas: CanvasItem, area: Rect2, low: float, high: float, peak: float, free: bool = false) -> void:
	var cuts := [0.0, 1.0]
	if not free and not is_equal_approx(low, high):
		for limit in ZONE_LIMITS:
			var at := (float(limit) - low) / (high - low)
			if at > 0.001 and at < 0.999: cuts.append(at)
		cuts.sort()
	for i in range(cuts.size() - 1):
		var a := lerpf(low, high, cuts[i])
		var b := lerpf(low, high, cuts[i + 1])
		var left := area.position.x + area.size.x * float(cuts[i])
		var right := area.position.x + area.size.x * float(cuts[i + 1])
		var top_a := area.end.y - area.size.y * clampf(a / peak, 0, 1)
		var top_b := area.end.y - area.size.y * clampf(b / peak, 0, 1)
		if right - left <= 0.01 or maxf(a, b) <= 0: continue
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(left, area.end.y), Vector2(left, top_a), Vector2(right, top_b), Vector2(right, area.end.y)]), FREE if free else zone_color((a + b) * 0.5))

func configure(target: float) -> void:
	var level := Library.intensity_level(target)
	add_theme_constant_override("separation", 9)
	add_child(meter(level))
	var caption := Label.new()
	caption.text = LABELS[level]
	caption.add_theme_font_size_override("font_size", 17)
	caption.add_theme_color_override("font_color", Style.MUTED)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(caption)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tooltip_text = String(TranslationServer.translate("WORKOUT_INTENSITY_FREE_RIDE_HINT")) if level == 0 else String(TranslationServer.translate("WORKOUT_INTENSITY_DESCRIPTION")) % [level, roundi(target * 100)]

static func meter(level: int, inspectable: bool = false) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = "IntensityMeter"
	rect.texture = meter_texture(level)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(ICON_SIZE)
	rect.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_PASS if inspectable else Control.MOUSE_FILTER_IGNORE
	if inspectable and level in range(1, LABELS.size()):
		var score := String(TranslationServer.translate("RIDES_INTENSITY_SCORE")) % level
		rect.tooltip_text = "%s · %s" % [score, String(TranslationServer.translate(LABELS[level]))]
	return rect

static func meter_texture(level: int) -> ImageTexture:
	var count := clampi(level, 0, BAR_COLORS.size())
	if textures.has(count): return textures[count]
	var image := Image.create_empty(ICON_SIZE.x, ICON_SIZE.y, false, Image.FORMAT_RGBA8)
	var radius := 1.5
	var corner := Vector2.ONE * radius
	for i in range(BAR_HEIGHTS.size()):
		var height: int = BAR_HEIGHTS[i]
		var bar := Rect2i(1 + i * 9, ICON_SIZE.y - 1 - height, 7, height)
		var lower := Vector2(bar.position) + corner
		var upper := Vector2(bar.end) - corner
		var color: Color = BAR_COLORS[i] if i < count else INACTIVE
		for y in range(bar.position.y, bar.end.y):
			for x in range(bar.position.x, bar.end.x):
				var center := Vector2(x + 0.5, y + 0.5)
				var coverage := clampf(radius + 0.5 - center.distance_to(center.clamp(lower, upper)), 0.0, 1.0)
				image.set_pixel(x, y, Color(color, coverage))
	var texture := ImageTexture.create_from_image(image)
	textures[count] = texture
	return texture
