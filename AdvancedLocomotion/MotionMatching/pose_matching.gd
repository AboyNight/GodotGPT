class_name PoseMatching
extends RefCounted
## Pose term of the cost: how far the current pose is from a database pose.
##
## Both sides are hip relative positions in the same (travel) frame, so the
## term compares body configuration only: limb extension, crouch depth, arm
## swing, spine twist, foot spacing. A velocity term weights the same bones by
## how fast they move, which keeps fast cycles distinct from slow ones.


static func pose_cost(
	database: MotionDatabase, frame: int, target: MotionTarget, weights: PackedFloat32Array, weight_total: float) -> float:
	var base := frame * database.bone_count
	var cost := 0.0
	for bone in database.bone_count:
		var delta := target.positions[bone] - database.pose_positions[base + bone]
		cost += delta.length_squared() * weights[bone]
	return cost / weight_total


static func velocity_cost(
	database: MotionDatabase, frame: int, target: MotionTarget, weights: PackedFloat32Array, weight_total: float) -> float:
	var base := frame * database.bone_count
	var cost := 0.0
	for bone in database.bone_count:
		var delta := target.velocities[bone] - database.pose_velocities[base + bone]
		cost += delta.length_squared() * weights[bone]
	return cost / weight_total


## Mean squared hip offset difference (crouch / bob / lateral shift).
static func hip_cost(database: MotionDatabase, frame: int, target: MotionTarget) -> float:
	return target.hip_offset.distance_squared_to(database.hip_offsets[frame])
