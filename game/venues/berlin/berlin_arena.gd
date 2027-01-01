extends "res://venues/berlin/berlin_build.gd"
## The Velodrom in Berlin: a round hall sunk into the ground, one steep tier on both
## straights, a few rows in the bends and a steel roof like the wheel of a bicycle.
## Sizes and sources: docs/venues/berlin/ontwerp.md. The advertising is our own.
const Infield := preload("res://venues/berlin/berlin_infield.gd")
const Stairs := preload("res://venues/berlin/berlin_stairs.gd")
const Roof := preload("res://venues/berlin/berlin_roof.gd")
const CommentaryBox := preload("res://commentary_box.gd")

const SIX_MAGENTA := preload("res://assets/boarding/sechs-tage-berlin-magenta.png")
const SIX_WHITE := preload("res://assets/boarding/sechs-tage-berlin-weiss.png")
const SIX_NIGHT := preload("res://assets/boarding/sechs-tage-berlin-nacht.png")
const VELODROME_RED := preload("res://assets/boarding/velodrome-boarding-rood.png")
const VELODROME_WHITE := preload("res://assets/boarding/velodrome-boarding-licht.png")
const VELODROME_BLUE := preload("res://assets/boarding/velodrome-boarding.png")
const WIELERPRONO := preload("res://assets/boarding/wielerprono-boarding.png")
const PELOTON := preload("res://assets/boarding/pelotonpredictor-boarding.png")
const WIELERPRAAT := preload("res://assets/boarding/wielerpraat-boarding.png")
const EUROMAX := preload("res://assets/boarding/euromax-boarding.png")
const SJAMPANJE := preload("res://assets/boarding/sjampanje-ivoor.png")
const SJAMPANJE_GREEN := preload("res://assets/boarding/sjampanje-groen.png")
const TOUR := preload("res://assets/boarding/tour-dambiance-vierkant.png")
const KOPWERK := preload("res://assets/kiosks/kopwerk-koffie-boarding.png")
const FRIES := preload("res://assets/kiosks/chasse-patate-boarding.png")

const WALL_R := 64.5 ## Inside of the round outer wall.
const SEATS_R := 61.3 ## Behind the last seats people can still walk around.
const FRONT := 9.35 ## Offset of the first row.
const ROWS := 27
const DEPTH := 0.95
const RISE := 0.345
const SEAT := 0.76
const ROW_STEPS := 300
const AISLES := 20
const CABIN_ROW := 18
## Middle of a print on the wood, length in metres, texture, back colour. The colours sit
## where they do in Berlin: red across the bend with the stairs, three white ones opposite.
const PRINTS := [
	[56.2, 14.6, VELODROME_RED, "d82632"], [30.5, 8.6, SIX_WHITE, ""], [82.0, 9.6, WIELERPRONO, ""],
	[104.0, 9.0, SIX_MAGENTA, ""], [121.0, 9.0, VELODROME_WHITE, ""], [148.0, 8.6, WIELERPRAAT, ""],
	[171.6, 8.4, SIX_WHITE, ""], [181.2, 8.4, SIX_WHITE, ""], [190.8, 8.4, SIX_WHITE, ""],
	[213.5, 8.6, EUROMAX, ""], [229.5, 9.0, VELODROME_RED, "d82632"], [240.5, 8.6, SIX_MAGENTA, ""],
]
## Boarding, panel by panel: texture and width in metres; null stays white.
const BOARDS := [
	[SIX_MAGENTA, 6.0], [null, 2.4], [VELODROME_WHITE, 4.0], [VELODROME_RED, 7.0], [null, 2.4], [WIELERPRONO, 2.7], [KOPWERK, 4.4],
	[null, 2.4], [WIELERPRAAT, 6.4], [SJAMPANJE, 4.4], [null, 2.4], [SIX_NIGHT, 6.0], [FRIES, 4.2], [null, 2.4], [PELOTON, 6.0],
	[VELODROME_BLUE, 5.0], [null, 2.4], [SJAMPANJE_GREEN, 4.4], [TOUR, 3.4], [EUROMAX, 5.4],
]

