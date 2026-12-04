class_name LocomotionMovementController
extends Node
## Reads the player intent (ZQSD, gamepad, or a test script) and turns it into
## a world direction and a target speed.
##
## The character faces where it travels, so the intent is expressed relative to
## the camera yaw: "forward" means "away from the camera". The split between
## desired direction, desired speed and actual velocity is kept explicit so the
## rotation system and the trajectory predictor never have to guess.

var config: LocomotionConfig
var camera_yaw := 0.0
## x = right, y = forward (screen space intent).
var input_vector := Vector2.ZERO
var sprint := false
var walk := false
var jump_pressed := false

var virtual_input := false
var virtual_vector := Vector2.ZERO
var virtual_sprint := false
var virtual_walk := false
var virtual_jump := false


func setup(cfg: LocomotionConfig) -> void:
	config = cfg
	LocomotionInput.ensure_actions()


func poll() -> void:
	jump_pressed = false
	if virtual_input:
		input_vector = virtual_vector
		sprint = virtual_sprint
		walk = virtual_walk
		jump_pressed = virtual_jump
		virtual_jump = false
	else:
		var raw := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		input_vector = Vector2(raw.x, -raw.y)
		sprint = Input.is_action_pressed("sprint")
		walk = Input.is_action_pressed("walk")
		jump_pressed = Input.is_action_just_pressed("jump")
	if input_vector.length() > 1.0:
		input_vector = input_vector.normalized()


## Desired world direction, desired speed and the camera basis of the frame.
func intent() -> Dictionary:
	var magnitude := clampf(input_vector.length(), 0.0, 1.0)
	# The character faces +Z; the camera sits behind it and looks +Z, so its
	# right is -X. Rotating the yaw basis by PI gives the usual
	# forward = -basis.z, right = basis.x convention.
	var basis := Basis(Vector3.UP, camera_yaw + PI)
	var forward := -basis.z
	var right := basis.x
	var direction := Vector3.ZERO
	if magnitude > 0.08:
		direction = (right * input_vector.x + forward * input_vector.y).normalized()
	var maximum := config.run_speed
	if walk:
		maximum = config.walk_speed
	elif sprint:
		maximum = config.sprint_speed
	var speed := maximum * magnitude if magnitude > 0.08 else 0.0
	return {
		"direction": direction,
		"speed": speed,
		"magnitude": magnitude,
		"maximum": maximum,
		"sprint": sprint,
		"walk": walk,
		"has_input": magnitude > 0.08,
	}


## Test hook: drives the controller without a keyboard.
func set_virtual_input(vector: Vector2, sprint_held := false, walk_held := false) -> void:
	virtual_input = true
	virtual_vector = vector.limit_length(1.0)
	virtual_sprint = sprint_held
	virtual_walk = walk_held


func clear_virtual_input() -> void:
	virtual_input = false
	virtual_vector = Vector2.ZERO
	virtual_sprint = false
	virtual_walk = false


func press_virtual_jump() -> void:
	virtual_jump = true
