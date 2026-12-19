class_name FollowCamera
extends Camera3D

## Multi-angle car camera, ported from Unity's SimpleFollowCamera.
##
## Design notes:
##  * The camera position follows the target exactly (no positional lag); only the
##    heading is smoothed, so the world does not swim.
##  * Unity is left-handed (+Z forward) and Godot is right-handed (-Z forward).
##    Authored angles therefore go through _to_godot(): (x, y, z) -> (x, y, -z).
##    With that conversion the Chase angle (0, 3.5, -8) sits BEHIND the car again.
##  * Input: InputMap actions "camera_next" and "view_1".."view_9" are used when they
##    exist; raw C / digit / gamepad-Y fallbacks keep the camera usable without them.

@export var target_path: NodePath
## Angles are data resources; add more entries to extend the bar automatically.
@export var views: Array[CameraView] = []
@export var start_view: int = 0

@export_group("View changes")
## Seconds to glide between two angles.
@export var transition_time: float = 0.6

@export_group("Manual look")
@export var allow_manual_look: bool = true
## Degrees per pixel of mouse / touch drag.
@export var drag_sensitivity: float = 0.25
## Degrees per second at full right-stick deflection.
@export var stick_sensitivity: float = 120.0
@export var invert_y: bool = false
@export var zoom_speed: float = 1.0
## Multiplier on the angle's distance (FOV for free-look angles).
@export var zoom_range: Vector2 = Vector2(0.5, 2.5)
## Min / max camera elevation in degrees for orbit angles.
@export var elevation_range: Vector2 = Vector2(2.0, 80.0)
## Max head turn for free-look angles.
@export var free_look_yaw: float = 110.0
@export var free_look_pitch: float = 35.0
@export var auto_return: bool = true
@export var return_delay: float = 2.0
@export var return_speed: float = 4.0

@export_group("Shared follow settings")
## Heading smoothing rate: yaw uses 1 - exp(-follow_speed * dt).
@export var follow_speed: float = 6.0
## 0 = car heading, 1 = direction of travel. Only used above 4 m/s.
@export_range(0.0, 1.0, 0.01) var velocity_heading_blend: float = 0.35
## Live (reduced) FOV boost from the migration plan.
@export var fov_boost: float = 14.0
@export var fov_full_speed: float = 30.0
## Fraction of the car's body roll copied to the camera, clamped to +/-4 degrees.
@export_range(0.0, 1.0, 0.01) var body_roll_follow: float = 0.5

# --- Runtime state -----------------------------------------------------------
var target: Node3D = null
var base_fov: float = 60.0
var current_fov: float = 60.0
var yaw: float = 0.0
var roll_smooth: float = 0.0
var view_index: int = 0
var initialized: bool = false

var transition_t: float = 1.0
var from_pos: Vector3 = Vector3.ZERO
var from_rot: Quaternion = Quaternion.IDENTITY

var manual_yaw: float = 0.0
var manual_pitch: float = 0.0
var manual_zoom: float = 1.0
var idle_timer: float = 0.0
var returning: bool = false

var dragging: bool = false
var drag_blocked: bool = false
var touch_held: bool = false
var touch_blocked: bool = false
var stick_held: bool = false
var pinch_prev: float = -1.0
var _touches: Dictionary = {}
var _pending_yaw: float = 0.0
var _pending_pitch: float = 0.0
var _pending_zoom: float = 0.0


func _init() -> void:
	# Default angles are created here (not in the export default) so the editor can
	# still override the array, and so CameraView.new() is only called once per node.
	if views.is_empty():
		views = [
			CameraView.new("Chase", Vector3(0.0, 3.5, -8.0), 1.2, 0.0, 1.0),
			CameraView.new("Front", Vector3(0.0, 2.2, 7.5), 0.9, 0.0, 0.6),
			CameraView.new("Left", Vector3(-7.0, 1.7, 0.0), 0.8, 0.0, 0.6),
			CameraView.new("Right", Vector3(7.0, 1.7, 0.0), 0.8, 0.0, 0.6),
		]


