extends RefCounted
## The famous places along the evening round of Berlin, and a few that are only famous here.
## Built piece by piece by berlin_city_world.gd; what moves is in berlin_city_life.gd.
## Sizes are the real ones, except where a comment says otherwise. Shops, signs and murals are invented.
const Berlin := preload("res://venues/berlin_city/berlin_city_route.gd")
const World := preload("res://venues/berlin_city/berlin_city_world.gd")
const Zoo := preload("res://venues/berlin_city/berlin_city_zoo.gd")
const PEOPLE := "res://assets/people/"
const SAND := Color("cdb98e") ## Sandstone of the Tor and of the museums.
const IRON := Color("33403c")
const TOWER_K := 0.70 ## The Fernsehturm is 368 m tall; at full size it would be a wall of concrete in a city this small.
const TRACK_Y := 8.3 ## Rails of the S-Bahn above the street.
const U_Y := 7.4 ## ... and of the U-Bahn in Kreuzberg.
const U_AWAY := 10.6 ## Its viaduct stands left of the road, this far from the middle.
const MURALS := 12

var w: World
var zoo: Zoo ## Everything between the gates that is not in this file.
var gate_s := 0.0 ## Entrance of the Zoo.
var elephants_s := 0.0
var flamingos_s := 0.0
var giraffes_s := 0.0
var lion_s := 0.0 ## The rock of the lion. His door is open.
var stand_s := 0.0 ## Currywurst, on the Straße des 17. Juni.
var bollen_s := 0.0
var cinema_s := 0.0
var club_s := 0.0
var checkpoint_s := 0.0
var clock_s := 0.0
var wall := Vector2.ZERO ## From and to: the paintings.
var station_s := 0.0 ## Of the U-Bahn in Kreuzberg.
var bear_s := 0.0 ## The snack bar of the two bears.
var clock_ring: Node3D
var roof_paint: StandardMaterial3D ## The tent of Potsdamer Platz changes colour.
var beacons: Array[Node3D] = [] ## Red lamps on the tower.
var _along := {}

func _init(world: World) -> void:
	w = world
	gate_s = w.by(-392, 400)
	elephants_s = w.by(-500, 333)
	flamingos_s = w.by(-560, 331)
	giraffes_s = w.by(-668, 270)
	lion_s = w.by(-687, 176)
	stand_s = lion_s + 128.5 # Near enough for one visit beside you. Eleven rows of trees before the old place.
	cinema_s = w.by(724, -70)
	clock_s = w.by(424, -57)
	bollen_s = w.by(1166, -64)
	club_s = w.by(1166, 62)
	checkpoint_s = w.by(332, 400)
	station_s = w.by(770, 424)
	bear_s = roundf((station_s + 48.0) / 18.0) * 18.0 + 9.0 # Between two pillars of the viaduct.
	wall = Vector2(w.by(1166, 104), w.by(1166, 340))
	zoo = Zoo.new(w, self)

## Nothing grows, stands or is built here.
func reserve() -> void:
	for x in range(-440, -56, 6):
		for z in [Berlin.ARCH.y - 3.0, Berlin.ARCH.y - 12.0]: w.keep_free(Vector2(x, z))
	for item in [[elephants_s, -15.0, 11], [flamingos_s, 14.0, 9], [giraffes_s, -15.0, 9], [lion_s, 13.0, 9], [stand_s, 8.6, 4], [bollen_s, 7.2, 4], [cinema_s, -34.0, 15], [clock_s, -11.0, 4]]:
		for k in range(-item[2], item[2] + 1, 3):
			for further in [0.0, 5.0 * signf(item[1])]: w.keep_free(w.p2(w.route.at(Berlin.ROUND, item[0] + k, item[1] + further)))
	for k in range(-30, 31, 5): # The hall of the club, its yard and its chimney.
		for lateral in [-11.0, -16.0, -23.0, -30.0, -37.0, -44.0]: w.keep_free(w.p2(w.route.at(Berlin.ROUND, club_s + k, lateral)))
	for k in range(-6, 7, 4): # The square with the two bears, and across the road the snack bar.
		for lateral in [9.0, 13.0, 17.0]: w.keep_free(w.p2(w.route.at(Berlin.ROUND, bear_s + 6.0 + k, lateral)))
	for item in [[bollen_s, 1.0], [lion_s, 1.0], [bear_s - 9.0, -1.0], [bear_s, -1.0], [bear_s - 6.0, 1.0], [bear_s + 3.0, 1.0], [bear_s + 11.0, 1.0]]: # The queue is planned as well; and who sees a lion coming, steps aside.
		for k in range(-4, 5): w.reserved.append(w.p2(w.route.at(Berlin.ROUND, item[0] + k, item[1] * (w.route.half_width(Berlin.ROUND, item[0]) + 1.2))))
	for k in range(4, 15): w.reserved.append(w.p2(w.route.at(Berlin.ROUND, lion_s + k, w.route.half_width(Berlin.ROUND, lion_s) + 1.0))) # He needs room to start.
	for k in range(-22, 15): w.reserved.append(w.p2(w.route.at(Berlin.ROUND, stand_s + k, w.route.half_width(Berlin.ROUND, stand_s) + 0.8))) # berlin_city_fans.gd puts its own people here.
	for z in range(-190, 60, 6): w.keep_free(Vector2(516, z)) # The S-Bahn crosses the road at Alexanderplatz.
	for x in [-34, -10, 14]: # Towers of Potsdamer Platz.
		for z in [366, 376, 424, 436]: w.keep_free(Vector2(x, z))
	for k in 9: w.keep_free(w.p2(w.route.at(Berlin.ROUND, w.span_from("tor") + 2.0 + k * 5.0, 26.0)))
	zoo.reserve()
	_sights()

func _sights() -> void:
	var at := func(s: float, lateral: float, up: float) -> Vector3: return w.route.at(Berlin.ROUND, s, lateral) + Vector3.UP * up
	w.sight(at.call(elephants_s, -15.0, 2.0), 46.0)
	w.sight(at.call(flamingos_s, 14.0, 0.9), 42.0)
	w.sight(at.call(giraffes_s, -15.0, 3.0), 46.0)
	w.sight(at.call(lion_s, 12.0, 1.6), 44.0)
	w.sight(at.call(bear_s + 6.0, 7.0, 2.2), 40.0)
	w.sight(Vector3(Berlin.STERN.x, 30.0, Berlin.STERN.y), 82.0)
	w.sight(at.call(stand_s, 8.6, 1.6), 34.0)
	w.sight(Vector3(Berlin.TOWER.x, 150.0 * TOWER_K, Berlin.TOWER.y), 190.0)
	w.sight(at.call(clock_s, -11.0, 3.4), 40.0)
	w.sight(at.call(cinema_s, -26.0, 5.0), 60.0)
	w.sight(Vector3(Berlin.HALL.x, w.route.roads[Berlin.ROUND].y(w.berlin.velodrom_s) + 1.0, Berlin.HALL.y), 122.0)
	w.sight(at.call(bollen_s, 7.2, 2.6), 34.0)
	w.sight(at.call(club_s - 6.0, CLUB_AWAY, 4.0), 48.0)
	for k in 6: w.sight(at.call(lerpf(wall.x, wall.y, (k + 0.5) / 6.0), 7.0, 2.0), 26.0)
	w.sight(at.call(checkpoint_s, -6.4, 1.6), 36.0)

## What stands along a road: [station, builder]. Asked for once per stretch, so worked out only once.
func along(road: int) -> Array:
	if not _along.has(road): _along[road] = _list(road)
	return _along[road]

func _list(road: int) -> Array:
	match road:
		Berlin.ROUND:
			return [[gate_s - 20.0, zoo_gate], [elephants_s - 20.0, elephants], [flamingos_s - 20.0, flamingos], [giraffes_s - 20.0, giraffes], [lion_s - 20.0, lion_rock], [lion_s, currywurst], [w.by(-560, 0), column],
				[w.by(-330, 0), juni_signs], [w.by(-240, 0), tor], [w.by(30, 0), pariser_platz], [w.by(140, 0), alex_signs], [w.by(330, 0), fountain], [w.by(350, 0), clock], [w.by(400, -40), sbahn_bridge], [w.by(570, -70), allee_signs], [w.by(640, -70), cinema], [w.by(760, -70), frankfurter_tor],
				[w.by(944, -100), berg_signs], [w.by(944, -200), velodrom], [w.by(1166, -200), bollen], [w.by(1166, -20), club], [w.by(1166, 40), gallery], [w.by(1166, 180), oberbaum], [w.by(1000, 395), ubahn], [bear_s - 30.0, two_bears], [w.by(640, 420), charlie_signs], [w.by(480, 400), checkpoint], [w.by(150, 400), potsdamer_platz], [w.by(60, 400), home_signs], [w.berlin.fork_s - 50.0, _tunnel_signs]] + zoo.along()
	return []

# --- the S-Bahn viaduct and the tunnel to Villers Pratte ------------------------------------------------------------

func stadtbahn() -> void:
	const EVERY := 12.8
	var out := w.batch("fronts")
	var solid := w.batch("plain")
	var up := Vector3.UP
	var z := Vector3.BACK
	var x := -430.0
	var index := 0
	while x < -66.0:
		var e := x + EVERY
		var mouth := e > Berlin.ARCH.x - 4.6 and x < Berlin.ARCH.x + 4.6
		var a := Vector3(x, 0, Berlin.ARCH.y)
		var b := Vector3(e, 0, Berlin.ARCH.y)
		if not mouth: out.quad(a, b, b + up * TRACK_Y, a + up * TRACK_Y, z, Color(0.92, 0.92, 0.92, 0.5), World.bays([0, 4, 8, 4, 0, 8][index % 6], 12, 4, 4))
		index += 1
		x = e
	# Around the mouth: bare bricks, a portal of light stone and a name.
	for m in [Berlin.ARCH.x]:
		var from := -430.0 + floorf((m - 4.6 + 430.0) / EVERY) * EVERY
		var to := -430.0 + ceilf((m + 4.6 + 430.0) / EVERY) * EVERY
		for item in [[from, m - 3.9, 0.0, TRACK_Y], [m + 3.9, to, 0.0, TRACK_Y], [m - 3.9, m + 3.9, 4.1, TRACK_Y]]:
			var share := Vector2((item[1] - item[0]) / EVERY * 4.0, (item[3] - item[2]) / TRACK_Y * 4.0)
			while share.x > 4.0: share.x -= 1.0
			out.quad(Vector3(item[0], item[2], Berlin.ARCH.y), Vector3(item[1], item[2], Berlin.ARCH.y), Vector3(item[1], item[3], Berlin.ARCH.y), Vector3(item[0], item[3], Berlin.ARCH.y), z, Color(0.92, 0.92, 0.92, 0.5), World.bays(12, 16.0 - share.y if item[2] == 0.0 else 12.0, share.x, share.y))
		for side in [-1.0, 1.0]: solid.block(Transform3D(Basis.IDENTITY, Vector3(m + side * 4.3, 0, Berlin.ARCH.y + 0.1)), Vector3(0.8, 4.6, 0.7), World.lit(Color("b8ae98"), 0.10))
		solid.block(Transform3D(Basis.IDENTITY, Vector3(m, 4.1, Berlin.ARCH.y + 0.1)), Vector3(9.4, 0.5, 0.7), World.lit(Color("b8ae98"), 0.10))
	# Deck, rail and mast.
	solid.block(Transform3D(Basis.IDENTITY, Vector3(-248, TRACK_Y, Berlin.ARCH.y - 8.0)), Vector3(364, 0.5, 17.0), Color("7f7667"))
	for k in 122: solid.bar(Vector3(-428 + k * 3.0, TRACK_Y + 0.5, Berlin.ARCH.y + 0.2), Vector3(-428 + k * 3.0, TRACK_Y + 1.5, Berlin.ARCH.y + 0.2), 0.06, Color("38423f"))
	for y in [1.0, 1.5]: solid.bar(Vector3(-430, TRACK_Y + y, Berlin.ARCH.y + 0.2), Vector3(-66, TRACK_Y + y, Berlin.ARCH.y + 0.2), 0.06, Color("38423f"))
	for item in [[-430.0, Berlin.ARCH.x - 3.9, 0.0], [Berlin.ARCH.x + 3.9, -66.0, 0.0], [Berlin.ARCH.x - 3.9, Berlin.ARCH.x + 3.9, 4.1]]: # The tunnel runs through it.
		var back := Berlin.ARCH.y - 16.5
		solid.quad(Vector3(item[0], item[2], back), Vector3(item[1], item[2], back), Vector3(item[1], TRACK_Y, back), Vector3(item[0], TRACK_Y, back), -z, Color("5a3a2e"))
	w.commit("Stadtbahn", 700.0)
	# The hall of the station: ribs and glass, lit from below.
	var glass := w.batch("plain")
	for i in 8:
		var x0 := -432.0 + i * 8.0
		for k in 10:
			var a0 := PI * k / 10.0
			var a1 := PI * (k + 1) / 10.0
			var p := func(a: float, along: float) -> Vector3: return Vector3(along, TRACK_Y + 1.0 + sin(a) * 11.0, Berlin.ARCH.y - 8.0 + cos(a) * 10.0)
			for f in [1.0, -1.0]: glass.quad(p.call(a0, x0), p.call(a0, x0 + 7.6), p.call(a1, x0 + 7.6), p.call(a1, x0), (p.call((a0 + a1) * 0.5, x0) - Vector3(x0, TRACK_Y, Berlin.ARCH.y - 8.0)) * f, World.lit(Color("a9b8b4").lerp(Color("ffe2ac"), 0.5 - 0.4 * sin(a0)), 0.34))
			solid = w.batch("plain")
			solid.bar(p.call(a0, x0 + 7.8), p.call(a1, x0 + 7.8), 0.4, Color("4a5450"))
	w.letters(Transform3D(Basis.IDENTITY, Vector3(-400, TRACK_Y + 5.6, Berlin.ARCH.y + 1.6)), "ZOOLOGISCHER GARTEN", 2.2, Color("fff0c8"), 500.0)
	w.commit("Bahnhof Zoo", 700.0)

