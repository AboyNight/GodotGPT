class_name PoseInertialization
extends RefCounted
## Smart animation fusion between two clips (inertialization).
##
## A classic cross fade plays two clips that both keep advancing and mixes
## them, so the body ends up in a pose neither clip authored: a foot can hang
## halfway between two strides and the character appears to float or glide.
## Inertialization keeps a single clip playing and carries the pose that was
## displayed before the switch as a decaying local offset:
##
##     displayed(frame N) = clip(frame N) * offset(N)
##     offset(N)         = offset(N - 1) decayed towards identity
##
## The offset lives in the bone local space, which is exactly where a skeleton
## pose is edited, so it composes with the procedural layer, with the special
## track and with the foot IK. Per bone weights let the caller keep the legs on
## the new clip ([member LocomotionConfig.fusion_leg_weight]) while the upper
## body is carried: a carried leg keeps a stride the body is no longer in, the
## foot ends up far from the hips and the pelvis has to drop to keep it
## grounded. The hips position is never carried either, for the same reason:
## it holds the old clip's height and the feet of the new clip are measured
## against the body. The hips rotation still fuses normally.

var _offsets := PackedFloat32Array()
## Per bone multiplier on the captured offset (1 = full fusion).
var _weights := PackedFloat32Array()
var _age := 0.0
var _duration := 0.3
var _rate := 10.0
var _active := false


func configure(
	bone_count: int, weights: PackedFloat32Array, duration: float, rate: float) -> void:
	_offsets.resize(maxi(bone_count, 0) * 4)
	_weights.resize(maxi(bone_count, 0))
	for i in _weights.size():
		_weights[i] = clampf(weights[i], 0.0, 1.0) if i < weights.size() else 1.0
	_duration = maxf(duration, 0.02)
	_rate = maxf(rate, 0.1)
	clear()


func clear() -> void:
	_offsets.fill(0.0)
	_age = 0.0
	_active = false


func is_active() -> bool:
	return _active


## 1 right after a switch, 0 when the offset is fully decayed.
func strength() -> float:
	if not _active or _duration <= 0.0:
		return 0.0
	return clampf(1.0 - _age / _duration, 0.0, 1.0)


## Captures the delta between the displayed pose and the new base pose, so the
## pose written this frame is continuous with the pose written last frame.
func capture(
	base_rotations: PackedFloat32Array, displayed_rotations: PackedFloat32Array) -> void:
	var count := mini(_offsets.size() / 4,
		mini(base_rotations.size(), displayed_rotations.size()) / 4)
	if count <= 0:
		return
	for bone in count:
		var base := bone * 4
		var weight := _weights[bone]
		if weight <= 0.0001:
			_offsets[base] = 0.0
			_offsets[base + 1] = 0.0
			_offsets[base + 2] = 0.0
			_offsets[base + 3] = 1.0
			continue
		var to_base := Quaternion(
			base_rotations[base], base_rotations[base + 1],
			base_rotations[base + 2], base_rotations[base + 3]).normalized()
		var displayed := Quaternion(
			displayed_rotations[base], displayed_rotations[base + 1],
			displayed_rotations[base + 2], displayed_rotations[base + 3]).normalized()
		var offset := to_base.inverse() * displayed
		if weight < 0.9999:
			offset = Quaternion.IDENTITY.slerp(offset, weight)
		_offsets[base] = offset.x
		_offsets[base + 1] = offset.y
		_offsets[base + 2] = offset.z
		_offsets[base + 3] = offset.w
	_age = 0.0
	_active = true


## Writes the fused pose: the freshly sampled clip plus the decaying offset.
func apply(
	base_rotations: PackedFloat32Array, delta: float,
	out_rotations: PackedFloat32Array) -> void:
	var count := base_rotations.size() / 4
	out_rotations.resize(base_rotations.size())
	if not _active:
		for i in base_rotations.size():
			out_rotations[i] = base_rotations[i]
		return
	_age += delta
	var decay := 1.0 - exp(-delta * _rate)
	var settled := true
	for bone in count:
		var base := bone * 4
		var rotation := Quaternion(
			base_rotations[base], base_rotations[base + 1],
			base_rotations[base + 2], base_rotations[base + 3])
		var offset := Quaternion(
			_offsets[base], _offsets[base + 1], _offsets[base + 2], _offsets[base + 3])
		# A settled offset is bit exact: the fused pose is then the clip pose.
		if absf(offset.x) + absf(offset.y) + absf(offset.z) + absf(1.0 - absf(offset.w)) > 0.0005:
			settled = false
			offset = offset.slerp(Quaternion.IDENTITY, decay)
			_offsets[base] = offset.x
			_offsets[base + 1] = offset.y
			_offsets[base + 2] = offset.z
			_offsets[base + 3] = offset.w
			rotation = (rotation * offset).normalized()
		out_rotations[base] = rotation.x
		out_rotations[base + 1] = rotation.y
		out_rotations[base + 2] = rotation.z
		out_rotations[base + 3] = rotation.w
	if _age >= _duration or settled:
		clear()
