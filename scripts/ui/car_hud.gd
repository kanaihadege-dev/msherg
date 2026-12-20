class_name CarHUD
extends Control

## In-game vehicle card, rebuilt from CarHUD.cs IMGUI / uGUI with Control nodes.
## Shows live speed, gear and RPM; H toggles the whole HUD. A RECOVER CAR button
## arms itself after 0.55 s of being tipped over and rights the car on press.

@export var car_path: NodePath
@export var car_group: StringName = &"car"
@export var accent: Color = Color(1.0, 0.62, 0.16, 1.0)
@export var visible_hud: bool = true
## true: card in the top-right corner. false: original placement above the bottom camera bar.
@export var card_at_top_right: bool = true

const RECOVER_TILT_DOT := 0.25
const RECOVER_CONFIRM_TIME := 0.55
const CARD_W := 282.0
const CARD_H := 154.0
const BAR_W := 254.0
const BAR_H := 12.0
const RECOVER_W := 176.0
const RECOVER_H := 56.0
const BAR_CLEARANCE := 146.0 # 36 camera bar + 92 bar + 18 gap

var car: Node3D = null
var _tipped_time: float = 0.0
var _next_search: float = 0.0
var _ride_height: float = 0.07
var _ride_height_car: Node3D = null

var _card: PanelContainer = null
var _speed_label: Label = null
var _gear_label: Label = null
var _rpm_label: Label = null
var _bar_bg: ColorRect = null
var _bar_red: ColorRect = null
var _bar_fill: ColorRect = null
var _bar_mark: ColorRect = null
var _recover: Button = null
var _recover_normal: StyleBoxFlat = null
var _recover_hover: StyleBoxFlat = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	_resolve_car()
	_resized()
	resized.connect(_resized)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_H or _action_pressed(event, "hud_toggle"):
			visible_hud = not visible_hud
			visible = visible_hud


func _process(delta: float) -> void:
	if car == null or not is_instance_valid(car):
		if Time.get_ticks_msec() / 1000.0 >= _next_search:
			_next_search = Time.get_ticks_msec() / 1000.0 + 0.5
			_resolve_car()

	_remember_ride_height()

	var up_dot := 0.0
	if car != null and is_instance_valid(car):
		up_dot = car.global_transform.basis.y.normalized().dot(Vector3.UP)
	if up_dot < RECOVER_TILT_DOT:
		_tipped_time += delta
	else:
		_tipped_time = 0.0
	_update_recover_button()
	_update_card()


# --- UI construction ---------------------------------------------------------

