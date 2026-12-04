class_name TrajectoryMatching
extends RefCounted
## Future path term of the cost.
##
## The database stores, for every frame, where the character would be a few
## tenths of a second later, read from the matching [RM] clip. Comparing that
## path with the path the player wants is what decides between walk and run,
## between straight and turning, and between speeding up and braking long
## before the body has actually moved there.


static func cost(
	database: MotionDatabase, frame: int, target_trajectory: PackedVector3Array,
	weights: PackedFloat32Array, weight_total: float) -> float:
	var count := mini(database.traj_count, target_trajectory.size())
	if count <= 0:
		return 0.0
	var base := frame * database.traj_count
	# The stored path is expressed in the clip travel frame; the target path is
	# expressed in the facing frame. A side walk and a forward walk have the
	# same path once the travel yaw is removed, so without rotating the stored
	# path back into the facing frame the search cannot tell the two directions
	# apart, and a straight input could pick a side walk (the body then walks
	# sideways while facing forward).
	var clip := database.clip_index_of_frame(frame)
	var to_facing := Basis(Vector3.UP, database.clip_base_yaw[clip]) if clip >= 0 else Basis.IDENTITY
	var cost := 0.0
	for sample in count:
		var delta := target_trajectory[sample] - to_facing * database.traj_positions[base + sample]
		cost += delta.length_squared() * weights[sample]
	return cost / weight_total


## Direction (in character space) of the stored future path at a frame.
static func stored_heading(database: MotionDatabase, frame: int) -> Vector3:
	var base := frame * database.traj_count
	if database.traj_count < 2:
		return Vector3.ZERO
	var path := database.traj_positions[base + database.traj_count - 1] - database.traj_positions[base]
	path.y = 0.0
	return path.normalized()
