class_name LocomotionCharacter
extends CharacterBody3D
## Third person locomotion character.
##
## One physics frame, in order:
##   1. intent (ZQSD / gamepad / test input) and camera yaw,
##   2. jump, landing and turn in place states,
##   3. facing rotation, planar acceleration, gravity, move_and_slide,
##   4. motion matching search against the pose displayed last frame,
##   5. animation advance and skeleton write (source + target blend),
##   6. pose feature extraction for the next search,
##   7. procedural body motion (pelvis, torso, secondary),
##   8. foot placement and analytic foot IK,
##   9. debug overlay and HUD.
##
## The matching reads the pose of frame N to decide what plays on frame N+1,
## which is the same one frame latency an AnimationTree based system has, but
## every decision stays explicit and can be printed.

signal telemetry(info: Dictionary)

enum State { GROUND, TURN, AIR, LAND, CLIMB }

@export var config: LocomotionConfig
@export var camera_rig_path: NodePath = ^"../CameraRig"

var state := State.GROUND
var skeleton: Skeleton3D
var rig: LocomotionRigProfile
var database: MotionDatabase

var _camera_rig: Node3D
var _movement := LocomotionMovementController.new()
var _matching := MotionMatchingController.new()
var _animation := AnimationController.new()
var _extractor := PoseExtractor.new()
var _body := BodyMotion.new()
var _placement := FootPlacement.new()
var _foot_ik := FootIK.new()
var _balance := Balance.new()
var _step := StepDrive.new()
var _foot_bones := PackedInt32Array([-1, -1])
var _transition := TransitionManager.new()
var _warping := MotionWarping.new()

var _target := MotionTarget.new()
var _overlay: LocomotionOverlay
var _hud: LocomotionHUD

var _yaw := 0.0
var _desired_facing := 0.0
var _angular_velocity := 0.0
var _speed := 0.0
var _acceleration_local := Vector3.ZERO
var _velocity_local := Vector3.ZERO
var _previous_velocity := Vector3.ZERO
var _previous_position := Vector3.ZERO
var _search_timer := 0.0
var _elapsed := 0.0
var _hud_timer := 0.0
var _prediction := PackedVector3Array()
var _intent := {}
var _body_debug := {}
var _ik_debug := {}
var _balance_debug := {}
var _balance_lean := 0.0
var _balance_lean_side := 0.0
## Last frame's verdict of [StepDrive] (the telemetry is built after the
## module measured the next pose, which resets its own flag).
## Time left before the balance applies again after a mantle.
var _mantle_grace := 0.0
var _forced_search := true
var _show_overlay := true

var _jump_clip := -1
## A full jump cycle: takeoff, air and landing in one clip.
var _jump_full_clip := -1
## A jump with a run up, chosen above a walking speed at takeoff.
var _jump_run_clip := -1
var _fall_clip := -1
var _climb_clip := -1
var _climb_sprint_clip := -1
var _turn_left_clip := -1
var _turn_right_clip := -1
var _climb_time := 0.0
## Time left before a released climb may grab the same wall again.
var _climb_cooldown := 0.0
var _jump_full := false
var _facing_rate_scale := 1.0
var _air_time := 0.0
var _air_phase := 0
var _land_timer := 0.0
var _turn_timer := 0.0
var _last_turn := -10.0
var _turn_direction := Vector3.ZERO
var _last_intent_direction := Vector3.ZERO
var _failed := false
var _step_ups := 0
var _step_debug := "-"


