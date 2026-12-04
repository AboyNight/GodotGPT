class_name APLArmIK
extends RefCounted

static func solve_two_bone(
	shoulder: Vector3,
	elbow: Vector3,
	hand: Vector3,
	target: Vector3,
	upper_length: float,
	lower_length: float
) -> Dictionary:
	var to_target := target - shoulder
	var total_length := upper_length + lower_length
	var target_length := clampf(to_target.length(), absf(upper_length - lower_length) + 0.001,
		total_length - 0.001)
	var target_direction := to_target.normalized()
	var base_elbow := elbow
	var bend_axis := target_direction.cross((elbow - shoulder).normalized())
	if bend_axis.length_squared() < 0.0001:
		bend_axis = target_direction.cross(Vector3.UP)
	bend_axis = bend_axis.normalized()

	var cos_elbow := (upper_length * upper_length + lower_length * lower_length - target_length * target_length) \
		/ (2.0 * upper_length * lower_length)
	cos_elbow = clampf(cos_elbow, -1.0, 1.0)
	var joint_angle := acos(cos_elbow)
	var elbow_height := upper_length * sin(joint_angle * 0.5)
	var center_distance := sqrt(maxf(upper_length * upper_length - elbow_height * elbow_height, 0.0))
	var solved_elbow := shoulder + target_direction * center_distance + bend_axis * elbow_height
	var solved_hand := solved_elbow + (target_direction * lower_length).rotated(bend_axis, joint_angle)

	return {
		"elbow": solved_elbow,
		"hand": solved_hand,
		"reachable": to_target.length() <= total_length,
		"bend": joint_angle,
	}
