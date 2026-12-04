class_name APLPhysicalSkeleton
extends Node3D
## Builds and manages the 16-segment Active Ragdoll (RigidBody3D + Generic6DOFJoint3D)
## directly from the UAL Skeleton3D rest geometry, and attaches APLSkeletonSyncModifier
## to drive the rendered character mesh from real physics simulation.

const SEGMENT_MASS_FRACTIONS := {
	&"pelvis": 0.185,
	&"spine": 0.145,
	&"chest": 0.200,
	&"head": 0.070,
	&"upperarm_l": 0.028,
	&"upperarm_r": 0.028,
	&"lowerarm_l": 0.018,
	&"lowerarm_r": 0.018,
	&"hand_l": 0.008,
	&"hand_r": 0.008,
	&"thigh_l": 0.095,
	&"thigh_r": 0.095,
	&"calf_l": 0.044,
	&"calf_r": 0.044,
	&"foot_l": 0.014,
	&"foot_r": 0.014,
}

var settings: APLPhysicsSettings
var skeleton: Skeleton3D
var sync_modifier: APLSkeletonSyncModifier

var segments: Dictionary = {} # StringName -> APLBodySegment
var joints: Dictionary = {}   # StringName -> Generic6DOFJoint3D
var joint_specs: Array[Dictionary] = []
var sync_bone_order: Array[Dictionary] = []

var _bone_in_body: Dictionary = {} # StringName -> Transform3D
var _built: bool = false
var _lod_level: int = 0 # 0=full, 1=simplified


func is_built() -> bool:
	return _built