## One tunnel for whoever comes and whoever goes: the dark at its end closes only from this side.
func tunnels() -> void:
	w.tube(Berlin.IN, -40.0, Berlin.UNDER, 3.9, 4.1, false, -w.BLACK_AFTER)
	w.ribbon(Berlin.IN, -w.BLACK_AFTER, Berlin.UNDER)
	w.commit("Tunnel", 260.0)
	w._panel(Transform3D(Basis.IDENTITY, Vector3(Berlin.ARCH.x, 5.0, Berlin.ARCH.y + 0.12)), Vector2(9.4, 1.5), World.lit(Color("8e1628"), 0.45), [["VILLERS PRATTE", 0.92, 170, w.SAIRA], ["TIERGARTENTUNNEL  ·  VÉLODROME", 0.32, 66, w.SAIRA, World.YELLOW]])
	# Across the round, for who comes out of it. Turning left was never an option here.
	w._panel(Transform3D(Basis(Vector3.UP, PI), Vector3(Berlin.ARCH.x, 3.1, 409.0)), Vector2(5.6, 1.9), World.lit(World.BLUE, 0.4), [["ZOO  →", 1.22, 150, w.SAIRA], ["EINBAHNSTRASSE  ·  RUNDE 5,0 km", 0.38, 58, w.SAIRA]])
	for x in [-2.0, 2.0]: w.batch("plain").bar(Vector3(Berlin.ARCH.x + x, -0.1, 409.1), Vector3(Berlin.ARCH.x + x, 2.4, 409.1), 0.12, Color("5a5f62"))
	_line(Berlin.IN, w.berlin.in_m + w.berlin.line_s)
	w.commit("Tunnel names", 420.0)

## Start and finish of a lap: black and white, from kerb to kerb.
func _line(road: int, s: float) -> void:
	var pose := w.frame(road, s, 0.0)
	var half := w.route.half_width(road, s) - 0.1
	var count := int(half * 2.0 / 0.45)
	var size := half * 2.0 / count
	for i in count:
		for k in 2:
			var at := Vector3(-half + i * size, 0.012, (k - 1) * size)
			w.batch("plain").quad(pose * at, pose * (at + Vector3(size, 0, 0)), pose * (at + Vector3(size, 0, size)), pose * (at + Vector3(0, 0, size)), Vector3.UP, World.lit(Color("e8e4da") if (i + k) % 2 else Color("1a1b1e"), 0.12))

func _tunnel_signs() -> void:
	var town := w.berlin
	w._gantry(Berlin.ROUND, town.fork_s - 36.0, [World.BLUE, "↖  NOCH EINE RUNDE", "5,0 km  ·  ZOO  ·  SIEGESSÄULE", 92], [Color("8e1628"), "VILLERS PRATTE  ↗", "TIERGARTENTUNNEL", 104])
	_line(Berlin.ROUND, town.line_s + town.round_m)
	w._board(Berlin.ROUND, town.line_s + town.round_m - 1.0, 6.2, Vector2(1.9, 1.0), World.lit(Color("f4f1e8"), 0.2), [["ZIEL", 0.62, 110, w.SAIRA, World.INK], ["und Start", 0.24, 46, w.SAIRA, World.INK]])
	w.commit("Line", 260.0)

func home_signs() -> void:
	var s := w.span_from("platz") + 176.0
	w._board(Berlin.ROUND, s, 6.9, Vector2(3.0, 1.3), Color("8e1628"), [["VILLERS PRATTE", 0.84, 78, w.SAIRA], ["rechts halten  ·  %d m" % (roundi((w.berlin.fork_s - s) / 10.0) * 10), 0.34, 56, w.SAIRA, World.YELLOW]])
	w._board(Berlin.ROUND, s + 50.0, 6.7, Vector2(2.3, 0.85), World.YELLOW, [["ZOO", 0.52, 90, w.SAIRA, World.INK], ["für Fortgeschrittene: Runde 2", 0.17, 34, w.SAIRA, World.INK]])

# --- Zoo -------------------------------------------------------------------------------------------------------------------

## Two elephants of stone carry a roof with curled corners.
func zoo_gate() -> void:
	var pose := w.frame(Berlin.ROUND, gate_s, 0.0, -w.Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	for side in [-1.0, 1.0]:
		w.model("elephant_stone.glb", pose * Transform3D(Basis(Vector3.UP, side * -0.35).scaled(Vector3.ONE * 1.12), Vector3(side * 6.4, 1.1, 1.2)), 320.0)
		w.box(pose, Vector3(side * 6.4, 0, 0.6), Vector3(3.6, 1.1, 5.2), World.flood(SAND, 0.5, 0.16))
		for x in [4.1, 8.7]: w.column(pose * Vector3(side * x, 0, -1.8), 0.34, 0.30, 5.6, World.lit(Color("a5281f"), 0.14), 12)
		w.halo(pose * Vector3(side * 6.4, 5.0, 0.6), World.LAMP, 3.4)
	var roof := w.batch("plain")
	for item in [[10.4, 3.0, 5.6, 1.5], [6.2, 2.2, 7.5, 1.4]]:
		var half: float = item[0]
		var deep: float = item[1]
		w.box(pose, Vector3(0, item[2] - 0.35, -1.8), Vector3(half * 1.86, 0.5, deep * 1.2), World.lit(Color("a5281f"), 0.2))
		for f in [-1.0, 1.0]:
			for k in 10: # Lower in the middle, up at the corners.
				var u0 := (k / 10.0 - 0.5) * 2.0
				var u1 := ((k + 1) / 10.0 - 0.5) * 2.0
				var low := func(u: float) -> Vector3: return pose * Vector3(u * half, item[2] + 0.55 * pow(absf(u), 3.0), -1.8 + f * deep)
				var top := func(u: float) -> Vector3: return pose * Vector3(u * half * 0.72, item[2] + item[3], -1.8)
				roof.quad(low.call(u0), low.call(u1), top.call(u1), top.call(u0), pose.basis.z * f + Vector3.UP, World.lit(Color("2f7a55") if k % 2 else Color("2a6d4c"), 0.16))
	w._panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 5.9, 1.35)), Vector2(7.6, 1.5), World.lit(Color("1d5b3e"), 0.4), [["ZOO BERLIN", 0.92, 200, w.SAIRA, World.YELLOW], ["DURCHFAHRT FÜR LÖWEN VERBOTEN", 0.28, 62, w.SAIRA]])
	w.commit("Elephant gate", 480.0)
	w._board(Berlin.ROUND, gate_s + 26.0, 5.2, Vector2(2.5, 1.5), World.BROWN, [["ELEFANTEN  ←", 1.18, 62, w.SAIRA], ["FLAMINGOS  →", 0.80, 62, w.SAIRA], ["LÖWE  ?", 0.36, 74, w.SAIRA, World.YELLOW]])

func _pen(middle: float, side: float, long: float, ground: Color, away := 15.0) -> Transform3D:
	var place := w.beside(Berlin.ROUND, middle, side * away)
	w.box(place, Vector3(0, -0.1, 0), Vector3(long, 0.16, 15.0), World.lit(ground, 0.05))
	var out := w.batch("plain")
	for k in int(long / 1.1) + 1: out.bar(place * Vector3(-long * 0.5 + k * 1.1, 0, 7.6), place * Vector3(-long * 0.5 + k * 1.1, 1.05, 7.6), 0.05, IRON)
	for y in [0.35, 1.05]: out.bar(place * Vector3(-long * 0.5, y, 7.6), place * Vector3(long * 0.5, y, 7.6), 0.06, IRON)
	for x in [-long * 0.34, long * 0.34]: # Lamps low in the grass.
		w.box(place, Vector3(x, 0, 6.6), Vector3(0.3, 0.35, 0.3), World.lit(World.LAMP))
		w.halo(place * Vector3(x, 0.6, 6.4), World.LAMP, 2.6)
	return place

func elephants() -> void:
	var place := _pen(elephants_s, -1.0, 26.0, Color("8a7450"))
	for item in [[-5.0, -1.0, 0.7, 1.0], [2.6, -2.6, -0.5, 0.92], [7.0, 1.6, 0.2, 0.56]]: w.model("elephant.glb", place * Transform3D(Basis(Vector3.UP, item[2]).scaled(Vector3.ONE * item[3]), Vector3(item[0], 0.05, item[1])), 220.0)
	w.box(place, Vector3(0, 0, -9.0), Vector3(20.0, 5.6, 4.0), World.flood(Color("a3533a"), 2.0, 0.14))
	w.box(place, Vector3(0, 5.6, -9.0), Vector3(21.0, 0.6, 5.0), Color("4a3a30"))
	w.commit("Elephants", 260.0)

func flamingos() -> void:
	var place := _pen(flamingos_s, 1.0, 20.0, Color("4d5a38"))
	w.batch("water").quad(place * Vector3(-8.5, 0.08, -4.5), place * Vector3(8.5, 0.08, -4.5), place * Vector3(8.5, 0.08, 4.2), place * Vector3(-8.5, 0.08, 4.2), Vector3.UP)
	var birds: Array[Transform3D] = []
	for i in 17: birds.append(place * Transform3D(Basis(Vector3.UP, w.rng.randf() * TAU).scaled(Vector3.ONE * w.rng.randf_range(0.92, 1.18)), Vector3(w.rng.randf_range(-7.6, 7.6), 0.08, w.rng.randf_range(-3.6, 4.0))))
	var source := (load(w.FOLDER + "flamingo.glb") as PackedScene).instantiate()
	var bird: Mesh = (source.get_node("Paint") as MeshInstance3D).mesh.duplicate()
	bird.surface_set_material(0, w.paint("plain"))
	w.scatter(bird, birds, "Flamingos", 200.0)
	source.free()
	w.commit("Flamingos pond", 260.0)

func giraffes() -> void:
	var place := _pen(giraffes_s, -1.0, 20.0, Color("8a7a50"))
	w.life.giraffes([place * Transform3D(Basis(Vector3.UP, 0.4), Vector3(-3.6, 0, 1.0)), place * Transform3D(Basis(Vector3.UP, -0.5), Vector3(3.4, 0, -1.6))])
	w.box(place, Vector3(0, 0, -5.4), Vector3(9.0, 7.6, 4.0), World.flood(Color("b7965c"), 2.0, 0.16))
	w.box(place, Vector3(0, 7.6, -5.4), Vector3(9.8, 0.4, 4.8), Color("4a3a30"))
	w.box(place, Vector3(0, 0, -3.37), Vector3(2.4, 5.6, 0.06), World.lit(Color("ffd894"), 0.5)) # A door for giraffes.
	w.commit("Giraffe house", 260.0)

## Bars, a rock, a sign with visiting hours, and a door that somebody forgot.
func lion_rock() -> void:
	var place := _pen(lion_s, 1.0, 17.0, Color("7f6a44"))
	for item in [[-3.8, -3.0, 3.4, 1.6], [-0.6, -3.6, 4.0, 2.5], [3.6, -3.2, 3.0, 1.7], [1.6, -1.4, 2.0, 0.8]]: w.ball(place * Vector3(item[0], 0, item[1]), Vector3(item[2], item[3], item[2] * 0.8), func(t: float, u: float) -> Color: return World.flood(Color("9a8a6c").darkened(0.12 * absf(sin(u * 40.0 + t * 9.0))), 1.0, 0.13), 9, 5, 0.0, 0.5)
	var out := w.batch("plain")
	for k in 41: # The door is in the middle, and it is open.
		var x := -8.0 + k * 0.4
		if absf(x) > 1.3: out.bar(place * Vector3(x, 0, 6.2), place * Vector3(x, 3.4, 6.2), 0.07, Color("23282a"))
	for item in [[-8.0, -1.3], [1.3, 8.0]]: out.bar(place * Vector3(item[0], 0.2, 6.2), place * Vector3(item[1], 0.2, 6.2), 0.10, Color("23282a"))
	for k in range(1, 34): # Two sides, and bars overhead every other step.
		var z := 6.2 - k * 0.4
		for x in [-8.0, 8.0]: out.bar(place * Vector3(x, 0, z), place * Vector3(x, 3.4, z), 0.07, Color("23282a"))
	for k in 41: out.bar(place * Vector3(-8.0 + k * 0.4, 0, -7.2), place * Vector3(-8.0 + k * 0.4, 3.4, -7.2), 0.07, Color("23282a"))
	for k in range(1, 20): out.bar(place * Vector3(-8.0 + k * 0.8, 3.4, 6.2), place * Vector3(-8.0 + k * 0.8, 3.4, -7.2), 0.06, Color("23282a"))
	for y in [0.2, 3.4]:
		out.bar(place * Vector3(-8.0, y, -7.2), place * Vector3(8.0, y, -7.2), 0.10, Color("23282a"))
		for x in [-8.0, 8.0]: out.bar(place * Vector3(x, y, 6.2), place * Vector3(x, y, -7.2), 0.10, Color("23282a"))
	for z in [6.2, 1.7, -2.8]: out.bar(place * Vector3(-8.0, 3.4, z), place * Vector3(8.0, 3.4, z), 0.12, Color("23282a"))
	for x in [-8.0, 8.0]: # Posts at the corners.
		for z in [6.2, -7.2]: out.bar(place * Vector3(x, 0, z), place * Vector3(x, 3.5, z), 0.16, Color("2b3134"))
	var door := place * Transform3D(Basis(Vector3.UP, -1.9), Vector3(-1.3, 0, 6.2))
	for k in 7: out.bar(door * Vector3(0.2 + k * 0.4, 0.1, 0), door * Vector3(0.2 + k * 0.4, 3.2, 0), 0.07, Color("23282a"))
	for y in [0.2, 1.7, 3.2]: out.bar(door * Vector3(0, y, 0), door * Vector3(2.6, y, 0), 0.09, Color("23282a"))
	w._panel(place * Transform3D(Basis(Vector3.UP, 0.25), Vector3(4.6, 1.2, 7.9)), Vector2(2.7, 1.3), World.lit(World.BROWN, 0.45), [["LEO", 0.94, 130, w.SAIRA, World.YELLOW], ["FÜTTERUNG 20 UHR", 0.52, 50, w.SAIRA], ["BITTE TÜR SCHLIESSEN", 0.22, 42, w.SAIRA]])
	w.commit("Lion rock", 260.0)
	w.life.den(place)

# --- the stands ----------------------------------------------------------------------------------------------------------

