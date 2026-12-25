extends "res://venues/roubaix/tour/tour_path.gd"
## The road over the hills between the tracks of Roubaix and Ghent. Axes: x east,
## z south, in metres. Lengths and slopes of the climbs follow the real ones.
const DATA := preload("res://assets/flanders/flanders.res")
const OUT := 0 ## Roubaix - Oude Kwaremont - Paterberg - Koppenberg - Ghent.
const BACK := 1 ## Ghent - Nokereberg - Tiegemberg - Roubaix.
const CARS := 2 ## Vehicles drive on past the door of the track in Ghent.
const WAY_OUT := 0
const WAY_BACK := 1
const Data := preload("res://venues/flanders/flanders_data.gd")
var data: Data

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
	# Cars keep left where the riders turn right... into the building.
	var plaza := span(OUT, "plaza")
	var leave: float = plaza.from + 34.0
	var ahead := roads[OUT].along(leave)
	var turn := Road.new([[roads[OUT].at(leave), 0], [roads[OUT].at(leave) + ahead * 70.0, 200], [roads[OUT].at(leave) + ahead * 170.0, 0]])
	turn.heights = PackedFloat32Array([roads[OUT].y(leave), roads[OUT].y(leave)])
	turn.sections = [{"key": "plaza", "from": 0.0, "to": turn.length, "half": 3.4, "crr": 0.0, "bank": 0.0}]
	roads.append(turn)
	cars = {"road": OUT, "s": leave, "to": CARS}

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
	if roads[road].section(s).key == "bridge": return 4.9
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
