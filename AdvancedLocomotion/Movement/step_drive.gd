class_name StepDrive
extends RefCounted
## The ground carries the body, not the stick.
##
## While the animation plays an idle (both feet down, no step), the body
## cannot be *propelled*: pressing a direction does not glide the character,
## the search has to pick a step first (the search from a standstill plans
## the path the keys ask for, see [LocomotionCharacter]). The ground can
## always *brake* the body at the deceleration rate, which is friction: a
## skid to a stop is physical, and it is how the body stops when the
## animation runs out of steps. Any other locomotion clip (walk, run,
## sprint) is a step: the body follows the keys, and the foot lock removes
## the residual skate. A jump, a turn in place or a climb owns its velocity
## and never reaches this.
##
## The clip is read after the animation advanced, so the movement of frame N
## follows the clip of frame N-1: the same one frame pipeline as the search.

## True while an idle clip plays: the body's propulsion is off.
var standing := false
## True when this frame's movement was a brake on a standing pose.
var blocked := false

var _config: LocomotionConfig


func configure(config: LocomotionConfig) -> void:
	_config = config


func reset() -> void:
	blocked = false


func update(database: MotionDatabase, animation: AnimationController) -> void:
	blocked = false
	if database == null or animation == null:
		return
	var clip := animation.current_clip()
	standing = clip >= 0 and clip < database.clip_categories.size() \
		and database.clip_categories[clip] == "idle"


## Limits a movement the body wants to make. [param previous] is the velocity
## before the acceleration system, [param wanted] the one it produced.
func apply(previous: Vector3, wanted: Vector3, delta: float) -> Vector3:
	if _config == null or not _config.step_drive_enabled or not standing:
		return wanted
	var before := Vector2(previous.x, previous.z).length()
	var after := Vector2(wanted.x, wanted.z).length()
	# The ground may only brake the body, at the rate friction allows: this
	# frame is a skid towards a stop, never a step.
	var allowed := maxf(before - maxf(_config.deceleration, _config.brake_deceleration) * delta, 0.0)
	if after <= allowed:
		return wanted
	blocked = true
	var direction := Vector2(wanted.x, wanted.z) / maxf(after, 0.0001)
	return Vector3(direction.x * allowed, wanted.y, direction.y * allowed)