func _kiosk(place: Transform3D, wide: float, wall: Color, stripe: Color) -> void:
	w.box(place, Vector3(0, 0, 0), Vector3(wide, 1.05, 2.4), wall)
	w.box(place, Vector3(0, 1.05, 1.32), Vector3(wide + 0.1, 0.08, 0.5), Color("c9ccce"))
	w.box(place, Vector3(0, 1.05, -1.1), Vector3(wide, 1.75, 0.2), World.lit(Color("ffe3b0"), 0.55))
	for x in [-1.0, 1.0]: w.box(place, Vector3(x * (wide * 0.5 - 0.08), 1.05, 0), Vector3(0.16, 1.75, 2.4), wall)
	w.box(place, Vector3(0, 2.8, 0), Vector3(wide + 0.5, 0.18, 2.9), wall.darkened(0.1))
	var out := w.batch("plain")
	var n := int(wide / 0.5)
	for k in n: # A striped awning with lights under it.
		var x0 := -wide * 0.5 + wide * k / n
		var x1 := x0 + wide / n
		out.quad(place * Vector3(x0, 2.8, 1.4), place * Vector3(x1, 2.8, 1.4), place * Vector3(x1, 2.25, 2.7), place * Vector3(x0, 2.25, 2.7), place.basis.z + Vector3.UP, World.lit(stripe if k % 2 else Color("f6efdf"), 0.24))
		out.quad(place * Vector3(x0, 2.8, 1.39), place * Vector3(x1, 2.8, 1.39), place * Vector3(x1, 2.25, 2.69), place * Vector3(x0, 2.25, 2.69), -place.basis.z - Vector3.UP, World.lit(Color("ffe3b0"), 0.35))
	for k in 5: w.box(place, Vector3(-wide * 0.4 + wide * 0.2 * k, 2.62, 1.2), Vector3(0.14, 0.14, 0.14), World.lit(Color("fff0c8")))
	w.halo(place * Vector3(0, 2.3, 1.6), World.LAMP, 4.2)

## People around high tables, with something on a paper plate.
func _guests(place: Transform3D, spots: Array) -> void:
	var guests := {}
	for i in spots.size():
		var spot: Vector3 = spots[i]
		w.Crowd.add_to_group(guests, ["stand_f_drink", "stand_m_drink", "stand_f_talk", "stand_m_cheer"][i % 4], place * Transform3D(Basis(Vector3.UP, spot.y), Vector3(spot.x, 0.11, spot.z)), w.crowd.random_look(w.rng))
	w._emit(guests)

func _table(place: Transform3D, x: float, z: float) -> void:
	w.column(place * Vector3(x, 0.1, z), 0.05, 0.05, 1.0, Color("8b9094"), 6)
	w.disc(place * Vector3(x, 1.1, z), 0.42, World.lit(Color("d9d4c6"), 0.12), 14)
	w.box(place, Vector3(x - 0.12, 1.11, z), Vector3(0.26, 0.03, 0.16), Color("f4f1e6"))
	w.box(place, Vector3(x - 0.12, 1.14, z), Vector3(0.20, 0.04, 0.07), Color("9c2f1c"))

## Where the lion loses interest in cyclists.
func currywurst() -> void:
	var place := w.beside(Berlin.ROUND, stand_s, 9.4)
	_kiosk(place, 6.2, Color("c8302c"), Color("c8302c"))
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(0, 3.05, 1.3)), Vector2(6.4, 1.25), World.lit(World.YELLOW, 0.5), [["CURRYWURST", 0.78, 190, w.SAIRA, Color("b3202c")], ["KETTE RECHTS, SOSSE LINKS", 0.24, 62, w.SAIRA, World.INK]])
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(1.9, 1.35, -0.94)), Vector2(1.7, 1.2), Color("23262a"), [["mit Darm", 0.92, 44, w.SAIRA], ["ohne Darm", 0.60, 44, w.SAIRA], ["mit Derny", 0.28, 44, w.SAIRA, World.YELLOW]])
	# A sausage on the roof, long enough to be seen from the Siegessäule.
	for k in 9:
		var t0 := k / 9.0
		var t1 := (k + 1) / 9.0
		var p := func(t: float) -> Vector3: return place * Vector3(lerpf(-2.7, 2.7, t), 5.2 + 0.7 * pow(t * 2.0 - 1.0, 2.0), 0.4)
		w.batch("plain").bar(p.call(t0), p.call(t1), 0.80, World.lit(Color("b5532a"), 0.26))
		if k % 2 == 0: w.batch("plain").bar(p.call(t0) + Vector3.UP * 0.36, p.call(t1) + Vector3.UP * 0.36, 0.34, World.lit(Color("d2241c"), 0.45))
	for x in [-1.6, 1.6]: w.box(place, Vector3(x, 4.3, 0.4), Vector3(0.12, 0.8, 0.12), IRON)
	for x in [-5.9, 5.9]: _table(place, x, 2.5)
	w.commit("Currywurst", 420.0)
	w.life.fans.place(w, stand_s) # The guests, and who stands along the road here: they have to run.
	w._helper("Currywurst", preload("res://assets/bars/hosts/sjampanje_tooguitbater.glb"), Berlin.ROUND, stand_s + 10.0, 1.0) # Not in the way of his best customer.
	w.life.supper(place)

## In Berlin a Berliner is called a Pfannkuchen. Somebody from Flanders did not know that.
func bollen() -> void:
	var place := w.beside(Berlin.ROUND, bollen_s, 7.6)
	_kiosk(place, 5.6, Color("f1e2c4"), Color("d9803a"))
	w.model("pfannkuchen.glb", place * Transform3D(Basis(Vector3.UP, 0.25).scaled(Vector3.ONE * 1.25), Vector3(0, 4.35, 0.1)), 420.0)
	w.halo(place * Vector3(0, 5.2, 1.4), World.LAMP, 5.0)
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 1.3)), Vector2(5.8, 1.3), World.lit(Color("d9803a"), 0.5), [["BERLINER BOLLEN", 0.80, 150, w.SAIRA], ["VLAAMSE SPECIALITEIT", 0.25, 62, w.SAIRA, Color("4a1c0c")]])
	# The neighbours have corrected the sign, politely at first.
	w._panel(place * Transform3D(Basis(Vector3.BACK, -0.07), Vector3(-0.4, 2.42, 2.74)), Vector2(3.9, 0.55), World.lit(Color("f6f0d8"), 0.3), [["HEISST HIER PFANNKUCHEN!", 0.27, 66, w.SAIRA, Color("b3202c")]])
	_table(place, 4.3, 1.6)
	w.commit("Bollen", 420.0)
	_guests(place, [Vector3(4.9, -1.6, 1.4), Vector3(3.9, 1.5, 2.2), Vector3(-1.0, PI, 2.6)])
	w._helper("Bollen", preload("res://assets/bars/hosts/sjampanje_plateauuitbater.glb"), Berlin.ROUND, bollen_s + 6.0, 1.0)
	# ... and across the road, less politely.
	var protest := w.beside(Berlin.ROUND, bollen_s + 2.0, -(w.route.half_width(Berlin.ROUND, bollen_s) + 1.0))
	var angry := {}
	for i in 5:
		var spot := protest * Transform3D(Basis.IDENTITY, Vector3(-3.4 + i * 1.7, 0.11, 0.0))
		w.Crowd.add_to_group(angry, "stand_m_cheer" if i % 2 else "stand_f_talk", spot, w.crowd.random_look(w.rng))
		if i % 2 == 0: continue
		w.box(spot, Vector3(0.3, 1.3, 0.1), Vector3(0.05, 1.3, 0.05), Color("9a7b4f"))
		w._panel(spot * Transform3D(Basis(Vector3.BACK, 0.05 if i == 1 else -0.06), Vector3(0.3, 2.35, 0.14)), Vector2(1.75, 0.95), World.lit(Color("f6f0d8"), 0.25), [[["DIT IS'N", "MIT LOCH?"][i / 2], 0.68, 62, w.SAIRA, World.INK], [["PFANNKUCHEN", "NIEMALS!"][i / 2], 0.28, 62, w.SAIRA, Color("b3202c")]])
	w._emit(angry)
	w.commit("Pancake protest", 160.0)

# --- Siegessäule ------------------------------------------------------------------------------------------------------------

func column() -> void:
	var o := Vector3(Berlin.STERN.x, 0, Berlin.STERN.y)
	var granite := Color("8f4f40")
	var stone := Color("c9b894")
	var gold := Color("f2c552")
	w.disc(o + Vector3.UP * 0.04, 27.0, World.lit(Color("55703a"), 0.05), 40)
	var pose := Transform3D(Basis.IDENTITY, o)
	for item in [[21.0, 0.0, 0.6], [20.0, 0.6, 0.6], [18.8, 1.2, 6.2]]: w.box(pose, Vector3(0, item[1], 0), Vector3(item[0], item[2], item[0]), World.flood(granite, 0.0, 0.26))
	w.box(pose, Vector3(0, 7.4, 0), Vector3(19.6, 0.6, 19.6), World.flood(granite.lightened(0.15), 3.0, 0.3))
	w.column(o + Vector3.UP * 8.0, 4.6, 4.6, 7.2, World.lit(Color("b98f52"), 0.30), 20) # The mosaic behind the pillars.
	for k in 16: w.column(o + Vector3(cos(TAU * k / 16.0), 0, sin(TAU * k / 16.0)) * 7.2 + Vector3.UP * 8.0, 0.48, 0.42, 6.4, World.flood(granite.lightened(0.1), 0.0, 0.26), 9)
	w.column(o + Vector3.UP * 14.4, 8.3, 8.3, 1.1, World.flood(stone, 4.0, 0.34), 24)
	w.disc(o + Vector3.UP * 15.5, 8.3, stone, 24)
	var y := 15.5
	for k in 4: # Drums, narrower and narrower, with a row of gilded barrels around each.
		var r := 3.5 - k * 0.28
		var tall := 8.6
		w.column(o + Vector3.UP * y, r, r - 0.12, tall, func(t: float, _u: float) -> Color: return World.flood(stone, (y - 15.5) + t * tall, 0.36, 60.0), 22, 3)
		for g in 14: w.batch("plain").bar(o + Vector3(cos(TAU * g / 14.0), 0, sin(TAU * g / 14.0)) * (r + 0.05) + Vector3.UP * (y + 1.4), o + Vector3(cos(TAU * g / 14.0), 0, sin(TAU * g / 14.0)) * (r - 0.02) + Vector3.UP * (y + 5.8), 0.34, World.lit(gold, 0.34))
		w.column(o + Vector3.UP * (y + tall - 0.5), r + 0.3, r + 0.3, 0.5, World.lit(gold, 0.30), 22)
		y += tall
	w.column(o + Vector3.UP * y, 3.0, 4.4, 1.6, World.flood(stone, 0.0, 0.34), 22)
	w.disc(o + Vector3.UP * (y + 1.6), 4.4, stone, 22)
	w.column(o + Vector3.UP * (y + 1.6), 1.7, 1.3, 2.4, World.lit(stone, 0.34), 14)
	w.commit("Siegessaeule", 1500.0)
	# She looks west, at whoever comes from the Zoo. A little larger than life, which is 8.3 m.
	var lady := w.model("victoria.glb", w.stand(o.x, y + 5.0, o.z, Vector3.LEFT) * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 4.6), Vector3.ZERO), 1500.0)
	var gilt := StandardMaterial3D.new()
	gilt.vertex_color_use_as_albedo = true
	gilt.vertex_color_is_srgb = true
	gilt.roughness = 0.42
	gilt.metallic_specular = 0.8
	gilt.emission_enabled = true
	gilt.emission = Color("c98a22")
	gilt.emission_energy_multiplier = 0.55
	for part: MeshInstance3D in lady.find_children("*", "MeshInstance3D", true, false): part.material_override = gilt
	w.halo(o + Vector3.UP * (y + 11.0), Color("ffc860"), 8.0)
	w.halo(o + Vector3.UP * 6.0 + Vector3.LEFT * 10.0, World.LAMP, 7.0)
	w.commit("Goldelse", 1500.0)

func juni_signs() -> void:
	w._board(Berlin.ROUND, w.by(-330, 0), 7.6, Vector2(3.4, 1.4), World.BLUE, [["STRASSE DES 17. JUNI", 0.94, 72, w.SAIRA], ["BRANDENBURGER TOR  ↑  300 m", 0.38, 52, w.SAIRA]])
	for item in [[180.0, "200"], [80.0, "100"]]: w._board(Berlin.ROUND, w.berlin.tor_s - item[0], -7.0, Vector2(1.5, 1.0), World.YELLOW, [[item[1] + " m", 0.62, 88, w.SAIRA, World.INK], ["SPRINT", 0.24, 52, w.SAIRA, World.INK]])
	w.poster_column(w.beside(Berlin.ROUND, w.by(-160, 0), 8.6), 0)
	w.commit("Juni posters", 220.0)

# --- Brandenburger Tor --------------------------------------------------------------------------------------------------------

