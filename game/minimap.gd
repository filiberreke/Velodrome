extends Control
# Deliberately small: race progress only; no lane markings.
var progress: Array[float] = [0.0, 0.0, 0.0, 0.0]
const COLORS := [Color("ffdc46"), Color("54d39b"), Color("52b5fa"), Color("ff7676")]
var TRACK_LENGTH := 250.0
var geometry: RefCounted
var finish_reference := 0.0
var track_bounds := Rect2()
var rider_colours: Array[Color] = []
var peloton: Dictionary = {}
var leader_id := -1
var eliminated_riders: Array = []

func set_eliminated_riders(values: Array) -> void:
    eliminated_riders = values.duplicate()
    queue_redraw()


func set_race_leader(positions: Array) -> void:
    leader_id = -1
    for i in range(positions.size()):
        if leader_id < 0 or positions[i] > positions[leader_id]: leader_id = i
    queue_redraw()


func set_peloton(value: Dictionary) -> void:
    peloton = value.duplicate(true)
    queue_redraw()

var start_lines: Array[float] = [0.0]

func set_colors(values: Array[Color]) -> void:
    rider_colours = values
    queue_redraw()

func set_progress(values: Array[float]) -> void:
    progress = values.duplicate()
    queue_redraw()

func configure_track(route: RefCounted, finish: float) -> void:
    if geometry == route and finish_reference == finish: return
    geometry = route
    finish_reference = finish
    TRACK_LENGTH = route.LAP
    track_bounds = Rect2(_project_track(0.0), Vector2.ZERO)
    for i in range(1, 128):
        track_bounds = track_bounds.expand(_project_track(TRACK_LENGTH * i / 128.0))
    queue_redraw()

func _project_track(distance: float) -> Vector2:
    var point: Vector2 = geometry.position(finish_reference - distance)
    return Vector2(point.y, -point.x)

func _point(distance: float) -> Vector2:
    var center := Vector2(size.x * 0.5, size.y * 0.53)
    if geometry != null:
        var scale_factor := minf(size.x * 0.76 / track_bounds.size.x, size.y * 0.60 / track_bounds.size.y)
        return center + (_project_track(distance) - track_bounds.get_center()) * scale_factor
    var t: float = fposmod(distance / TRACK_LENGTH, 1.0)
    var radius_x: float = size.x * 0.38
    var radius_y: float = size.y * 0.30
    # Oval stadium: two straights connected by semicircular turns.
    var corner_r: float = radius_y
    var straight_length: float = 2.0 * (radius_x - corner_r)
    var perim: float = 2.0 * straight_length + TAU * corner_r
    var d: float = fposmod(t * perim + straight_length, perim) # Start/finish at the end of the straight, before a bend
    var left_x: float = center.x - (radius_x - corner_r)
    var right_x: float = center.x + (radius_x - corner_r)
    if d < straight_length:
        return Vector2(right_x - d, center.y - corner_r)
    d -= straight_length
    if d < PI * corner_r:
        var theta: float = -PI * 0.5 - d / corner_r
        return Vector2(left_x + corner_r * cos(theta), center.y + corner_r * sin(theta))
    d -= PI * corner_r
    if d < straight_length:
        return Vector2(left_x + d, center.y + corner_r)
    d -= straight_length
    var theta: float = PI * 0.5 - d / corner_r
    return Vector2(right_x + corner_r * cos(theta), center.y + corner_r * sin(theta))

# The piste-O from the logo: navy rim, gold track, red line, cyan inner edge, white infield.
const NAVY := Color("0a1b49")
const GOLD := Color("ffd064")
const RED_LINE := Color("dc140c")
const CYAN := Color("08b9f5")
const INFIELD := Color("fffdf8")

func _draw() -> void:
    var loop := PackedVector2Array()
    for j in range(128):
        loop.append(_point(TRACK_LENGTH * float(j) / 128.0))
    for drop in Geometry2D.offset_polygon(loop, 14.0):
        var shifted := PackedVector2Array()
        for corner in drop: shifted.append(corner + Vector2(0, 4))
        draw_colored_polygon(shifted, Color(0.0, 0.384, 0.773))
    for band in [[14.0, NAVY], [10.0, GOLD], [-7.0, CYAN], [-10.0, INFIELD]]:
        for shape in Geometry2D.offset_polygon(loop, band[0]):
            draw_colored_polygon(shape, band[1])
    for line in Geometry2D.offset_polygon(loop, -4.0):
        var ring := line.duplicate()
        ring.append(line[0])
        draw_polyline(ring, RED_LINE, 1.6, true)
    if not peloton.is_empty():
        var tail: float = float(peloton.tail)
        var front: float = float(peloton.front)
        for segment in range(32):
            draw_line(_point(lerpf(tail,front,float(segment)/32.0)),_point(lerpf(tail,front,float(segment+1)/32.0)),Color(0.086,0.306,0.596,0.22),18.0,true)
        for index in range(2):
            var distance: float = front if index == 0 else tail
            var colour: Color = Color("ef8a2f") if index == 0 else NAVY
            var at: Vector2 = _point(distance)
            var normal: Vector2 = (_point(distance+0.5)-_point(distance-0.5)).orthogonal().normalized()*12.0
            draw_line(at-normal,at+normal,colour,4.0,true)
            draw_string(ThemeDB.fallback_font,at+normal*(1.5 if index == 0 else -1.5),"K" if index == 0 else "S",HORIZONTAL_ALIGNMENT_LEFT,-1,15,colour)
    for start in start_lines:
        var finish: Vector2 = _point(start)
        draw_line(finish - Vector2(0, 10), finish + Vector2(0, 10), NAVY, 3.0, true)
    # Other riders first, player last, making the yellow dot easy to spot.
    for i in range(progress.size() - 1, 0, -1):
        _draw_rider_dot(i)
    if not progress.is_empty():
        _draw_rider_dot(0)

    if leader_id >= 0 and leader_id < progress.size() and not eliminated_riders.has(leader_id):
        var at := _point(progress[leader_id])
        var outward := (at - Vector2(size.x * .5, size.y * .53)).normalized()
        var label_at := at + outward * 20.0 + Vector2(-6, 7)
        draw_line(at, at + outward * 13.0, Color.WHITE, 2.0, true)
        draw_string_outline(ThemeDB.fallback_font, label_at, "L", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 5, Color("0a1725"))
        draw_string(ThemeDB.fallback_font, label_at, "L", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)

func _draw_rider_dot(i: int) -> void:
        if eliminated_riders.has(i): return
        var pos: Vector2 = _point(progress[i])
        draw_circle(pos, 7.5 if i == 0 else 6.0, NAVY)
        var colour: Color = rider_colours[i] if i < rider_colours.size() else COLORS[i % COLORS.size()]
        draw_circle(pos, 5.2 if i == 0 else 4.2, INFIELD if i == 0 else colour)
