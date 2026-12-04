@tool
class_name APLLocomotionSettings
extends Resource
## Centralized locomotion, IK, climbing, wall-run, and interaction parameters.

@export_group("Movement Speeds (m/s)")
@export_range(0.3, 4.0, 0.1) var walk_speed: float = 1.65
@export_range(1.5, 7.0, 0.1) var run_speed: float = 4.20
@export_range(3.0, 11.0, 0.1) var sprint_speed: float = 6.80
@export_range(0.3, 3.0, 0.1) var crouch_speed: float = 1.05
@export_range(0.2, 2.0, 0.05) var crawl_speed: float = 0.62

@export_group("Acceleration & Inertia")
@export_range(2.0, 40.0, 0.5) var acceleration: float = 14.0
@export_range(2.0, 45.0, 0.5) var deceleration: float = 18.0
@export_range(2.0, 60.0, 0.5) var brake_deceleration: float = 28.0
@export_range(0.0, 1.0, 0.05) var air_control: float = 0.25
@export_range(0.5, 4.0, 0.1) var inertia_lean_scale: float = 1.0

@export_group("Rotation & Stepping")
@export_range(60.0, 720.0, 15.0) var turn_speed_deg: float = 260.0
@export_range(20.0, 120.0, 5.0) var turn_in_place_angle_deg: float = 42.0
@export_range(0.15, 0.80, 0.02) var step_duration: float = 0.34
@export_range(0.04, 0.35, 0.01) var step_height: float = 0.13
@export_range(0.15, 0.90, 0.02) var max_stride_length: float = 0.62
@export_range(0.05, 0.30, 0.01) var foot_lock_release_dist: float = 0.16

@export_group("Foot & Arm IK")
@export_range(0.45, 1.05, 0.01) var leg_reach: float = 0.82
@export_range(0.35, 0.75, 0.01) var arm_reach: float = 0.54
@export_range(0.01, 0.25, 0.01) var foot_contact_offset: float = 0.085
@export_range(0.01, 0.20, 0.01) var hand_contact_offset: float = 0.035
@export_range(0.02, 0.30, 0.01) var placement_tolerance: float = 0.05
@export_range(0.2, 2.0, 0.05) var ground_ray_length: float = 1.25
@export_range(15.0, 60.0, 1.0) var max_walkable_slope_deg: float = 46.0

@export_group("Jump, Crouch & Crawl")
@export_range(1.5, 9.0, 0.1) var jump_impulse_velocity: float = 4.9
@export_range(0.50, 0.95, 0.01) var stand_pelvis_height: float = 0.91
@export_range(0.35, 0.70, 0.01) var crouch_pelvis_height: float = 0.54
@export_range(0.12, 0.40, 0.01) var crawl_pelvis_height: float = 0.22
@export_range(1.30, 2.10, 0.05) var stand_headroom_required: float = 1.72
@export_range(0.75, 1.40, 0.05) var crouch_headroom_required: float = 1.05

@export_group("Climbing, Ledge & Wall Run")
@export_range(0.4, 2.0, 0.05) var wall_detect_distance: float = 0.85
@export_range(0.5, 3.0, 0.1) var climb_speed: float = 1.25
@export_range(0.5, 3.0, 0.1) var shimmy_speed: float = 0.95
@export_range(0.15, 0.75, 0.05) var hold_spacing: float = 0.38
@export_range(1.5, 8.0, 0.1) var wall_run_min_speed: float = 3.2
@export_range(0.4, 3.0, 0.1) var wall_run_max_duration: float = 1.6
@export_range(1.0, 6.0, 0.1) var wall_run_wall_push: float = 3.2

@export_group("Physical Interaction (Push / Pull / Grip)")
@export_range(50.0, 900.0, 10.0) var max_push_force: float = 340.0
@export_range(50.0, 900.0, 10.0) var max_pull_force: float = 320.0
@export_range(0.3, 1.5, 0.05) var interaction_reach: float = 0.78
@export_range(0.1, 1.5, 0.05) var hand_grip_spring: float = 1.0
