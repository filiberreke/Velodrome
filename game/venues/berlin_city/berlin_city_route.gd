extends "res://venues/roubaix/tour/tour_path.gd"
## An evening round of Berlin, five kilometres long. The order of the sights is the real one,
## the distances are not. Axes: x east, z south, in metres; the Brandenburger Tor is the origin.
## The road starts and ends in Villers Pratte: ardennes_route.gd holds the other two ends.
## One street and one tunnel lead there, for both directions; the round passes its end.
##   IN    out of the Tiergarten tunnel, and right onto the round
##   ROUND Zoo - Siegessäule - Brandenburger Tor - Unter den Linden - Fernsehturm - Karl-Marx-Allee
##         - Prenzlauer Berg - Velodrom - East Side Gallery - Oberbaumbrücke - Kreuzberg
##         - Checkpoint Charlie - Potsdamer Platz
##   OUT   right off the round, just before the place where IN comes in: the same street, the same tunnel
##   VELODROM  the drive on the right, down under the edge of the roof and into the stadium
##   FROM_VELODROM  the same drive back up, and right again onto the round
##   AHEAD where the vehicles go when you turn off to the stadium: straight on
const IN := 0
const ROUND := 1
const OUT := 2
const VELODROM := 3
const FROM_VELODROM := 4
const AHEAD := 5
const WAY_ROUND := 0 ## Around and around; tour_ride puts you back a lap where nobody notices.
const WAY_OUT := 1 ## One lap, and then home.
const WAY_VELODROM := 2 ## Into the stadium.
const WAY_FROM_VELODROM := 3 ## Out of it, and around: see tour_ride._count_berlin().
const WAY_FROM_HOME := 4 ## Out of it and off to Villers Pratte.
const WAY_CIRCLE := 5 ## From the stadium to the stadium; only to measure and to draw it.
const LANTERN_M := 30.0 ## Street lamps stand at every multiple of this; the road is lit by the same rule.
const UNDER := 46.0 ## Metres of tunnel before the story moves on.
const CUT_M := 17.0 ## The drive of the Velodrom goes down between two walls, over this many metres ...
const DROP := 1.5 ## ... and this deep, to get in under the edge of the roof.
const LINE_M := 4.0 ## The line of a lap lies this far before the turn-off to Villers Pratte.
const ARCH := Vector2(-150, 352) ## Mouth of the tunnel, in the south face of the S-Bahn viaduct.
const BEND := 27.0 ## Radius of the corner between that street and the round.
const STERN := Vector2(-420, 0) ## Middle of the Großer Stern.
const TOWER := Vector2(486, 12) ## The Fernsehturm.
const HALL := Vector2(1052, -212) ## The roof of the Velodrom, 142 m across.
const HALL_R := 71.0
const RIVER := Vector2(1072, 1142) ## Banks of the Spree, west and east.
const HILL := 4.6 ## Height of Prenzlauer Berg. It is called a mountain here.
const HUMP := 3.4 ## Height of the Oberbaumbrücke above the streets.
const WEST := 479.2 ## The Zoo lies as far away as it takes to make the round 5000 m.
## Corners of the round: place, radius of the bend.
const SHAPE := [[Vector2(-190, 400), 0], [Vector2(-WEST, 400), 44], [Vector2(-WEST - 34, 336), 38], [Vector2(-WEST - 152, 330), 40], [Vector2(-WEST - 208, 236), 60], [Vector2(-WEST - 208, 0), 24],
	[Vector2(-467, 0), 20], [Vector2(-446, 37), 30], [Vector2(-394, 37), 30], [Vector2(-373, 0), 20],
	[Vector2(345, 0), 90], [Vector2(446, -70), 90], [Vector2(944, -70), 26], [Vector2(944, -330), 30], [Vector2(1166, -330), 32], [Vector2(1166, 395), 27],
	[Vector2(960, 395), 160], [Vector2(850, 424), 160], [Vector2(660, 424), 120], [Vector2(560, 400), 120], [Vector2(-190, 400), 0]]

