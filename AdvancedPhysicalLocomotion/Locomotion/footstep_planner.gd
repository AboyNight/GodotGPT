class_name APLFootstepPlanner
extends RefCounted

static func desired_support_points(
	pelvis_position: Vector3,
	facing: Vector3,
	speed: float,
	settings: APLLocomotionSettings
) -> Dictionary:
	var right := facing.cross(Vector3.UP).normalized()
	var forward_amount := clampf(speed * settings.step_duration * 0.5, 0.05,
		settings.max_stride_length)
	var left_target := pelvis_position - right * 0.11 + facing * forward_amount
	var right_target := pelvis_position + right * 0.11 + facing * forward_amount
	left_target.y = 0.0
	right_target.y = 0.0
	return {"left": left_target, "right": right_target}
