class_name LocomotionTestWorld
extends Node3D
## Test course for the locomotion stack.
##
## The geometry is built in code so the scene file stays readable and the
## course is guaranteed to match the collision it draws: a flat ground, a ramp,
## a staircase, low obstacles to step over, blocks to walk around and a 3 m
## wall to climb. The character starts facing the course, so a first press of
## forward walks into it instead of into the empty field behind the camera.
## ZQSD drives the character, the mouse orbits the camera.

const PLAYER_SCENE := "res://AdvancedLocomotion/Scenes/player.tscn"
const CAMERA_SCRIPT := preload("res://AdvancedLocomotion/Character/orbit_camera.gd")

var player: CharacterBody3D
var camera_rig: Node3D


func _ready() -> void:
	_build_environment()
	# Flat ground, top surface at y = 0.
	_add_box("Ground", Vector3(90.0, 1.0, 90.0), Vector3(0.0, -0.5, 0.0), Vector3.ZERO,
		Color(0.34, 0.38, 0.33), _grid_material(Color(0.34, 0.38, 0.33)))
	# Start arch, framing the view down the course.
	_add_box("ArchLeft", Vector3(0.25, 2.7, 0.25), Vector3(-3.4, 1.35, 0.0), Vector3.ZERO,
		Color(0.62, 0.6, 0.52))
	_add_box("ArchRight", Vector3(0.25, 2.7, 0.25), Vector3(3.4, 1.35, 0.0), Vector3.ZERO,
		Color(0.62, 0.6, 0.52))
	_add_box("ArchTop", Vector3(7.05, 0.3, 0.25), Vector3(0.0, 2.85, 0.0), Vector3.ZERO,
		Color(0.68, 0.64, 0.5))
	_add_label("LOCOMOTION LAB", Vector3(0.0, 3.35, 0.0), Color(0.95, 0.86, 0.62), 80)
	# Ramp rising away from the start, about 14 degrees.
	_add_box("Ramp", Vector3(6.0, 0.4, 9.0), Vector3(0.0, 0.5, -14.0), Vector3(0.24, 0.0, 0.0),
		Color(0.44, 0.4, 0.33))
	_add_label("RAMP", Vector3(-4.2, 1.5, -10.5), Color(0.82, 0.75, 0.55), 44)
	# Staircase, five 22 cm steps.
	for i in 5:
		var height := float(i + 1) * 0.22
		_add_box("Step%d" % i, Vector3(3.0, height, 0.46), Vector3(10.0, height * 0.5, -8.0 - float(i) * 0.46),
			Vector3.ZERO, Color(0.52, 0.5, 0.44))
	# Landing at the top of the staircase, so the test walk can stop on it.
	_add_box("StairTop", Vector3(3.0, 1.1, 2.0), Vector3(10.0, 0.55, -12.4), Vector3.ZERO,
		Color(0.5, 0.48, 0.42))
	_add_label("STAIRS", Vector3(12.6, 1.9, -8.6), Color(0.85, 0.82, 0.65), 44)
	# Low obstacles to step over and blocks to walk around.
	_add_box("StepOverA", Vector3(1.4, 0.24, 0.5), Vector3(-5.0, 0.12, -4.0), Vector3.ZERO,
		Color(0.5, 0.36, 0.3))
	_add_box("StepOverB", Vector3(1.4, 0.24, 0.5), Vector3(-5.0, 0.12, -8.0), Vector3.ZERO,
		Color(0.5, 0.36, 0.3))
	_add_label("STEP UP", Vector3(-6.6, 0.9, -6.0), Color(0.85, 0.62, 0.45), 36)
	_add_box("BlockA", Vector3(1.6, 1.6, 1.6), Vector3(4.0, 0.8, -4.0), Vector3.ZERO,
		Color(0.32, 0.36, 0.44))
	_add_box("BlockB", Vector3(1.2, 2.2, 1.2), Vector3(-2.5, 1.1, -18.0), Vector3.ZERO,
		Color(0.36, 0.32, 0.4))
	# Climb wall: 3 m tall, with a platform behind its ledge. Sprint into it and
	# the climb state takes over; the mantle puts the character on the platform.
	_add_box("ClimbWall", Vector3(4.0, 3.0, 0.6), Vector3(-14.0, 1.5, -16.5), Vector3.ZERO,
		Color(0.36, 0.4, 0.46))
	_add_box("ClimbLedge", Vector3(4.12, 0.14, 0.72), Vector3(-14.0, 3.02, -16.5), Vector3.ZERO,
		Color(0.85, 0.68, 0.25))
	_add_box("ClimbTop", Vector3(4.0, 3.0, 4.4), Vector3(-14.0, 1.5, -19.0), Vector3.ZERO,
		Color(0.44, 0.46, 0.48))
	_add_label("CLIMB", Vector3(-14.0, 4.3, -16.1), Color(0.95, 0.78, 0.35), 48)

	player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	player.name = "Player"
	player.position = Vector3(0.0, 0.1, 2.0)
	# Face -Z, down the course, with the camera behind the character.
	player.rotation.y = PI
	add_child(player)

	camera_rig = Node3D.new()
	camera_rig.name = "CameraRig"
	camera_rig.set_script(CAMERA_SCRIPT)
	camera_rig.set("target_path", NodePath("../Player"))
	add_child(camera_rig)
	camera_rig.set("yaw", PI)
	if camera_rig.has_method("set_target"):
		camera_rig.call("set_target", player)

	print("[LocomotionTestWorld] course ready, ZQSD to move, Shift to sprint, Ctrl to walk, Space to jump")


func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.18, 0.3, 0.5)
	sky_material.sky_horizon_color = Color(0.6, 0.65, 0.72)
	sky_material.ground_bottom_color = Color(0.16, 0.17, 0.16)
	sky_material.ground_horizon_color = Color(0.5, 0.52, 0.5)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_density = 0.008
	environment.ssao_enabled = true

	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-38.0), 0.0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)


func _add_box(
	node_name: String, size: Vector3, position: Vector3, rotation_euler: Vector3, color: Color,
	material: Material = null) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = position
	body.rotation = rotation_euler
	add_child(body)

	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)

	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	if material == null:
		var standard := StandardMaterial3D.new()
		standard.albedo_color = color
		standard.roughness = 0.9
		material = standard
	mesh_instance.material_override = material
	body.add_child(mesh_instance)


## Units on the ground, so speed and foot plant are readable: a 2 m tile with a
## darker edge. The texture is generated at runtime, no imported asset.
func _grid_material(base: Color) -> StandardMaterial3D:
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	image.fill(base)
	var line := base.darkened(0.2)
	for i in size:
		image.set_pixel(i, 0, line)
		image.set_pixel(i, size - 1, line)
		image.set_pixel(0, i, line)
		image.set_pixel(size - 1, i, line)
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	# The ground is 90 m and the box UVs span 0..1: 45 repeats is a 2 m tile.
	material.uv1_scale = Vector3(45.0, 45.0, 1.0)
	material.roughness = 0.95
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material


func _add_label(text: String, position: Vector3, color: Color, font_size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.position = position
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = font_size
	label.pixel_size = 0.0045
	label.modulate = color
	label.outline_size = 8
	label.outline_modulate = Color(0.05, 0.06, 0.07, 0.9)
	label.no_depth_test = false
	add_child(label)
