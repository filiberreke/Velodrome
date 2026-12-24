extends SceneTree
## Puntentelling, keirintabel, klassement en opslag van het sprint-omnium, zonder 3D.
const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")
const Manager := preload("res://sprint_omnium/sprint_omnium_manager.gd")
const Lines := preload("res://sprint_omnium/sprint_omnium_lines.gd")
var failures := 0

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _roster(size: int) -> Array:
	var result: Array = []
	for i in size: result.append({"id": "r%02d" % i, "name": "Renner %d" % i, "country": "belgium", "profile": 2, "cp_w": 250.0 + i, "w_prime_j": 25000.0, "max_power_w": 1200.0, "is_player": i == 0, "jersey": {}})
	return result

func _initialize() -> void:
	check(Rules.TIME_POINTS == [6, 5, 4, 3, 2, 1] and Rules.RACE_POINTS == [10, 7, 5, 3, 2, 1], "Rotterdam Sprint Cup points")
	check(Rules.laps("kilo", 250.0, 12) == 4 and Rules.laps("kilo", 500.0 / 3.0, 12) == 6 and Rules.laps("kilo", 500.0, 12) == 2, "1000 m on every track")
	check(Rules.laps("keirin", 250.0, 6) == 6 and Rules.laps("keirin", 500.0 / 3.0, 6) == 9 and Rules.laps("keirin", 500.0, 6) == 3, "1500 m keirin on every track")
	check(not Rules.lap_is_flying_200(250.0) and not Rules.lap_is_flying_200(500.0 / 3.0) and Rules.lap_is_flying_200(500.0), "Lap up to 250 m, otherwise the flying 200")
	check(Rules.laps("elimination", 250.0, 12) == 12, "One rider out every lap plus the final pair")
	check(Rules.laps("elimination", 500.0, 12) == 6 and Rules.elimination_interval(500.0) == 250.0 and Rules.laps("elimination", 500.0, 18) == 9, "Half laps in Roubaix")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for size in Rules.COUNTS:
		for round in 6: _tournament(size, rng, round)
	print("Sprint omnium rules: ", failures, " failures")
	quit(1 if failures else 0)

func _tournament(size: int, rng: RandomNumberGenerator, number: int) -> void:
	var manager := Manager.new()
	manager.store.folder = "user://test_sprint_omnium/%d_%d" % [size, number]
	var setup := {"venue": ["velodrome", "gent", "roubaix"][number % 3], "strength": 80.0, "count": size, "ai_mode": "hybrid"}
	check(manager.begin(setup, _roster(size), number * 31 + 5), "Tournament starts")
	var seen := {}
	var guard := 0
	while manager.state.active.phase == "racing" and guard < 200:
		guard += 1
		var heat := manager.next_heat()
		var index := int(heat.event)
		seen[heat.kind] = int(seen.get(heat.kind, 0)) + 1
		check(not Lines.before(manager.state.active, heat, null).contains("{") and not Lines.intro(manager.state.active).contains("{"), "Presenter lines have no open fields")
		_check_recordable(Lines.before(manager.state.active, heat, null) + Lines.intro(manager.state.active), manager.state.active)
		if heat.kind == "keirin": check(heat.riders.size() == 6, "Keirin always has six riders")
		var order: Array = heat.riders.duplicate()
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap = order[i]; order[i] = order[j]; order[j] = swap
		var times := {}
		var reserves := {}
		for i in order.size():
			times[order[i]] = 60.0 + rng.randf_range(0.0, 8.0) if heat.kind in Rules.TIMED else 100.0 + i * 0.2 + (0.05 * (int(String(heat.id).substr(1)) % 3) if heat.kind == "keirin" else 0.0)
			reserves[order[i]] = 0.1
		var result := {"method": "own" if heat.own else "simulated", "order": order, "times": times, "seconds": 100.0, "reserves": reserves}
		var wrong := result.duplicate(true)
		wrong.order = order.slice(1)
		check(not manager.finish_heat(heat, wrong), "Incomplete result refused")
		check(manager.finish_heat(heat, result), "Result accepted")
		check(not Lines.after(manager.state.active, heat, true).contains("{"), "Presenter lines after the race are complete")
		_check_recordable(Lines.after(manager.state.active, heat, true), manager.state.active)
		if guard % 7 == 0:
			# Opslaan en opnieuw laden midden in het tornooi.
			var before := String(manager.next_heat().get("id", ""))
			var points := Rules.totals(manager.state.active.order, manager.state.active.events)
			manager.load_session()
			check(not manager.state.active.is_empty() and String(manager.next_heat().get("id", "")) == before, "Next race survives a reload")
			check(Rules.totals(manager.state.active.order, manager.state.active.events) == points, "Points survive a reload")
	var active: Dictionary = manager.state.active
	check(active.phase == "cooldown" and active.status == "completed", "Five events lead to the end")
	check(active.events.size() == 5 and seen.kilo == size and seen.lap == size and seen.elimination == 1, "Every event once")
	check(seen.keirin == (2 if size == 12 else 3) and seen.sprint == size / 2, "Keirin heats of six and sprint duels")
	var keirin: Dictionary = active.events[3]
	check(keirin.races.all(func(race: Dictionary) -> bool: return race.round == "heat" and race.riders.size() == 6), "Keirin has heats only and every rider rides once")
	var slowest := -INF
	for id: String in keirin.ranking:
		for race: Dictionary in keirin.races:
			if id in race.result.order:
				check(float(race.result.times[id]) >= slowest, "Keirin ranked on time over all heats")
				slowest = float(race.result.times[id])
	for event: Dictionary in active.events:
		var unique := {}
		for id in event.ranking: unique[id] = true
		check(unique.size() == size, "Full ranking in " + event.kind)
		var total := 0
		for id in event.points: total += int(event.points[id])
		check(total == (21 if event.kind in Rules.TIMED else 28), "Points total in " + event.kind)
	var sums := Rules.totals(active.order, active.events)
	for i in size - 1: check(sums[active.standings[i]] >= sums[active.standings[i + 1]], "Standings sorted on points")
	var sprint: Dictionary = active.events[4]
	check(sprint.races[-1].riders == [sprint.start[0], sprint.start[1]] and sprint.races[-1].round == "final", "Number one against number two comes last")
	check(sprint.ranking.slice(0, 2).all(func(id): return id in sprint.start.slice(0, 2)), "Top places decided by the top duel")
	check(manager.archive() and manager.state.active.is_empty() and manager.state.archive.size() == 1, "Archive")
	manager.load_session()
	check(manager.state.archive.size() == 1, "Archive survives a reload")
	check(manager.remove_archived([manager.state.archive[0].id]) and manager.state.archive.is_empty(), "Cleanup")

## De presentator spreekt de zinnen vooraf in: geen rennersnamen, en geen cijfers behalve in "200 meter".
func _check_recordable(line: String, active: Dictionary) -> void:
	for id: String in active.entrants: check(not line.contains(String(active.entrants[id].name)), "Rider name in a spoken line: " + line)
	var digits := RegEx.create_from_string("[0-9]")
	check(digits.search(line.replace("200 met", "")) == null, "Changing number in a spoken line: " + line)
