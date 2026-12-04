class_name AnimationController
extends Node
## Plays the baked poses and fuses them.
##
## One base track plays the clip the matching selected. A second track plays
## the rule driven states (takeoff, fall, landing, turn in place) additively on
## top of it. A switch between two clips is a *pose fusion* (inertialization,
## [PoseInertialization]): the new clip plays, and the pose displayed before
## the switch is carried as a decaying local offset. Unlike a cross fade, the
## result is a pose a clip actually authored, so a foot is never left halfway
## between two strides.
##
## No AnimationPlayer or AnimationTree is involved: the database already holds
## the per frame local rotations, which makes seeking, scrubbing and blending
## exact and reproducible.

class Track:
	extends RefCounted
	var clip := -1
	var time := 0.0
	var rate := 1.0

	func is_valid() -> bool:
		return clip >= 0


var skeleton: Skeleton3D
var rig: LocomotionRigProfile
var config: LocomotionConfig
var database: MotionDatabase

var _anim_to_skeleton: PackedInt32Array = PackedInt32Array()
var _hips_skeleton := -1
var _hips_anim := -1
var _anim_count := 0
var _hips_rest := Vector3.ZERO

var _source := Track.new()
var _target := Track.new()
var _special := Track.new()

var _fusion := PoseInertialization.new()
## Per bone multiplier of the fusion: the legs are not carried.
var _pose_weights := PackedFloat32Array()

## Baked indices of each side's leg chain, for the fusion weights.
var _leg_bones: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
var _rotation_candidate := PackedFloat32Array()

var _special_blend := 0.0
var _special_target := 0.0
var _special_duration := 0.15
var _special_loops := false
var _special_finished := false

## Pose sampled from the base clip (the raw pose, before the fusion offset).
var _clip_rotations := PackedFloat32Array()
var _clip_hips := Vector3.ZERO
var _rotation_target := PackedFloat32Array()
var _rotation_mix := PackedFloat32Array()
var _rotation_special := PackedFloat32Array()
var _hips_target := Vector3.ZERO
var _hips_mix := Vector3.ZERO
var _hips_special := Vector3.ZERO
var _contacts := Vector2.ONE

var _ready := false


func setup(
	skel: Skeleton3D, rig_profile: LocomotionRigProfile, cfg: LocomotionConfig, db: MotionDatabase) -> bool:
	if skel == null or db == null or rig_profile == null or cfg == null:
		return false
	skeleton = skel
	rig = rig_profile
	config = cfg
	database = db
	_anim_count = database.anim_bone_count
	_anim_to_skeleton.resize(_anim_count)
	var missing := 0
	for i in _anim_count:
		var index := skeleton.find_bone(database.anim_bones[i])
		if index < 0:
			missing += 1
			_anim_to_skeleton[i] = -1
		else:
			_anim_to_skeleton[i] = index
	if missing > 0:
		push_warning("[AnimationController] %d baked bones are missing from the skeleton" % missing)
	var hips_name := rig.model_bone(rig.hips_bone)
	_hips_skeleton = skeleton.find_bone(hips_name)
	_hips_anim = database.anim_bones.find(hips_name)
	_rotation_target.resize(_anim_count * 4)
	_rotation_candidate.resize(_anim_count * 4)
	_clip_rotations.resize(_anim_count * 4)
	_rotation_mix.resize(_anim_count * 4)
	_rotation_special.resize(_anim_count * 4)
	_ready = _hips_skeleton >= 0 and _hips_anim >= 0
	if not _ready:
		push_error("[AnimationController] the hips bone was not resolved")
		return false
	_hips_rest = skeleton.get_bone_rest(_hips_skeleton).origin
	var chains := [
		[rig.left_upper_leg_bone, rig.left_lower_leg_bone, rig.left_foot_bone, rig.left_toe_bone],
		[rig.right_upper_leg_bone, rig.right_lower_leg_bone, rig.right_foot_bone, rig.right_toe_bone],
	]
	for side in 2:
		for humanoid in chains[side]:
			var index := database.anim_bones.find(rig.model_bone(humanoid))
			if index >= 0:
				_leg_bones[side].append(index)
	_pose_weights = _fusion_weights()
	_fusion.configure(_anim_count, _pose_weights, config.fusion_duration, config.fusion_rate)
	return true


## Full fusion everywhere except the legs, which take the new clip at once:
## a carried leg keeps a stride the body is no longer in.
func _fusion_weights() -> PackedFloat32Array:
	var weights := PackedFloat32Array()
	weights.resize(_anim_count)
	weights.fill(1.0)
	for side in 2:
		for index in _leg_bones[side]:
			weights[index] = clampf(config.fusion_leg_weight, 0.0, 1.0)
	return weights


func is_ready() -> bool:
	return _ready


func current_clip() -> int:
	return _target.clip


func current_time() -> float:
	return _target.time