var crowd: Crowd ## On the infield.
var public: Crowd ## In the stands: the same people, in the dark of the hall.
var infield: Infield
var stairs: Stairs
var roof: Roof
var suite: Node3D
var official: Node3D
var host_game: Node3D
var simple := false
var simple_infield: bool:
	get: return simple
var density := 0.60
var seat_count := 0
var spectator_count := 0
var lights: Array[OmniLight3D] = []
var _standings: Array[Label3D] = []
var _shown := ""
var excitement := 0.12

func build(host: Node3D, profile: Resource, route: RefCounted) -> void:
	name = "BerlinArena"
	host_game = host
	venue = profile
	track = route
	crowd = Crowd.new()
	public = Crowd.new()
	public.material.set_shader_parameter("house_from", 3.0)
	public.material.set_shader_parameter("house_to", 9.5)
	set_meta("venue_id", "berlin")
	_track()
	_boarding()
	_stands()
	_outer_wall()
	stairs = Stairs.new()
	stairs.name = "BerlinStairs"
	add_child(stairs)
	stairs.build(venue, track, crowd, simple, density)
	_floor()
	infield = Infield.new()
	infield.name = "BerlinInfield"
	add_child(infield)
	infield.build(host, venue, track, crowd, stairs, simple, density)
	official = infield.official
	_broadcast()
	_video_wall()
	roof = Roof.new()
	roof.name = "BerlinRoof"
	add_child(roof)
	roof.build(venue, track, simple)
	_lights()
	set_meta("seat_count", seat_count)
	set_meta("spectator_count", spectator_count + infield.spectator_count)

# --- track --------------------------------------------------------------------------------------

func _track() -> void:
	var wood: StandardMaterial3D = mat("f4eee0", 0.62).duplicate()
	var image: Image = preload("res://assets/textures/velodrome_wood_pine.png").get_image()
	if image.is_compressed(): image.decompress()
	image.adjust_bcs(1.10, 0.86, 0.62) # Siberian spruce is paler than the pine of the Vélodrome.
	image.generate_mipmaps()
	wood.albedo_texture = ImageTexture.create_from_image(image)
	wood.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ring("BerlinWood", venue.apron_width_m, venue.track_outer_offset_m, wood)
	ring("BerlinBlueBand", 0.0, venue.apron_width_m, mat("1c4b9c"))
	ring("BerlinBlueFlat", -0.80, 0.02, mat("1c4b9c"), 0.0, -1.0, 0.012, true)
	ring("BerlinSafetyStrip", RAIL - 0.12, -0.70, mat("4a2b23", 0.95), 0.0, -1.0, 0.006, true)
	for line in [[0.20, "22252a"], [0.90, "b3262d"], [2.50, "2a5aa6"]]:
		ring("BerlinTrackLine", venue.apron_width_m + line[0], venue.apron_width_m + line[0] + 0.05, mat(line[1]), 0.0, -1.0, 0.012)
	ring("BerlinFinishWhite", 0.0, venue.track_outer_offset_m, mat("f4f0e6"), -0.36, 0.72, 0.020)
	ring("BerlinFinishBlack", 0.0, venue.track_outer_offset_m, mat("14191d"), -0.02, 0.04, 0.028)
	for i in PRINTS.size(): _print_on_wood(i)

func _print_on_wood(index: int) -> void:
	var item: Array = PRINTS[index]
	var texture: Texture2D = item[2]
	var middle: float = item[0]
	var inner := 3.75
	var outer := 7.95 if index == 0 else 6.95
	var rate: float = track.at(middle + 0.1, 5.4).distance_to(track.at(middle - 0.1, 5.4)) / 0.2
	var span: float = item[1] / rate
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in 48:
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			var along := (i + corner.x) / 48.0
			points.append(track.at(middle + (along - 0.5) * span, lerpf(inner, outer, corner.y)) + Vector3.UP * 0.016)
			uv.append(Vector2(1.0 - along, 1.0 - corner.y))
	var node := surface("BerlinTrackPrint%02d" % (index + 1), points, banner_material(texture, item[1] / (outer - inner)), uv)
	node.set_meta("sponsor_texture", texture.resource_path)
	node.set_meta("middle", middle)