func _ready() -> void:
	if config == null:
		config = LocomotionConfig.new()
	rig = config.rig()
	LocomotionInput.ensure_actions()
	_movement.name = "Movement"
	_matching.name = "MotionMatching"
	_animation.name = "Animation"
	_body.name = "BodyMotion"
	add_child(_movement)
	add_child(_matching)
	add_child(_animation)
	add_child(_body)
	_movement.setup(config)

	var model: Node = get_node_or_null("Model")
	if model == null:
		model = self
	skeleton = _find_skeleton(model)
	if skeleton == null:
		push_error("[LocomotionCharacter] no Skeleton3D found under Model")
		_failed = true
		return

	database = MotionDatabase.load_from(config.database_path)
	if database == null and config.auto_bake_if_missing:
		push_warning("[LocomotionCharacter] database missing, baking it now")
		database = MotionDatabaseBaker.bake(config)
	if database == null:
		push_error("[LocomotionCharacter] no motion matching database at %s" % config.database_path)
		_failed = true
		return
	if database.bone_count != rig.feature_bones.size():
		push_warning("[LocomotionCharacter] database feature layout differs from the rig profile; re-bake it")

	if not _matching.setup(config, database):
		push_error("[LocomotionCharacter] motion matching setup failed")
		_failed = true
		return
	if not _animation.setup(skeleton, rig, config, database):
		push_error("[LocomotionCharacter] animation setup failed")
		_failed = true
		return
	_body.configure(skeleton, rig)
	_placement.configure(skeleton, rig, get_world_3d().direct_space_state, get_rid())
	_foot_ik.configure(skeleton, rig)
	_step.configure(config)
	_extractor.configure(skeleton, rig)
	_foot_bones[0] = skeleton.find_bone(rig.model_bone(rig.left_foot_bone))
	_foot_bones[1] = skeleton.find_bone(rig.model_bone(rig.right_foot_bone))

	_jump_clip = _matching.find_clip("Jump01 - Begin")
	_fall_clip = _matching.find_clip("Fall01")
	# The pack brings complete jump cycles and wall climbs: they are played by
	# role, so the jump no longer depends on a fall clip existing.
	_jump_full_clip = _matching.find_role_clip("jump_full")
	_jump_run_clip = _matching.find_role_clip("jump_run")
	_climb_clip = _matching.find_role_clip("climb")
	_climb_sprint_clip = _matching.find_role_clip("climb_sprint")
	_turn_left_clip = _matching.find_turn_clip(true)
	_turn_right_clip = _matching.find_turn_clip(false)

	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(config.max_slope_deg)
	floor_stop_on_slope = true
	safe_margin = 0.002

	_yaw = rotation.y
	var idle := _matching.find_clip("Idle01")
	if idle >= 0:
		_animation.set_immediate(idle, 0.0)
	_animation.advance(0.0, 0.0)
	_extractor.extract(_target, _yaw, 0.016, 0.0, 0.0, _animation.contacts())
	_prediction.resize(config.trajectory_samples)
	_target.set_trajectory(_prediction, global_position, _yaw)

	_camera_rig = get_node_or_null(camera_rig_path) as Node3D
	if _camera_rig == null and is_inside_tree():
		_camera_rig = get_tree().get_first_node_in_group("locomotion_camera") as Node3D
	if _camera_rig != null and _camera_rig.has_method("set_target"):
		_camera_rig.set_target(self)

	if config.show_overlay:
		_overlay = LocomotionOverlay.new()
		_overlay.name = "LocomotionOverlay"
		add_child(_overlay)
		_show_overlay = true
	if config.show_hud:
		_hud = LocomotionHUD.new()
		_hud.name = "LocomotionHUD"
		add_child(_hud)

	_previous_velocity = velocity
	print("[LocomotionCharacter] ready: %s" % database.describe())


