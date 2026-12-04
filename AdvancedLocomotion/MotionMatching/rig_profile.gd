class_name LocomotionRigProfile
extends Resource
## Mapping between the humanoid bone names used by the animation clips and the
## bone names of the skeleton the clips are played on.
##
## The clips were imported with a Godot SkeletonProfileHumanoid bone map, so
## their bones are named Hips, LeftUpperLeg, ... while the character model kept
## its authoring names (B-hips, B-thigh.L, ...). The rest poses do NOT match:
## the model's arms roll 90°, its foot rests at -62° against +55° for the
## clips, and its hips are 0.9797 m high against 1.0427 m. The baker therefore
## retargets in skeleton space (global pose relative to global rest), and no
## naive local-rotation transfer is valid.

@export var feature_bones: PackedStringArray = [
	"Hips", "Spine", "Chest", "Neck", "Head",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
]
## Optional overrides (humanoid name -> skeleton bone name).
@export var skeleton_bones: Dictionary = {}

@export var hips_bone := "Hips"
@export var root_bone := "Root"
@export var spine_bone := "Spine"
@export var chest_bone := "Chest"
@export var neck_bone := "Neck"
@export var head_bone := "Head"
@export var left_foot_bone := "LeftFoot"
@export var left_toe_bone := "LeftToes"
@export var right_foot_bone := "RightFoot"
@export var right_toe_bone := "RightToes"
@export var left_upper_leg_bone := "LeftUpperLeg"
@export var left_lower_leg_bone := "LeftLowerLeg"
@export var right_upper_leg_bone := "RightUpperLeg"
@export var right_lower_leg_bone := "RightLowerLeg"
@export var left_hand_bone := "LeftHand"
@export var right_hand_bone := "RightHand"

static func humanoid_to_model() -> Dictionary:
	return {
		"Root": "B-root",
		"Hips": "B-hips",
		"Spine": "B-spine",
		"Chest": "B-chest",
		"Neck": "B-neck",
		"Head": "B-head",
		"Jaw": "B-jaw",
		"LeftShoulder": "B-shoulder.L",
		"LeftUpperArm": "B-upperArm.L",
		"LeftLowerArm": "B-forearm.L",
		"LeftHand": "B-hand.L",
		"RightShoulder": "B-shoulder.R",
		"RightUpperArm": "B-upperArm.R",
		"RightLowerArm": "B-forearm.R",
		"RightHand": "B-hand.R",
		"LeftUpperLeg": "B-thigh.L",
		"LeftLowerLeg": "B-shin.L",
		"LeftFoot": "B-foot.L",
		"LeftToes": "B-toe.L",
		"RightUpperLeg": "B-thigh.R",
		"RightLowerLeg": "B-shin.R",
		"RightFoot": "B-foot.R",
		"RightToes": "B-toe.R",
		"LeftThumbMetacarpal": "B-thumb01.L",
		"LeftThumbProximal": "B-thumb02.L",
		"LeftThumbDistal": "B-thumb03.L",
		"RightThumbMetacarpal": "B-thumb01.R",
		"RightThumbProximal": "B-thumb02.R",
		"RightThumbDistal": "B-thumb03.R",
		"LeftIndexProximal": "B-indexFinger01.L",
		"LeftIndexIntermediate": "B-indexFinger02.L",
		"LeftIndexDistal": "B-indexFinger03.L",
		"LeftMiddleProximal": "B-middleFinger01.L",
		"LeftMiddleIntermediate": "B-middleFinger02.L",
		"LeftMiddleDistal": "B-middleFinger03.L",
		"LeftRingProximal": "B-ringFinger01.L",
		"LeftRingIntermediate": "B-ringFinger02.L",
		"LeftRingDistal": "B-ringFinger03.L",
		"LeftLittleProximal": "B-pinky01.L",
		"LeftLittleIntermediate": "B-pinky02.L",
		"LeftLittleDistal": "B-pinky03.L",
		"RightIndexProximal": "B-indexFinger01.R",
		"RightIndexIntermediate": "B-indexFinger02.R",
		"RightIndexDistal": "B-indexFinger03.R",
		"RightMiddleProximal": "B-middleFinger01.R",
		"RightMiddleIntermediate": "B-middleFinger02.R",
		"RightMiddleDistal": "B-middleFinger03.R",
		"RightRingProximal": "B-ringFinger01.R",
		"RightRingIntermediate": "B-ringFinger02.R",
		"RightRingDistal": "B-ringFinger03.R",
		"RightLittleProximal": "B-pinky01.R",
		"RightLittleIntermediate": "B-pinky02.R",
		"RightLittleDistal": "B-pinky03.R",
	}


## Humanoid name -> skeleton bone name, with user overrides applied.
func resolved_map() -> Dictionary:
	var result := humanoid_to_model()
	for key in skeleton_bones:
		result[key] = skeleton_bones[key]
	return result


func model_bone(humanoid: String) -> String:
	if skeleton_bones.has(humanoid):
		return String(skeleton_bones[humanoid])
	var map := humanoid_to_model()
	if map.has(humanoid):
		return String(map[humanoid])
	return humanoid


## Every humanoid bone that can be animated by the clips.
func animation_bones() -> PackedStringArray:
	var keys := resolved_map().keys()
	keys.sort()
	return PackedStringArray(keys)


## Skeleton bone names for a list of humanoid names.
func model_bones(humanoid_names: PackedStringArray) -> PackedStringArray:
	var result := PackedStringArray()
	for bone in humanoid_names:
		result.append(model_bone(bone))
	return result
