extends "res://venues/berlin/berlin_build.gd"
## The way into the infield: in the first bend after the finish the floor is open and wide
## stairs go down on both sides of a platform, under the glass rail and the track. Behind
## them a passage leads out of the hall, to a closed shutter. In free training the platform
## sinks and is the ramp to the streets of Berlin: see berlin_tunnel.gd.
const MIDDLE := 56.2 ## Track distance of the middle of the bend, the first one after the finish.
const INNER := 8.6 ## Metres of track from there to the walls beside the platform ...
const OUTER := 21.0 ## ... and to the ends of the stairs.
const TOP := -12.0 ## Offset of the first step ...
const FOOT := -6.4 ## ... and of the last one.
const UNDER := 2.4 ## The cellar reaches this far under the wood.
const RISERS := 18
const DEEP := -3.2 ## Floor of the cellar and the passage.
const CEILING := -0.42
## From below the rail up to RAMP_TOP the ramp is 22 m long, as steep as the one in the Vélodrome,
## and the passage lies right in line. Only people stand on that strip.
const PLATFORM_HALF := 1.9
const PLATFORM_LENGTH := 4.9
const RAMP_TOP := -26.0
const PASSAGE_HALF := 2.4
const PASSAGE_END := -76.0
## Where the riders cross the infield in that case: corners [x, z] and the radius of the bend.
const OUT_LINE := [[Vector2(23.32, 13.5), 28.0], [Vector2(0, -17.0), 28.0]]
const IN_LINE := [[Vector2(0, 0), 10.0], [Vector2(-23.32, 0), 6.0]]

const CONCRETE := Color("737573")
const DARK := Color("565959")
const STEEL := Color("b4bcc0")
const FENCE_ART := [
	preload("res://assets/boarding/sechs-tage-berlin-nacht.png"),
	preload("res://assets/boarding/velodrome-boarding-licht.png"),
	preload("res://assets/boarding/wielerprono-boarding.png"),
]

var top_z: float
var foot_z: float

func build(profile: Resource, route: RefCounted, crowd: Crowd, simple: bool, density: float) -> void:
	venue = profile
	track = route
	top_z = edge(MIDDLE, TOP).z
	foot_z = top_z - RISERS * 0.30
	_wings()
	_middle()
	_cellar()
	_passage()
	if not simple:
		_lamps()
		_visitors(crowd, density)

## Border of the infield floor, anticlockwise seen from above, around the opening.
func floor_outline() -> PackedVector3Array:
	var line := PackedVector3Array()
	var lap: float = venue.lap_length_m
	var s := MIDDLE + OUTER
	while s < MIDDLE - OUTER + lap:
		line.append(edge(s, RAIL))
		s += 0.8
	line.append(edge(MIDDLE - OUTER, RAIL))
	for i in 19: line.append(edge(MIDDLE - lerpf(OUTER, INNER, i / 18.0), TOP))
	line.append(Vector3(edge(MIDDLE - INNER, TOP).x, 0, top_z))
	line.append(Vector3(edge(MIDDLE + INNER, TOP).x, 0, top_z))
	for i in 19: line.append(edge(MIDDLE + lerpf(INNER, OUTER, i / 18.0), TOP))
	line.append(edge(MIDDLE + OUTER, RAIL))
	return line

## True where nobody can stand: the opening itself and a bit around it.
func covers(p: Vector2, margin := 0.0) -> bool:
	if p.y > top_z + 6.0: return false
	for i in 27:
		var s := MIDDLE + lerpf(-OUTER, OUTER, i / 26.0)
		for k in 9:
			var q := edge(s, lerpf(TOP, RAIL, k / 8.0))
			if Vector2(q.x, q.z).distance_to(p) < 0.95 + margin: return true
	return false

