extends RefCounted
## On every timed sector the three riders let go of their places and race you to the line. The same forces
## work on them as on you: slope, setts, bends and slipstream. Their power follows your average of this ride,
## as in the final sprint, and what a rider can hold for a sector of this length.
const Session := preload("res://derny_session.gd")
const Path := preload("res://venues/roubaix/tour/tour_path.gd")
const LEAST_W := 150.0
## Who is good at what; 1 = as strong as somebody who really goes for it at your average.
const TALENT := {"BEL": {"flat": 1.0, "wall": 0.95, "climb": 0.94}, "NED": {"flat": 0.96, "wall": 1.0, "climb": 0.95}, "SLO": {"flat": 0.94, "wall": 0.96, "climb": 1.0}}
const FORM := 0.045 ## Good days and bad days.
const LEVEL := 1.0 ## Stronger or weaker, all of them.
const SETTS := 0.965 ## On flat cobbles their wheels are worth more to them than yours to you.
const STEEP := 0.03 ## From here it is a climb ...
const WALL_M := 640.0 ## ... and up to this length a wall.
const KICK := 0.72 ## Part of the sector after which they give all that is left.
const AHEAD_M := 30.0 ## Nobody rides out of sight.
const BEHIND_M := 40.0
const SETTLE_S := 22.0 ## Afterwards everybody comes together again, without hurry.

var key := "" ## The sector they race on.
var from := 0.0
var length := 1.0
var watts := {} ## Index of the rider -> what he rides; who is not in here lets it go.
var passed := {} ## Index of the rider -> his time at the line.
var settle := 0.0
var score := {} ## Name -> sectors won; you are "".
var rng := RandomNumberGenerator.new()

func racing(index: int) -> bool: return not key.is_empty() and watts.has(index)

## Who goes along: always the best one for this road or the second best, and often more.
func begin(sector: String, start: float, metres: float, ride: Node, names: Array, there: Array) -> void:
	key = sector
	from = start
	length = metres
	watts.clear()
	passed.clear()
	var base := maxf(LEAST_W, ride.tour_energy / maxf(1.0, ride.tour_clock))
	var kind := _kind(ride)
	var strength := factor(_seconds(ride, base)) * base * LEVEL
	var middle: Dictionary = ride.route.locate(from + length * 0.5, ride.way)
	if kind == "flat" and ride.route.crr(middle.road, middle.s) > 0.0: strength *= SETTS
	var list := there.duplicate()
	list.sort_custom(func(a, b): return TALENT[names[a]][kind] > TALENT[names[b]][kind])
	if list.is_empty(): return
	if rng.randf() < 0.30: list.push_back(list.pop_front()) # Not his day.
	var chance := rng.randf()
	for i in list.slice(0, 1 if chance < 0.35 else 2 if chance < 0.75 else 3):
		watts[i] = strength * float(TALENT[names[i]][kind]) * (1.0 + clampf(rng.randfn(0.0, FORM), -2.0 * FORM, 2.0 * FORM))

func stop() -> void:
	if key.is_empty(): return
	key = ""
	watts.clear()
	passed.clear()
	settle = SETTLE_S

func reset() -> void:
	stop()
	settle = 0.0
	score.clear()

## What you can hold for so many seconds, as a part of your average: 1.5 in a sprint, 1.2 on a long climb.
static func factor(seconds: float) -> float: return 1.15 + 17.0 / (seconds + 24.0)

func _rise(route: Path, road: int, s: float) -> float: return route.at(road, s + 0.6).y - route.at(road, s - 0.4).y

func _kind(ride: Node) -> String:
	var a: Dictionary = ride.route.locate(from, ride.way)
	var b: Dictionary = ride.route.locate(from + length, ride.way)
	if (ride.route.at(b.road, b.s).y - ride.route.at(a.road, a.s).y) / length < STEEP: return "flat"
	return "wall" if length < WALL_M else "climb"

## How long this sector takes with so many watts.
func _seconds(ride: Node, power: float) -> float:
	var v := maxf(3.0, ride.speed)
	var time := 0.0
	var s := 0.0
	while s < length:
		var at: Dictionary = ride.route.locate(from + s, ride.way)
		var step := minf(1.0, 4.0 / v)
		v = maxf(1.0, _faster(v, power, 0.0, _rise(ride.route, at.road, at.s), ride.route.crr(at.road, at.s), step))
		time += step
		s += v * step
	return time

