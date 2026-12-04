class_name LocomotionCameraRig
extends Node3D
## Third person orbit camera: free mouse look, spring arm with environment
## collision, speed based FOV and a smoothed follow with a small lateral lead.
##
## The rig sits at the character's chest and the arm points up and behind it.
## The SpringArm3D excludes the character itself: without that exclusion the
## arm hits the player's own capsule and the camera is pushed inside the body.
##
## [member pitch] is the look-down angle: positive puts the camera above the
## character and looks down, negative puts it lower and looks up. The movement
## controller reads [method get_yaw] to make ZQSD camera relative.

@export var distance := 4.4
@export var height := 1.5
@export var sensitivity := 0.0028
@export var follow_response := 11.0
## Camera above the character, looking down.
@export var pitch_max_deg := 70.0
## Camera below the character, looking up.
@export var pitch_min_deg := -40.0
@export var pitch_start_deg := 12.0
@export var capture_mouse := true
@export var target_path: NodePath

var yaw := 0.0
var pitch := 12.0

var _target: Node3D
var _pitch_pivot: Node3D
var _spring: SpringArm3D
var _camera: Camera3D
var _speed := 0.0
var _captured := false
var _wants_capture := false


func _ready() -> void:
	add_to_group("locomotion_camera")
	LocomotionInput.ensure_actions()
	_target = get_node_or_null(target_path) as Node3D
	if _target == null:
		_target = get_parent() as Node3D

	_pitch_pivot = Node3D.new()
	_pitch_pivot.name = "Pitch"
	add_child(_pitch_pivot)
	_spring = SpringArm3D.new()
	_spring.name = "SpringArm"
	_spring.spring_length = distance
	_spring.margin = 0.12
	_spring.add_excluded_object(_body_rid())
	_pitch_pivot.add_child(_spring)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = 72.0
	_camera.near = 0.05
	_spring.add_child(_camera)
	_camera.current = true
	pitch = clampf(pitch_start_deg, pitch_min_deg, pitch_max_deg)

	if _target != null:
		global_position = _target.global_position + Vector3(0.0, height, 0.0)
	if capture_mouse and DisplayServer.get_name() != "headless":
		_set_captured(true)


## The RID of the character the rig follows, so the spring arm can ignore it.
func _body_rid() -> RID:
	var body := _target as CollisionObject3D
	if body != null:
		return body.get_rid()
	return RID()


func set_target(node: Node3D) -> void:
	_target = node
	if _spring != null:
		var rid := _body_rid()
		if rid.is_valid():
			_spring.add_excluded_object(rid)


func get_yaw() -> float:
	return yaw


func _set_captured(enable: bool) -> void:
	_wants_capture = enable
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if enable else Input.MOUSE_MODE_VISIBLE)
	_captured = Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	# The capture request made at startup can be ignored until the window owns
	# the focus; without this the mouse look never receives an event.
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN and _wants_capture:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_captured = Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _captured:
		yaw = wrapf(yaw - event.relative.x * sensitivity, -PI, PI)
		pitch = clampf(pitch + event.relative.y * sensitivity, pitch_min_deg, pitch_max_deg)
	if event is InputEventMouseButton and event.pressed and not _captured and _wants_capture:
		_set_captured(true)
	if event.is_action_pressed("ui_cancel"):
		_set_captured(not _wants_capture)


func _physics_process(delta: float) -> void:
	if _target == null:
		return
	var body := _target as CharacterBody3D
	if body != null:
		_speed = Vector2(body.velocity.x, body.velocity.z).length()
	var wanted := _target.global_position + Vector3(0.0, height, 0.0)
	global_position = global_position.lerp(wanted, 1.0 - exp(-delta * follow_response))
	rotation.y = yaw
	# The mesh faces +Z, so the rig's +Z points at its back: rotating the pivot
	# by PI makes the arm extend behind the character. pitch is then the angle
	# above the horizontal, applied around the pivot's local X.
	_pitch_pivot.rotation = Vector3(deg_to_rad(-pitch), PI, 0.0)
	var lead := clampf(_speed / 8.0, 0.0, 1.0) * 0.25
	_spring.position = _spring.position.lerp(Vector3(-lead, 0.0, 0.0), 1.0 - exp(-delta * 4.0))
	_spring.spring_length = lerpf(_spring.spring_length, distance + clampf(_speed, 0.0, 8.0) * 0.045,
		1.0 - exp(-delta * 3.0))
	if _camera != null:
		_camera.fov = lerpf(_camera.fov, 72.0 + clampf(_speed - 1.0, 0.0, 7.0) * 1.6, 1.0 - exp(-delta * 2.5))
