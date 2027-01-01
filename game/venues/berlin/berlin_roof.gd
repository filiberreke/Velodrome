extends "res://venues/berlin/berlin_build.gd"
## Steel roof without a pillar in the middle: girders like spokes, rings of pipe between
## them. Below it the lamps over the track, the flags above the infield and the show lights.
const Flags := preload("res://national_flags.gd")
const Countries := preload("res://rennersboxen/rider_box.gd").COUNTRIES
const LOW := 14.6 ## Underside of the girders.
const HIGH := 17.4
const EDGE := 64.4
const SPOKES := 32
const RINGS := [7.0, 14.0, 21.5, 29.0, 36.5, 44.0, 51.5, 59.0]
const FLAG_LINE := 14.1 ## Height of the bars from which the flags hang.
const BEAM_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color;
uniform float strength = 1.0;
void fragment() {
	float rim = pow(max(0.0, abs(dot(normalize(NORMAL), normalize(VIEW)))), 1.6);
	ALBEDO = tint.rgb;
	ALPHA = strength * 0.26 * rim * pow(max(0.0, 1.0 - UV.y * 2.0), 1.4);
}"""

var beams: Array[MeshInstance3D] = []
var seconds := 0.0

func build(profile: Resource, route: RefCounted, simple: bool) -> void:
	venue = profile
	track = route
	_girders(simple)
	_track_lamps()
	_flags()
	if not simple: _show_lights()

static func _on(radius: float, angle: float, y: float) -> Vector3: return Vector3(cos(angle) * radius, y, sin(angle) * radius)

func _girders(simple: bool) -> void:
	var out := batch("plain")
	var chord := Color("4d5358")
	var web := Color("3d4247")
	var pipe := Color("a8a294")
	for i in 64: # Closed deck above the steel.
		var a := TAU * i / 64.0
		var b := TAU * (i + 1) / 64.0
		out.triangle(Vector3(0, 18.6, 0), _on(EDGE + 1.0, a, 18.2), _on(EDGE + 1.0, b, 18.2), Vector3.DOWN, Color("1a1d21") if i % 2 else Color("1d2125"))
	for i in SPOKES:
		var a := TAU * (i + 0.5) / SPOKES
		var from := 3.0 if i % 2 == 0 else 14.0
		out.bar(_on(from, a, LOW), _on(EDGE, a, LOW), 0.26, chord)
		out.bar(_on(from, a, HIGH), _on(EDGE, a, HIGH), 0.26, chord)
		var bays := 14 if i % 2 == 0 else 11
		for k in bays:
			var r0 := lerpf(from, EDGE, float(k) / bays)
			var r1 := lerpf(from, EDGE, float(k + 1) / bays)
			out.bar(_on(r0, a, LOW if k % 2 else HIGH), _on(r1, a, HIGH if k % 2 else LOW), 0.13, web)
	for index in RINGS.size():
		var radius: float = RINGS[index]
		var parts := 48 if radius < 25.0 else 80
		for i in parts:
			var a := TAU * i / parts
			var b := TAU * (i + 1) / parts
			for shift in ([0.0] if simple else [-0.34, 0.34]):
				out.bar(_on(radius + shift, a, LOW - 0.17), _on(radius + shift, b, LOW - 0.17), 0.12, pipe)
			if index % 2: out.bar(_on(radius, a, HIGH), _on(radius, b, HIGH), 0.16, web)
	# Green light on the steel in the middle of the roof.
	var glow := batch("lamps")
	for i in SPOKES:
		if i % 4 == 3: continue
		var a := TAU * (i + 0.5) / SPOKES
		for r in ([16.0, 31.0] if i % 2 else [9.0, 23.5]):
			glow.bar(_on(r, a, LOW - 0.15), _on(r + 3.4, a, LOW - 0.15), 0.10, Color("22d08a") if (i + int(r)) % 3 else Color("127a55"))
	commit("BerlinRoof")

## An oval truss that follows the outside of the track, with a lamp every five metres.
func _track_lamps() -> void:
	const OFFSET := 9.0
	const Y := 12.7
	var out := batch("plain")
	var glow := batch("lamps")
	var black := Color("1b1e22")
	var parts := 100
	for i in parts:
		var s0: float = venue.lap_length_m * i / parts
		var s1: float = venue.lap_length_m * (i + 1) / parts
		for part in [[0.0, 0.0], [0.45, 0.0], [0.22, 0.42]]:
			out.bar(edge(s0, OFFSET + part[0], Y + part[1]), edge(s1, OFFSET + part[0], Y + part[1]), 0.07, black)
		out.bar(edge(s0, OFFSET, Y), edge(s1, OFFSET + 0.22, Y + 0.42), 0.045, black)
		out.bar(edge(s0, OFFSET + 0.45, Y), edge(s1, OFFSET + 0.22, Y + 0.42), 0.045, black)
		if i % 10 == 0: out.bar(edge(s0, OFFSET + 0.22, Y + 0.42), edge(s0, OFFSET + 0.22, LOW), 0.03, black)
		if i % 2 == 0:
			var inward: Vector3 = -track.outward(s0)
			var tilt := Basis.looking_at(-(inward + Vector3.DOWN * 0.9).normalized())
			var p := edge(s0, OFFSET - 0.1, Y - 0.32)
			out.block(Transform3D(tilt * Basis(Vector3.RIGHT, 0.0), p), Vector3(0.62, 0.40, 0.24), black)
			var face := Transform3D(tilt, p) * Vector3(0, 0.2, 0.125)
			glow.quad(face + tilt * Vector3(-0.26, -0.15, 0), face + tilt * Vector3(0.26, -0.15, 0), face + tilt * Vector3(0.26, 0.15, 0), face + tilt * Vector3(-0.26, 0.15, 0), tilt.z, Color("fffaf0"))
	# The black rig over the middle.
	for x in [-6.5, 6.5]: _truss(out, Vector3(x, 13.7, -13.0), Vector3(x, 13.7, 13.0), black)
	for z in [-13.0, -4.4, 4.4, 13.0]: _truss(out, Vector3(-6.5, 13.7, z), Vector3(6.5, 13.7, z), black)
	commit("BerlinLampRig")

func _truss(out: Batch, a: Vector3, b: Vector3, color: Color) -> void:
	var side := (b - a).normalized().cross(Vector3.UP) * 0.2
	for corner in [side, -side, side + Vector3.UP * 0.4, -side + Vector3.UP * 0.4]: out.bar(a + corner, b + corner, 0.055, color)
	var bays := maxi(2, roundi(a.distance_to(b) / 0.9))
	for i in bays:
		var p := a.lerp(b, float(i) / bays)
		var q := a.lerp(b, float(i + 1) / bays)
		for face in [side, -side]: out.bar(p + face + (Vector3.UP * 0.4 if i % 2 else Vector3.ZERO), q + face + (Vector3.ZERO if i % 2 else Vector3.UP * 0.4), 0.035, color)

## Five rows of five nations across the infield, readable from both ends of the hall.
func _flags() -> void:
	var out := batch("plain")
	var rows := 5
	for i in Countries.size():
		var texture: Texture2D = Flags.texture(Countries[i])
		var ratio := float(texture.get_width()) / texture.get_height()
		var size := Vector2(minf(3.1, 2.0 * ratio), minf(2.0, 3.1 / ratio))
		var place := Vector3(-13.6 + (i % 5) * 6.8, FLAG_LINE, -24.0 + (i / 5) * 48.0 / (rows - 1))
		if (i / 5) % 2 == 1: place.x += 1.7 # Rows do not hide each other completely.
		for front in [Vector3.FORWARD, Vector3.BACK]:
			var flag := picture("BerlinFlag_" + Countries[i], texture, Transform3D(facing(front), place - Vector3.UP * (size.y * 0.5 + 0.06) + front * 0.01), size, 0.28)
			flag.set_meta("country", Countries[i])
		out.bar(place - Vector3.RIGHT * (size.x * 0.5 + 0.08), place + Vector3.RIGHT * (size.x * 0.5 + 0.08), 0.06, Color("2a2e33"))
		for x in [-0.45, 0.45]: out.bar(place + Vector3.RIGHT * size.x * x, Vector3(place.x + size.x * x, LOW, place.z), 0.025, Color("2a2e33"))
	commit("BerlinFlagBars")

## Moving heads on the rig and beside the big screen. Cones of light only, no real lamps:
## the renderer allows few lights per surface.
func _show_lights() -> void:
	var shader := Shader.new()
	shader.code = BEAM_SHADER
	var cone := CylinderMesh.new()
	cone.top_radius = 0.10
	cone.bottom_radius = 1.5
	cone.height = 1.0
	cone.radial_segments = 20
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	var out := batch("plain")
	var glow := batch("lamps")
	var heads := []
	for i in 6: heads.append([Vector3(-6.5 if i % 2 else 6.5, 13.55, -11.0 + (i / 2) * 11.0), "2fe39a" if i % 3 else "3f7dff"])
	for x in [-14.0, 14.0]: heads.append([Vector3(x, 12.9, 52.0), "2fe39a"])
	for x in [-19.0, 19.0]: heads.append([Vector3(x, 12.9, 44.0), "3f7dff"])
	for i in heads.size():
		out.block(Transform3D(Basis.IDENTITY, heads[i][0]), Vector3(0.34, 0.34, 0.34), Color("14171a"))
		glow.block(Transform3D(Basis.IDENTITY, heads[i][0] - Vector3.UP * 0.10), Vector3(0.24, 0.10, 0.24), Color(heads[i][1]).lightened(0.5))
		var beam := MeshInstance3D.new()
		beam.name = "BerlinBeam%02d" % (i + 1)
		beam.mesh = cone
		var paint := ShaderMaterial.new()
		paint.shader = shader
		paint.set_shader_parameter("tint", Color(heads[i][1]))
		beam.material_override = paint
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.set_meta("from", heads[i][0])
		add_child(beam)
		beams.append(beam)
	commit("BerlinMovingHeads")
	_sweep()

func _process(delta: float) -> void:
	if beams.is_empty() or not is_visible_in_tree(): return
	seconds += delta
	_sweep()

func _sweep() -> void:
	const LENGTH := 13.0
	for i in beams.size():
		var from: Vector3 = beams[i].get_meta("from")
		var down := Vector3(sin(seconds * 0.31 + i * 2.1) * 0.55, -1.0, cos(seconds * 0.23 + i * 1.3) * 0.6)
		if i >= 6: down += Vector3(-signf(from.x) * 0.35, 0.15, -0.75) # From the screen into the hall.
		down = down.normalized()
		var side := down.cross(Vector3.FORWARD).normalized()
		beams[i].transform = Transform3D(Basis(side, -down * LENGTH, side.cross(-down)), from + down * LENGTH * 0.5)
