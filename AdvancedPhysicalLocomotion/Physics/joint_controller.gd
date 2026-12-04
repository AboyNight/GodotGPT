class_name APLJointController
extends RefCounted
## Computes and applies PD joint torques across all 15 anatomical joints of APLPhysicalSkeleton
## using desired bone orientations derived from Reference Animation + IK + Procedural Pose.
## Applies Newton's 3rd Law equal-and-opposite torques (+tau on child, -tau on parent).

var physical_skeleton: APLPhysicalSkeleton
var muscle_controller: APLMuscleController

# Telemetry for debug HUD
var joint_torques: Dictionary = {}      # StringName -> Vector3
var joint_errors_deg: Dictionary = {}   # StringName -> float
var saturated_joints: int = 0
var total_torque_magnitude: float = 0.0


func setup(phys_skel: APLPhysicalSkeleton, muscles: APLMuscleController) -> void:
	physical_skeleton = phys_skel
	muscle_controller = muscles


## Drives all 15 joints toward the target global bone bases (in character-local or world space).
## [param desired_bone_world_bases] maps bone_index (int) -> Basis (world space).
## Also supports optional world-space override bases for specific segments (e.g. foot parallel to slope).
func step_pd_torques(
	desired_bone_world_bases: Dictionary,
	segment_world_basis_overrides: Dictionary = {},
	dt: float = 1.0 / 120.0
) -> void:
	if physical_skeleton == null or not physical_skeleton.is_built():
		return

	saturated_joints = 0
	total_torque_magnitude = 0.0

	for spec in physical_skeleton.joint_specs:
		var j_name: StringName = spec["name"]
		var seg_a: APLBodySegment = spec["parent_seg"]
		var seg_b: APLBodySegment = spec["child_seg"]
		var b_idx_a: int = spec["parent_bone_idx"]
		var b_idx_b: int = spec["child_bone_idx"]
		var off_a: Transform3D = spec["parent_bone_in_body"]
		var off_b: Transform3D = spec["child_bone_in_body"]

		var params := muscle_controller.get_joint_params(j_name)
		var kp: float = params["kp"]
		var kd: float = params["kd"]
		var max_t: float = params["max_torque"]

		var target_body_b_basis: Basis
		if segment_world_basis_overrides.has(spec["child_seg_name"]):
			target_body_b_basis = segment_world_basis_overrides[spec["child_seg_name"]]
		else:
			if not desired_bone_world_bases.has(b_idx_a) or not desired_bone_world_bases.has(b_idx_b):
				continue
			var des_bone_a: Basis = desired_bone_world_bases[b_idx_a]
			var des_bone_b: Basis = desired_bone_world_bases[b_idx_b]
			var rel_bone_basis := des_bone_a.inverse() * des_bone_b
			var curr_bone_a_basis := seg_a.global_transform.basis * off_a.basis
			var target_bone_b_basis := curr_bone_a_basis * rel_bone_basis
			target_body_b_basis = target_bone_b_basis * off_b.basis.inverse()

		var eff_inertia: Variant = seg_b.effective_inertia
		if seg_a.has_valid_inertia and seg_b.has_valid_inertia:
			var inv_sum := Basis(
				seg_a.inv_inertia_world.x + seg_b.inv_inertia_world.x,
				seg_a.inv_inertia_world.y + seg_b.inv_inertia_world.y,
				seg_a.inv_inertia_world.z + seg_b.inv_inertia_world.z
			)
			if absf(inv_sum.determinant()) > 1e-9:
				eff_inertia = inv_sum.inverse()

		var res := APLPDController.compute_joint_torque(
			seg_b.global_transform.basis,
			target_body_b_basis,
			seg_b.angular_velocity,
			seg_a.angular_velocity,
			eff_inertia,
			kp,
			kd,
			max_t,
			dt
		)
		var torque: Vector3 = res["torque"]
		seg_b.queue_muscle_torque(torque)
		seg_a.queue_muscle_torque(-torque)

		joint_torques[j_name] = torque
		joint_errors_deg[j_name] = rad_to_deg(res["angle_error"])
		total_torque_magnitude += torque.length()
		if res["saturated"]:
			saturated_joints += 1