## Twelve Doric columns, 26 m to the tip of the wreath. The middle passage is a little wider than
## the real one (5.65 m): a race car and three riders have to come through.
func tor() -> void:
	var pose := w.stand(0, 0, 0, Vector3.LEFT) # +z looks at whoever comes from the west.
	var deep := 5.4
	var stone := func(y: float, amount := 0.42) -> Color: return World.flood(SAND, y, amount, 24.0)
	const TALL := 13.6
	for x in [4.5, 10.2, 15.8]:
		for side in [-1.0, 1.0]:
			w.box(pose, Vector3(side * x, 0, 0), Vector3(0.9, TALL, deep * 2.0 - 1.6), World.flood(SAND.darkened(0.12), 5.0, 0.30))
			for z in [-deep, deep]:
				var foot := pose * Vector3(side * x, 0.5, z)
				w.box(pose, Vector3(side * x, 0, z), Vector3(2.1, 0.5, 2.1), stone.call(0.0))
				w.column(foot, 0.88, 0.72, TALL - 1.5, func(t: float, u: float) -> Color: return (World.flood(SAND, t * TALL, 0.46, 20.0)).darkened(0.10 if int(u * 20.0) % 2 else 0.0), 20, 4)
				w.column(foot + Vector3.UP * (TALL - 1.5), 0.72, 1.05, 0.5, stone.call(8.0), 16)
				w.box(pose, Vector3(side * x, TALL - 0.5, z), Vector3(2.2, 0.5, 2.2), stone.call(8.0))
				w.halo(foot + pose.basis.z * signf(z) * 1.3 + Vector3.UP * 0.2, World.LAMP, 1.9)
	# Entablature, with the slots of the frieze, and the attic in steps.
	w.box(pose, Vector3(0, TALL, 0), Vector3(34.6, 1.5, deep * 2.0 + 1.8), stone.call(6.0))
	w.box(pose, Vector3(0, TALL + 1.5, 0), Vector3(34.2, 1.4, deep * 2.0 + 1.4), stone.call(7.0, 0.36))
	for f in [-1.0, 1.0]:
		for k in 27: w.box(pose, Vector3(-16.4 + k * 1.262, TALL + 1.55, f * (deep + 0.74)), Vector3(0.52, 1.25, 0.14), World.flood(SAND.darkened(0.35), 6.0, 0.25))
	w.box(pose, Vector3(0, TALL + 2.9, 0), Vector3(36.0, 0.5, deep * 2.0 + 2.8), stone.call(6.0))
	w.box(pose, Vector3(0, TALL + 3.4, 0), Vector3(33.6, 1.9, deep * 2.0), stone.call(9.0))
	w.box(pose, Vector3(0, TALL + 5.3, 0), Vector3(20.0, 1.0, deep * 1.7), stone.call(9.0))
	w.box(pose, Vector3(0, TALL + 6.3, 0), Vector3(13.0, 0.9, deep * 1.5), stone.call(9.0))
	for f in [-1.0, 1.0]: w.box(pose, Vector3(0, TALL + 3.55, f * deep), Vector3(12.0, 1.6, 0.16), World.flood(SAND.darkened(0.22), 6.0, 0.34)) # The relief.
	# Ceilings over the passages.
	w.batch("plain").quad(pose * Vector3(-17, TALL - 0.02, -deep - 0.8), pose * Vector3(17, TALL - 0.02, -deep - 0.8), pose * Vector3(17, TALL - 0.02, deep + 0.8), pose * Vector3(-17, TALL - 0.02, deep + 0.8), Vector3.DOWN, World.flood(SAND, 4.0, 0.34))
	# The two guard houses, small temples of their own.
	for side in [-1.0, 1.0]:
		var hut := pose * Transform3D(Basis.IDENTITY, Vector3(side * 25.5, 0, 0.0))
		w.box(hut, Vector3(0, 0, 0), Vector3(12.0, 9.2, 15.0), stone.call(3.0, 0.3))
		for z in [-8.6, 8.6]:
			for x in [-5.0, -1.7, 1.7, 5.0]: w.column(hut * Vector3(x, 0, z), 0.55, 0.46, 8.0, stone.call(2.0), 12)
			w.box(hut, Vector3(0, 8.0, z), Vector3(12.8, 1.4, 1.6), stone.call(4.0))
			for f in [-1.0, 1.0]: w.batch("plain").triangle(hut * Vector3(-6.4, 9.4, z), hut * Vector3(6.4, 9.4, z), hut * Vector3(0, 11.8, z), hut.basis.z * f, stone.call(5.0))
		for f in [-1.0, 1.0]: w.batch("plain").quad(hut * Vector3(f * 6.6, 9.3, -9.4), hut * Vector3(f * 6.6, 9.3, 9.4), hut * Vector3(0, 11.9, 9.4), hut * Vector3(0, 11.9, -9.4), hut.basis.x * f + Vector3.UP, Color("5d6a62"))
	w.commit("Brandenburger Tor", 1500.0)
	var quadriga := w.model("quadriga.glb", w.stand(0, TALL + 7.4, 0, Vector3.RIGHT) * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.5), Vector3.ZERO), 1300.0) # They look east, into the city.
	var copper := StandardMaterial3D.new()
	copper.vertex_color_use_as_albedo = true
	copper.vertex_color_is_srgb = true
	copper.emission_enabled = true
	copper.emission = Color("3f7a62")
	copper.emission_energy_multiplier = 0.42
	for part: MeshInstance3D in quadriga.find_children("*", "MeshInstance3D", true, false): part.material_override = copper
	# Square in front: where the Wall stood, a line of setts.
	w.wall_line(Berlin.ROUND, w.berlin.tor_s - 24.0)
	w._panel(pose * Transform3D(Basis.IDENTITY, Vector3(-9.6, 0.2, 24.0)), Vector2(1.6, 1.0), World.lit(Color("5a5348"), 0.25), [["BERLINER MAUER", 0.62, 48, w.SAIRA], ["1961 - 1989", 0.28, 52, w.SAIRA]])
	# Big screen, and the banner of the sprint.
	for side in [-1.0, 1.0]:
		var screen := w.beside(Berlin.ROUND, w.berlin.tor_s - 30.0, side * 17.0)
		screen.basis = screen.basis.rotated(Vector3.UP, side * 0.7)
		for x in [-3.6, 3.6]: w.batch("plain").bar(screen * Vector3(x, 0, -0.2), screen * Vector3(x, 7.4, -0.2), 0.25, Color("3a4145"))
		w._panel(screen * Transform3D(Basis.IDENTITY, Vector3(0, 2.8, 0)), Vector2(8.2, 4.6), World.lit(Color("16245c"), 0.55), [["EUROMAX CYCLING LIVE", 3.9, 120, w.SAIRA, World.YELLOW], ["SPRINT", 2.5, 260, w.SAIRA], ["BRANDENBURGER TOR", 1.0, 120, w.SAIRA, World.YELLOW]])
	w.commit("Tor square", 500.0)
	w._figure("Reporter", load(PEOPLE + "journaliste_regenboog.glb"), w._facing_road(Berlin.ROUND, w.berlin.tor_s - 42.0, 5.9, 0.4), 90.0)

func pariser_platz() -> void:
	for item in [[34.0, 1.0, 8, World.STONE], [34.0, -1.0, 8, World.ALTBAU], [66.0, 1.0, 7, World.ALTBAU], [66.0, -1.0, 7, World.STONE]]:
		var place := w.beside(Berlin.ROUND, w.berlin.tor_s + item[0], item[1] * 34.0)
		w.house_front(place, item[2], 5, item[3], 9, Color("f0e2c4"), 14.0)
	for k in 3: w.flag(w.route.at(Berlin.ROUND, w.berlin.tor_s + 26.0 + k * 3.0, 9.0), ["germany", "belgium", "france"][k], 7.0, 2.4)
	w.commit("Pariser Platz", 700.0)
	w._board(Berlin.ROUND, w.berlin.tor_s + 40.0, 7.2, Vector2(3.0, 1.2), World.BLUE, [["UNTER DEN LINDEN", 0.78, 76, w.SAIRA], ["BREMSEN IST FÜR TOURISTEN", 0.28, 38, w.SAIRA]])

# --- Alexanderplatz ----------------------------------------------------------------------------------------------------------------

func tower() -> void:
	var o := Vector3(Berlin.TOWER.x, 0, Berlin.TOWER.y)
	var k := TOWER_K
	var concrete := Color("b9b8b0")
	var steel := Color("c3ccd2")
	w.column(o, 16.0 * k, 8.0 * k, 20.0 * k, func(t: float, u: float) -> Color: return World.flood(concrete.darkened(0.06 if int(u * 24.0) % 2 else 0.0), t * 14.0, 0.34, 30.0), 24, 3)
	w.column(o + Vector3.UP * 20.0 * k, 8.0 * k, 4.6 * k, 178.0 * k, func(t: float, u: float) -> Color: return World.lit(concrete.darkened(0.05 if int(u * 20.0) % 2 else 0.0), 0.30 * exp(-t * 3.2) + 0.05), 20, 12)
	var middle := o + Vector3.UP * 213.0 * k
	# Panels of steel, two rows of windows; one of them is a restaurant that goes round.
	w.ball(middle, Vector3.ONE * 16.0 * k, func(t: float, u: float) -> Color:
		if t > 0.42 and t < 0.50: return World.lit(Color("ffd894"), 0.85)
		if t > 0.56 and t < 0.62: return World.lit(Color("ffe9c0"), 0.65) if int(u * 28.0) % 3 else steel.darkened(0.4)
		return World.lit(steel.darkened(0.18 if (int(u * 28.0) + int(t * 26.0)) % 2 else 0.0), 0.16 + 0.10 * (1.0 - t)), 28, 26)
	w.column(middle + Vector3.UP * 14.8 * k, 5.0 * k, 4.4 * k, 14.0 * k, World.lit(steel, 0.14), 16)
	for i in 14:
		var y := 242.0 + i * 9.0
		w.column(o + Vector3.UP * y * k, (2.9 - i * 0.17) * k, (2.9 - (i + 1) * 0.17) * k, 9.0 * k, World.lit(Color("cf3a30") if i % 2 == 0 else Color("e9e7e0"), 0.24), 10)
	w.commit("Fernsehturm", 3000.0)
	for y in [198.0, 243.0, 305.0, 367.0]:
		for turn in 3:
			var lamp := MeshInstance3D.new()
			var bulb := BoxMesh.new()
			bulb.size = Vector3.ONE * 1.0
			lamp.mesh = bulb
			lamp.material_override = w.glow_red()
			lamp.position = o + Vector3(cos(TAU * turn / 3.0), 0, sin(TAU * turn / 3.0)) * (5.4 if y < 240.0 else 2.6) * k + Vector3.UP * y * k
			w.add_child(lamp)
			beacons.append(lamp)
	# The folded roofs at its foot.
	var out := w.batch("plain")
	for i in 16:
		var a := TAU * i / 16.0
		var b := TAU * (i + 1) / 16.0
		var m := (a + b) * 0.5
		var p := func(t: float, r: float, y: float) -> Vector3: return o + Vector3(cos(t) * r, y, sin(t) * r)
		for item in [[a, m], [m, b]]:
			var high: bool = item[0] == a
			out.quad(p.call(item[0], 13.0, 6.4), p.call(item[1], 13.0, 4.8), p.call(item[1], 25.0, 1.6 if high else 6.2), p.call(item[0], 25.0, 6.2 if high else 1.6), Vector3.UP, World.lit(Color("d9d6cb"), 0.16))
	w.column(o, 13.0, 13.0, 5.6, func(_t: float, u: float) -> Color: return World.lit(Color("ffe0a8"), 0.55) if int(u * 30.0) % 3 else Color("39424a"), 30)
	w.commit("Tower foot", 700.0)

## Water and light in front of the tower, and the names that burn on the roofs.
func fountain() -> void:
	var o := Vector3(404, 0, 6)
	w.disc(o + Vector3.UP * 0.02, 17.0, World.lit(Color("77716a"), 0.12), 32)
	w.column(o, 10.0, 10.0, 0.7, World.lit(Color("a39c8d"), 0.16), 28)
	w.disc(o + Vector3.UP * 0.62, 9.6, World.lit(Color("2c6f8f"), 0.35), 28)
	for ring in [[0.0, 1, 7.0], [4.0, 9, 4.2], [7.6, 16, 2.4]]:
		for k in ring[1]:
			var foot: Vector3 = o + Vector3(cos(TAU * k / ring[1]), 0, sin(TAU * k / ring[1])) * ring[0] + Vector3.UP * 0.6
			w.column(foot, 0.10, 0.34, ring[2], func(t: float, _u: float) -> Color: return World.lit(Color("bfe6f6"), 0.55 - 0.35 * t), 7, 3)
			w.halo(foot + Vector3.UP * ring[2] * 0.5, Color("6ac8ec"), 1.2 + ring[2] * 0.4)
	w.commit("Fountain", 420.0)
	var guests := {}
	for i in 24:
		var a := TAU * i / 24.0 + w.rng.randf() * 0.2
		var p := o + Vector3(cos(a), 0, sin(a)) * w.rng.randf_range(11.5, 15.0)
		w._person(guests, p, (o - p).normalized())
	w._emit(guests)

func alex_signs() -> void:
	w._board(Berlin.ROUND, w.by(290, 0), 7.4, Vector2(3.1, 1.3), World.BLUE, [["ALEXANDERPLATZ  ↗", 0.84, 72, w.SAIRA], ["FERNSEHTURM: NICHT ZU VERFEHLEN", 0.32, 38, w.SAIRA]])

## A clock of our own: what time is it at the other tracks? All of them in the same time zone.
func clock() -> void:
	var place := w.beside(Berlin.ROUND, clock_s, -11.0)
	w.column(place.origin, 0.9, 0.7, 2.6, Color("4a5258"), 14)
	w.disc(place.origin + Vector3.UP * 0.12, 5.0, World.lit(Color("6f6a60"), 0.14), 24)
	w.column(place.origin + Vector3.UP * 4.1, 0.5, 0.1, 2.4, World.lit(Color("d9b25a"), 0.3), 10)
	w.commit("World clock", 260.0)
	clock_ring = Node3D.new()
	clock_ring.name = "WorldClock"
	clock_ring.position = place.origin + Vector3.UP * 2.6
	w.add_child(clock_ring)
	var ring := w.batch("plain") # Turned into a node of its own, so that it can turn.
	const SIDES := 12
	var towns := ["BERLIN", "ROUBAIX", "GENT", "VILLERS PRATTE", "KETTE RECHTS", "NEUTRALZEIT"]
	for k in SIDES:
		var a := TAU * k / SIDES
		var b := TAU * (k + 1) / SIDES
		var u := Vector3(sin(a), 0, cos(a)) * 2.6
		var v := Vector3(sin(b), 0, cos(b)) * 2.6
		ring.quad(u, v, v + Vector3.UP * 1.5, u + Vector3.UP * 1.5, u + v, World.lit([Color("2f6b7a"), Color("7a4a3a"), Color("4a6b3f"), Color("6b3f62"), Color("8a7030"), Color("3a4a7a")][k % 6], 0.35))
		ring.triangle(Vector3.UP * 1.5, u + Vector3.UP * 1.5, v + Vector3.UP * 1.5, Vector3.UP, Color("4a5258"))
		ring.triangle(Vector3.ZERO, u, v, Vector3.DOWN, Color("4a5258"))
		var facing := (u + v).normalized()
		for line in [[towns[k % 6], 0.95, 40.0], ["JETZT" if k % 6 != 5 else "BALD", 0.40, 46.0]]:
			var label := w.letters(Transform3D(Basis(Vector3.UP.cross(facing), Vector3.UP, facing), facing * 2.56 + Vector3.UP * line[1]), line[0], minf(0.36, 1.9 / line[0].length()), Color.WHITE, 90.0)
			label.reparent(clock_ring, false)
	var node := MeshInstance3D.new()
	node.mesh = ring.mesh(null, w.paint("plain"))
	node.visibility_range_end = 260.0
	clock_ring.add_child(node)
	w._batches.erase("plain")

