class_name PelvisMotion
extends RefCounted
## Pelvis reaction: lean into acceleration, shift the weight, breathe.
##
## Everything here is additive on top of the matched pose. The offsets stay
## small (a few centimetres, a few degrees) because their role is to sell the
## weight shift the database cycle cannot know about, not to replace it.

var _lean_forward := 0.0
var _lean_side := 0.0
var _sway := 0.0
var _bob := 0.0
var _time := 0.0


func reset() -> void:
	_lean_forward = 0.0
	_lean_side = 0.0
	_sway = 0.0
	_bob = 0.0


func update(delta: float, config: LocomotionConfig, params: Dictionary) -> Dictionary:
	var acceleration: Vector3 = params.get("acceleration_local", Vector3.ZERO)
	var speed: float = params.get("speed", 0.0)
	var angular: float = params.get("angular_velocity", 0.0)
	var normal: Vector3 = params.get("floor_normal", Vector3.UP)
	var grounded: bool = params.get("grounded", true)
	_time += delta
	var response := 1.0 - exp(-delta * config.lean_response)
	var speed_ratio := clampf(speed / maxf(config.run_speed, 0.1), 0.0, 1.3)

	var forward_target := clampf(acceleration.z / maxf(config.acceleration, 0.1), -1.0, 1.0) \
		* config.lean_forward_max_deg * 0.45 + speed_ratio * 2.0
	var side_target := clampf(-acceleration.x / maxf(config.acceleration, 0.1), -1.0, 1.0) \
		* config.lean_side_max_deg * 0.5
	# Balance at an edge: the body tips towards the void, forwards when it is
	# ahead and sideways when the foot that found nothing is to the side.
	forward_target += float(params.get("balance_lean_deg", 0.0))
	side_target += float(params.get("balance_lean_side_deg", 0.0))
	_lean_forward = lerpf(_lean_forward, forward_target, response)
	_lean_side = lerpf(_lean_side, side_target, response)

	var sway_target := clampf(-acceleration.x * 0.004, -config.pelvis_sway, config.pelvis_sway) * 0.6
	sway_target += clampf(angular * 0.012, -config.pelvis_sway, config.pelvis_sway) * 0.4
	_sway = lerpf(_sway, sway_target, 1.0 - exp(-delta * 6.0))

	var breathing := sin(_time * config.sway_frequency * 1.7) * 0.004 * (1.0 - speed_ratio)
	var bob_target := -config.pelvis_bob * speed_ratio + breathing
	_bob = lerpf(_bob, bob_target, 1.0 - exp(-delta * 5.0))

	var rotation := Quaternion(Vector3.RIGHT, deg_to_rad(_lean_forward * 0.35)) \
		* Quaternion(Vector3.BACK, deg_to_rad(-_lean_side * 0.45))
	if grounded and normal.y < 0.999:
		var slope := Quaternion(Vector3.UP, normal.normalized())
		rotation = Quaternion.IDENTITY.slerp(slope, config.slope_align * 0.35) * rotation
	var offset := Vector3(_sway, _bob, 0.0)
	return {
		"rotation": rotation,
		"offset": offset,
		"lean_forward_deg": _lean_forward,
		"lean_side_deg": _lean_side,
		"sway": _sway,
		"bob": _bob,
	}