## White boards between track and public, a wooden cap and two steel rails.
func _boarding() -> void:
	var rim: float = venue.track_outer_offset_m
	var total := 0.0
	for board in BOARDS: total += board[1]
	var length := 0.0
	var samples := PackedFloat32Array([0.0])
	for i in 1000: # The outside of the bends is longer than the lap itself.
		length += track.at((i + 1) * venue.lap_length_m / 1000.0, rim).distance_to(track.at(i * venue.lap_length_m / 1000.0, rim))
		samples.append(length)
	var station := func(metres: float) -> float:
		var wanted := fposmod(metres, length)
		var i := samples.bsearch(wanted)
		if i == 0: return 0.0
		return (i - 1 + (wanted - samples[i - 1]) / (samples[i] - samples[i - 1])) * venue.lap_length_m / 1000.0
	var rounds := roundi(length / total)
	var stretch := length / (total * rounds)
	var white := batch("plain")
	var steel := batch("steel")
	var printed := {}
	var at := 0.0
	for i in BOARDS.size() * rounds:
		var board: Array = BOARDS[i % BOARDS.size()]
		var width: float = board[1] * stretch
		if board[0] != null:
			if not printed.has(board[0]): printed[board[0]] = [PackedVector3Array(), PackedVector2Array(), width]
			var steps := maxi(4, ceili(width / 0.6))
			for k in steps:
				for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
					var along := (k + corner.x) / steps
					var s: float = station.call(minf(at + 0.04 + along * (width - 0.08), length - 0.001))
					printed[board[0]][0].append(track.at(s, rim) + Vector3.UP * (0.05 + corner.y * 0.88) - track.outward(s) * 0.025)
					printed[board[0]][1].append(Vector2(1.0 - along, 1.0 - corner.y))
		at += width
	var count := 420
	for i in count:
		var s0: float = venue.lap_length_m * i / count
		var s1: float = venue.lap_length_m * (i + 1) / count
		var a: Vector3 = track.at(s0, rim)
		var b: Vector3 = track.at(s1, rim)
		var out: Vector3 = track.outward(s0)
		var up := Vector3.UP
		white.quad(a, b, b + up * 0.98, a + up * 0.98, -out, Color("eceae4"))
		white.quad(a + out * 0.09 - up * 0.6, b + out * 0.09 - up * 0.6, b + out * 0.09 + up * 0.98, a + out * 0.09 + up * 0.98, out, Color("cfccc4"))
		white.quad(a - out * 0.03 + up * 0.98, b - out * 0.03 + up * 0.98, b + out * 0.12 + up * 0.98, a + out * 0.12 + up * 0.98, up, Color("b98a55"))
		white.quad(a - out * 0.03 + up * 0.93, b - out * 0.03 + up * 0.93, b - out * 0.03 + up * 0.98, a - out * 0.03 + up * 0.98, -out, Color("c4965f"))
		for height in [1.17, 1.42]: steel.bar(a + out * 0.13 + up * height, b + out * 0.13 + up * height, 0.055, Color("b9c0c4"))
		if i % 4 == 0: steel.bar(a + out * 0.13 + up * 0.9, a + out * 0.13 + up * 1.42, 0.05, Color("b9c0c4"))
	commit("BerlinBoarding")
	for texture: Texture2D in printed:
		var item: Array = printed[texture]
		var background := Color("d82632") if texture == VELODROME_RED else Color.WHITE
		surface("BerlinBoard " + texture.resource_path.get_file().get_basename(), item[0], banner_material(texture, item[2] / 0.88, false, background), item[1])

# --- stands -------------------------------------------------------------------------------------

## Front edge of a row. It follows the rim of the track low down and is level at the top.
func row_point(s: float, row: float) -> Vector3:
	var rim: float = track.at(s, venue.track_outer_offset_m).y
	var level: float = track.at(venue.lap_length_m - 1.0, venue.track_outer_offset_m).y
	return edge(s, FRONT + row * DEPTH, level + 0.25 + row * RISE + (rim - level) * (1.0 - row / ROWS))