func sbahn_bridge() -> void:
	var out := w.batch("plain")
	var steel := Color("4f6458")
	const X := 516.0
	for z0 in [-190.0, -58.0]: # Two pieces of viaduct, and a bridge of steel over the road.
		var z1 := -82.0 if z0 == -190.0 else 20.0
		for f in [-1.0, 1.0]:
			var z: float = z0
			while z < z1 - 0.1:
				var e := minf(z + 12.8, z1)
				w.batch("fronts").quad(Vector3(X + f * 5.0, 0, z), Vector3(X + f * 5.0, 0, e), Vector3(X + f * 5.0, TRACK_Y, e), Vector3(X + f * 5.0, TRACK_Y, z), Vector3(f, 0, 0), Color(0.92, 0.92, 0.92, 0.5), World.bays([0, 8, 4][int((z + 200.0) / 12.8) % 3], 12, (e - z) / 3.2, 4))
				z = e
		out.block(Transform3D(Basis.IDENTITY, Vector3(X, TRACK_Y, (z0 + z1) * 0.5)), Vector3(10.6, 0.5, z1 - z0), Color("7f7667"))
		for z in [z0, z1]: out.quad(Vector3(X - 5, 0, z), Vector3(X + 5, 0, z), Vector3(X + 5, TRACK_Y, z), Vector3(X - 5, TRACK_Y, z), Vector3(0, 0, -1 if z == z0 else 1), Color("6a3c2e"))
	for x in [X - 4.8, X + 4.8]:
		out.block(Transform3D(Basis.IDENTITY, Vector3(x, TRACK_Y - 1.2, -70.0)), Vector3(0.4, 2.6, 24.6), World.lit(steel, 0.10))
		for k in 13: out.block(Transform3D(Basis.IDENTITY, Vector3(x, TRACK_Y - 1.2, -82.0 + k * 2.0)), Vector3(0.6, 2.6, 0.14), World.lit(steel, 0.10))
	out.quad(Vector3(X - 4.8, TRACK_Y - 0.8, -82.0), Vector3(X + 4.8, TRACK_Y - 0.8, -82.0), Vector3(X + 4.8, TRACK_Y - 0.8, -58.0), Vector3(X - 4.8, TRACK_Y - 0.8, -58.0), Vector3.DOWN, World.lit(Color("5a5f5a"), 0.10))
	out.block(Transform3D(Basis.IDENTITY, Vector3(X, TRACK_Y - 0.6, -70.0)), Vector3(9.6, 0.4, 24.6), Color("4a4a46"))
	w._panel(w.stand(X - 5.15, TRACK_Y - 1.15, -70.0, Vector3.LEFT), Vector2(11.0, 1.7), World.lit(Color("12704a"), 0.4), [["S  ALEXANDERPLATZ", 0.85, 190, w.SAIRA]])
	w.commit("S-Bahn bridge", 700.0)

# --- Karl-Marx-Allee --------------------------------------------------------------------------------------------------------------------

func allee_signs() -> void:
	w._board(Berlin.ROUND, w.by(584, -70), 8.2, Vector2(3.2, 1.35), World.BLUE, [["KARL-MARX-ALLEE", 0.90, 80, w.SAIRA], ["89 m BREIT  ·  WIND VON VORN", 0.36, 46, w.SAIRA]])

func cinema() -> void:
	var place := w.beside(Berlin.ROUND, cinema_s, -26.0)
	w.box(place, Vector3(0, 4.2, -11.0), Vector3(34.0, 11.0, 22.0), World.flood(Color("c8c2b2"), 3.0, 0.16))
	w.box(place, Vector3(0, 0, -11.0), Vector3(30.0, 4.2, 18.0), World.lit(Color("ffdfa6"), 0.62))
	for k in 13: w.box(place, Vector3(-15.0 + k * 2.5, 0, -1.9), Vector3(0.16, 4.2, 0.16), Color("3a3f42"))
	w.poster(place * Transform3D(Basis.IDENTITY, Vector3(-8.4, 4.9, 0.12)), 6.4, 0)
	w.poster(place * Transform3D(Basis.IDENTITY, Vector3(0.0, 4.9, 0.12)), 6.4, 1)
	w.poster(place * Transform3D(Basis.IDENTITY, Vector3(8.4, 4.9, 0.12)), 6.4, 3)
	w.box(place, Vector3(0, 15.6, -0.8), Vector3(13.6, 0.14, 0.2), Color("3a3f42"))
	w.letters(place * Transform3D(Basis.IDENTITY, Vector3(0, 17.4, -0.7)), "KINO KETTENBLATT", 3.0, Color("ff5a4a"), 700.0)
	w.halo(place * Vector3(0, 16.4, 0.4), Color("ff5040"), 8.0)
	w.commit("Cinema", 700.0)

## Two towers with a dome each, at the end of the Allee.
func frankfurter_tor() -> void:
	for side in [-1.0, 1.0]:
		var place := w.beside(Berlin.ROUND, w.by(906, -70), side * 40.0)
		var tile := Color("ddd2b4")
		var tall := w.house_front(place * Transform3D(Basis.IDENTITY, Vector3(0, 0, 7.0)), 6, 9, World.ALLEE, 9, Color("fff2d8"), 19.2, false)
		var o := place * Vector3(0, 0, -2.6)
		var pose := Transform3D(place.basis, o)
		for facing in 3: w.house_front(pose * Transform3D(Basis(Vector3.UP, (facing - 1) * PI * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, tall, 6.4)), 4, 2, World.ALLEE, -1, Color("fff2d8"), 6.4, false)
		var y := tall + 2 * World.FLOOR + 0.7
		for k in 12: w.column(o + Vector3(cos(TAU * k / 12.0), 0, sin(TAU * k / 12.0)) * 5.0 + Vector3.UP * y, 0.42, 0.38, 7.4, World.lit(tile, 0.34), 8)
		w.column(o + Vector3.UP * y, 3.6, 3.6, 7.4, World.lit(Color("ffd894"), 0.40), 16)
		w.column(o + Vector3.UP * (y + 7.4), 5.7, 5.7, 1.0, World.lit(tile, 0.30), 20)
		w.ball(o + Vector3.UP * (y + 8.4), Vector3(5.2, 5.0, 5.2), func(t: float, u: float) -> Color: return World.lit(Color("6f9a86").darkened(0.12 if int(u * 20.0) % 2 else 0.0), 0.26 * t + 0.05), 20, 7, 0.0, 0.5)
		w.column(o + Vector3.UP * (y + 13.2), 0.9, 0.7, 2.4, World.lit(tile, 0.34), 10)
		w.batch("plain").bar(o + Vector3.UP * (y + 15.6), o + Vector3.UP * (y + 20.0), 0.18, World.lit(Color("e8b53a"), 0.4))
		w.halo(o + Vector3.UP * (y + 4.0), World.LAMP, 8.0)
	w.commit("Frankfurter Tor", 1300.0)

# --- Prenzlauer Berg and the Velodrom ------------------------------------------------------------------------------------------------------

func berg_signs() -> void:
	w._board(Berlin.ROUND, w.span_from("berg") - 20.0, 5.6, Vector2(2.9, 1.5), World.YELLOW, [["PRENZLAUER BERG", 1.08, 72, w.SAIRA, World.INK], ["4,6 HÖHENMETER", 0.66, 62, w.SAIRA, World.INK], ["ERNST GEMEINT", 0.28, 48, w.SAIRA, Color("b3202c")]])

## The roof: a disc of steel in the grass, 142 m across, with the hall below the ground. The way in
## goes down between two walls and under its edge; the stadium itself is venues/berlin.
func velodrom() -> void:
	var y: float = Berlin.HILL
	var o := Vector3(Berlin.HALL.x, y, Berlin.HALL.y)
	var out := w.batch("plain")
	const RIM := 2.3
	var lawn := Color("4e6a36")
	for k in 60:
		var a := TAU * k / 60.0
		var b := TAU * (k + 1) / 60.0
		var p := func(t: float, r: float, up: float) -> Vector3: return o + Vector3(cos(t) * r, up, sin(t) * r)
		var way_in := k in [44, 45] # The two pieces beside the drive: see _velodrom_drive.
		for item in [[82.0, 71.0, -0.02, 0.1, lawn], [96.0, 82.0, -0.6, -0.02, lawn]] if not way_in else []: out.quad(p.call(a, item[0], item[2]), p.call(b, item[0], item[2]), p.call(b, item[1], item[3]), p.call(a, item[1], item[3]), Vector3.UP, World.lit(item[4], 0.05))
		# A band of light under the edge, then rings of steel, as if a coin had been dropped here.
		if not way_in: out.quad(p.call(a, 71.0, 0.1), p.call(b, 71.0, 0.1), p.call(b, 71.0, RIM), p.call(a, 71.0, RIM), Vector3(cos(a), 0, sin(a)), World.lit(Color("ffd694"), 0.62))
		for r in 5:
			var r0 := 72.0 - r * 14.4
			var r1 := r0 - 14.4
			var h0 := RIM + 5.0 * (1.0 - pow(r0 / 72.0, 2.0))
			var h1 := RIM + 5.0 * (1.0 - pow(r1 / 72.0, 2.0))
			out.quad(p.call(a, r0, h0), p.call(b, r0, h0), p.call(b, maxf(r1, 0.01), h1), p.call(a, maxf(r1, 0.01), h1), Vector3.UP, World.lit(Color("b4c2ce").darkened(0.08 * ((k / 5 + r) % 2)), 0.20 + 0.10 * float(r == 0)))
		if k % 5 == 0: out.bar(p.call(a, 71.5, RIM + 0.15), p.call(a, 2.0, RIM + 5.1), 0.6, World.lit(Color("8b99a5"), 0.18))
		if k % 4 == 0: w.halo(p.call(a, 72.0, RIM * 0.6), World.LAMP, 4.0)
	w.commit("Velodrom roof", 1000.0)
	# The orchard: apple trees in rows.
	var orchard: Array[Vector3] = []
	for x in range(-100, 101, 9):
		for z in range(-104, 105, 9):
			var p := Vector2(x, z)
			if p.length() < 78.0 or not w.is_free(Berlin.HALL + p, 9.0) or w.rng.randf() < 0.25: continue
			orchard.append(Vector3(Berlin.HALL.x + x, y - 0.1, Berlin.HALL.y + z))
	w.trees("bush", orchard, 260.0)
	_velodrom_drive()
	_velodrom_mouth()
	w._gantry(Berlin.ROUND, w.berlin.velodrom_s - 36.0, [World.BLUE, "↑  EAST SIDE GALLERY", "RUNDE  ·  VILLERS PRATTE", 88], [Color("c8106e"), "VELODROM  ↗", "6 TAGE BERLIN  ·  EINFAHRT", 118])
	w._board(Berlin.ROUND, w.berlin.velodrom_s - 92.0, 6.6, Vector2(3.1, 1.3), World.BROWN, [["VELODROM  ↗", 0.84, 96, w.SAIRA], ["250 m  ·  Holz  ·  unterirdisch", 0.32, 48, w.SAIRA]])
	for k in 2: w.poster_column(w.beside(Berlin.ROUND, w.berlin.velodrom_s - 16.0 - k * 60.0, 7.4), 2)
	w.commit("Velodrom posters", 240.0)

const WALL_X := 3.9 ## Inside of the walls beside the way down, from the middle of the drive.
const TALL := 3.3 ## Of the tunnel under the roof.

## The way down between two walls, and the lawn that starts again beside them.
func _velodrom_drive() -> void:
	var out := w.batch("plain")
	var road := Berlin.VELODROM
	var line = w.route.roads[road]
	var mouth: float = line.length - Berlin.UNDER
	var top := mouth - Berlin.CUT_M
	var y: float = Berlin.HILL
	var o := Vector3(Berlin.HALL.x, y, Berlin.HALL.y)
	w.ribbon(road, top, mouth, -0.012)
	for side in [-1.0, 1.0]:
		# Lawn between the wall and the first full piece of the ring.
		var ray := Vector3(sin(TAU / 60.0) * side, 0, -cos(TAU / 60.0))
		var beside := func(r: float, up: float) -> Vector3: return o + Vector3(side * WALL_X, up, -sqrt(r * r - WALL_X * WALL_X))
		for item in [[82.0, 71.0, -0.02, 0.1], [96.0, 82.0, -0.6, -0.02]]:
			out.quad(beside.call(item[0], item[2]), o + ray * item[0] + Vector3.UP * item[2], o + ray * item[1] + Vector3.UP * item[3], beside.call(item[1], item[3]), Vector3.UP, World.lit(Color("4e6a36"), 0.05))
		var a: Vector3 = beside.call(71.0, 0.1)
		var b := o + ray * 71.0 + Vector3.UP * 0.1
		out.quad(a, b, b + Vector3.UP * 2.2, a + Vector3.UP * 2.2, Vector3.FORWARD, World.lit(Color("ffd694"), 0.62))
		var steps := 12
		for i in steps:
			var s0 := lerpf(top - 1.0, mouth, float(i) / steps)
			var s1 := lerpf(top - 1.0, mouth, float(i + 1) / steps)
			var foot0: Vector3 = w.route.at(road, s0, -side * WALL_X)
			var foot1: Vector3 = w.route.at(road, s1, -side * WALL_X)
			var rim := y + 0.34
			for face in [1.0, -1.0]:
				var shift := Vector3(-side * 0.32, 0, 0) if face < 0.0 else Vector3.ZERO
				out.quad(foot0 - shift - Vector3.UP * 0.3, foot1 - shift - Vector3.UP * 0.3, Vector3(foot1.x, rim, foot1.z) - shift, Vector3(foot0.x, rim, foot0.z) - shift, Vector3(-side * face, 0, 0), World.lit(Color("a9a599") if i % 2 else Color("9f9b8f"), 0.16))
			out.quad(Vector3(foot0.x, rim, foot0.z), Vector3(foot1.x, rim, foot1.z), Vector3(foot1.x + side * 0.32, rim, foot1.z), Vector3(foot0.x + side * 0.32, rim, foot0.z), Vector3.UP, World.lit(Color("c8106e") if i % 2 else Color("f1eee4"), 0.3))
			if i % 3 == 1: out.block(Transform3D(Basis.IDENTITY, Vector3(foot0.x - side * 0.05, foot0.y + 0.55, foot0.z)), Vector3(0.10, 0.14, 0.8), World.lit(Color("ffe6b4"), 1.0))
	w.commit("Velodrom ramp", 420.0)
	for side in [-1.0, 1.0]: # Along the drive itself, as far as nobody has to cross them.
		w._strip(road, 34.0, top, side, 0.0, 0.5, 0.14, Color("a39c8d"), 0.2, 4.6)
		w.barriers(road, 34.0, top - 1.0, side, 0.7, 0.9)
		w.people(road, 32.0, top, side, 1.5, 2, 0.85)
	w.commit("Velodrom drive", 420.0)

