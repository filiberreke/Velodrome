extends SceneTree
## HUD van het sprint-omnium: naam van de lopende wedstrijd en de omniumstand tijdens de afvalling, zonder 3D-race.
const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")
const Manager := preload("res://sprint_omnium/sprint_omnium_manager.gd")
const Controller := preload("res://sprint_omnium/sprint_omnium_controller.gd")
const HUD := preload("res://race_hud.gd")
const Standings := preload("res://omnium/omnium_hud.gd")
var failures := 0

## Genoeg van het spel voor `hud_event` en `hud_standings`: renner i is nummer i+1 in de wedstrijd.
class FakeGame extends Node:
	const LAP := 250.0
	var rider_count := 0
	var rider_identities: Array = []
	var elimination_rules := {"eliminated": []}
	func _race_better(a: int, b: int) -> bool: return a < b

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void: call_deferred("run_test")

func run_test() -> void:
	var size := 12
	var roster: Array = []
	for i in size: roster.append({"id": "r%02d" % i, "name": "Renner %d" % i, "country": "belgium", "profile": 2, "cp_w": 250.0 + i, "w_prime_j": 25000.0, "max_power_w": 1200.0, "is_player": i == 0, "jersey": {}})
	var manager := Manager.new()
	manager.store.folder = "user://test_sprint_omnium_hud"
	check(manager.begin({"venue": "gent", "strength": 80.0, "count": size, "ai_mode": "hybrid"}, roster, 7), "Tournament starts")
	var controller := Controller.new()
	controller.manager = manager
	var game := FakeGame.new()
	root.add_child(game)
	controller.heat = manager.next_heat()
	var event := controller.hud_event(game)
	check(String(event.get("head", "")).ends_with("1/5") and not String(event.get("name", "")).is_empty(), "The kilometre names the event and its number")
	check(controller.hud_standings(game).is_empty(), "No omnium standing outside the elimination")
	# Rijd de eerste twee onderdelen af, zodat er al punten zijn.
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	while manager.next_heat().kind != "elimination":
		var heat := manager.next_heat()
		var times := {}
		var order: Array = heat.riders.duplicate()
		for i in order.size(): times[order[i]] = 60.0 + i * 0.5 + rng.randf_range(0.0, 0.2)
		var reserves := {}
		for id in order: reserves[id] = 0.5
		check(manager.finish_heat(heat, {"method": "own" if heat.own else "simulated", "order": order, "times": times, "seconds": 100.0, "reserves": reserves}), "Heat accepted")
	controller.heat = manager.next_heat()
	check(String(controller.hud_event(game).head).ends_with("3/5"), "The elimination is the third event")
	game.rider_count = size
	for i in size:
		var id := String(controller.heat.riders[i])
		game.rider_identities.append({"id": id, "name": manager.state.active.entrants[id].name, "country": "belgium"})
	game.elimination_rules.eliminated = [size - 1, size - 2]
	var rows := controller.hud_standings(game)
	var totals := Rules.totals(manager.state.active.order, manager.state.active.events)
	check(rows.size() == size, "Every rider is listed")
	var by_id := {}
	for row in rows: by_id[row.id] = row
	for place in size:
		var id := String(game.rider_identities[place].id)
		check(by_id[id].score == int(totals[id]) + Rules.place_points("elimination", place + 1), "Standing is points so far plus the points of the current place")
	var out: Dictionary = by_id[String(game.rider_identities[size - 1].id)]
	check(out.get("earned", -1) == Rules.place_points("elimination", size) and by_id[String(game.rider_identities[size - 2].id)].get("earned", -1) == Rules.place_points("elimination", size - 1), "Eliminated riders keep their earned points")
	check(not by_id[String(game.rider_identities[0].id)].has("earned") and by_id[String(game.rider_identities[0].id)].player, "Riders still racing have no fixed points; the player is marked")
	for i in rows.size() - 1: check(rows[i].score >= rows[i + 1].score, "Sorted on omnium points")
	# Het paneel toont de eigen titel en de verdiende punten.
	var panel := Standings.new()
	root.add_child(panel)
	await process_frame
	panel.update_standings(rows, "", "SPRINT-OMNIUM")
	check(panel.rows.get_child(0).text == "SPRINT-OMNIUM", "Panel heading names the sprint omnium")
	var earned_seen := 0
	for row in panel.rows.get_children():
		for cell in row.get_children():
			if cell is Label and cell.text.begins_with("+"): earned_seen += 1
	check(earned_seen == 2, "Eliminated riders show +points")
	# Naam van de wedstrijd op de HUD; de linkerkolom schuift mee en komt terug.
	var hud := HUD.new()
	root.add_child(hud)
	await process_frame
	var top := hud.left_stack.offset_top
	hud._update_event_title(event)
	check(hud.event_panel.visible and hud.event_head.text == event.head and hud.event_name.text == event.name, "HUD shows the event name")
	check(is_equal_approx(hud.left_stack.offset_top, top + HUD.EVENT_SHIFT), "Left column moves below the event name")
	hud._update_event_title(event)
	check(is_equal_approx(hud.left_stack.offset_top, top + HUD.EVENT_SHIFT), "Repeated updates do not move it again")
	hud._update_event_title({})
	check(not hud.event_panel.visible and is_equal_approx(hud.left_stack.offset_top, top), "Left column returns when there is no event")
	print("Sprint omnium HUD: ", failures, " failures")
	quit(1 if failures else 0)