func current_name() -> String:
	if _target.clip < 0:
		return "-"
	return database.clip_names[_target.clip]


func source_name() -> String:
	if _source.clip < 0:
		return "-"
	return database.clip_names[_source.clip]


## 0 right after a switch, 1 when the fusion is settled (the old gate name).
func blend_progress() -> float:
	return 1.0 - _fusion.strength()


func blending() -> bool:
	return _fusion.is_active()


func current_rate() -> float:
	return _target.rate


func current_phase() -> float:
	if _target.clip < 0:
		return 0.0
	return AnimationSynchronizer.phase(database, _target.clip, _target.time)


func contacts() -> Vector2:
	return _contacts


func has_pose() -> bool:
	return _target.clip >= 0 or _special.clip >= 0


func special_active() -> bool:
	return _special.clip >= 0 and _special_target > 0.5


func special_fading() -> bool:
	return _special.clip >= 0 and _special_target <= 0.5


func special_weight() -> float:
	return _special_blend


func special_name() -> String:
	if _special.clip < 0:
		return "-"
	return database.clip_names[_special.clip]


func consume_special_finished() -> bool:
	if not _special_finished:
		return false
	_special_finished = false
	return true


## Starts the fusion towards a matched frame. Ignored when a special state plays.
func play_match(result: MotionMatchingController.MatchResult, speed: float) -> bool:
	if not _ready or result == null or not result.valid:
		return false
	if special_active():
		return false
	if _target.clip == result.clip:
		return false
	var time := result.time
	if config.phase_align and _target.clip >= 0 and database.clip_loops[result.clip] != 0:
		time = AnimationSynchronizer.align_time(database, result.clip, time, current_phase(), 0.12)
	if config.fusion_enabled and _target.clip >= 0:
		time = _best_entry_time(result.clip, time)
		# Sample the new base and capture the delta with the pose displayed
		# last frame: the first frame of the new clip is written with the old
		# pose, then the offset decays. A fading special state is taken from
		# the base instead, so its own weight does not get counted twice.
		AnimationBlender.sample_rotations(database, result.clip, time, _rotation_target, _hips_anim)
		_hips_target = AnimationBlender.sample_hips(database, result.clip, time, _hips_rest)
		var from_rotations: PackedFloat32Array = _rotation_mix
		if _special_blend > 0.001:
			from_rotations = _clip_rotations
		_fusion.capture(_rotation_target, from_rotations)
	else:
		_fusion.clear()
	_source.clip = _target.clip
	_source.time = _target.time
	_source.rate = _target.rate
	_target.clip = result.clip
	_target.time = time
	_target.rate = AnimationSynchronizer.playback_rate(database, result.clip, speed, config)
	return true


## Entry frame search: among the frames around the matched time, keep the one
## whose pose (in the space the fusion carries) is closest to the pose on
## screen. The matched frame still wins ties: every step away costs a little,
## so the search only moves when the pose really is closer there.
func _best_entry_time(clip: int, time: float) -> float:
	if not config.transition_pose_search or _rotation_mix.size() < 4:
		return time
	var frames := maxf(1.0, float(database.clip_frame_count[clip]))
	var frame_time := database.clip_length[clip] / frames
	var steps := int(config.transition_pose_window / maxf(frame_time, 0.0001))
	if steps < 1:
		return time
	var best := time
	var best_cost := INF
	for step in range(-steps, steps + 1):
		var candidate := clampf(time + float(step) * frame_time, 0.0,
			database.clip_length[clip] - 0.0001)
		AnimationBlender.sample_rotations(database, clip, candidate, _rotation_candidate, _hips_anim)
		# Two degrees per frame away from the matched one: a pose gain has to be
		# worth giving up the phase the matching chose, which is what keeps the
		# foot plants where the search put them. Without it the window is free
		# and a 0.1 s drift silently overwrites the phase alignment.
		var cost := _pose_distance(_rotation_candidate, _rotation_mix) \
			+ absf(float(step)) * 2.0
		if cost < best_cost:
			best_cost = cost
			best = candidate
	return best


