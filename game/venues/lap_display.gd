extends RefCounted
## Gent's two-sided counter and presentation-only countdown, shared by every venue.
const Build := preload("res://venues/gent/gent_build.gd")
const LEAD_M := 10.0

static func build_at_finish(parent: Node3D, finish: Vector3, outward: Vector3) -> Node3D:
	var stand := Node3D.new()
	stand.name = "LapDisplayStand"
	# Local +X points towards the track; the digits hang just inside its edge.
	var origin := finish - outward * 4.15
	origin.y = 0.0
	stand.transform = Transform3D(Basis(outward, Vector3.UP, outward.cross(Vector3.UP)), origin)
	parent.add_child(stand)
	return build(stand)

static func build(parent: Node3D) -> Node3D:
	var kit := Build.new()
	kit.beam("LapDisplayMast", Vector3(.75, 0, .4), Vector3(.75, 3.72, .4), .075, kit.mat("38474e"), parent)
	kit.beam("LapDisplayCantilever", Vector3(.75, 3.72, .4), Vector3(3.95, 3.72, .4), .085, kit.mat("38474e"), parent)
	kit.beam("LapDisplayHanger", Vector3(3.8, 3.72, .4), Vector3(3.8, 3.37, .4), .045, kit.mat("38474e"), parent)
	var display := Node3D.new()
	display.name = "LapsToGo"
	display.position = Vector3(3.8, 3.10, .4)
	parent.add_child(display)
	kit.box("SmallLapDisplay", Vector3.ZERO, Vector3(1.02, .60, .26), kit.mat("111923"), display)
	for side in [-1.0, 1.0]:
		var digit := kit.label3("6", Vector3(0, 0, side * .142), .48, Color("f7e9ce"), display)
		digit.rotation.y = PI if side < 0 else 0.0
	kit.free()
	return display

static func update(display: Node3D, game: Node3D, distances: Array) -> void:
	if display == null or distances.is_empty(): return
	var completed: int
	if game.race_mode in [0, 1, 8]:
		var positions: Array[float] = game._race_positions()
		var progress: float = float(positions.max()) if not positions.is_empty() else 0.0
		# Presentation only: show the next lap before the first eligible crossing.
		var lead_m: float = LEAD_M if game.start_state == "RACING" else 0.0
		completed = floori((progress + lead_m) / game.LAP)
		if game.race_mode == 0:
			completed = maxi(completed, game.scratch_rules.completed_laps)
		if (game.race_mode == 1 and game.points_rules.finish_clock >= 0.0) or (game.race_mode == 8 and game.tempo_rules.finish_clock >= 0.0):
			completed = game.race_laps
	elif game.race_mode == game.FLYING_LAP_MODE:
		completed = floori((float(distances[0]) + LEAD_M) / game.LAP)
	else:
		completed = floori(float(distances.max()) / game.LAP)
	var remaining := clampi(game.race_laps - completed, 0, game.race_laps)
	if game.race_mode == game.FLYING_LAP_MODE and game.start_state != "RACING":
		var run_up_laps := roundi(game.flying_start.lap_run_up_length(game.LAP) / game.LAP)
		var run_up_completed := clampi(completed, 0, run_up_laps)
		remaining = run_up_laps - run_up_completed + game.race_laps
	for face in display.get_children():
		if face is Label3D: face.text = str(remaining)
