class_name FootIK
extends RefCounted
## Analytic two bone leg IK applied after the matched pose.
##
## For each leg the ankle target from [FootPlacement] is reached by solving the
## knee with the law of cosines in the plane that contains the current knee, so
## the knee keeps bending the way the animation was bending it. The pelvis is
## lowered first when a foot cannot reach the ground, which is what keeps a
## long stride on a slope from dislocating the leg.
##
## The solver writes local rotations, never global overrides: every value is
## converted back through the parent bone that was already solved, so the
## result composes exactly with the procedural layer and with the pelvis drop.

var _pose := SkeletonPoseUtil.new()
var _skeleton: Skeleton3D
var _upper := PackedInt32Array([-1, -1])
var _lower := PackedInt32Array([-1, -1])
var _foot := PackedInt32Array([-1, -1])
## Sole-up direction in each foot bone's local space, taken from the rest
## pose. The bone's local Y is the toe direction on this rig, not the sole
## normal: aligning it to the ground normal pitched every planted foot 105°
## toe-up (the character stood on its heels).
var _foot_up := PackedVector3Array([Vector3.UP, Vector3.UP])
var _hips := -1
var _ready := false


func configure(skeleton: Skeleton3D, rig: LocomotionRigProfile) -> bool:
	_skeleton = skeleton
	_pose.setup(skeleton)
	_hips = skeleton.find_bone(rig.model_bone(rig.hips_bone))
	_upper[0] = skeleton.find_bone(rig.model_bone(rig.left_upper_leg_bone))
	_upper[1] = skeleton.find_bone(rig.model_bone(rig.right_upper_leg_bone))
	_lower[0] = skeleton.find_bone(rig.model_bone(rig.left_lower_leg_bone))
	_lower[1] = skeleton.find_bone(rig.model_bone(rig.right_lower_leg_bone))
	_foot[0] = skeleton.find_bone(rig.model_bone(rig.left_foot_bone))
	_foot[1] = skeleton.find_bone(rig.model_bone(rig.right_foot_bone))
	_ready = _hips >= 0
	for side in 2:
		if _upper[side] < 0 or _lower[side] < 0 or _foot[side] < 0:
			_ready = false
		else:
			var rest_rotation := skeleton.get_bone_global_rest(_foot[side]).basis.get_rotation_quaternion()
			_foot_up[side] = (rest_rotation.inverse() * Vector3.UP).normalized()
	if not _ready:
		push_error("[FootIK] leg bones were not found")
	return _ready


func apply(config: LocomotionConfig, placement: FootPlacement) -> Dictionary:
	if not _ready or not config.foot_ik_enabled:
		return {}
	var globals := _pose.update()
	var to_skeleton := _skeleton.global_transform.affine_inverse()
	var targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var normals: Array[Vector3] = [Vector3.UP, Vector3.UP]
	var weights := PackedFloat32Array([0.0, 0.0])
	var slack := PackedFloat32Array([0.0, 0.0])
	var feet := [placement.left, placement.right]
	for side in 2:
		var foot_object: FootPlacement.Foot = feet[side]
		weights[side] = foot_object.weight
		if foot_object.weight <= 0.01:
			continue
		targets[side] = to_skeleton * foot_object.target_position
		normals[side] = (to_skeleton.basis * foot_object.target_normal).normalized()

	# --- Pelvis drop: lower the hips until both legs can reach their target.
	var drop := 0.0
	var drop_side := -1
	var drop_info := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	for side in 2:
		# Only a foot the animation actually plants may lower the pelvis. A foot
		# halfway between a swing and a plant (a running contact frame, a step
		# edge) must not: it would pull the whole body down 10 cm to reach a
		# ground the animation is about to leave.
		if weights[side] < 0.8:
			continue
		var hip := globals[_upper[side]].origin
		var knee := globals[_lower[side]].origin
		var ankle := globals[_foot[side]].origin
		var maximum := hip.distance_to(knee) + knee.distance_to(ankle)
		var needed := hip.distance_to(targets[side])
		var wanted_drop := needed - maximum * config.reach_margin
		if wanted_drop > drop:
			drop = wanted_drop
			drop_side = side
			var reach := Vector2(targets[side].x - ankle.x, targets[side].z - ankle.z).length()
			drop_info = PackedFloat32Array([hip.y, needed, maximum, ankle.y, reach])
	drop = clampf(drop, 0.0, config.pelvis_drop_max)
	if drop > 0.0005:
		var hips_position := _skeleton.get_bone_pose_position(_hips)
		_skeleton.set_bone_pose_position(_hips, hips_position - Vector3(0.0, drop, 0.0))
		globals = _pose.update()

	for side in 2:
		if weights[side] <= 0.01:
			continue
		var hip := globals[_upper[side]].origin
		var knee := globals[_lower[side]].origin
		var ankle := globals[_foot[side]].origin
		var maximum := hip.distance_to(knee) + knee.distance_to(ankle)
		slack[side] = maximum - hip.distance_to(targets[side])
		_apply_leg(side, globals, targets[side], normals[side], weights[side], config)
	return {
		"pelvis_drop": drop,
		"left_weight": weights[0],
		"right_weight": weights[1],
		"left_target": targets[0],
		"right_target": targets[1],
		"left_slack": slack[0],
		"right_slack": slack[1],
		"drop_side": drop_side,
		"drop_hip_y": drop_info[0],
		"drop_needed": drop_info[1],
		"drop_maximum": drop_info[2],
		"drop_ankle_y": drop_info[3],
		"drop_reach": drop_info[4],
		"drop_target_y": targets[0].y if drop_side == 0 else targets[1].y,
	}