func _ready() -> void:
	# LateUpdate equivalent: run after the car's physics/animation for this frame.
	process_priority = 100
	base_fov = fov
	current_fov = fov
	if views.is_empty():
		views = [CameraView.new()]
	view_index = clampi(start_view, 0, views.size() - 1)
	if target_path != NodePath():
		set_target(get_node_or_null(target_path) as Node3D)


# --- Public API --------------------------------------------------------------

## Switch the follow target with a smooth camera blend.
func set_target(new_target: Node3D) -> void:
	if new_target == null or new_target == target:
		return
	from_pos = global_position
	from_rot = global_transform.basis.get_rotation_quaternion()
	target = new_target
	transition_t = 0.0
	manual_yaw = 0.0
	manual_pitch = 0.0
	manual_zoom = 1.0
	idle_timer = 0.0
	returning = false


## Select an angle directly. Indices wrap around; selecting the active angle
## simply starts the auto-return (matching the original behaviour).
func set_view(index: int) -> void:
	if views.is_empty():
		return
	index = wrapi(index, 0, views.size())
	if index == view_index and initialized:
		returning = true
		return
	manual_yaw = 0.0
	manual_pitch = 0.0
	manual_zoom = 1.0
	returning = false
	from_pos = global_position
	from_rot = global_transform.basis.get_rotation_quaternion()
	transition_t = 0.0 if initialized else 1.0
	view_index = index


func next_view() -> void:
	set_view(view_index + 1)


func get_current_view() -> int:
	return view_index


func get_current_view_name() -> String:
	if views.is_empty() or view_index < 0 or view_index >= views.size():
		return ""
	var view: CameraView = views[view_index]
	return view.name if view != null else ""


# --- Input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if _action_pressed(event, "camera_next") or event.keycode == KEY_C:
			next_view()
			return
		var digit := _digit_from_key(event)
		if digit >= 0:
			set_view(digit)
			return
		if _action_pressed(event, "view_next_alt"):
			next_view()
			return

	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_Y:
			next_view()
			return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				drag_blocked = _pointer_over_ui()
				dragging = true
			else:
				dragging = false
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			if not _pointer_over_ui():
				_pending_zoom -= 0.1 * zoom_speed
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if not _pointer_over_ui():
				_pending_zoom += 0.1 * zoom_speed
		return

	if event is InputEventMouseMotion:
		if dragging and not drag_blocked:
			_add_drag(event.relative.x, event.relative.y)
		return

	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed:
			if _touches.is_empty() or _touches.size() == 1:
				if not _touches.has(idx):
					touch_blocked = _pointer_over_ui()
			_touches[idx] = event.position
			touch_held = true
		else:
			_touches.erase(idx)
			touch_held = not _touches.is_empty()
			pinch_prev = -1.0
		return

	if event is InputEventScreenDrag:
		var idx: int = event.index
		if touch_blocked:
			return
		_touches[idx] = event.position
		if _touches.size() >= 2:
			var pts: Array = _touches.values()
			var a: Vector2 = pts[0]
			var b: Vector2 = pts[1]
			var dist: float = a.distance_to(b)
			if pinch_prev > 0.0:
				_pending_zoom += (pinch_prev - dist) * 0.005 * zoom_speed
			pinch_prev = dist
		else:
			_add_drag(event.relative.x, event.relative.y)
		touch_held = true
		return

	if event is InputEventJoypadMotion:
		var dt := get_process_delta_time()
		if event.axis == JOY_AXIS_RIGHT_X:
			_pending_yaw += event.axis_value * stick_sensitivity * dt
			stick_held = absf(event.axis_value) > 0.1
		elif event.axis == JOY_AXIS_RIGHT_Y:
			_pending_pitch += event.axis_value * (1.0 if invert_y else -1.0) * stick_sensitivity * dt
			stick_held = absf(event.axis_value) > 0.1