## Metres to the lines the riders take across the infield: nothing solid stands there.
static func from_lines(p: Vector2) -> float:
	var best := INF
	for line in [[Vector2(23.32, 24.0), OUT_LINE[0][0], OUT_LINE[1][0], Vector2(0, -40)], [Vector2(0, -40), IN_LINE[0][0], IN_LINE[1][0]]]:
		for i in line.size() - 1: best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return best

func _wings() -> void:
	var out := batch("plain")
	var step := (FOOT - TOP) / RISERS
	for side in [-1.0, 1.0]:
		var from: float = MIDDLE + side * INNER
		var to: float = MIDDLE + side * OUTER
		var a := minf(from, to)
		var b := maxf(from, to)
		for i in RISERS:
			var y := -(i + 1) * -DEEP / RISERS
			var inner := TOP + i * step
			wall(out, a, b, inner, y, y - DEEP / RISERS, 1.0, DARK, 1.0)
			strip(out, a, b, inner, inner + step, y, CONCRETE if i % 2 else CONCRETE.lightened(0.04), 1.0)
			strip(out, a, b, inner, inner + 0.045, y + 0.004, Color("c9b98a"), 1.0)
		_side(out, from, side, true)
		_side(out, to, -side, false)
		# Handrails halfway down, as on every wide flight.
		for part in [0.33, 0.67]:
			var s: float = lerpf(from, to, part)
			var high := edge(s, TOP + 0.1, 0.92)
			var low := edge(s, FOOT, DEEP + 0.92)
			batch("steel").bar(high, low, 0.05, STEEL)
			for k in 4: batch("steel").bar(high.lerp(low, k / 3.0), high.lerp(low, k / 3.0) - Vector3.UP * 0.95, 0.045, STEEL)
	commit("BerlinWideStairs")

## Wall along the end of a flight, with a parapet and a banner towards the hall.
func _side(out: Batch, s: float, open_side: float, inner_wall: bool) -> void:
	var reach := -4.1 if inner_wall else UNDER
	var along: Vector3 = track.direction(s, -8.0)
	along.y = 0.0
	along = along.normalized() * open_side
	var steps := 8
	for i in steps:
		var a := lerpf(TOP - 0.1, reach, float(i) / steps)
		var b := lerpf(TOP - 0.1, reach, float(i + 1) / steps)
		var top := 0.0
		for face in [-1.0, 1.0]:
			var shift: Vector3 = along * 0.09 * face
			out.quad(edge(s, a, DEEP) + shift, edge(s, b, DEEP) + shift, edge(s, b, top) + shift, edge(s, a, top) + shift, along * face, Color("7f8281") if i % 2 else Color("7a7d7c"))
		out.quad(edge(s, a, top) + along * 0.09, edge(s, b, top) + along * 0.09, edge(s, b, top) - along * 0.09, edge(s, a, top) - along * 0.09, Vector3.UP, CONCRETE)
	var end := edge(s, reach)
	if inner_wall: out.quad(end + along * 0.09 + Vector3.UP * DEEP, end - along * 0.09 + Vector3.UP * DEEP, end - along * 0.09, end + along * 0.09, edge(s, reach + 1.0) - end, Color("7a7d7c"))
	# Fence on top with cloth on both sides.
	var first := edge(s, TOP)
	var last := edge(s, minf(reach, RAIL - 0.25))
	var steel := batch("steel")
	for height in [0.12, 1.06]: steel.bar(first + Vector3.UP * height, last + Vector3.UP * height, 0.045, STEEL)
	var posts := maxi(2, roundi(first.distance_to(last) / 1.4))
	for i in posts + 1: steel.bar(first.lerp(last, float(i) / posts), first.lerp(last, float(i) / posts) + Vector3.UP * 1.06, 0.045, STEEL)
	var length := first.distance_to(last)
	var count := maxi(1, floori(length / 2.55))
	for i in count:
		var middle := first.lerp(last, (i + 0.5) / count) + Vector3.UP * 0.60
		var art: Texture2D = FENCE_ART[(i + (0 if inner_wall else 1)) % FENCE_ART.size()]
		for face in [-1.0, 1.0]:
			picture("BerlinStairBanner", art, Transform3D(facing(along * face), middle + along * face * 0.035), Vector2(2.40, 0.80), 0.12)