## The mouth in the edge of the roof, the tunnel, and what the Germans have to say about it.
func _velodrom_mouth() -> void:
	var pose := Transform3D(Basis(Vector3.UP, PI), Vector3(Berlin.HALL.x, w.berlin.velodrom.origin.y, w.berlin.velodrom.origin.z - 0.3))
	var up := Berlin.DROP # From the road here to the lawn.
	var concrete := World.lit(Color("c2beb2"), 0.22)
	for x in [-1.0, 1.0]: w.box(pose, Vector3(x * (WALL_X + 0.45), -0.2, 0.1), Vector3(0.9, up + 3.0, 1.3), concrete)
	w.box(pose, Vector3(0, TALL, 0.1), Vector3(WALL_X * 2.0 + 0.1, up + 2.8 - TALL, 1.3), concrete)
	for k in 16: w.box(pose, Vector3(-WALL_X + 0.25 + k * 0.488, TALL, 0.77), Vector3(0.488, 0.22, 0.05), World.lit(World.YELLOW if k % 2 else World.INK, 0.4))
	w._panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, up + 2.8, 0.45)), Vector2(8.8, 1.75), World.lit(Color("c8106e"), 0.5), [["VELODROM", 1.02, 250, w.SAIRA], ["6 TAGE BERLIN  ·  FAHRERLAGER  ·  BAHN", 0.34, 84, w.SAIRA, Color("ffe1a0")]])
	w._panel(pose * Transform3D(Basis.IDENTITY, Vector3(-WALL_X - 1.7, up - 0.1, 0.6)), Vector2(1.5, 1.15), World.lit(Color("f4f1e8"), 0.35), [["RADFAHRER", 0.86, 60, w.SAIRA, World.INK], ["ABSTEIGEN", 0.58, 60, w.SAIRA, World.INK], ["gilt heute nicht", 0.25, 38, w.SAIRA, Color("b3202c")]])
	w._panel(pose * Transform3D(Basis.IDENTITY, Vector3(WALL_X + 1.7, up - 0.1, 0.6)), Vector2(1.5, 1.15), World.lit(World.YELLOW, 0.35), [["3,3 m", 0.74, 96, w.SAIRA, World.INK], ["Durchfahrtshöhe", 0.28, 40, w.SAIRA, World.INK]])
	for x in [-1.0, 1.0]: w.halo(pose * Vector3(x * (WALL_X + 0.45), up + 3.2, 0.5), World.LAMP, 3.6)
	w.commit("Velodrom mouth", 700.0)
	# One tunnel for both directions, as in the Tiergarten.
	var road := Berlin.VELODROM
	var end: float = w.route.roads[road].length
	w.tube(road, end - Berlin.UNDER, end + 40.0, WALL_X, TALL, false, end + w.BLACK_AFTER)
	w.ribbon(road, end - Berlin.UNDER, end + w.BLACK_AFTER)
	w.commit("Velodrom tunnel", 260.0)
	# Across the round, for who comes out: the same rule as at the zoo.
	var sign := Transform3D(Basis.IDENTITY, w.route.at(Berlin.ROUND, w.berlin._nearest(w.route.roads[Berlin.ROUND], Vector2(Berlin.HALL.x, -330)), -9.4) - Vector3.UP * w.Path.ROAD_Y)
	w._panel(sign * Transform3D(Basis.IDENTITY, Vector3(0, 2.3, 0)), Vector2(5.6, 1.9), World.lit(World.BLUE, 0.4), [["EAST SIDE  →", 1.22, 130, w.SAIRA], ["VILLERS PRATTE  2,1 km  ·  RUNDE 5,0 km", 0.38, 58, w.SAIRA]])
	for x in [-2.0, 2.0]: w.batch("plain").bar(sign * Vector3(x, 0, -0.1), sign * Vector3(x, 2.4, -0.1), 0.12, Color("5a5f62"))
	w.commit("Velodrom way out", 300.0)

# --- along the Spree ----------------------------------------------------------------------------------------------------------------------------

## TRETLAGER: the hall of a dead bicycle factory, and since then the best club of the city. Behind
## every window the lights move on the beat, and so they do on the road. In the shader x and y are
## metres; the beat comes from the music itself (tour_sound).
func club() -> void:
	var place := w.beside(Berlin.ROUND, club_s, CLUB_AWAY) # +x is where the riders go.
	var brick := World.lit(Color("7a4030"), 0.10)
	var dark := World.lit(Color("4c2a22"), 0.07)
	var solid := w.batch("plain")
	var up := Vector3.UP
	const HALF := 24.0
	const DEEP := 24.0
	const WALL := 7.4
	const TOOTH := 2.9
	# The front: six bays, a window in each; the third one is the gate.
	for k in 6:
		var x := -HALF + k * 8.0
		var gate := k == 2
		var low := 0.0 if gate else 1.5
		var tall := 3.7 if gate else 6.3
		var a := x + (2.0 if gate else 1.0)
		var b := x + 8.0 - (2.0 if gate else 1.0)
		_club_wall(place, x, a, 0.0, WALL, brick)
		_club_wall(place, b, x + 8.0, 0.0, WALL, brick)
		_club_wall(place, a, b, tall, WALL, brick)
		if low > 0.0: _club_wall(place, a, b, 0.0, low, brick)
		_club_glass(place * Vector3(a, low, -0.3), place * Vector3(b, low, -0.3), tall - low, place.basis.z, a + HALF, low, 1.0 if gate else 0.0)
		for e in [a, b]: solid.block(place * Transform3D(Basis.IDENTITY, Vector3(e, low, -0.14)), Vector3(0.12, tall - low, 0.34), dark)
		w.box(place, Vector3((a + b) * 0.5, tall, 0.04), Vector3(b - a + 0.7, 0.34, 0.24), World.lit(Color("a8a094"), 0.12))
		if low > 0.0: w.box(place, Vector3((a + b) * 0.5, low - 0.18, 0.08), Vector3(b - a + 0.5, 0.18, 0.4), World.lit(Color("a8a094"), 0.12))
		w.box(place, Vector3(x, 0, 0.06), Vector3(0.9, WALL, 0.42), dark)
		# A saw-tooth roof; its glass looks back at who is coming.
		var ridge := WALL + TOOTH
		solid.triangle(place * Vector3(x, WALL, 0), place * Vector3(x + 8.0, WALL, 0), place * Vector3(x, ridge, 0), place.basis.z, brick)
		solid.triangle(place * Vector3(x, WALL, -DEEP), place * Vector3(x + 8.0, WALL, -DEEP), place * Vector3(x, ridge, -DEEP), -place.basis.z, dark)
		solid.quad(place * Vector3(x, ridge, 0.3), place * Vector3(x + 8.0, WALL, 0.3), place * Vector3(x + 8.0, WALL, -DEEP), place * Vector3(x, ridge, -DEEP), place.basis.x + up * 2.0, Color("2e3034"))
		_club_glass(place * Vector3(x, WALL + 0.35, -DEEP + 0.8), place * Vector3(x, WALL + 0.35, -0.8), TOOTH - 0.55, -place.basis.x, k * 8.0, 2.6, 0.5)
		solid.bar(place * Vector3(x, ridge, 0.3), place * Vector3(x, ridge, -DEEP), 0.26, Color("54575c"))
	w.box(place, Vector3(HALF, 0, 0.06), Vector3(0.9, WALL, 0.42), dark)
	w.box(place, Vector3(0, WALL - 0.1, 0.05), Vector3(HALF * 2.0 + 0.6, 0.3, 0.4), World.lit(Color("a8a094"), 0.10))
	# The gable that you ride towards: two tall windows and the name between them.
	var gable := place * Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-HALF, 0, -DEEP * 0.5))
	for x in [[-12.0, -10.2], [-4.6, 4.6], [10.2, 12.0]]: _club_wall(gable, x[0], x[1], 0.0, WALL, brick)
	for a in [-10.2, 4.6]:
		_club_wall(gable, a, a + 5.6, 0.0, 1.5, brick)
		_club_wall(gable, a, a + 5.6, 6.3, WALL, brick)
		_club_glass(gable * Vector3(a, 1.5, -0.3), gable * Vector3(a + 5.6, 1.5, -0.3), 4.8, gable.basis.z, a + 26.0, 1.5, 0.0)
		for e in [a, a + 5.6]: w.box(gable, Vector3(e, 1.5, -0.14), Vector3(0.12, 4.8, 0.34), dark)
	_club_wall(gable, -12.0, 12.0, WALL, WALL + TOOTH * 0.12, brick)
	solid.quad(place * Vector3(HALF, 0, 0), place * Vector3(HALF, 0, -DEEP), place * Vector3(HALF, WALL, -DEEP), place * Vector3(HALF, WALL, 0), place.basis.x, dark)
	solid.quad(place * Vector3(-HALF, 0, -DEEP), place * Vector3(HALF, 0, -DEEP), place * Vector3(HALF, WALL, -DEEP), place * Vector3(-HALF, WALL, -DEEP), -place.basis.z, dark)
	# The name, twice, in tubes; and what they say at the door.
	w.letters(place * Transform3D(Basis.IDENTITY, Vector3(8.0, WALL + 1.75, 0.9)), "TRETLAGER", 3.0, Color("ff58b4"), 520.0)
	for x in [2.0, 8.0, 14.0]: solid.bar(place * Vector3(x, WALL, 0.6), place * Vector3(x, WALL + 3.0, 0.6), 0.10, Color("1c1d20"))
	w.halo(place * Vector3(8.0, WALL + 1.7, 1.2), Color("c02a86"), 7.0)
	for item in [["TRET-", 4.7], ["LAGER", 2.9]]: w.letters(gable * Transform3D(Basis.IDENTITY, Vector3(0, item[1], 0.12)), item[0], 2.1, Color("5fe0ff"), 420.0)
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(-4.0, 4.55, 0.4)), Vector2(5.6, 1.2), Color("101114"), [["HEUTE LEIDER NICHT", 0.72, 108, w.SAIRA, Color("ff4fa0")], ["AUCH NICHT MIT HELM", 0.26, 54, w.SAIRA]])
	# The chimney still smokes, only different things.
	var stack := place * Vector3(17.0, 0.0, -DEEP - 5.0)
	w.column(stack, 1.7, 1.15, 27.0, World.lit(Color("6a3a2c"), 0.10), 12, 6)
	for k in 5: w.column(stack + up * (9.0 + k * 4.0), 1.75 - k * 0.08, 1.75 - k * 0.08, 0.35, World.lit(Color("ff58b4") if k % 2 else Color("5fe0ff"), 0.9), 12)
	# The cloakroom is a container. Bicycles pay as well.
	var box := place * Transform3D(Basis(Vector3.UP, 0.12), Vector3(-19.0, 0.12, 4.6))
	w.box(box, Vector3.ZERO, Vector3(6.0, 2.5, 2.4), World.lit(Color("2c7d74"), 0.14))
	for k in 11: w.box(box, Vector3(-2.75 + k * 0.55, 0.1, 1.2), Vector3(0.2, 2.3, 0.07), World.lit(Color("256a63"), 0.14))
	w.box(box, Vector3(0.9, 0.9, 1.22), Vector3(2.8, 1.2, 0.1), World.lit(Color("ffd894"), 0.85))
	w._panel(box * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 1.0)), Vector2(4.6, 0.9), Color("101114"), [["GARDEROBE", 0.62, 96, w.SAIRA], ["Jacke 2 €  ·  Rad 3 €  ·  Beine rasiert: frei", 0.24, 40, w.SAIRA]])
	w.halo(box * Vector3(0.9, 1.6, 1.8), World.LAMP, 3.0)
	_club_yard(place)
	w.commit("Club", 520.0)
	# Three searchlights on the roof. You see them long before you hear anything.
	var sweep := w.Batch.new()
	for k in 3:
		var foot := place * Vector3(-14.0 + k * 14.0, WALL + 1.5, -DEEP * 0.5)
		for uv in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			sweep.vertices.append(foot)
			sweep.normals.append(up)
			sweep.uvs.append(uv)
			var tint: Color = [Color("ff4fb0"), Color("5fd8ff"), Color("a070ff")][k]
			tint.a = k / 4.0
			sweep.colors.append(tint)
	var beams := MeshInstance3D.new()
	beams.name = "Club beams"
	beams.mesh = sweep.mesh()
	beams.material_override = w.paint("beam")
	beams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beams.custom_aabb = AABB(place.origin - Vector3(140, 0, 140), Vector3(280, 170, 280))
	beams.visibility_range_end = 1500.0
	w.add_child(beams)
	var queue := {}
	for i in 30: w.Crowd.add_to_group(queue, ["stand_f_talk", "stand_m_drink", "stand_f_drink", "stand_m_clap"][i % 4], place * Transform3D(Basis(Vector3.UP, -PI * 0.5 + w.rng.randf_range(-0.6, 0.6)), Vector3(-0.8 + i * 0.74, 0.12, 2.4 + 0.4 * sin(i * 1.7))), w.crowd.random_look(w.rng))
	for x in [-6.4, -1.9]: w.Crowd.add_to_group(queue, "stand_m_clap", place * Transform3D(Basis.IDENTITY, Vector3(x, 0.12, 1.2)), w.crowd.random_look(w.rng))
	w._emit(queue)

const CLUB_AWAY := -18.0

func _club_wall(pose: Transform3D, a: float, b: float, low: float, high: float, color: Color) -> void:
	w.batch("plain").quad(pose * Vector3(a, low, 0), pose * Vector3(b, low, 0), pose * Vector3(b, high, 0), pose * Vector3(a, high, 0), pose.basis.z, color)

## Glass from `a` to `b`, `tall` high. x and y are where the window is in the hall, in metres.
## kind 0 = a factory window, 0.5 = in the roof (nobody dances there), 1 = the open gate.
func _club_glass(a: Vector3, b: Vector3, tall: float, z: Vector3, x: float, y: float, kind: float) -> void:
	w.batch("club").quad(a, b, b + Vector3.UP * tall, a + Vector3.UP * tall, z, Color(kind, 1, 1, 1), Rect2(x, y + tall, a.distance_to(b), -tall))

