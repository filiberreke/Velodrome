extends RefCounted
## What EuroMax Cycling says about your ride. Each remark falls once per ride, and never
## before the previous one has had its time on screen.
const PLACES := [["AVENUE", 90.0], ["SCHUMAN", 470.0], ["WINNERS", 610.0]]
const RACE := ["FLAMME", "KUIPKE"] ## About cars and riders: not for who rides alone.
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
var ride: Node
var said := {}
var queue: Array[Array] = []
var busy := 0.0
const PATIENCE := 7.0 ## Whatever waits longer than this is about something you have already passed.
var last_place := {}

func _init(tour: Node) -> void: ride = tour

func start() -> void:
	said.clear()
	queue.clear()
	if ride.indoors():
		say({"gent": "TUNNEL", "berlin": "PLATFORM"}.get(ride.place, "CELLAR"))
		return
	say("RAIN" if ride.air.wet else ("AGAIN" if ride.rides > 0 else "OUT"))

func say(key: String, values := {}, urgent := false) -> void:
	if said.has(key) or ride.convoy.alone and key in RACE: return
	said[key] = true
	var text := String(TranslationServer.translate("TOUR_TV_" + key))
	values["name"] = _name()
	for item in values: text = text.replace("{%s}" % item, str(values[item]))
	text = text.left(1).to_upper() + text.substr(1)
	if urgent:
		queue.clear()
		busy = 0.0
	queue.append([text, clampf(2.4 + text.length() * 0.045, 3.5, 7.0), PATIENCE])

func sector(key: String, seconds: float, place: int) -> void:
	if place == 1 and ride.records.times(ride.ranking(), key).size() > 1: say("RECORD_" + _kind(key), {"time": Records.clock(seconds)}, true)
	elif key == "arenberg": say("SURVIVED")

## The time trial along the river is no climb.
func _kind(key: String) -> String:
	return key.to_upper() if key in ["crupelandt", "arbre", "arenberg"] else ("STREET" if key in ["juni", "allee", "charlie"] else "FLAT" if key == "ambleve" else "CLIMB")

## Three ways to say it, so that it does not wear off.
func duel(result: Dictionary) -> void:
	var won: bool = result.rival < 0
	for i in 3:
		var line := "DUEL_%s_%d" % ["WON" if won else "LOST", i + 1]
		if said.has(line): continue
		say(line, {} if won else {"rival": _country(ride.convoy.RIVALS[result.rival].name)})
		return

func finish(rank: int, winner: String) -> void:
	if rank == 1: say("WON" + {"gent": "_GENT", "velodrome": "_VILLERS", "berlin": "_BERLIN"}.get(ride.place, ""), {}, true)
	else: say("LOST", {"winner": _country(winner), "rank": rank}, true)

## "JIJ" is what the game calls a player without a name; no commentator says that.
func _name() -> String:
	var known := String(ride.game.player_display_name).strip_edges()
	return String(TranslationServer.translate("TOUR_TV_NOBODY")) if known.to_upper() in ["", "JIJ", "YOU"] else known

func _country(code: String) -> String:
	return String(TranslationServer.translate("TOUR_COUNTRY_" + code))

func follow(dt: float) -> void:
	busy -= dt
	for line in queue: line[2] -= dt
	queue = queue.filter(func(line): return line[2] > 0.0)
	if ride.outside: _watch_road()
	elif not ride.finale.is_empty(): _watch_finale()
	if busy <= 0.0 and not queue.is_empty():
		var line: Array = queue.pop_front()
		busy = float(line[1]) + 1.2
		ride.hud.say(line[0], line[1])

func _watch_road() -> void:
	var route = ride.route
	for item in PLACES if ride.place == "roubaix" and ride.way != ride.Route.WAY_HOME else []:
		if ride.progress > item[1] and ride.progress < item[1] + 60.0: say(item[0])
	if ride.hell and ride.progress < route.fork_s + 60.0: say("HELL")
	if ride.place == "roubaix" and ride.way != ride.Route.WAY_HOME:
		var spot: Dictionary = route.locate(ride.progress, ride.way)
		if spot.road == ride.Route.CITY and absf(spot.s - ride.streets.fan_s + 22.0) < 14.0: say("LOTTE")
		if spot.road == ride.Route.HELL and absf(spot.s - route.castle_s + 95.0) < 25.0: say("CHATEAU")
	if ride.convoy.visit == "beside": say("BESIDE")
	_watch_flanders()
	if ride.place == "ardennes": _watch_ardennes()
	elif ride.place == "berlin_city": _watch_berlin()
	var choice: Dictionary = ride.next_fork()
	for item in ride.sectors():
		if not choice.is_empty() and item[1] > choice.s: continue # You may never get there.
		var ahead: float = item[1] - ride.progress
		if ahead > 0.0 and ahead < 70.0: say(String(item[0]).to_upper())
	if not ride.in_sector.is_empty():
		var gap: float = ride.sector_gap()
		if is_finite(gap) and ride.progress - ride.sector_from > ride.sector_length(ride.in_sector) * 0.55:
			if gap < -0.4: say("AHEAD_" + _kind(ride.in_sector))
			elif gap > 1.5: say("BEHIND" if _cobbles() else "BEHIND_ROAD")
		for i in ride.convoy.rivals.size() if not ride.convoy.alone else 0:
			if ride.convoy.rivals[i].progress - ride.progress > 10.5: say("ATTACK" if _cobbles() else "ATTACK_ROAD", {"rival": _country(ride.convoy.RIVALS[i].name)})
	if ride.place != "roubaix" or ride.way == ride.Route.WAY_GENT: return
	var left: float = route.total(ride.way) - ride.progress
	if left < 240.0 and left > 180.0: say("FLAMME")
	if left < 60.0: say("VELODROME")