## Two narrow flights beside a platform at the level of the infield.
func _middle() -> void:
	var out := batch("plain")
	for i in RISERS:
		var y := -(i + 1) * -DEEP / RISERS
		var z0 := top_z - i * 0.30
		var z1 := z0 - 0.30
		for side in [-1.0, 1.0]:
			var inner: float = side * PLATFORM_HALF
			var a := Vector3(inner, y, z0)
			var b := Vector3(_wall_x(z0) * side, y, z0)
			var c := Vector3(_wall_x(z1) * side, y, z1)
			var d := Vector3(inner, y, z1)
			out.quad(a, b, c, d, Vector3.UP, CONCRETE if i % 2 else CONCRETE.lightened(0.04))
			out.quad(a, b, b - Vector3.UP * DEEP / RISERS, a - Vector3.UP * DEEP / RISERS, Vector3.FORWARD, DARK)
			out.quad(a + Vector3.UP * 0.004, b + Vector3.UP * 0.004, b + Vector3(0, 0.004, -0.045), a + Vector3(0, 0.004, -0.045), Vector3.UP, Color("c9b98a"))
	commit("BerlinNarrowStairs")
	var platform := Node3D.new()
	platform.name = "BerlinPlatform"
	add_child(platform)
	out = batch("plain")
	var front := top_z - PLATFORM_LENGTH
	out.block(Transform3D(Basis.IDENTITY, Vector3(0, DEEP, (top_z + front) * 0.5)), Vector3(PLATFORM_HALF * 2.0, -DEEP - 0.002, PLATFORM_LENGTH), Color("848786"))
	out.quad(Vector3(-PLATFORM_HALF, 0.004, top_z), Vector3(PLATFORM_HALF, 0.004, top_z), Vector3(PLATFORM_HALF, 0.004, front), Vector3(-PLATFORM_HALF, 0.004, front), Vector3.UP, Color("2b2e31"))
	var steel := batch("steel")
	for side in [-1.0, 1.0]:
		var x: float = side * (PLATFORM_HALF - 0.05)
		steel.bar(Vector3(x, 1.06, top_z), Vector3(x, 1.06, front), 0.05, STEEL)
		steel.bar(Vector3(x, 0.55, top_z), Vector3(x, 0.55, front), 0.035, STEEL)
		for i in 5: steel.bar(Vector3(x, 0, lerpf(top_z, front, i / 4.0)), Vector3(x, 1.06, lerpf(top_z, front, i / 4.0)), 0.045, STEEL)
	steel.bar(Vector3(-PLATFORM_HALF, 1.06, front), Vector3(PLATFORM_HALF, 1.06, front), 0.05, STEEL)
	commit("BerlinPlatformBlock", platform)
	var art: Texture2D = preload("res://assets/boarding/sechs-tage-berlin-magenta.png")
	picture("BerlinPlatformBanner", art, Transform3D(facing(Vector3.FORWARD), Vector3(0, 0.36, front - 0.03)), Vector2(3.6, 1.2), 0.15, platform)
	for x in [-1.0, 1.0]:
		picture("BerlinPlatformLowBanner", preload("res://assets/boarding/velodrome-boarding-licht.png"), Transform3D(facing(Vector3.FORWARD), Vector3(x * 0.94, -2.35, front - 0.03)), Vector2(1.80, 0.60), 0.1, platform)

## Half the width between the slanting walls beside the narrow stairs, at this z.
func _wall_x(z: float) -> float:
	var before := edge(MIDDLE - INNER, TOP - 1.5)
	for i in 80:
		var p := edge(MIDDLE - INNER, TOP - 1.5 + i * 0.15)
		if p.z <= z: return absf(before.lerp(p, clampf((z - before.z) / (p.z - before.z), 0.0, 1.0)).x) - 0.09
		before = p
	return absf(before.x)

