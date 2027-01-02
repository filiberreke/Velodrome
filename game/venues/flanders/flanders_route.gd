extends "res://venues/roubaix/tour/tour_path.gd"
## The road over the hills between the tracks of Roubaix and Ghent. Axes: x east,
## z south, in metres. Lengths and slopes of the climbs follow the real ones.
const DATA := preload("res://assets/flanders/flanders.res")
const OUT := 0 ## Roubaix - Oude Kwaremont - Paterberg - Koppenberg - Ghent.
const BACK := 1 ## Ghent - Nokereberg - Tiegemberg - Roubaix.
const CARS := 2 ## Vehicles drive on past the door of the track in Ghent.
const SOUTH := 3 ## Straight on where the road out of Ghent bends left: under the railway to the Ardennes.
const CENTRUM := 4 ## Through the old city, past the track: from the bridge to the road out of Ghent.
const DOOR := 5 ## Out of Saint Bavo's, for somebody in a hurry ...
const WETTEREN := 6 ## ... who turns off here.
const AGAIN := 7 ## Before the border: back to the start of the hills.
const NORTH := 8 ## From the Ardennes: the same streets and the same hills, the other way.
const DOOR_IN := 9 ## Somebody brings something back ...
const FROM_WETTEREN := 10 ## ... and comes from there.
const WAY_OUT := 0
const WAY_BACK := 1
const WAY_SOUTH := 2
const WAY_CENTRUM := 3 ## Past the track, and on over the hills. Once on BACK you are on WAY_BACK, see tour_ride.gd.
const WAY_AGAIN := 4 ## The same hills once more.
const WAY_ROUND := 5 ## Nobody rides this one: a whole round of all the hills, for the map and the lists ...
const WAY_GRAND := 6 ## ... and this is the part of Flanders between Roubaix and the Ardennes.
const WAY_NORTH := 7 ## From Villers Pratte through the old city to Roubaix.
const DARK_M := 11.0 ## A tunnel starts this far before its darkness, see BLACK_BEFORE in tour_kit.gd.
const UNDER_M := 46.0 ## From the turn-off to that bridge.
const WEDGE_M := 34.0 ## Between two roads that part or meet there is no room for a verge.
## How the land lies beside a road, only for the Ardennes; see ardennes_valleys.py.
enum {OPEN, LEVEL, BANK, ROCK, VALE, HEATH, MEADOW, SLOPE, SHADE}
const Data := preload("res://venues/flanders/flanders_data.gd")
var data: Data
var south_s := 0.0 ## On BACK.
var city_s := 0.0 ## On OUT: into the old city.
var city_join_s := 0.0 ## On BACK: and out of it.
var again_s := 0.0 ## On BACK: another round.
var again_beside := 0.0 ## Between the two tunnels at the border.
var round_s := 0.0 ## On CENTRUM: here a round begins.
var bavo_s := 0.0 ## On CENTRUM, in front of Saint Bavo's.
var castle_s := 0.0 ## ... and beside the Gravensteen.
var north_c := 0.0 ## Station s of CENTRUM is station north_c - s of NORTH ...
var north_o := 0.0 ## ... and of OUT north_o - s.
var quay := Vector2.ZERO ## Stations of CENTRUM with the Leie on the left.
var drawbridge := {} ## Its section on BACK; the canal passes under the middle.
var wedges: Array[Dictionary] = [] ## {road, side, from, to, other}

## The roads around Villers Pratte (venues/ardennes) are laid out in the same way.
func map() -> Data: return DATA

func _init() -> void:
	data = map()
	for item in data.roads:
		var road := Road.new([])
		road.points = item.points
		road.heights = item.heights
		road.limits = item.limits
		road.length = (road.points.size() - 1) * STEP
		road.sections.assign(item.sections)
		road.directions.resize(road.points.size())
		for i in road.points.size():
			road.directions[i] = (road.points[mini(i + 1, road.points.size() - 1)] - road.points[maxi(i - 1, 0)]).normalized()
		roads.append(road)
	for i in roads.size(): ways[i] = [[i, 0.0, roads[i].length]]
	_connect()
	for i in data.roads.size():
		for item in roads[i].sections:
			if item.key in data.timed: sectors.append({"key": item.key, "road": i, "from": item.from, "to": item.to})
	_diversion()

func _connect() -> void: pass