func _stands() -> void:
	var out := batch("plain")
	var tread := Color("5d6165")
	var riser := Color("4b4f54")
	var lap: float = venue.lap_length_m
	for i in ROW_STEPS:
		var s0 := lap * i / ROW_STEPS
		var s1 := lap * (i + 1) / ROW_STEPS
		var inward: Vector3 = -track.outward((s0 + s1) * 0.5)
		# From the rail to the first row.
		out.quad(edge(s0, 8.36, row_point(s0, 0).y - 0.02), edge(s1, 8.36, row_point(s1, 0).y - 0.02), row_point(s1, 0), row_point(s0, 0), Vector3.UP, tread)
		for row in ROWS:
			var a := row_point(s0, row)
			var b := row_point(s1, row)
			if _r(a) > WALL_R + 1.0 and _r(b) > WALL_R + 1.0: break
			var c := row_point(s0, row + 1)
			var d := row_point(s1, row + 1)
			out.quad(a, b, Vector3(d.x, b.y, d.z), Vector3(c.x, a.y, c.z), Vector3.UP, tread)
			out.quad(Vector3(c.x, a.y, c.z), Vector3(d.x, b.y, d.z), d, c, inward, riser)
			if row == ROWS - 1: # The gallery behind the last row.
				var e := edge(s0, 60.0, c.y)
				var f := edge(s1, 60.0, d.y)
				out.quad(c, d, f, e, Vector3.UP, Color("6d6f6f"))
	commit("BerlinStand")
	_seats()

func _r(p: Vector3) -> float: return Vector2(p.x, p.z).length()

func _seats() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19970123 # The first six-day race in this hall.
	var lap: float = venue.lap_length_m
	var people := {}
	var blocks := {}
	var stairs_strip := batch("plain")
	for row in ROWS:
		var s := 0.0
		while s < lap:
			var here := row_point(s, row + 0.55)
			here.y = row_point(s, row).y
			var pace := maxf(0.6, row_point(s + 0.1, row + 0.5).distance_to(row_point(s - 0.1, row + 0.5)) / 0.2)
			var off := (fposmod(s, lap / AISLES) - lap / AISLES * 0.5) * pace # Metres to the nearest flight of steps.
			var cabin := row >= CABIN_ROW - 1 and row <= CABIN_ROW + 4 and absf(wrapf(s, -lap * 0.5, lap * 0.5)) * pace < 3.5
			if _r(here) < SEATS_R and absf(off) > 0.62 and not cabin:
				var outward: Vector3 = track.outward(s)
				var pose := Basis(Vector3.UP.cross(outward), Vector3.UP, outward)
				var block := int(s / lap * 12.0)
				if not blocks.has(block): blocks[block] = [[] as Array[Transform3D], [] as Array[Transform3D], [] as Array[Color]]
				blocks[block][0].append(Transform3D(pose, here + Vector3.UP * 0.42))
				blocks[block][1].append(Transform3D(pose, here + outward * 0.24 + Vector3.UP * 0.66))
				blocks[block][2].append(Color("252a31").lerp(Color("3a424c"), rng.randf()))
				seat_count += 1
				if rng.randf() < density:
					var variant: String = Crowd.SEATED[public.pick_weighted(rng, Crowd.SEATED_WEIGHTS)]
					Crowd.add_to_group(people, variant, Transform3D(Basis(-pose.x, Vector3.UP, -pose.z), here), public.random_look(rng))
					spectator_count += 1
			s += SEAT / pace
	for row in ROWS: # Lighter steps between the blocks.
		for k in AISLES:
			var middle := lap / AISLES * (k + 0.5)
			var half := 0.55 / maxf(0.6, row_point(middle + 0.1, row).distance_to(row_point(middle - 0.1, row)) / 0.2)
			var a := row_point(middle - half, row)
			var b := row_point(middle + half, row)
			if _r(a) > SEATS_R: break
			var c := row_point(middle - half, row + 1)
			var d := row_point(middle + half, row + 1)
			var up := Vector3.UP * 0.012
			stairs_strip.quad(a + up, b + up, Vector3(d.x, b.y, d.z) + up, Vector3(c.x, a.y, c.z) + up, Vector3.UP, Color("8d8f8c"))
			stairs_strip.quad(a + up * 1.4, b + up * 1.4, a.lerp(c, 0.06) + up * 1.4 - Vector3.UP * (c.y - a.y) * 0.06, b.lerp(d, 0.06) + up * 1.4 - Vector3.UP * (d.y - b.y) * 0.06, Vector3.UP, Color("d8c9a0"))
	commit("BerlinAisles")
	for block: int in blocks:
		instances("BerlinSeats%02d" % block, Vector3(0.50, 0.08, 0.44), blocks[block][0], blocks[block][2])
		instances("BerlinSeatBacks%02d" % block, Vector3(0.50, 0.46, 0.06), blocks[block][1], blocks[block][2])
	_gallery_public(rng, people)
	public.emit_cells(self, people, "BerlinStandPublic", [[1, 0.0, 14.0], [Crowd.FAR_LOD, 14.0, 0.0]] if simple else [[1, 0.0, 30.0], [Crowd.FAR_LOD, 30.0, 0.0]], 15.0)

