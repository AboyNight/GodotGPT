class_name AnimationBlender
extends RefCounted
## Pose extraction and blending math for the baked animation database.
##
## A pose is a flat rotation array (x, y, z, w per animated bone) plus the
## hips local position. The blender never touches a Skeleton3D: the animation
## controller owns the skeleton and asks for blended poses, which keeps the
## math testable and the write to the skeleton in one place.


## Removes a clip travel yaw from a rotation (the clip body faces another
## direction than the character, playback keeps the character facing).
static func deyaw_rotation(rotation: Quaternion, yaw: float) -> Quaternion:
	return Quaternion(Vector3.UP, -yaw) * rotation


static func deyaw_point(point: Vector3, yaw: float) -> Vector3:
	return Basis(Vector3.UP, -yaw) * point


## Samples the interpolated rotations of a clip at a playback time.
static func sample_rotations(
	database: MotionDatabase, clip: int, time: float, out_rotations: PackedFloat32Array, hips_bone: int) -> void:
	if clip < 0 or clip >= database.clip_count():
		return
	var count := database.clip_frame_count[clip]
	if count <= 0:
		return
	var loop := database.clip_loops[clip] != 0
	var position := database.local_frame_position(clip, time)
	var first := clampi(int(floor(position)), 0, count - 1)
	var blend := clampf(position - float(first), 0.0, 1.0)
	var second := first + 1
	if second >= count:
		second = 0 if loop else count - 1
	var start := database.clip_start[clip]
	var base_a := (start + first) * database.anim_bone_count
	var base_b := (start + second) * database.anim_bone_count
	var yaw := database.clip_base_yaw[clip]
	for bone in database.anim_bone_count:
		var a := (base_a + bone) * 4
		var b := (base_b + bone) * 4
		var rotation := Quaternion(
			database.rotations[a], database.rotations[a + 1],
			database.rotations[a + 2], database.rotations[a + 3])
		if blend > 0.0001:
			var other := Quaternion(
				database.rotations[b], database.rotations[b + 1],
				database.rotations[b + 2], database.rotations[b + 3])
			rotation = rotation.slerp(other, blend)
		if bone == hips_bone:
			rotation = deyaw_rotation(rotation, yaw)
		var out := bone * 4
		out_rotations[out] = rotation.x
		out_rotations[out + 1] = rotation.y
		out_rotations[out + 2] = rotation.z
		out_rotations[out + 3] = rotation.w


## Interpolated hips local position of a clip, de-yawed by the clip travel.
##
## The database stores the hips as a deviation from the clip rest pose, so the
## result is the rest position of the character plus that deviation: a clip
## authored on another rig keeps its bob and sway, never its absolute height.
## The forward slide of an in-place clip is removed (the character body already
## travels at the matched speed) and the remaining lateral/vertical shift is
## de-yawed, so the playback frame matches the baked feature frame.
static func sample_hips(
	database: MotionDatabase, clip: int, time: float, hips_rest: Vector3) -> Vector3:
	if clip < 0 or clip >= database.clip_count():
		return hips_rest
	var count := database.clip_frame_count[clip]
	if count <= 0:
		return Vector3.ZERO
	var loop := database.clip_loops[clip] != 0
	var position := database.local_frame_position(clip, time)
	var first := clampi(int(floor(position)), 0, count - 1)
	var blend := clampf(position - float(first), 0.0, 1.0)
	var second := first + 1
	if second >= count:
		second = 0 if loop else count - 1
	var start := database.clip_start[clip]
	var deviation: Vector3 = (database.hips_positions[start + first] as Vector3).lerp(
		database.hips_positions[start + second], blend)
	var yaw := database.clip_base_yaw[clip]
	var travel := Vector3(sin(yaw), 0.0, cos(yaw))
	deviation -= travel * deviation.dot(travel)
	# Only the bob around the rest pose is portable: a clip authored on a
	# taller character also carries its own absolute hip height, and applying
	# all of it crouched the shorter model by the height difference (a walk
	# played with the pelvis 16 cm low pulled the feet off the ground).
	deviation.y = clampf(deviation.y, -0.09, 0.09)
	return hips_rest + deyaw_point(deviation, yaw)


## Blends two flat rotation poses. When weights are 0 or 1 the result is the
## untouched source, which keeps a settled pose bit exact.
static func blend_rotations(
	from: PackedFloat32Array, to: PackedFloat32Array, weight: float, out: PackedFloat32Array) -> void:
	var count := from.size()
	out.resize(count)
	if weight <= 0.0001:
		for i in count:
			out[i] = from[i]
		return
	if weight >= 0.9999:
		for i in count:
			out[i] = to[i]
		return
	for bone in count / 4:
		var base := bone * 4
		var a := Quaternion(from[base], from[base + 1], from[base + 2], from[base + 3])
		var b := Quaternion(to[base], to[base + 1], to[base + 2], to[base + 3])
		var rotation := a.slerp(b, weight)
		out[base] = rotation.x
		out[base + 1] = rotation.y
		out[base + 2] = rotation.z
		out[base + 3] = rotation.w


## Smoothstep easing, so a blend starts and ends with no velocity jump.
static func ease(weight: float) -> float:
	var t := clampf(weight, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
