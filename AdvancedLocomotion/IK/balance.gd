class_name Balance
extends RefCounted
## Losing balance at an edge.
##
## Two ways the body is no longer over its feet:
##   * one foot is down at step height over the void while the other carries
##     the body: the step found nothing, the body tips over that side and
##     falls. This is the "one foot in the void" case, and it is what happens
##     at the edge of a beam or a ledge when a foot steps past it.
##   * no foot has ground left at step height at all: the body is held by the
##     capsule rim only (the character walked off the edge of the world).
##
## A swing foot over a drop is not a loss: it is far above step height
## ([member LocomotionConfig.balance_void_lift]), whatever its animated contact
## says. A sprint's flight phase has no foot near the ground either (the body
## is flying, not standing on nothing).
##
## The body leans towards the void (a roll when it is to the side, a pitch when
## it is ahead), then commits: the push leaves the ledge and the regular AIR
## state falls and lands. A foot that finds the ground again cancels the
## stumble, so a step back from the edge is possible until the commit. The lean
## is held through the push and the fall, and only settles once the body stands
## again.

var _trouble := 0.0
var _commit := 0.0
var _lean := 0.0
var _lean_side := 0.0
var _push := Vector3.ZERO
var _losing := false


func reset() -> void:
	_trouble = 0.0
	_commit = 0.0
	_lean = 0.0
	_lean_side = 0.0
	_push = Vector3.ZERO
	_losing = false


## Returns a forward lean and a side lean (degrees, positive side leans towards
## the character's right) plus a push in m/s while the body leaves. [param yaw]
## is the body facing, [param body] the body origin the foot heights compare to.
func update(
	delta: float, config: LocomotionConfig, placement: FootPlacement,
	standing: bool, body: Vector3, yaw: float) -> Dictionary:
	if not config.balance_enabled:
		reset()
		return _result()
	if _commit > 0.0:
		_commit -= delta
		_losing = true
		# The lean is held through the push: relaxing it here read as the body
		# changing its mind on the way down.
		if not standing:
			# The body left the edge: from here the fall state owns it.
			_commit = 0.0
			_losing = false
			_push = Vector3.ZERO
		return _result()
	if not standing or placement == null:
		_trouble = 0.0
		_settle(delta, standing)
		return _result()

	var planted := 0
	var supported := 0
	var lost := Vector3.ZERO
	var lost_count := 0
	for side in 2:
		var foot: FootPlacement.Foot = placement.left if side == 0 else placement.right
		if foot.grounded:
			supported += 1
			planted += 1
			continue
		# A foot at step height with no ground under it stepped into the void;
		# a foot well above that is swinging over it, which is a normal step.
		# The height is read from the IK target, not the IK weight: a foot over
		# the void loses its weight at once (there is nothing to aim at).
		var height := foot.target_position.y - body.y
		if height <= config.balance_void_lift:
			lost_count += 1
			planted += 1
			var offset := foot.target_position - body
			offset.y = 0.0
			lost += offset
		elif foot.contact >= 0.5:
			planted += 1

	var step_into_void := lost_count > 0
	var unstable := planted > 0 and (supported == 0 or step_into_void)
	if not unstable:
		_trouble = maxf(_trouble - delta * 2.0, 0.0)
		_settle(delta, standing)
		return _result()

	_trouble += delta
	var forward := Vector3(sin(yaw), 0.0, cos(yaw))
	# The character's own right: +X when it faces +Z.
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var direction := forward
	if supported > 0 and lost.length() > 0.02:
		# The lean tips over the foot that found nothing (the step into the
		# void); the push follows it. With no support left at all the body
		# falls the way it faces: there is no foot to tip over.
		direction = lost.normalized()
	var progress := clampf(_trouble / maxf(config.balance_stumble_time, 0.01), 0.0, 1.0)
	var amount := config.balance_lean_deg * progress
	_lean = move_toward(_lean, direction.dot(forward) * amount, delta * 90.0)
	# PelvisMotion's side channel is positive towards the character's right.
	_lean_side = move_toward(_lean_side, direction.dot(right) * amount, delta * 90.0)
	if _trouble >= config.balance_stumble_time:
		# Committed: the push lasts long enough for the body to leave its
		# support, the AIR state takes over the frame after.
		_commit = config.balance_push_time
		_push = direction * config.balance_push_speed
		_losing = true
	return _result()


## Decays the lean towards the upright pose. A body that is not standing keeps
## its tip: relaxing it there read as the body changing its mind while it falls.
## A body that is standing again settles it (the foot found the ground back, the
## landing is over).
func _settle(delta: float, standing: bool) -> void:
	_losing = false
	_push = Vector3.ZERO
	if standing:
		_lean = move_toward(_lean, 0.0, delta * 60.0)
		_lean_side = move_toward(_lean_side, 0.0, delta * 60.0)


func _result() -> Dictionary:
	return {
		"losing": _losing,
		"lean_deg": _lean,
		"lean_side_deg": _lean_side,
		"push": _push,
	}