func _cellar() -> void:
	var out := batch("plain")
	var a := MIDDLE - OUTER
	var b := MIDDLE + OUTER
	strip(out, a, b, FOOT - 0.05, UNDER, DEEP, Color("5c5f60"), 1.0)
	# Fills the corner between the end of the narrow stairs and the curved floor.
	out.quad(Vector3(-7.5, DEEP - 0.003, top_z - 4.0), Vector3(7.5, DEEP - 0.003, top_z - 4.0), Vector3(7.5, DEEP - 0.003, top_z - 9.0), Vector3(-7.5, DEEP - 0.003, top_z - 9.0), Vector3.UP, Color("5c5f60"))
	for i in 60: # Ceiling under the strip and the track, and its edge below the rail.
		var s0 := lerpf(a, b, i / 60.0)
		var s1 := lerpf(a, b, (i + 1) / 60.0)
		out.quad(edge(s0, RAIL - 0.12, CEILING), edge(s1, RAIL - 0.12, CEILING), edge(s1, UNDER, CEILING), edge(s0, UNDER, CEILING), Vector3.DOWN, Color("3a3c3d"))
		out.quad(edge(s0, RAIL - 0.12, CEILING), edge(s1, RAIL - 0.12, CEILING), edge(s1, RAIL - 0.12, 0.0), edge(s0, RAIL - 0.12, 0.0), -track.outward(s0), CONCRETE)
		var p := edge((s0 + s1) * 0.5, UNDER)
		if absf(p.x) < PASSAGE_HALF + 0.35: continue
		out.quad(edge(s0, UNDER, DEEP), edge(s1, UNDER, DEEP), edge(s1, UNDER, CEILING), edge(s0, UNDER, CEILING), -track.outward(s0), Color("747877"))
	# Blue lamps on the end walls, a yellow line to walk along.
	var lamps := batch("lamps")
	for side in [-1.0, 1.0]:
		var s: float = MIDDLE + side * OUTER
		var along: Vector3 = track.direction(s, -8.0)
		along.y = 0.0
		along = along.normalized() * -side
		for offset in [-7.6, -5.0]:
			lamps.block(Transform3D(facing(along), edge(s, offset, -2.35) + along * 0.12), Vector3(0.12, 0.62, 0.06), Color("4a7dff"))
	var mouth := batch("plain")
	var z: float = edge(MIDDLE, UNDER).z
	for side in [-1.0, 1.0]:
		mouth.block(Transform3D(Basis.IDENTITY, Vector3(side * (PASSAGE_HALF + 0.3), DEEP, z + 0.12)), Vector3(0.6, CEILING - DEEP, 0.7), Color("e0b52c"))
		for i in 7: mouth.block(Transform3D(Basis.IDENTITY, Vector3(side * (PASSAGE_HALF + 0.3), DEEP + 0.2 + i * 0.38, z + 0.13)), Vector3(0.61, 0.17, 0.70), Color("1d2023"))
	mouth.block(Transform3D(Basis.IDENTITY, Vector3(0, CEILING - 0.36, z + 0.12)), Vector3(PASSAGE_HALF * 2.0, 0.38, 0.7), Color("1c4b9c"))
	commit("BerlinCellar")
	lettering("AUSGANG  ·  TIEFGARAGE", Transform3D(facing(Vector3.BACK), Vector3(0, CEILING - 0.18, z + 0.485)), 0.19, Color.WHITE)
	for side in [-1.0, 1.0]:
		var s: float = MIDDLE - side * 13.0
		var text := "UMKLEIDEN" if side > 0.0 else "SANITÄTER"
		var p := edge(s, UNDER - 0.03, -1.35)
		lettering(text, Transform3D(facing(-track.outward(s)), p), 0.26, Color("e8e6de"))

