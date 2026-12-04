class_name BodyMotion
extends Node
## Applies the procedural layer on top of the matched pose.
##
## Order matters: the pelvis offset moves the whole body before the torso adds
## its own rotations, and both run before the foot IK so the feet can adapt to
## the final hip position. Every value is computed from the movement state,
## never from a pre-authored reaction clip.

var pelvis := PelvisMotion.new()
var torso := TorsoMotion.new()
var secondary := SecondaryMotion.new()

var _skeleton: Skeleton3D
var _hips := -1
var _spine := -1
var _chest := -1
var _neck := -1
var _head := -1
var _ready := false


func configure(skeleton: Skeleton3D, rig: LocomotionRigProfile) -> bool:
	_skeleton = skeleton
	_hips = skeleton.find_bone(rig.model_bone(rig.hips_bone))
	_spine = skeleton.find_bone(rig.model_bone(rig.spine_bone))
	_chest = skeleton.find_bone(rig.model_bone(rig.chest_bone))
	_neck = skeleton.find_bone(rig.model_bone(rig.neck_bone))
	_head = skeleton.find_bone(rig.model_bone(rig.head_bone))
	_ready = _hips >= 0 and _spine >= 0 and _chest >= 0
	return _ready


func reset() -> void:
	pelvis.reset()
	torso.reset()
	secondary.reset()


func apply(config: LocomotionConfig, params: Dictionary, delta: float) -> Dictionary:
	if not _ready or not config.procedural_enabled:
		return {}
	var pelvis_data := pelvis.update(delta, config, params)
	var torso_data := torso.update(delta, config, params)
	var secondary_data := secondary.update(delta, config, params)

	_additive_rotation(_hips, pelvis_data["rotation"])
	var offset: Vector3 = pelvis_data["offset"]
	_skeleton.set_bone_pose_position(_hips, _skeleton.get_bone_pose_position(_hips) + offset)
	_additive_rotation(_spine, torso_data["spine"])
	_additive_rotation(_chest, torso_data["chest"])
	_additive_rotation(_chest, secondary_data["chest"])
	if _neck >= 0:
		_additive_rotation(_neck, torso_data["head"])
	if _head >= 0:
		_additive_rotation(_head, secondary_data["head"])
	return {
		"lean_forward_deg": pelvis_data["lean_forward_deg"],
		"lean_side_deg": pelvis_data["lean_side_deg"],
		"torso_pitch_deg": torso_data["pitch_deg"],
		"torso_roll_deg": torso_data["roll_deg"],
		"torso_twist_deg": torso_data["twist_deg"],
		"sway": secondary_data["sway"],
	}


func _additive_rotation(bone: int, rotation: Quaternion) -> void:
	if bone < 0:
		return
	_skeleton.set_bone_pose_rotation(bone, rotation * _skeleton.get_bone_pose_rotation(bone))
