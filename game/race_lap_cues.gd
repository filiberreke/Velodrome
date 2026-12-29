extends RefCounted
## Shared presentation clock. Never advances the jury, lap times or finish.
const APPROACH_M := 40.0

static func approaching(distance_to_line: float, already_ringing: bool = false) -> bool:
	return distance_to_line > 0.000001 and (already_ringing or distance_to_line <= APPROACH_M + 0.000001)

static func progress(game: Node) -> float:
	if game.race_mode == 5: return game.team_race.progress[0]
	if game.race_mode in [4,7,game.FLYING_LAP_MODE,game.FLYING_200_MODE]: return game.distances[0]
	var positions: Array[float] = game._race_positions()
	var lead := 0.0
	for i in range(positions.size()):
		if game.race_mode == 2 and game.elimination_rules.eliminated.has(i): continue
		lead = maxf(lead,positions[i])
	if (game.race_mode == 1 and game.points_rules.finish_clock >= 0.0) or (game.race_mode == 8 and game.tempo_rules.finish_clock >= 0.0): return game._race_length()
	return lead

static func bell_cue(game: Node) -> Dictionary:
	if game.race_mode == game.FLYING_200_MODE:
		return {"active": not game.finished and game.start_state in ["RUN_UP", "RACING"], "distance": _flying_200_remaining(game) - game.LAP}
	if game.race_mode == game.FLYING_LAP_MODE and game.start_state == "RUN_UP":
		return {"active":not game.finished,"distance":game.flying_start.length_m-game.distances[0]}
	return {"active":game.start_state == "RACING" and not game.finished and (game._race_length() > game.LAP or game.race_mode == game.FLYING_LAP_MODE),"distance":game._race_length()-game.LAP-progress(game)}

static func laps_to_go(game: Node) -> int:
	var lead_m := APPROACH_M if game.start_state in ["RACING","RUN_UP"] else 0.0
	if game.race_mode == game.FLYING_200_MODE:
		return maxi(0, ceili((_flying_200_remaining(game) - lead_m - 0.000001) / game.LAP))
	var completed := floori((progress(game)+lead_m+0.000001)/game.LAP)
	if game.race_mode == 0: completed = maxi(completed,game.scratch_rules.completed_laps)
	if game.race_mode == game.FLYING_LAP_MODE and game.start_state != "RACING":
		var run_up_laps := roundi(game.flying_start.lap_run_up_length(game.LAP)/game.LAP)
		return run_up_laps-clampi(completed,0,run_up_laps)+game.race_laps
	return clampi(game.race_laps-completed,0,game.race_laps)

static func _flying_200_remaining(game: Node) -> float:
	var distance: float = game._race_length()
	if game.start_state != "RACING":
		distance += game._flying_run_up_length()
	return distance - game.distances[0]