var round_m := 0.0 ## Length of one lap.
var in_m := 0.0 ## From the start, in the tunnel, to the round.
var fork_s := 0.0 ## On the round: to the tunnel.
var line_s := 0.0 ## Where a lap is timed, just before that fork: metres after the start of the round, so below zero.
var shared_m := 0.0 ## This far from the end OUT is the same street as IN.
var tor_s := 0.0 ## Under the Brandenburger Tor.
var velodrom_s := 0.0 ## Where the drive of the Velodrom leaves the round ...
var join_s := 0.0 ## ... and where it comes back.
var velodrom := Transform3D.IDENTITY ## Its mouth, under the edge of the roof. -z leads inwards.
var bridge := Vector2.ZERO ## From bank to bank, on the round.

func _init() -> void:
	var deep := ARCH - Vector2(0, UNDER)
	var corner := Vector2(ARCH.x, 400)
	roads.append(Road.new([[deep, 0], [corner, BEND], [SHAPE[0][0], 0]]))
	roads.append(Road.new(SHAPE))
	var round := roads[ROUND]
	fork_s = _nearest(round, corner + Vector2(BEND + 3.0, 0))
	var start := round.at(fork_s)
	roads.append(Road.new([[start, 0], [corner, BEND], [deep, 0]]))
	while absf(roads[OUT].at(roads[OUT].length - shared_m).x - ARCH.x) < 0.02: shared_m += STEP
	tor_s = _nearest(round, Vector2.ZERO)
	velodrom_s = _nearest(round, Vector2(1004, -330))
	start = round.at(velodrom_s)
	var corner_hall := Vector2(HALL.x, -330)
	var deep_hall := Vector2(HALL.x, HALL.y - HALL_R + UNDER)
	roads.append(Road.new([[start, 0], [corner_hall, 30], [deep_hall, 0]]))
	join_s = _nearest(round, Vector2(1096, -330))
	roads.append(Road.new([[deep_hall, 0], [corner_hall, 27], [round.at(join_s), 0]]))
	roads.append(Road.new([[roads[VELODROM].at(2.0), 0], [Vector2(1166, -330), 32], [Vector2(1166, -170), 0]]))
	bridge = Vector2(_nearest(round, Vector2(RIVER.y, 395)), _nearest(round, Vector2(RIVER.x, 395)))
	_describe()
	_shape_heights()
	for road in roads: _brakes(road)
	var gate := roads[VELODROM]
	velodrom = Transform3D(Basis.looking_at(direction(VELODROM, gate.length - UNDER)), at(VELODROM, gate.length - UNDER))
	cars = {"road": VELODROM, "s": 2.0, "to": AHEAD}
	# Roads are laid in steps of half a metre; the last step ends exactly where the next road begins.
	round_m = round.length + round.points[-1].distance_to(round.points[0])
	in_m = roads[IN].length + roads[IN].points[-1].distance_to(round.points[0])
	# From this line to the same line is one lap. In the street from the tunnel there is one as well,
	# just as far before the round: the first lap is as long as all the others.
	line_s = fork_s - LINE_M - round_m
	var up_m := roads[FROM_VELODROM].length + roads[FROM_VELODROM].points[-1].distance_to(round.at(join_s))
	ways = {WAY_ROUND: [[IN, 0.0, in_m], [ROUND, 0.0, round_m], [ROUND, 0.0, round_m]],
		WAY_OUT: [[IN, 0.0, in_m], [ROUND, 0.0, fork_s], [OUT, 0.0, roads[OUT].length]],
		WAY_VELODROM: [[IN, 0.0, in_m], [ROUND, 0.0, velodrom_s], [VELODROM, 0.0, gate.length]],
		WAY_FROM_VELODROM: [[FROM_VELODROM, 0.0, up_m], [ROUND, join_s, round_m], [ROUND, 0.0, round_m]],
		WAY_FROM_HOME: [[FROM_VELODROM, 0.0, up_m], [ROUND, join_s, fork_s], [OUT, 0.0, roads[OUT].length]],
		WAY_CIRCLE: [[FROM_VELODROM, 0.0, up_m], [ROUND, join_s, round_m], [ROUND, 0.0, velodrom_s], [VELODROM, 0.0, gate.length]]}
	forks = [{"way": WAY_ROUND, "s": in_m + velodrom_s, "to": WAY_VELODROM, "ahead_left": "TOUR_VELODROM_FORK_LEFT", "ahead_right": "TOUR_VELODROM_FORK_RIGHT", "took_left": "TOUR_VELODROM_TOOK_CITY", "took_right": "TOUR_VELODROM_TOOK_HALL"}]
	for item in [[WAY_ROUND, WAY_OUT], [WAY_FROM_VELODROM, WAY_FROM_HOME]]:
		forks.append({"way": item[0], "s": progress_of(ROUND, fork_s, item[0]), "to": item[1], "ahead_left": "TOUR_BERLIN_FORK_LEFT", "ahead_right": "TOUR_BERLIN_FORK_RIGHT", "took_left": "TOUR_BERLIN_TOOK_LAP", "took_right": "TOUR_BERLIN_TOOK_HOME"})
	sectors = [{"key": "juni", "road": ROUND, "from": _nearest(round, Vector2(-344, 0)), "to": tor_s},
		{"key": "allee", "road": ROUND, "from": span("allee").from + 24.0, "to": span("allee").to - 38.0},
		{"key": "charlie", "road": ROUND, "from": _nearest(round, Vector2(628, 416)), "to": _nearest(round, Vector2(338, 400))}]

