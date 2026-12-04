class_name TrajectoryPredictor
extends RefCounted
## Predicts the path the player wants to take.
##
## The trajectory is what makes the matching anticipate: a direction change,
## a stop or a sprint starts in this list of future points a few tenths of a
## second before the body actually gets there. It blends the measured velocity
## toward the requested velocity over a short ramp, so the prediction never
## jumps when a key is pressed or released.

const RAMP := 0.35


static func predict(
	origin: Vector3, current_velocity: Vector3, desired_velocity: Vector3, samples: int, interval: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	samples = maxi(samples, 1)
	points.resize(samples)
	var position := origin
	var horizontal := Vector3(current_velocity.x, 0.0, current_velocity.z)
	var wanted := Vector3(desired_velocity.x, 0.0, desired_velocity.z)
	for i in samples:
		var time := float(i + 1) * interval
		var blend := clampf(time / RAMP, 0.0, 1.0)
		var velocity := horizontal.lerp(wanted, blend)
		position += velocity * interval
		points[i] = position
	return points


## Yaw the character is heading towards, used by the turn in place rules.
static func predicted_yaw(
	current_yaw: float, angular_velocity: float, target_yaw: float, samples: int, interval: float) -> Array[float]:
	var yaws: Array[float] = []
	var time := 0.0
	for i in samples:
		time += interval
		var blend := clampf(time / RAMP, 0.0, 1.0)
		var yaw := wrapf(current_yaw + angular_velocity * interval * float(i + 1), -PI, PI)
		yaws.append(lerp_angle(yaw, target_yaw, blend))
	return yaws
