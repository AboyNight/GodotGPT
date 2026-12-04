class_name APLBodySegment
extends RigidBody3D
## Articulated physical body segment with real Jolt contact telemetry.
## Captures contact points, surface normals, impulses, and colliding bodies
## directly inside _integrate_forces().

var segment_name: StringName = &""
var bone_name: StringName = &""
var bone_index: int = -1
var parent_segment: APLBodySegment = null
var bone_offset_local: Vector3 = Vector3.ZERO
var effective_inertia: float = 0.05
var inv_inertia_world: Basis = Basis.IDENTITY
var has_valid_inertia: bool = false

# Live contact telemetry updated every physics step
var contact_count: int = 0
var has_ground_contact: bool = false
var has_wall_contact: bool = false
var ground_contact_point: Vector3 = Vector3.ZERO
var ground_contact_normal: Vector3 = Vector3.UP
var wall_contact_point: Vector3 = Vector3.ZERO
var wall_contact_normal: Vector3 = Vector3.ZERO
var total_contact_impulse: Vector3 = Vector3.ZERO
var last_contact_collider: Object = null
var last_ground_collider: Object = null
var last_wall_collider: Object = null

var _external_force_accum: Vector3 = Vector3.ZERO
var _external_torque_accum: Vector3 = Vector3.ZERO


func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 8
	can_sleep = false


func queue_muscle_torque(torque: Vector3) -> void:
	_external_torque_accum += torque


func queue_virtual_force(force: Vector3) -> void:
	_external_force_accum += force


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	inv_inertia_world = state.inverse_inertia_tensor
	has_valid_inertia = inv_inertia_world.determinant() > 1e-9
	if _external_force_accum != Vector3.ZERO:
		state.apply_central_force(_external_force_accum)
		_external_force_accum = Vector3.ZERO
	if _external_torque_accum != Vector3.ZERO:
		state.apply_torque(_external_torque_accum)
		_external_torque_accum = Vector3.ZERO

	contact_count = state.get_contact_count()
	has_ground_contact = false
	has_wall_contact = false
	total_contact_impulse = Vector3.ZERO
	last_contact_collider = null
	last_ground_collider = null
	last_wall_collider = null

	var best_ground_ny := -1.0
	var best_wall_score := -1.0
	var xform := state.transform

	for i in contact_count:
		var local_pos := state.get_contact_local_position(i)
		var world_pos := xform * local_pos
		# Contact normals are returned in this body's local space; convert before classifying world-up ground contacts.
		var normal := (xform.basis * state.get_contact_local_normal(i)).normalized()
		var impulse := state.get_contact_impulse(i)
		var collider := state.get_contact_collider_object(i)
		total_contact_impulse += impulse
		if last_contact_collider == null and collider != null:
			last_contact_collider = collider

		# Ground normal points upward (> 0.55)
		if normal.y > 0.55 and normal.y > best_ground_ny:
			best_ground_ny = normal.y
			has_ground_contact = true
			ground_contact_point = world_pos
			ground_contact_normal = normal
			last_ground_collider = collider
		# Wall / obstacle normal is mostly horizontal
		elif absf(normal.y) <= 0.55:
			var horiz_len := Vector2(normal.x, normal.z).length()
			if horiz_len > best_wall_score:
				best_wall_score = horiz_len
				has_wall_contact = true
				wall_contact_point = world_pos
				wall_contact_normal = normal
				last_wall_collider = collider
