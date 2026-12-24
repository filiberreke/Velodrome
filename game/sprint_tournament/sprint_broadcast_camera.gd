extends Camera3D
## Track-relative infield shots keep the camera clear of the banking.

const SHOTS := [
	Vector3(13.0, -9.0, 5.0),
	Vector3(1.0, -11.0, 6.4),
	Vector3(-11.0, -8.0, 4.7),
]

func _ready() -> void:
	# A cut must never interpolate between two points across the track.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	set_cull_mask_value(2, false)
	make_current()

func follow_race(game: Node3D, seconds: float, replay: bool) -> void:
	var pose := shot_pose(game, seconds, replay)
	global_position = pose.position
	look_at(pose.target)
	fov = pose.fov

static func shot_pose(game: Node3D, seconds: float, replay: bool) -> Dictionary:
	var a: Vector3 = game.bikes[0].position
	var b: Vector3 = game.bikes[1].position
	var leader := 0 if game.distances[0] >= game.distances[1] else 1
	var separation := a.distance_to(b)
	var focus := (a + b) * 0.5 if separation < 14.0 else (a if leader == 0 else b)
	# Na de streep rolt de leider nog door; de camera blijft hem volgen.
	var progress: float = game.coast_distances[leader] if game.finish_times[leader] >= 0.0 else game.distances[leader]
	var shot := posmod(floori(seconds / 7.0) + int(replay), SHOTS.size())
	var offset: Vector3 = SHOTS[shot]
	var camera_progress := progress + offset.x
	var position: Vector3 = game._at(camera_progress, offset.y)
	position.y += offset.z
	# Clear the highest bank across this section even when filming the inner lane.
	for step in range(5):
		var section := lerpf(progress, camera_progress, float(step) / 4.0)
		position.y = maxf(position.y, game._at(section, game.TRACK_OUTER_EDGE).y + 1.6)
	var framing: float = [33.0, 42.0, 35.0][shot]
	if separation >= 8.0 and separation < 14.0: framing += 5.0
	return {"position": position, "target": focus + Vector3.UP * 1.10, "fov": framing}
