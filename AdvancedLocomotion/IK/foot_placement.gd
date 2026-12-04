class_name FootPlacement
extends RefCounted
## Finds where each foot should land.
##
## Every frame each foot is measured first (terrain under the ankle and the
## toe, target on the ground normal), then both feet are applied. Measuring
## before applying keeps the decisions of a frame based on the same pose.
##
## The animated ankle is projected onto the ground under it, with the slope
## normal, so a ramp or a stair step is respected. Nothing else moves the
## foot: a planted foot stays where the animation puts it. Pinning it (an
## earlier version kept a "lock" on the planted position) dragged the leg
## off the body as soon as the playback rate was warped and popped the foot
## back by up to 22 cm when the lock broke.

class Foot:
	extends RefCounted
	var target_position := Vector3.ZERO
	var target_normal := Vector3.UP
	var ground_position := Vector3.ZERO
	var weight := 0.0
	var contact := 0.0
	var grounded := false
	## Height of the animated ankle above its target before the IK solves.
	## Below a centimetre the foot is genuinely on the ground; the IK weight
	## alone is not a contact test.
	var lift := 0.0
	## World anchor of a planted foot. The animation determines the stride;
	## the anchor only removes the residual skate of a contact the animation
	## already calls planted. Bounded (foot_lock_max) and released smoothly so
	## it can never drag a leg across the ground the way an unbounded lock did.
	var lock_anchor := Vector3.ZERO
	var lock_offset := Vector3.ZERO
	var lock_active := false
	## Set when the anchor had to be dropped mid-step: the foot finishes the
	## step without a lock instead of grabbing a new anchor (which would snap).
	var lock_released := false
	## Time the animated ankle has been farther from the anchor than the cap.
	## The anchor holds through a short excess (a clip switch puts the foot a
	## few centimetres off) instead of releasing on the first frame.
	var lock_over := 0.0


## Measurements of one foot for the current frame, reused every frame.
class Sample:
	extends RefCounted
	var grounded := false
	var contact := 0.0
	var ankle := Vector3.ZERO
	var ground_position := Vector3.ZERO
	var target_position := Vector3.ZERO
	var target_normal := Vector3.UP
	var lift := 0.0


var left := Foot.new()
var right := Foot.new()

var _ground := GroundDetection.new()
var _pose := SkeletonPoseUtil.new()
var _skeleton: Skeleton3D
var _feet := PackedInt32Array([-1, -1])
var _toes := PackedInt32Array([-1, -1])
var _ankle_height := 0.128
var _left_sample := Sample.new()
var _right_sample := Sample.new()
var _ready := false


func configure(
	skeleton: Skeleton3D, rig: LocomotionRigProfile, space: PhysicsDirectSpaceState3D, body: RID) -> bool:
	_skeleton = skeleton
	_pose.setup(skeleton)
	_ground.setup(space, body)
	_feet[0] = skeleton.find_bone(rig.model_bone(rig.left_foot_bone))
	_feet[1] = skeleton.find_bone(rig.model_bone(rig.right_foot_bone))
	_toes[0] = skeleton.find_bone(rig.model_bone(rig.left_toe_bone))
	_toes[1] = skeleton.find_bone(rig.model_bone(rig.right_toe_bone))
	if _feet[0] < 0 or _feet[1] < 0:
		push_error("[FootPlacement] foot bones were not found")
		return false
	# Ankle height above the sole in the rest pose: the IK target keeps it.
	_ankle_height = maxf(skeleton.get_bone_global_rest(_feet[0]).origin.y, 0.02)
	_ready = true
	return true


func is_ready() -> bool:
	return _ready


## The direct space state is only guaranteed during a physics step.
func update_space(space: PhysicsDirectSpaceState3D) -> void:
	_ground.set_space(space)


## Drops both feet's state and world anchors. A teleported or respawned body
## has no anchor that means anything any more: keeping it would drag the feet
## towards the old place and read as a loss of ground where there is none.
func reset() -> void:
	for foot in [left, right]:
		foot.lock_active = false
		foot.lock_released = false
		foot.lock_over = 0.0
		foot.lock_offset = Vector3.ZERO
		foot.weight = 0.0
		foot.contact = 0.0
		foot.grounded = false
		foot.lift = 1.0


func update(delta: float, config: LocomotionConfig, contacts: Vector2, allow_lock := true) -> void:
	if not _ready:
		return
	var globals := _pose.update()
	var to_world := _skeleton.global_transform
	_measure(_left_sample, 0, config, contacts.x, to_world, globals)
	_measure(_right_sample, 1, config, contacts.y, to_world, globals)
	_apply(left, _left_sample, delta, config, allow_lock)
	_apply(right, _right_sample, delta, config, allow_lock)