func _physics_process(delta: float) -> void:
	if _failed:
		return
	_elapsed += delta
	_climb_cooldown = maxf(_climb_cooldown - delta, 0.0)
	_mantle_grace = maxf(_mantle_grace - delta, 0.0)
	var delta_position := global_position - _previous_position
	_previous_position = global_position
	if delta_position.length() > 1.0:
		# Teleported or respawned: every world anchor belongs to the old place.
		_placement.reset()
		_balance.reset()
		_step.reset()
	_movement.poll()
	_toggle_debug()
	_update_camera_yaw()
	_intent = _movement.intent()
	_desired_facing = _yaw
	if bool(_intent.get("has_input", false)):
		_desired_facing = RotationSystem.desired_yaw(_intent["direction"])
	# The camera orbit is how the player looks around: standing still, the
	# character turns with the view instead of staying planted while the camera
	# swings round it. The turn is slow, so it reads as looking around.
	_facing_rate_scale = 1.0
	if state == State.GROUND and Vector2(velocity.x, velocity.z).length() < 0.3 \
			and not bool(_intent.get("has_input", false)) \
			and _camera_rig != null and _camera_rig.has_method("get_yaw"):
		if absf(wrapf(_movement.camera_yaw - _yaw, -PI, PI)) > deg_to_rad(12.0):
			_desired_facing = _movement.camera_yaw
			_facing_rate_scale = 0.18
	# A direction the matching has not seen yet deserves an immediate search:
	# the 0.07 s cadence alone needs three frames to notice a sharp turn or a
	# reversal, which reads as the character ignoring the stick.
	var wanted_direction: Vector3 = _intent.get("direction", Vector3.ZERO)
	if wanted_direction.distance_to(_last_intent_direction) > 0.3:
		_last_intent_direction = wanted_direction
		_forced_search = true

	var planar := Vector2(velocity.x, velocity.z).length()

	if _movement.jump_pressed and state == State.GROUND and is_on_floor():
		_start_jump()
	elif _climb_clip >= 0 and _wants_climb():
		_start_climb()

	match state:
		State.AIR:
			_update_air(delta)
		State.LAND:
			_land_timer -= delta
			if _animation.consume_special_finished() or _land_timer <= 0.0:
				state = State.GROUND
				_air_phase = 0
				# Fade the takeoff or fall pose out so the locomotion pose can
				# take over instead of holding the last jump frame.
				_animation.stop_special(0.18)
				_forced_search = true
		State.TURN:
			_update_turn(delta)
		State.CLIMB:
			_update_climb(delta)
		_:
			_maybe_start_turn(planar)

	# --- Facing rotation.
	if state == State.TURN and _warping.is_active():
		_yaw = _warping.advance_yaw(delta)
		_angular_velocity = 0.0
	else:
		var scale := _facing_rate_scale if state == State.GROUND else 0.35
		# A planted foot cannot sweep the ground faster than a step. At the full
		# 540 deg/s a foot 0.25 m from the body slid at 1.5 m/s (measured:
		# 1.54 m/s, like walking on ice). Below the turn in place speed the
		# body pivots at pivot_rate_deg and the turn clip takes the sharp ones.
		if state == State.GROUND and _speed < config.turn_in_place_max_speed * 1.4:
			scale = minf(scale, clampf(config.pivot_rate_deg / maxf(config.turn_rate_deg, 1.0), 0.05, 1.0))
		# The body turns *around the planted foot*, not around the capsule
		# centre: the centre rotation swept the foot across the ground.
		var anchors := PackedVector3Array([_foot_world(0), _foot_world(1)])
		var turn_result := RotationSystem.update(_yaw, _desired_facing, _angular_velocity, delta, config, scale)
		_yaw = turn_result["yaw"]
		_angular_velocity = turn_result["angular_velocity"]
		rotation.y = _yaw
		_pivot_around_foot(anchors)

	# --- Desired velocity, slope adaptation and gravity.
	var desired_velocity := Vector3.ZERO
	if bool(_intent.get("has_input", false)):
		desired_velocity = _intent["direction"] * float(_intent["speed"])
		if is_on_floor() and state == State.GROUND:
			desired_velocity *= AccelerationSystem.slope_factor(get_floor_normal(), config)
	# A turn in place pivots on the spot: the warp rotates the body while the
	# feet stay planted, so translating during it drags both soles across the
	# ground (a one second pivot at run speed slid them ~3 m). The movement
	# resumes the frame the turn ends.
	# --- Balance at an edge (last frame's foot placement). A foot the
	# animation plants with no ground under it is over the void: the body leans
	# over the edge and then commits, so the character falls instead of
	# standing in the air on the capsule rim.
	# Suspended right after a mantle: landing on the wall top puts the feet at
	# its far edge for a moment, and tipping there would drop the body off the
	# wall it just climbed.
	var standing := state == State.GROUND and is_on_floor() and _mantle_grace <= 0.0
	_balance_debug = _balance.update(delta, config, _placement, standing, global_position, _yaw)
	_balance_lean = float(_balance_debug.get("lean_deg", 0.0))
	_balance_lean_side = float(_balance_debug.get("lean_side_deg", 0.0))
	# The balance push is the ground leaving, not a step the ground makes:
	# it is kept aside and added after StepDrive, which would brake it.
	var balance_push := Vector3.ZERO
	if bool(_balance_debug.get("losing", false)):
		balance_push = _balance_debug["push"]
	if state == State.TURN:
		desired_velocity = Vector3.ZERO
	# A reversal at speed (the camera turned round while running) brakes on
	# the spot: the deceleration alone kept the momentum and the body slid.
	var reversing := false
	if state == State.GROUND and _speed > 1.2 and desired_velocity.length() > 0.1:
		reversing = velocity.dot(desired_velocity) < 0.0
	# The steps carry the body: the acceleration system only says where the
	# keys want it, StepDrive says how far the ground may move it (a pose with
	# both feet planted and still cannot start a walk, and a planted foot
	# leads the body by at most step_slack). The wall climb owns its velocity
	# (up along the wall).
	if state != State.CLIMB:
		var integrated := AccelerationSystem.update(
			velocity, desired_velocity, delta, config, is_on_floor(), reversing)
		if state == State.GROUND and is_on_floor():
			integrated = _step.apply(velocity, integrated, delta)
		# The tip is a fall the ground cannot brake, not a step: it is added
		# after the drive, which only holds what the keys ask for.
		velocity = integrated + balance_push
		if is_on_floor() and state != State.AIR:
			velocity.y = 0.0
		else:
			velocity.y -= config.gravity * delta

	move_and_slide()
	if state == State.GROUND:
		_try_step_up(desired_velocity)
		# Walking off a ledge: the floor is gone and the body is falling. The
		# ground state used to keep the walk pose in the air, so the character
		# floated down without any fall animation.
		if not is_on_floor() and velocity.y < -0.2 and delta_position.length() < 1.0:
			_start_fall()
	_speed = Vector2(velocity.x, velocity.z).length()

	# The search plans what the keys ask for, not only where the body is.
	# Planning from the current velocity kept the idle selected while the body
	# was too slow to leave it (a small input never selected a step) and the
	# same speed drove the stride filter, which is a circle StepDrive would
	# close. While the body is slower than the request it is planned for the
	# request; while it is faster (a stop, a release) it is planned from its
	# own momentum, which is the anticipation.
	var has_input := bool(_intent.get("has_input", false))
	var target_velocity := desired_velocity
	var wanted_speed := target_velocity.length()
	var search_speed := _speed
	var prediction_base := velocity
	if has_input:
		search_speed = maxf(_speed, wanted_speed)
		if wanted_speed > Vector2(velocity.x, velocity.z).length() + 0.05:
			prediction_base = target_velocity
	# Against a wall the ground is gone: pushing into it would keep the walk
	# clip cycling the legs under a body that cannot advance (a measured
	# 2 m/s of feet at a body speed of 0). The search plans from the body's
	# own (zero) momentum, so the idle is selected and the legs stop.
	# The probe reads the chest's height: a stair riser passes under it, so
	# the stairs keep their walk and their step up.
	if state == State.GROUND and _blocking_wall() \
			and desired_velocity.dot(get_wall_normal()) < -0.1:
		search_speed = _speed
		prediction_base = velocity

	# --- Motion matching (grounded locomotion only).
	_search_timer -= delta
	if (state == State.GROUND and _search_timer <= 0.0) or _forced_search:
		_search_timer = config.search_interval
		_forced_search = false
		if _target.is_valid():
			var result := _matching.search(_target, _animation.current_clip(), _animation.current_time(), search_speed)
			if result.valid:
				if _animation.current_clip() < 0:
					_animation.set_immediate(result.clip, result.time)
				elif _transition.should_switch(
						config, _animation.current_clip(), result.clip, _animation.blend_progress(), _elapsed) \
						and result.improvement >= config.switch_margin:
					if _animation.play_match(result, _speed):
						_transition.note_switch(_elapsed)

	# --- Animation, then the features the next search will compare.
	_animation.advance(delta, _speed)
	if _extractor.is_ready():
		# Both sides are in the body facing frame: the candidate pose is
		# de-yawed by its own travel yaw at bake and the cost rotates the stored
		# path back by the clip base yaw. Using the velocity direction here
		# instead would compare the pose rotated by the slip angle during every
		# acceleration and reversal.
		_extractor.extract(_target, _yaw, delta, _speed, _angular_velocity, _animation.contacts())
		_prediction = TrajectoryPredictor.predict(global_position, prediction_base, target_velocity,
			config.trajectory_samples, config.trajectory_interval)
		_target.set_trajectory(_prediction, global_position, _yaw)

	# --- Procedural body motion, then foot IK.
	var world_acceleration := (velocity - _previous_velocity) / maxf(delta, 0.0001)
	_previous_velocity = velocity
	var to_local := Basis(Vector3.UP, _yaw).inverse()
	_acceleration_local = to_local * world_acceleration
	_velocity_local = to_local * velocity
	_body_debug = _body.apply(config, {
		"speed": _speed,
		"acceleration_local": _acceleration_local,
		"velocity_local": _velocity_local,
		"angular_velocity": _angular_velocity,
		"floor_normal": get_floor_normal() if is_on_floor() else Vector3.UP,
		"grounded": is_on_floor(),
		"balance_lean_deg": _balance_lean,
		"balance_lean_side_deg": _balance_lean_side,
	}, delta)
	# No foot IK in the air or on a wall: the ground is metres below the body
	# (or beside it), keeping the feet on it would stretch the legs down.
	if state != State.AIR and state != State.CLIMB:
		_placement.update_space(get_world_3d().direct_space_state)
		_placement.update(delta, config, _animation.contacts(),
			state == State.GROUND and absf(_angular_velocity) < 2.5)
		# The animated pose just written is what the next frame's body may
		# follow (StepDrive), so it is measured before the IK moves the feet.
		_step.update(database, _animation)
		_ik_debug = _foot_ik.apply(config, _placement)
	else:
		_ik_debug = {}

	_update_debug_view(delta)