## Concrete up to the pavement, and the light that falls on it and on the road.
func _club_yard(place: Transform3D) -> void:
	var floor_ := w.batch("plain")
	var spill := w.batch("spill")
	var road := Berlin.ROUND
	var half := w.route.half_width(road, club_s)
	var near := -half - 3.6
	var from := club_s - 30.0
	for k in 12:
		var a := from + k * 5.0
		var b := a + 5.0
		var at := func(s: float, lateral: float, high: float) -> Vector3: return w.route.at(road, s, lateral) + Vector3.UP * (high - w.Path.ROAD_Y)
		floor_.quad(at.call(a, CLUB_AWAY - 1.0, 0.115), at.call(b, CLUB_AWAY - 1.0, 0.115), at.call(b, near, 0.115), at.call(a, near, 0.115), Vector3.UP, World.lit(Color("55524d") if k % 2 else Color("5b5853"), 0.05))
		for part in [[CLUB_AWAY + 0.3, -half - 0.3, 0.16], [-half, half, w.Path.ROAD_Y + 0.02]]:
			spill.quad(at.call(a, part[0], part[2]), at.call(b, part[0], part[2]), at.call(b, part[1], part[2]), at.call(a, part[1], part[2]), Vector3.UP, Color.WHITE,
				Rect2(k * 5.0 - 6.0, part[1] - CLUB_AWAY, 5.0, part[0] - part[1]))

## 236 m of concrete, twelve paintings. All of them our own.
func gallery() -> void:
	var out := w.batch("murals")
	var solid := w.batch("plain")
	const TALL := 3.6
	var long := wall.y - wall.x
	var count := int(long / 14.4)
	for i in count:
		for k in 4:
			var s0 := wall.x + (i + k / 4.0) * 14.4
			var s1 := s0 + 3.6
			var p := _wall_at(s0)
			var q := _wall_at(s1)
			var pick := i % MURALS
			# The wall is on the right: for whoever looks at it, straight on is to the left.
			var uv := Rect2((pick % 2) * 0.5 + 0.5 * (3 - k) / 4.0 + 0.0004, (pick / 2) / 6.0 + 0.001, 0.125 - 0.0008, 1.0 / 6.0 - 0.002)
			var z: Vector3 = -w.route.right(Berlin.ROUND, s0)
			out.quad(q, p, p + Vector3.UP * TALL, q + Vector3.UP * TALL, z, Color.WHITE, uv)
			solid.quad(p - z * 0.24, q - z * 0.24, q - z * 0.24 + Vector3.UP * TALL, p - z * 0.24 + Vector3.UP * TALL, -z, Color("8f8b82"))
			solid.bar(p - z * 0.12 + Vector3.UP * (TALL + 0.05), q - z * 0.12 + Vector3.UP * (TALL + 0.05), 0.42, World.lit(Color("b5b0a4"), 0.10))
	for s in [wall.x, wall.x + count * 14.4]: solid.block(Transform3D(w.frame(Berlin.ROUND, s, 0.0).basis, _wall_at(s) + w.route.right(Berlin.ROUND, s) * 0.12), Vector3(0.26, TALL, 0.2), Color("8f8b82"))
	w.commit("East Side Gallery", 460.0)
	w._board(Berlin.ROUND, wall.x - 16.0, 6.4, Vector2(3.0, 1.3), World.BROWN, [["EAST SIDE GALLERY", 0.84, 74, w.SAIRA], ["bitte langsam  ·  oder auch nicht", 0.32, 44, w.SAIRA]])

func _wall_at(s: float) -> Vector3:
	var p := w.route.at(Berlin.ROUND, s, w.route.half_width(Berlin.ROUND, s) + 2.7)
	return p - Vector3.UP * w.Path.ROAD_Y

## Pointed arches, two towers in the middle, and the U-Bahn on top, on the left.
func oberbaum() -> void:
	var road := Berlin.ROUND
	var span := w.berlin.bridge
	var brick := Color("a98270")
	var out := w.batch("plain")
	var from := span.x - 4.0
	var to := span.y + 4.0
	w.ribbon(road, w.span_from("bridge"), w.span_from("kreuzberg"), 0.0, -1.0, 0.0, 0.0, true)
	var count := 40
	for i in count: # Deck, kerbs and the wall down to the water.
		var s0 := lerpf(w.span_from("bridge"), w.span_from("kreuzberg"), float(i) / count)
		var s1 := lerpf(w.span_from("bridge"), w.span_from("kreuzberg"), float(i + 1) / count)
		for side in [-1.0, 1.0]:
			var half := w.route.half_width(road, s0)
			var wide := 14.6 if side < 0.0 else 7.4
			var p := func(s: float, away: float, up: float) -> Vector3: return w.route.at(road, s, side * away) + Vector3.UP * up
			out.quad(p.call(s0, half, 0.12), p.call(s1, half, 0.12), p.call(s1, wide, 0.12), p.call(s0, wide, 0.12), Vector3.UP, World.lit(Color("7d776c"), 0.16 * World.pool(s0)))
			out.quad(p.call(s0, half, 0.0), p.call(s1, half, 0.0), p.call(s1, half, 0.12), p.call(s0, half, 0.12), -side * w.route.right(road, s0), Color("a39c8d"))
			out.quad(p.call(s0, wide, 0.12), p.call(s1, wide, 0.12), p.call(s1, wide, -7.0), p.call(s0, wide, -7.0), side * w.route.right(road, s0), World.lit(brick.darkened(0.25), 0.06))
			if side > 0.0: # Balustrade of brick.
				out.quad(p.call(s0, wide, 0.12), p.call(s1, wide, 0.12), p.call(s1, wide, 1.15), p.call(s0, wide, 1.15), -w.route.right(road, s0), World.lit(brick, 0.12))
				out.bar(p.call(s0, wide, 1.18), p.call(s1, wide, 1.18), 0.36, World.lit(Color("b8a68a"), 0.12))
	# The arcade under the U-Bahn: pillars and pointed arches.
	var s := from
	while s < to - 0.1:
		var e := minf(s + 6.0, to)
		for away in [U_AWAY - 3.2, U_AWAY + 3.2]:
			var a := w.route.at(road, s, -away)
			var b := w.route.at(road, e, -away)
			var top0 := a.y + U_Y - 0.6 - (a.y - w.Path.ROAD_Y)
			var facing: Vector3 = w.route.right(road, s) * (1.0 if away < U_AWAY else -1.0)
			out.block(Transform3D(w.frame(road, s, 0.0).basis, a), Vector3(1.0, top0 - a.y + 3.0, 1.0), World.lit(brick, 0.17))
			for f in [1.0, -1.0]:
				for k in 6: # Two arcs that meet in a point.
					var u0 := k / 6.0
					var u1 := (k + 1) / 6.0
					var rise := func(u: float) -> float: return lerpf(1.9, 4.5, pow(1.0 - absf(u * 2.0 - 1.0), 0.62))
					var g := a.lerp(b, u0)
					var h := a.lerp(b, u1)
					out.quad(Vector3(g.x, minf(a.y + rise.call(u0), top0 + 2.8), g.z), Vector3(h.x, minf(b.y + rise.call(u1), top0 + 2.8), h.z), Vector3(h.x, top0 + 3.4, h.z), Vector3(g.x, top0 + 3.4, g.z), facing * f, World.lit(brick.lightened(0.04 * (k % 2)), 0.17 if f > 0.0 else 0.26))
		w.halo(w.route.at(road, (s + e) * 0.5, -U_AWAY) + Vector3.UP * 3.0, World.LAMP, 2.6)
		s = e
	w.commit("Oberbaumbruecke", 900.0)
	# The towers: 34 m, a crown of battlements, and a pointed hat.
	for away in [-(U_AWAY + 4.6), 9.4]:
		var middle := (span.x + span.y) * 0.5
		var foot := w.route.at(road, middle, away)
		foot.y = -3.0
		var shade := func(t: float, u: float) -> Color: return World.flood(brick.darkened(0.08 if int(u * 16.0) % 2 else 0.0), t * 26.0, 0.36, 24.0)
		w.column(foot, 3.0, 2.8, 25.0, shade, 16, 6)
		w.column(foot + Vector3.UP * 25.0, 2.8, 3.5, 1.4, World.lit(brick, 0.26), 16)
		for k in 8: w.box(Transform3D(Basis(Vector3.UP, TAU * k / 8.0), foot), Vector3(0, 26.4, 3.2), Vector3(1.4, 1.5, 0.6), World.lit(brick, 0.24))
		w.column(foot + Vector3.UP * 26.4, 2.7, 0.05, 9.0, World.lit(Color("56756a"), 0.14), 14)
		for k in 5: w.box(Transform3D(Basis(Vector3.UP, TAU * k / 5.0), foot), Vector3(0, 12.0 + 2.6 * (k % 3), 2.86), Vector3(0.6, 1.7, 0.16), World.lit(Color("ffcf86"), 0.7))
		w.halo(foot + Vector3.UP * 5.0, World.LAMP, 6.0)
	w.commit("Oberbaum towers", 1200.0)
	w._board(road, w.span_from("bridge") + 12.0, 6.2, Vector2(3.0, 1.5), World.YELLOW, [["OBERBAUMBRÜCKE", 0.98, 74, w.SAIRA, World.INK], ["KREUZBERG", 0.44, 74, w.SAIRA, World.INK]])
	_ubahn_deck(from, w.by(880, 420))

## The steel viaduct in Kreuzberg, with a station.
func ubahn() -> void:
	_ubahn_deck(w.by(880, 420), w.span_from("mitte") + 10.0)
	var place := w.beside(Berlin.ROUND, station_s, -U_AWAY)
	var out := w.batch("plain")
	for k in 9: # Roof of the station, glass and iron.
		var z := -20.0 + k * 5.0
		for f in [-1.0, 1.0]:
			out.bar(place * Vector3(z, U_Y + 0.4, f * 4.2), place * Vector3(z, U_Y + 4.4, f * 4.2), 0.16, IRON)
			if k < 8: out.quad(place * Vector3(z, U_Y + 4.4, f * 4.8), place * Vector3(z + 5.0, U_Y + 4.4, f * 4.8), place * Vector3(z + 5.0, U_Y + 6.0, 0), place * Vector3(z, U_Y + 6.0, 0), place.basis.z * f + Vector3.UP, World.lit(Color("5b6d68"), 0.12))
			if k < 8: out.quad(place * Vector3(z, U_Y + 0.6, f * 4.25), place * Vector3(z + 4.8, U_Y + 0.6, f * 4.25), place * Vector3(z + 4.8, U_Y + 3.6, f * 4.25), place * Vector3(z, U_Y + 3.6, f * 4.25), place.basis.z * f, World.lit(Color("ffe3b0"), 0.5))
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(0, U_Y + 1.4, 4.4)), Vector2(12.0, 1.4), World.lit(World.BLUE, 0.45), [["U  KOTTBUSSER BERG", 0.70, 170, w.SAIRA]])
	w.commit("U station", 520.0)

## Under the viaduct a snack bar, across the road two plinths. See berlin_city_bear.gd.
func two_bears() -> void:
	var road := Berlin.ROUND
	var place := w.beside(road, bear_s, -U_AWAY)
	_kiosk(place, 5.0, World.lit(Color("3a6a52"), 0.14), Color("e0a526"))
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(0, 3.10, 1.3)), Vector2(5.4, 1.35), World.lit(Color("e0a526"), 0.5), [["BÄRENHUNGER", 0.84, 180, w.SAIRA, Color("33200f")], ["BROT MIT ALLEM  ·  SEIT GESTERN", 0.27, 60, w.SAIRA, Color("33200f")]])
	w._panel(place * Transform3D(Basis.IDENTITY, Vector3(1.4, 1.35, -0.94)), Vector2(1.9, 1.25), Color("23262a"), [["Brot mit allem", 0.96, 42, w.SAIRA], ["Brot mit Honig", 0.64, 42, w.SAIRA], ["Lachs: ausverkauft", 0.32, 42, w.SAIRA, World.YELLOW]])
	_table(place, 3.9, 1.8)
	var stool := place * Vector3(-4.7, 0.1, 4.3) # A table of his own size.
	w.column(stool, 0.09, 0.09, 1.25, Color("8b9094"), 8)
	w.disc(stool + Vector3.UP * 1.26, 0.5, World.lit(Color("d9d4c6"), 0.14), 16)
	w.box(place, Vector3(-4.7, 1.37, 4.3), Vector3(0.42, 0.03, 0.30), Color("f4f1e6"))
	_guests(place, [Vector3(4.4, -1.5, 1.6), Vector3(3.4, 1.6, 2.2), Vector3(0.6, PI, 2.5)])
	w.commit("Snack bar", 380.0)
	# The square: a low wall, a hedge, two stones with a name, and light from below.
	var stone := Color("a59c8c")
	var spots := [Vector2(bear_s + 3.5, 7.0), Vector2(bear_s + 9.0, 7.0)]
	var square := w.beside(road, bear_s + 6.0, 10.8)
	w.box(square, Vector3(0, 0.0, -5.6), Vector3(17.0, 3.0, 0.5), World.flood(Color("7a4634"), 0.0, 0.22))
	w.box(square, Vector3(0, 3.0, -5.6), Vector3(17.2, 0.2, 0.7), World.lit(stone, 0.12))
	for k in 9: w.box(square, Vector3(-7.2 + k * 1.8, 0.0, -4.4), Vector3(1.75, 1.0 + 0.12 * sin(k * 2.1), 1.1), World.lit(Color("2f5230"), 0.10))
	w._panel(square * Transform3D(Basis.IDENTITY, Vector3(0, 2.1, -5.28)), Vector2(4.6, 0.9), World.lit(Color("f4f1e8"), 0.3), [["BÄRENPLATZ", 0.45, 120, w.SAIRA, World.INK]])
	for i in 2:
		var pose := w.beside(road, spots[i].x, spots[i].y)
		w.box(pose, Vector3(0, 0, 0), Vector3(1.9, 0.24, 1.9), World.lit(stone.darkened(0.2), 0.10))
		w.box(pose, Vector3(0, 0.24, 0), Vector3(1.5, w.life.bears.PLINTH - 0.36, 1.5), World.lit(stone, 0.16))
		w.box(pose, Vector3(0, w.life.bears.PLINTH - 0.12, 0), Vector3(1.7, 0.12, 1.7), World.lit(stone.lightened(0.1), 0.18))
		w._panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0.36, 0.77)), Vector2(1.1, 0.40), Color("6b5426"), [["BÄR NR. %d" % (2 - i), 0.28, 34, w.SAIRA, Color("ffe7a8")], [["unbefristet", "seit 1844 pünktlich"][i], 0.12, 20, w.SAIRA, Color("ffe7a8")]])
		w.halo(pose * Vector3(0.0, 1.2, 1.2), Color("ffce8a"), 2.6)
	# The blind side of the next house (19.2 m wide, its middle 33 m on) tells you what not to do.
	var gable := w.beside(road, bear_s + 33.0, 9.4) * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(9.75, 0, -6.0))
	w._panel(gable * Transform3D(Basis.IDENTITY, Vector3(0, 3.4, 0)), Vector2(11.4, 7.2), World.lit(Color("d8a23c"), 0.34), [["BÄREN BITTE", 4.55, 250, w.SAIRA, Color("33200f")], ["NICHT FÜTTERN", 2.65, 250, w.SAIRA, Color("33200f")], ["AUCH NICHT DIE AUS BRONZE", 1.0, 92, w.SAIRA, Color("6d3b1c")]])
	w.commit("Bear square", 380.0)
	var paper := Node3D.new()
	paper.name = "Back soon"
	paper.transform = w.beside(road, spots[0].x, spots[0].y) * Transform3D(Basis(Vector3.UP, -0.75), Vector3(0, w.life.bears.PLINTH, 0))
	var sheet := MeshInstance3D.new()
	sheet.mesh = BoxMesh.new()
	(sheet.mesh as BoxMesh).size = Vector3(1.15, 0.72, 0.03)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color("f6f0d8")
	white.emission_enabled = true
	white.emission = Color("f6f0d8") * 0.35
	sheet.material_override = white
	sheet.position = Vector3(0, 0.40, 0)
	sheet.rotation.z = 0.05
	paper.add_child(sheet)
	for line in [["BIN GLEICH", 0.14], ["ZURÜCK", -0.14]]:
		var text := Label3D.new()
		text.text = line[0]
		text.font = load(w.SAIRA)
		text.font_size = 96
		text.pixel_size = 0.0021
		text.modulate = Color("1d1c1a")
		text.outline_size = 0
		text.position = Vector3(0, line[1], 0.02)
		sheet.add_child(text)
	w.add_child(paper)
	w.life.bears.place(Vector2(bear_s - 3.9, -U_AWAY + 3.6), spots[0], spots[1], paper)

