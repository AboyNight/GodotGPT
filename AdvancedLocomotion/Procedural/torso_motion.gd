class_name TorsoMotion
extends RefCounted
## Spine, chest and head reaction to acceleration and turning.
##
## The spine leans into a start, back on a stop, and the chest counter rotates
## against the turn so the shoulders lead the hips like a real torso. The head
## is stabilised last: it counteracts most of the chest rotation, which is what
## keeps the gaze steady while the body turns.

var _pitch := 0.0
var _roll := 0.0
var _twist := 0.0


func reset() -> void:
	_pitch = 0.0
	_roll = 0.0
	_twist = 0.0


func update(delta: float, config: LocomotionConfig, params: Dictionary) -> Dictionary:
	var acceleration: Vector3 = params.get("acceleration_local", Vector3.ZERO)
	var speed: float = params.get("speed", 0.0)
	var angular: float = params.get("angular_velocity", 0.0)
	var response := 1.0 - exp(-delta * config.lean_response)
	var speed_ratio := clampf(speed / maxf(config.run_speed, 0.1), 0.0, 1.2)

	var pitch_target := clampf(acceleration.z / maxf(config.acceleration, 0.1), -1.0, 1.0) \
		* config.lean_forward_max_deg + speed_ratio * 4.0
	pitch_target = clampf(pitch_target, -config.lean_backward_max_deg, config.lean_forward_max_deg)
	var roll_target := clampf(-acceleration.x / maxf(config.acceleration, 0.1), -1.0, 1.0) \
		* config.lean_side_max_deg
	var twist_target := clampf(angular * 0.18, -1.0, 1.0) * 16.0 * config.torso_counter_rotation

	_pitch = lerpf(_pitch, pitch_target, response)
	_roll = lerpf(_roll, roll_target, response)
	_twist = lerpf(_twist, twist_target, 1.0 - exp(-delta * 9.0))

	var spine := Quaternion(Vector3.RIGHT, deg_to_rad(_pitch * 0.55)) \
		* Quaternion(Vector3.BACK, deg_to_rad(-_roll * 0.5))
	var chest := Quaternion(Vector3.RIGHT, deg_to_rad(_pitch * 0.45)) \
		* Quaternion(Vector3.BACK, deg_to_rad(-_roll * 0.5)) \
		* Quaternion(Vector3.UP, deg_to_rad(_twist))
	var head := Quaternion(Vector3.RIGHT, deg_to_rad(-_pitch * config.head_stabilization * 0.7)) \
		* Quaternion(Vector3.BACK, deg_to_rad(_roll * config.head_stabilization * 0.6)) \
		* Quaternion(Vector3.UP, deg_to_rad(-_twist * config.head_stabilization * 0.8))
	return {
		"spine": spine,
		"chest": chest,
		"head": head,
		"pitch_deg": _pitch,
		"roll_deg": _roll,
		"twist_deg": _twist,
	}
