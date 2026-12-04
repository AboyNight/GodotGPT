class_name APLBalanceController
extends RefCounted

static func analyze(com: Vector3, left_foot: APLBodySegment,
		right_foot: APLBodySegment, settings: APLPhysicsSettings) -> Dictionary:
	var support_points: Array[Vector3] = []
	if left_foot != null and left_foot.has_ground_contact:
		support_points.append(left_foot.ground_contact_point)
	if right_foot != null and right_foot.has_ground_contact:
		support_points.append(right_foot.ground_contact_point)
	if support_points.is_empty():
		return {
			"stable": false,
			"support_count": 0,
			"support_center": com,
			"correction": Vector3.ZERO,
		}
	var center := Vector3.ZERO
	for point in support_points:
		center += point
	center /= float(support_points.size())
	var com_ground := Vector3(com.x, center.y, com.z)
	var correction := (center - com_ground) * settings.balance_correction_gain
	var stable := correction.length() <= settings.instability_threshold
	return {
		"stable": stable,
		"support_count": support_points.size(),
		"support_center": center,
		"correction": correction,
	}