## Running distance where the round itself began for this rider; below zero when that was behind the
## stadium. Add a station of the round to it, and you know when somebody passes there.
func lap_start(way: int) -> float: return in_m if ways[way][0][0] == IN else float(ways[way][0][2]) - join_s

## The turn-off to Villers Pratte, as running distance; INF when this way does not pass there.
func home_fork(way := WAY_ROUND) -> float:
	for fork in forks: if fork.way == way and fork.to in [WAY_OUT, WAY_FROM_HOME]: return fork.s
	return INF

## Metres between the same spot on two laps.
func lap(_way: int) -> float: return round_m

func _nearest(road: Road, p: Vector2) -> float:
	var best := 0
	for i in road.points.size():
		if road.points[i].distance_squared_to(p) < road.points[best].distance_squared_to(p): best = i
	return best * STEP

## Sections in riding order. half = half the road width, crr = extra rolling resistance.
func _describe() -> void:
	var round := roads[ROUND]
	var add := func(road: int, to: float, key: String, half: float, crr := 0.0) -> void:
		var list := roads[road].sections
		list.append({"from": list[-1].to if not list.is_empty() else 0.0, "to": to, "key": key, "half": half, "crr": crr})
	var by := func(x: float, z: float) -> float: return _nearest(round, Vector2(x, z))
	add.call(IN, UNDER, "tunnel", 3.4)
	add.call(IN, roads[IN].length, "viaduct", 3.8)
	add.call(ROUND, by.call(-338, 400), "viaduct", 4.2)
	add.call(ROUND, by.call(-WEST - 208, 120), "zoo", 2.9)
	add.call(ROUND, by.call(-490, 0), "juni", 4.4)
	add.call(ROUND, by.call(-350, 0), "stern", 4.4)
	add.call(ROUND, by.call(-34, 0), "juni", 4.8)
	add.call(ROUND, by.call(14, 0), "tor", 2.7)
	add.call(ROUND, by.call(334, 0), "linden", 4.4)
	add.call(ROUND, by.call(566, -70), "alex", 4.4)
	add.call(ROUND, by.call(930, -70), "allee", 4.8)
	add.call(ROUND, by.call(944, -128), "kiez", 4.0)
	add.call(ROUND, by.call(944, -262), "berg", 3.6, 0.005)
	add.call(ROUND, by.call(1166, -168), "velodrom", 4.2)
	add.call(ROUND, by.call(1166, 96), "kiez", 4.0)
	add.call(ROUND, by.call(1166, 344), "gallery", 4.4)
	add.call(ROUND, by.call(1030, 395), "bridge", 3.8)
	add.call(ROUND, by.call(640, 422), "kreuzberg", 3.9)
	add.call(ROUND, by.call(196, 400), "mitte", 4.2)
	add.call(ROUND, by.call(-60, 400), "platz", 4.6)
	add.call(ROUND, round.length, "viaduct", 4.2)
	add.call(OUT, roads[OUT].length - UNDER, "viaduct", 3.8)
	add.call(OUT, roads[OUT].length, "tunnel", 3.4)
	add.call(VELODROM, roads[VELODROM].length - UNDER - CUT_M, "drive", 4.2)
	add.call(VELODROM, roads[VELODROM].length - UNDER, "cut", 3.5)
	add.call(VELODROM, roads[VELODROM].length, "tunnel", 3.4)
	add.call(FROM_VELODROM, UNDER, "tunnel", 3.4)
	add.call(FROM_VELODROM, UNDER + CUT_M, "cut", 3.5)
	add.call(FROM_VELODROM, roads[FROM_VELODROM].length, "drive", 4.2)
	add.call(AHEAD, roads[AHEAD].length, "ahead", 4.2)

