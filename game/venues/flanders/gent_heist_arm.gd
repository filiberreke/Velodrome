extends SkeletonModifier3D
## One hand on the lower edge of the painting, whatever the legs are doing: a shoulder and an elbow.
var target := Vector3(0.4, 0.77, 0.16) ## In the space of the bike.
var arm := 1.0 ## 1 left, -1 right.
var _arm := -1
var _fore := -1
var _hand := -1

func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null: return
	if _arm < 0:
		var ends := ".L" if arm > 0.0 else ".R"
		_arm = skeleton.find_bone("upper_arm" + ends)
		_fore = skeleton.find_bone("forearm" + ends)
		_hand = skeleton.find_bone("hand" + ends)
	if _arm < 0 or _fore < 0 or _hand < 0: return
	var shoulder := skeleton.get_bone_global_pose(_arm).origin
	var upper := shoulder.distance_to(skeleton.get_bone_global_pose(_fore).origin)
	var lower := skeleton.get_bone_global_pose(_fore).origin.distance_to(skeleton.get_bone_global_pose(_hand).origin)
	var to := target - shoulder
	var reach := clampf(to.length(), absf(upper - lower) + 0.01, upper + lower - 0.004)
	var along := to.normalized()
	var away := Vector3(arm, 0.0, -0.9)
	var out := (away - along * away.dot(along)).normalized() # The elbow points outwards and back.
	var near := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var elbow := shoulder + along * near + out * sqrt(maxf(0.0, upper * upper - near * near))
	_aim(skeleton, _arm, _fore, elbow)
	_aim(skeleton, _fore, _hand, shoulder + along * reach)

## Turns a bone until its child points at `goal`.
func _aim(skeleton: Skeleton3D, bone: int, child: int, goal: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	var before := (skeleton.get_bone_global_pose(child).origin - pose.origin).normalized()
	var after := (goal - pose.origin).normalized()
	if before.dot(after) > 0.99999: return
	var turned := Basis(Quaternion(before, after)) * pose.basis
	var parent := skeleton.get_bone_parent(bone)
	var base := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	skeleton.set_bone_pose_rotation(bone, (base.inverse() * turned).get_rotation_quaternion())
