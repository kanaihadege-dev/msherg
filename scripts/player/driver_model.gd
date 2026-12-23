extends Node3D
## Visible on-foot driver for the urban route (port of Unity's IntroDriver
## scene character). Instantiates the Renderpeople "Eric" rig from Unity's
## RP_Character folder, applies the scanned skin material, lowers the T-pose
## arms into a relaxed stance and plays a light procedural walk cycle driven
## by the parent CharacterBody3D's planar speed. Unity drove this character
## with a Humanoid "Walk" state; Godot has no Humanoid muscles, so the limbs
## are swung in skeleton space around the rest pose instead.

const DRIVER_SCENE := "res://assets/driver/rp_eric_rigged_001_u3d.fbx"
const DIFFUSE_TEX := "res://assets/driver/rp_eric_rigged_001_dif.jpg"
const NORMAL_TEX := "res://assets/driver/rp_eric_rigged_001_norm.jpg"

## Arms lowered from the T-pose (radians around the model's forward axis).
@export var arm_hang: float = 1.32
@export var elbow_bend: float = 0.22

var _skel: Skeleton3D = null
var _b_index: Dictionary = {}
var _phase: float = 0.0
var _amp: float = 0.0


func _ready() -> void:
	var ps := load(DRIVER_SCENE) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	inst.name = "DriverRig"
	# The scanned model faces +Z; the CharacterBody3D forward is -Z.
	inst.rotation.y = PI
	add_child(inst)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(DIFFUSE_TEX)
	mat.normal_enabled = true
	mat.normal_texture = load(NORMAL_TEX)
	mat.metallic = 0.0
	mat.roughness = 0.62
	_apply_material(inst, mat)

	_skel = _find_skeleton(inst)
	if _skel != null:
		for i in range(_skel.get_bone_count()):
			_b_index[String(_skel.get_bone_name(i))] = i
		_apply_pose(0.0, 0.0)


func _apply_material(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_apply_material(child, mat)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _process(delta: float) -> void:
	if _skel == null:
		return
	var body := get_parent()
	var speed := 0.0
	var visible_now := true
	if body != null:
		if body is Node3D:
			visible_now = (body as Node3D).visible
		var vel: Variant = body.get("velocity")
		if vel is Vector3:
			speed = Vector2((vel as Vector3).x, (vel as Vector3).z).length()
	var walking := visible_now and speed > 0.25
	_amp = move_toward(_amp, 1.0 if walking else 0.0, delta * 6.0)
	if walking:
		_phase += delta * (4.2 + speed * 1.6)
		if _phase > TAU * 64.0:
			_phase -= TAU * 64.0
	_apply_pose(_phase, _amp)


func _apply_pose(phase: float, amp: float) -> void:
	var swing := sin(phase) * 0.55 * amp
	var knee_l := maxf(0.0, sin(phase - 0.5)) * 0.85 * amp
	var knee_r := maxf(0.0, sin(phase + PI - 0.5)) * 0.85 * amp

	var hang_l := Basis(Vector3.BACK, -arm_hang)
	var hang_r := Basis(Vector3.BACK, arm_hang)
	var arm_l := Basis(Vector3.RIGHT, swing * 0.55) * hang_l
	var arm_r := Basis(Vector3.RIGHT, -swing * 0.55) * hang_r

	_set_bone_delta("upperleg_l", Basis(Vector3.RIGHT, -swing))
	_set_bone_delta("upperleg_r", Basis(Vector3.RIGHT, swing))
	_set_bone_delta("lowerleg_l", Basis(Vector3.RIGHT, knee_l))
	_set_bone_delta("lowerleg_r", Basis(Vector3.RIGHT, knee_r))
	_set_bone_delta("upperarm_l", arm_l)
	_set_bone_delta("upperarm_r", arm_r)
	_set_bone_delta("lowerarm_l", Basis(Vector3.RIGHT, -elbow_bend))
	_set_bone_delta("lowerarm_r", Basis(Vector3.RIGHT, -elbow_bend))
	_set_bone_delta("spine_01", Basis(Vector3.RIGHT, 0.04 * amp))


## Rotates a bone by `delta` expressed in skeleton space, relative to its rest.
func _set_bone_delta(bone_name: String, delta: Basis) -> void:
	if not _b_index.has(bone_name):
		return
	var idx: int = int(_b_index[bone_name])
	var rest_global := _skel.get_bone_global_rest(idx)
	var rest_local := _skel.get_bone_rest(idx)
	var local_delta := rest_global.basis.inverse() * delta * rest_global.basis
	var q := rest_local.basis.get_rotation_quaternion() * local_delta.get_rotation_quaternion()
	_skel.set_bone_pose_rotation(idx, q)
