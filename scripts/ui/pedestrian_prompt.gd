extends Control
## On-foot / exit prompts, ported from CityPedestrianEntry.cs OnGUI().
## Layout, font sizes, colours and the Arabic strings (wrapped in RTL
## embedding marks, like Unity's Rtl()) follow the Unity original.

@export var pedestrian_path: NodePath

const TEXT_COLOR := Color(0.94, 0.97, 1.0, 0.94)
const BUTTON_TEXT_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const INSTRUCTION_ENTER := "اضغط E أو زر A في يد التحكم"
const LABEL_ENTER := "ادخل السيارة"
const LABEL_HINT := "تحرك نحو السيارة للاقتراب من باب السائق"
const LABEL_EXIT := "F  اخرج من السيارة"

var _scale: float = -1.0
var _hint: Label
var _enter_label: Label
var _enter_button: Button
var _exit_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_hint = _make_label()
	_enter_label = _make_label()
	_enter_button = _make_button()
	_exit_button = _make_button()

	_hint.text = _rtl(LABEL_HINT)
	_enter_label.text = _rtl(INSTRUCTION_ENTER)
	_enter_button.text = _rtl(LABEL_ENTER)
	_exit_button.text = _rtl(LABEL_EXIT)

	_enter_button.pressed.connect(_on_enter_pressed)
	_exit_button.pressed.connect(_on_exit_pressed)
	add_child(_hint)
	add_child(_enter_label)
	add_child(_enter_button)
	add_child(_exit_button)


func _process(_delta: float) -> void:
	var view: Vector2 = get_viewport_rect().size
	var s: float = clampf(view.y / 900.0, 0.62, 1.25)
	if absf(s - _scale) > 0.0001:
		_scale = s
		_apply_scale(s)

	var state: int = 0
	var ped := get_node_or_null(pedestrian_path)
	if ped != null and ped.has_method("prompt_state"):
		state = int(ped.call("prompt_state"))

	_hint.visible = state == 2
	_enter_label.visible = state == 1
	_enter_button.visible = state == 1
	_exit_button.visible = state == 3

	match state:
		1:
			var bw: float = 290.0 * s
			var bh: float = 62.0 * s
			var bx: float = view.x * 0.5 - 145.0 * s
			var by: float = view.y - 124.0 * s
			_enter_button.position = Vector2(bx, by)
			_enter_button.size = Vector2(bw, bh)
			_enter_label.position = Vector2(bx - 120.0 * s, by - 34.0 * s)
			_enter_label.size = Vector2(bw + 240.0 * s, 28.0 * s)
		2:
			_hint.position = Vector2(0.0, view.y - 58.0 * s)
			_hint.size = Vector2(view.x, 28.0 * s)
		3:
			_exit_button.position = Vector2(22.0 * s, view.y - 88.0 * s)
			_exit_button.size = Vector2(220.0 * s, 58.0 * s)


func _make_label() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", TEXT_COLOR)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.visible = false
	return label


func _make_button() -> Button:
	var button := Button.new()
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_color_override("font_color", BUTTON_TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", BUTTON_TEXT_COLOR)
	button.add_theme_color_override("font_pressed_color", BUTTON_TEXT_COLOR)
	button.add_theme_color_override("font_focus_color", BUTTON_TEXT_COLOR)
	button.visible = false
	return button


func _apply_scale(s: float) -> void:
	var label_size: int = roundi(18.0 * s)
	var button_size: int = roundi(21.0 * s)
	for label in [_hint, _enter_label]:
		label.add_theme_font_size_override("font_size", label_size)
	for button in [_enter_button, _exit_button]:
		button.add_theme_font_size_override("font_size", button_size)
		button.add_theme_stylebox_override("normal", _button_box(Color(0.42, 0.44, 0.47, 0.90)))
		button.add_theme_stylebox_override("hover", _button_box(Color(0.52, 0.54, 0.57, 0.95)))
		button.add_theme_stylebox_override("pressed", _button_box(Color(0.32, 0.34, 0.37, 0.95)))
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _button_box(bg: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = Color(0.16, 0.18, 0.20, 0.95)
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 6.0
	box.content_margin_right = 6.0
	return box


func _on_enter_pressed() -> void:
	var ped := get_node_or_null(pedestrian_path)
	if ped != null and ped.has_method("request_enter"):
		ped.call("request_enter")


func _on_exit_pressed() -> void:
	var ped := get_node_or_null(pedestrian_path)
	if ped != null and ped.has_method("request_exit"):
		ped.call("request_exit")


static func _rtl(text: String) -> String:
	return "\u202B" + text + "\u202C"