func _diversion() -> void:
	drawbridge = span(BACK, "drawbridge")
	# Cars keep left where the riders turn right... into the building.
	var plaza := span(OUT, "plaza")
	var leave: float = plaza.from + 34.0
	var ahead := roads[OUT].along(leave)
	var turn := Road.new([[roads[OUT].at(leave), 0], [roads[OUT].at(leave) + ahead * 70.0, 200], [roads[OUT].at(leave) + ahead * 170.0, 0]])
	turn.heights = PackedFloat32Array([roads[OUT].y(leave), roads[OUT].y(leave)])
	turn.sections = [{"key": "plaza", "from": 0.0, "to": turn.length, "half": 3.4, "crr": 0.0, "bank": 0.0}]
	roads.append(turn)
	cars = {"road": OUT, "s": leave, "to": CARS}
	# Out of Ghent: at the end of the straight, before the bend to the left. You see it from afar.
	south_s = span(BACK, "city").from + 243.0
	var on := roads[BACK].along(south_s - 6.0)
	var south := Road.new([[roads[BACK].at(south_s), 0], [roads[BACK].at(south_s) + on * (UNDER_M + 52.0), 0]])
	south.heights = PackedFloat32Array([roads[BACK].y(south_s), roads[BACK].y(south_s)])
	south.sections = [{"key": "city", "from": 0.0, "to": UNDER_M, "half": 3.6, "crr": 0.0, "bank": 0.0}, {"key": "tunnel", "from": UNDER_M, "to": south.length, "half": 3.0, "crr": 0.0, "bank": 0.0}]
	roads.append(south)
	ways[WAY_SOUTH] = [[BACK, 0.0, south_s], [SOUTH, 0.0, south.length]]
	forks = [{"way": WAY_BACK, "s": south_s, "to": WAY_SOUTH, "ahead_left": "TOUR_GENT_FORK_LEFT", "ahead_right": "TOUR_GENT_FORK_RIGHT", "took_left": "TOUR_GENT_TOOK_ROUBAIX", "took_right": "TOUR_GENT_TOOK_ARDENNES"}]
	_parting(SOUTH, BACK, south_s, 1.0, 17.0)
	_old_city()
	_another_round()
	_the_other_way()

