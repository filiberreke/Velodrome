extends SceneTree
## Een afgevallen renner stuurt eerst omhoog, laat het peloton voorbij en gaat pas dan naar zijn box: nooit door iemand heen.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
	func _take_elimination_photo(_rider: int, _line_m: float) -> void: pass
# Optioneel: ELIMINATION_EXIT_VENUE=gent en ELIMINATION_EXIT_COUNT=24.
const DT := 1.0 / 60.0
const BIKE_LENGTH_M := 1.7
const BIKE_WIDTH_M := 0.45
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error("CHECK " + message)

func run() -> void:
	var only := OS.get_environment("ELIMINATION_EXIT_VENUE")
	for venue in ["velodrome", "gent", "roubaix", "berlin"]:
		if only.is_empty() or venue == only: await race(venue, int(OS.get_environment("ELIMINATION_EXIT_COUNT")) if OS.has_environment("ELIMINATION_EXIT_COUNT") else 12)
	print("Elimination exit: ", failures, " failures")
	quit(1 if failures else 0)

func race(venue: String, count: int) -> void:
	var game := Game.new()
	root.add_child(game); game.set_physics_process(false)
	await process_frame
	game._reset()
	game._use_venue(venue)
	game.race_mode = 2; game.rider_count = count; game.ai_difficulty = 85.0
	game.race_laps = count
	game._configure_peloton()
	game._set_menu_visible(false)
	game.elimination_rules.interval_m = game.LAP
	game.elimination_rules.next_line_m = game.LAP
	game.start_state = "RACING"; game.running = true
	var touching := {}
	var overlap_at_out := {}
	var highest := {}
	var start_lane := {}
	var started := {}
	var boxed := {}
	var at_gate := {}
	while not game._all_riders_finished() and game.clock < 1500.0:
		game.watts = 290.0
		game.clock += DT
		game._update_race(DT)
		game._update_coasting(DT)
		for out in game.elimination_exit:
			var route: Dictionary = game.elimination_exit[out]
			if not started.has(out):
				started[out] = game.clock; start_lane[out] = game.lane_offsets[out]; highest[out] = game.lane_offsets[out]; touching[out] = 0
				overlap_at_out[out] = hits(game, out)
			highest[out] = maxf(highest[out], game.lane_offsets[out])
			if int(route.stage) >= 1 and not at_gate.has(out): at_gate[out] = game.coast_distances[out] - float(route.start_d)
			if game.coast_speeds[out] == 0.0 and int(route.stage) >= 1 and not boxed.has(out): boxed[out] = game.clock - started[out]
			# Wie elkaar op de streep al raakte, telt pas nadat ze één keer los waren.
			var now := hits(game, out)
			if overlap_at_out[out] and not now: overlap_at_out[out] = false
			elif now and not overlap_at_out[out]: touching[out] += 1
	var total := 0
	for out in touching: total += touching[out]
	var least := INF
	for out in started: least = minf(least, highest[out] - start_lane[out])
	print("%s: gate %.0f m after the line, %d out, frames through another rider %d %s" % [venue, fposmod(game._race_exit_distance(), game.LAP), started.size(), total, touching])
	print("   climbed at least %.1f m; distance to exit %s; seconds to box %s" % [least, at_gate.values().map(func(v): return roundi(v)), boxed.values().map(func(v): return roundi(v))])
	check(game._all_riders_finished(), venue + ": race completes")
	# De mini-piste toont enkel wie nog rijdt.
	game._update_hud()
	check(game.minimap.eliminated_riders.size() == game.rider_count, venue + ": no dots left on the minimap after the race")
	check(total == 0, venue + ": no eliminated rider rides through another rider")
	var climbs := started.keys().all(func(out) -> bool: return highest[out] - start_lane[out] >= 0.55 or start_lane[out] > 6.0)
	check(climbs, venue + ": eliminated rider swings up the track first")
	game.queue_free(); await process_frame

func hits(game: Game, out: int) -> bool:
	var place: Vector3 = spot(game, out)
	for other in game.rider_count:
		if other == out: continue
		if game.finish_times[other] >= 0.0 and not game.elimination_exit.has(other): continue
		# Twee afgevallen renners bij hun box staan bewust dicht bij elkaar.
		if game.elimination_exit.has(other) and int(game.elimination_exit[other].stage) >= 1: continue
		var delta := spot(game, other) - place
		if delta.length() > BIKE_LENGTH_M: continue
		var lap_position: float = game.coast_distances[other] if game.finish_times[other] >= 0.0 else game.distances[other]
		var ahead: Vector3 = game._direction(game._rider_distance(other, lap_position), game.lane_offsets[other])
		var along := absf(delta.dot(ahead))
		var beside := (delta - ahead * delta.dot(ahead)).length()
		# Op de baan telt de afstand tussen de rijlijnen; in een krappe bocht is de rechte lijn korter dan dat.
		if int(game.elimination_exit[out].stage) == 0: beside = absf(game.lane_offsets[other] - game.lane_offsets[out])
		if along < BIKE_LENGTH_M and beside < BIKE_WIDTH_M: return true
	return false

func spot(game: Game, i: int) -> Vector3:
	if game.elimination_exit.has(i) and int(game.elimination_exit[i].stage) >= 1: return game.elimination_exit[i].position
	var distance: float = game.coast_distances[i] if game.finish_times[i] >= 0.0 else game.distances[i]
	return game._at(game._rider_distance(i, distance) - game.FRONT_WHEEL_TIP_M, game.lane_offsets[i])