func _foot_world(side: int) -> Vector3:
	var bone := _foot_bones[side]
	if skeleton == null or bone < 0:
		return global_position
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin


## Rotates the body around the planted foot instead of the capsule centre: the
## yaw used to sweep that foot across the ground (a measured 1.5 m/s, skating).
## The shift is only the residual the lock did not catch, capped like it. The
## foot bone is read after `rotation.y` was set, so the skeleton's global
## transform already carries this frame's rotation; only the foot's local pose
## is the one written last frame, which is the pose the sweep is measured on.
func _pivot_around_foot(before: PackedVector3Array) -> void:
	var pivot := Vector3.ZERO
	var count := 0
	for side in 2:
		var foot: FootPlacement.Foot = _placement.left if side == 0 else _placement.right
		if not foot.lock_active or _foot_bones[side] < 0:
			continue
		pivot += _foot_world(side) - before[side]
		count += 1
	if count == 0:
		return
	pivot /= float(count)
	pivot.y = 0.0
	if pivot.length() > config.foot_lock_max:
		pivot = pivot.normalized() * config.foot_lock_max
	global_position -= pivot


func _update_camera_yaw() -> void:
	if _camera_rig == null and is_inside_tree():
		_camera_rig = get_node_or_null(camera_rig_path) as Node3D
		if _camera_rig == null:
			_camera_rig = get_tree().get_first_node_in_group("locomotion_camera") as Node3D
	if _camera_rig != null and _camera_rig.has_method("get_yaw"):
		_movement.camera_yaw = float(_camera_rig.get_yaw())
	else:
		# No camera rig: the intent is world relative. Using the character's
		# own yaw here would feed the facing back into the intent (any held
		# direction would then keep rotating) and the character would spin.
		_movement.camera_yaw = 0.0


