class_name MotionDatabaseBaker
extends RefCounted
## Builds the motion matching database from the existing animation clips.
##
## Nothing here creates or edits a clip: every clip is loaded, sampled frame by
## frame, and turned into features. Two kinds of clips are used together:
##
##   * the in-place clips give the pose (bone rotations, contacts, phase),
##   * their [RM] counterpart gives the future trajectory and the natural speed
##     of the movement, which is what the [MotionWarping] stride layer needs.
##
## The pose features are expressed in the clip "travel frame": the body yaw of
## the clip is removed so a forward clip, a left clip and a 45 degree clip can
## all be compared with the same target. That removal is not applied to the
## playback pose: the animation controller removes it per clip while playing,
## which keeps the hips sway of the original clip.

const CONTACT_HEIGHT := 0.055
const LOOP_POSITION_TOLERANCE := 0.02
const LOOP_ROTATION_TOLERANCE := 0.07


static func bake(config: LocomotionConfig, verbose := true) -> MotionDatabase:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		push_error("[MotionDatabaseBaker] a SceneTree is required")
		return null
	var started := Time.get_ticks_msec()
	var rig := config.rig()

	# --- Reference skeleton (the character the clips are played on).
	var model_instance := _instantiate(config.model_scene)
	if model_instance == null:
		push_error("[MotionDatabaseBaker] cannot load %s" % config.model_scene)
		return null
	var model_skeleton := _find_node(model_instance, "Skeleton3D") as Skeleton3D
	if model_skeleton == null:
		_free_instance(model_instance)
		push_error("[MotionDatabaseBaker] %s has no Skeleton3D" % config.model_scene)
		return null
	var model_bones := PackedStringArray()
	var model_index := {}
	var model_rest_rot: Array[Quaternion] = []
	var model_rest_pos := PackedVector3Array()
	var model_parents := PackedInt32Array()
	for i in model_skeleton.get_bone_count():
		var bone_name := model_skeleton.get_bone_name(i)
		model_bones.append(bone_name)
		model_index[bone_name] = i
		model_rest_rot.append(model_skeleton.get_bone_pose_rotation(i))
		model_rest_pos.append(model_skeleton.get_bone_pose_position(i))
		model_parents.append(model_skeleton.get_bone_parent(i))
	var model_rest_global_rot: Array[Quaternion] = []
	model_rest_global_rot.resize(model_bones.size())
	for i in model_bones.size():
		var parent := model_parents[i]
		var parent_rest: Quaternion = Quaternion.IDENTITY if parent < 0 else model_rest_global_rot[parent]
		model_rest_global_rot[i] = (parent_rest * model_rest_rot[i]).normalized()
	var hips_model := model_skeleton.find_bone(rig.model_bone(rig.hips_bone))
	if hips_model < 0:
		_free_instance(model_instance)
		push_error("[MotionDatabaseBaker] hips bone not found on the model skeleton")
		return null
	var rest_hips_origin := model_skeleton.get_bone_global_rest(hips_model).origin
	_free_instance(model_instance)

	# --- Feature columns.
	var feature_bones := rig.feature_bones
	var feature_model := PackedInt32Array()
	feature_model.resize(feature_bones.size())
	for i in feature_bones.size():
		var idx: int = model_index.get(rig.model_bone(feature_bones[i]), -1)
		if idx < 0:
			push_error("[MotionDatabaseBaker] feature bone %s is missing from the model" % feature_bones[i])
			return null
		feature_model[i] = idx

	# --- Playback columns: model bone -> humanoid name, for clip resolution.
	var model_to_humanoid := {}
	for humanoid in rig.resolved_map():
		model_to_humanoid[rig.model_bone(String(humanoid))] = String(humanoid)

	var db := MotionDatabase.new()
	db.bake_fps = config.bake_fps
	db.traj_count = maxi(2, int(config.trajectory_samples))
	db.traj_interval = maxf(0.02, config.trajectory_interval)
	db.bone_names = feature_bones
	db.bone_count = feature_bones.size()
	db.anim_bones = model_bones
	db.anim_bone_count = model_bones.size()
	db.rig_signature = _signature(model_bones)

	var clip_paths := _collect_clip_files(config.clip_roots)
	if clip_paths.is_empty():
		push_error("[MotionDatabaseBaker] no clip found under %s" % str(config.clip_roots))
		return null
	if verbose:
		print("[MotionDatabaseBaker] %d clips, %d feature bones, %d animated bones" % [
			clip_paths.size(), db.bone_count, db.anim_bone_count,
		])

	var index := 0
	for path in clip_paths:
		index += 1
		var sampled := _sample_clip(path, config.bake_fps)
		if not bool(sampled.get("ok", false)):
			push_warning("[MotionDatabaseBaker] skipped %s" % path)
			continue
		var rm: Dictionary = {}
		var rm_path := _rm_counterpart(path)
		if rm_path != "":
			rm = _sample_root_motion(rm_path, config.bake_fps)
		var frame_count: int = sampled["frame_count"]
		if frame_count < 2:
			continue
		var clip_bones: PackedStringArray = sampled["bone_names"]
		var clip_bone_count: int = sampled["bone_count"]
		var parents: PackedInt32Array = sampled["parents"]
		var globals: Array = sampled["globals"]
		var local_rot: PackedFloat32Array = sampled["local_rot"]
		var local_pos: PackedVector3Array = sampled["local_pos"]
		var rest_pos: PackedVector3Array = sampled["rest_pos"]
		var rest_rot: Array[Quaternion] = sampled["rest_rot"]
		var loop := bool(sampled["loop"])
		var model_clip_index := PackedInt32Array()
		model_clip_index.resize(model_bones.size())
		for m in model_bones.size():
			model_clip_index[m] = _resolve_clip_bone(m, model_bones, model_to_humanoid, clip_bones)
		var hips_clip := model_clip_index[hips_model]
		if hips_clip < 0:
			push_warning("[MotionDatabaseBaker] no hips in %s" % path)
			continue
		var hips_rest_clip: Vector3 = rest_pos[hips_clip]
		var left_toe_clip := model_clip_index[model_index.get(rig.model_bone(rig.left_toe_bone), -1)]
		var right_toe_clip := model_clip_index[model_index.get(rig.model_bone(rig.right_toe_bone), -1)]

		# --- Travel frame: from the root motion clip when available.
		var base_yaw := 0.0
		var natural_speed := 0.0
		var has_rm := bool(rm.get("ok", false))
		var rm_travel: Vector3 = rm.get("travel", Vector3.ZERO)
		var rm_speed: float = rm.get("speed", 0.0)
		var body_yaw := _mean_hips_yaw(globals, frame_count, clip_bone_count, parents, hips_clip)
		var profile := ClipLibrary.profile(path) if ClipLibrary.is_pack_clip(path) else {}
		# The pack's continuous locomotion is authored on a taller body: its
		# stride is longer than this model's legs, the foot IK had to drop the
		# pelvis 10 cm to reach it, and the matching never selects it. Baking it
		# shipped 1.2 MB of clips nothing could play.
		if String(profile.get("category", "")).ends_with("_pack"):
			push_warning("[bake] %s: loco du pack ignorée (rétargetée pour un autre gabarit)" % path)
			continue
		if has_rm and Vector2(rm_travel.x, rm_travel.z).length() > 0.15:
			base_yaw = rm["travel_yaw"]
			natural_speed = rm_speed
			# The controller always turns the body towards the travel and the
			# playback de-yaws the hips by base_yaw. A backpedal clip travels one
			# way and faces the other, so it would read as running backwards while
			# moving forward (limbs of a backpedal, body facing the wrong way).
			if absf(wrapf(body_yaw - base_yaw, -PI, PI)) > deg_to_rad(120.0):
				push_warning("[MotionDatabaseBaker] skipped %s: it faces the opposite way of its travel" % path)
				continue
		elif not profile.is_empty():
			# An in place clip packs no root motion: without a travel direction
			# a strafe clip is chosen for a forward input and the character is
			# seen walking backwards. The profile gives its direction and speed.
			base_yaw = deg_to_rad(float(profile.get("direction_deg", 0.0)))
			natural_speed = float(profile.get("speed", 0.0))
		else:
			base_yaw = body_yaw
			natural_speed = rm_speed

		var to_yaw := Basis(Vector3.UP, -base_yaw)
		# A clip authored on another rig is authored at its own scale: its hip
		# relative positions are divided by the hips height ratio, so the pose
		# features are the ones the model would produce.
		var feature_scale := 1.0
		if rest_hips_origin.y > 0.1 and hips_rest_clip.y > 0.1:
			feature_scale = clampf(rest_hips_origin.y / hips_rest_clip.y, 0.6, 1.6)
		# --- Feature positions, hips offsets.
		var frame_bone := frame_count * db.bone_count
		var positions := PackedVector3Array()
		positions.resize(frame_bone)
		var hips_offsets := PackedVector3Array()
		hips_offsets.resize(frame_count)
		for f in frame_count:
			var hips_origin: Vector3 = (globals[f * clip_bone_count + hips_clip] as Transform3D).origin
			var row := f * db.bone_count
			for b in db.bone_count:
				var p: Vector3 = (globals[f * clip_bone_count + feature_model[b]] as Transform3D).origin
				positions[row + b] = to_yaw * (p - hips_origin) / feature_scale
			hips_offsets[f] = to_yaw * (hips_origin - rest_hips_origin) / feature_scale

		# --- Feature velocities (central difference, loop aware).
		var velocities := _velocities(positions, frame_count, db.bone_count, 1.0 / config.bake_fps, loop)
		var hip_velocity := _vector_velocities(hips_offsets, frame_count, 1.0 / config.bake_fps, loop)

		# --- Foot contacts, cycle phase.
		var contacts := PackedFloat32Array()
		contacts.resize(frame_count * 2)
		var toe_min := Vector2(INF, INF)
		for f in frame_count:
			for side in 2:
				var clip_idx := left_toe_clip if side == 0 else right_toe_clip
				if clip_idx >= 0:
					var y: float = (globals[f * clip_bone_count + clip_idx] as Transform3D).origin.y
					toe_min[side] = minf(toe_min[side], y)
		for f in frame_count:
			for side in 2:
				var clip_idx := left_toe_clip if side == 0 else right_toe_clip
				var contact := 1.0
				if clip_idx >= 0:
					var y: float = (globals[f * clip_bone_count + clip_idx] as Transform3D).origin.y
					contact = clampf(1.0 - (y - toe_min[side]) / CONTACT_HEIGHT, 0.0, 1.0)
				contacts[f * 2 + side] = contact
		var phase_array := _compute_phases(contacts, frame_count, loop)

		# --- Future trajectory from the root motion counterpart.
		var trajectory := PackedVector3Array()
		trajectory.resize(frame_count * db.traj_count)
		if has_rm:
			_fill_trajectory(trajectory, frame_count, db.traj_count, db.traj_interval, to_yaw, rm, loop)
		else:
			_fill_trajectory_in_place(trajectory, frame_count, db.traj_count, db.traj_interval, natural_speed)

		# --- Playback pose: the clip is retargeted in skeleton space. A pose
		# is the global rotation relative to the global rest, so that delta is
		# applied to the model's own global rest. A local-space rest offset
		# cannot do this: the bones' rolls differ by 90° between the rigs, so
		# the swing axis would be wrong (a sprint raised both arms sideways).
		var clip_rest_global: Array[Quaternion] = []
		clip_rest_global.resize(clip_bone_count)
		for b in clip_bone_count:
			var parent := parents[b]
			var parent_rest: Quaternion = Quaternion.IDENTITY if parent < 0 else clip_rest_global[parent]
			clip_rest_global[b] = (parent_rest * rest_rot[b]).normalized()

		var playback_rots := PackedFloat32Array()
		playback_rots.resize(frame_count * db.anim_bone_count * 4)
		var playback_hips := PackedVector3Array()
		playback_hips.resize(frame_count)
		var pose_global: Array[Quaternion] = []
		pose_global.resize(model_bones.size())
		for f in frame_count:
			for m in model_bones.size():
				var parent := model_parents[m]
				var parent_pose: Quaternion = Quaternion.IDENTITY if parent < 0 else pose_global[parent]
				var clip_idx := model_clip_index[m]
				var q: Quaternion = model_rest_rot[m]
				var global_pose: Quaternion = (parent_pose * q).normalized()
				if clip_idx >= 0:
					var clip_global := (globals[f * clip_bone_count + clip_idx] as Transform3D) \
						.basis.get_rotation_quaternion()
					var delta := clip_global * clip_rest_global[clip_idx].inverse()
					var desired: Quaternion = (delta * model_rest_global_rot[m]).normalized()
					q = (parent_pose.inverse() * desired).normalized()
					global_pose = desired
				pose_global[m] = global_pose
				var out_base := (f * db.anim_bone_count + m) * 4
				playback_rots[out_base] = q.x
				playback_rots[out_base + 1] = q.y
				playback_rots[out_base + 2] = q.z
				playback_rots[out_base + 3] = q.w
			playback_hips[f] = (local_pos[f * clip_bone_count + hips_clip] - hips_rest_clip) / feature_scale

		var category := String(profile.get("category", "misc")) if not profile.is_empty() else _category(path)
		var role := String(profile.get("role", ""))
		var clip_name := path.get_file().get_basename()
		var pose_range: float = sampled.get("range", 0.0)
		if category in ["walk", "run", "sprint"] and pose_range < 0.02:
			push_warning("[MotionDatabaseBaker] %s has an almost static pose, seek may not have applied" % clip_name)
		db.add_clip({
			"name": clip_name,
			"path": path,
			"frames": frame_count,
			"length": sampled["length"],
			"base_yaw": base_yaw,
			"natural_speed": natural_speed,
			"loop": loop,
			"category": category,
			"role": role,
		})
		db.pose_positions.append_array(positions)
		db.pose_velocities.append_array(velocities)
		db.hip_offsets.append_array(hips_offsets)
		db.traj_positions.append_array(trajectory)
		db.foot_contacts.append_array(contacts)
		db.phases.append_array(phase_array)
		db.rotations.append_array(playback_rots)
		db.hips_positions.append_array(playback_hips)
		db.total_frames += frame_count

		if verbose and index % 10 == 0:
			print("[MotionDatabaseBaker] %d/%d clips ..." % [index, clip_paths.size()])

	if db.total_frames == 0:
		push_error("[MotionDatabaseBaker] the bake produced no frame")
		return null
	if verbose:
		print("[MotionDatabaseBaker] %s in %.1fs" % [db.describe(), (Time.get_ticks_msec() - started) / 1000.0])
		var categories := {}
		for i in db.clip_count():
			var category_name := db.clip_categories[i]
			var previous: int = categories.get(category_name, 0)
			categories[category_name] = previous + 1
		print("[MotionDatabaseBaker] categories %s" % str(categories))
	return db


