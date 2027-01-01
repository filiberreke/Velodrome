extends SceneTree
## The three riders race for every timed sector, and whoever wants to ride alone outside, does.
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
const Duel := preload("res://venues/roubaix/tour/tour_duel.gd")
const STORE := "user://test_tour_duel.json"
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
var failed := false
var game
var scene
var tour

func check(good: bool, text: String) -> void:
	if good: print("ok: ", text)
	else:
		failed = true
		push_error("FAILED: " + text)

func _initialize() -> void: call_deferred("run")

func clean() -> void:
	for file in [STORE, STORE + ".bak", STORE + ".tmp"]: if FileAccess.file_exists(file): DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

func run() -> void:
	clean()
	game = Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	for i in 3: await process_frame
	var menu: Node = game.setup_panel
	menu.training_store.folder = "user://test_tour_duel"
	menu.select_venue("roubaix")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	scene = game.piste_training
	tour = scene.tour
	tour.records = Records.new(STORE)
	_test_rules()
	await _test_races()
	_test_alone()
	clean()
	quit(1 if failed else 0)

func _test_rules() -> void:
	check(absf(Duel.factor(25.0) - 1.5) < 0.02 and absf(Duel.factor(270.0) - 1.21) < 0.02, "A sprint asks more than a long climb")
	var duel := Duel.new()
	duel.score = {"BEL": 1, "": 1, "SLO": 3}
	check(duel.standing("Jij") == "SLO 3  ·  Jij 1  ·  BEL 1", "The score, and you first when it is equal: " + duel.standing("Jij"))
	duel.reset()
	check(duel.standing("Jij").is_empty() and duel.decide(30.0, 29.9, [], []).is_empty(), "Nothing ridden for, nothing won")

## The Espace Crupelandt, with the riders around you. Returns the watts of who went along.
func _ride(power: float, seed: int) -> Dictionary:
	tour.place = "roubaix"
	tour.outside = true
	tour._go("roubaix", tour.Route.WAY_CITY)
	tour.forks_passed = tour.route.forks.size()
	tour.in_sector = ""
	tour.convoy.reset()
	tour.convoy.duel.rng.seed = seed
	var from := 0.0
	for item in tour.sectors(): if item[0] == "crupelandt": from = item[1]
	tour.progress = from - 120.0
	tour.speed = 8.5
	tour.lateral = 0.0
	tour.lane_target = 0
	for i in 3:
		tour.convoy.rivals[i].progress = tour.progress + [7.6, 4.4, -3.4][i]
		tour.convoy.rivals[i].wait_at = -INF
		tour.convoy.rivals[i].speed = 8.5
	for mover in [tour.convoy.car, tour.convoy.lead, tour.convoy.second]:
		mover.progress = tour.progress + mover.gap
		mover.wait_at = -INF
		mover.speed = 8.5
	var seen := {"watts": {}, "step": 0.0, "far": 0.0}
	var raced := false
	for i in 6000:
		tour.tour_clock = 600.0
		tour.tour_energy = 600.0 * 200.0
		var before: Array = tour.convoy.rivals.map(func(rider): return rider.progress)
		tour.step(1.0 / 30.0, power if not tour.in_sector.is_empty() else 200.0)
		if not tour.in_sector.is_empty():
			if not raced: seen.watts = tour.convoy.duel.watts.duplicate()
			raced = true
			for k in 3:
				seen.step = maxf(seen.step, absf(tour.convoy.rivals[k].progress - before[k]))
				seen.far = maxf(seen.far, tour.convoy.rivals[k].progress - tour.progress)
		elif raced: break
	return seen

func _test_races() -> void:
	tour.convoy.duel.reset()
	var easy: Dictionary = _ride(520.0, 5)
	check(easy.watts.size() >= 1 and easy.watts.values().all(func(w): return w > 200.0 * 1.2 and w < 200.0 * 1.75), "They ride by your average: %s" % str(easy.watts))
	check(tour.convoy.duel.score == {"": 1}, "Flat out you win the sector")
	check(tour.hud.banner.text.begins_with(tour.tr("TOUR_DUEL_WON")), "And it says so: " + tour.hud.banner.text)
	await process_frame
	var lazy := _ride(170.0, 6)
	check(tour.convoy.duel.score.get("", 0) == 1 and tour.convoy.duel.score.size() == 2, "Cruising you do not: %s" % str(tour.convoy.duel.score))
	check(lazy.step < 0.75 and lazy.far < 60.0, "Nobody jumps or rides out of sight (%.2f m, %.0f m)" % [lazy.step, lazy.far])
	check(tour.records.times(tour.ranking(), "crupelandt").size() == 2, "Your own times are kept as before")
	check(tour.convoy.duel.settle > 0.0 and tour.convoy.duel.key.is_empty() and tour.convoy.duel.watts.is_empty(), "Then the race is over")
	var apart := 0.0
	var back: float = tour.progress - 120.0 # Room enough, the gate is near.
	tour.progress -= back
	for mover in tour.convoy.everyone(): mover.progress -= back
	for i in 1200:
		tour.speed = 8.5
		tour.progress += 8.5 / 30.0
		tour.convoy.advance(1.0 / 30.0, tour)
	for rider in tour.convoy.rivals: apart = maxf(apart, absf(rider.progress - tour.progress))
	check(apart < 12.0, "And they come together again (%.0f m)" % apart)

func _test_alone() -> void:
	tour.records.data["alone"] = true
	tour.convoy.alone = true
	tour.convoy.duel.reset()
	_ride(200.0, 7)
	check(tour.convoy.everyone().all(func(mover): return mover.away and not mover.node.visible), "Alone: no riders, no motorbikes, no car")
	check(tour.convoy.duel.score.is_empty() and tour.convoy.shelter(tour.progress, 0.0) == 0.0, "Nothing to win and no wheel to sit in")
	check(tour.records.times(tour.ranking(), "crupelandt").size() == 3, "But your time counts")
	var wins := JSON.stringify(tour.records.data.get("wins", {}))
	tour.progress = tour.route.total(tour.way) + 0.5
	tour._ride_in()
	check(not tour.outside and tour.finale.is_empty() and tour.hud.banner.text.contains(Records.clock(tour.tour_clock)), "Back on the track with your time, without a sprint: " + tour.hud.banner.text)
	check(JSON.stringify(tour.records.data.get("wins", {})) == wins, "Nobody wins against himself")
	var page = preload("res://venues/roubaix/tour/tour_ranking.gd").new()
	page.records = Records.new(STORE)
	root.add_child(page)
	page.company.button_pressed = false
	check(Records.new(STORE).data.get("alone") == true, "The switch on the page with your times is kept")
	page.company.button_pressed = true
	check(Records.new(STORE).data.get("alone") == false and page.records.times("pc", "crupelandt").size() + page.records.times("trainer", "crupelandt").size() == 3, "And back again, with all your times")
	page.queue_free()