## One road that serves both: whoever comes from Roubaix and wants to go on to the Ardennes, and whoever
## wants all the hills again, without the track. It comes out just before the signpost for these two.
func _old_city() -> void:
	city_s = span(OUT, "city").from + 24.0
	city_join_s = 322.0
	var start := roads[OUT].at(city_s)
	var end := roads[BACK].at(city_join_s)
	var road := Road.new([[start, 0], [start + roads[OUT].along(city_s) * 26.0, 24], [Vector2(2142, -3655), 55], [Vector2(2216, -3728), 70], [Vector2(2345, -3766), 90],
		[Vector2(2505, -3780), 110], [Vector2(2632, -3776), 34], [Vector2(2652, -3560), 60], [end - roads[BACK].along(city_join_s) * 42.0, 45], [end, 0]])
	# The street lies on top of the land, and level with the two roads it joins.
	var rough := PackedFloat32Array()
	for i in road.points.size():
		var high := 0.0
		for k in 12: high = maxf(high, land(road.points[i] + Vector2.from_angle(TAU * k / 12.0) * 17.0))
		rough.append(maxf(roads[OUT].y(city_s), high + 0.14) if i * STEP > 60.0 and i * STEP < road.length - 60.0 else roads[OUT].y(city_s))
	for turn in 3: # Never below the land: first wide, then smooth.
		var wide := PackedFloat32Array()
		for i in rough.size():
			var value := 0.0
			var reach := 80 if turn == 0 else 40
			for k in range(maxi(0, i - reach), mini(rough.size(), i + reach + 1), 8): value = maxf(value, rough[k]) if turn == 0 else value + rough[k]
			wide.append(value if turn == 0 else value / float(ceili((mini(rough.size(), i + 41) - maxi(0, i - 40)) / 8.0)))
		rough = wide
	road.heights = rough
	road.sections = [{"key": "centrum", "from": 0.0, "to": road.length, "half": 3.7, "crr": 0.0, "bank": 0.0}]
	_brakes(road)
	roads.append(road)
	city_join_s = beside(CENTRUM, road.length, BACK) # The last step is shorter than half a metre.
	round_s = 64.0 # Where the square begins.
	bavo_s = _near(road, Vector2(2142, -3556))
	castle_s = _near(road, Vector2(2268, -3744))
	quay = Vector2(_near(road, Vector2(2196, -3709)), _near(road, Vector2(2330, -3762)))
	# A door in the west front, 24 m from the road, and the way he takes from there.
	var on := road.along(bavo_s)
	var aside := Vector2(-on.y, on.x)
	var door := road.at(bavo_s) + aside * 24.0
	var out := Road.new([[door, 0], [road.at(bavo_s) + aside * 2.7 + on * 1.0, 7], [road.at(bavo_s + 16.0) + aside * 2.7, 0]])
	out.heights = PackedFloat32Array([road.y(bavo_s), road.y(bavo_s)])
	out.sections = [{"key": "centrum", "from": 0.0, "to": out.length, "half": 1.6, "crr": 0.0, "bank": 0.0}]
	roads.append(out)
	var s := quay.y + 26.0
	on = road.along(s)
	aside = Vector2(-on.y, on.x)
	var away := Road.new([[road.at(s), 0], [road.at(s) + on * 13.0, 9.5], [road.at(s) + on * 15.0 + aside * 42.0, 24], [road.at(s) + on * 52.0 + aside * 78.0, 0]])
	away.heights = PackedFloat32Array([road.y(s), road.y(s + 13.0)])
	away.sections = [{"key": "centrum", "from": 0.0, "to": away.length, "half": 2.6, "crr": 0.0, "bank": 0.0}]
	roads.append(away)
	ways[WAY_GRAND] = [[OUT, 0.0, city_s], [CENTRUM, 0.0, road.length], [BACK, city_join_s, south_s], [SOUTH, 0.0, roads[SOUTH].length]]
	ways[WAY_CENTRUM] = [[OUT, 0.0, city_s], [CENTRUM, 0.0, road.length], [BACK, city_join_s, roads[BACK].length]]
	# In the order in which you meet them; the second one is only for whoever still has to come onto BACK.
	forks.push_front({"way": WAY_CENTRUM, "s": progress_of(BACK, south_s, WAY_CENTRUM), "to": WAY_SOUTH, "ahead_left": "TOUR_GENT_FORK_LEFT", "ahead_right": "TOUR_GENT_FORK_RIGHT", "took_left": "TOUR_GENT_TOOK_ROUBAIX", "took_right": "TOUR_GENT_TOOK_ARDENNES"})
	forks.push_front({"way": WAY_OUT, "s": city_s, "to": WAY_CENTRUM, "side": -1.0, "quiet": true, "ahead_left": "TOUR_CITY_FORK_LEFT", "ahead_right": "TOUR_CITY_FORK_RIGHT", "took_left": "TOUR_CITY_TOOK_CENTRUM", "took_right": "TOUR_CITY_TOOK_TRACK"})
	_parting(CENTRUM, OUT, city_s, -1.0, 16.0)
	_joining(CENTRUM, BACK, city_join_s, -1.0)
	_parting(WETTEREN, CENTRUM, s, 1.0, 13.0)

## Just before the border a second tunnel under the same railway. It comes out where the hills begin.
func _another_round() -> void:
	var mouth: float = roads[BACK].sections[-1].from
	again_s = mouth - 78.0
	var on := roads[BACK].along(again_s)
	var aside := Vector2(-on.y, on.x)
	var start := roads[BACK].at(again_s)
	on = (roads[BACK].at(mouth) - start).normalized()
	aside = Vector2(-on.y, on.x)
	var road := Road.new([[start, 0], [start + on * 18.0, 60], [start + on * 52.0 + aside * 17.0, 60], [start + on * 78.0 + aside * 17.0, 0], [start + on * 130.0 + aside * 17.0, 0]])
	road.heights = PackedFloat32Array([roads[BACK].y(again_s), roads[BACK].y(mouth)])
	var under := 0.0 # Both mouths are in the same wall.
	while (road.at(under) - start).dot(on) < mouth - again_s: under += 0.01
	again_beside = (road.at(under) - start).dot(aside)
	road.sections = [{"key": "border", "from": 0.0, "to": under, "half": 3.5, "crr": 0.0, "bank": 0.0}, {"key": "tunnel", "from": under, "to": road.length, "half": 3.4, "crr": 0.0, "bank": 0.0}]
	roads.append(road)
	ways[WAY_AGAIN] = [[BACK, 0.0, again_s], [AGAIN, 0.0, road.length]]
	ways[WAY_ROUND] = [[CENTRUM, round_s, roads[CENTRUM].length], [BACK, city_join_s, again_s], [AGAIN, 0.0, road.length], [OUT, 0.0, city_s], [CENTRUM, 0.0, round_s]]
	forks.append({"way": WAY_BACK, "s": again_s, "to": WAY_AGAIN, "ahead_left": "TOUR_AGAIN_FORK_LEFT", "ahead_right": "TOUR_AGAIN_FORK_RIGHT", "took_left": "TOUR_AGAIN_TOOK_ROUBAIX", "took_right": "TOUR_AGAIN_TOOK_ROUND"})
	_parting(AGAIN, BACK, again_s, 1.0, 16.9)

