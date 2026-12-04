class_name APLGripManager
extends RefCounted

var left_grip: Variant = null
var right_grip: Variant = null

func set_grip(hand_name: StringName, hit: Dictionary) -> void:
	if hand_name == &"hand_l":
		left_grip = hit
	else:
		right_grip = hit

func clear_grip(hand_name: StringName) -> void:
	if hand_name == &"hand_l":
		left_grip = null
	else:
		right_grip = null

func has_any_grip() -> bool:
	return left_grip != null or right_grip != null
