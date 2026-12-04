class_name SecondaryMotion
extends RefCounted
## Damped spring layer: anticipation, follow through, breathing and sway.
##
## The spring is driven by the character acceleration, so it naturally lags
## behind a start or a stop (anticipation on the way in, follow through on the
## way out). At rest it is driven by a slow sum of sines, which removes the
## "frozen statue" look of a static idle.

var _sway := Vector3.ZERO
var _velocity := Vector3.ZERO
var _time := 0.0
var _previous_acceleration := Vector3.ZERO
var _jerk := Vector3.ZERO


func reset() -> void:
	_sway = Vector3.ZERO
	_velocity = Vector3.ZERO
	_jerk = Vector3.ZERO
	_previous_acceleration = Vector3.ZERO


func update(delta: float, config: LocomotionConfig, params: Dictionary) -> Dictionary:
	var acceleration: Vector3 = params.get("acceleration_local", Vector3.ZERO)
	var speed: float = params.get("speed", 0.0)
	_time += delta
	if delta > 0.0001:
		_jerk = _jerk.lerp((acceleration - _previous_acceleration) / delta, 0.5)
	_previous_acceleration = acceleration
	# Anticipation: the layer starts moving before the body does.
	var target := Vector3(
		clampf(-acceleration.x * 0.004 + _jerk.x * 0.0015, -0.09, 0.09),
		clampf(_jerk.y * 0.001, -0.05, 0.05),
		clampf(acceleration.z * 0.0035, -0.08, 0.08))
	var stiffness := config.spring_stiffness
	var damping := config.spring_damping
	_velocity += (target - _sway) * stiffness * delta
	_velocity -= _velocity * damping * delta
	_sway += _velocity * delta
	_sway = _sway.limit_length(0.12)

	var idle := 1.0 - clampf(speed / maxf(config.run_speed, 0.1), 0.0, 1.0)
	var amplitude := config.idle_noise_amplitude * 0.02 * idle
	var noise_x := sin(_time * config.sway_frequency * 1.7) * 0.4 \
		+ sin(_time * 0.71 + 1.3) * 0.6
	var noise_y := cos(_time * config.sway_frequency * 1.3 + 0.4)
	var chest := Quaternion(Vector3.BACK, _sway.x * 3.0 + noise_x * amplitude) \
		* Quaternion(Vector3.UP, _sway.z * 2.0)
	var head := Quaternion(Vector3.BACK, -_sway.x * 4.5 - noise_x * amplitude * 1.4) \
		* Quaternion(Vector3.RIGHT, noise_y * amplitude)
	return {
		"chest": chest,
		"head": head,
		"sway": _sway,
	}
