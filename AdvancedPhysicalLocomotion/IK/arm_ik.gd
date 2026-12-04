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
	var raw_distance := to_target.length()
	var total_length := maxf(upper_length + lower_length, 0.001)
	var min_distance := absf(upper_length - lower_length) + 0.001
	var max_distance := maxf(total_length - 0.001, min_distance)
	var target_distance := clampf(raw_distance, min_distance, max_distance)
	var target_direction := to_target.normalized()
	if target_direction.length_squared() < 0.0001:
		target_direction = (hand - shoulder).normalized()
	if target_direction.length_squared() < 0.0001:
		target_direction = Vector3.FORWARD

	# Keep the elbow on the same anatomical bending side as its current pose.
	var bend_direction := elbow - shoulder
	bend_direction -= target_direction * bend_direction.dot(target_direction)
	if bend_direction.length_squared() < 0.0001:
		var fallback_axis := Vector3.UP if absf(target_direction.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		bend_direction = fallback_axis - target_direction * fallback_axis.dot(target_direction)
	bend_direction = bend_direction.normalized()

	# Law of cosines: locate the elbow on the circle around the shoulder-target axis.
	var along := (upper_length * upper_length - lower_length * lower_length
		+ target_distance * target_distance) / (2.0 * target_distance)
	var height := sqrt(maxf(upper_length * upper_length - along * along, 0.0))
	var solved_elbow := shoulder + target_direction * along + bend_direction * height
	var solved_hand := shoulder + target_direction * target_distance
	var reachable := raw_distance <= total_length and raw_distance >= min_distance

	return {
		"elbow": solved_elbow,
		"hand": solved_hand,
		"reachable": reachable,
		"bend": acos(clampf(along / maxf(upper_length, 0.001), -1.0, 1.0)),
	}
