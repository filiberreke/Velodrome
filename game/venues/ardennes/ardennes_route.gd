extends "res://venues/flanders/flanders_route.gd"
## The roads around Villers Pratte, somewhere near Stavelot, where the Vélodrome stands.
## OUT comes from Ghent: Remouchamps - La Redoute - Rosier - Villers Pratte. BACK goes to
## Ghent over the Stockeu and the Roche-aux-Faucons. LOOP is the plateau between the
## Stockeu and the Rosier, for whoever rides the round of Liège: out of the Vélodrome and in again.
## VALLEY is the railway of long ago: the flat way to Ghent, around the Stockeu. FLAT leaves
## before the Roche-aux-Faucons and follows the river back to town, for whoever wants to ride on.
const ARDENNES := preload("res://assets/ardennes/ardennes.res")
const LOOP := 2
const VALLEY := 3
const FLAT := 4 ## The river road, through the industrial estate back into town.
const GATE := 5 ## From there into the Vélodrome.
const DRIVE := 6 ## Here CARS is the road past the Vélodrome.
const SIDE_STREET := 7 ## ... this one lies just before the tunnel to Ghent ...
const PARKING := 8 ## ... and this one before the east gate.
const WAY_LOOP := 2
const WAY_VALLEY := 3
const WAY_FLAT := 4 ## Through the valley and around, lap after lap.
const WAY_GATE := 5 ## The same, into the stadium.
const WAY_HILLS := 6 ## Over the Stockeu and then the river road.
const WAY_HILLS_GATE := 7
const METRO := 9 ## Right in town, into the only metro line of Villers Pratte: to Berlin ...
const FROM_METRO := 10 ## ... and back out of the same door, up to the road into the Vélodrome.
const YARD := 11 ## There the vehicles leave you.
const WAY_BERLIN := 8
const WAY_FROM_BERLIN := 9
const METRO_M := 46.0 ## From the turn-off to its door.
const TO_GENT := [WAY_BACK, WAY_VALLEY] ## Ways that end in the tunnel to Ghent.
const IN_TOWN := [WAY_FLAT, WAY_GATE, WAY_HILLS, WAY_HILLS_GATE] ## Ways along the river road.
const GRID_M := 3.0 ## Length of a cattle grid, at both ends of the safari park.
const CHOOSE_M := 70.0 ## Before that tunnel: which lane, to the track or through the city?
const LEG_HOME := {WAY_GATE: "flat", WAY_HILLS_GATE: "hills", WAY_FROM_BERLIN: "berlin"} ## Their times are taken round by round.
var fork_s := 0.0 ## On BACK.
var join_s := 0.0 ## On OUT.
var valley_s := 0.0 ## On BACK: left of the Stockeu.
var valley_join_s := 0.0 ## On BACK as well, below the descent.
var flat_s := 0.0 ## On BACK: the way home along the river.
var gate_s := 0.0 ## On FLAT: straight on into the stadium.
var lap_in := 0.0 ## On BACK: here another lap begins.
var park := Vector2.ZERO ## On FLAT: the safari park, from the first cattle grid to the last.
var metro_s := 0.0 ## On BACK: to Berlin.
var metro_join_s := 0.0 ## On OUT: from Berlin.

func map() -> Data: return ARDENNES