static func _signature(bones: PackedStringArray) -> String:
	return "%d|%s" % [bones.size(), ",".join(bones)]


static func _instantiate(path: String) -> Node:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var instance := packed.instantiate()
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		instance.free()
		return null
	tree.root.add_child(instance)
	return instance


static func _free_instance(instance: Node) -> void:
	if instance == null:
		return
	var parent := instance.get_parent()
	if parent != null:
		parent.remove_child(instance)
	instance.free()


static func _find_node(node: Node, cls: String) -> Node:
	if node.get_class() == cls:
		return node
	for child in node.get_children():
		var found := _find_node(child, cls)
		if found != null:
			return found
	return null


static func _sample_clip(path: String, fps: float) -> Dictionary:
	var instance := _instantiate(path)
	if instance == null:
		return {"ok": false}
	var skeleton := _find_node(instance, "Skeleton3D") as Skeleton3D
	var player := _find_node(instance, "AnimationPlayer") as AnimationPlayer
	if skeleton == null or player == null:
		_free_instance(instance)
		return {"ok": false}
	var animations := player.get_animation_list()
	if animations.is_empty():
		_free_instance(instance)
		return {"ok": false}
	var animation_name := animations[0]
	var animation := player.get_animation(animation_name)
	var length := animation.length
	var sample_count := maxi(2, int(round(length * fps)) + 1)
	var bone_count := skeleton.get_bone_count()
	var parents := PackedInt32Array()
	parents.resize(bone_count)
	var bones := PackedStringArray()
	for i in bone_count:
		parents[i] = skeleton.get_bone_parent(i)
		bones.append(skeleton.get_bone_name(i))
	var local_rot := PackedFloat32Array()
	local_rot.resize(sample_count * bone_count * 4)
	var local_pos := PackedVector3Array()
	local_pos.resize(sample_count * bone_count)
	var globals := []
	globals.resize(sample_count * bone_count)
	var cache := []
	cache.resize(bone_count)
	# Rest pose of the clip skeleton: the playback hips are stored as a
	# deviation from it, so a clip authored on another rig keeps its bob and
	# sway but never its absolute hips height.
	var rest_pos := PackedVector3Array()
	rest_pos.resize(bone_count)
	var rest_rot: Array[Quaternion] = []
	rest_rot.resize(bone_count)
	for i in bone_count:
		rest_pos[i] = skeleton.get_bone_rest(i).origin
		rest_rot[i] = skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
	player.play(animation_name)
	for f in sample_count:
		var time := minf(float(f) / fps, length)
		player.seek(time, true)
		for i in bone_count:
			var rotation := skeleton.get_bone_pose_rotation(i)
			var base := (f * bone_count + i) * 4
			local_rot[base] = rotation.x
			local_rot[base + 1] = rotation.y
			local_rot[base + 2] = rotation.z
			local_rot[base + 3] = rotation.w
			local_pos[f * bone_count + i] = skeleton.get_bone_pose_position(i)
		for i in bone_count:
			globals[f * bone_count + i] = _compose(
				i, parents, local_rot, local_pos, f * bone_count, globals, f * bone_count, cache)
	var loop := _is_loop(globals, sample_count, bone_count)
	var used := sample_count - 1 if loop else sample_count
	var mid := (used / 2) * bone_count
	var motion_range := 0.0
	for i in bone_count:
		motion_range = maxf(motion_range, (globals[i] as Transform3D).origin.distance_to((globals[mid + i] as Transform3D).origin))
	_free_instance(instance)
	return {
		"ok": true,
		"length": length,
		"frame_count": used,
		"sample_count": sample_count,
		"range": motion_range,
		"loop": loop,
		"bone_names": bones,
		"bone_count": bone_count,
		"parents": parents,
		"local_rot": local_rot,
		"local_pos": local_pos,
		"rest_pos": rest_pos,
		"rest_rot": rest_rot,
		"globals": globals,
	}