func _measure(
	sample: Sample, side: int, config: LocomotionConfig, contact: float,
	to_world: Transform3D, globals: Array[Transform3D]) -> void:
	sample.contact = contact
	var index := _feet[side]
	var ankle := to_world * globals[index].origin
	sample.ankle = ankle
	var probe := _ground.probe(ankle, config.foot_ray_up, config.foot_ray_down)
	sample.grounded = bool(probe["hit"])
	if not sample.grounded:
		sample.target_position = ankle
		sample.target_normal = Vector3.UP
		sample.lift = 0.0
		return
	var ground_position: Vector3 = probe["position"]
	var normal: Vector3 = probe["normal"]
	var toe_index := _toes[side]
	if toe_index >= 0:
		var toe := to_world * globals[toe_index].origin
		var toe_probe := _ground.probe(toe, config.foot_ray_up * 0.5, config.foot_ray_down)
		# Take the highest ground under the foot: the toe is allowed to hang
		# over a stair edge, and the foot must not sink into the step it
		# stands on. Only the height is borrowed: taking the toe probe's whole
		# position moved the target to the ground under the toe, a hand's width
		# in front of the ankle, and the IK dragged the foot there for a frame.
		if bool(toe_probe["hit"]) and toe_probe["position"].y > ground_position.y:
			ground_position.y = toe_probe["position"].y
	sample.ground_position = ground_position
	sample.target_position = ground_position + normal * _ankle_height
	sample.target_normal = normal
	sample.lift = ankle.y - sample.target_position.y


func _apply(
	foot: Foot, sample: Sample, delta: float, config: LocomotionConfig, allow_lock: bool) -> void:
	foot.contact = sample.contact
	foot.grounded = sample.grounded
	foot.lift = sample.lift if sample.grounded else 1.0
	# A foot the animation calls planted should not move in the world. The
	# correction is horizontal only, capped, and fades out instead of breaking.
	# A pivoting body is left alone: holding an ankle through a turn twists
	# the leg and the release then reads as a slide.
	var planted := allow_lock and config.foot_lock_enabled and sample.grounded \
		and sample.lift <= config.foot_lock_lift and sample.contact >= config.foot_lock_contact
	if planted and foot.lock_active:
		var wanted := foot.lock_anchor - sample.ankle
		wanted.y = 0.0
		if wanted.length() > config.foot_lock_max:
			foot.lock_over += delta
			if foot.lock_over > config.foot_lock_grace:
				foot.lock_active = false
				foot.lock_released = true
			else:
				wanted = wanted.normalized() * config.foot_lock_max
		else:
			foot.lock_over = 0.0
		if foot.lock_active:
			# A clip switch can move the animated ankle by several centimetres
			# in one frame. Catching that jump immediately is what keeps the
			# planted foot still; a slow catch-up would show the pop instead.
			if wanted.distance_to(foot.lock_offset) > 0.04:
				foot.lock_offset = wanted
			else:
				foot.lock_offset = foot.lock_offset.lerp(
					wanted, 1.0 - exp(-delta * config.foot_lock_response))
	if planted and not foot.lock_active and not foot.lock_released:
		foot.lock_active = true
		foot.lock_anchor = sample.ankle
		foot.lock_offset = Vector3.ZERO
		foot.lock_over = 0.0
	if not planted:
		foot.lock_active = false
		foot.lock_released = false
		foot.lock_over = 0.0
	if not foot.lock_active:
		foot.lock_offset = foot.lock_offset.lerp(
			Vector3.ZERO, 1.0 - exp(-delta * config.foot_lock_release))
	if not sample.grounded:
		foot.weight = move_toward(foot.weight, 0.0, delta * 8.0)
		foot.target_position = sample.ankle + foot.lock_offset
		return
	foot.ground_position = sample.ground_position
	var target := sample.target_position
	var normal := sample.target_normal
	var plant := 1.0
	# A foot the animation lifts is in the air even when its baked contact
	# region still counts as touching: never drag it to the ground. This is
	# also what keeps a foot from being pulled down a stair edge, where the
	# ground under it is one step lower than the step the body stands on.
	if sample.lift > 0.02:
		plant = clampf(1.0 - sample.lift / config.foot_lift_range, 0.0, 1.0)
	var effective := sample.contact * plant
	foot.target_position = target + foot.lock_offset
	foot.target_normal = normal
	if plant <= 0.05:
		# The animation has lifted the foot: it is in flight, no IK at all.
		foot.weight = 0.0
	else:
		var wanted := clampf(effective * 1.5, 0.0, 1.0)
		var rate := 7.0 if wanted > foot.weight else 22.0
		foot.weight = move_toward(foot.weight, wanted, delta * rate)