func _connect() -> void:
	fork_s = data.marks.fork
	join_s = data.marks.join
	join_s = _meet(OUT, data.marks.join, LOOP)
	valley_s = data.marks.valley
	valley_join_s = _meet(BACK, data.marks.valley_join, VALLEY)
	flat_s = data.marks.flat
	gate_s = data.marks.gate
	park = Vector2(data.marks.safari, data.marks.safari_end)
	lap_in = _meet(BACK, data.marks.lap_in, FLAT)
	ways[WAY_VALLEY] = [[BACK, 0.0, valley_s], [VALLEY, 0.0, roads[VALLEY].length], [BACK, valley_join_s, roads[BACK].length]]
	ways[WAY_LOOP] = [[BACK, 0.0, fork_s], [LOOP, 0.0, roads[LOOP].length], [OUT, join_s, roads[OUT].length]]
	# Home along the river, by the valley or over the Stockeu: into the stadium, or once more around.
	for item in [[WAY_FLAT, [[BACK, 0.0, valley_s], [VALLEY, 0.0, roads[VALLEY].length], [BACK, valley_join_s, flat_s]]], [WAY_HILLS, [[BACK, 0.0, flat_s]]]]:
		ways[item[0]] = item[1] + [[FLAT, 0.0, roads[FLAT].length], [BACK, lap_in, valley_s], [VALLEY, 0.0, roads[VALLEY].length]]
		ways[item[0] + 1] = item[1] + [[FLAT, 0.0, gate_s], [GATE, 0.0, roads[GATE].length]]
	forks = [{"way": WAY_BACK, "s": valley_s, "to": WAY_VALLEY, "side": -1.0, "ahead_left": "TOUR_VALLEY_FORK_LEFT", "ahead_right": "TOUR_VALLEY_FORK_RIGHT", "took_left": "TOUR_VALLEY_TOOK_VALLEY", "took_right": "TOUR_VALLEY_TOOK_STOCKEU"},
		{"way": WAY_BACK, "s": fork_s, "to": WAY_LOOP, "ahead_left": "TOUR_ARD_FORK_LEFT", "ahead_right": "TOUR_ARD_FORK_RIGHT", "took_left": "TOUR_ARD_TOOK_GENT", "took_right": "TOUR_ARD_TOOK_LOOP"}]
	for item in [[WAY_BACK, WAY_HILLS], [WAY_VALLEY, WAY_FLAT]]:
		forks.append({"way": item[0], "s": progress_of(BACK, flat_s, item[0]), "to": item[1], "side": -1.0, "ahead_left": "TOUR_FLAT_FORK_LEFT", "ahead_right": "TOUR_FLAT_FORK_RIGHT", "took_left": "TOUR_FLAT_TOOK_FLAT", "took_right": "TOUR_FLAT_TOOK_FAUCONS"})
	for item in [WAY_HILLS, WAY_FLAT]:
		forks.append({"way": item, "s": progress_of(FLAT, gate_s, item), "to": item + 1, "ahead_left": "TOUR_GATE_FORK_LEFT", "ahead_right": "TOUR_GATE_FORK_RIGHT", "took_left": "TOUR_GATE_TOOK_LAP", "took_right": "TOUR_GATE_TOOK_STADIUM"})
	# The loop leaves BACK on its right, and comes onto OUT from the right.
	_parting(LOOP, BACK, fork_s, 1.0)
	_joining(LOOP, OUT, join_s, 1.0)
	# The railway leaves BACK on its left, and comes in again from the left; so does the river road.
	_parting(VALLEY, BACK, valley_s, -1.0)
	_joining(VALLEY, BACK, valley_join_s, -1.0)
	_parting(FLAT, BACK, flat_s, -1.0)
	_joining(FLAT, BACK, lap_in, -1.0)
	_parting(GATE, FLAT, gate_s, 1.0)

## Around and around: metres between the same spot on two laps of the flat road.
func lap(way: int) -> float:
	return progress_of(FLAT, roads[FLAT].length, way) - lap_in if way in [WAY_FLAT, WAY_HILLS] else 0.0

func _diversion() -> void:
	# The loop of Liège comes onto the Rosier 300 m below the top: that part has times of its own.
	for item in sectors.duplicate():
		if item.key == "rosier": sectors.append({"key": "rosier_top", "road": OUT, "from": join_s + 1.0, "to": item.to, "ways": [WAY_LOOP]})
	var plaza := span(OUT, "plaza")
	var leave: float = plaza.from + 30.0
	var ahead := roads[OUT].along(leave)
	var aside := Vector2(ahead.y, -ahead.x) # Left; the road out of the hall lies on the right.
	var turn := Road.new([[roads[OUT].at(leave), 0], [roads[OUT].at(leave) + ahead * 30.0, 40], [roads[OUT].at(leave) + ahead * 62.0 + aside * 60.0, 40], [roads[OUT].at(leave) + ahead * 62.0 + aside * 170.0, 0]])
	turn.heights = PackedFloat32Array([roads[OUT].y(leave), roads[OUT].y(leave)])
	turn.sections = [{"key": "plaza", "from": 0.0, "to": turn.length, "half": 3.4, "crr": 0.0, "bank": 0.0}]
	roads.append(turn)
	cars = {"road": OUT, "s": leave, "to": DRIVE}
	# On the way to Ghent: right, along the railway wall, just before the tunnel.
	var mouth: float = roads[BACK].sections[-1].from
	var s := mouth - 21.0
	var on := roads[BACK].along(s)
	var corner := roads[BACK].at(s) + on * 12.0
	var street := Road.new([[roads[BACK].at(s), 0], [corner, 9.5], [corner + Vector2(-on.y, on.x) * 62.0, 0]])
	street.heights = PackedFloat32Array([roads[BACK].y(s), roads[BACK].y(s)])
	street.sections = [{"key": "plaza", "from": 0.0, "to": street.length, "half": 2.6, "crr": 0.0, "bank": 0.0}]
	roads.append(street)
	more_cars.append({"road": BACK, "s": s, "to": SIDE_STREET})
	# Before the east gate: right, onto the car park.
	s = roads[GATE].sections[0].to - 42.0
	on = roads[GATE].along(s)
	corner = roads[GATE].at(s) + on * 13.0
	var park := Road.new([[roads[GATE].at(s), 0], [corner, 10.0], [corner + Vector2(-on.y, on.x) * 60.0, 0]])
	park.heights = PackedFloat32Array([roads[GATE].y(s + 13.0), roads[GATE].y(s + 13.0)])
	park.sections = [{"key": "plaza", "from": 0.0, "to": park.length, "half": 2.8, "crr": 0.0, "bank": 0.0}]
	roads.append(park)
	more_cars.append({"road": GATE, "s": s, "to": PARKING})
	_metro()

