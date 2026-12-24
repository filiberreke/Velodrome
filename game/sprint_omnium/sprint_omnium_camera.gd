extends "res://sprint_tournament/sprint_broadcast_camera.gd"
## Regie vanaf het binnenterrein voor één renner, een duel of een heel pak.
## Bij een afvalling snijdt de regie net voor de lijn naar een vaste camera aan de finish, op de staart van het pak.

const LINE_BEFORE_M := 42.0
const LINE_AFTER_M := 9.0
const SHOT_SECONDS := 7.0

## focus: index van de renner die in beeld moet blijven, of -1 voor de kop van de wedstrijd.
func follow_field(game: Node3D, seconds: float, line_m: float, focus: int = -1) -> void:
	# Een duel krijgt exact dezelfde regie als in het sprinttornooi.
	var pose := shot_pose(game, seconds, false) if game.bikes.size() == 2 else field_pose(game, seconds, line_m, focus)
	global_position = pose.position
	look_at(pose.target)
	fov = pose.fov

static func progress_of(game: Node3D, i: int) -> float:
	return game._rider_distance(i, float(game.coast_distances[i] if game.finish_times[i] >= 0.0 else game.distances[i]))

static func field_pose(game: Node3D, seconds: float, line_m: float, focus: int) -> Dictionary:
	var riding: Array[int] = []
	for i in game.bikes.size():
		if game.finish_times[i] < 0.0 and game.bikes[i].visible: riding.append(i)
	if riding.is_empty():
		for i in game.bikes.size():
			if not game.elimination_exit.has(i) or int(game.elimination_exit[i].stage) < 1: riding.append(i)
	if riding.is_empty(): riding.append(0)
	riding.sort_custom(func(a: int, b: int) -> bool: return progress_of(game, a) > progress_of(game, b))
	var head := riding[0]
	var tail := riding[-1]
	if line_m > 0.0 and riding.size() > 1:
		var to_line := line_m - progress_of(game, tail)
		if to_line < LINE_BEFORE_M and to_line > -LINE_AFTER_M:
			var spot: Vector3 = game._at(line_m + 11.0, -4.0)
			spot.y = maxf(spot.y + 4.6, game._at(line_m, game.TRACK_OUTER_EDGE).y * 0.5 + 3.4)
			return {"position": spot, "target": game._at(minf(progress_of(game, tail) + 3.0, line_m), 2.2) + Vector3.UP * 0.9, "fov": 46.0}
	var chosen := focus if focus >= 0 and focus < game.bikes.size() else head
	# Het pak blijft in beeld: richt op het midden van de renners die dicht bij de kop zitten.
	var center := Vector3.ZERO
	var amount := 0
	var spread := 0.0
	var lead := progress_of(game, chosen)
	for i in riding:
		var gap := lead - progress_of(game, i)
		if absf(gap) > 16.0: continue
		center += game.bikes[i].position
		amount += 1
		spread = maxf(spread, absf(gap))
	var aim: Vector3 = center / amount if amount > 0 else game.bikes[chosen].position
	var progress := lead - spread * 0.5
	var shot := posmod(floori(seconds / SHOT_SECONDS), SHOTS.size())
	var offset: Vector3 = SHOTS[shot]
	if game.bikes.size() == 1: offset = Vector3(offset.x * 0.62, offset.y * 0.72, offset.z * 0.74)
	var camera_progress := progress + offset.x + signf(offset.x) * spread * 0.35
	var position: Vector3 = game._at(camera_progress, offset.y - spread * 0.18)
	position.y += offset.z + spread * 0.10
	for step in range(5):
		position.y = maxf(position.y, game._at(lerpf(progress, camera_progress, step / 4.0), game.TRACK_OUTER_EDGE).y + 1.6)
	return {"position": position, "target": aim + Vector3.UP * 1.05, "fov": [34.0, 42.0, 36.0][shot] + spread * 0.7}