func build(target_skeleton: Skeleton3D, phys_settings: APLPhysicsSettings, spawn_transform: Transform3D) -> void:
	skeleton = target_skeleton
	settings = phys_settings if phys_settings != null else APLPhysicsSettings.new()

	_clear_existing()

	# Create 16 physical body segments from exact rest geometry
	# Effective inertias reflect joint-pivot inertia (Parallel Axis Theorem + distal mass)
	_create_pelvis(spawn_transform)
	_create_capsule_segment(&"spine", &"spine_01", &"spine_03", 0.115, 0.24, &"pelvis", spawn_transform, 0.42)
	_create_chest(spawn_transform)
	_create_head(spawn_transform)

	_create_capsule_segment(&"upperarm_l", &"upperarm_l", &"lowerarm_l", 0.050, 0.25, &"chest", spawn_transform, 0.12)
	_create_capsule_segment(&"lowerarm_l", &"lowerarm_l", &"hand_l", 0.042, 0.25, &"upperarm_l", spawn_transform, 0.055)
	_create_hand(&"hand_l", &"hand_l", &"middle_01_l", &"lowerarm_l", spawn_transform)

	_create_capsule_segment(&"upperarm_r", &"upperarm_r", &"lowerarm_r", 0.050, 0.25, &"chest", spawn_transform, 0.12)
	_create_capsule_segment(&"lowerarm_r", &"lowerarm_r", &"hand_r", 0.042, 0.25, &"upperarm_r", spawn_transform, 0.055)
	_create_hand(&"hand_r", &"hand_r", &"middle_01_r", &"lowerarm_r", spawn_transform)

	_create_capsule_segment(&"thigh_l", &"thigh_l", &"calf_l", 0.068, 0.36, &"pelvis", spawn_transform, 0.95)
	_create_capsule_segment(&"calf_l", &"calf_l", &"foot_l", 0.052, 0.39, &"thigh_l", spawn_transform, 0.34)
	_create_foot(&"foot_l", &"foot_l", &"ball_l", &"calf_l", spawn_transform)

	_create_capsule_segment(&"thigh_r", &"thigh_r", &"calf_r", 0.068, 0.36, &"pelvis", spawn_transform, 0.95)
	_create_capsule_segment(&"calf_r", &"calf_r", &"foot_r", 0.052, 0.39, &"thigh_r", spawn_transform, 0.34)
	_create_foot(&"foot_r", &"foot_r", &"ball_r", &"calf_r", spawn_transform)

	# Configure collision layers, friction, and self-collision exceptions
	APLCollisionManager.configure_segments(segments, settings)

	# Create 15 anatomical 6DOF joints (verified against UAL1/UAL2 bone-space Euler ranges)
	_create_joint(&"spine", &"pelvis", &"spine", &"spine_01", Vector3(-35, -30, -30), Vector3(45, 30, 30), spawn_transform)
	_create_joint(&"chest", &"spine", &"chest", &"spine_03", Vector3(-25, -55, -35), Vector3(78, 65, 35), spawn_transform)
	_create_joint(&"head", &"chest", &"head", &"Head", Vector3(-52, -55, -32), Vector3(50, 55, 32), spawn_transform)

	_create_joint(&"shoulder_l", &"chest", &"upperarm_l", &"upperarm_l", Vector3(-135, -80, -135), Vector3(135, 80, 135), spawn_transform)
	_create_joint(&"elbow_l", &"upperarm_l", &"lowerarm_l", &"lowerarm_l", Vector3(-10, -35, -28), Vector3(145, 35, 28), spawn_transform)
	_create_joint(&"wrist_l", &"lowerarm_l", &"hand_l", &"hand_l", Vector3(-65, -45, -75), Vector3(65, 70, 90), spawn_transform)

	_create_joint(&"shoulder_r", &"chest", &"upperarm_r", &"upperarm_r", Vector3(-135, -80, -135), Vector3(135, 80, 135), spawn_transform)
	_create_joint(&"elbow_r", &"upperarm_r", &"lowerarm_r", &"lowerarm_r", Vector3(-10, -35, -28), Vector3(145, 35, 28), spawn_transform)
	_create_joint(&"wrist_r", &"lowerarm_r", &"hand_r", &"hand_r", Vector3(-65, -70, -90), Vector3(65, 65, 75), spawn_transform)

	_create_joint(&"hip_l", &"pelvis", &"thigh_l", &"thigh_l", Vector3(-120, -65, -70), Vector3(55, 65, 70), spawn_transform)
	_create_joint(&"knee_l", &"thigh_l", &"calf_l", &"calf_l", Vector3(-8, -15, -15), Vector3(142, 15, 15), spawn_transform)
	_create_joint(&"ankle_l", &"calf_l", &"foot_l", &"foot_l", Vector3(-60, -35, -45), Vector3(60, 35, 45), spawn_transform)

	_create_joint(&"hip_r", &"pelvis", &"thigh_r", &"thigh_r", Vector3(-120, -65, -70), Vector3(55, 65, 70), spawn_transform)
	_create_joint(&"knee_r", &"thigh_r", &"calf_r", &"calf_r", Vector3(-8, -15, -15), Vector3(142, 15, 15), spawn_transform)
	_create_joint(&"ankle_r", &"calf_r", &"foot_r", &"foot_r", Vector3(-60, -35, -45), Vector3(60, 35, 45), spawn_transform)

	# Build topological skeleton sync table + attach SkeletonModifier3D
	_build_sync_table()
	sync_modifier = APLSkeletonSyncModifier.new()
	sync_modifier.name = &"APLSkeletonSyncModifier"
	skeleton.add_child(sync_modifier)
	sync_modifier.setup(self, skeleton)
	sync_modifier.active = true
	_built = true


func reset_to_transform(spawn_transform: Transform3D) -> void:
	if not _built:
		return
	for seg_name in segments:
		var seg := segments[seg_name] as APLBodySegment
		var rest_local := seg.get_meta(&"rest_world_local") as Transform3D
		seg.global_transform = spawn_transform * rest_local
		seg.linear_velocity = Vector3.ZERO
		seg.angular_velocity = Vector3.ZERO


