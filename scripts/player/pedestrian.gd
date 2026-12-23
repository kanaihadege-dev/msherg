class_name Pedestrian
extends CharacterBody3D

## Urban on-foot / driving loop, ported from CityPedestrianEntry.cs.
## This node IS the driver: walk to the parked car, enter, drive, then exit.
## Angles are authored in the original Unity convention and converted with
## _to_godot(): (x, y, z) -> (x, y, -z), so the driver door stays on the left.

enum State { ON_FOOT, ENTERING, DRIVING, EXITING }

@export var car_path: NodePath
@export var camera_path: NodePath
@export var animation_player_path: NodePath
@export var car_group: StringName = &"car"
@export var camera_group: StringName = &"camera"

@export_group("Urban start")
@export var sidewalk_spawn_offset: Vector3 = Vector3(-4.15, 0.0, -1.2)
@export var driver_door_offset: Vector3 = Vector3(-1.42, 0.0, 0.05)
@export var driver_seat_offset: Vector3 = Vector3(-0.45, 0.55, 0.05)
@export var exit_offset: Vector3 = Vector3(-1.62, 0.0, -0.15)
@export var walk_speed: float = 2.5
@export var interaction_distance: float = 1.7
@export var entry_duration: float = 0.55
@export var exit_speed_limit_kmh: float = 1.5
@export var ground_clearance: float = 0.005

@export_group("Camera hand-off")
@export var pedestrian_camera_offset: Vector3 = Vector3(0.0, 2.2, -4.6)
@export var pedestrian_look_height: float = 1.35
@export var vehicle_camera_offset: Vector3 = Vector3(0.0, 3.5, -8.0)
@export var vehicle_look_height: float = 1.2
@export var vehicle_velocity_heading_blend: float = 0.35

var state: State = State.ON_FOOT
var car: Node3D = null
var camera: Node3D = null
var anim_player: AnimationPlayer = null
var can_enter: bool = false

var _enter_requested: bool = false
var _exit_requested: bool = false
var _walking_to_door: bool = false
var _door_timeout: float = 0.0
var _entry_t: float = 0.0
var _entry_start_pos: Vector3 = Vector3.ZERO
var _entry_start_yaw: float = 0.0
var _seat_pos: Vector3 = Vector3.ZERO
var _seat_yaw: float = 0.0
var _vertical_speed: float = -2.0

var _saved_view_offset: Vector3 = Vector3.ZERO
var _saved_look_height: float = 1.2
var _saved_blend: float = 0.35
var _saved_manual_look: bool = true
var _saved_camera: bool = false


func _ready() -> void:
	car = get_node_or_null(car_path) as Node3D
	camera = get_node_or_null(camera_path) as Node3D
	anim_player = get_node_or_null(animation_player_path) as AnimationPlayer
	if car == null:
		for node in get_tree().get_nodes_in_group(car_group):
			if node is Node3D:
				car = node as Node3D
				break
	if camera == null:
		for node in get_tree().get_nodes_in_group(camera_group):
			if node is Node3D:
				camera = node as Node3D
				break
	if anim_player == null:
		for child in get_children():
			if child is AnimationPlayer:
				anim_player = child as AnimationPlayer
				break

	if car == null or camera == null or not is_instance_valid(car) or not is_instance_valid(camera):
		push_warning("Pedestrian: car or camera not found; on-foot mode disabled.")
		set_physics_process(false)
		return

	# Place the driver next to the car, on the ground, facing the door.
	var spawn := _grounded_position(car.to_global(_to_godot(sidewalk_spawn_offset)))
	global_position = spawn
	var door := _door_point()
	var facing: Vector3 = door - spawn
	facing.y = 0.0
	if facing.length_squared() > 0.0001:
		rotation.y = _yaw_from_direction(facing.normalized())
	else:
		rotation.y = car.global_rotation.y
	velocity = Vector3.ZERO

	_save_camera_settings()
	_hold_car()
	_configure_camera(true) # on foot: pedestrian angle, camera follows this node
	_set_vehicle_hud(false) # Unity hides CarHUD until the player gets in
	state = State.ON_FOOT


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if state == State.ON_FOOT and (event.keycode == KEY_E or _action_pressed(event, "enter_car")):
			_enter_requested = true
		elif state == State.DRIVING and (event.keycode == KEY_F or _action_pressed(event, "exit_car")):
			_exit_requested = true
	elif event is InputEventJoypadButton and event.pressed:
		if state == State.ON_FOOT and event.button_index == JOY_BUTTON_A:
			_enter_requested = true
		elif state == State.DRIVING and event.button_index == JOY_BUTTON_B:
			_exit_requested = true


