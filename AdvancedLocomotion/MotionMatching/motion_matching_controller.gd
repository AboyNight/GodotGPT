class_name MotionMatchingController
extends Node
## Owns the database and runs the search.
##
## Every search walks the frame columns of every eligible clip (strided for
## speed, then refined around the winner) and keeps the frame with the lowest
## cost. Clips tagged turn, jump or fall are rule driven states of the
## character controller, so the search ignores them.


class MatchResult:
	extends RefCounted
	var valid := false
	var clip := -1
	var clip_name := ""
	var frame := -1
	var time := 0.0
	var cost := INF
	## Best cost reached by a frame of the clip that is already playing.
	## A switch only pays when the alternative is clearly cheaper (see
	## [member LocomotionConfig.switch_margin]); that is the "beat the current
	## pose or keep playing" rule that stops the animation oscillating.
	var current_cost := INF
	var improvement := 1.0
	var pose_cost := 0.0
	var velocity_cost := 0.0
	var trajectory_cost := 0.0
	var hip_cost := 0.0
	var stride_cost := 0.0
	var candidates := 0
	var elapsed_us := 0


## Only these categories are locomotion the search may select. Everything else
## (turn, jump, climb, hang, and the retargeted pack's own locomotion, which
## does not fit this model's leg length) is played by a rule instead.
const MOTION_CATEGORIES := ["walk", "run", "sprint", "idle"]

var config: LocomotionConfig
var database: MotionDatabase
var last_result: MatchResult = MatchResult.new()
var searches := 0

var _cost := CostFunction.new()


func setup(cfg: LocomotionConfig, db: MotionDatabase) -> bool:
	if cfg == null or db == null:
		return false
	config = cfg
	database = db
	_cost.setup(db, cfg)
	return true


func is_ready() -> bool:
	return database != null and database.total_frames > 0


## Searches the database for the frame that best matches the target features.
func search(target: MotionTarget, current_clip: int, current_time: float, speed: float) -> MatchResult:
	var result := MatchResult.new()
	if not is_ready() or target == null or not target.is_valid():
		return result
	var started := Time.get_ticks_usec()
	var cache := last_result

	var current_frame := -1
	if current_clip >= 0 and current_clip < database.clip_count():
		current_frame = database.clip_start[current_clip] \
			+ int(round(database.local_frame_position(current_clip, current_time)))

	var best_frame := -1
	var best_cost := INF
	var current_best := INF
	# Same clip, without the continuation bias: the margin must compare the
	# real cost of staying against the real cost of switching.
	var current_best_raw := INF
	var stride := maxi(1, config.search_frame_stride)
	var candidates := 0
	for clip in database.clip_count():
		var category := database.clip_categories[clip]
		if not category in MOTION_CATEGORIES:
			continue
		# A non-looping clip is a transition (the two idle hand-overs are
		# authored as one-shots). Matching can land on it at standstill and the
		# controller then holds its last frame, which is the middle of a step,
		# not an idle. Only cycles are valid steady-state candidates.
		if database.clip_loops[clip] == 0:
			continue
		var start := database.clip_start[clip]
		var count := database.clip_frame_count[clip]
		var switch_bias := 0.0 if clip == current_clip else config.clip_switch_penalty
		var offset := cache.frame - start if cache.valid and cache.clip == clip else -1
		var local := 0
		while local < count:
			var frame := start + local
			var raw_cost := _cost.score(frame, target, speed)
			var cost := raw_cost
			if clip == current_clip and current_frame >= 0:
				cost += minf(absf(float(frame - current_frame)) * config.continuation_bias, config.continuation_bias_max)
			elif offset >= 0:
				# Staying near the previously selected phase costs less than a jump in the clip.
				cost += minf(absf(float(local - offset)) * config.continuation_bias, config.continuation_bias_max)
			if clip != current_clip:
				cost += switch_bias
			if clip == current_clip:
				if cost < current_best:
					current_best = cost
				if raw_cost < current_best_raw:
					current_best_raw = raw_cost
			if cost < best_cost:
				best_cost = cost
				best_frame = frame
			candidates += 1
			local += stride

	if best_frame < 0:
		return result

	# --- Refinement: the strided pass may have skipped the exact best frame.
	var best_clip := database.clip_index_of_frame(best_frame)
	var base := best_frame - database.clip_start[best_clip]
	var low := maxi(base - stride + 1, 0)
	var high := mini(base + stride - 1, database.clip_frame_count[best_clip] - 1)
	for local in range(low, high + 1):
		if local == base:
			continue
		var frame := database.clip_start[best_clip] + local
		var cost := _cost.score(frame, target, speed)
		candidates += 1
		if cost < best_cost:
			best_cost = cost
			best_frame = frame

	result.valid = true
	result.frame = best_frame
	result.clip = database.clip_index_of_frame(best_frame)
	result.clip_name = database.clip_names[result.clip]
	var local_frame := best_frame - database.clip_start[result.clip]
	result.time = database.clip_length[result.clip] * float(local_frame) / maxf(1.0, float(database.clip_frame_count[result.clip]))
	result.cost = best_cost
	result.current_cost = current_best
	if current_best_raw < INF:
		result.improvement = (current_best_raw - best_cost) / maxf(current_best_raw, 0.0001)
	var terms := _cost.details(best_frame, target, speed)
	result.pose_cost = terms["pose"]
	result.velocity_cost = terms["velocity"]
	result.trajectory_cost = terms["trajectory"]
	result.hip_cost = terms["hip"]
	result.stride_cost = terms["stride"]
	result.candidates = candidates
	result.elapsed_us = Time.get_ticks_usec() - started
	last_result = result
	searches += 1
	return result


## State clip by role (`jump_full`, `jump_run`, `jump_down`, `climb`, ...).
func find_role_clip(role: String) -> int:
	if database == null:
		return -1
	var clip := database.clip_index_by_role(role)
	if clip >= 0:
		return clip
	return find_clip(role)


func find_clip(needle: String) -> int:
	var fallback := database.clip_index_by_name(needle)
	if fallback < 0:
		return -1
	var lower := needle.to_lower()
	for clip in database.clip_count():
		var name := database.clip_names[clip].to_lower()
		if name.contains(lower) and name.contains("humanm"):
			return clip
	return fallback


## Turn clips are one shot states, so they are looked up by name and sign.
func find_turn_clip(left: bool) -> int:
	var fallback := -1
	for clip in database.clip_count():
		if database.clip_categories[clip] != "turn":
			continue
		var name := database.clip_names[clip].to_lower()
		var matches := name.contains("left") if left else name.contains("right")
		if not matches:
			continue
		if fallback < 0:
			fallback = clip
		if name.contains("humanm"):
			return clip
	return fallback


func clip_length(clip: int) -> float:
	if clip < 0 or clip >= database.clip_count():
		return 0.0
	return database.clip_length[clip]
