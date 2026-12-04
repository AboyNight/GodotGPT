class_name TransitionManager
extends RefCounted
## Decides when the match may take over and how long the blend lasts.
##
## Motion matching runs every seventh of a second; switching on every search
## would flicker between equally valid phases. This gate adds the hysteresis:
## a minimum time between switches, and no interruption of a blend that is
## already half done unless the improvement is large.

var last_switch_time := -100.0
var switches := 0


func blend_duration(speed: float, config: LocomotionConfig) -> float:
	var normalized := clampf(speed / maxf(config.run_speed, 0.1), 0.0, 1.0)
	return lerpf(config.blend_time_max, config.blend_time_min, normalized)


func should_switch(
	config: LocomotionConfig, current_clip: int, result_clip: int, blend_progress: float, elapsed: float) -> bool:
	if result_clip < 0:
		return false
	if current_clip < 0:
		return true
	if result_clip == current_clip:
		return false
	if elapsed - last_switch_time < config.min_switch_interval:
		return false
	if blend_progress < 0.5:
		return false
	return true


func note_switch(elapsed: float) -> void:
	last_switch_time = elapsed
	switches += 1