func _physics_process(delta: float) -> void:
	if car == null or camera == null or not is_instance_valid(car) or not is_instance_valid(camera):
		return

	match state:
		State.ON_FOOT:
			var input := _read_move_input()
			_move_on_foot(input, delta)
			var door := _door_point()
			can_enter = _flat_distance(global_position, door) <= interaction_distance
			if _enter_requested and can_enter:
				_begin_enter()
			_enter_requested = false
		State.ENTERING:
			_tick_entry(delta)
		State.DRIVING:
			var speed := _number(car, ["SpeedKmh", "speed_kmh"], 0.0)
			if _exit_requested and speed <= exit_speed_limit_kmh:
				_exit_vehicle()
			_exit_requested = false
		State.EXITING:
			# Exit is instantaneous (the state exists for external observability).
			state = State.ON_FOOT


# --- On foot -----------------------------------------------------------------

func _read_move_input() -> Vector2:
	var x := _axis("move_right", KEY_D, KEY_RIGHT) - _axis("move_left", KEY_A, KEY_LEFT)
	var y := _axis("move_forward", KEY_W, KEY_UP) - _axis("move_back", KEY_S, KEY_DOWN)
	var stick := Vector2(
		Input.get_joy_axis(0, JOY_AXIS_LEFT_X),
		-Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	)
	if stick.length() > 0.1:
		x += stick.x
		y += stick.y
	return Vector2(x, y).limit_length(1.0)


func _axis(action: String, key_a: int, key_b: int) -> float:
	var value := 0.0
	if InputMap.has_action(action) and Input.is_action_pressed(action):
		value += 1.0
	if Input.is_key_pressed(key_a) or Input.is_key_pressed(key_b):
		value += 1.0
	return minf(value, 1.0)


func _move_on_foot(input: Vector2, delta: float) -> void:
	var cam := camera as Node3D
	var forward := -cam.global_transform.basis.z
	forward.y = 0.0
	var right := cam.global_transform.basis.x
	right.y = 0.0
	if forward.length_squared() > 0.0001:
		forward = forward.normalized()
	if right.length_squared() > 0.0001:
		right = right.normalized()
	var direction := right * input.x + forward * input.y
	if direction.length() > 1.0:
		direction = direction.normalized()

	if direction.length_squared() > 0.001:
		rotation.y = lerp_angle(rotation.y, _yaw_from_direction(direction.normalized()), 1.0 - exp(-12.0 * delta))
	_move_character(direction, delta)
	_set_walking(direction.length_squared() > 0.005)


func _move_character(planar_direction: Vector3, delta: float) -> void:
	if delta <= 0.0:
		return
	if is_on_floor() and _vertical_speed <= 0.0:
		_vertical_speed = -2.0
	else:
		var gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.81))
		_vertical_speed = maxf(_vertical_speed - gravity * delta, -12.0)
	velocity = planar_direction * walk_speed + Vector3.UP * _vertical_speed
	move_and_slide()
	if is_on_floor() and velocity.y <= 0.0:
		_vertical_speed = -2.0


# --- Enter / exit ------------------------------------------------------------

func _begin_enter() -> void:
	state = State.ENTERING
	_walking_to_door = true
	_door_timeout = 2.5
	_entry_t = 0.0
	# The entry lerp moves this CharacterBody through the car's box collider;
	# left enabled, the physics solver would shove the parked RigidBody away.
	_set_collision_disabled(true)
	_set_walking(true)