## Snaps every physical segment directly to match a target skeleton world pose
## (maps bone global transforms -> body segment world transforms).
func snap_to_bone_world_transforms(bone_world_xforms: Dictionary) -> void:
	if not _built:
		return
	for seg_name in segments:
		var seg := segments[seg_name] as APLBodySegment
		if seg == null or not bone_world_xforms.has(seg.bone_index):
			continue
		var bone_w: Transform3D = bone_world_xforms[seg.bone_index]
		var bib: Transform3D = _bone_in_body[seg_name]
		seg.global_transform = bone_w * bib.affine_inverse()
		seg.linear_velocity = Vector3.ZERO
		seg.angular_velocity = Vector3.ZERO


func get_pelvis() -> APLBodySegment:
	return segments.get(&"pelvis", null)


func get_segment(seg_name: StringName) -> APLBodySegment:
	return segments.get(seg_name, null)


func get_bone_in_body(seg_name: StringName) -> Transform3D:
	return _bone_in_body.get(seg_name, Transform3D.IDENTITY)


func get_total_mass() -> float:
	var m := 0.0
	for k in segments:
		m += (segments[k] as APLBodySegment).mass
	return m


func set_lod_level(level: int) -> void:
	if level == _lod_level:
		return
	_lod_level = level
	# In simplified LOD, disable wrist & ankle fine monitoring while keeping core ragdoll active
	var fine_monitor := (level == 0)
	for k in [&"hand_l", &"hand_r"]:
		var seg := get_segment(k)
		if seg != null:
			seg.max_contacts_reported = 8 if fine_monitor else 2


func _clear_existing() -> void:
	for k in joints:
		var j := joints[k] as Node
		if is_instance_valid(j):
			j.queue_free()
	for k in segments:
		var s := segments[k] as Node
		if is_instance_valid(s):
			s.queue_free()
	if is_instance_valid(sync_modifier):
		sync_modifier.queue_free()
	segments.clear()
	joints.clear()
	joint_specs.clear()
	sync_bone_order.clear()
	_bone_in_body.clear()
	_built = false


func _make_segment(
	seg_name: StringName,
	bone_name: StringName,
	parent_seg_name: StringName,
	body_local_xform: Transform3D,
	shape: Shape3D,
	shape_offset: Vector3,
	inertia_radius: float,
	spawn_transform: Transform3D
) -> APLBodySegment:
	var seg := APLBodySegment.new()
	seg.name = String(seg_name)
	seg.segment_name = seg_name
	seg.bone_name = bone_name
	seg.bone_index = skeleton.find_bone(bone_name)
	seg.parent_segment = segments.get(parent_seg_name, null)
	seg.mass = settings.total_body_mass * float(SEGMENT_MASS_FRACTIONS.get(seg_name, 0.02))
	seg.effective_inertia = maxf(0.004, seg.mass * inertia_radius * inertia_radius)
	seg.set_meta(&"rest_world_local", body_local_xform)
	# body_local_xform is already expressed in the character's local space.
	# This node is parented under PhysicalSkeleton -> Character, so assign LOCAL
	# transform here. Setting global_transform before add_child() would treat the
	# character transform as local and apply the character offset a second time.
	seg.transform = body_local_xform

	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = shape_offset
	seg.add_child(cs)
	add_child(seg)

	var bone_rest := skeleton.get_bone_global_rest(seg.bone_index)
	var bone_in_body := body_local_xform.affine_inverse() * bone_rest
	seg.bone_offset_local = bone_in_body.origin
	_bone_in_body[seg_name] = bone_in_body
	segments[seg_name] = seg
	return seg


func _create_pelvis(spawn_transform: Transform3D) -> void:
	var b_idx := skeleton.find_bone(&"pelvis")
	var bone_rest := skeleton.get_bone_global_rest(b_idx)
	# Upright world-aligned pelvis body centered slightly above hip sockets
	var body_xform := Transform3D(Basis.IDENTITY, bone_rest.origin + Vector3(0.0, 0.04, 0.03))
	var box := BoxShape3D.new()
	box.size = Vector3(0.24, 0.16, 0.17)
	var seg := _make_segment(&"pelvis", &"pelvis", &"", body_xform, box, Vector3.ZERO, 0.12, spawn_transform)
	seg.effective_inertia = 0.75


