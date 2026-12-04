class_name SkeletonPoseUtil
extends RefCounted
## Composes the global transforms of a Skeleton3D from its local poses.
##
## [method Skeleton3D.get_bone_global_pose] keeps a cache that is only
## refreshed by the skeleton's own process callback. The locomotion stack
## writes poses and immediately needs the result (matching, IK, foot
## placement), so it composes the hierarchy itself: parents are solved first
## and memoised, which also handles a skeleton whose bone order is not
## topological.

var _skeleton: Skeleton3D
var _globals: Array[Transform3D] = []
var _solved: PackedByteArray = PackedByteArray()
var _count := 0


func setup(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_count = skeleton.get_bone_count()
	_globals.resize(_count)
	_solved.resize(_count)


## Recomputes every global transform from the current local poses.
func update() -> Array[Transform3D]:
	if _skeleton == null:
		return _globals
	_solved.fill(0)
	for i in _count:
		_solve(i)
	return _globals


func globals() -> Array[Transform3D]:
	return _globals


## Local transform of a bone (rest included, as authored by the clips).
static func local_transform(skeleton: Skeleton3D, bone: int) -> Transform3D:
	var rotation := skeleton.get_bone_pose_rotation(bone)
	var scale := skeleton.get_bone_pose_scale(bone)
	return Transform3D(Basis(rotation).scaled(scale), skeleton.get_bone_pose_position(bone))


func _solve(bone: int) -> Transform3D:
	if _solved[bone] == 1:
		return _globals[bone]
	_solved[bone] = 1
	var local := local_transform(_skeleton, bone)
	var parent := _skeleton.get_bone_parent(bone)
	if parent >= 0 and parent < _count:
		_globals[bone] = _solve(parent) * local
	else:
		_globals[bone] = local
	return _globals[bone]