func _tick_entry(delta: float) -> void:
	if _walking_to_door:
		_door_timeout -= delta
		var door := _door_point()
		var to_door: Vector3 = door - global_position
		to_door.y = 0.0
		if to_door.length() <= 0.08 or _door_timeout <= 0.0:
			_walking_to_door = false
			_entry_t = 0.0
			_entry_start_pos = global_position
			_entry_start_yaw = rotation.y
			_seat_pos = car.to_global(_to_godot(driver_seat_offset))
			var car_forward := -car.global_transform.basis.z
			car_forward.y = 0.0
			_seat_yaw = car.global_rotation.y if car_forward.length_squared() < 0.0001 else _yaw_from_direction(car_forward.normalized())
			_set_walking(false)
		else:
			var direction := to_door.normalized()
			rotation.y = lerp_angle(rotation.y, _yaw_from_direction(direction), 1.0 - exp(-12.0 * delta))
			_move_character(direction, delta)
			_set_walking(true)
		return

	_entry_t += delta
	var t := clampf(_entry_t / maxf(0.01, entry_duration), 0.0, 1.0)
	var s := smoothstep(0.0, 1.0, t)
	global_position = _entry_start_pos.lerp(_seat_pos, s)
	rotation.y = lerp_angle(_entry_start_yaw, _seat_yaw, s)
	if t >= 1.0:
		_finish_enter()


func _finish_enter() -> void:
	visible = false
	_set_walking(false)
	_configure_camera(false) # driving: restore car angle, camera follows the car
	_set_vehicle_hud(true) # Unity re-enables the car HUD on entry
	_release_car()
	state = State.DRIVING
	_enter_requested = false


func _exit_vehicle() -> void:
	state = State.EXITING
	_hold_car()
	var exit := _grounded_position(car.to_global(_to_godot(exit_offset)))
	global_position = exit
	rotation.y = car.global_rotation.y
	velocity = Vector3.ZERO
	_vertical_speed = -2.0
	visible = true
	_set_collision_disabled(false)
	_configure_camera(true) # on foot again: pedestrian angle
	_set_vehicle_hud(false) # Unity hides the car HUD again when leaving
	_exit_requested = false
	state = State.ON_FOOT


# --- UI hand-off -------------------------------------------------------------

## Called by the on-screen "enter car" button (E / gamepad A do the same).
func request_enter() -> void:
	if state == State.ON_FOOT and can_enter:
		_enter_requested = true


## Called by the on-screen "exit car" button (F / gamepad B do the same).
func request_exit() -> void:
	if state == State.DRIVING:
		_exit_requested = true


## 0 = nothing, 1 = on foot next to the car, 2 = on foot too far away,
## 3 = driving slowly enough to step out. Mirrors CityPedestrianEntry.OnGUI.
func prompt_state() -> int:
	match state:
		State.ON_FOOT:
			return 1 if can_enter else 2
		State.DRIVING:
			return 3 if current_speed_kmh() <= exit_speed_limit_kmh else 0
		_:
			return 0


func current_speed_kmh() -> float:
	return _number(car, ["speed_kmh", "SpeedKmh"], 0.0)


func _set_vehicle_hud(shown: bool) -> void:
	for node in get_tree().get_nodes_in_group("car_hud"):
		if "visible_hud" in node:
			node.set("visible_hud", shown)
		if node is CanvasItem:
			(node as CanvasItem).visible = shown


# --- Camera & car hand-off ---------------------------------------------------

func _save_camera_settings() -> void:
	if camera == null or not ("views" in camera):
		return
	var views: Variant = camera.get("views")
	if views is Array and not (views as Array).is_empty() and (views as Array)[0] != null:
		var view: CameraView = (views as Array)[0] as CameraView
		if view != null:
			_saved_view_offset = view.offset
			_saved_look_height = view.look_height
			_saved_camera = true
	if "velocity_heading_blend" in camera:
		_saved_blend = float(camera.get("velocity_heading_blend"))
	if "allow_manual_look" in camera:
		_saved_manual_look = bool(camera.get("allow_manual_look"))