## Two gentle slopes in a flat city: Prenzlauer Berg, and the hump of the bridge.
func _shape_heights() -> void:
	for road in roads:
		road.heights.resize(road.points.size())
		road.heights.fill(0.0)
	var round := roads[ROUND]
	var up := _nearest(round, Vector2(944, -122))
	var top := _nearest(round, Vector2(944, -268))
	var down := _nearest(round, Vector2(1166, -160))
	var foot := _nearest(round, Vector2(1166, 60))
	for i in round.points.size():
		var s := i * STEP
		var y := HILL * _ease(up, top, s) * (1.0 - _ease(down, foot, s))
		y += HUMP * _ease(bridge.x - 70.0, bridge.x + 20.0, s) * (1.0 - _ease(bridge.y - 20.0, bridge.y + 84.0, s))
		round.heights[i] = y
	roads[AHEAD].heights.fill(HILL)
	for index in [VELODROM, FROM_VELODROM]: # Down on the way in, up on the way out: the same slope.
		var road := roads[index]
		for i in road.points.size():
			var deep := i * STEP if index == FROM_VELODROM else road.length - i * STEP
			road.heights[i] = HILL - DROP * (1.0 - _ease(UNDER - 2.0, UNDER + CUT_M, deep))

## A slope that starts and ends softly but is even in between, as roads are.
func _ease(from: float, to: float, s: float) -> float:
	var t := clampf((s - from) / (to - from), 0.0, 1.0)
	const SOFT := 0.22
	if t < SOFT: return t * t / (2.0 * SOFT * (1.0 - SOFT))
	if t > 1.0 - SOFT: return 1.0 - (1.0 - t) * (1.0 - t) / (2.0 * SOFT * (1.0 - SOFT))
	return (t - SOFT * 0.5) / (1.0 - SOFT)

## Safe speed through the bends, and in time before them: as in make_flanders.py.
func _brakes(road: Road) -> void:
	road.limits.resize(road.points.size())
	for i in range(road.points.size() - 1, -1, -1):
		var safe := minf(sqrt(7.5 / maxf(absf(road.curvature(i * STEP)), 0.0001)), 40.0)
		road.limits[i] = safe if i == road.points.size() - 1 else minf(safe, sqrt(road.limits[i + 1] * road.limits[i + 1] + 2.0 * 3.5 * STEP))

func span(key: String, nth := 0, road := ROUND) -> Dictionary:
	for item in roads[road].sections:
		if item.key != key: continue
		if nth == 0: return item
		nth -= 1
	return {}

func level(road: int, s: float, _lateral: float, _p: Vector2) -> float: return roads[road].y(s) + ROAD_Y

func muddy_verge(_road: int) -> bool: return false
