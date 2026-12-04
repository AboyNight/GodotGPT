class_name APLMuscleController
extends RefCounted
## Modulates per-joint stiffness (Kp), damping (Kd), and maximum torque limits
## based on the character's physical state (standing, airborne, fallen, climbing, LOD).

var settings: APLPhysicsSettings

# Per-joint multiplier overrides (e.g. stiff pushing arms, loose ragdoll legs when knocked out)
var joint_strength_scales: Dictionary = {}
var global_scale: float = 1.0
var lod_level: int = 0


func setup(phys_settings: APLPhysicsSettings) -> void:
	settings = phys_settings
	reset_scales()


func reset_scales() -> void:
	global_scale = 1.0
	joint_strength_scales.clear()


func set_joint_scale(joint_name: StringName, scale: float) -> void:
	joint_strength_scales[joint_name] = clampf(scale, 0.0, 2.5)


func set_fallen_mode(fallen: bool, recovery_blend: float = 0.0) -> void:
	if fallen:
		# Weak passive-ish ragdoll with gentle muscle tone during recovery
		global_scale = lerpf(0.06, 0.65, clampf(recovery_blend, 0.0, 1.0))
	else:
		global_scale = 1.0


func get_joint_params(joint_name: StringName) -> Dictionary:
	var kp := 150.0
	var kd := 16.0
	var max_t := 100.0

	match joint_name:
		&"spine":
			kp = settings.spine_kp; kd = settings.spine_kd; max_t = settings.spine_max_torque
		&"chest":
			kp = settings.chest_kp; kd = settings.chest_kd; max_t = settings.chest_max_torque
		&"head":
			kp = settings.head_kp; kd = settings.head_kd; max_t = settings.head_max_torque
		&"shoulder_l", &"shoulder_r":
			kp = settings.shoulder_kp; kd = settings.shoulder_kd; max_t = settings.shoulder_max_torque
		&"elbow_l", &"elbow_r":
			kp = settings.elbow_kp; kd = settings.elbow_kd; max_t = settings.elbow_max_torque
		&"wrist_l", &"wrist_r":
			kp = settings.wrist_kp; kd = settings.wrist_kd; max_t = settings.wrist_max_torque
		&"hip_l", &"hip_r":
			kp = settings.hip_kp; kd = settings.hip_kd; max_t = settings.hip_max_torque
		&"knee_l", &"knee_r":
			kp = settings.knee_kp; kd = settings.knee_kd; max_t = settings.knee_max_torque
		&"ankle_l", &"ankle_r":
			kp = settings.ankle_kp; kd = settings.ankle_kd; max_t = settings.ankle_max_torque

	var mult := settings.global_muscle_strength * global_scale * float(joint_strength_scales.get(joint_name, 1.0))
	if lod_level >= 1 and (joint_name == &"wrist_l" or joint_name == &"wrist_r"):
		mult *= 0.4
	return {
		"kp": kp * mult,
		"kd": kd * sqrt(maxf(mult, 0.05)),
		"max_torque": max_t * mult,
	}