static func _sample_root_motion(path: String, fps: float) -> Dictionary:
	var instance := _instantiate(path)
	if instance == null:
		return {"ok": false}
	var skeleton := _find_node(instance, "Skeleton3D") as Skeleton3D
	var player := _find_node(instance, "AnimationPlayer") as AnimationPlayer
	if skeleton == null or player == null:
		_free_instance(instance)
		return {"ok": false}
	var animations := player.get_animation_list()
	if animations.is_empty():
		_free_instance(instance)
		return {"ok": false}
	var animation_name := animations[0]
	var animation := player.get_animation(animation_name)
	var length := animation.length
	var sample_count := maxi(2, int(round(length * fps)) + 1)
	var root_index := skeleton.find_bone("Root")
	var hips_index := skeleton.find_bone("Hips")
	if root_index < 0:
		_free_instance(instance)
		return {"ok": false}
	var parents := PackedInt32Array()
	parents.resize(skeleton.get_bone_count())
	for i in skeleton.get_bone_count():
		parents[i] = skeleton.get_bone_parent(i)
	var root_positions := PackedVector3Array()
	root_positions.resize(sample_count)
	var hips_positions := PackedVector3Array()
	hips_positions.resize(sample_count)
	var local_rot := PackedFloat32Array()
	local_rot.resize(sample_count * parents.size() * 4)
	var local_pos := PackedVector3Array()
	local_pos.resize(sample_count * parents.size())
	var chain := []
	var cursor := hips_index
	while cursor >= 0:
		chain.push_front(cursor)
		cursor = parents[cursor]
	player.play(animation_name)
	for f in sample_count:
		player.seek(minf(float(f) / fps, length), true)
		for i in parents.size():
			var q := skeleton.get_bone_pose_rotation(i)
			var base := (f * parents.size() + i) * 4
			local_rot[base] = q.x
			local_rot[base + 1] = q.y
			local_rot[base + 2] = q.z
			local_rot[base + 3] = q.w
			local_pos[f * parents.size() + i] = skeleton.get_bone_pose_position(i)
		root_positions[f] = local_pos[f * parents.size() + root_index]
		var hips_global := Transform3D.IDENTITY
		for bone: int in chain:
			var base: int = (f * parents.size() + bone) * 4
			var q := Quaternion(local_rot[base], local_rot[base + 1], local_rot[base + 2], local_rot[base + 3])
			hips_global = hips_global * Transform3D(Basis(q), local_pos[f * parents.size() + bone])
		hips_positions[f] = hips_global.origin
	var loop := _is_loop_root(root_positions, length, fps)
	var last := sample_count - 1
	var travel := root_positions[last] - root_positions[0]
	travel.y = 0.0
	var speed := travel.length() / maxf(length, 0.001)
	var travel_yaw := atan2(travel.x, travel.z) if travel.length() > 0.01 else 0.0
	_free_instance(instance)
	return {
		"ok": true,
		"length": length,
		"sample_count": sample_count,
		"loop": loop,
		"root_positions": root_positions,
		"hips_positions": hips_positions,
		"travel": travel,
		"travel_yaw": travel_yaw,
		"speed": speed,
	}