static func _faster(speed: float, power: float, shield: float, slope: float, bite: float, dt: float) -> float:
	var next := Session.next_speed(speed, power, shield, dt)
	if speed < 2.5: next += power * 0.975 * (1.0 / maxf(speed, 0.7) - 1.0 / 2.5) / 80.0 * dt # As in tour_ride.gd.
	return maxf(0.8, next - 9.81 * (sin(atan(slope)) + bite) * dt)

## One step of a rider who races. `shield` = his slipstream; `wheel` = who rides just ahead of him: {gap, speed, lateral} or {}.
func drive(rider: RefCounted, index: int, ride: Node, shield: float, wheel: Dictionary, dt: float) -> void:
	var at: Dictionary = ride.route.locate(rider.progress, ride.way)
	var slope := _rise(ride.route, at.road, at.s)
	var bite: float = ride.route.crr(at.road, at.s) * ride.route.line_factor(at.road, at.s, rider.lateral) * (1.0 + 0.2 * ride.air.amount)
	var done: float = (rider.progress - from) / length
	if bite > 0.0 and (wheel.is_empty() or wheel.gap > 9.0) and absf(ride.progress - rider.progress) > 4.5: rider.aim = 0.0 # The crown of the road.
	var kick := done > KICK
	var power: float = watts[index] * (1.10 if kick else 0.96)
	if not wheel.is_empty() and wheel.gap < 9.0:
		# In the wheel for as long as that is fast enough, and then past it.
		var alone: float = _faster(rider.speed, power, 0.0, slope, bite, 1.0) - rider.speed
		if kick or alone > 0.05 and wheel.gap < 6.0:
			var side := 1.0 if rider.lateral >= wheel.lateral else -1.0
			var room: float = maxf(0.6, ride.route.half_width(at.road, at.s) - 0.5)
			if absf(wheel.lateral + side * 0.95) > room: side = -side
			rider.aim = clampf(wheel.lateral + side * 0.95, -room, room)
		else: rider.aim = wheel.lateral
	var next := _faster(rider.speed, power, shield, slope, bite, dt)
	if not wheel.is_empty() and wheel.gap < 2.5 and absf(wheel.lateral - rider.lateral) < 0.55: next = minf(next, maxf(0.8, wheel.speed + (wheel.gap - 2.2) * 0.8))
	next = minf(next, maxf(ride.route.roads[at.road].limit(at.s), rider.speed - 4.5 * dt))
	var lead: float = rider.progress - ride.progress
	if lead > AHEAD_M: next = minf(next, maxf(rider.speed - 1.5 * dt, ride.speed * clampf(1.0 + (AHEAD_M + 12.0 - lead) * 0.02, 0.8, 1.24)))
	elif lead < -BEHIND_M: next = maxf(next, minf(ride.speed, rider.speed + 1.0 * dt)) # He has given up, but does not get lost.
	rider.speed = next
	rider.progress += next * dt
	rider.lateral = move_toward(rider.lateral, rider.aim, dt * 1.3)

## After every step: who is over the line? `clock` = your time on this sector at the end of this step.
func watch(rider: RefCounted, index: int, clock: float) -> void:
	if not racing(index) or passed.has(index) or rider.progress < from + length: return
	passed[index] = clock - (rider.progress - from - length) / maxf(0.5, rider.speed)

## You are over the line yourself. `before` = your clock when this step began: the riders still have to make it.
## {"rival": index of who was first, or -1 for you; "gap": your seconds behind him}
func decide(seconds: float, before: float, riders: Array, names: Array) -> Dictionary:
	if watts.is_empty(): return {}
	for index in watts:
		if passed.has(index): continue
		var there: float = before + (from + length - riders[index].progress) / maxf(0.5, riders[index].speed)
		if there < seconds: passed[index] = there
	var first := -1
	for index in passed:
		if passed[index] < seconds and (first < 0 or passed[index] < passed[first]): first = index
	var winner: String = "" if first < 0 else String(names[first])
	score[winner] = int(score.get(winner, 0)) + 1
	var result := {"rival": first, "gap": 0.0 if first < 0 else seconds - float(passed[first])}
	stop()
	return result

## "You 2 · BEL 1", the best one first; empty when nothing was ridden for.
func standing(you: String) -> String:
	var names := score.keys()
	names.sort_custom(func(a, b): return score[a] > score[b] or score[a] == score[b] and a == "")
	return "  ·  ".join(names.map(func(item): return "%s %d" % [you if item == "" else item, score[item]]))
