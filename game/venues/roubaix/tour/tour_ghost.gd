extends Node3D
## Your own fastest ride over a sector, as a see-through rider on the cobbles.
const Rider := preload("res://rider_visual.gd")
const Route := preload("res://venues/roubaix/tour/tour_route.gd")
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
var route: Route
var visual: Node3D
var label: Label3D
var paint: StandardMaterial3D
var splits: Array = []
var fade := 0.0
var progress := 0.0
var clock := 0.0
var from := 0.0
var length := 0.0

func build(tour_route: Route) -> void:
	route = tour_route
	name = "OwnGhost"
	visual = Rider.new()
	visual.set_meta("rider_index", 0)
	add_child(visual)
	paint = StandardMaterial3D.new()
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color(0.43, 0.80, 0.96, 0.34)
	paint.emission_enabled = true
	paint.emission = Color("2f9fe0")
	paint.emission_energy_multiplier = 0.5
	paint.rim_enabled = true
	paint.rim = 0.8
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	paint.distance_fade_min_distance = 1.0
	paint.distance_fade_max_distance = 3.2
	for part: GeometryInstance3D in visual.find_children("*", "GeometryInstance3D", true, false):
		part.material_override = paint
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part is Label3D: part.hide()
	label = Label3D.new()
	label.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
	label.font_size = 44
	label.pixel_size = 0.006
	label.outline_size = 12
	label.outline_modulate = Color("0a1b49")
	label.modulate = Color("bfe8fb")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.position.y = 2.15
	add_child(label)
	hide()

func begin(best_splits: Array, best: float, start: float, metres: float) -> void:
	splits = best_splits
	from = start
	length = metres
	clock = 0.0
	fade = 1.0
	label.text = Records.clock(best)
	visible = splits.size() > 2

func finish() -> void: splits = []

## Metres the fastest ride had covered after so many seconds.
func metres_at(seconds: float) -> float:
	for i in range(1, splits.size()):
		if float(splits[i]) >= seconds:
			var before := float(splits[i - 1])
			return (i - 1 + (seconds - before) / maxf(0.001, float(splits[i]) - before)) * Records.SPLIT_M
	var last := splits.size() - 1
	var pace := Records.SPLIT_M / maxf(0.05, float(splits[last]) - float(splits[last - 1]))
	return last * Records.SPLIT_M + (seconds - float(splits[last])) * pace

func follow(dt: float, ride: Node) -> void:
	if not visible: return
	if splits.is_empty():
		fade -= dt * 0.7
		if fade <= 0.0 or not ride.outside:
			hide()
			return
		progress += dt * 9.0
	else:
		clock = ride.sector_clock
		progress = from + metres_at(clock)
	paint.albedo_color.a = 0.34 * fade
	label.modulate.a = fade
	label.outline_modulate.a = fade
	if progress >= route.total(ride.hell) - 2.0:
		hide()
		return
	var here := route.locate(progress, ride.hell)
	var lateral := -0.95 if ride.lateral > -0.2 else 0.95
	position = route.at(here.road, here.s, lateral) + Vector3.UP * 0.02
	var d := route.direction(here.road, here.s)
	rotation = Vector3(0, atan2(d.x, d.z), 0)
	visual.pedal(dt, 92.0, 260.0)