func _add_drag(dx: float, dy: float) -> void:
	_pending_yaw += dx * drag_sensitivity
	_pending_pitch += dy * (1.0 if invert_y else -1.0) * drag_sensitivity


func _action_pressed(event: InputEvent, action: String) -> bool:
	return InputMap.has_action(action) and event.is_action_pressed(action)


## 1..9 direct selection, with numpad and raw-key fallbacks.
func _digit_from_key(event: InputEventKey) -> int:
	for i in range(9):
		var action := "view_%d" % (i + 1)
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return i
	var code: int = event.keycode
	if code >= KEY_1 and code <= KEY_9:
		return code - KEY_1
	if code >= KEY_KP_1 and code <= KEY_KP_9:
		return code - KEY_KP_1
	return -1


func _pointer_over_ui() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	return vp.gui_get_hovered_control() != null


# --- Per-frame update --------------------------------------------------------

func _process(delta: float) -> void:
	_update_camera(delta)


func _update_camera(delta: float) -> void:
	if target == null or views.is_empty() or not is_instance_valid(target):
		return

	if not initialized:
		view_index = clampi(start_view, 0, views.size() - 1)
		initialized = true
	transition_t = minf(transition_t + delta / maxf(0.01, transition_time), 1.0)

	_apply_manual_input(delta)

	var view: CameraView = views[clampi(view_index, 0, views.size() - 1)]
	if view == null:
		return

	# Heading from the target's actual forward (-Z in Godot), falling back to its Y rotation.
	var car_forward := -target.global_transform.basis.z
	car_forward.y = 0.0
	var car_yaw: float
	if car_forward.length_squared() > 0.0001:
		car_yaw = _yaw_from_direction(car_forward.normalized())
	else:
		car_yaw = target.global_rotation.y

	var speed := 0.0
	var body := target as RigidBody3D
	if body != null:
		var v: Vector3 = body.linear_velocity
		v.y = 0.0
		speed = v.length()
		if speed > 4.0 and v.dot(car_forward) > 0.0:
			var vel_yaw := _yaw_from_direction(v.normalized())
			car_yaw = lerp_angle(car_yaw, vel_yaw, velocity_heading_blend)

	yaw = lerp_angle(yaw, car_yaw, 1.0 - exp(-follow_speed * delta))
	var heading := Basis().rotated(Vector3.UP, yaw)
	var origin: Vector3 = target.global_position

	var look_offset := Vector3(0.0, view.look_height, -view.look_ahead)
	var look_point := origin + heading * look_offset
	var world_offset := _to_godot(view.offset)
	var pos: Vector3
	var zoom_fov := 1.0

	if view.free_look:
		manual_yaw = clampf(manual_yaw, -free_look_yaw, free_look_yaw)
		manual_pitch = clampf(manual_pitch, -free_look_pitch, free_look_pitch)
		pos = origin + heading * world_offset
		zoom_fov = manual_zoom
	else:
		# Spherical orbit around the car, shifted by manual yaw / pitch / zoom.
		var rel: Vector3 = world_offset - Vector3(0.0, view.look_height, 0.0)
		var r: float = rel.length()
		var az: float = atan2(rel.x, rel.z) - deg_to_rad(manual_yaw)
		var e0: float = rad_to_deg(atan2(rel.y, maxf(0.0001, sqrt(rel.x * rel.x + rel.z * rel.z))))
		var e: float = clampf(e0 - manual_pitch, minf(elevation_range.x, e0), maxf(elevation_range.y, e0))
		manual_pitch = e0 - e
		var er := deg_to_rad(e)
		var new_rel := Vector3(cos(er) * sin(az), sin(er), cos(er) * cos(az)) * (r * manual_zoom)
		pos = origin + Vector3.UP * view.look_height + heading * new_rel

	var to_look: Vector3 = look_point - pos
	var rot := _look_rotation(to_look) if to_look.length_squared() > 0.0001 else global_transform.basis.get_rotation_quaternion()
	if view.free_look:
		var yaw_q := Quaternion(Vector3.UP, deg_to_rad(-manual_yaw))
		var pitch_q := Quaternion(Vector3.RIGHT, deg_to_rad(manual_pitch))
		rot = yaw_q * rot * pitch_q

	# Lean with the body a little: weight transfer becomes visible from the camera.
	if body_roll_follow > 0.0:
		var fwd: Vector3 = rot * Vector3.FORWARD
		var target_up: Vector3 = target.global_transform.basis.y.normalized()
		var a: Vector3 = (Vector3.UP - fwd * Vector3.UP.dot(fwd)).normalized()
		var b: Vector3 = (target_up - fwd * target_up.dot(fwd)).normalized()
		if a.length_squared() > 0.0001 and b.length_squared() > 0.0001:
			var body_roll := rad_to_deg(atan2(fwd.dot(a.cross(b)), a.dot(b)))
			roll_smooth = lerpf(roll_smooth, clampf(body_roll * body_roll_follow, -4.0, 4.0), 1.0 - exp(-8.0 * delta))
			rot = Quaternion(fwd, deg_to_rad(roll_smooth)) * rot

	# Glide from the previous angle to the new one; the destination keeps following the car.
	if transition_t < 1.0:
		var s := smoothstep(0.0, 1.0, transition_t)
		pos = from_pos.lerp(pos, s)
		rot = from_rot.slerp(rot, s)

	global_position = pos
	global_rotation = rot.get_euler()

	var k: float = clampf(speed / maxf(1.0, fov_full_speed), 0.0, 1.0)
	var target_fov := clampf((base_fov + view.fov_offset + fov_boost * k * view.speed_fov_scale) * zoom_fov, 20.0, 110.0)
	current_fov = lerpf(current_fov, target_fov, 1.0 - exp(-3.0 * delta))
	fov = current_fov


