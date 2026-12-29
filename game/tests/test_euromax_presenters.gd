extends SceneTree
## Studioset van EuroMax: opgesplitste presentatoren, mond op de ondertitel, regie en opruimen. Verwacht EUROMAX_PRESENTERS_OK.
const PresenterSet := preload("res://euromax/presenters/presenter_set.gd")
const Presenter := preload("res://euromax/presenters/presenter.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func _initialize() -> void: call_deferred("run")

func run() -> void:
	for path in PresenterSet.files(): check(ResourceLoader.exists(path), "Bestand ontbreekt: " + path)
	var studio := PresenterSet.new()
	root.add_child(studio)
	studio.build(Vector2i(960, 540), Viewport.MSAA_DISABLED)
	check(studio.viewport.own_world_3d, "De studio moet een eigen wereld hebben, anders wordt de piste mee getekend")
	check(studio.actors.size() == 3, "Twee presentatoren en de reporter verwacht")
	var triangles := 0
	for actor in studio.actors:
		var shapes := {}
		for node in actor.find_children("*", "MeshInstance3D", true, false):
			for i in range(node.mesh.get_surface_count()): triangles += node.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX].size() / 3
			for i in range(node.mesh.get_blend_shape_count()): shapes[String(node.mesh.get_blend_shape_name(i))] = true
		for shape in ["open", "round", "blink", "brow", "look_l", "look_r"]: check(shapes.has(shape), "Vorm ontbreekt: " + shape)
	check(triangles < 340000, "Studiofiguren te zwaar: %d driehoeken" % triangles)
	# Mond: klinkers open, m/b/p dicht, alles binnen de spreektijd.
	var steps: Array = Presenter.timeline("Mama!", 2.0)
	check(steps[0][1] == 0.0 and steps[1][1] > 0.8 and steps[2][1] == 0.0, "Mond volgt de letters niet")
	check(float(steps[-1][0]) <= 2.0 and Presenter.timeline("", 1.0).is_empty(), "Tijdlijn klopt niet")
	# Regie: totaal, dan close-up van de spreker; de andere zwijgt.
	studio.direct("We maken ons klaar voor de volgende manche in deze kwartfinale.", 5.0, 0)
	check(studio.shot == "duo", "Een zin begint met het totaalshot")
	var widest := 0.0
	for i in range(75):
		studio.advance(1.0 / 30.0)
		widest = maxf(widest, studio.actors[0].weights["open"])
	check(studio.shot == "links" and studio.actors[0].visible and not studio.actors[1].visible, "Close-up van de linker presentator ontbreekt")
	check(widest > 0.4 and studio.actors[0].speaking and not studio.actors[1].speaking, "Enkel de spreker mag praten")
	studio.silence()
	for i in range(30): studio.advance(1.0 / 30.0)
	check(studio.actors[0].weights["open"] < 0.05, "Mond moet sluiten na de zin")
	studio.direct("Welkom!", 2.2, 1, false)
	check(studio.shot == "rechts", "Rechter presentator kan ook spreken")
	studio.direct("Mooie overwinning, maar afwachten wat de volgende manche geeft!", 5.0, PresenterSet.REPORTER)
	check(studio.shot == "reporter" and studio.actors[2].visible and not studio.actors[0].visible and studio.actors[2].speaking, "Stand-up van de reporter ontbreekt")
	studio.stop()
	check(not studio.running and studio.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Studio tekent door na het einde")
	studio.free()
	print("EUROMAX_PRESENTERS_STATS driehoeken=%d" % triangles)
	if failures == 0: print("EUROMAX_PRESENTERS_OK")
	quit(0 if failures == 0 else 1)
