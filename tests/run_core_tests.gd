extends SceneTree

const ARM_IK := preload("res://AdvancedPhysicalLocomotion/IK/arm_ik.gd")
const PD := preload("res://AdvancedPhysicalLocomotion/Physics/pd_controller.gd")


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_arm_ik_reachable_target()
	_test_arm_ik_clamps_unreachable_target()
	_test_pd_zero_error()
	_test_pd_torque_limit()
	_test_linear_force_limit()
	print("[CORE TESTS] PASS — 5 mathematical checks")
	quit(0)


func _test_arm_ik_reachable_target() -> void:
	var shoulder := Vector3.ZERO
	var elbow := Vector3(0.0, 0.2, 0.0)
	var hand := Vector3(0.0, 0.4, 0.0)
	var target := Vector3(0.0, 0.0, 0.4)
	var result: Dictionary = ARM_IK.solve_two_bone(shoulder, elbow, hand, target, 0.274, 0.273)
	assert(bool(result["reachable"]), "A target inside the arm reach must be reachable")
	assert(absf(shoulder.distance_to(result["elbow"]) - 0.274) < 0.001, "Upper arm length must be preserved")
	assert(absf(result["elbow"].distance_to(result["hand"]) - 0.273) < 0.001, "Forearm length must be preserved")
	assert(result["hand"].distance_to(target) < 0.001, "Reachable hand target must be reached")


func _test_arm_ik_clamps_unreachable_target() -> void:
	var result: Dictionary = ARM_IK.solve_two_bone(
		Vector3.ZERO, Vector3.UP, Vector3.UP * 0.4, Vector3(0.0, 0.0, 2.0), 0.274, 0.273
	)
	assert(not bool(result["reachable"]), "A target outside the arm reach must be marked unreachable")
	assert(absf(result["hand"].length() - (0.274 + 0.273 - 0.001)) < 0.002,
		"An unreachable target must be clamped to the maximum arm reach")


func _test_pd_zero_error() -> void:
	var result: Dictionary = PD.compute_joint_torque(
		Basis.IDENTITY, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO, 1.0, 100.0, 10.0, 100.0
	)
	assert(result["torque"].length() < 0.0001, "A joint at its target with zero velocity must produce no torque")


func _test_pd_torque_limit() -> void:
	var target := Basis(Vector3.UP, PI * 0.5)
	var result: Dictionary = PD.compute_joint_torque(
		Basis.IDENTITY, target, Vector3.ZERO, Vector3.ZERO, 1.0, 100.0, 0.0, 2.0
	)
	assert(result["saturated"], "Large PD correction must report torque saturation")
	assert(result["torque"].length() <= 2.001, "PD torque must respect its configured limit")


func _test_linear_force_limit() -> void:
	var force := PD.compute_linear_force(
		Vector3.ZERO, Vector3(10.0, 0.0, 0.0), Vector3.ZERO, Vector3.ZERO, 100.0, 0.0, 50.0
	)
	assert(absf(force.length() - 50.0) < 0.001, "Linear spring force must be clamped to max_force")
