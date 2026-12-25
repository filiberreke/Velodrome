extends "res://venues/flanders/flanders_route.gd"
## The roads around Villers Pratte, somewhere near Stavelot, where the Vélodrome stands.
## OUT comes from Ghent: Remouchamps - La Redoute - Rosier - Villers Pratte. BACK goes to
## Ghent over the Stockeu and the Roche-aux-Faucons. LOOP is the plateau between the
## Stockeu and the Rosier, for whoever rides the round of Liège: out of the Vélodrome and in again.
## VALLEY is the railway of long ago: the flat way to Ghent, around the Stockeu.
const ARDENNES := preload("res://assets/ardennes/ardennes.res")
const LOOP := 2
const VALLEY := 3
const DRIVE := 4 ## Here CARS is the road past the Vélodrome.
const SIDE_STREET := 5 ## ... and this one lies just before the tunnel to Ghent.
const WAY_LOOP := 2
const WAY_VALLEY := 3
const WEDGE_M := 34.0 ## Between two roads that part or meet there is no room for a verge.
var fork_s := 0.0 ## On BACK.
var join_s := 0.0 ## On OUT.
var valley_s := 0.0 ## On BACK: left of the Stockeu.
var valley_join_s := 0.0 ## On BACK as well, below the descent.
var wedges: Array[Dictionary] = [] ## {road, side, from, to, other}

func map() -> Data: return ARDENNES

func _connect() -> void:
	fork_s = data.marks.fork
	join_s = data.marks.join
	join_s = _meet(OUT, data.marks.join, LOOP)
	valley_s = data.marks.valley
	valley_join_s = _meet(BACK, data.marks.valley_join, VALLEY)
	ways[WAY_VALLEY] = [[BACK, 0.0, valley_s], [VALLEY, 0.0, roads[VALLEY].length], [BACK, valley_join_s, roads[BACK].length]]
	ways[WAY_LOOP] = [[BACK, 0.0, fork_s], [LOOP, 0.0, roads[LOOP].length], [OUT, join_s, roads[OUT].length]]
	forks = [{"way": WAY_BACK, "s": valley_s, "to": WAY_VALLEY, "side": -1.0, "ahead_left": "TOUR_VALLEY_FORK_LEFT", "ahead_right": "TOUR_VALLEY_FORK_RIGHT", "took_left": "TOUR_VALLEY_TOOK_VALLEY", "took_right": "TOUR_VALLEY_TOOK_STOCKEU"},
		{"way": WAY_BACK, "s": fork_s, "to": WAY_LOOP, "ahead_left": "TOUR_ARD_FORK_LEFT", "ahead_right": "TOUR_ARD_FORK_RIGHT", "took_left": "TOUR_ARD_TOOK_GENT", "took_right": "TOUR_ARD_TOOK_LOOP"}]
	# The loop leaves BACK on its right, and comes onto OUT from the right.
	var apart := 0.0
	while _distance(LOOP, apart, BACK) < WEDGE_M: apart += 2.0
	wedges.append({"road": LOOP, "side": -1.0, "from": 0.0, "to": apart, "other": BACK})
	wedges.append({"road": BACK, "side": 1.0, "from": fork_s, "to": fork_s + apart, "other": LOOP})
	var close := roads[LOOP].length
	while _distance(LOOP, close, OUT) < WEDGE_M: close -= 2.0
	wedges.append({"road": LOOP, "side": -1.0, "from": close, "to": roads[LOOP].length, "other": OUT})
	wedges.append({"road": OUT, "side": 1.0, "from": join_s - (roads[LOOP].length - close), "to": join_s, "other": LOOP})
	# The railway leaves BACK on its left, and comes in again from the left.
	apart = 0.0
	while _distance(VALLEY, apart, BACK) < WEDGE_M: apart += 2.0
	wedges.append({"road": VALLEY, "side": 1.0, "from": 0.0, "to": apart, "other": BACK})
	wedges.append({"road": BACK, "side": -1.0, "from": valley_s, "to": beside(VALLEY, apart, BACK), "other": VALLEY})
	close = roads[VALLEY].length
	while _distance(VALLEY, close, BACK) < WEDGE_M: close -= 2.0
	wedges.append({"road": VALLEY, "side": 1.0, "from": close, "to": roads[VALLEY].length, "other": BACK})
	wedges.append({"road": BACK, "side": -1.0, "from": beside(VALLEY, close, BACK), "to": valley_join_s, "other": VALLEY})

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

func muddy_verge(road: int) -> bool: return road < DRIVE

func reach(road: int, s: float, lateral: float) -> float:
	if road == OUT and lateral < 0.0 and roads[OUT].section(s).key == "river": return 4.6
	if road == SIDE_STREET: return 6.0
	if roads[road].section(s).key == "town": return 9.0
	return 14.0
