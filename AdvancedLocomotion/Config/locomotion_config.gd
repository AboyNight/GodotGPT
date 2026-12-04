class_name LocomotionConfig
extends Resource
## Central configuration of the AdvancedLocomotion stack.
##
## Every tunable lives here (or in [LocomotionRigProfile]) so the controller,
## the motion matching database bake, the procedural layer and the foot IK all
## read the same values instead of scattering magic numbers across scripts.

@export_group("Animation database")
## Binary database written by tools/bake_database.gd. Loading it avoids a bake
## at startup; if it is missing the controller can bake on demand.
@export var database_path := "res://AdvancedLocomotion/Baked/motion_database.bin"
## Skeleton that the clips are retargeted onto at playback time.
@export var model_scene := "res://Animation/Human Basic Motions FREE/Models/HumanM_Model.fbx"
## Folders scanned for clips. Files under a RootMotion folder and files whose
## name contains [RM] are used for calibration only, never for matching.
## Only the male set is baked: the character model is the male skeleton, and
## mixing the two body styles made the silhouette (arm and leg proportions)
## jump at every switch, which read as the matching being unable to decide.
@export var clip_roots: PackedStringArray = [
	"res://Animation/Human Basic Motions FREE/Animations/Male",
	"res://nouvelle animation",
]
## Sampling rate of the baked database. The source clips are authored at 30 fps.
@export var bake_fps := 30.0
@export var auto_bake_if_missing := true
@export var rig_profile: LocomotionRigProfile

@export_group("Movement")
## The source clips were authored at 2.0, 4.0 and 6.0 m/s (their [RM]
## counterparts measure exactly that), so at full input the playback rate is 1.
@export var walk_speed := 2.0
@export var run_speed := 4.0
@export var sprint_speed := 6.0
@export var acceleration := 11.0
@export var sprint_acceleration := 8.5
@export var deceleration := 13.0
## A reversal brakes harder than a normal stop (a 180 degree camera turn at
## run speed): the body used to keep its momentum and slide for a metre.
@export var brake_deceleration := 30.0
@export var turn_rate_deg := 540.0
@export var turn_acceleration_deg := 5400.0
## Rate the body may pivot at while it walks (deg/s). At the full turn rate a
## foot 0.25 m from the body swept the ground at 1.5 m/s (measured: a planted
## foot slid at 1.54 m/s, like walking on ice). Below the turn in place speed
## the pivot is capped and the turn in place clip takes the sharp turns.
@export var pivot_rate_deg := 180.0
@export var air_control := 0.25
@export var gravity := 22.0
@export var jump_velocity := 5.7
## Speed multiplier applied when running up a slope.
@export var slope_speed_penalty := 0.82
## Slopes steeper than this are treated as walls by the controller.
@export var max_slope_deg := 50.0
## Turn in place kicks in below this planar speed.
@export var turn_in_place_max_speed := 1.8
## Facing error that triggers a turn in place animation.
@export var turn_in_place_angle_deg := 30.0
@export var turn_in_place_min_rate_deg := 140.0
@export var turn_in_place_max_rate_deg := 260.0
## A turn in place never keeps the body still longer than this (s): the turn
## clips are a second long, and a held input that does nothing for a second
## reads as a dropped command. The clip is played faster to keep its steps.
@export var turn_in_place_max_duration := 0.7
@export var sprint_is_toggle := false

@export_group("Traversal")
## Wall climb: vertical speed of the climb clip, and the time after which
## the character lets go (a wall longer than the clip reads as a hang).
@export var climb_speed := 1.5
@export var climb_max_duration := 2.8

