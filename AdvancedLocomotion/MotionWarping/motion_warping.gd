class_name MotionWarping
extends RefCounted
## Adapts a movement to the space and time the player actually asked for.
##
## Two warps are used:
##   * a yaw warp completes a turn in place over the length of the turn clip,
##     instead of letting the controller and the animation rotate separately
##     (which produces the classic double rotation and sliding feet),
##   * a landing time warp stretches or compresses the landing clip so a long
##     fall lands on the beat. The skeleton itself is never stretched: the
##     clip is played at another rate.

var _active := false
var _elapsed := 0.0
var _duration := 0.0
var _start_yaw := 0.0
var _target_yaw := 0.0
var _turn_sign := 1.0


func begin_yaw(from_yaw: float, to_yaw: float, duration: float) -> void:
	_start_yaw = from_yaw
	_target_yaw = to_yaw
	_duration = maxf(duration, 0.01)
	_elapsed = 0.0
	_turn_sign = signf(wrapf(to_yaw - from_yaw, -PI, PI))
	_active = true


func advance_yaw(delta: float) -> float:
	if not _active:
		return _target_yaw
	_elapsed = minf(_elapsed + delta, _duration)
	var progress := _elapsed / _duration
	var eased := progress * progress * (3.0 - 2.0 * progress)
	var yaw := lerp_angle(_start_yaw, _target_yaw, eased)
	if _elapsed >= _duration:
		_active = false
		yaw = _target_yaw
	return yaw


func is_active() -> bool:
	return _active


func progress() -> float:
	if _duration <= 0.0:
		return 1.0
	return clampf(_elapsed / _duration, 0.0, 1.0)


func turn_sign() -> float:
	return _turn_sign


func cancel() -> void:
	_active = false


## Playback rate for a landing: a longer fall plays the landing faster.
static func landing_rate(air_time: float, clip_length: float, config: LocomotionConfig) -> float:
	if clip_length <= 0.0001:
		return 1.0
	var wanted := clampf(air_time / clip_length, 0.75, 1.35)
	return clampf(wanted, config.stride_rate_min, config.stride_rate_max)