func _build_ui() -> void:
	_card = PanelContainer.new()
	_card.name = "VehicleCard"
	_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_card.pivot_offset = Vector2(CARD_W, 0.0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var card_box := StyleBoxFlat.new()
	card_box.bg_color = Color(0.035, 0.045, 0.06, 0.88)
	card_box.border_width_top = 3
	card_box.border_color = accent
	card_box.content_margin_left = 14.0
	card_box.content_margin_right = 14.0
	card_box.content_margin_top = 7.0
	card_box.content_margin_bottom = 8.0
	_card.add_theme_stylebox_override("panel", card_box)
	add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(vbox)

	# Header row: label on the left, H hint on the right.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 0)
	vbox.add_child(head)
	var title := Label.new()
	title.text = "VEHICLE  /  LIVE"
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", Color(0.72, 0.77, 0.84, 1.0))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(title)
	var head_spacer := Control.new()
	head_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_spacer)
	var hint := Label.new()
	hint.text = "H"
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", Color(0.65, 0.70, 0.78, 0.8))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(hint)

	# Big speed + unit + gear box.
	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 0)
	vbox.add_child(speed_row)
	_speed_label = Label.new()
	_speed_label.text = "0"
	_speed_label.add_theme_font_size_override("font_size", 52)
	_speed_label.add_theme_color_override("font_color", Color.WHITE)
	_speed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_row.add_child(_speed_label)
	var unit := Label.new()
	unit.text = "km/h"
	unit.add_theme_font_size_override("font_size", 12)
	unit.add_theme_color_override("font_color", Color(0.65, 0.70, 0.78, 1.0))
	unit.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	unit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_row.add_child(unit)
	var speed_spacer := Control.new()
	speed_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_row.add_child(speed_spacer)
	var gear_box := PanelContainer.new()
	var gear_box_style := StyleBoxFlat.new()
	gear_box_style.bg_color = Color(1.0, 1.0, 1.0, 0.07)
	gear_box_style.corner_radius_top_left = 8
	gear_box_style.corner_radius_top_right = 8
	gear_box_style.corner_radius_bottom_left = 8
	gear_box_style.corner_radius_bottom_right = 8
	gear_box.add_theme_stylebox_override("panel", gear_box_style)
	_gear_label = Label.new()
	_gear_label.text = "N"
	_gear_label.custom_minimum_size = Vector2(62.0, 51.0)
	_gear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gear_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_gear_label.add_theme_font_size_override("font_size", 30)
	_gear_label.add_theme_color_override("font_color", accent)
	_gear_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_box.add_child(_gear_label)
	speed_row.add_child(gear_box)

	_rpm_label = Label.new()
	_rpm_label.text = "RPM  0  /  0"
	_rpm_label.add_theme_font_size_override("font_size", 11)
	_rpm_label.add_theme_color_override("font_color", Color(0.83, 0.87, 0.92, 1.0))
	_rpm_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_rpm_label)

	var bar := Control.new()
	bar.custom_minimum_size = Vector2(BAR_W, BAR_H)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bar)
	_bar_bg = _bar_rect(Color(1.0, 1.0, 1.0, 0.10))
	_bar_red = _bar_rect(Color(0.9, 0.18, 0.16, 0.65))
	_bar_fill = _bar_rect(accent)
	_bar_mark = _bar_rect(Color(1.0, 1.0, 1.0, 0.8))
	bar.add_child(_bar_bg)
	bar.add_child(_bar_red)
	bar.add_child(_bar_fill)
	bar.add_child(_bar_mark)

	# Recovery button, bottom-right above the camera bar.
	_recover = Button.new()
	_recover.name = "RecoverCarButton"
	_recover.text = "RECOVER CAR"
	_recover.custom_minimum_size = Vector2(RECOVER_W, RECOVER_H)
	_recover.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_recover.pivot_offset = Vector2(RECOVER_W, RECOVER_H)
	_recover.focus_mode = Control.FOCUS_NONE
	_recover.add_theme_font_size_override("font_size", 16)
	_recover.add_theme_color_override("font_color", Color(0.68, 0.72, 0.78, 1.0))
	_recover_normal = _rounded(Color(0.12, 0.15, 0.19, 0.94))
	_recover_hover = _rounded(Color(0.16, 0.20, 0.25, 0.98))
	_recover.add_theme_stylebox_override("normal", _recover_normal)
	_recover.add_theme_stylebox_override("hover", _recover_hover)
	_recover.add_theme_stylebox_override("pressed", _rounded(accent))
	_recover.add_theme_stylebox_override("disabled", _rounded(Color(0.12, 0.15, 0.19, 0.94)))
	var sb := _recover_normal.duplicate() as StyleBoxFlat
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	sb.shadow_size = 4
	_recover_normal.shadow_color = sb.shadow_color
	_recover_normal.shadow_size = sb.shadow_size
	_recover.disabled = true
	_recover.pressed.connect(_on_recover_pressed)
	add_child(_recover)