func _cobbles() -> bool:
	var spot: Dictionary = ride.route.locate(ride.progress, ride.way)
	return ride.route.crr(spot.road, spot.s) > 0.0

func _watch_flanders() -> void:
	if ride.place == "roubaix" and ride.way == ride.Route.WAY_GENT: say("TO_GENT")
	if ride.place != "flanders": return
	var spot: Dictionary = ride.route.locate(ride.progress, ride.way)
	var key: String = ride.route.roads[spot.road].section(spot.s).key
	var left: float = ride.route.total(ride.way) - ride.progress
	for item in ride.heard: if HEARD_GHENT.has(item): say(HEARD_GHENT[item], {}, true)
	if ride.way == 3:
		var land = ride.route
		if spot.road == 4:
			for item in [["CENTRUM", 26.0], ["GRAVENSTEEN", land.castle_s - 52.0], ["DULLE_GRIET", 566.0]]:
				if absf(spot.s - item[1]) < 9.0: say(item[0])
			if spot.s > land.roads[4].length - 120.0: say("LEAVE_GENT")
		return
	if ride.way == 7: # The other way: what you meet first is what you saw last.
		var land = ride.route
		var here: float = land.north_c - ride.progress
		for item in [["CENTRUM_NORTH", land.roads[4].length + 60.0], ["DULLE_GRIET", 668.0], ["GRAVENSTEEN", land.castle_s + 46.0], ["HILLS_NORTH", -190.0]]:
			if absf(here - item[1]) < 9.0: say(item[0])
		if ride.climb < -15.0: say("DOWN_KOPPENBERG")
		if left < 230.0: say("BORDER")
		return
	if ride.way == 4:
		say("ALL_AGAIN", {}, true)
		return
	if ride.way == 0:
		if ride.progress > 70.0 and ride.progress < 200.0 and ride.laps == 0: say("FLANDERS")
		if ride.progress > 2600.0 and ride.progress < 2900.0: say("DOWNHILL")
	else:
		if ride.progress > 80.0 and ride.progress < 200.0: say("LEAVE_GENT")
		if ride.way == 2: say("SHORT_CUT")
		if key == "canal": say("CANAL")
		if absf(ride.progress - ride.hills.yacht_s + 130.0) < 30.0: say("YACHT")
		if ride.hills.bridge_rings(ride) and ride.hills.drawbridge.closing: say("DRAWBRIDGE")
	if ride.climb > 17.0: say("STEEP")
	if key == "city" and ride.way == 0: say("TOWERS")
	if left < 170.0 and ride.way == 0: say("KUIPKE")
	if left < 230.0 and ride.way == 1: say("BORDER")

const HEARD_GHENT := {"heist": "HEIST", "judges": "JUDGES", "wetteren": "WETTEREN", "heist_again": "HEIST_AGAIN", "heist_back": "HEIST_BACK", "baptist": "BAPTIST", "returned": "RETURNED"}

const HEARD := {"truck": "TRUCK", "boar": "BOARS", "deer": "DEER", "eddy": "EDDY", "kannibaal": "KANNIBAAL", "gentleman": "GENTLEMAN", "adieu": "ADIEU", "racer": "RACER", "kayak": "KAYAK", "bmx": "BMX", "hiker": "HITCHHIKER"}

