extends Control
## The gold O from the wordmark, with a rider following its painted line.
const LOGO: Texture2D = preload("res://assets/branding/velodrome_wordmark.png")
const ORIGIN := Vector2(1172, 260)
const TRACK_SIZE := Vector2(484, 256)
const LAP_SECONDS := 1.65

var route := Curve2D.new()
var distance := 0.0
var outline := PackedVector2Array()
var uvs := PackedVector2Array()
## The rider is a canvas item of its own, so advance() also works while the main thread builds
## the game and queued redraws have to wait (see loading_screen.gd).
var rider := RenderingServer.canvas_item_create()

func _ready() -> void:
	custom_minimum_size = Vector2(172, 92)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Clip inside the navy rim so the adjoining letters stay outside the crop.
	for point in [Vector2(1177, 423), Vector2(1186, 389), Vector2(1202, 358),
			Vector2(1227, 328), Vector2(1262, 301), Vector2(1304, 279),
			Vector2(1347, 268), Vector2(1584, 268), Vector2(1619, 280),
			Vector2(1643, 304), Vector2(1653, 334), Vector2(1651, 374),
			Vector2(1634, 418), Vector2(1606, 452), Vector2(1572, 479),
			Vector2(1534, 496), Vector2(1497, 504), Vector2(1253, 504),
			Vector2(1214, 494), Vector2(1189, 473), Vector2(1178, 449)]:
		outline.append((point - ORIGIN) / TRACK_SIZE * custom_minimum_size)
		uvs.append(point / LOGO.get_size())

	# Counterclockwise in screen coordinates. Sample by arc length for steady speed.
	route.add_point(Vector2(1295, 462))
	route.add_point(Vector2(1494, 462), Vector2.ZERO, Vector2(108, 0))
	route.add_point(Vector2(1546, 313), Vector2(116, 0))
	route.add_point(Vector2(1355, 313), Vector2.ZERO, Vector2(-96, 0))
	route.add_point(Vector2(1295, 462), Vector2(-120, 0))
	RenderingServer.canvas_item_set_parent(rider, get_canvas_item())
	advance(0.0)
	visibility_changed.connect(_update_animation)
	_update_animation()

func _update_animation() -> void:
	set_process(is_visible_in_tree())

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: RenderingServer.free_rid(rider)

func _process(delta: float) -> void:
	advance(delta)

func advance(delta: float) -> void:
	var length := route.get_baked_length()
	distance = fposmod(distance + delta * length / LAP_SECONDS, length)
	var place := (route.sample_baked(distance) - ORIGIN) / TRACK_SIZE * custom_minimum_size
	RenderingServer.canvas_item_clear(rider)
	for ring in [[8.5, Color("07183c")], [6.5, Color.WHITE], [4.5, Color("0062c5")]]:
		RenderingServer.canvas_item_add_circle(rider, place, ring[0], ring[1], true)

func _draw() -> void:
	draw_colored_polygon(outline, Color.WHITE, uvs, LOGO)