func _ubahn_deck(from: float, to: float) -> void:
	var road := Berlin.ROUND
	var out := w.batch("plain")
	var iron := Color("71897d")
	var s := from
	while s < to - 0.1:
		var e := minf(s + 6.0, to)
		var a := w.route.at(road, s, -U_AWAY)
		var b := w.route.at(road, e, -U_AWAY)
		var right := w.route.right(road, s)
		var on_bridge := s < w.berlin.bridge.y + 4.0
		a.y = _rail(s)
		b.y = _rail(e)
		for f in [-1.0, 1.0]:
			var u: Vector3 = right * f * 3.7
			out.quad(a + u - Vector3.UP * 1.1, b + u - Vector3.UP * 1.1, b + u + Vector3.UP * 0.5, a + u + Vector3.UP * 0.5, right * f, World.lit(iron, 0.14) if not on_bridge else World.lit(Color("a98270"), 0.17))
			out.bar(a + u + Vector3.UP * 1.4, b + u + Vector3.UP * 1.4, 0.07, iron)
			if not on_bridge and int(s / 6.0) % 3 == 0: # Pillars with a bow.
				var foot := Vector3(a.x + u.x * 0.8, 0, a.z + u.z * 0.8)
				out.bar(foot, foot + Vector3.UP * (a.y - 1.0), 0.42, World.lit(iron, 0.14))
				out.bar(foot + Vector3.UP * (a.y - 2.6), a - Vector3.UP * 0.9, 0.24, iron)
		out.quad(a - right * 3.7, b - right * 3.7, b + right * 3.7, a + right * 3.7, Vector3.UP, Color("4b4a46"))
		out.quad(a - right * 3.7 - Vector3.UP * 1.0, b - right * 3.7 - Vector3.UP * 1.0, b + right * 3.7 - Vector3.UP * 1.0, a + right * 3.7 - Vector3.UP * 1.0, Vector3.DOWN, World.lit(Color("6b7a74"), 0.12))
		s = e
	w.commit("U-Bahn %d" % int(from), 700.0)

## Height of the rails: over the hump of the bridge a little higher than over the street.
func _rail(s: float) -> float: return U_Y + 2.6 * smoothstep(w.berlin.bridge.y + 90.0, w.berlin.bridge.y - 6.0, s)

# --- Mitte ----------------------------------------------------------------------------------------------------------------------------------------

func charlie_signs() -> void:
	w._board(Berlin.ROUND, w.span_from("mitte") + 26.0, 6.3, Vector2(2.9, 1.3), World.BROWN, [["CHECKPOINT CHARLIE", 0.84, 68, w.SAIRA], ["300 m  ·  Papiere bereithalten", 0.32, 46, w.SAIRA]])

## The hut in the middle of the street, and the sign in three languages. The sector is a timed one.
func checkpoint() -> void:
	var s := checkpoint_s
	var pose := w.frame(Berlin.ROUND, s, -7.0, -w.Path.ROAD_Y).rotated_local(Vector3.UP, PI)
	w.box(pose, Vector3(0, 0, 0), Vector3(2.7, 2.7, 4.4), World.lit(Color("eeece4"), 0.14))
	w.box(pose, Vector3(0, 2.7, 0), Vector3(3.2, 0.24, 5.0), Color("c9c6bc"))
	for f in [-1.0, 1.0]: w.box(pose, Vector3(0, 1.1, f * 2.21), Vector3(1.9, 1.1, 0.04), World.lit(Color("ffe0a0"), 0.7))
	w.box(pose, Vector3(-1.36, 1.1, 0), Vector3(0.04, 1.1, 3.2), World.lit(Color("ffe0a0"), 0.7))
	w._panel(pose * Transform3D(Basis.IDENTITY, Vector3(0, 3.0, 2.3)), Vector2(3.0, 0.7), World.lit(Color("eeece4"), 0.4), [["CHECKPOINT CHARLIE", 0.34, 58, w.SAIRA, World.INK]])
	for k in 14: w.ball(pose * Vector3(-1.9 + (k % 7) * 0.62, 0.18 + 0.30 * (k / 7), 3.5), Vector3(0.36, 0.18, 0.24), Color("a8976c"), 7, 4)
	# The bar is up: whoever comes on a bicycle may pass.
	w.box(pose, Vector3(-2.2, 0, 1.0), Vector3(0.4, 1.1, 0.4), Color("6b7376"))
	for k in 8: w.batch("plain").bar(pose * Vector3(-2.2 - k * 0.10, 1.1 + k * 0.68, 1.0), pose * Vector3(-2.3 - k * 0.10, 1.78 + k * 0.68, 1.0), 0.15, World.lit(Color("d62031") if k % 2 else Color("f4f1e6"), 0.2))
	w.halo(pose * Vector3(0, 2.4, 2.8), World.LAMP, 4.0)
	w.commit("Checkpoint", 420.0)
	w._board(Berlin.ROUND, s + 9.0, 6.4, Vector2(3.5, 2.5), Color("eeece4"), [["YOU ARE LEAVING", 2.12, 62, w.SAIRA, World.INK], ["THE TIMED SECTOR", 1.74, 62, w.SAIRA, World.INK], ["VOUS SORTEZ DU SECTEUR CHRONOMÉTRÉ", 1.26, 40, w.SAIRA, World.INK], ["SIE VERLASSEN DEN ZEITSEKTOR", 0.90, 40, w.SAIRA, World.INK], ["(U VERLAAT DE TIJDZONE)", 0.36, 38, w.SAIRA, Color("6b6962")]], 1.1)
	w.wall_line(Berlin.ROUND, s + 24.0)
	w.commit("Wall line", 120.0)

func potsdamer_platz() -> void:
	# Left: a tower of glass with a round front. Right: a tower of bricks that gets narrower, and the S-Bahn runs into it.
	var glass := Vector3(-22, 0, 434)
	const FLOORS := 22
	var out := w.batch("fronts")
	for k in 12:
		var a := PI + PI * k / 12.0
		var b := PI + PI * (k + 1) / 12.0
		var u := glass + Vector3(cos(a), 0, sin(a) * 0.9) * 15.0
		var v := glass + Vector3(cos(b), 0, sin(b) * 0.9) * 15.0
		for f in FLOORS / 4 + 1: out.quad(u + Vector3.UP * f * 4 * World.FLOOR, v + Vector3.UP * f * 4 * World.FLOOR, v + Vector3.UP * (f + 1) * 4 * World.FLOOR, u + Vector3.UP * (f + 1) * 4 * World.FLOOR, u + v - glass * 2.0, Color(1, 1, 1, fposmod(0.13 * k + 0.29 * f, 0.9) + 0.05), World.bays(4 + (k % 4), 4, 1.2, 4))
	var high := (FLOORS / 4 + 1) * 4 * World.FLOOR
	w.box(Transform3D(Basis.IDENTITY, glass), Vector3(0, 0, 9.0), Vector3(30.0, high + 5.0, 18.0), Color("2b3640"))
	w.disc(glass + Vector3.UP * high, 15.0, Color("2b3640"), 24)
	w.box(Transform3D(Basis.IDENTITY, glass), Vector3(0, high + 5.0, 0.2), Vector3(26.0, 0.6, 0.6), World.lit(Color("cfe6ff"), 0.9))
	var tall := 0.0
	for item in [[9, 13, 26.0], [6, 5, 18.0], [4, 3, 11.0]]:
		for facing in 4:
			var pose := Transform3D(Basis(Vector3.UP, facing * PI * 0.5), Vector3(-44, tall, 366))
			var half: float = item[0] * World.BAY * 0.5
			w.house_front(pose * Transform3D(Basis.IDENTITY, Vector3(0, 0, half)), item[0], item[1], World.BRICK, 9 if tall == 0.0 else -1, Color("e8b49c"), 1.0, false)
		tall += item[1] * World.FLOOR + (World.SHOP if tall == 0.0 else 0.0) + 0.6
		w.box(Transform3D(Basis.IDENTITY, Vector3(-44, tall - 0.6, 366)), Vector3.ZERO, Vector3(item[0] * World.BAY + 0.6, 0.6, item[0] * World.BAY + 0.6), World.lit(Color("d9b25a"), 0.3))
	w.commit("Potsdamer towers", 1300.0)
	# Between and behind them: a tent of glass over a square; its colour changes all evening.
	roof_paint = StandardMaterial3D.new()
	roof_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	roof_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	roof_paint.vertex_color_use_as_albedo = true
	roof_paint.albedo_color = Color("5a7ae0")
	var tent = World.Batch.new()
	var middle := Vector3(24, 0, 452)
	for k in 26:
		var a := TAU * k / 26.0
		var b := TAU * (k + 1) / 26.0
		var rim := func(t: float) -> Vector3: return middle + Vector3(cos(t) * 24.0, 30.0 + 2.6 * sin(t * 2.0), sin(t) * 17.0)
		var hub := middle + Vector3(2.0, 43.0, -2.0)
		tent.quad(rim.call(a), rim.call(b), hub + (rim.call(b) - hub) * 0.12, hub + (rim.call(a) - hub) * 0.12, Vector3.UP, Color.WHITE.darkened(0.30 if k % 2 else 0.05))
	var node := MeshInstance3D.new()
	node.name = "TentRoof"
	node.mesh = tent.mesh()
	node.material_override = roof_paint
	node.visibility_range_end = 900.0
	w.add_child(node)
	# Three houses of glass carry it.
	for item in [[Vector3(57, 0, 436), 6, 0.0], [Vector3(24, 0, 474), 15, 0.0], [Vector3(-2, 0, 452), 5, 0.0]]: w.house_front(w.stand(item[0].x, 0, item[0].z, Vector3.FORWARD), item[1], 7, World.GLASS, 9, Color.WHITE, 16.0 if item[1] < 10 else 10.0)
	w.batch("plain").bar(middle + Vector3(2, 24, -2), middle + Vector3(2, 47, -2), 0.7, World.lit(Color("dfe6ea"), 0.3))
	w.halo(middle + Vector3(2, 38, -2), Color("8aa8ff"), 8.0)
	w.commit("Tent mast", 900.0)
	# The first traffic lights of Europe stood here: a small tower with a clock. Green, for once.
	var tower := w.beside(Berlin.ROUND, w.by(-8, 400), -9.6)
	for k in 5: w.batch("plain").bar(tower * Vector3(cos(TAU * k / 5.0) * 1.1, 0, sin(TAU * k / 5.0) * 1.1), tower * Vector3(cos(TAU * k / 5.0) * 0.9, 5.2, sin(TAU * k / 5.0) * 0.9), 0.14, Color("2f4a3e"))
	w.column(tower * Vector3(0, 5.2, 0), 1.5, 1.5, 1.6, func(_t: float, u: float) -> Color: return World.lit(Color("ffe0a0"), 0.5) if int(u * 10.0) % 2 else Color("2f4a3e"), 10)
	w.column(tower * Vector3(0, 6.8, 0), 1.7, 1.4, 1.3, Color("3a5a4c"), 10)
	for f in [-1.0, 1.0]:
		for k in 3: w.ball(tower * Vector3(f * 1.45, 7.45, -0.5 + k * 0.5), Vector3.ONE * 0.2, World.lit([Color("3a1512"), Color("3a3012"), Color("3aff6a")][k], 1.0 if k == 2 else 0.1), 8, 5)
		w.halo(tower * Vector3(f * 1.6, 7.45, 0.5), Color("3aff6a"), 1.8)
	w.wall_line(Berlin.ROUND, w.by(40, 400))
	w._board(Berlin.ROUND, w.span_from("platz") + 20.0, 6.8, Vector2(2.9, 1.2), World.BLUE, [["POTSDAMER PLATZ", 0.78, 78, w.SAIRA], ["Windkanal  ·  kostenlos", 0.28, 48, w.SAIRA]])
	w.commit("Traffic tower", 420.0)
