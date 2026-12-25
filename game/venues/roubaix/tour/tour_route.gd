extends RefCounted
## Roads outside the Roubaix track, traced from the street map: Avenue de Verdun,
## Rue Robert Schuman, Rue de Lannoy, Espace Charles Crupelandt, Avenue Roger
## Salengro and back in. Local axes of the road gate, in metres: x = riding
## direction of the track at the gate, z = away from the track, y = up.
const STEP := 0.5
const CITY := 0 ## The loop back to the gate.
const HELL := 1 ## The fork: Carrefour de l'Arbre and Trouée d'Arenberg.
const CARS := 2 ## Where vehicles leave the race, just before the track.
const ROAD_Y := 0.015
const RAMP_END := 19.0
const EXIT_X := -16.0 ## Riders leave the track here ...
const EXIT_LANE := 5.98
const JOIN_X := 26.0 ## ... and are back on it here.
const JOIN_LANE := 3.58
## Extra rolling resistance on cobbles, on top of the 0.004 of the road (Crr).
const PAVE := {"crupelandt": 0.006, "arbre": 0.012, "arenberg": 0.017}

class Road extends RefCounted:
	var points := PackedVector2Array()
	var directions := PackedVector2Array()
	var length := 0.0
	var corners := PackedFloat32Array() ## Station closest to each given corner.
	var sections: Array[Dictionary] = []

	func _init(shape: Array) -> void:
		var raw := PackedVector2Array([shape[0][0]])
		for i in range(1, shape.size() - 1):
			var corner: Vector2 = shape[i][0]
			var a: Vector2 = (shape[i - 1][0] - corner).normalized()
			var b: Vector2 = (shape[i + 1][0] - corner).normalized()
			var half: float = a.angle_to(b) * 0.5
			var reach: float = shape[i][1] / maxf(absf(tan(half)), 0.001)
			var from: Vector2 = corner + a * reach
			var to: Vector2 = corner + b * reach
			var middle: Vector2 = corner + (a + b).normalized() * (shape[i][1] / maxf(absf(sin(half)), 0.001))
			var start: float = (from - middle).angle()
			var sweep: float = angle_difference(start, (to - middle).angle())
			var count := maxi(1, ceili(absf(sweep) * shape[i][1] / STEP))
			for k in count + 1:
				raw.append(middle + Vector2.from_angle(start + sweep * k / count) * shape[i][1])
		raw.append(shape[-1][0])
		# Ease in and out of the arcs, as a rider does, then space evenly again.
		points = _even(raw)
		for turn in 2: points = _soften(points, 7)
		points = _even(points)
		length = (points.size() - 1) * STEP
		for i in points.size():
			directions.append((points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized())
		for corner in shape:
			var best := 0
			for i in points.size():
				if points[i].distance_squared_to(corner[0]) < points[best].distance_squared_to(corner[0]): best = i
			corners.append(best * STEP)

	static func _even(line: PackedVector2Array) -> PackedVector2Array:
		var result := PackedVector2Array([line[0]])
		var left := STEP
		for i in line.size() - 1:
			var from := line[i]
			var span := from.distance_to(line[i + 1])
			while span >= left and span > 0.0:
				from = from.move_toward(line[i + 1], left)
				span -= left
				left = STEP
				result.append(from)
			left -= span
		return result

	static func _soften(line: PackedVector2Array, reach: int) -> PackedVector2Array:
		var result := line.duplicate()
		for i in line.size():
			var r := mini(reach, mini(i, line.size() - 1 - i))
			var total := Vector2.ZERO
			for k in range(-r, r + 1): total += line[i + k]
			result[i] = total / (2 * r + 1)
		return result

	func at(s: float) -> Vector2:
		var f := clampf(s / STEP, 0.0, points.size() - 1.001)
		return points[int(f)].lerp(points[int(f) + 1], f - int(f))

	func along(s: float) -> Vector2:
		var f := clampf(s / STEP, 0.0, directions.size() - 1.001)
		return directions[int(f)].lerp(directions[int(f) + 1], f - int(f)).normalized()

	## Positive: the road turns right.
	func curvature(s: float) -> float:
		return along(s - 1.5).angle_to(along(s + 1.5)) / 3.0

	func section(s: float) -> Dictionary:
		for entry in sections:
			if s < entry.to: return entry
		return sections[-1]

var roads: Array[Road] = []
var rim_y := 1.9
var bank := deg_to_rad(12.0)
var fork_s := 0.0 ## On the city loop.
var merge_s := 0.0
var cars_s := 0.0 ## Vehicles go straight on from here.
var strip := Vector2.ZERO ## Espace Crupelandt, start and end.
var maufait_s := 0.0 ## The side street that crosses the strip.
var arbre := Vector2.ZERO
var arenberg := Vector2.ZERO

## Middle of Avenue Roger Salengro; the cobbles lie on its central reservation.
const SALENGRO := Vector2(0.199, 0.980)
static func salengro(z: float) -> Vector2: return Vector2(132.0 + (z + 134.0) * SALENGRO.x / SALENGRO.y, z)
const CARRIAGEWAY := 11.0 ## From the middle to each carriageway.

func _init(rim_height: float, bank_angle: float) -> void:
	rim_y = rim_height
	bank = bank_angle
	var right := Vector2(-SALENGRO.y, SALENGRO.x) * CARRIAGEWAY
	var turn := salengro(20.0) + right
	turn = Vector2(turn.x - (turn.y - 20.0) * SALENGRO.x / SALENGRO.y, 20.0)
	var join_z := lane_z(JOIN_LANE)
	var hairpin := (20.0 - join_z) * 0.5
	roads.append(Road.new([[Vector2(EXIT_X, lane_z(EXIT_LANE)), 0], [Vector2(-5.5, lane_z(EXIT_LANE)), 11], [Vector2(33.5, 36), 28],
		[Vector2(400, 36), 15], [Vector2(397, -128), 60], [Vector2(390, -212), 60], [Vector2(356, -262), 45], [Vector2(343, -441), 120],
		[Vector2(337, -600), 100], [Vector2(312, -668), 50], [Vector2(262, -752), 22], [Vector2(124, -769), 60], [Vector2(45, -735), 30],
		[salengro(-690), 40], [salengro(-352), 60], [salengro(-305) + right, 60], [turn, 14],
		[Vector2(11.4 - hairpin, 20), hairpin - 0.01], [Vector2(11.4 - hairpin, join_z), hairpin - 0.01], [Vector2(JOIN_X, join_z), 0]]))
	var city := roads[CITY]
	fork_s = _nearest(city, Vector2(351.9, -318))
	merge_s = _nearest(city, Vector2(165, -764))
	var start := city.at(fork_s)
	var finish := city.at(merge_s)
	roads.append(Road.new([[start, 0], [start + city.along(fork_s) * 26.0, 24], [Vector2(505, -372), 45], [Vector2(598, -452), 40],
		[Vector2(628, -545), 15], [Vector2(712, -590), 26], [Vector2(600, -985), 40], [Vector2(470, -1030), 60], [Vector2(330, -905), 80],
		[finish - city.along(merge_s) * 42.0, 24], [finish, 0]]))
	# The fork is measured in steps of half a metre; join the city exactly where it ends.
	var tail := roads[HELL].points[-1]
	var around := merge_s
	for i in range(-100, 101):
		if city.at(around + i * 0.02).distance_squared_to(tail) < city.at(merge_s).distance_squared_to(tail): merge_s = around + i * 0.02
	cars_s = city.corners[16] - 26.0
	var leave := city.at(cars_s)
	roads.append(Road.new([[leave, 0], [leave + city.along(cars_s) * 60.0, 200], [leave + city.along(cars_s) * 150.0, 0]]))
	strip.x = _nearest(city, salengro(-660))
	strip.y = strip.x + 300.0
	maufait_s = strip.x + 178.0
	var hell := roads[HELL]
	arbre = Vector2(hell.corners[2] + 25.0, hell.corners[5] - 12.0)
	arenberg = Vector2(hell.corners[5] + 24.0, hell.corners[6] - 22.0)
	_describe()

func _nearest(road: Road, p: Vector2) -> float:
	var best := 0
	for i in road.points.size():
		if road.points[i].distance_squared_to(p) < road.points[best].distance_squared_to(p): best = i
	return best * STEP

## Sections in riding order. half = half the road width, crr = extra rolling resistance.
func _describe() -> void:
	var c := roads[CITY].corners
	var add := func(road: int, to: float, key: String, half: float, crr := 0.0) -> void:
		var list := roads[road].sections
		list.append({"from": list[-1].to if not list.is_empty() else 0.0, "to": to, "key": key, "half": half, "crr": crr})
	add.call(CITY, 34.0, "gate", 2.4)
	add.call(CITY, 62.0, "forecourt", 3.0)
	add.call(CITY, c[3] - 12.0, "verdun", 4.4)
	add.call(CITY, c[9], "schuman", 3.6)
	add.call(CITY, strip.x - 16.0, "lannoy", 4.6)
	add.call(CITY, strip.x, "lannoy", 4.0)
	add.call(CITY, maufait_s, "crupelandt", 3.4, PAVE.crupelandt)
	add.call(CITY, maufait_s + 9.0, "maufait", 3.4)
	add.call(CITY, strip.y, "crupelandt", 3.4, PAVE.crupelandt)
	add.call(CITY, c[16] - 14.0, "salengro", 3.4)
	add.call(CITY, c[17] - 14.0, "entry", 3.2)
	add.call(CITY, roads[CITY].length, "gate", 2.4)
	add.call(HELL, arbre.x, "fields", 3.4)
	add.call(HELL, arbre.y, "arbre", 2.4, PAVE.arbre)
	add.call(HELL, arenberg.x, "fields", 2.6)
	add.call(HELL, arenberg.y, "arenberg", 2.4, PAVE.arenberg)
	add.call(HELL, roads[HELL].length, "fields", 3.2)
	add.call(CARS, roads[CARS].length, "salengro", 3.4)

## Track offset (metres on the banked concrete) to local z; the rim is z = 0.
func lane_z(lane: float) -> float: return -(9.03 - lane) * cos(bank)

## The track continues as a ramp from its rim down to street level.
func ground_y(p: Vector2) -> float:
	if absf(p.x) > 60.0 or p.y > RAMP_END or p.y < -12.0: return ROAD_Y
	if p.y <= 0.0: return rim_y + p.y * tan(bank)
	return lerpf(rim_y, ROAD_Y, smoothstep(0.0, RAMP_END, p.y))

func at(road: int, s: float, lateral := 0.0) -> Vector3:
	var p := roads[road].at(s)
	var d := roads[road].along(s)
	p += Vector2(-d.y, d.x) * lateral
	return Vector3(p.x, ground_y(p) if road == CITY else ROAD_Y, p.y)

func direction(road: int, s: float) -> Vector3:
	var d := roads[road].along(s)
	return Vector3(d.x, 0, d.y)

func curvature(road: int, s: float) -> float: return roads[road].curvature(s)

func right(road: int, s: float) -> Vector3:
	var d := roads[road].along(s)
	return Vector3(-d.y, 0, d.x)

func half_width(road: int, s: float) -> float:
	var list := roads[road].sections
	for i in list.size():
		if s < list[i].to or i == list.size() - 1:
			var width: float = list[i].half
			if i > 0: width = lerpf(list[i - 1].half, width, smoothstep(0.0, 14.0, s - list[i].from))
			return width
	return 3.0

func crr(road: int, s: float) -> float: return roads[road].section(s).crr

## The crown and the beaten verge run easier than the cobbles in between.
func line_factor(road: int, s: float, lateral: float) -> float:
	if crr(road, s) <= 0.0: return 0.0
	var crown := lerpf(0.75, 1.1, smoothstep(0.25, 1.1, absf(lateral)))
	if road != HELL: return crown
	return lerpf(crown, 0.55, smoothstep(-0.55, -0.15, absf(lateral) - half_width(road, s)))

## --- one running distance for everything in the race ---
func total(hell: bool) -> float:
	return roads[CITY].length + (roads[HELL].length - (merge_s - fork_s) if hell else 0.0)

func locate(progress: float, hell: bool) -> Dictionary:
	if not hell or progress < fork_s: return {"road": CITY, "s": progress}
	if progress < fork_s + roads[HELL].length: return {"road": HELL, "s": progress - fork_s}
	return {"road": CITY, "s": progress - roads[HELL].length + merge_s - fork_s}

## Metres from p to the nearest road, for placing houses and trees.
func clearance(p: Vector2, skip := -1, stop := 0.0) -> float:
	var best := INF
	for index in [CITY, HELL, CARS]:
		if index == skip: continue
		var line := roads[index].points
		for i in range(0, line.size(), 6):
			best = minf(best, line[i].distance_squared_to(p))
		if best < stop * stop: break
	return sqrt(best)