## Out of the tunnel from the Ardennes, through the old city from the back to the front, over the bridge
## and then up what you usually come down. Made of the same roads, so everything beside it is there.
func _the_other_way() -> void:
	var raw := PackedVector2Array()
	var high := PackedFloat32Array()
	var list: Array[Dictionary] = []
	var done := 0.0
	for part in [[SOUTH, roads[SOUTH].length - DARK_M, 0.0], [BACK, south_s, city_join_s], [CENTRUM, roads[CENTRUM].length, 0.0], [OUT, city_s, -DARK_M]]:
		var road := roads[part[0]]
		var size: float = part[1] - part[2]
		for i in int(size / STEP):
			raw.append(road.at(part[1] - i * STEP))
			high.append(road.y(maxf(0.0, part[1] - i * STEP)))
		for i in range(road.sections.size() - 1, -1, -1):
			var item := road.sections[i].duplicate()
			var from := maxf(0.0, part[1] - float(item.to))
			var to := minf(size, part[1] - float(item.from)) if i > 0 else size
			if to <= from: continue
			item.from = done + from
			item.to = done + to
			list.append(item)
		if part[0] == CENTRUM: north_c = done + part[1]
		elif part[0] == OUT: north_o = done + part[1]
		done += size
	raw.append(roads[OUT].at(-DARK_M))
	high.append(high[-1])
	var line := _road_along(raw, high)
	list[-1].to = line.length
	line.sections = list
	_brakes(line)
	for i in line.limits.size(): # Steep down over cobbles nobody lets go of the brakes.
		var s := i * STEP
		if line.section(s).crr > 0.0 and line.y(s + 2.0) < line.y(s - 2.0) - 0.20: line.limits[i] = minf(line.limits[i], 14.0)
	roads.append(line)
	ways[WAY_NORTH] = [[NORTH, 0.0, line.length]]
	roads.append(_backwards(roads[DOOR], 0.0, roads[DOOR].length))
	roads.append(_backwards(roads[WETTEREN], 0.0, minf(62.0, roads[WETTEREN].length)))

func _backwards(road: Road, from: float, to: float) -> Road:
	var raw := PackedVector2Array()
	var high := PackedFloat32Array()
	for i in int((to - from) / STEP) + 1:
		raw.append(road.at(to - i * STEP))
		high.append(road.y(to - i * STEP))
	var line := _road_along(raw, high)
	line.sections = [{"key": "centrum", "from": 0.0, "to": line.length, "half": road.sections[0].half, "crr": 0.0, "bank": 0.0}]
	return line

## A road over points that are there already, with their heights; spaced evenly again.
func _road_along(raw: PackedVector2Array, high: PackedFloat32Array) -> Road:
	var line := Road.new([])
	line.points = Road._even(raw)
	line.length = (line.points.size() - 1) * STEP
	var k := 0
	for p in line.points: # Both lists run on together.
		while k < raw.size() - 1 and raw[k + 1].distance_squared_to(p) <= raw[k].distance_squared_to(p): k += 1
		line.heights.append(high[k])
	line.directions.resize(line.points.size())
	for i in line.points.size(): line.directions[i] = (line.points[mini(i + 1, line.points.size() - 1)] - line.points[maxi(i - 1, 0)]).normalized()
	return line

func _near(road: Road, p: Vector2) -> float:
	var best := 0
	for i in road.points.size(): if road.points[i].distance_squared_to(p) < road.points[best].distance_squared_to(p): best = i
	return best * STEP

## Safe speed in the bends of a road that was not baked: brake in time, and no harder than a rider does.
func _brakes(road: Road) -> void:
	for i in road.points.size(): road.limits.append(clampf(sqrt(6.5 / maxf(absf(road.curvature(i * STEP)), 0.001)), 7.0, 40.0))
	for i in range(road.limits.size() - 2, -1, -1): road.limits[i] = minf(road.limits[i], sqrt(road.limits[i + 1] ** 2 + 2.0 * 2.5 * STEP))

