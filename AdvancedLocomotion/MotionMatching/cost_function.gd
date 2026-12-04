class_name CostFunction
extends RefCounted
## Combines the individual matching terms into the single cost the search
## minimises. Keeping the weights here (and their values in
## [LocomotionConfig]) means the HUD can explain a score without the search
## knowing anything about the tuning.

var _database: MotionDatabase
var _config: LocomotionConfig
var _weights := PackedFloat32Array()
var _weight_total := 1.0
var _trajectory_weights := PackedFloat32Array()
var _trajectory_total := 1.0


func setup(database: MotionDatabase, config: LocomotionConfig) -> void:
	_database = database
	_config = config
	_weights.resize(database.bone_count)
	_weight_total = 0.0
	for i in database.bone_count:
		var weight := config.bone_weight(database.bone_names[i])
		_weights[i] = weight
		_weight_total += weight
	_weight_total = maxf(_weight_total, 0.0001)
	_trajectory_weights.resize(database.traj_count)
	_trajectory_total = 0.0
	for i in database.traj_count:
		var weight := 1.0
		if i < config.trajectory_sample_weights.size():
			weight = config.trajectory_sample_weights[i]
		_trajectory_weights[i] = weight
		_trajectory_total += weight
	_trajectory_total = maxf(_trajectory_total, 0.0001)


func pose_term(frame: int, target: MotionTarget) -> float:
	return PoseMatching.pose_cost(_database, frame, target, _weights, _weight_total)


func velocity_term(frame: int, target: MotionTarget) -> float:
	return PoseMatching.velocity_cost(_database, frame, target, _weights, _weight_total)


func trajectory_term(frame: int, target: MotionTarget) -> float:
	return TrajectoryMatching.cost(
		_database, frame, target.trajectory, _trajectory_weights, _trajectory_total)


func hip_term(frame: int, target: MotionTarget) -> float:
	return PoseMatching.hip_cost(_database, frame, target)


## Penalises a clip whose natural root speed cannot play at the current speed
## without an unnatural playback rate. This is what stops a walk clip from
## being chosen while sprinting, before stride warping even tries.
func stride_term(frame: int, speed: float) -> float:
	var clip := _database.clip_index_of_frame(frame)
	if clip < 0:
		return 0.0
	var natural := _database.clip_natural_speed[clip]
	if natural < 0.25:
		var excess := maxf(speed - 0.35, 0.0)
		return excess * excess * _config.stride_weight * 4.0
	var needed := speed / natural
	var error := 0.0
	if needed > _config.stride_rate_max:
		error = needed - _config.stride_rate_max
	elif needed < _config.stride_rate_min:
		error = needed - _config.stride_rate_min
	return error * error * _config.stride_weight * 8.0


func score(frame: int, target: MotionTarget, speed: float) -> float:
	var pose := pose_term(frame, target)
	var velocity := velocity_term(frame, target)
	var trajectory := trajectory_term(frame, target)
	var hip := hip_term(frame, target)
	var stride := stride_term(frame, speed)
	return pose * _config.pose_weight \
		+ velocity * _config.velocity_weight \
		+ trajectory * _config.trajectory_weight \
		+ hip * _config.hip_weight \
		+ stride


func details(frame: int, target: MotionTarget, speed: float) -> Dictionary:
	return {
		"pose": pose_term(frame, target),
		"velocity": velocity_term(frame, target),
		"trajectory": trajectory_term(frame, target),
		"hip": hip_term(frame, target),
		"stride": stride_term(frame, speed),
	}