func _start_jump() -> void:
	velocity.y = config.jump_velocity
	state = State.AIR
	_air_time = 0.0
	_air_phase = 0
	_land_timer = 0.0
	var air_time := 2.0 * config.jump_velocity / config.gravity
	# The cycle's rate follows the air time. A running cycle gets picked only
	# when it fits that time (a 2.6 s cycle for a 0.5 s jump used to play at
	# five times its speed, which strobes); otherwise the standing jump plays.
	var clip := _jump_full_clip
	if _speed > 2.4 and _jump_run_clip >= 0 and _jump_full_clip >= 0 \
			and database.clip_length[_jump_run_clip] <= 2.2 * air_time:
		clip = _jump_run_clip
	if clip >= 0:
		# A full jump cycle covers takeoff, air and landing: its rate is set
		# so its landing pose plays when the body lands. Without it, the
		# takeoff clip ended in the air and the pose froze there (no fall
		# clip in the database to take over).
		_animation.play_special(clip, 0.1, false)
		_animation.set_special_rate(database.clip_length[clip] / maxf(air_time, 0.2))
		_jump_full = true
		return
	_jump_full = false
	if _jump_clip >= 0:
		_animation.play_special(_jump_clip, 0.1, false)
		_animation.set_special_rate(1.2)


func _update_air(delta: float) -> void:
	_air_time += delta
	if _jump_full:
		if is_on_floor() and velocity.y <= 0.5:
			_start_land()
			return
		if _animation.consume_special_finished():
			if is_on_floor():
				_start_land()
			else:
				# Still falling: the base pose resumes instead of freezing on
				# the last frame of the jump cycle.
				_animation.stop_special(0.2)
				_jump_full = false
		return
	if _air_phase == 0 and _animation.consume_special_finished():
		_air_phase = 1
		if _fall_clip >= 0:
			_animation.play_special(_fall_clip, 0.18, true)
		else:
			# No fall clip: the takeoff clip used to hold its last frame in
			# the air, which read as the jump having no animation at all.
			_animation.stop_special(0.18)
	if is_on_floor() and _air_time > 0.12 and velocity.y <= 0.5:
		_start_land()


## Walking off a ledge: there is no takeoff, so the fall clip starts at once
## instead of a jump cycle that was never triggered.
func _start_fall() -> void:
	state = State.AIR
	_air_phase = 1
	_air_time = 0.0
	_jump_full = false
	if _fall_clip >= 0:
		_animation.play_special(_fall_clip, 0.15, true)
	else:
		_animation.stop_special(0.15)


func _start_land() -> void:
	state = State.LAND
	_air_phase = 2
	# No separate landing clip: the jump cycle already ends on its own landing
	# pose, and the pack's landing clips are dive rolls whose first frames are
	# still in the air. Played from the floor they lifted the feet off it on
	# every jump (the character floated). A fall keeps the fall clip running
	# and the foot IK grounds the pose.
	_land_timer = 0.18 if _jump_full else 0.28
	_jump_full = false

	_air_time = 0.0


## Starts a wall climb when a run (or a jump) runs into a wall.
func _wants_climb() -> bool:
	if state != State.GROUND and state != State.AIR:
		return false
	if _climb_cooldown > 0.0:
		return false
	if not bool(_intent.get("has_input", false)):
		return false
	# Only an input that pushes into the wall grabs it: a released climb used
	# to re-attach on its own next frame, so there was no way to let go.
	if Vector3(_intent.get("direction", Vector3.ZERO)).dot(Vector3(sin(_yaw), 0.0, cos(_yaw))) < 0.5:
		return false
	# The requested speed, not the measured one: against a wall the measured
	# speed is already zero while the player still holds sprint.
	if state == State.GROUND and float(_intent.get("speed", 0.0)) < 2.0:
		return false
	var forward := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var from := global_position + Vector3.UP * 1.1
	var query := PhysicsRayQueryParameters3D.create(
		from, from + forward * 0.65, 0xFFFFFFFF, [get_rid()])
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	# Only a steep surface is a wall: a low slope is walked, not climbed.
	return Vector3(hit["normal"]).y <= 0.5