static func _is_loop(globals: Array, sample_count: int, bone_count: int) -> bool:
	if sample_count < 3:
		return false
	var first := 0
	var last := (sample_count - 1) * bone_count
	var position_error := 0.0
	var rotation_error := 0.0
	for i in bone_count:
		var a := globals[first + i] as Transform3D
		var b := globals[last + i] as Transform3D
		position_error = maxf(position_error, a.origin.distance_to(b.origin))
		rotation_error = maxf(rotation_error, a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion()))
	return position_error < LOOP_POSITION_TOLERANCE and rotation_error < LOOP_ROTATION_TOLERANCE


static func _is_loop_root(positions: PackedVector3Array, _length: float, _fps: float) -> bool:
	if positions.size() < 3:
		return false
	return positions[0].distance_to(positions[positions.size() - 1]) < LOOP_POSITION_TOLERANCE


static func _compose(
	bone: int, parents: PackedInt32Array, local_rot: PackedFloat32Array, local_pos: PackedVector3Array,
	frame_base: int, globals: Array, out_base: int, cache: Array) -> Transform3D:
	var base := (frame_base + bone) * 4
	var q := Quaternion(local_rot[base], local_rot[base + 1], local_rot[base + 2], local_rot[base + 3])
	var transform := Transform3D(Basis(q), local_pos[frame_base + bone])
	var parent := parents[bone]
	if parent >= 0:
		var parent_global := globals[out_base + parent] as Transform3D
		if not parent_global.is_finite():
			parent_global = Transform3D.IDENTITY
		transform = parent_global * transform
	return transform


