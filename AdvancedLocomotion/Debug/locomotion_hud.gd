class_name LocomotionHUD
extends CanvasLayer
## Text overlay listing the live state of the stack. Built in code so the test
## scene only needs the character and the camera.

var label: Label


func _ready() -> void:
	layer = 10
	label = Label.new()
	label.position = Vector2(16.0, 12.0)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.94, 0.96, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)


func set_text(text: String) -> void:
	if label != null:
		label.text = text