func _start_climb() -> void:
	state = State.CLIMB
	_climb_time = 0.0
	_air_phase = 0
	velocity = Vector3.ZERO
	# Attach to the wall: the trigger fires up to 0.65 m away, and a climb
	# started that far out spends its first frames drifting in with the chest
	# probe still short of the wall, which fired the mantle immediately.
	var forward := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var from := global_position + Vector3.UP * 1.0
	var reach := PhysicsRayQueryParameters3D.create(
		from, from + forward * 0.85, 0xFFFFFFFF, [get_rid()])
	reach.hit_from_inside = true
	var wall := get_world_3d().direct_space_state.intersect_ray(reach)
	if not wall.is_empty():
		var distance := from.distance_to(Vector3(wall["position"]))
		# Close the gap with a capsule move: a teleport could put the body
		# inside the wall it is about to climb.
		move_and_collide(forward * clampf(distance - 0.36, 0.0, 0.5))
	# The body is already pinned against the wall when the climb starts, so the
	# measured speed is near zero: the requested speed says whether this was a
	# sprint entry (Sprint To Wall Climb) or a jump at the wall.
	var clip := _climb_sprint_clip if _climb_sprint_clip >= 0 and \
		float(_intent.get("speed", 0.0)) > 2.4 else _climb_clip
	if clip >= 0:
		_animation.play_special(clip, 0.12, true)


## Climbs the wall; mantles onto its top, or lets go when the player jumps,
## holds back, or the wall outlives the clip.
func _update_climb(delta: float) -> void:
	_climb_time += delta
	var forward := Vector3(sin(_yaw), 0.0, cos(_yaw))
	velocity = forward * 0.6 + Vector3.UP * config.climb_speed
	# The ledge is reached when the chest clears the wall in front of it: the
	# feet are then one chest below the top, which is exactly what the mantle
	# has to lift. Probing at head height fired the mantle as soon as the climb
	# started on a wall shorter than the character.
	var chest := global_position + Vector3.UP * 1.2 + forward * 0.2
	var query := PhysicsRayQueryParameters3D.create(
		chest, chest + forward * 0.5, 0xFFFFFFFF, [get_rid()])
	# The probe can start inside the wall once the capsule is pressed against
	# it: without this the climb ended on its second frame.
	query.hit_from_inside = true
	if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		_end_climb(true)
		return
	if _movement.jump_pressed or _climb_time > config.climb_max_duration:
		_end_climb(false)
		return
	if bool(_intent.get("has_input", false)) and _intent["direction"].dot(forward) < -0.5:
		_end_climb(false)


func _end_climb(mantle: bool) -> void:
	state = State.AIR
	_air_time = 0.0
	_air_phase = 0 if _fall_clip < 0 else 1
	_jump_full = false
	_animation.stop_special(0.15)
	_climb_cooldown = 0.35
	if mantle:
		# The chest cleared the wall: the feet sit one chest below the top, so
		# lifting by a chest plus forward puts the body on the ledge instead of
		# dropping it back against the wall. The lift is a capsule move, not a
		# teleport: a ceiling or a slab above the ledge has to stop the body,
		# not let it pass through the geometry. A slight forward push only:
		# landing near the far edge of a shallow top put both feet over the
		# void and the balance tipped the body off the wall it had climbed.
		if move_and_collide(Vector3.UP * 1.3) == null:
			move_and_collide(Vector3(sin(_yaw), 0.0, cos(_yaw)) * 0.15)
		_mantle_grace = 0.6
	_forced_search = true


## True when a wall (not a stair step) stands right in front of the chest:
## the low obstacles are the step up's, their short height passes under the
## probe.
func _blocking_wall() -> bool:
	if not is_on_wall():
		return false
	var forward := Vector3(sin(_yaw), 0.0, cos(_yaw))
	var from := global_position + Vector3.UP * 1.1
	var query := PhysicsRayQueryParameters3D.create(
		from, from + forward * 0.6, 0xFFFFFFFF, [get_rid()])
	query.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	return Vector3(hit["normal"]).y <= 0.5


func _maybe_start_turn(planar: float) -> void:
	if not is_on_floor() or planar > config.turn_in_place_max_speed:
		return
	# A second slow turn right after one is a normal re-aim (look left, then
	# right): a long cooldown pivoted the body without the clip and the feet slid.
	if _elapsed - _last_turn < 0.3:
		return
	if not bool(_intent.get("has_input", false)):
		return
	var difference := wrapf(_desired_facing - _yaw, -PI, PI)
	if absf(difference) < deg_to_rad(config.turn_in_place_angle_deg):
		return
	var left := difference > 0.0
	var clip := _turn_left_clip if left else _turn_right_clip
	if clip < 0:
		return
	var amount := clampf(absf(difference), deg_to_rad(60.0), deg_to_rad(175.0))
	# The pivot is over in at most turn_in_place_max_duration: a turn clip is a
	# full second and standing still with the stick held that long reads as a
	# dropped input. The clip plays at the matching rate so its foot steps still
	# finish with the rotation.
	var clip_length := database.clip_length[clip]
	var duration := minf(clip_length, config.turn_in_place_max_duration)
	state = State.TURN
	_last_turn = _elapsed
	_turn_direction = _intent["direction"]
	_turn_timer = duration + 0.2
	_warping.begin_yaw(_yaw, _yaw + signf(difference) * amount, duration)
	_animation.play_special(clip, 0.16, false)
	_animation.set_special_rate(clip_length / maxf(duration, 0.05))