static func _resolve_clip_bone(
	model_bone: int, model_bones: PackedStringArray, model_to_humanoid: Dictionary, clip_bones: PackedStringArray) -> int:
	if model_bone < 0 or model_bone >= model_bones.size():
		return -1
	var name := model_bones[model_bone]
	var humanoid: String = String(model_to_humanoid.get(name, ""))
	if humanoid != "":
		var index := clip_bones.find(humanoid)
		if index >= 0:
			return index
		# A clip authored on another rig of the same family names its bones
		# after its own conventions (Mixamo). The alias table resolves it.
		index = ClipLibrary.find_clip_bone(clip_bones, humanoid)
		if index >= 0:
			return index
	return clip_bones.find(name)


static func _mean_hips_yaw(
	globals: Array, frame_count: int, bone_count: int, parents: PackedInt32Array, hips: int) -> float:
	var sum_x := 0.0
	var sum_z := 0.0
	for f in frame_count:
		var transform := globals[f * bone_count + hips] as Transform3D
		var forward := transform.basis.z
		var yaw := atan2(forward.x, forward.z)
		sum_x += sin(yaw)
		sum_z += cos(yaw)
	if absf(sum_x) < 0.0001 and absf(sum_z) < 0.0001:
		return 0.0
	return atan2(sum_x, sum_z)


