class_name LocomotionOverlay
extends MeshInstance3D
## Draws the locomotion state in the world: predicted trajectory, matched
## trajectory and foot targets. An ImmediateMesh is rebuilt every frame; the
## overlay is top level so the points are world positions.

var _immediate := ImmediateMesh.new()
var _material := StandardMaterial3D.new()
var _drawing := false


func _ready() -> void:
	mesh = _immediate
	material_override = _material
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.no_depth_test = true


func begin() -> void:
	_immediate.clear_surfaces()
	_immediate.surface_begin(Mesh.PRIMITIVE_LINES, _material)
	_drawing = true


func line(from: Vector3, to: Vector3, color: Color) -> void:
	if not _drawing:
		return
	_immediate.surface_set_color(color)
	_immediate.surface_add_vertex(from)
	_immediate.surface_set_color(color)
	_immediate.surface_add_vertex(to)


func path(points: PackedVector3Array, color: Color) -> void:
	for i in range(1, points.size()):
		line(points[i - 1], points[i], color)


func cross(center: Vector3, size: float, color: Color) -> void:
	line(center - Vector3(size, 0.0, 0.0), center + Vector3(size, 0.0, 0.0), color)
	line(center - Vector3(0.0, 0.0, size), center + Vector3(0.0, 0.0, size), color)
	line(center, center + Vector3(0.0, size, 0.0), color)


func circle(center: Vector3, radius: float, color: Color, segments := 16) -> void:
	var previous := center + Vector3(radius, 0.0, 0.0)
	for i in range(1, segments + 1):
		var angle := TAU * float(i) / float(segments)
		var point := center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		line(previous, point, color)
		previous = point


func end() -> void:
	if not _drawing:
		return
	_immediate.surface_end()
	_drawing = false
