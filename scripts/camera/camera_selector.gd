class_name CameraSelector
extends Control

## Runtime-built, bottom-centre camera angle bar (replaces CameraViewSelector.cs).
## One button per FollowCamera view is created from the camera's data, so adding a
## CameraView resource automatically adds a button. Rounded corners use StyleBoxFlat.

@export var camera_path: NodePath
@export var camera_group: StringName = &"camera"
@export var visible_bar: bool = true
@export var bottom_margin: float = 36.0

const ACCENT := Color(1.0, 0.60, 0.10, 0.95)
const IDLE := Color(1.0, 1.0, 1.0, 0.10)
const PANEL := Color(0.04, 0.05, 0.07, 0.55)

class Entry:
	var index: int = 0
	var button: Button
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var hovered: bool = false

var _camera: FollowCamera = null
var _entries: Array[Entry] = []
var _bar: HBoxContainer = null
var _built_count: int = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Pedestrian hides the bar while on foot by looking for this group.
	add_to_group("camera_selector")
	_resolve_camera()
	_rebuild()


func _process(delta: float) -> void:
	if _camera == null or not is_instance_valid(_camera):
		_resolve_camera()
		_rebuild()
	if _camera == null:
		return
	if _camera.views.size() != _built_count:
		_rebuild()
	visible = visible_bar
	_highlight(delta)


# --- Construction ------------------------------------------------------------

func _resolve_camera() -> void:
	_camera = get_node_or_null(camera_path) as FollowCamera
	if _camera == null:
		for node in get_tree().get_nodes_in_group(camera_group):
			_camera = node as FollowCamera
			if _camera != null:
				break
	if _camera == null:
		_camera = _find_camera(get_tree().root)


func _find_camera(node: Node) -> FollowCamera:
	if node is FollowCamera:
		return node
	for child in node.get_children():
		var found := _find_camera(child)
		if found != null:
			return found
	return null


func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_entries.clear()
	_built_count = -1
	if _camera == null:
		return

	var panel := PanelContainer.new()
	panel.name = "CameraBarPanel"
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 0.0
	panel.offset_right = 0.0
	panel.offset_top = -(bottom_margin + 92.0)
	panel.offset_bottom = -bottom_margin
	var panel_box := _rounded_box(PANEL, 20, 18, 14)
	panel.add_theme_stylebox_override("panel", panel_box)
	add_child(panel)

	_bar = HBoxContainer.new()
	_bar.name = "CameraBar"
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.add_theme_constant_override("separation", 10)
	panel.add_child(_bar)

	_add_hint_label("CAMERA", 110.0)

	for i in range(_camera.views.size()):
		var view: CameraView = _camera.views[i]
		var label_text := "%d  %s" % [i + 1, view.name if view != null else "View"]
		_add_view_button(i, label_text)

	_add_hint_label("C", 40.0)
	_built_count = _camera.views.size()


func _add_hint_label(text: String, min_width: float) -> void:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(min_width, 64.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.55))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(label)


func _add_view_button(index: int, text: String) -> void:
	var entry := Entry.new()
	entry.index = index

	var button := Button.new()
	button.name = "View_%d" % index
	button.text = text
	button.custom_minimum_size = Vector2(190.0, 64.0)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)

	entry.normal = _rounded_box(IDLE, 16, 12, 8)
	entry.hover = _rounded_box(IDLE.lightened(0.12), 16, 12, 8)
	var pressed := _rounded_box(ACCENT, 16, 12, 8)
	button.add_theme_stylebox_override("normal", entry.normal)
	button.add_theme_stylebox_override("hover", entry.hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", _rounded_box(Color(0, 0, 0, 0), 0, 0, 0))

	button.pressed.connect(_on_view_pressed.bind(index))
	button.mouse_entered.connect(_on_hover.bind(entry, true))
	button.mouse_exited.connect(_on_hover.bind(entry, false))
	_bar.add_child(button)

	entry.button = button
	_entries.append(entry)


static func _rounded_box(color: Color, radius: int, margin_h: int, margin_v: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	return box


# --- Interaction -------------------------------------------------------------

func _on_view_pressed(index: int) -> void:
	if _camera != null and is_instance_valid(_camera):
		_camera.set_view(index)


func _on_hover(entry: Entry, hovering: bool) -> void:
	entry.hovered = hovering


func _highlight(delta: float) -> void:
	var current := 0
	if _camera.has_method("get_current_view"):
		current = int(_camera.call("get_current_view"))
	var k := 1.0 - exp(-18.0 * delta)
	for entry in _entries:
		var base: Color = ACCENT if entry.index == current else IDLE
		var target := base
		if entry.hovered:
			target = base.lerp(Color.WHITE, 0.12 if entry.index == current else 0.14)
			if entry.index != current:
				target.a = maxf(0.0, target.a - 0.10)
		entry.normal.bg_color = entry.normal.bg_color.lerp(target, k)
		entry.hover.bg_color = entry.hover.bg_color.lerp(target.lightened(0.06), k)
