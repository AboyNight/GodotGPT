class_name AccelerationSystem
extends RefCounted
## Velocity integration with natural acceleration and deceleration.
##
## Planar speed is the only thing the animation cares about: gravity stays on
## the Y axis and is owned by the character body. Acceleration and deceleration
## are separate values so a stop feels as short as a start feels progressive.


static func update(
	current_velocity: Vector3, desired_velocity: Vector3, delta: float,
	config: LocomotionConfig, grounded: bool, reversing := false) -> Vector3:
	var planar := Vector3(current_velocity.x, 0.0, current_velocity.z)
	var target := Vector3(desired_velocity.x, 0.0, desired_velocity.z)
	var speeding_up := target.length_squared() >= planar.length_squared()
	var rate := config.acceleration if speeding_up else config.deceleration
	if reversing:
		# Turning the camera round while running used to keep the momentum:
		# the body slid a metre before the animation turned. A reversal now
		# stops on the spot and lets the facing rotation do the turn.
		rate = maxf(rate, config.brake_deceleration)
	if speeding_up and target.length() > config.run_speed:
		rate = config.sprint_acceleration
	if not grounded:
		rate *= config.air_control
	var next := planar.move_toward(target, rate * delta)
	return Vector3(next.x, current_velocity.y, next.z)


## Speed factor for slopes: uphills slow the character, downhills keep it.
static func slope_factor(floor_normal: Vector3, config: LocomotionConfig) -> float:
	var slope := clampf(floor_normal.normalized().y, 0.0, 1.0)
	if slope >= 0.9999:
		return 1.0
	return lerpf(1.0, config.slope_speed_penalty, 1.0 - slope)