@export_group("Motion matching")
@export var search_interval := 0.07
## Frames skipped during the first pass of the search, the winner is refined.
@export var search_frame_stride := 2
## Bias per frame that keeps the character inside its current clip.
@export var continuation_bias := 0.008
@export var continuation_bias_max := 0.10
## Fixed cost added to candidates that belong to another clip.
@export var clip_switch_penalty := 0.02
## How much cheaper another clip must be than the clip already playing before
## it takes over (0.12 = 12 %). Without this margin two nearly equal clips
## take turns every search and the character looks like it cannot decide.
@export var switch_margin := 0.12
## Minimum time between two accepted switches (blend stability).
@export var min_switch_interval := 0.10
@export var pose_weight := 1.0
@export var velocity_weight := 0.4
@export var trajectory_weight := 1.15
@export var hip_weight := 0.2
@export var foot_weight := 0.3
## Penalises clips whose natural root speed is far from the current speed.
@export var stride_weight := 0.9
@export var trajectory_samples := 6
@export var trajectory_interval := 0.11
@export var trajectory_sample_weights: PackedFloat32Array = PackedFloat32Array([0.35, 0.55, 0.8, 1.0, 1.25, 1.5])
## Playback rate limits used by stride warping.
@export var stride_rate_min := 0.68
@export var stride_rate_max := 1.42
## Playback rate floor of a locomotion clip (the search keeps its own,
## stride_rate_min): this one lets a clip slow with the body, so a planted
## foot is not dragged. With the 0.68 floor a slow walk (1.2 m/s) played
## the 2 m/s clip at 0.68 and the foot lock's correction was 0.066 m; at
## this floor it plays at 0.6 and the correction is 0.061 m (measured,
## tools/check_step_drive.gd).
@export var playback_rate_min := 0.15
@export var blend_time_min := 0.16
@export var blend_time_max := 0.34
@export var phase_align := true
## Optional per-bone pose weights (humanoid bone name -> weight).
@export var bone_weights: Dictionary = {}

@export_group("Animation fusion")
## Inertialization: the new clip plays while the pose displayed before the
## switch decays on top of it, instead of cross fading two moving clips (which
## leaves a foot between two cycles and lifts the body off the ground).
@export var fusion_enabled := true
## Decay window of the pose offset (the upper body only: the legs and the hips
## position are never carried, see fusion_leg_weight).
@export var fusion_duration := 0.3
## Decay rate (1/s) of the pose offset. Higher is snappier.
@export var fusion_rate := 10.0
## Weight of the leg bones in the fused pose (0 = the legs take the new clip
## immediately). Measured: carrying a leg (0.35) dragged a planted foot at
## 1.26 m/s at a switch, and carrying only the thigh still cost 0.09 m/s where
## not carrying it costs 0.02. The feet win: a leg is never carried, and the
## entry frame search plus the foot lock do the smoothing.
@export var fusion_leg_weight := 0.0
## On a switch, search the frames around the matched one for the pose closest
## to the one on screen, and enter there. The matching only answers "which
## frame of which clip": its neighbourhood holds poses the authors animated
## for this exact moment, and entering on the nearest of them is what makes a
## hand-over read as one motion instead of two (see transition_pose_window).
@export var transition_pose_search := true
## Half width (s) of the entry frame search around the matched time. A tenth of
## a second is inside one stride, so the foot plant it shifts is a few frames.
@export var transition_pose_window := 0.10

@export_group("Procedural body motion")
@export var procedural_enabled := true
@export var lean_forward_max_deg := 12.0
@export var lean_backward_max_deg := 8.0
@export var lean_side_max_deg := 8.0
@export var lean_response := 7.5
@export var pelvis_sway := 0.035
@export var pelvis_bob := 0.018
@export var pelvis_roll_max_deg := 6.0
@export var torso_counter_rotation := 0.32
@export var head_stabilization := 0.68
@export var sway_frequency := 1.6
@export var spring_stiffness := 38.0
@export var spring_damping := 9.0
@export var idle_noise_amplitude := 0.55
@export var slope_align := 0.45