## Standing behind the last row.
func _gallery_public(rng: RandomNumberGenerator, people: Dictionary) -> void:
	for i in 260:
		var s: float = rng.randf() * venue.lap_length_m
		var p := row_point(s, ROWS)
		p = edge(s, FRONT + ROWS * DEPTH + rng.randf_range(0.5, 1.6), p.y)
		if _r(p) > SEATS_R + 1.4 or rng.randf() > density: continue
		Crowd.add_to_group(people, Crowd.STANDING[rng.randi() % Crowd.STANDING.size()], Transform3D(facing(-track.outward(s)).rotated(Vector3.UP, rng.randf_range(-0.5, 0.5)), p), public.random_look(rng))
		spectator_count += 1

## Concrete, a band of windows below the roof, sixteen pillars and the doors to the foyer.
func _outer_wall() -> void:
	var out := batch("plain")
	var glass := batch("lamps")
	const PARTS := 128
	for i in PARTS:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / PARTS)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / PARTS)
		var inward := -(a + b).normalized()
		for part in [[-0.3, 12.35, WALL_R, "3d4247"], [12.35, 12.55, WALL_R - 0.08, "7d8183"], [14.05, 14.2, WALL_R - 0.08, "7d8183"], [14.2, 18.6, WALL_R, "23272c"]]:
			var up := Vector3.UP
			out.quad(a * part[2] + up * part[0], b * part[2] + up * part[0], b * part[2] + up * part[1], a * part[2] + up * part[1], inward, Color(part[3]))
		var lit := Color("33414c") if (i * 7) % 5 else Color("8b7a55")
		glass.quad(a * WALL_R + Vector3.UP * 12.55, b * WALL_R + Vector3.UP * 12.55, b * WALL_R + Vector3.UP * 14.05, a * WALL_R + Vector3.UP * 14.05, inward, lit)
		out.block(Transform3D(facing(inward), a * (WALL_R - 0.04) + Vector3.UP * 12.5), Vector3(0.14, 1.6, 0.14), Color("50565a"))
	for i in 16:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 0.5) / 16.0)
		var foot := direction * (WALL_R - 1.3)
		for k in 12:
			var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 12.0)
			var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + 1) / 12.0)
			out.quad(foot + a * 0.62, foot + b * 0.62, foot + b * 0.62 + Vector3.UP * 15.2, foot + a * 0.62 + Vector3.UP * 15.2, a + b, Color("767a7b"))
	# Doors on the gallery, with the green sign every hall has.
	for s: float in [230.0, 243.0, 6.0, 19.0, 97.0, 108.0, 119.0, 130.0]:
		var outward: Vector3 = track.outward(s)
		var origin: Vector3 = row_point(s, ROWS)
		var reach := 0.0
		while _r(origin + outward * reach) < WALL_R - 0.12: reach += 0.05
		var p := origin + outward * reach
		out.block(Transform3D(facing(-outward), p), Vector3(2.5, 2.25, 0.12), Color("15181b"))
		glass.block(Transform3D(facing(-outward), p + Vector3.UP * 2.35 - outward * 0.05), Vector3(0.95, 0.32, 0.12), Color("18a558"))
		lettering("AUSGANG", Transform3D(facing(-outward), p + Vector3.UP * 2.51 - outward * 0.125), 0.13, Color.WHITE)
	commit("BerlinOuterWall")
	# Cloth below the windows, two between every pair of pillars.
	var cloths := [SIX_WHITE, WIELERPRONO, VELODROME_BLUE, SIX_MAGENTA, PELOTON, VELODROME_WHITE, EUROMAX, SIX_NIGHT]
	for i in 32:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + (0.27 if i % 2 else 0.73)) / 32.0 + TAU / 32.0)
		if direction.z > 0.94: continue # The big screen hangs there.
		picture("BerlinWallCloth", cloths[(i * 3) % cloths.size()], Transform3D(facing(-direction), direction * (WALL_R - 0.10) + Vector3.UP * 11.4), Vector2(4.8, 1.6), 0.05)