static func _bar_rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func _rounded(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = 20
	box.corner_radius_top_right = 20
	box.corner_radius_bottom_left = 20
	box.corner_radius_bottom_right = 20
	return box


func _resized() -> void:
	if _card == null:
		return
	var s := hud_scale()
	_card.scale = Vector2(s, s)
	_card.set_anchors_preset(Control.PRESET_TOP_RIGHT if card_at_top_right else Control.PRESET_BOTTOM_RIGHT)
	_card.pivot_offset = Vector2(CARD_W, 0.0 if card_at_top_right else CARD_H)
	_card.offset_right = -20.0 * s
	_card.offset_left = _card.offset_right - CARD_W
	if card_at_top_right:
		_card.offset_top = 20.0 * s
		_card.offset_bottom = _card.offset_top + CARD_H
	else:
		_card.offset_bottom = -BAR_CLEARANCE * s
		_card.offset_top = _card.offset_bottom - CARD_H

	_recover.scale = Vector2(s, s)
	_recover.offset_right = -20.0 * s
	_recover.offset_left = _recover.offset_right - RECOVER_W
	_recover.offset_bottom = -(BAR_CLEARANCE + CARD_H + 12.0) * s
	_recover.offset_top = _recover.offset_bottom - RECOVER_H


func hud_scale() -> float:
	var size := get_viewport_rect().size
	var s := sqrt((size.x / 1920.0) * (size.y / 1080.0))
	return clampf(s, 0.55, 1.6)


# --- Car lookup & display ----------------------------------------------------

func _resolve_car() -> void:
	car = get_node_or_null(car_path) as Node3D
	if car == null:
		for node in get_tree().get_nodes_in_group(car_group):
			if node is Node3D:
				car = node as Node3D
				break
	_ride_height_car = null


func _action_pressed(event: InputEvent, action: String) -> bool:
	return InputMap.has_action(action) and event.is_action_pressed(action)


## Duck-typed property read: works with the port's snake_case or original PascalCase names.
static func _number(node: Object, keys: Array, fallback: float) -> float:
	if node == null:
		return fallback
	for key in keys:
		var value: Variant = node.get(key)
		if value is float or value is int:
			return float(value)
	return fallback


func _update_card() -> void:
	if car == null or not is_instance_valid(car):
		return
	var speed := _number(car, ["SpeedKmh", "speed_kmh"], 0.0)
	var rpm_value := _number(car, ["Rpm", "rpm"], 0.0)
	var gear_num := int(_number(car, ["Gear", "gear"], 0.0))
	var throttle := _number(car, ["ThrottleLoad", "throttle_load"], 0.0)
	var redline := maxf(1.0, _number(car, ["redlineRpm", "redline_rpm", "redline"], 7000.0))
	var rpm: float = clampf(rpm_value, 0.0, redline)

	_speed_label.text = str(roundi(speed))
	var gear_text := "R" if gear_num == -1 else ("N" if speed < 1.0 and throttle < 0.05 else str(gear_num))
	_gear_label.text = gear_text

	var red_start := clampf((redline - 1000.0) / redline, 0.0, 1.0)
	_rpm_label.text = "RPM  %d  /  %d" % [roundi(rpm_value), roundi(redline)]

	_bar_bg.offset_left = 0.0
	_bar_bg.offset_top = 0.0
	_bar_bg.offset_right = BAR_W
	_bar_bg.offset_bottom = BAR_H
	_bar_red.offset_left = BAR_W * red_start
	_bar_red.offset_top = 0.0
	_bar_red.offset_right = BAR_W
	_bar_red.offset_bottom = BAR_H
	var fill := clampf(rpm / redline, 0.0, 1.0)
	_bar_fill.offset_left = 0.0
	_bar_fill.offset_top = 0.0
	_bar_fill.offset_right = BAR_W * fill
	_bar_fill.offset_bottom = BAR_H
	_bar_fill.color = Color(1.0, 0.23, 0.17, 1.0) if rpm >= redline - 1000.0 else accent
	_bar_mark.offset_left = BAR_W * red_start
	_bar_mark.offset_right = BAR_W * red_start + 1.5
	_bar_mark.offset_top = -2.0
	_bar_mark.offset_bottom = BAR_H + 2.0


func _update_recover_button() -> void:
	var ready := _tipped_time >= RECOVER_CONFIRM_TIME
	_recover.disabled = not ready
	_recover.text = "RECOVER NOW" if ready else "RECOVER CAR"
	_recover_normal.bg_color = accent if ready else Color(0.12, 0.15, 0.19, 0.94)
	_recover_hover.bg_color = accent.lightened(0.08) if ready else Color(0.16, 0.20, 0.25, 0.98)
	_recover.add_theme_color_override("font_color", Color.WHITE if ready else Color(0.68, 0.72, 0.78, 1.0))


func _remember_ride_height() -> void:
	if car == null or not is_instance_valid(car) or car == _ride_height_car:
		return
	_ride_height_car = car
	var body := _body_of(car)
	var position: Vector3 = body.global_position if body != null else car.global_position
	var ground_y := _find_ground(position)
	if not is_nan(ground_y):
		var measured := position.y - ground_y
		if measured >= -0.5 and measured <= 1.0:
			_ride_height = measured


# --- Recovery ----------------------------------------------------------------

func _on_recover_pressed() -> void:
	if car == null or not is_instance_valid(car) or _tipped_time < RECOVER_CONFIRM_TIME:
		return
	var body := _body_of(car)
	var position: Vector3 = body.global_position if body != null else car.global_position

	# Prefer actual facing, then velocity, then the yaw fallback.
	var heading := -car.global_transform.basis.z
	heading.y = 0.0
	if heading.length_squared() < 0.001 and body != null:
		heading = body.linear_velocity
		heading.y = 0.0
	if heading.length_squared() < 0.001:
		var y := car.global_rotation.y
		heading = Vector3(-sin(y), 0.0, -cos(y))
	heading = heading.normalized()

	var forward_speed := 0.0
	if body != null:
		forward_speed = body.linear_velocity.dot(heading)

	var ground_y := _find_ground(position)
	if is_nan(ground_y):
		ground_y = position.y + 0.5
	else:
		ground_y += _ride_height

	var upright := _upright_basis(heading)
	var reset_position := Vector3(position.x, ground_y, position.z)
	if body != null:
		body.global_transform.basis = upright
		body.global_position = reset_position
		body.linear_velocity = heading * forward_speed
		body.angular_velocity = Vector3.ZERO
		if body.has_method("wake_up"):
			body.wake_up()
	else:
		car.global_transform.basis = upright
		car.global_position = reset_position
	_tipped_time = 0.0
	_update_recover_button()


func _body_of(node: Node) -> RigidBody3D:
	if node is RigidBody3D:
		return node as RigidBody3D
	for child in node.get_children():
		var found := _body_of(child)
		if found != null:
			return found
	return null


## Returns the highest valid ground height below the car, or NAN when nothing is hit.
func _find_ground(position: Vector3) -> float:
	if car == null or not is_instance_valid(car):
		return NAN
	var world := car.get_world_3d()
	if world == null:
		return NAN
	var query := PhysicsRayQueryParameters3D.create(position + Vector3.UP * 12.0, position + Vector3.DOWN * 80.0)
	query.collide_with_areas = false
	var excluded: Array[RID] = []
	_collect_rids(car, excluded)
	query.exclude = excluded
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit.has("normal") or not hit.has("position"):
		return NAN
	var normal: Vector3 = hit["normal"]
	var point: Vector3 = hit["position"]
	if normal.dot(Vector3.UP) < 0.35 or point.y > position.y + 3.0:
		return NAN
	return point.y


func _collect_rids(node: Node, result: Array[RID]) -> void:
	if node is CollisionObject3D:
		result.append((node as CollisionObject3D).get_rid())
	for child in node.get_children():
		_collect_rids(child, result)


## Upright basis with -Z along `heading` (Godot forward convention).
static func _upright_basis(heading: Vector3) -> Basis:
	var z_axis := -heading.normalized()
	var x_axis := heading.cross(Vector3.UP)
	if x_axis.length_squared() < 0.001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)
