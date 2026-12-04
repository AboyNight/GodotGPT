class_name RotationSystem
extends RefCounted
## Yaw update with a turn rate limit and angular acceleration.
##
## The character turns toward the direction it travels. A limited angular
## acceleration is what makes a direction change read as weight shifting
## instead of a snap; the body still rotates fast enough for a sharp input.

const UP := Vector3.UP


static func desired_yaw(direction: Vector3) -> float:
	# The character mesh faces +Z, so a direction maps to yaw this way.
	return atan2(direction.x, direction.z)


static func update(
	yaw: float, target_yaw: float, angular_velocity: float, delta: float,
	config: LocomotionConfig, rate_scale := 1.0) -> Dictionary:
	var difference := wrapf(target_yaw - yaw, -PI, PI)
	var maximum := deg_to_rad(config.turn_rate_deg) * maxf(rate_scale, 0.05)
	var acceleration := deg_to_rad(config.turn_acceleration_deg)
	var wanted := clampf(difference / maxf(delta, 0.0001), -maximum, maximum)
	var angular := move_toward(angular_velocity, wanted, acceleration * delta)
	angular = clampf(angular, -maximum, maximum)
	var step := angular * delta
	if absf(step) > absf(difference) and signf(step) == signf(difference):
		step = difference
		angular = step / maxf(delta, 0.0001)
	return {
		"yaw": wrapf(yaw + step, -PI, PI),
		"angular_velocity": angular,
	}


## Rotates a vector by a yaw around the world up axis.
static func rotate(vector: Vector3, yaw: float) -> Vector3:
	return Basis(UP, yaw) * vector