# --- middle -------------------------------------------------------------------------------------

## Floor of the infield, open where the stairs go down.
func _floor() -> void:
	var out := batch("polished")
	var line: PackedVector3Array = stairs.floor_outline()
	for i in line.size():
		out.triangle(Vector3.ZERO, line[i], line[(i + 1) % line.size()], Vector3.UP, Color("26292c"))
	commit("BerlinFloor")

func _broadcast() -> void:
	var outward: Vector3 = track.outward(0.0)
	var p := row_point(0.0, CABIN_ROW + 1.6)
	p.y += 1.25
	var steel := batch("steel")
	steel.block(Transform3D(facing(-outward), p - Vector3.UP * 0.36), Vector3(7.4, 0.32, 4.6), Color("4d555e"))
	for x in [-3.3, 3.3]:
		for z in [-1.9, 1.9]:
			var top := p + facing(-outward) * Vector3(x, -0.3, z)
			steel.bar(top - Vector3.UP * 3.2, top, 0.14, Color("48525b"))
	commit("BerlinBroadcastPlatform")
	suite = CommentaryBox.build_at(self, Transform3D(facing(-outward), p))
	suite.set_speaking(0, true)
	suite.set_speaking(1, true)

## The big screen above the bend opposite the stairs: the standing left, a picture right.
func _video_wall() -> void:
	const SIZE := Vector2(16.4, 4.7)
	var outward := Vector3.BACK
	var pose := Transform3D(facing(-outward), Vector3(0, 10.35, 60.4))
	var frame := batch("plain")
	frame.block(Transform3D(pose.basis, pose.origin - Vector3.UP * (SIZE.y * 0.5 + 0.12) + outward * 0.18), Vector3(SIZE.x + 0.3, SIZE.y + 0.24, 0.32), Color("0c0f13"))
	for x in [-6.0, 0.0, 6.0]: frame.bar(pose.origin + Vector3(x, SIZE.y * 0.5, 0.2), Vector3(x, 15.2, 60.6), 0.10, Color("30363c"))
	var lamps := batch("lamps")
	var left := pose * Transform3D(Basis.IDENTITY, Vector3(-SIZE.x * 0.25, 0, 0.012))
	lamps.block(Transform3D(pose.basis, left.origin - Vector3.UP * SIZE.y * 0.5 + outward * 0.03), Vector3(SIZE.x * 0.5, SIZE.y, 0.02), Color("12315e"))
	lamps.block(Transform3D(pose.basis, left.origin + Vector3.UP * (SIZE.y * 0.5 - 0.72)), Vector3(SIZE.x * 0.5, 0.72, 0.02), Color("c8106e"))
	for i in 6: lamps.block(Transform3D(pose.basis, left.origin + Vector3.UP * (SIZE.y * 0.5 - 1.38 - i * 0.64)), Vector3(SIZE.x * 0.5 - 0.3, 0.56, 0.02), Color("1d4680") if i % 2 == 0 else Color("183b6e"))
	lamps.block(Transform3D(pose.basis, pose.origin + pose.basis.x * SIZE.x * 0.25 - Vector3.UP * SIZE.y * 0.5 + outward * 0.02), Vector3(SIZE.x * 0.5, SIZE.y, 0.02), Color("11161f"))
	commit("BerlinVideoWall")
	lettering("STAND DES RENNENS", left * Transform3D(Basis.IDENTITY, Vector3(0, SIZE.y * 0.5 - 0.36, 0.03)), 0.34, Color.WHITE)
	for i in 6:
		var row := lettering("", left * Transform3D(Basis.IDENTITY, Vector3(-SIZE.x * 0.25 + 0.35, SIZE.y * 0.5 - 1.10 - i * 0.64, 0.03)), 0.28, Color.WHITE)
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_standings.append(row)
	_standings[0].text = "WILLKOMMEN IN BERLIN"
	_standings[1].text = "250 M  ·  45 GRAD  ·  SIBIRISCHE FICHTE"
	picture("BerlinVideoPicture", SIX_NIGHT, pose * Transform3D(Basis.IDENTITY, Vector3(SIZE.x * 0.25, 0, 0.03)), Vector2(SIZE.x * 0.5, SIZE.x * 0.5 / 3.0), 0.9)

