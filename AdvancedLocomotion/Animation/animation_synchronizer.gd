class_name AnimationSynchronizer
extends RefCounted
## Keeps the played cycles in sync with the real movement.
##
## Two mechanisms:
##   * playback rate warping (stride length): the clip accelerates or slows so
##     its natural root speed matches the speed the character actually travels,
##   * cycle phase alignment: when a new clip starts, its first frame is nudged
##     by a few frames so the left foot contact lines up with the cycle that is
##     already playing. That is what avoids the "hop" when a walk blends into
##     a run.


## Playback rate that matches a clip natural speed to the current speed.
static func playback_rate(database: MotionDatabase, clip: int, speed: float, config: LocomotionConfig) -> float:
	if clip < 0 or clip >= database.clip_count():
		return 1.0
	if database.clip_categories[clip] == "idle":
		return 1.0
	var natural := database.clip_natural_speed[clip]
	if natural < 0.25:
		return 1.0
	if not config.stride_warp:
		return 1.0
	var rate := speed / natural
	# The playback floor is lower than the stride penalty's: a clip slows
	# down with the body so a planted sole is not dragged (see
	# LocomotionConfig.playback_rate_min), while the search still refuses a
	# clip whose natural speed is far from the requested one.
	return clampf(rate, config.playback_rate_min, config.stride_rate_max)


## Cycle phase (0..1) of a clip at a playback time.
static func phase(database: MotionDatabase, clip: int, time: float) -> float:
	if clip < 0 or clip >= database.clip_count():
		return 0.0
	var frame := database.global_frame_at_time(clip, time)
	return database.phases[frame]


## Nudges a start time by at most [param window] seconds so the target clip
## phase matches the reference phase (the cycle already playing).
static func align_time(
	database: MotionDatabase, clip: int, time: float, reference_phase: float, window: float) -> float:
	if clip < 0 or clip >= database.clip_count():
		return time
	var length := database.clip_length[clip]
	if length <= 0.0:
		return time
	var steps := 9
	var best := time
	var best_distance := INF
	for i in steps:
		var candidate := time + (float(i) / float(steps - 1) * 2.0 - 1.0) * window
		var wrapped := fposmod(candidate, length)
		var distance := absf(wrapf(phase(database, clip, wrapped) - reference_phase, -0.5, 0.5))
		if distance < best_distance:
			best_distance = distance
			best = wrapped
	return best
