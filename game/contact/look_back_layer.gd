extends SkeletonModifier3D
## Add a shoulder glance after the cadence animation. Only neck/head rotate;
## hands, torso, bicycle and pedal phase retain their animated transforms.

var weight := 0.0
var side := 1.0 # -1 = left shoulder (inside of the track), 1 = right shoulder (outside).
var _skeleton_id := 0
var _neck := -1
var _head := -1

func _process_modification_with_delta(_delta: float) -> void:
	apply_pose(get_skeleton())

func apply_pose(skeleton: Skeleton3D) -> void:
	if skeleton == null or weight <= 0.0: return
	if _skeleton_id != skeleton.get_instance_id():
		_skeleton_id = skeleton.get_instance_id()
		_neck = skeleton.find_bone("neck")
		_head = skeleton.find_bone("head")
	if _neck < 0 or _head < 0: return
	for pair in [[_neck, 30.0], [_head, 75.0]]:
		var bone: int = pair[0]
		# Work around the rider's up axis, including rest rotations and the
		# current riding pose, rather than assuming a bone-local yaw axis.
		var axis := (skeleton.get_bone_global_pose(bone).basis.inverse() * Vector3.UP).normalized()
		# A positive turn around the up axis goes to the left, hence the minus.
		var delta := Quaternion(axis, -deg_to_rad(float(pair[1])) * signf(side) * clampf(weight, 0.0, 1.0))
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone) * delta)
