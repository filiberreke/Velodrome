extends RefCounted
## Roads to ride on, shared by the streets of Roubaix, the hills of Flanders and the
## tunnel in Ghent. A road is a line with stations in metres; a way is a chain of
## stretches of roads, so one running distance counts for everybody in the race.
const STEP := 0.5
const ROAD_Y := 0.015

class Road extends RefCounted:
	var points := PackedVector2Array()
	var directions := PackedVector2Array()
	var length := 0.0
	var corners := PackedFloat32Array() ## Station closest to each given corner.
	var sections: Array[Dictionary] = []

	var heights := PackedFloat32Array() ## Empty = level.
	var limits := PackedFloat32Array() ## Safe speed through the bends, when known.

	func _init(shape: Array) -> void:
		if shape.is_empty(): return # Points are filled in by the one who calls.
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

	## Straight on before the first and after the last metre.
	func at(s: float) -> Vector2:
		if s < 0.0: return points[0] + directions[0] * s
		if s > length: return points[-1] + directions[-1] * (s - length)
		var f := clampf(s / STEP, 0.0, points.size() - 1.001)
		return points[int(f)].lerp(points[int(f) + 1], f - int(f))

	func y(s: float) -> float: return _pick(heights, s, 0.0)

	func limit(s: float) -> float: return _pick(limits, s, INF)

	func _pick(values: PackedFloat32Array, s: float, otherwise: float) -> float:
		if values.is_empty(): return otherwise
		var f := clampf(s / STEP, 0.0, values.size() - 1.001)
		return lerpf(values[int(f)], values[int(f) + 1], f - int(f))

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
var ways := {} ## Way -> [[road, from, to], ...] in riding order.
var forks: Array[Dictionary] = [] ## {way, s, to, ahead_left, ahead_right, took_left, took_right}
var sectors: Array[Dictionary] = [] ## Timed stretches: {key, road, from, to}
var cars := {} ## Where vehicles leave the race: {road, s, to}
var more_cars: Array[Dictionary] = [] ## The same, on other roads of this place.

## Height of the ground at p, `lateral` metres from the middle of the road.
func level(_road: int, _s: float, _lateral: float, _p: Vector2) -> float: return ROAD_Y

func ground_y(_p: Vector2) -> float: return ROAD_Y

func at(road: int, s: float, lateral := 0.0) -> Vector3:
	var p := roads[road].at(s)
	var d := roads[road].along(s)
	p += Vector2(-d.y, d.x) * lateral
	return Vector3(p.x, level(road, s, lateral, p), p.y)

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

## Steel bars under your wheels here, 0 to 1: you feel them and you hear them, but they do not slow you down.
func rattle(_road: int, _s: float) -> float: return 0.0

func crr(road: int, s: float) -> float: return roads[road].section(s).crr

## The crown and the beaten verge run easier than the cobbles in between.
func line_factor(road: int, s: float, lateral: float) -> float:
	if crr(road, s) <= 0.0: return 0.0
	var crown := lerpf(0.75, 1.1, smoothstep(0.25, 1.1, absf(lateral)))
	if not muddy_verge(road): return crown
	return lerpf(crown, 0.55, smoothstep(-0.55, -0.15, absf(lateral) - half_width(road, s)))

func muddy_verge(_road: int) -> bool: return true

# --- one running distance for everything in the race ---

func total(way: int) -> float:
	var sum := 0.0
	for part in ways[way]: sum += part[2] - part[1]
	return sum

func locate(progress: float, way: int) -> Dictionary:
	var left := progress
	var parts: Array = ways[way]
	for i in parts.size():
		var span: float = parts[i][2] - parts[i][1]
		if left < span or i == parts.size() - 1: return {"road": parts[i][0], "s": parts[i][1] + left}
		left -= span
	return {}

## Running distance of a station; INF when this way does not pass there.
func progress_of(road: int, s: float, way: int) -> float:
	var sum := 0.0
	for part in ways[way]:
		if part[0] == road and s >= part[1] - 0.01 and s <= part[2] + 0.01: return sum + s - part[1]
		sum += part[2] - part[1]
	return INF

## Metres from p to the nearest road, for placing houses and trees.
func clearance(p: Vector2, skip := -1, stop := 0.0) -> float:
	var best := INF
	for index in roads.size():
		if index == skip: continue
		var line := roads[index].points
		for i in range(0, line.size(), 6):
			best = minf(best, line[i].distance_squared_to(p))
		if best < stop * stop: break
	return sqrt(best)
