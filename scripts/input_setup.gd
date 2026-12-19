extends Node
## Central InputMap setup. Replaces Unity's .inputactions and InputSystem.
## Runs as an autoload before any gameplay scene.

func _ready() -> void:
	_add_key("throttle", KEY_W)
	_add_key("throttle", KEY_UP)
	_add_key("brake", KEY_S)
	_add_key("brake", KEY_DOWN)
	_add_key("steer_left", KEY_A)
	_add_key("steer_left", KEY_LEFT)
	_add_key("steer_right", KEY_D)
	_add_key("steer_right", KEY_RIGHT)
	_add_key("handbrake", KEY_SPACE)
	_add_key("camera_next", KEY_C)
	_add_key("hud_toggle", KEY_H)
	_add_key("enter_car", KEY_E)
	_add_key("exit_car", KEY_F)
	_add_key("recover_car", KEY_R)
	_add_key("move_forward", KEY_W)
	_add_key("move_back", KEY_S)
	_add_key("move_left", KEY_A)
	_add_key("move_right", KEY_D)
	for i in range(1, 10):
		_add_key("view_%d" % i, KEY_0 + i)

	_pad_axis("throttle", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_pad_axis("brake", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_pad_button("handbrake", JOY_BUTTON_X)
	_pad_button("camera_next", JOY_BUTTON_Y)
	_pad_button("enter_car", JOY_BUTTON_A)
	_pad_button("exit_car", JOY_BUTTON_B)
	_pad_axis("steer_left", JOY_AXIS_LEFT_X, -1.0)
	_pad_axis("steer_right", JOY_AXIS_LEFT_X, 1.0)
	_pad_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_pad_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_pad_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_pad_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)

func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)

func _add_key(action: String, keycode: Key) -> void:
	_ensure(action)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	InputMap.action_add_event(action, ev)

func _pad_button(action: String, button: JoyButton) -> void:
	_ensure(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)

func _pad_axis(action: String, axis: JoyAxis, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)