## A town with one metro line, and that line has one other stop. The road out of the hall bends to
## the left here; whoever keeps right rides straight on, through the door.
func _metro() -> void:
	metro_s = 146.0
	var on := roads[BACK].along(metro_s - 6.0)
	var start := roads[BACK].at(metro_s)
	var down := Road.new([[start, 0], [start + on * 20.0, 300], [start + on * (METRO_M + 52.0), 0]])
	down.heights = PackedFloat32Array([roads[BACK].y(metro_s), roads[BACK].y(metro_s)])
	down.sections = [{"key": "plaza", "from": 0.0, "to": METRO_M, "half": 3.6, "crr": 0.0, "bank": 0.0}, {"key": "tunnel", "from": METRO_M, "to": down.length, "half": 3.0, "crr": 0.0, "bank": 0.0}]
	roads.append(down)
	# Back: the same tunnel and the same door, and then over the forecourt to the other door of the
	# hall, where the road from Ghent ends as well.
	var about: float = roads[OUT].sections[-1].from - 26.0
	var home := roads[OUT].at(about)
	var up := Road.new([[down.points[-1], 0], [down.at(METRO_M - 19.0), 100], [home - roads[OUT].along(about) * 15.0, 100], [home, 0]])
	up.heights = PackedFloat32Array([roads[BACK].y(metro_s), roads[OUT].y(about)])
	up.sections = [{"key": "tunnel", "from": 0.0, "to": 52.0, "half": 3.0, "crr": 0.0, "bank": 0.0}, {"key": "plaza", "from": 52.0, "to": up.length, "half": 3.6, "crr": 0.0, "bank": 0.0}]
	roads.append(up)
	metro_join_s = _meet(OUT, about, FROM_METRO)
	# The vehicles leave before that: across the road from Ghent, to the one past the Vélodrome.
	var off := 62.0
	var yard := Road.new([[up.at(off), 0], [up.at(off + 24.0), 40], [roads[DRIVE].at(104.0), 60], [roads[DRIVE].at(196.0), 0]])
	yard.heights = PackedFloat32Array([roads[OUT].y(about), roads[OUT].y(about)])
	yard.sections = [{"key": "plaza", "from": 0.0, "to": yard.length, "half": 3.0, "crr": 0.0, "bank": 0.0}]
	roads.append(yard)
	more_cars.append({"road": FROM_METRO, "s": off, "to": YARD})
	ways[WAY_BERLIN] = [[BACK, 0.0, metro_s], [METRO, 0.0, down.length]]
	ways[WAY_FROM_BERLIN] = [[FROM_METRO, 0.0, up.length], [OUT, metro_join_s, roads[OUT].length]]
	# The first turn-off comes first in the list.
	forks.push_front({"way": WAY_BACK, "s": metro_s, "to": WAY_BERLIN, "ahead_left": "TOUR_METRO_FORK_LEFT", "ahead_right": "TOUR_METRO_FORK_RIGHT", "took_left": "TOUR_METRO_TOOK_LEFT", "took_right": "TOUR_METRO_TOOK_RIGHT"})
	_parting(METRO, BACK, metro_s, 1.0, 17.0)
	_joining(FROM_METRO, OUT, metro_join_s, 1.0)

func rattle(road: int, s: float) -> float:
	return 1.0 if road == FLAT and (s > park.x and s < park.x + GRID_M + 1.0 or s > park.y and s < park.y + GRID_M + 1.0) else 0.0 # Both wheels.

func muddy_verge(road: int) -> bool: return road < DRIVE

func reach(road: int, s: float, lateral: float) -> float:
	if road == SIDE_STREET or road == PARKING: return 6.0
	var key: String = roads[road].section(s).key
	if key == "bridge": return 4.0
	if key == "town": return 9.0
	return 10.0 if lie(road, s, lateral) in [VALE, SHADE] else 14.0

## What lies beside the road here: OPEN, LEVEL (woods), BANK, ROCK, VALE, HEATH, MEADOW, SLOPE (a meadow
## uphill) or SHADE (thin woods, with the river behind them).
func lie(road: int, s: float, side: float) -> int:
	if road >= data.roads.size(): return OPEN
	var list: PackedByteArray = data.roads[road].lie[1 if side > 0.0 else 0]
	return list[clampi(int(s / 5.0), 0, list.size() - 1)]

func _shoulder(road: int, s: float, side: float) -> float:
	if road >= data.roads.size(): return 0.0
	var list: PackedFloat32Array = data.roads[road].right if side > 0.0 else data.roads[road].left
	var f := clampf(s / 5.0, 0.0, list.size() - 1.001)
	return lerpf(list[int(f)], list[int(f) + 1], f - int(f))

## As in Flanders, but the ground may rise on one side and fall away on the other.
func level(road: int, s: float, lateral: float, p: Vector2) -> float:
	var middle := roads[road].y(s) + ROAD_Y
	var away := absf(lateral)
	var half := half_width(road, s)
	if away <= half + 1.0: return middle
	var edge := reach(road, s, lateral)
	var y := middle + _shoulder(road, s, lateral) * smoothstep(half + 1.2, half + 6.5, away)
	if away <= edge: return y
	return lerpf(y, land(p), smoothstep(edge, edge + 4.0, away))