## `road` leaves `other` on this side ...
func _parting(road: int, other: int, s: float, side: float, gap := WEDGE_M) -> void:
	var apart := 0.0
	while _distance(road, apart, other) < gap and apart < roads[road].length: apart += 2.0
	wedges.append({"road": road, "side": -side, "from": 0.0, "to": apart, "other": other})
	wedges.append({"road": other, "side": side, "from": s, "to": beside(road, apart, other), "other": road})

## ... or comes onto it from this side.
func _joining(road: int, other: int, s: float, side: float) -> void:
	var close := roads[road].length
	while _distance(road, close, other) < WEDGE_M: close -= 2.0
	wedges.append({"road": road, "side": -side, "from": close, "to": roads[road].length, "other": other})
	wedges.append({"road": other, "side": side, "from": beside(road, close, other), "to": s, "other": road})

## Where `other` ends on `road`, to the centimetre; or you hop when the two become one.
func _meet(road: int, about: float, other: int) -> float:
	var best := INF
	var found := about
	for i in range(-150, 151):
		var gap := at(road, about + i * 0.01).distance_to(at(other, roads[other].length))
		if gap < best:
			best = gap
			found = about + i * 0.01
	return found

func _distance(road: int, s: float, other: int) -> float:
	var p := roads[road].at(s)
	var best := INF
	for i in range(0, roads[other].points.size(), 2): best = minf(best, roads[other].points[i].distance_squared_to(p))
	return sqrt(best)

## Station on `other` beside this one.
func beside(road: int, s: float, other: int) -> float:
	var p := roads[road].at(s)
	var best := 0
	for i in roads[other].points.size():
		if roads[other].points[i].distance_squared_to(p) < roads[other].points[best].distance_squared_to(p): best = i
	return best * STEP

func in_wedge(road: int, s: float, side: float) -> bool:
	for item in wedges:
		if item.road == road and item.side == side and s >= item.from - 0.01 and s <= item.to + 0.01: return true
	return false

func span(road: int, key: String) -> Dictionary:
	for item in roads[road].sections:
		if item.key == key: return item
	return {}

func muddy_verge(road: int) -> bool: return road < CENTRUM and roads[road].sections.size() > 1

## Height of the open land, from the baked map.
func land(p: Vector2) -> float:
	var at := (p - data.origin) / data.grid
	var x := clampi(floori(at.x), 0, data.columns - 2)
	var z := clampi(floori(at.y), 0, data.land.size() / data.columns - 2)
	var i := z * data.columns + x
	return lerpf(lerpf(data.land[i], data.land[i + 1], clampf(at.x - x, 0.0, 1.0)), lerpf(data.land[i + data.columns], data.land[i + data.columns + 1], clampf(at.x - x, 0.0, 1.0)), clampf(at.y - z, 0.0, 1.0))

func bank(road: int, s: float) -> float:
	var list := roads[road].sections
	for i in list.size():
		if s < list[i].to or i == list.size() - 1:
			return lerpf(list[maxi(i - 1, 0)].bank, list[i].bank, smoothstep(0.0, 14.0, s - list[i].from))
	return 0.0

## How far the shaped strip beside the road reaches, before the open land takes over.
func reach(road: int, s: float, lateral: float) -> float:
	if road == BACK and lateral < 0.0 and roads[road].section(s).key == "canal": return 4.6
	if roads[road].section(s).key in ["bridge", "drawbridge"]: return 4.9
	if road == BACK and s > drawbridge.get("from", INF) - 30.0 and s < drawbridge.get("to", -INF) + 30.0: return 7.0 # The ramps.
	if road == SOUTH or road == AGAIN: return 7.0
	return 14.0

func level(road: int, s: float, lateral: float, p: Vector2) -> float:
	var middle := roads[road].y(s) + ROAD_Y
	var away := absf(lateral)
	var half := half_width(road, s)
	if away <= half + 1.0 or road in [CENTRUM, DOOR, WETTEREN, DOOR_IN, FROM_WETTEREN] or road == NORTH and roads[road].section(s).key == "centrum": return middle # The city has a floor of its own.
	var edge := reach(road, s, lateral)
	var y := middle + bank(road, s) * smoothstep(half + 1.2, half + 6.5, away)
	if away <= edge: return y
	return lerpf(y, land(p), smoothstep(edge, edge + 4.0, away))