func _passage() -> void:
	var out := batch("plain")
	var lamps := batch("lamps")
	var start: float = edge(MIDDLE, UNDER).z + 0.1
	var parts := 6
	var w := PASSAGE_HALF
	for i in parts:
		var z0 := lerpf(start, PASSAGE_END, float(i) / parts)
		var z1 := lerpf(start, PASSAGE_END, float(i + 1) / parts)
		out.quad(Vector3(-w, DEEP, z0), Vector3(w, DEEP, z0), Vector3(w, DEEP, z1), Vector3(-w, DEEP, z1), Vector3.UP, Color("55585a"))
		out.quad(Vector3(-w, CEILING, z0), Vector3(w, CEILING, z0), Vector3(w, CEILING, z1), Vector3(-w, CEILING, z1), Vector3.DOWN, Color("7e8180"))
		for side in [-1.0, 1.0]:
			var x: float = side * w
			for band in [[DEEP, DEEP + 1.0, "777a7a"], [DEEP + 1.0, DEEP + 1.18, "1c4b9c"], [DEEP + 1.18, CEILING, "b2b1a9"]]:
				out.quad(Vector3(x, band[0], z0), Vector3(x, band[0], z1), Vector3(x, band[1], z1), Vector3(x, band[1], z0), Vector3(-side, 0, 0), Color(band[2]))
		lamps.block(Transform3D(Basis.IDENTITY, Vector3(0, CEILING - 0.07, (z0 + z1) * 0.5)), Vector3(0.30, 0.06, 1.8), Color("fff3cf"))
	commit("BerlinPassage")
	# The shutter, down.
	var shutter := Node3D.new()
	shutter.name = "BerlinShutter"
	add_child(shutter)
	out = batch("plain")
	for i in 14: out.block(Transform3D(Basis.IDENTITY, Vector3(0, DEEP + i * 0.2, PASSAGE_END + 0.04)), Vector3(w * 2.0, 0.185, 0.05 + 0.02 * (i % 2)), Color("8c9396") if i % 2 else Color("7d8487"))
	commit("BerlinShutterSlats", shutter)
	lettering("RAMPE", Transform3D(Basis.IDENTITY, Vector3(0, -1.55, PASSAGE_END + 0.12)), 0.46, Color("e0b52c"), shutter)

## Some come up, some go down.
func _visitors(crowd: Crowd, density: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1997
	var people := {}
	for i in 26:
		var side := -1.0 if i % 2 else 1.0
		var step := rng.randi_range(1, RISERS - 1)
		var s := MIDDLE + side * rng.randf_range(INNER + 1.6, OUTER - 1.6)
		var facing_out := 1.0 if rng.randf() < 0.5 else -1.0
		if rng.randf() > density + 0.1: continue
		var p := edge(s, TOP + (step + 0.5) * (FOOT - TOP) / RISERS, (step + 1) * DEEP / RISERS)
		Crowd.add_to_group(people, Crowd.STANDING[rng.randi() % Crowd.STANDING.size()], Transform3D(facing(track.outward(s) * facing_out), p), crowd.random_look(rng))
	crowd.emit_group(self, people, "BerlinStairVisitors", [[0, 0.0, 14.0], [1, 14.0, 0.0]])

func _lamps() -> void:
	for spot in [[Vector3(0, -1.0, top_z - 11.0), "ffe0b0", 1.1, 9.0], [Vector3(-10.5, -1.4, top_z - 4.5), "6f95ff", 1.3, 7.5], [Vector3(10.5, -1.4, top_z - 4.5), "6f95ff", 1.3, 7.5]]:
		var lamp := OmniLight3D.new()
		lamp.name = "BerlinCellarLamp"
		lamp.position = spot[0]
		lamp.light_color = Color(spot[1])
		lamp.light_energy = spot[2]
		lamp.omni_range = spot[3]
		lamp.shadow_enabled = false
		add_child(lamp)
