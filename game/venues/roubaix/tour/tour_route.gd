extends "res://venues/roubaix/tour/tour_path.gd"
## Roads outside the Roubaix track, traced from the street map: Avenue de Verdun,
## Rue Robert Schuman, Rue de Lannoy, Espace Charles Crupelandt, Avenue Roger
## Salengro and back in. Local axes of the road gate, in metres: x = riding
## direction of the track at the gate, z = away from the track, y = up.
const CITY := 0 ## The loop back to the gate.
const HELL := 1 ## The fork: Carrefour de l'Arbre and Trouée d'Arenberg.
const CARS := 2 ## Where vehicles leave the race, just before the track.
const TO_GENT := 3 ## Straight on where the city turns left: the underpass to Flanders ...
const FROM_GENT := 4 ## ... and the way back out of it.
const WAY_CITY := 0
const WAY_HELL := 1
const WAY_GENT := 2
const WAY_HOME := 3
const UNDER := 38.0 ## Metres of tunnel before the story moves on.
const PORTAL_Z := -772.0 ## South side of the railway embankment.
const RAMP_END := 19.0
const EXIT_X := -16.0 ## Riders leave the track here ...
const EXIT_LANE := 5.98
const GATE_RIGHT := 0.55
const GATE_LEFT := -0.45
const JOIN_X := 26.0 ## ... and are back on it here.
const JOIN_LANE := 3.58
## Extra rolling resistance on cobbles, on top of the 0.004 of the road (Crr).
const PAVE := {"crupelandt": 0.006, "arbre": 0.012, "arenberg": 0.017}

var rim_y := 1.9
var bank := deg_to_rad(12.0)
var fork_s := 0.0 ## On the city loop.
var merge_s := 0.0
var gent_s := 0.0 ## Fork to Ghent.
var home_s := 0.0 ## Where the road from Ghent joins the city.
var cars_s := 0.0 ## Vehicles go straight on from here.
var strip := Vector2.ZERO ## Espace Crupelandt, start and end.
var maufait_s := 0.0 ## The side street that crosses the strip.
var crossing_s := 0.0 ## Level crossing, on the way back from Arenberg.
var castle_s := 0.0 ## The drive of Château d'Ambiance starts here.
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
	roads.append(Road.new([[Vector2(EXIT_X, lane_z(EXIT_LANE)), 0], [Vector2(-4.4, lane_z(EXIT_LANE)), 11], [Vector2(33.5, 36), 28],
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
	crossing_s = _nearest(hell, Vector2(400, -967))
	castle_s = _nearest(hell, Vector2(604, -470))
	# Under the railway to Ghent, and back out of the next arch.
	gent_s = _nearest(city, Vector2(340.0, -532))
	var straight := city.at(gent_s)
	var under := straight + city.along(gent_s) * (straight.y - PORTAL_Z + UNDER)
	roads.append(Road.new([[straight, 0], [straight.lerp(under, 0.5), 400], [under, 0]]))
	home_s = _nearest(city, Vector2(222, -757))
	var into := city.at(home_s)
	var back := city.along(home_s)
	roads.append(Road.new([[Vector2(300, PORTAL_Z - UNDER), 0], [Vector2(300, into.y - back.y * (300.0 - into.x) / -back.x), 24], [into, 0]]))
	var length := city.length
	ways = {WAY_CITY: [[CITY, 0.0, length]], WAY_HELL: [[CITY, 0.0, fork_s], [HELL, 0.0, hell.length], [CITY, merge_s, length]],
		WAY_GENT: [[CITY, 0.0, gent_s], [TO_GENT, 0.0, roads[TO_GENT].length]], WAY_HOME: [[FROM_GENT, 0.0, roads[FROM_GENT].length], [CITY, home_s, length]]}
	forks = [{"way": WAY_CITY, "s": fork_s, "to": WAY_HELL, "ahead_left": "TOUR_FORK_LEFT", "ahead_right": "TOUR_FORK_RIGHT", "took_left": "TOUR_CHOSE_CITY", "took_right": "TOUR_CHOSE_HELL"},
		{"way": WAY_CITY, "s": gent_s, "to": WAY_GENT, "ahead_left": "TOUR_GENT_LEFT", "ahead_right": "TOUR_GENT_RIGHT", "took_left": "TOUR_CHOSE_ROUBAIX", "took_right": "TOUR_CHOSE_GENT"}]
	sectors = [{"key": "arbre", "road": HELL, "from": arbre.x, "to": arbre.y}, {"key": "arenberg", "road": HELL, "from": arenberg.x, "to": arenberg.y}, {"key": "crupelandt", "road": CITY, "from": strip.x, "to": strip.y}]
	cars = {"road": CITY, "s": cars_s, "to": CARS}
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
	var portal := roads[TO_GENT].at(0.0).y - PORTAL_Z
	add.call(TO_GENT, 26.0, "schuman_north", 3.6)
	add.call(TO_GENT, portal, "schuman_north", 3.4)
	add.call(TO_GENT, roads[TO_GENT].length, "tunnel", 3.4)
	add.call(FROM_GENT, UNDER, "tunnel", 3.4)
	add.call(FROM_GENT, roads[FROM_GENT].length, "arrival", 3.6)

## Track offset (metres on the banked concrete) to local z; the rim is z = 0.
func lane_z(lane: float) -> float: return -(9.03 - lane) * cos(bank)

## The track continues as a ramp from its rim down to street level.
func ground_y(p: Vector2) -> float:
	if absf(p.x) > 60.0 or p.y > RAMP_END or p.y < -12.0: return ROAD_Y
	if p.y <= 0.0: return rim_y + p.y * tan(bank)
	return lerpf(rim_y, ROAD_Y, smoothstep(0.0, RAMP_END, p.y))

func level(road: int, _s: float, _lateral: float, p: Vector2) -> float: return ground_y(p) if road == CITY else ROAD_Y

## Room between the ends of the railing and the open leaves of the gate, as lateral limits.
## Whoever comes from the highest lines is led inwards in time.
func gate_limits(progress: float) -> Vector2:
	var high := lerpf(1.7, GATE_RIGHT, smoothstep(0.0, 10.0, progress)) if progress < 14.0 else lerpf(GATE_RIGHT, 2.0, smoothstep(14.0, 28.0, progress))
	var low := lerpf(-1.7, GATE_LEFT, smoothstep(3.0, 19.0, progress)) if progress < 25.0 else lerpf(GATE_LEFT, -2.0, smoothstep(25.0, 40.0, progress))
	return Vector2(low, high)

func muddy_verge(road: int) -> bool: return road == HELL