static func _velocities(positions: PackedVector3Array, frames: int, bones: int, dt: float, loop: bool) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(positions.size())
	for f in frames:
		var prev: int
		var next: int
		if loop:
			prev = (f - 1 + frames) % frames
			next = (f + 1) % frames
		else:
			prev = maxi(f - 1, 0)
			next = mini(f + 1, frames - 1)
		var step_count := (next - prev + frames) % frames if loop else next - prev
		var span := float(maxi(step_count, 1)) * dt
		for b in bones:
			result[f * bones + b] = (positions[next * bones + b] - positions[prev * bones + b]) / span
	return result


static func _vector_velocities(values: PackedVector3Array, frames: int, dt: float, loop: bool) -> PackedVector3Array:
	return _velocities(values, frames, 1, dt, loop)


static func _compute_phases(contacts: PackedFloat32Array, frames: int, loop: bool) -> PackedFloat32Array:
	var phases := PackedFloat32Array()
	phases.resize(frames)
	var footfalls: Array[int] = []
	for f in range(1, frames):
		if contacts[f * 2] > 0.6 and contacts[(f - 1) * 2] <= 0.6:
			footfalls.append(f)
	if footfalls.is_empty():
		for f in frames:
			phases[f] = float(f) / maxf(1.0, float(frames - 1 if not loop else frames))
		return phases
	var cycle := float(frames)
	if footfalls.size() >= 2:
		var total := 0.0
		for i in range(1, footfalls.size()):
			total += float(footfalls[i] - footfalls[i - 1])
		cycle = maxf(4.0, total / float(footfalls.size() - 1))
	var last := 0.0
	for f in frames:
		if f > 0 and contacts[f * 2] > 0.6 and contacts[(f - 1) * 2] <= 0.6:
			last = float(f)
		phases[f] = fposmod((float(f) - last) / cycle, 1.0)
	return phases