@export_group("Foot IK")
@export var foot_ik_enabled := true
@export var foot_ray_up := 0.65
@export var foot_ray_down := 1.4
@export var pelvis_drop_max := 0.3
@export var reach_margin := 0.98
@export var foot_slope_align := 0.85
## The baked contacts say when the foot region touches, not exactly when the
## sole is planted: a foot lifted by more than this above its ground target
## is not planted and gets no IK, which keeps a swing foot in the air.
@export var foot_lift_range := 0.18
## Planted-foot anchor: horizontal correction is capped (m) and released
## smoothly. It only removes residual skate; it never carries a step.
@export var foot_lock_enabled := true
## Cap of the lock's correction. At 0.08 the lock released early during a
## stop and the idle's feet slid at 0.90 m/s (measured, validate_locomotion);
## at 0.18 the stop is clean (0.06 m/s) but the wall's 0.3 s crossfade (the
## walk clip blended out while the body is already stopped) reaches the cap.
@export var foot_lock_max := 0.18
@export var foot_lock_lift := 0.05
@export var foot_lock_contact := 0.15
@export var foot_lock_grace := 0.16
@export var foot_lock_response := 40.0
@export var foot_lock_release := 14.0

@export_group("Step drive")
## The ground is what carries the body: an idle clip (both feet down, no
## step) cannot *propel* it. Without this, holding a direction while the
## idle pose played glided the character for half a second before the
## search picked a step (measured: 0.442 m at a 0.4 m/s input). The
## ground can always brake the body at deceleration, which is friction.
@export var step_drive_enabled := true

@export_group("Balance")
## A foot the animation plants with no ground under it is over the void. While
## the capsule still touches the floor with its rim only, the body is standing
## on the edge of the world. That is not a stance: the character leans over
## the void, commits, and tips off the edge. The fall itself is the regular AIR
## state (gravity and the fall clip), so it lands wherever the edge leads.
@export var balance_enabled := true
## The foot has to be over the void this long (s) before the body commits.
@export var balance_stumble_time := 0.12
## A foot this close (m) to the body's floor height is down on the ground the
## animation expects; above it the foot is swinging and a drop under it is just
## a step, not a step into the void.
@export var balance_void_lift := 0.16
## Lean towards the void before the body commits (deg).
@export var balance_lean_deg := 14.0
## Push towards the void once committed (m/s), so the capsule leaves the edge.
@export var balance_push_speed := 1.3
## How long the push lasts (s): the body has to leave the ledge in that window.
@export var balance_push_time := 0.45

@export_group("Motion warping")
@export var warp_turns := true
@export var warp_air_jumps := true
@export var stride_warp := true
@export var warp_blend := 0.35

@export_group("Debug")
@export var show_hud := true
@export var show_overlay := true

const DEFAULT_BONE_WEIGHTS := {
	"Hips": 0.35,
	"Spine": 0.7,
	"Chest": 1.0,
	"Neck": 0.9,
	"Head": 0.85,
	"LeftShoulder": 0.8,
	"RightShoulder": 0.8,
	"LeftUpperArm": 0.9,
	"RightUpperArm": 0.9,
	"LeftLowerArm": 1.0,
	"RightLowerArm": 1.0,
	"LeftHand": 1.3,
	"RightHand": 1.3,
	"LeftUpperLeg": 1.2,
	"RightUpperLeg": 1.2,
	"LeftLowerLeg": 1.2,
	"RightLowerLeg": 1.2,
	"LeftFoot": 1.6,
	"RightFoot": 1.6,
	"LeftToes": 1.6,
	"RightToes": 1.6,
}


func rig() -> LocomotionRigProfile:
	if rig_profile == null:
		rig_profile = LocomotionRigProfile.new()
	return rig_profile


func bone_weight(bone: String) -> float:
	if bone_weights.has(bone):
		return float(bone_weights[bone])
	if DEFAULT_BONE_WEIGHTS.has(bone):
		return float(DEFAULT_BONE_WEIGHTS[bone])
	return 1.0


func max_speed() -> float:
	return maxf(walk_speed, maxf(run_speed, sprint_speed))
