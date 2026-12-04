class_name ClipLibrary
extends RefCounted
## Metadata of the animation packs the bake samples.
##
## The clips of `nouvelle animation` come from a Mixamo character: their bones
## are named `mixamorig_Hips`, `mixamorig_LeftUpLeg`, ... while the model the
## clips are played on kept its authoring names (`B-hips`, `B-thigh.L`, ...).
## The two rigs do not share their rest pose: the arms are rolled 90° apart and
## the feet pitched 117° apart (`tools/compare_rest.gd`), and the hips sit at
## different heights. A bone is resolved by name alias, and the bake converts
## each bone by its rest delta (model_rest * clip_rest⁻¹) and scales positions
## by the hips height ratio — a plain rename would twist the limbs.
##
## A clip that packs no root motion does not say where it travels: a walk clip
## authored in place could be chosen for a strafe or a backward input and the
## character would appear to walk backwards. The profile below gives every such
## clip its travel direction (relative to its body), its natural ground speed
## and its role (locomotion, jump cycle, wall climb, hang).

const PACK_ROOT := "res://nouvelle animation"

## Lower case clip bone name (prefix stripped) -> humanoid bone name.
##
## Mixamo numbers the spine and the fingers differently from the humanoid
## profile: Spine1 is the chest, the thumb runs from the metacarpal to the
## distal. Unlisted names (the head tip, the fourth phalanx) are ignored.
const BONE_ALIASES := {
	"hips": "Hips",
	"spine": "Spine",
	"spine1": "Chest",
	"neck": "Neck",
	"head": "Head",
	"leftshoulder": "LeftShoulder",
	"leftarm": "LeftUpperArm",
	"leftforearm": "LeftLowerArm",
	"lefthand": "LeftHand",
	"rightshoulder": "RightShoulder",
	"rightarm": "RightUpperArm",
	"rightforearm": "RightLowerArm",
	"righthand": "RightHand",
	"leftupleg": "LeftUpperLeg",
	"leftleg": "LeftLowerLeg",
	"leftfoot": "LeftFoot",
	"lefttoebase": "LeftToes",
	"rightupleg": "RightUpperLeg",
	"rightleg": "RightLowerLeg",
	"rightfoot": "RightFoot",
	"righttoebase": "RightToes",
	"lefthandthumb1": "LeftThumbMetacarpal",
	"lefthandthumb2": "LeftThumbProximal",
	"lefthandthumb3": "LeftThumbIntermediate",
	"lefthandthumb4": "LeftThumbDistal",
	"righthandthumb1": "RightThumbMetacarpal",
	"righthandthumb2": "RightThumbProximal",
	"righthandthumb3": "RightThumbIntermediate",
	"righthandthumb4": "RightThumbDistal",
	"lefthandindex1": "LeftIndexProximal",
	"lefthandindex2": "LeftIndexIntermediate",
	"lefthandindex3": "LeftIndexDistal",
	"righthandindex1": "RightIndexProximal",
	"righthandindex2": "RightIndexIntermediate",
	"righthandindex3": "RightIndexDistal",
	"lefthandmiddle1": "LeftMiddleProximal",
	"lefthandmiddle2": "LeftMiddleIntermediate",
	"lefthandmiddle3": "LeftMiddleDistal",
	"righthandmiddle1": "RightMiddleProximal",
	"righthandmiddle2": "RightMiddleIntermediate",
	"righthandmiddle3": "RightMiddleDistal",
	"lefthandring1": "LeftRingProximal",
	"lefthandring2": "LeftRingIntermediate",
	"lefthandring3": "LeftRingDistal",
	"righthandring1": "RightRingProximal",
	"righthandring2": "RightRingIntermediate",
	"righthandring3": "RightRingDistal",
	"lefthandpinky1": "LeftLittleProximal",
	"lefthandpinky2": "LeftLittleIntermediate",
	"lefthandpinky3": "LeftLittleDistal",
	"righthandpinky1": "RightLittleProximal",
	"righthandpinky2": "RightLittleIntermediate",
	"righthandpinky3": "RightLittleDistal",
}

