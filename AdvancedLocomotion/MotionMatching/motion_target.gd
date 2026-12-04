class_name MotionTarget
extends RefCounted
## Features of the character at the moment the search runs. This is the query
## side of the cost function; it is rebuilt every frame from the skeleton
## (pose) and from the trajectory predictor (future path).
##
## Positions are kept in skeleton space first, differentiated there, and only
## then rotated into the character facing frame. Differentiating after the
## rotation would add a fake velocity on every bone whenever the character
## simply turns.

## Feature bone positions relative to the hips, in character space.
var positions: PackedVector3Array = PackedVector3Array()
## Same positions differentiated over time (animation velocity).
var velocities: PackedVector3Array = PackedVector3Array()
## Hips offset from the rest pose, in character space (crouch / bob / lean).
var hip_offset := Vector3.ZERO
var hip_velocity := Vector3.ZERO
## Desired future positions relative to the character position, in character space.
var trajectory: PackedVector3Array = PackedVector3Array()
## Current planar speed, angular velocity and facing used by the weights.
var speed := 0.0
var angular_velocity := 0.0
var facing_yaw := 0.0
## Animation contact weights (left, right) for the foot layer.
var contacts := Vector2(1.0, 1.0)

var _previous := PackedVector3Array()
var _previous_hip := Vector3.ZERO
var _has_previous := false


## Stores a skeleton-space pose and differentiates it since the previous call.
func update_pose(raw_positions: PackedVector3Array, raw_hip: Vector3, delta: float) -> void:
	positions = raw_positions.duplicate()
	velocities.resize(raw_positions.size())
	hip_offset = raw_hip
	if _has_previous and delta > 0.0001:
		var count := mini(raw_positions.size(), _previous.size())
		for i in count:
			velocities[i] = (raw_positions[i] - _previous[i]) / delta
		hip_velocity = (raw_hip - _previous_hip) / delta
	else:
		velocities.fill(Vector3.ZERO)
		hip_velocity = Vector3.ZERO
	_previous = raw_positions.duplicate()
	_previous_hip = raw_hip
	_has_previous = true


## Rotates every stored feature into the character facing frame. The database
## is baked in the same frame (clip travel yaw removed).
func apply_frame(yaw: float) -> void:
	facing_yaw = yaw
	var rotation := Basis(Vector3.UP, -yaw)
	for i in positions.size():
		positions[i] = rotation * positions[i]
	for i in velocities.size():
		velocities[i] = rotation * velocities[i]
	hip_offset = rotation * hip_offset
	hip_velocity = rotation * hip_velocity


func set_trajectory(world_positions: PackedVector3Array, origin: Vector3, yaw: float) -> void:
	var rotation := Basis(Vector3.UP, -yaw)
	trajectory.resize(world_positions.size())
	for i in world_positions.size():
		trajectory[i] = rotation * (world_positions[i] - origin)


func reset_history() -> void:
	_has_previous = false
	velocities.fill(Vector3.ZERO)
	hip_velocity = Vector3.ZERO


func is_valid() -> bool:
	return positions.size() > 0 and trajectory.size() > 0