func _create_chest(spawn_transform: Transform3D) -> void:
	var b_idx := skeleton.find_bone(&"spine_03")
	var bone_rest := skeleton.get_bone_global_rest(b_idx)
	var body_xform := Transform3D(Basis.IDENTITY, bone_rest.origin + Vector3(0.0, 0.07, 0.01))
	var box := BoxShape3D.new()
	box.size = Vector3(0.27, 0.22, 0.18)
	var seg := _make_segment(&"chest", &"spine_03", &"spine", body_xform, box, Vector3.ZERO, 0.14, spawn_transform)
	seg.effective_inertia = 0.50


func _create_head(spawn_transform: Transform3D) -> void:
	var b_idx := skeleton.find_bone(&"Head")
	var bone_rest := skeleton.get_bone_global_rest(b_idx)
	var body_xform := Transform3D(Basis.IDENTITY, bone_rest.origin + Vector3(0.0, 0.09, 0.0))
	var cap := CapsuleShape3D.new()
	cap.radius = 0.098
	cap.height = 0.24
	var seg := _make_segment(&"head", &"Head", &"chest", body_xform, cap, Vector3.ZERO, 0.09, spawn_transform)
	seg.effective_inertia = 0.08


func _create_capsule_segment(
	seg_name: StringName,
	prox_bone: StringName,
	dist_bone: StringName,
	radius: float,
	height: float,
	parent_seg: StringName,
	spawn_transform: Transform3D,
	inertia_override: float = -1.0
) -> void:
	var p_rest := skeleton.get_bone_global_rest(skeleton.find_bone(prox_bone))
	var d_rest := skeleton.get_bone_global_rest(skeleton.find_bone(dist_bone))
	var mid := (p_rest.origin + d_rest.origin) * 0.5
	var body_xform := Transform3D(p_rest.basis.orthonormalized(), mid)
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = maxf(height, radius * 2.0 + 0.02)
	var eff_r := maxf(radius, height * 0.34)
	var seg := _make_segment(seg_name, prox_bone, parent_seg, body_xform, cap, Vector3.ZERO, eff_r, spawn_transform)
	if inertia_override > 0.0:
		seg.effective_inertia = inertia_override


func _create_hand(
	seg_name: StringName,
	prox_bone: StringName,
	dist_bone: StringName,
	parent_seg: StringName,
	spawn_transform: Transform3D
) -> void:
	var p_rest := skeleton.get_bone_global_rest(skeleton.find_bone(prox_bone))
	var d_rest := skeleton.get_bone_global_rest(skeleton.find_bone(dist_bone))
	var mid := p_rest.origin.lerp(d_rest.origin, 0.55)
	var body_xform := Transform3D(p_rest.basis.orthonormalized(), mid)
	var box := BoxShape3D.new()
	box.size = Vector3(0.045, 0.14, 0.085)
	_make_segment(seg_name, prox_bone, parent_seg, body_xform, box, Vector3.ZERO, 0.055, spawn_transform)


func _create_foot(
	seg_name: StringName,
	ankle_bone: StringName,
	ball_bone: StringName,
	parent_seg: StringName,
	spawn_transform: Transform3D
) -> void:
	var a_rest := skeleton.get_bone_global_rest(skeleton.find_bone(ankle_bone))
	var b_rest := skeleton.get_bone_global_rest(skeleton.find_bone(ball_bone))
	# Flat sole box resting at y=0.0 in rest pose so support polygon is crisp on floors/slopes
	var sole_center := Vector3(a_rest.origin.x, 0.032, (a_rest.origin.z + b_rest.origin.z) * 0.5 + 0.025)
	var body_xform := Transform3D(Basis.IDENTITY, sole_center)
	var box := BoxShape3D.new()
	box.size = Vector3(0.096, 0.064, 0.235)
	_make_segment(seg_name, ankle_bone, parent_seg, body_xform, box, Vector3.ZERO, 0.075, spawn_transform)