func _apply_manual_input(delta: float) -> void:
	if not allow_manual_look:
		return

	var yaw_d := _pending_yaw
	var pitch_d := _pending_pitch
	var zoom_d := _pending_zoom
	_pending_yaw = 0.0
	_pending_pitch = 0.0
	_pending_zoom = 0.0

	var held := dragging or touch_held or stick_held
	var active := absf(yaw_d) > 0.0001 or absf(pitch_d) > 0.0001 or absf(zoom_d) > 0.0001
	if active or held:
		returning = false
		idle_timer = 0.0
		manual_yaw = fposmod(manual_yaw + yaw_d + 180.0, 360.0) - 180.0
		manual_pitch += pitch_d
		manual_zoom = clampf(manual_zoom * exp(zoom_d * zoom_speed), zoom_range.x, zoom_range.y)
		return

	idle_timer += delta
	if returning or (auto_return and idle_timer > return_delay):
		var k := 1.0 - exp(-return_speed * delta)
		manual_yaw = lerpf(manual_yaw, 0.0, k)
		manual_pitch = lerpf(manual_pitch, 0.0, k)
		manual_zoom = lerpf(manual_zoom, 1.0, k)
		if absf(manual_yaw) + absf(manual_pitch) + absf(manual_zoom - 1.0) < 0.01:
			manual_yaw = 0.0
			manual_pitch = 0.0
			manual_zoom = 1.0
			returning = false


# --- Helpers -----------------------------------------------------------------

## Unity heading-space vector -> Godot heading-space vector.
static func _to_godot(v: Vector3) -> Vector3:
	return Vector3(v.x, v.y, -v.z)


## Yaw whose -Z (Godot forward) matches the given horizontal direction.
static func _yaw_from_direction(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


## Build a rotation whose -Z axis points toward `direction` and whose +Y is up.
static func _look_rotation(direction: Vector3) -> Quaternion:
	var fwd := direction.normalized()
	var z_axis := -fwd
	var x_axis := fwd.cross(Vector3.UP)
	if x_axis.length_squared() < 0.0001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	return Basis(x_axis, y_axis, z_axis).get_rotation_quaternion()
