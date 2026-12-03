extends Control
## Tile artwork in the Velodrome menu palette.
const Style = preload("res://menu_theme.gd")
const DEFAULT_CONFIGURATION_ART := preload("res://assets/menu/configuration_rider_box/belgium.webp")
const AWARDS := preload("res://assets/menu/performance_awards.webp")
const POWER_BLUE := Color("1463d9")
const HEART_RED := Color("c9483a")
const POWER_PROFILE := [0.19, 0.24, 0.22, 0.33, 0.28, 0.38, 0.44, 0.34, 0.43, 0.36, 0.47, 0.42, 0.49, 0.4, 0.48, 0.55, 0.48, 0.63, 0.89, 0.65, 0.5, 0.43, 0.47, 0.39, 0.43]
const HEART_PROFILE := [0.09, 0.105, 0.13, 0.13, 0.15, 0.18, 0.18, 0.2, 0.21, 0.22, 0.24, 0.24, 0.27, 0.28, 0.3, 0.31, 0.32, 0.34, 0.37, 0.42, 0.41, 0.39, 0.37, 0.365, 0.36]
@export_enum("rider", "configuration_rider_box", "palmares", "rides", "ride_analysis", "performance_awards") var kind := "rider"

var configuration_art: Texture2D = DEFAULT_CONFIGURATION_ART

func set_configuration_country(country: String) -> void:
	var path := "res://assets/menu/configuration_rider_box/%s.webp" % country
	configuration_art = load(path) if ResourceLoader.exists(path, "Texture2D") else DEFAULT_CONFIGURATION_ART
	queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED: queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_style_box(Style.panel(Style.PALE, Style.LINE, 0, 12), Rect2(Vector2.ZERO, size))
	var c := Vector2(w * 0.5, h * 0.48)
	if kind == "configuration_rider_box":
		var dimensions := configuration_art.get_size()
		dimensions *= minf(w / dimensions.x, h / dimensions.y)
		draw_texture_rect(configuration_art, Rect2((size - dimensions) * 0.5, dimensions), false)
	elif kind == "ride_analysis":
		_draw_ride_analysis()
	elif kind == "performance_awards":
		var scale_factor := minf((w - 16.0) / AWARDS.get_width(), (h - 12.0) / AWARDS.get_height())
		var dimensions := AWARDS.get_size() * scale_factor
		draw_texture_rect(AWARDS, Rect2((size - dimensions) * 0.5, dimensions), false)
	elif kind == "palmares":
		draw_rect(Rect2(c + Vector2(-67, 44), Vector2(44, 38)), Style.BLUE)
		draw_rect(Rect2(c + Vector2(-22, 24), Vector2(44, 58)), Style.BLUE.lightened(0.17))
		draw_rect(Rect2(c + Vector2(23, 52), Vector2(44, 30)), Style.BLUE)
		draw_colored_polygon(PackedVector2Array([c+Vector2(-31,-42),c+Vector2(31,-42),c+Vector2(24,-12),c+Vector2(0,2),c+Vector2(-24,-12)]), Style.WOOD)
		draw_arc(c+Vector2(-30,-28), 13, PI*0.5, PI*1.5, 24, Style.WOOD, 5, true)
		draw_arc(c+Vector2(30,-28), 13, -PI*0.5, PI*0.5, 24, Style.WOOD, 5, true)
		draw_line(c, c+Vector2(0,22), Style.WOOD, 6, true)
		draw_line(c+Vector2(-18,22), c+Vector2(18,22), Style.WOOD, 5, true)
	elif kind == "rides":
		var panel := Rect2(c+Vector2(-102,-67), Vector2(204,143))
		draw_style_box(Style.panel(Style.PAPER, Style.LINE, 0, 9), panel)
		for i in range(3):
			var y := panel.position.y + 28 + i*39
			draw_circle(Vector2(panel.position.x+23,y), 9, Style.BLUE if i==0 else Style.WOOD)
			draw_rect(Rect2(Vector2(panel.position.x+43,y-8),Vector2(112-i*13,5)),Style.INK)
			draw_rect(Rect2(Vector2(panel.position.x+43,y+3),Vector2(73+i*8,4)),Style.MUTED)
			if i<2: draw_line(Vector2(panel.position.x+14,y+19),Vector2(panel.end.x-14,y+19),Style.LINE,1)
	else:
		draw_circle(c+Vector2(0,-48), 24, Style.BLUE)
		draw_arc(c+Vector2(0,-48), 26, PI, TAU, 30, Style.WOOD, 6, true)
		draw_colored_polygon(PackedVector2Array([c+Vector2(-51,57),c+Vector2(-39,-11),c+Vector2(-18,-23),c+Vector2(18,-23),c+Vector2(39,-11),c+Vector2(51,57)]),Style.BLUE)
		draw_line(c+Vector2(-40,8),c+Vector2(40,8),Style.WOOD,6,true)
		draw_circle(c+Vector2(76,-42),15,Style.PAPER)
		draw_arc(c+Vector2(76,-42),9,0,TAU,28,Style.BLUE,3,true)
		draw_circle(c+Vector2(76,1),15,Style.PAPER)
		draw_line(c+Vector2(67,1),c+Vector2(85,1),Style.WOOD,4,true)