static func _fill_trajectory(
	trajectory: PackedVector3Array, frames: int, samples: int, interval: float, to_yaw: Basis, rm: Dictionary, loop: bool) -> void:
	var rm_length: float = rm["length"]
	var length := maxf(rm_length, 0.001)
	var travel: Vector3 = rm["travel"]
	var cycle := length
	for f in frames:
		var u := float(f) / float(frames) if loop else float(f) / maxf(1.0, float(frames - 1))
		var t0 := u * length
		var origin := _root_position_at(rm, fposmod(t0, length))
		for k in samples:
			var t := t0 + float(k + 1) * interval
			var turns := floorf(t / cycle)
			var local_t := t - turns * cycle
			var position := _root_position_at(rm, local_t) + travel * turns
			trajectory[f * samples + k] = to_yaw * (position - origin)


## Synthesizes the future path of an in place clip: it travels straight ahead
## in its own travel frame at its natural speed. Without it the trajectory term
## would only accept a clip that stands still, and a moving input could never
## select the clip.
static func _fill_trajectory_in_place(
	trajectory: PackedVector3Array, frames: int, samples: int, interval: float, speed: float) -> void:
	if speed < 0.05:
		return
	for f in frames:
		var base := f * samples
		for k in samples:
			trajectory[base + k] = Vector3(0.0, 0.0, speed * float(k + 1) * interval)


static func _root_position_at(rm: Dictionary, time: float) -> Vector3:
	var positions: PackedVector3Array = rm["root_positions"]
	if positions.size() < 2:
		return Vector3.ZERO
	var rm_length: float = rm["length"]
	var length := maxf(rm_length, 0.001)
	var u := clampf(fposmod(time, length) / length, 0.0, 1.0)
	var x := u * float(positions.size() - 1)
	var i := clampi(int(floor(x)), 0, positions.size() - 2)
	var t := clampf(x - float(i), 0.0, 1.0)
	return positions[i].lerp(positions[i + 1], t)


static func _collect_clip_files(roots: PackedStringArray) -> PackedStringArray:
	var result := PackedStringArray()
	for root in roots:
		_walk(root, result)
	result.sort()
	return result


static func _walk(dir_path: String, out: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full := dir_path.path_join(entry)
		if dir.current_is_dir():
			# Social clips are talking gestures: they are not locomotion, and as
			# an idle alternative they made the character gesture while standing.
			if entry not in ["RootMotion", "BVH", "Models", "Textures", "BlenderFiles", "Social", "HumanBasicMotionsFREE_BlenderFiles"]:
				_walk(full, out)
		else:
			var extension := entry.get_extension().to_lower()
			if extension in ["fbx", "glb"] and not entry.contains("[RM]"):
				out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()


static func _rm_counterpart(path: String) -> String:
	var base := path.get_file().get_basename()
	var folder := path.get_base_dir()
	var candidates := [
		folder.path_join(base + " [RM].fbx"),
		folder.path_join("RootMotion").path_join(base + " [RM].fbx"),
		folder.path_join(base + " [RM].glb"),
	]
	for candidate in candidates:
		if FileAccess.file_exists(candidate):
			return candidate
	return ""


static func _category(path: String) -> String:
	var lower := path.to_lower()
	var file := path.get_file().to_lower()
	if file.contains("fall"):
		return "fall"
	if file.contains("jump"):
		return "jump"
	if lower.contains("/turn/"):
		return "turn"
	if lower.contains("/sprint/"):
		return "sprint"
	if lower.contains("/run/"):
		return "run"
	if lower.contains("/walk/"):
		return "walk"
	if lower.contains("/idle"):
		return "idle"
	if lower.contains("/social/"):
		return "idle"
	return "misc"
