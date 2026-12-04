@tool
class_name APLPhysicsSettings
extends Resource
## Centralized physics, active ragdoll, PD muscle controller, and balance tuning.

@export_group("Simulation")
@export_range(60, 240, 15) var physics_ticks_per_second: int = 120
@export_range(4, 32, 1) var solver_max_iterations: int = 16
@export var enable_lod: bool = true
@export_range(5.0, 60.0, 1.0) var lod_full_distance: float = 18.0
@export_range(10.0, 100.0, 1.0) var lod_simplified_distance: float = 35.0

@export_group("Body Mass & Friction")
@export_range(40.0, 120.0, 1.0) var total_body_mass: float = 75.0
@export_range(0.0, 2.0, 0.05) var foot_friction: float = 1.15
@export_range(0.0, 2.0, 0.05) var body_friction: float = 0.55
@export_range(0.0, 1.0, 0.05) var linear_damping: float = 0.15
@export_range(0.0, 5.0, 0.1) var angular_damping: float = 0.8

@export_group("PD Joint Control (Stiffness / Damping / Max Torque)")
@export_range(0.0, 2.0, 0.05) var global_muscle_strength: float = 1.0
@export_range(0.0, 500.0, 5.0) var spine_kp: float = 280.0
@export_range(0.0, 80.0, 1.0) var spine_kd: float = 36.0
@export_range(0.0, 400.0, 5.0) var spine_max_torque: float = 190.0

@export_range(0.0, 500.0, 5.0) var chest_kp: float = 260.0
@export_range(0.0, 80.0, 1.0) var chest_kd: float = 34.0
@export_range(0.0, 400.0, 5.0) var chest_max_torque: float = 180.0

@export_range(0.0, 400.0, 5.0) var head_kp: float = 160.0
@export_range(0.0, 60.0, 1.0) var head_kd: float = 24.0
@export_range(0.0, 200.0, 5.0) var head_max_torque: float = 75.0

@export_range(0.0, 400.0, 5.0) var shoulder_kp: float = 150.0
@export_range(0.0, 60.0, 1.0) var shoulder_kd: float = 24.0
@export_range(0.0, 250.0, 5.0) var shoulder_max_torque: float = 95.0

@export_range(0.0, 400.0, 5.0) var elbow_kp: float = 130.0
@export_range(0.0, 60.0, 1.0) var elbow_kd: float = 22.0
@export_range(0.0, 200.0, 5.0) var elbow_max_torque: float = 70.0

@export_range(0.0, 300.0, 5.0) var wrist_kp: float = 90.0
@export_range(0.0, 40.0, 1.0) var wrist_kd: float = 16.0
@export_range(0.0, 120.0, 5.0) var wrist_max_torque: float = 35.0

@export_range(0.0, 600.0, 5.0) var hip_kp: float = 320.0
@export_range(0.0, 80.0, 1.0) var hip_kd: float = 40.0
@export_range(0.0, 500.0, 5.0) var hip_max_torque: float = 280.0

@export_range(0.0, 600.0, 5.0) var knee_kp: float = 300.0
@export_range(0.0, 80.0, 1.0) var knee_kd: float = 38.0
@export_range(0.0, 450.0, 5.0) var knee_max_torque: float = 240.0

@export_range(0.0, 400.0, 5.0) var ankle_kp: float = 220.0
@export_range(0.0, 60.0, 1.0) var ankle_kd: float = 30.0
@export_range(0.0, 250.0, 5.0) var ankle_max_torque: float = 130.0

@export_group("Pelvis Upright & Ground Reaction")
@export_range(0.0, 1000.0, 10.0) var pelvis_upright_kp: float = 420.0
@export_range(0.0, 120.0, 1.0) var pelvis_upright_kd: float = 48.0
@export_range(0.0, 800.0, 10.0) var pelvis_max_upright_torque: float = 360.0
@export_range(0.0, 4000.0, 50.0) var leg_support_kp: float = 2200.0
@export_range(0.0, 400.0, 10.0) var leg_support_kd: float = 240.0
@export_range(0.0, 3500.0, 50.0) var max_leg_support_force: float = 2400.0

@export_group("Balance & Recovery")
@export_range(0.02, 0.45, 0.01) var support_margin: float = 0.11
@export_range(0.05, 0.60, 0.01) var instability_threshold: float = 0.16
@export_range(0.15, 1.00, 0.02) var fall_com_offset_threshold: float = 0.42
@export_range(15.0, 85.0, 1.0) var fall_tilt_degrees: float = 52.0
@export_range(0.2, 1.2, 0.05) var max_corrective_step_distance: float = 0.58
@export_range(0.2, 3.0, 0.1) var balance_correction_gain: float = 1.0
@export_range(0.5, 4.0, 0.1) var fall_recovery_delay: float = 1.15
@export_range(0.5, 4.0, 0.1) var standup_duration: float = 1.45
@export_group("Foot Contact Locking")
@export_range(0.0, 4000.0, 25.0) var foot_lock_kp: float = 900.0
@export_range(0.0, 500.0, 5.0) var foot_lock_kd: float = 180.0
@export_range(0.0, 2500.0, 25.0) var foot_lock_max_force: float = 900.0