## on_foot=false restores the car angle; on_foot=true uses the pedestrian angle.
func _configure_camera(on_foot: bool) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	if camera.has_method("set_target"):
		camera.call("set_target", self if on_foot else car)

	if "views" in camera:
		var views: Variant = camera.get("views")
		if views is Array and not (views as Array).is_empty():
			var view: CameraView = (views as Array)[0] as CameraView
			if view != null:
				if on_foot:
					# CameraView.offset is authored in Unity heading space; the
					# follow camera applies the Z-mirror itself, so store the
					# raw offset here (converting here would double-mirror it
					# and place the camera in front of the pedestrian).
					view.offset = pedestrian_camera_offset
					view.look_height = pedestrian_look_height
				elif _saved_camera:
					view.offset = _saved_view_offset
					view.look_height = _saved_look_height
	_set_camera_property("velocity_heading_blend", 0.0 if on_foot else _saved_blend)
	_set_camera_property("allow_manual_look", false if on_foot else _saved_manual_look)
	if camera.has_method("set_view"):
		camera.call("set_view", 0)

	# The camera selector follows the same visibility rule as the original.
	for selector in get_tree().get_nodes_in_group("camera_selector"):
		if "visible_bar" in selector:
			selector.set("visible_bar", not on_foot)


func _set_camera_property(property: String, value: Variant) -> void:
	if camera != null and property in camera:
		camera.set(property, value)


func _hold_car() -> void:
	_try_set_car("override_input", true)
	_try_set_car("override_throttle", 0.0)
	_try_set_car("override_steer", 0.0)
	_try_set_car("override_handbrake", 1.0)


func _release_car() -> void:
	_try_set_car("override_input", false)
	_try_set_car("override_throttle", 0.0)
	_try_set_car("override_steer", 0.0)
	_try_set_car("override_handbrake", 0.0)


func _try_set_car(property: String, value: Variant) -> void:
	if car != null and is_instance_valid(car) and property in car:
		car.set(property, value)


# --- Helpers -----------------------------------------------------------------

func _set_collision_disabled(disabled: bool) -> void:
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred("disabled", disabled)


func _set_walking(walking: bool) -> void:
	if anim_player == null or not is_instance_valid(anim_player):
		return
	if not anim_player.has_animation("Walk"):
		return
	if walking:
		if anim_player.current_animation != "Walk" or not anim_player.is_playing():
			anim_player.play("Walk")
	elif anim_player.current_animation == "Walk":
		anim_player.stop()


func _door_point() -> Vector3:
	return car.to_global(_to_godot(driver_door_offset))


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	var pa := Vector2(a.x, a.z)
	var pb := Vector2(b.x, b.z)
	return pa.distance_to(pb)


static func _to_godot(v: Vector3) -> Vector3:
	return Vector3(v.x, v.y, -v.z)


static func _yaw_from_direction(d: Vector3) -> float:
	return atan2(-d.x, -d.z)


static func _number(node: Object, keys: Array, fallback: float) -> float:
	if node == null:
		return fallback
	for key in keys:
		var value: Variant = node.get(key)
		if value is float or value is int:
			return float(value)
	return fallback


func _action_pressed(event: InputEvent, action: String) -> bool:
	return InputMap.has_action(action) and event.is_action_pressed(action)


## Snap a sample point to the nearest supporting surface (ignoring car and self).
func _grounded_position(sample: Vector3) -> Vector3:
	if car == null or not is_instance_valid(car):
		return sample
	var world := car.get_world_3d()
	if world == null:
		return sample
	var query := PhysicsRayQueryParameters3D.create(sample + Vector3.UP * 5.0, sample + Vector3.DOWN * 20.0)
	query.collide_with_areas = false
	var excluded: Array[RID] = []
	_collect_rids(car, excluded)
	_collect_rids(self, excluded)
	query.exclude = excluded
	var hit := world.direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit.has("normal") and hit.has("position"):
		var normal: Vector3 = hit["normal"]
		var point: Vector3 = hit["position"]
		if normal.dot(Vector3.UP) >= 0.4 and point.y <= car.global_position.y + 3.0:
			sample.y = point.y + ground_clearance
	return sample


func _collect_rids(node: Node, result: Array[RID]) -> void:
	if node is CollisionObject3D:
		result.append((node as CollisionObject3D).get_rid())
	for child in node.get_children():
		_collect_rids(child, result)