func _update_turn(delta: float) -> void:
	_turn_timer -= delta
	if not is_on_floor():
		_end_turn()
		return
	if _movement.jump_pressed:
		_end_turn()
		return
	if bool(_intent.get("has_input", false)):
		var wanted_turn: Vector3 = _intent["direction"]
		# The player re-aimed mid turn: finish here instead of chasing the
		# new direction with the turn clip (that reads as a spin).
		if wanted_turn.dot(_turn_direction) < 0.76:
			_end_turn()
			return
	# The stick deflection cannot end the turn: the input that starts one is
	# already at full deflection, so ending on magnitude > 0.4 cancelled the
	# turn clip on its second frame and the body whipped around at the normal
	# yaw rate with no animation (exactly the spin the player complained
	# about). Only a re-aim (dot test above), a jump, leaving the ground, or a
	# completed warp end it.
	if not _warping.is_active() or _turn_timer <= 0.0:
		_end_turn()


func _end_turn() -> void:
	state = State.GROUND
	_warping.cancel()
	_animation.stop_special(0.16)
	_forced_search = true
	_search_timer = 0.0


func _toggle_debug() -> void:
	if InputMap.has_action("toggle_hud") and Input.is_action_just_pressed("toggle_hud") and _hud != null:
		_hud.visible = not _hud.visible
	if InputMap.has_action("toggle_overlay") and Input.is_action_just_pressed("toggle_overlay"):
		_show_overlay = not _show_overlay
		if _overlay != null:
			_overlay.visible = _show_overlay


func _update_debug_view(delta: float) -> void:
	if _overlay != null and _show_overlay:
		_overlay.begin()
		_overlay.path(_prediction, Color(1.0, 0.86, 0.2, 0.85))
		if _animation.current_clip() >= 0:
			var frame := database.global_frame_at_time(_animation.current_clip(), _animation.current_time())
			var base := frame * database.traj_count
			var points := PackedVector3Array()
			var rotation_basis := Basis(Vector3.UP, _yaw)
			for sample in database.traj_count:
				points.append(global_position + rotation_basis * database.traj_positions[base + sample])
			_overlay.path(points, Color(0.2, 0.85, 1.0, 0.85))
		for foot in [_placement.left, _placement.right]:
			_overlay.cross(foot.target_position, 0.07, Color(0.25, 1.0, 0.35))
			_overlay.circle(foot.ground_position, 0.09, Color(0.15, 0.75, 0.3))
		_overlay.end()

	if _hud != null and _hud.visible:
		_hud_timer -= delta
		if _hud_timer <= 0.0:
			_hud_timer = 0.08
			_hud.set_text(_build_hud_text())
	telemetry.emit(get_telemetry())


func _build_hud_text() -> String:
	var result := _matching.last_result
	var contacts := _animation.contacts()
	var direction_degrees := rad_to_deg(_desired_facing)
	var prediction_end := _prediction[_prediction.size() - 1] if _prediction.size() > 0 else global_position
	var lines := PackedStringArray()
	lines.append("ADVANCED LOCOMOTION  |  F1 hud  F2 overlay")
	lines.append("state      %s   speed %.2f m/s   facing %+.0f deg   turn %.0f deg/s" % [
		State.keys()[state], _speed, direction_degrees, rad_to_deg(_angular_velocity)])
	lines.append("animation  %s   source %s   blend %.2f   rate %.2f" % [
		_animation.current_name(), _animation.source_name(), _animation.blend_progress(),
		_animation.current_rate()])
	lines.append("match      %s  frame %d/%d  cost %.4f (pose %.4f traj %.4f stride %.4f) %d cands %.2f ms" % [
		result.clip_name, result.frame, database.total_frames, result.cost, result.pose_cost,
		result.trajectory_cost, result.stride_cost, result.candidates, result.elapsed_us / 1000.0])
	lines.append("prediction %.2fm ahead   contacts L %.2f R %.2f   special %s %.2f" % [
		global_position.distance_to(prediction_end), contacts.x, contacts.y,
		_animation.special_name(), _animation.special_weight()])
	lines.append("feet L w %.2f   R w %.2f   pelvis drop %.3f   grounds L %s R %s   balance %+.1f deg" % [
		_placement.left.weight, _placement.right.weight,
		float(_ik_debug.get("pelvis_drop", 0.0)),
		"yes" if _placement.left.grounded else "no",
		"yes" if _placement.right.grounded else "no", _balance_lean])
	lines.append("balance side %+.1f deg   losing %s" % [
		_balance_lean_side, "yes" if bool(_balance_debug.get("losing", false)) else "no"])
	lines.append("steps standing %s   blocked %s" % [
		"yes" if _step.standing else "no",
		"yes" if _step.blocked else "no"])
	lines.append("procedural lean f %+.1f s %+.1f   torso p %+.1f r %+.1f y %+.1f   db %s" % [
		float(_body_debug.get("lean_forward_deg", 0.0)), float(_body_debug.get("lean_side_deg", 0.0)),
		float(_body_debug.get("torso_pitch_deg", 0.0)), float(_body_debug.get("torso_roll_deg", 0.0)),
		float(_body_debug.get("torso_twist_deg", 0.0)), database.describe()])
	return "\n".join(lines)