func _watch_ardennes() -> void:
	var spot: Dictionary = ride.route.locate(ride.progress, ride.way)
	var next_up: bool = ride.hud.plate_left > 0.0 and ride.in_sector.is_empty() # A climb is about to begin.
	for item in ride.heard:
		if item == "kayak" and (busy > 0.0 or not queue.is_empty() or next_up or ride.progress < 250.0): continue # Later, if he is still there.
		if item == "kannibaal" and spot.road == 4: say("KANNIBAAL_FLAT")
		elif item == "eddy" and ride.way not in [0, 1, 2, 6, 7]: say("EDDY_VALLEY")
		elif HEARD.has(item): say(HEARD[item], {}, item in ["boar", "deer", "bmx", "hiker"])
	var key: String = ride.route.roads[spot.road].section(spot.s).key
	var there: Node = ride.wallonia
	var near := func(road: int, s: float, before: float) -> bool: return spot.road == road and absf(s - before - spot.s) < 14.0
	if ride.way == 0 and ride.progress > 62.0 and ride.progress < 200.0: say("SNOW" if ride.air.snowing else "ARDENNES")
	if ride.way == 1 and ride.progress > 80.0 and ride.progress < 200.0: say("LEAVE_VILLERS")
	if near.call(0, ride.route.span(0, "foot").from + 30.0, 32.0): say("GIRAFFES")
	if near.call(0, there.bar_s, 34.0): say("CHAMPAGNE")
	if near.call(0, there.hills.data.marks.attic, 44.0): say("ATTIC", {}, true)
	if near.call(0, there.chalet_s, 70.0): say("CHALET")
	if near.call(1, there.monument_s, 30.0): say("MONUMENT")
	if spot.road == 3 and spot.s > 90.0 and spot.s < 200.0: say("RAVEL")
	if near.call(3, there.halt_s, 40.0): say("HALT")
	if spot.road == 4:
		var works: float = there.works.from
		if spot.s > 60.0 and spot.s < 160.0: say("FLAT")
		if near.call(4, ride.route.span(4, "ambleve").from, 50.0): say("AMBLEVE")
		var marks: Dictionary = there.hills.data.marks
		if near.call(4, 330.0, 0.0): say("DOYENNE") # After the time trial has started.
		if near.call(4, marks.falls, 62.0): say("WATERFALL")
		if near.call(4, marks.cave, 70.0): say("CAVE")
		if near.call(4, marks.bridge, 60.0): say("BRIDGE")
		if near.call(4, marks.ponies, 52.0): say("PONY_MEADOW")
		if near.call(4, marks.safari, 46.0): say("SAFARI")
		for item in [["ZONING", -30.0], ["KOPWERK", 58.0], ["PATATE", 168.0], ["PURSOET", 292.0], ["GILBERT", 372.0], ["POSTMAN", 505.0], ["PRONO", 552.0], ["PRAAT", 664.0]]:
			if near.call(4, works + item[1], 0.0): say(item[0], {}, item[0] in ["POSTMAN", "PRONO"])
		if ride.laps > 0 and spot.s > ride.route.gate_s + 40.0: say("AGAIN_FLAT")
	if spot.road == 0 and key == "town": say("VILLERS")
	if spot.road == 0 and key == "plaza": say("HOME")
	if ride.climb > 17.0: say("STEEP")
	if spot.road == 1 and key == "border": say("UNDER_GENT")
	if ride.way == there.ardennes.WAY_BERLIN and spot.road == there.ardennes.METRO: say("METRO", {}, true)
	if ride.way == there.ardennes.WAY_FROM_BERLIN and spot.road == there.ardennes.FROM_METRO: say("FROM_METRO", {}, true)

const HEARD_BERLIN := {"leo": "LEO", "roar": "LEO_RUNS", "near": "LEO_NEAR", "sausage": "SAUSAGE", "supper": "SUPPER", "bear": "BEAR", "bronze": "BEAR_HOME", "bear_caught": "BEAR_CAUGHT"}

## Leo and the bear go before everything else. For the rest: what comes into view about now.
func _watch_berlin() -> void:
	for item in ride.heard: if HEARD_BERLIN.has(item): say(HEARD_BERLIN[item], {}, item != "bronze") # First let them finish about the bear.
	var spot: Dictionary = ride.route.locate(ride.progress, ride.way)
	if spot.road in [0, 4]:
		if spot.s > 50.0: say("BERLIN")
		return
	if spot.road == 3:
		say("INTO_HALL", {}, true)
		return
	if spot.road == 2:
		say("LEAVE_BERLIN", {}, true)
		return
	var town = ride.capital.works
	var there: Node = ride.capital
	if ride.laps > 0 and spot.s > 20.0 and spot.s < 90.0: say("AGAIN_BERLIN")
	for item in [["ZOO", town.gate_s, 60.0], ["PONIES", town.zoo.spots.ponies[0], 34.0], ["COLUMN", there.by(-560, 0), 0.0], ["TOR", ride.route.tor_s, 60.0], ["LINDEN", there.by(120, 0), 0.0], ["TOWER", there.by(300, 0), 0.0], ["WORLD_CLOCK", town.clock_s, 45.0], ["CINEMA", town.cinema_s, 40.0],
			["BERG", there.span_from("berg"), 20.0], ["HALL", ride.route.velodrom_s, 70.0], ["BOLLEN", town.bollen_s, 60.0], ["CLUB", town.club_s, 40.0], ["WALL", town.wall.x, 0.0],
			["OBERBAUM", ride.route.bridge.x, 20.0], ["UBAHN", town.station_s, 80.0], ["PLATZ", there.span_from("platz"), -40.0]]:
		if absf(spot.s - item[1] + item[2]) < 14.0: say(item[0], {}, item[0] == "BOLLEN")
	if spot.road == 1 and spot.s > town.checkpoint_s + 4.0 and spot.s < town.checkpoint_s + 40.0: say("SECTOR_LEFT")

func _watch_finale() -> void:
	if ride.finale.rung: say("BELL")
	if ride.finale.sprint:
		var leader: Dictionary = ride.standings()[0]
		say("SPRINT", {"rival": _name() if leader.player else _country(leader.name)})
