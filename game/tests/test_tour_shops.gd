extends SceneTree
## Shopping streets of Roubaix, Ghent and Villers Pratte: no two of the same kind side by side, and between the
## shops enough houses where people just live.
const Game := preload("res://main.gd")
const Kit := preload("res://venues/roubaix/tour/tour_kit.gd")
class TestGame extends Game:
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("FAILED: " + message)
	print("FAILED: ", message)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	# The rule itself, for every start and for plots that count on by one, two or three.
	for sizes in [[16, 8, 0.375], [12, 8, 0.375], [8, 8, 0.25], [8, 8, 0.125]]:
		for start in 24:
			var open := 0
			for plot in range(-400, 400):
				var who := Kit.tenant(plot, sizes[2], sizes[0], sizes[1], start)
				check(who < sizes[0] and who >= -sizes[1], "A front that exists (%d)" % who)
				if who >= 0: open += 1
				for on in [1, 2, 3]:
					if Kit.tenant(plot + on, sizes[2], sizes[0], sizes[1], start) == who: check(false, "Plot %d and %d of %s are the same" % [plot, plot + on, str(sizes)])
			check(absf(open / 800.0 - sizes[2]) < 0.01, "As many shops as asked for")
	var game := TestGame.new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	var menu = game.setup_panel
	menu.training_store.folder = "user://test_tour_shops"
	menu.select_venue("velodrome")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	var tour = game.piste_training.tour
	tour.outside = true
	tour._build_ardennes(tour.Ardennes.WAY_OUT)
	while not tour.wallonia.work(1000.0): await process_frame
	tour.wallonia.plan(tour.Ardennes.WAY_FLAT)
	while not tour.wallonia.work(1000.0): await process_frame
	tour.wallonia.plan(tour.Ardennes.WAY_BACK)
	while not tour.wallonia.work(1000.0): await process_frame
	_look("Villers Pratte", tour.wallonia, 0.45, 16)
	for way in [tour.Flanders.WAY_OUT, tour.Flanders.WAY_BACK, tour.Flanders.WAY_CENTRUM]:
		tour._build_hills(way)
		while not tour.hills.work(1000.0): await process_frame
	_look("Ghent", tour.hills, 0.32, 12)
	menu.exercise_page.finish("test")
	menu.select_venue("roubaix")
	menu.show_piste_exercise("free_ride")
	menu.exercise_page.begin()
	tour = game.piste_training.tour
	if tour.streets == null: tour._build_streets()
	while not tour.streets.work(1000.0): await process_frame
	_look("Roubaix", tour.streets, 0.35, 8)
	menu.exercise_page.finish("test")
	game.free()
	print("TOUR_SHOPS_OK" if failures == 0 else "TOUR_SHOPS_FAILED: %d" % failures)
	quit(0 if failures == 0 else 1)

func _look(town: String, world: Node3D, most: float, kinds: int) -> void:
	var houses := 0
	var shops := 0
	var per_kind := {}
	for street in world.residents:
		var list: Array = world.residents[street].duplicate()
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for i in list.size():
			houses += 1
			if list[i][1] >= 0:
				shops += 1
				per_kind[list[i][1]] = int(per_kind.get(list[i][1], 0)) + 1
			if i == 0: continue
			var gap: float = list[i][0] - list[i - 1][0]
			check(gap > Kit.PLOT_M - 0.01, "%s %s: one house in one place (%.1f m at %.0f m)" % [town, street, gap, list[i][0]])
			if gap < 12.0: check(list[i][1] != list[i - 1][1], "%s %s at %.0f m: two of the same side by side" % [town, street, list[i][0]])
			# And the same shop not soon again.
			if list[i][1] < 0: continue
			for k in range(maxi(0, i - 7), i): check(list[i][0] - list[k][0] > 50.0 or list[k][1] != list[i][1], "%s %s at %.0f m: the same shop %d doors down" % [town, street, list[i][0], i - k])
	check(houses > 60, "%s is a town (%d houses)" % [town, houses])
	check(float(shops) / houses < most and shops > 5, "%s: most houses are just houses (%d of %d are shops)" % [town, shops, houses])
	check(per_kind.size() >= mini(kinds, shops) - 2, "%s: all kinds of shops (%d)" % [town, per_kind.size()])
	print("%s: %d houses, %d shops, at most %d of one kind, %d streets" % [town, houses, shops, per_kind.values().max() if not per_kind.is_empty() else 0, world.residents.size()])
