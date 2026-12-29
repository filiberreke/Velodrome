extends "res://venues/roubaix/tour/tour_path.gd"
## The road over the hills between the tracks of Roubaix and Ghent. Axes: x east,
## z south, in metres. Lengths and slopes of the climbs follow the real ones.
const DATA := preload("res://assets/flanders/flanders.res")
const OUT := 0 ## Roubaix - Oude Kwaremont - Paterberg - Koppenberg - Ghent.
const BACK := 1 ## Ghent - Nokereberg - Tiegemberg - Roubaix.
const CARS := 2 ## Vehicles drive on past the door of the track in Ghent.
const SOUTH := 3 ## Straight on where the road out of Ghent bends left: under the railway to the Ardennes.
const WAY_OUT := 0
const WAY_BACK := 1
const WAY_SOUTH := 2
const UNDER_M := 46.0 ## From the turn-off to that bridge.
const WEDGE_M := 34.0 ## Between two roads that part or meet there is no room for a verge.
## How the land lies beside a road, only for the Ardennes; see ardennes_valleys.py.
enum {OPEN, LEVEL, BANK, ROCK, VALE, HEATH, MEADOW}
const Data := preload("res://venues/flanders/flanders_data.gd")
var data: Data
var south_s := 0.0 ## On BACK.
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

## `road` leaves `other` on this side ...
func _parting(road: int, other: int, s: float, side: float, gap := WEDGE_M) -> void:
	var apart := 0.0
	while _distance(road, apart, other) < gap: apart += 2.0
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

func muddy_verge(road: int) -> bool: return roads[road].sections.size() > 1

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
	if road == SOUTH: return 7.0
	return 14.0

func level(road: int, s: float, lateral: float, p: Vector2) -> float:
	var middle := roads[road].y(s) + ROAD_Y
	var away := absf(lateral)
	var half := half_width(road, s)
	if away <= half + 1.0: return middle
	var edge := reach(road, s, lateral)
	var y := middle + bank(road, s) * smoothstep(half + 1.2, half + 6.5, away)
	if away <= edge: return y
	return lerpf(y, land(p), smoothstep(edge, edge + 4.0, away))