func set_ranking(_distances: Array) -> void:
	if not host_game.has_method("_rider_name"): return
	var order: Array[int] = []
	for i in host_game.rider_count: order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return host_game._race_better(a, b))
	var text := PackedStringArray()
	for rank in mini(_standings.size(), order.size()): text.append("%d   %s" % [rank + 1, String(host_game._rider_name(order[rank])).to_upper()])
	if "".join(text) == _shown: return
	_shown = "".join(text)
	for i in _standings.size(): _standings[i].text = text[i] if i < text.size() else ""

# --- light --------------------------------------------------------------------------------------

func _lights() -> void:
	for i in 8:
		var s: float = venue.lap_length_m * (i + 0.5) / 8.0
		var lamp := OmniLight3D.new()
		lamp.name = "BerlinTrackLight%d" % (i + 1)
		lamp.position = track.at(s, 4.0) + Vector3.UP * 8.2
		lamp.light_color = Color("fff4e2")
		lamp.light_energy = venue.track_light_energy
		lamp.omni_range = venue.track_light_range_m
		lamp.omni_attenuation = venue.track_light_attenuation
		lamp.light_specular = venue.track_light_specular
		lamp.shadow_enabled = false
		add_child(lamp)
		lights.append(lamp)

func set_track_lighting_training(training: bool) -> void:
	for lamp in lights: lamp.light_energy = venue.track_light_energy * (0.7 if training else 1.0)
	public.material.set_shader_parameter("house_light", 0.7 if training else 0.24)
	crowd.material.set_shader_parameter("house_light", 0.95 if training else 0.72)

## The public wakes up in the last lap and stands up for the finish.
func _process(delta: float) -> void:
	if host_game == null or not "race_laps" in host_game: return
	var target := 0.12
	var length: float = host_game.race_laps * venue.lap_length_m
	if host_game.finished: target = 0.8
	elif String(host_game.start_state) == "RACING":
		var lead := 0.0
		for distance: float in host_game.distances: lead = maxf(lead, distance)
		target = 1.0 if lead >= length - 60.0 else (0.55 if lead >= length - venue.lap_length_m else 0.25)
	excitement = lerpf(excitement, target, clampf(delta * 1.5, 0.0, 1.0))
	crowd.set_excitement(excitement)
	public.set_excitement(excitement)

## Behind the menus: from the top of the bend, as in the photograph of the hall.
func menu_view() -> Dictionary:
	return {"position": Vector3(2.0, 10.6, -58.6), "target": Vector3(0.0, 0.0, -9.0), "fov": 76.0}