## Sum of the per bone angles between two poses, weighted like the fusion.
## The legs are left out on purpose: entering on a frame chosen for its leg
## pose was measured to slide a planted foot (0.02 to 0.12 m/s), because the
## phase the matching picked is what keeps the plants under the body.
func _pose_distance(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var total := 0.0
	for bone in mini(_pose_weights.size(), mini(a.size(), b.size()) / 4):
		var weight := _pose_weights[bone]
		if weight < 0.5:
			continue
		var base := bone * 4
		var first := Quaternion(a[base], a[base + 1], a[base + 2], a[base + 3])
		var second := Quaternion(b[base], b[base + 1], b[base + 2], b[base + 3])
		total += rad_to_deg(first.angle_to(second)) * weight
	return total


## Starts a clip without a fusion (used for the very first pose).
func set_immediate(clip: int, time: float) -> void:
	if clip < 0:
		return
	_target.clip = clip
	_target.time = time
	_target.rate = 1.0
	_source.clip = -1
	_fusion.clear()


## Rate of the special track. Capped: a long clip squeezed into a short state
## (a 2.6 s jump cycle over a 0.5 s air time) steps five frames per displayed
## frame and reads as a strobe.
func set_special_rate(rate: float) -> void:
	if _special.clip >= 0:
		_special.rate = clampf(rate, 0.05, 1.6)


func play_special(clip: int, blend_time: float, loops: bool) -> bool:
	if not _ready or clip < 0 or clip >= database.clip_count():
		return false
	_special.clip = clip
	_special.time = 0.0
	_special.rate = 1.0
	_special_loops = loops
	_special_finished = false
	_special_duration = maxf(blend_time, 0.01)
	_special_target = 1.0
	return true


func stop_special(blend_time := 0.15) -> void:
	_special_target = 0.0
	_special_duration = maxf(blend_time, 0.01)


## Advances the tracks, fuses the poses and writes them to the skeleton.
func advance(delta: float, speed: float) -> void:
	if not _ready:
		return
	if _target.clip >= 0:
		# The rate follows the body's speed exactly: the feet sweep at the
		# speed the body travels, so a planted sole is not dragged. A
		# smoothing here lagged the sweep behind the body and StepDrive (which
		# reads it) had to cap every acceleration: measured, the slow walk
		# stuttered between 0.50 and 1.20 m/s and the sprint took 1.8 s to
		# reach 5 m/s.
		_target.rate = AnimationSynchronizer.playback_rate(database, _target.clip, speed, config)
		_advance_track(_target, delta)
	if _special.clip >= 0:
		_advance_track(_special, delta)
		_special_blend = move_toward(_special_blend, _special_target, delta / maxf(_special_duration, 0.01))
		if not _special_loops and _special.time >= database.clip_length[_special.clip] - 0.0001 \
				and _special_target > 0.5 and not _special_finished:
			_special_finished = true
		if _special_target <= 0.0 and _special_blend <= 0.0001:
			_special.clip = -1
	_write_pose(delta)
	if not _fusion.is_active():
		_source.clip = -1


func _advance_track(track: Track, delta: float) -> void:
	if track.clip < 0:
		return
	var length := database.clip_length[track.clip]
	track.time += delta * track.rate
	if database.clip_loops[track.clip] != 0:
		track.time = fposmod(track.time, maxf(length, 0.0001))
	elif track.time > length:
		track.time = length


func _track_contacts(track: Track) -> Vector2:
	if track.clip < 0:
		return Vector2.ONE
	return database.contacts_at_frame(database.global_frame_at_time(track.clip, track.time))


func _write_pose(delta: float) -> void:
	if _target.clip < 0 and _special.clip < 0:
		return
	var has_base := _target.clip >= 0
	if has_base:
		AnimationBlender.sample_rotations(database, _target.clip, _target.time, _clip_rotations, _hips_anim)
		_clip_hips = AnimationBlender.sample_hips(database, _target.clip, _target.time, _hips_rest)
		_hips_mix = _clip_hips
		_fusion.apply(_clip_rotations, delta, _rotation_mix)
		# While the fusion plays, the displayed pose still belongs to the
		# previous clip: its contacts must be kept with it, otherwise a foot
		# that the previous pose has lifted is treated as planted and the leg
		# is pulled to the ground.
		if not _fusion.is_active():
			_contacts = _track_contacts(_target)
	if _special.clip >= 0 and _special_blend > 0.0:
		AnimationBlender.sample_rotations(database, _special.clip, _special.time, _rotation_special, _hips_anim)
		_hips_special = AnimationBlender.sample_hips(database, _special.clip, _special.time, _hips_rest)
		var weight := clampf(_special_blend, 0.0, 1.0)
		if not has_base:
			AnimationBlender.blend_rotations(_rotation_special, _rotation_special, 0.0, _rotation_mix)
			_hips_mix = _hips_special
			_contacts = _track_contacts(_special)
		else:
			AnimationBlender.blend_rotations(_rotation_mix, _rotation_special, weight, _rotation_mix)
			_hips_mix = _hips_mix.lerp(_hips_special, weight)
			_contacts = _contacts.lerp(_track_contacts(_special), weight)
	for bone in _anim_count:
		var skeleton_bone := _anim_to_skeleton[bone]
		if skeleton_bone < 0:
			continue
		var base := bone * 4
		skeleton.set_bone_pose_rotation(skeleton_bone, Quaternion(
			_rotation_mix[base], _rotation_mix[base + 1], _rotation_mix[base + 2], _rotation_mix[base + 3]))
	if _hips_skeleton >= 0:
		skeleton.set_bone_pose_position(_hips_skeleton, _hips_mix)