func _apply_leg(
	side: int, globals: Array[Transform3D], target: Vector3, normal: Vector3, weight: float, config: LocomotionConfig) -> void:
	var upper := _upper[side]
	var lower := _lower[side]
	var foot := _foot[side]
	var upper_transform := globals[upper]
	var lower_transform := globals[lower]
	var foot_transform := globals[foot]
	var hip := upper_transform.origin
	var knee := lower_transform.origin
	var ankle := foot_transform.origin
	var length_a := hip.distance_to(knee)
	var length_b := knee.distance_to(ankle)
	if length_a < 0.0001 or length_b < 0.0001:
		return
	var direction := target - hip
	var distance := direction.length()
	if distance < 0.0001:
		return
	var clamped := clampf(distance, absf(length_a - length_b) + 0.001, (length_a + length_b) * 0.999)
	direction = direction / distance

	# Knee plane: the current knee already encodes the bend direction.
	var bend := (knee - hip) - direction * (knee - hip).dot(direction)
	if bend.length_squared() < 0.000001:
		bend = Vector3(0.0, 0.0, 1.0) - direction * direction.z
	if bend.length_squared() < 0.000001:
		return
	bend = bend.normalized()
	var along := (length_a * length_a - length_b * length_b + clamped * clamped) / (2.0 * clamped)
	var height := sqrt(maxf(length_a * length_a - along * along, 0.0))
	var new_knee := hip + direction * along + bend * height

	var upper_rotation := Quaternion((knee - hip).normalized(), (new_knee - hip).normalized())
	# The upper rotation has already moved the ankle: the lower delta must map
	# the rotated shin, not the original one, onto the target.
	var rotated_shin := upper_rotation * (ankle - knee)
	var lower_rotation := Quaternion(rotated_shin.normalized(), (target - new_knee).normalized())
	var parent_upper := _skeleton.get_bone_parent(upper)
	var parent_rotation := Quaternion.IDENTITY
	if parent_upper >= 0:
		parent_rotation = globals[parent_upper].basis.get_rotation_quaternion()
	var upper_global := upper_rotation * upper_transform.basis.get_rotation_quaternion()
	var lower_global := lower_rotation * upper_rotation * lower_transform.basis.get_rotation_quaternion()
	var foot_global := lower_rotation * upper_rotation * foot_transform.basis.get_rotation_quaternion()

	# Foot rotation follows the ground normal, keeping its heading. The sole
	# normal is a rig-specific local axis (see _foot_up): the rest pose says
	# which way the sole faces, the ground says where it should face now.
	if config.foot_slope_align > 0.001:
		var up := (foot_global * _foot_up[side]).normalized()
		var align := Quaternion(up, normal.normalized())
		foot_global = foot_global.slerp(align * foot_global, config.foot_slope_align)

	var local_upper := parent_rotation.inverse() * upper_global
	var local_lower := upper_global.inverse() * lower_global
	var local_foot := lower_global.inverse() * foot_global
	var blend := clampf(weight, 0.0, 1.0)
	_skeleton.set_bone_pose_rotation(upper, _skeleton.get_bone_pose_rotation(upper).slerp(local_upper, blend))
	_skeleton.set_bone_pose_rotation(lower, _skeleton.get_bone_pose_rotation(lower).slerp(local_lower, blend))
	_skeleton.set_bone_pose_rotation(foot, _skeleton.get_bone_pose_rotation(foot).slerp(local_foot, blend))