## In place clip profile, matched on the lower case file name (longest match
## first). direction_deg is the travel direction relative to the body facing
## (positive is to the body's right), speed the natural ground speed in m/s,
## role the state the clip belongs to, loop whether it repeats.
## The locomotion of the pack is baked but kept out of the matching (its
## category is not a matching category): it is authored on a taller body, so
## its stride is longer than this model's legs and the foot IK had to drop the
## pelvis 10 cm to reach it, which reads as a crouched walk that changed
## stance at every switch. The state clips below (turn, jump, climb, hang)
## are used as they are: a pose played for a second does not fight the legs.
const PROFILES := {
	"idle": {"category": "idle_pack", "role": "idle", "direction_deg": 0.0, "speed": 0.0, "loop": true},
	"walking": {"category": "walk_pack", "role": "", "direction_deg": 0.0, "speed": 1.5, "loop": true},
	"running": {"category": "run_pack", "role": "", "direction_deg": 0.0, "speed": 4.2, "loop": true},
	"left strafe walking": {"category": "walk_pack", "role": "", "direction_deg": -90.0, "speed": 1.4, "loop": true},
	"right strafe walking": {"category": "walk_pack", "role": "", "direction_deg": 90.0, "speed": 1.4, "loop": true},
	"left strafe": {"category": "run_pack", "role": "", "direction_deg": -90.0, "speed": 3.4, "loop": true},
	"right strafe": {"category": "run_pack", "role": "", "direction_deg": 90.0, "speed": 3.4, "loop": true},
	"left turn 90": {"category": "turn", "role": "", "direction_deg": 0.0, "speed": 0.0, "loop": false},
	"right turn 90": {"category": "turn", "role": "", "direction_deg": 0.0, "speed": 0.0, "loop": false},
	"left turn": {"category": "turn", "role": "", "direction_deg": 0.0, "speed": 0.0, "loop": false},
	"right turn": {"category": "turn", "role": "", "direction_deg": 0.0, "speed": 0.0, "loop": false},
	"jumping down": {"category": "jump", "role": "jump_down", "direction_deg": 0.0, "speed": 0.0, "loop": false},
	"jumping": {"category": "jump", "role": "jump_run", "direction_deg": 0.0, "speed": 0.0, "loop": false},
	"jump": {"category": "jump", "role": "jump_full", "direction_deg": 0.0, "speed": 0.0, "loop": false},
	"sprint to wall climb": {"category": "climb", "role": "climb_sprint", "direction_deg": 0.0, "speed": 0.0, "loop": false},
	"climbing": {"category": "climb", "role": "climb", "direction_deg": 0.0, "speed": 2.5, "loop": true},
	"braced hang to crouch": {"category": "hang", "role": "hang", "direction_deg": 0.0, "speed": 0.0, "loop": false},
}


## True when the clip comes from the Mixamo pack (resolved by alias).
static func is_pack_clip(path: String) -> bool:
	return path.begins_with(PACK_ROOT)


## Profile of a clip, empty for a clip that packs root motion.
static func profile(path: String) -> Dictionary:
	var file := path.get_file().get_basename().to_lower()
	var best := ""
	for key in PROFILES:
		if file.contains(key) and key.length() > best.length():
			best = key
	if best == "":
		return {"category": "misc", "role": "", "direction_deg": 0.0, "speed": 0.0, "loop": false}
	return PROFILES[best]


## Index of the clip bone that answers to a humanoid name. The clip bones may
## be prefixed (`mixamorig_Hips`, `mixamorig:Hips`) and cased differently.
static func find_clip_bone(clip_bones: PackedStringArray, humanoid: String) -> int:
	var target := humanoid.to_lower()
	for i in clip_bones.size():
		if strip_prefix(clip_bones[i]).to_lower() == target:
			return i
		var alias := bone_alias(clip_bones[i])
		if alias != "" and alias.to_lower() == target:
			return i
	return clip_bones.find(humanoid)


## Bone name without its Mixamo prefix.
static func strip_prefix(bone: String) -> String:
	var colon := bone.find(":")
	if colon >= 0:
		bone = bone.substr(colon + 1)
	if bone.begins_with("mixamorig_"):
		bone = bone.substr(10)
	return bone


## Humanoid name a clip bone answers to, empty when it has no equivalent.
static func bone_alias(clip_bone: String) -> String:
	return String(BONE_ALIASES.get(strip_prefix(clip_bone).to_lower(), ""))
