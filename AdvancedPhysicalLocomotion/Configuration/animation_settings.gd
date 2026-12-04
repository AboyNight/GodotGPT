@tool
class_name APLAnimationSettings
extends Resource
## Centralized Motion Matching and animation database parameters.

@export_group("Library Sources (Original Files Preserved)")
@export var ual1_standard_path: String = "res://Animation/Universal Animation Library[Standard]/UAL1_Standard.glb"
@export var ual1_rm_path: String = "res://Animation/Universal Animation Library[Standard]/UAL1_Standard_RM.glb"
@export var ual2_standard_path: String = "res://Animation/Universal Animation Library 2[Standard]/UAL2_Standard.glb"
@export var ual2_rm_path: String = "res://Animation/Universal Animation Library 2[Standard]/UAL2_Standard_RM.glb"

@export_group("Database Sampling")
@export_range(15.0, 60.0, 5.0) var sample_fps: float = 30.0
@export var database_cache_path: String = "res://AdvancedPhysicalLocomotion/Configuration/motion_db.bin"

@export_group("Motion Matching Cost Weights")
@export_range(0.0, 10.0, 0.1) var pose_weight: float = 1.4
@export_range(0.0, 10.0, 0.1) var bone_velocity_weight: float = 0.75
@export_range(0.0, 10.0, 0.1) var trajectory_weight: float = 2.2
@export_range(0.0, 5.0, 0.05) var continuity_bias: float = 0.18
@export_range(0.0, 2.0, 0.05) var clip_switch_penalty: float = 0.08
@export_range(0.01, 0.30, 0.01) var search_interval: float = 0.08
@export_range(0.0, 2.0, 0.05) var switch_cost_threshold: float = 0.12
@export_range(0.05, 0.50, 0.02) var pose_blend_time: float = 0.16
