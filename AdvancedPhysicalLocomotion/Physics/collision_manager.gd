class_name APLCollisionManager
extends RefCounted
## Manages collision layers, physics materials, and self-collision exceptions
## for the articulated Active Ragdoll skeleton.

const LAYER_WORLD: int = 1
const LAYER_RAGDOLL: int = 2

static func configure_segments(
	segments: Dictionary,
	settings: APLPhysicsSettings
) -> void:
	var foot_mat := PhysicsMaterial.new()
	foot_mat.friction = settings.foot_friction
	foot_mat.rough = true
	foot_mat.bounce = 0.0

	var body_mat := PhysicsMaterial.new()
	body_mat.friction = settings.body_friction
	body_mat.bounce = 0.0

	for seg_key in segments:
		var seg := segments[seg_key] as APLBodySegment
		if seg == null:
			continue
		seg.collision_layer = LAYER_RAGDOLL
		seg.collision_mask = LAYER_WORLD
		seg.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		seg.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		seg.linear_damp = settings.linear_damping
		seg.angular_damp = settings.angular_damping
		if seg_key == &"foot_l" or seg_key == &"foot_r":
			seg.physics_material_override = foot_mat
		else:
			seg.physics_material_override = body_mat

	# Prevent internal self-collision jitter between connected and adjacent limbs
	var all_segs: Array[APLBodySegment] = []
	for seg_key in segments:
		all_segs.append(segments[seg_key] as APLBodySegment)
	for i in all_segs.size():
		for j in range(i + 1, all_segs.size()):
			all_segs[i].add_collision_exception_with(all_segs[j])


## Updates collision masks/exceptions if props are placed on layer 1 or 4.
static func set_world_mask(segments: Dictionary, mask: int) -> void:
	for seg_key in segments:
		var seg := segments[seg_key] as APLBodySegment
		if seg != null:
			seg.collision_mask = mask
