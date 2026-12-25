extends RefCounted
## What EuroMax Cycling says about your ride. Each remark falls once per ride, and never
## before the previous one has had its time on screen.
const PLACES := [["AVENUE", 90.0], ["SCHUMAN", 470.0], ["WINNERS", 610.0]]
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
var ride: Node
var said := {}
var queue: Array[Array] = []
var busy := 0.0
var last_place := {}

func _init(tour: Node) -> void: ride = tour

func start() -> void:
	said.clear()
	queue.clear()
	say("RAIN" if ride.air.wet else ("AGAIN" if ride.rides > 0 else "OUT"))

func say(key: String, values := {}, urgent := false) -> void:
	if said.has(key): return
	said[key] = true
	var text := String(TranslationServer.translate("TOUR_TV_" + key))
	values["name"] = _name()
	for item in values: text = text.replace("{%s}" % item, str(values[item]))
	text = text.left(1).to_upper() + text.substr(1)
	if urgent:
		queue.clear()
		busy = 0.0
	queue.append([text, clampf(2.4 + text.length() * 0.045, 3.5, 7.0)])

func sector(key: String, seconds: float, place: int) -> void:
	if place == 1 and ride.records.times(ride.ranking(), key).size() > 1: say("RECORD_" + key.to_upper(), {"time": Records.clock(seconds)}, true)
	elif key == "arenberg": say("SURVIVED")

func finish(rank: int, winner: String) -> void:
	if rank == 1: say("WON", {}, true)
	else: say("LOST", {"winner": _country(winner), "rank": rank}, true)

## "JIJ" is what the game calls a player without a name; no commentator says that.
func _name() -> String:
	var known := String(ride.game.player_display_name).strip_edges()
	return String(TranslationServer.translate("TOUR_TV_NOBODY")) if known.to_upper() in ["", "JIJ", "YOU"] else known

func _country(code: String) -> String:
	return String(TranslationServer.translate("TOUR_COUNTRY_" + code))

func follow(dt: float) -> void:
	busy -= dt
	if ride.outside: _watch_road()
	elif not ride.finale.is_empty(): _watch_finale()
	if busy <= 0.0 and not queue.is_empty():
		var line: Array = queue.pop_front()
		busy = float(line[1]) + 1.2
		ride.hud.say(line[0], line[1])

func _watch_road() -> void:
	var route = ride.route
	for item in PLACES:
		if ride.progress > item[1] and ride.progress < item[1] + 60.0: say(item[0])
	if ride.decided and ride.hell and ride.progress < route.fork_s + 60.0: say("HELL")
	for item in ride.sectors():
		if not ride.decided: continue
		var ahead: float = item[1] - ride.progress
		if ahead > 0.0 and ahead < 70.0: say(String(item[0]).to_upper())
	if not ride.in_sector.is_empty():
		var gap: float = ride.sector_gap()
		if is_finite(gap) and ride.progress - ride.sector_from > ride.sector_length(ride.in_sector) * 0.55:
			if gap < -0.4: say("AHEAD_" + ride.in_sector.to_upper())
			elif gap > 1.5: say("BEHIND")
		for i in ride.convoy.rivals.size():
			if ride.convoy.rivals[i].progress - ride.progress > 10.5: say("ATTACK", {"rival": _country(ride.convoy.RIVALS[i].name)})
	var left: float = route.total(ride.hell) - ride.progress
	if left < 240.0 and left > 180.0: say("FLAMME")
	if left < 60.0: say("VELODROME")

func _watch_finale() -> void:
	if ride.finale.rung: say("BELL")
	if ride.finale.sprint:
		var leader: Dictionary = ride.standings()[0]
		say("SPRINT", {"rival": _name() if leader.player else _country(leader.name)})
