class_name CameraView
extends Resource

## One camera angle, expressed in heading space around the car.
## Offsets are authored in the original Unity convention (x right, y up, +Z forward);
## FollowCamera converts them to Godot's -Z-forward convention when it uses them.

@export var name: String = "Chase"
## Camera position relative to the car, in Unity heading space.
@export var offset: Vector3 = Vector3(0.0, 3.5, -8.0)
## Height above the car origin the camera looks at.
@export var look_height: float = 1.2
## How far in front of the car the camera looks (Unity +Z heading space).
@export var look_ahead: float = 0.0
## true: the camera stays put and turns its head; false: the camera orbits the car.
@export var free_look: bool = false
## Added to the base field of view for this angle.
@export var fov_offset: float = 0.0
## How much of the speed FOV boost this angle uses (0..1).
@export_range(0.0, 1.0, 0.01) var speed_fov_scale: float = 1.0


## Constructor helper. All parameters have defaults so CameraView.new() also works.
func _init(
	p_name: String = "Chase",
	p_offset: Vector3 = Vector3(0.0, 3.5, -8.0),
	p_look_height: float = 1.2,
	p_fov_offset: float = 0.0,
	p_speed_fov_scale: float = 1.0,
	p_look_ahead: float = 0.0,
	p_free_look: bool = false
) -> void:
	name = p_name
	offset = p_offset
	look_height = p_look_height
	look_ahead = p_look_ahead
	free_look = p_free_look
	fov_offset = p_fov_offset
	speed_fov_scale = clampf(p_speed_fov_scale, 0.0, 1.0)


## Named factory, handy when building views from code or tools.
static func create(
	p_name: String = "Chase",
	p_offset: Vector3 = Vector3(0.0, 3.5, -8.0),
	p_look_height: float = 1.2,
	p_fov_offset: float = 0.0,
	p_speed_fov_scale: float = 1.0,
	p_look_ahead: float = 0.0,
	p_free_look: bool = false
) -> CameraView:
	return CameraView.new(p_name, p_offset, p_look_height, p_fov_offset, p_speed_fov_scale, p_look_ahead, p_free_look)
