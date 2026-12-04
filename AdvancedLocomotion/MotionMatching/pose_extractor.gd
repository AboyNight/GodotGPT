class_name PoseExtractor
extends RefCounted
## Turns the skeleton pose currently displayed into the pose features the
## motion matching search compares against the database.
##
## Positions are taken relative to the hips and kept in skeleton space, then
## rotated into the character facing frame. That is the exact same convention
## the bake uses (it removes each clip travel yaw), so a target pose and a
## candidate pose can be compared whatever direction the character faces.

var _skeleton: Skeleton3D
var _pose := SkeletonPoseUtil.new()
var _bone_indices: PackedInt32Array = PackedInt32Array()
var _hips_index := -1
var _bone_count := 0
var _rest_hips := Vector3.ZERO
var _raw: PackedVector3Array = PackedVector3Array()
var _ready := false


func configure(skeleton: Skeleton3D, rig: LocomotionRigProfile) -> bool:
	_skeleton = skeleton
	_pose.setup(skeleton)
	_hips_index = skeleton.find_bone(rig.model_bone(rig.hips_bone))
	if _hips_index < 0:
		push_error("[PoseExtractor] the hips bone was not found")
		return false
	_bone_count = rig.feature_bones.size()
	_bone_indices.resize(_bone_count)
	for i in _bone_count:
		var index := skeleton.find_bone(rig.model_bone(rig.feature_bones[i]))
		if index < 0:
			push_error("[PoseExtractor] missing bone %s" % rig.feature_bones[i])
			return false
		_bone_indices[i] = index
	_raw.resize(_bone_count)
	_rest_hips = skeleton.get_bone_global_rest(_hips_index).origin
	_ready = true
	return true


func is_ready() -> bool:
	return _ready


## Samples the displayed skeleton and writes the features into [param target].
func extract(
	target: MotionTarget, yaw: float, delta: float, speed: float, angular_velocity: float, contacts: Vector2) -> void:
	if not _ready:
		return
	var globals := _pose.update()
	var hips_origin: Vector3 = globals[_hips_index].origin
	for i in _bone_count:
		_raw[i] = (globals[_bone_indices[i]] as Transform3D).origin - hips_origin
	target.update_pose(_raw, hips_origin - _rest_hips, delta)
	target.apply_frame(yaw)
	target.speed = speed
	target.angular_velocity = angular_velocity
	target.contacts = contacts


func globals() -> Array[Transform3D]:
	return _pose.update()


func hips_world_position() -> Vector3:
	if not _ready:
		return Vector3.ZERO
	return _skeleton.global_transform * _pose.update()[_hips_index].origin