func _draw_ride_analysis() -> void:
	# Illustrative traces for the tile. The player's samples are read in the ride detail view.
	var canvas := Vector2(280, 180)
	var scale_factor := minf(size.x / canvas.x, size.y / canvas.y)
	draw_set_transform((size - canvas * scale_factor) * 0.5, 0.0, Vector2.ONE * scale_factor)
	var plot := Rect2(22, 38, 235, 113)
	var grid := Style.BLUE.lerp(Style.PALE, 0.77)
	var font := get_theme_default_font()
	for i in range(5):
		var y := lerpf(plot.position.y, plot.end.y, i / 4.0)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), grid)
	for i in range(4):
		var x := lerpf(plot.position.x, plot.end.x, i / 3.0)
		draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y + 4), grid)
		draw_string(font, Vector2(x - 15, 169), "%d:00" % (i * 5), HORIZONTAL_ALIGNMENT_CENTER, 30, 12, Style.INK)
	draw_line(Vector2(plot.position.x, plot.end.y), plot.end, Style.MUTED)
	_draw_legend(font, Vector2(23, 18), POWER_BLUE, tr("PERFORMANCE_POWER"))
	_draw_legend(font, Vector2(149, 18), HEART_RED, tr("PERFORMANCE_HEART_RATE"))
	var power := _plot_profile(POWER_PROFILE, plot)
	var fill := power.duplicate()
	fill.append(Vector2(plot.end.x, plot.end.y))
	fill.append(Vector2(plot.position.x, plot.end.y))
	draw_colored_polygon(fill, Color(POWER_BLUE, 0.12))
	var peak: Vector2 = power[POWER_PROFILE.find(POWER_PROFILE.max())]
	draw_dashed_line(peak, Vector2(peak.x, plot.end.y), Style.MUTED, 1.0, 4.0, false, true)
	draw_polyline(power, POWER_BLUE, 3.5, true)
	draw_polyline(_plot_profile(HEART_PROFILE, plot), HEART_RED, 2.5, true)
	draw_circle(peak, 4.6, POWER_BLUE, true, -1.0, true)
	draw_circle(peak, 2.5, Style.PAPER, true, -1.0, true)
	var caption := tr("RIDES_PEAK_MARKER")
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var tag := Rect2(peak + Vector2(7, -15), Vector2(width + 12, 21))
	draw_style_box(Style.panel(Style.PAPER, Style.BLUE, 0, 5), tag)
	draw_string(font, tag.position + Vector2(6, 15), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Style.INK)

func _draw_legend(font: Font, position: Vector2, colour: Color, caption: String) -> void:
	draw_line(position, position + Vector2(19, 0), colour, 3.0, true)
	draw_string(font, position + Vector2(25, 5), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Style.INK)

func _plot_profile(profile: Array, plot: Rect2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(profile.size()):
		points.append(Vector2(
			lerpf(plot.position.x, plot.end.x, i / float(profile.size() - 1)),
			lerpf(plot.end.y, plot.position.y, profile[i])))
	return points
