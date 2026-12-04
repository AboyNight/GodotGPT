class_name LocomotionInput
extends RefCounted
## Registers the default actions if the project does not define them.
##
## Physical key codes are used, so the ZQSD layout and the WASD layout are the
## same physical keys: the top left letter key drives forward on both.

const ACTIONS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"walk": [KEY_CTRL],
	"jump": [KEY_SPACE],
	"toggle_hud": [KEY_F1],
	"toggle_overlay": [KEY_F2],
}


static func ensure_actions() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for key: int in ACTIONS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