func _create_joint(
	joint_name: StringName,
	parent_seg_name: StringName,
	child_seg_name: StringName,
	anchor_bone: StringName,
	lower_deg: Vector3,
	upper_deg: Vector3,
	spawn_transform: Transform3D
) -> void:
	var seg_a: APLBodySegment = segments[parent_seg_name]
	var seg_b: APLBodySegment = segments[child_seg_name]
	var anchor_idx := skeleton.find_bone(anchor_bone)
	var anchor_rest := skeleton.get_bone_global_rest(anchor_idx)

	var j := Generic6DOFJoint3D.new()
	j.name = String(joint_name)
	# Joint anchor is in skeleton/character-local space. Use local transform
	# before parenting; global_transform here would double the spawn transform.
	j.transform = Transform3D(anchor_rest.basis.orthonormalized(), anchor_rest.origin)

	# Lock linear translation, enable anatomical angular limits
	for axis_flag_set in [
		[Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true],
		[Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true],
	]:
		j.set_flag_x(axis_flag_set[0], axis_flag_set[1])
		j.set_flag_y(axis_flag_set[0], axis_flag_set[1])
		j.set_flag_z(axis_flag_set[0], axis_flag_set[1])

	j.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(lower_deg.x))
	j.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(upper_deg.x))
	j.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(lower_deg.y))
	j.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(upper_deg.y))
	j.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(lower_deg.z))
	j.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(upper_deg.z))

	add_child(j)
	j.node_a = j.get_path_to(seg_a)
	j.node_b = j.get_path_to(seg_b)

	joints[joint_name] = j
	joint_specs.append({
		"name": joint_name,
		"joint": j,
		"parent_seg": seg_a,
		"child_seg": seg_b,
		"parent_seg_name": parent_seg_name,
		"child_seg_name": child_seg_name,
		"parent_bone_idx": seg_a.bone_index,
		"child_bone_idx": seg_b.bone_index,
		"parent_bone_in_body": _bone_in_body[parent_seg_name],
		"child_bone_in_body": _bone_in_body[child_seg_name],
	})


func _build_sync_table() -> void:
	sync_bone_order.clear()
	_add_sync_entry(&"pelvis", &"pelvis", true)
	_add_sync_entry(&"spine_01", &"spine", false)
	_add_slerp_entry(&"spine_02", &"spine", &"chest")
	_add_sync_entry(&"spine_03", &"chest", false)
	_add_slerp_entry(&"neck_01", &"chest", &"head")
	_add_sync_entry(&"Head", &"head", false)

	for side in ["l", "r"]:
		_add_sync_entry(StringName("upperarm_" + side), StringName("upperarm_" + side), false)
		_add_sync_entry(StringName("lowerarm_" + side), StringName("lowerarm_" + side), false)
		_add_sync_entry(StringName("hand_" + side), StringName("hand_" + side), false)
		_add_sync_entry(StringName("thigh_" + side), StringName("thigh_" + side), false)
		_add_sync_entry(StringName("calf_" + side), StringName("calf_" + side), false)
		_add_sync_entry(StringName("foot_" + side), StringName("foot_" + side), false)


func _add_sync_entry(bone_name: StringName, seg_name: StringName, sync_pos: bool) -> void:
	sync_bone_order.append({
		"bone_idx": skeleton.find_bone(bone_name),
		"segment": segments[seg_name],
		"bone_in_body": _bone_in_body[seg_name],
		"mode": 0,
		"sync_position": sync_pos,
	})


func _add_slerp_entry(bone_name: StringName, seg_a_name: StringName, seg_b_name: StringName) -> void:
	sync_bone_order.append({
		"bone_idx": skeleton.find_bone(bone_name),
		"segment": null,
		"bone_in_body": Transform3D.IDENTITY,
		"mode": 1,
		"seg_a": segments[seg_a_name],
		"seg_b": segments[seg_b_name],
		"off_a": _bone_in_body[seg_a_name],
		"off_b": _bone_in_body[seg_b_name],
		"sync_position": false,
	})