func get_telemetry() -> Dictionary:
	var contacts := _animation.contacts()
	return {
		"state": State.keys()[state],
		"speed": _speed,
		"vertical_speed": velocity.y,
		"clip": _animation.current_name(),
		"source": _animation.source_name(),
		"blend": _animation.blend_progress(),
		"special": _animation.special_name(),
		"special_weight": _animation.special_weight(),
		"contacts": contacts,
		"cost": _matching.last_result.cost,
		"candidates": _matching.last_result.candidates,
		"search_ms": _matching.last_result.elapsed_us / 1000.0,
		"foot_weight_left": _placement.left.weight,
		"foot_weight_right": _placement.right.weight,
		"pelvis_drop": float(_ik_debug.get("pelvis_drop", 0.0)),
		"balance_lean": _balance_lean,
		"balance_lean_side": _balance_lean_side,
		"balance_losing": bool(_balance_debug.get("losing", false)),
		"step_standing": _step.standing,
		"step_blocked": _step.blocked,
		"searches": _matching.searches,
		"step_ups": _step_ups,
		"step_debug": _step_debug,
		"switches": _transition.switches,
		"yaw": _yaw,
		"position": global_position,
	}


## Climbs a low obstacle (a stair step) after move_and_slide hit a wall.
## CharacterBody3D has no step climbing of its own, and the test course has
## stairs, so the low wall case is handled here: the wall top is probed and the
## body is lifted only when the step is short enough.
func _try_step_up(desired_velocity: Vector3) -> void:
	_step_debug = "no_call"
	if desired_velocity.length() < 0.2 or not is_on_floor():
		_step_debug = "short or airborne"
		return
	# A capsule that catches a step corner reports an up-tilted normal, so the
	# wall test alone misses it: being asked to move and not moving is the
	# reliable signal, the horizontal normal is the cheap one.
	var blocked := false
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().y < 0.35:
			blocked = true
			break
	if not blocked:
		var wanted := Vector2(desired_velocity.x, desired_velocity.z).length()
		var moved := Vector2(velocity.x, velocity.z).length()
		blocked = wanted > 0.6 and moved < wanted * 0.15
	if not blocked:
		_step_debug = "no blocking collision"
		return
	var space := get_world_3d().direct_space_state
	var forward := Vector3(desired_velocity.x, 0.0, desired_velocity.z).normalized()
	var from := global_position + Vector3.UP * 0.1
	var wall_query := PhysicsRayQueryParameters3D.create(from, from + forward * 0.5, 0xFFFFFFFF, [get_rid()])
	var wall := space.intersect_ray(wall_query)
	if wall.is_empty():
		_step_debug = "wall ray missed"
		return
	# Probe straight down above the surface we want to step onto: the wall
	# hit is exactly on the step face, a ray from there can graze its edge.
	var top_from: Vector3 = global_position + forward * 0.36 + Vector3.UP * 1.0
	var top_query := PhysicsRayQueryParameters3D.create(
		top_from, top_from + Vector3.DOWN * 1.4, 0xFFFFFFFF, [get_rid()])
	var top := space.intersect_ray(top_query)
	if top.is_empty():
		_step_debug = "top ray missed"
		return
	var height: float = top["position"].y - global_position.y
	if height <= 0.02 or height > 0.3:
		_step_debug = "height %.2f m" % height
		return
	if Vector3(top["normal"]).y < 0.75:
		_step_debug = "top is not walkable"
		return
	# The lift is a capsule move, not a teleport: a shelf above the step has
	# to stop the body, not let it pass through the geometry.
	if move_and_collide(Vector3.UP * (height + 0.005)) != null:
		_step_debug = "no room above the step"
		return
	move_and_collide(forward * 0.06)
	_step_debug = "ok %.2f m" % height
	_step_ups += 1


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null
