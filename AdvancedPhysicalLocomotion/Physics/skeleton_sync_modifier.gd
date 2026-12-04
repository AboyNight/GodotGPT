class_name APLSkeletonSyncModifier
extends SkeletonModifier3D
## Synchronizes the rendered Skeleton3D bones from the simulated APLBodySegment
## RigidBody3Ds inside Godot's Skeleton3D modification pass.

var physical_skeleton: Node = null
var _bone_parent_cache: PackedInt32Array = PackedInt32Array()
var _rest_locals: Array[Transform3D] = []
var _initialized: bool = false

# Target cosmetic pose for unsimulated leaf/intermediate bones (fingers, toes, clavicles)
var reference_local_rotations: Array[Quaternion] = []
var reference_local_positions: Array[Vector3] = []


func setup(phys_skel: Node, skel: Skeleton3D) -> void:
	physical_skeleton = phys_skel
	var count := skel.get_bone_count()
	_bone_parent_cache.resize(count)
	_rest_locals.resize(count)
	reference_local_rotations.resize(count)
	reference_local_positions.resize(count)
	for i in count:
		_bone_parent_cache[i] = skel.get_bone_parent(i)
		var r := skel.get_bone_rest(i)
		_rest_locals[i] = r
		reference_local_rotations[i] = r.basis.get_rotation_quaternion()
		reference_local_positions[i] = r.origin
	_initialized = true


func set_reference_pose(local_rots: Array[Quaternion], local_pos: Array[Vector3]) -> void:
	if not _initialized:
		return
	var count := mini(reference_local_rotations.size(), local_rots.size())
	for i in count:
		reference_local_rotations[i] = local_rots[i]
		if i < local_pos.size():
			reference_local_positions[i] = local_pos[i]


func _process_modification() -> void:
	if not _initialized or physical_skeleton == null:
		return
	var skel := get_skeleton()
	if skel == null:
		return
	if not physical_skeleton.call("is_built"):
		return

	var skel_inv := skel.global_transform.affine_inverse()
	var count := skel.get_bone_count()

	# First apply cosmetic reference rotations to all bones (e.g. fingers, toes, clavicles)
	for i in count:
		skel.set_bone_pose_rotation(i, reference_local_rotations[i])
		if i > 1:
			skel.set_bone_pose_position(i, _rest_locals[i].origin)

	# Keep root bone at identity in skeleton space; pelvis drives world root placement
	var root_idx := skel.find_bone(&"root")
	if root_idx >= 0:
		skel.set_bone_pose_position(root_idx, Vector3.ZERO)
		skel.set_bone_pose_rotation(root_idx, Quaternion.IDENTITY)

	# Override simulated physical bones in topological order
	var phys_bone_order: Array = physical_skeleton.get("sync_bone_order")
	var solved_world: Dictionary = {}
	if root_idx >= 0:
		solved_world[root_idx] = skel.global_transform

	for entry in phys_bone_order:
		var b_idx: int = entry["bone_idx"]
		var seg: APLBodySegment = entry["segment"]
		var bone_in_body: Transform3D = entry["bone_in_body"]
		var mode: int = entry["mode"] # 0=direct segment, 1=slerp between two segments

		var world_xform: Transform3D
		if mode == 0 and seg != null:
			world_xform = seg.global_transform * bone_in_body
		elif mode == 1:
			var seg_a: APLBodySegment = entry["seg_a"]
			var seg_b: APLBodySegment = entry["seg_b"]
			var off_a: Transform3D = entry["off_a"]
			var off_b: Transform3D = entry["off_b"]
			var xa := seg_a.global_transform * off_a
			var xb := seg_b.global_transform * off_b
			var qa := xa.basis.orthonormalized().get_rotation_quaternion()
			var qb := xb.basis.orthonormalized().get_rotation_quaternion()
			world_xform = Transform3D(Basis(qa.slerp(qb, 0.5)), xa.origin.lerp(xb.origin, 0.5))
		else:
			continue

		solved_world[b_idx] = world_xform
		var p_idx := _bone_parent_cache[b_idx]
		var parent_world: Transform3D = skel.global_transform
		if p_idx >= 0:
			if solved_world.has(p_idx):
				parent_world = solved_world[p_idx]
			else:
				# Intermediate unsimulated bone (e.g. clavicle_l/r): compose from its solved ancestor
				parent_world = _resolve_unsimulated_world(skel, p_idx, solved_world, skel.global_transform)
				solved_world[p_idx] = parent_world

		var local_xform := parent_world.affine_inverse() * world_xform
		skel.set_bone_pose_rotation(b_idx, local_xform.basis.orthonormalized().get_rotation_quaternion())
		if entry["sync_position"]:
			skel.set_bone_pose_position(b_idx, local_xform.origin)

	# Ensure clavicles/root don't pull skeleton out of sync
	var _unused := skel_inv


func _resolve_unsimulated_world(
	skel: Skeleton3D,
	bone_idx: int,
	solved_world: Dictionary,
	skel_global: Transform3D
) -> Transform3D:
	if solved_world.has(bone_idx):
		return solved_world[bone_idx]
	var p := _bone_parent_cache[bone_idx]
	var parent_w := skel_global if p < 0 else _resolve_unsimulated_world(skel, p, solved_world, skel_global)
	var local := Transform3D(Basis(reference_local_rotations[bone_idx]), _rest_locals[bone_idx].origin)
	var w := parent_w * local
	solved_world[bone_idx] = w
	return w
