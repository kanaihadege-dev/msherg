class_name IntroPose
extends Node

## Relaxed standing pose for the scanned driver while idle (replaces the Unity
## Humanoid-muscle hack in DriverIntroIdlePose.cs). Godot has no Humanoid muscles,
## so we nudge the Skeleton3D bones whose names contain "arm"/"forearm" instead.
## The pose is released as soon as the Walk animation becomes active and on exit.

@export var skeleton_path: NodePath
@export var animation_player_path: NodePath
@export var animation_tree_path: NodePath
@export var walk_parameter: String = "Walk"
## Small local rotations, in radians (mirrors the original -0.46 / -0.08 muscles).
@export_range(-1.0, 1.0, 0.01) var arm_down: float = -0.46
@export_range(-1.0, 1.0, 0.01) var forearm_relax: float = -0.08

var _skeleton: Skeleton3D = null
var _anim_player: AnimationPlayer = null
var _anim_tree: AnimationTree = null
var _arm_bones: Array[int] = []
var _forearm_bones: Array[int] = []
var _saved: Dictionary = {}
var _tree_param: String = ""
var _pose_applied: bool = false


func _ready() -> void:
	# Apply after the animation player has evaluated this frame.
	process_priority = 100
	_skeleton = get_node_or_null(skeleton_path) as Skeleton3D
	if _skeleton == null:
		_skeleton = _find_skeleton(get_parent())
	_anim_player = get_node_or_null(animation_player_path) as AnimationPlayer
	if _anim_player == null:
		_anim_player = _find_anim_player(get_parent())
	_anim_tree = get_node_or_null(animation_tree_path) as AnimationTree
	if _anim_tree != null:
		_tree_param = "parameters/%s/blend_amount" % walk_parameter
	_find_bones()


func _process(_delta: float) -> void:
	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	if _walk_active():
		if _pose_applied:
			_restore_pose()
		return
	if not _pose_applied:
		_apply_pose()


func _exit_tree() -> void:
	_restore_pose()


# --- Pose application --------------------------------------------------------

func _apply_pose() -> void:
	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	for i in _arm_bones:
		_apply_bone(i, arm_down)
	for i in _forearm_bones:
		_apply_bone(i, forearm_relax)
	_pose_applied = not _saved.is_empty()


func _apply_bone(index: int, angle: float) -> void:
	if _skeleton == null or index < 0 or index >= _skeleton.get_bone_count():
		return
	if not _saved.has(index):
		_saved[index] = _skeleton.get_bone_pose_rotation(index)
	var original: Quaternion = _saved[index]
	var nudge := Quaternion(Vector3.RIGHT, angle)
	_skeleton.set_bone_pose_rotation(index, original * nudge)


func _restore_pose() -> void:
	if _skeleton != null and is_instance_valid(_skeleton):
		for index in _saved.keys():
			var i: int = int(index)
			if i >= 0 and i < _skeleton.get_bone_count():
				_skeleton.set_bone_pose_rotation(i, _saved[i])
	_saved.clear()
	_pose_applied = false


# --- Discovery ---------------------------------------------------------------

func _find_bones() -> void:
	_arm_bones.clear()
	_forearm_bones.clear()
	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	for i in range(_skeleton.get_bone_count()):
		var lower := _skeleton.get_bone_name(i).to_lower()
		if lower.contains("armature"):
			continue
		if lower.contains("forearm") or lower.contains("lowerarm") or lower.contains("lower_arm"):
			_forearm_bones.append(i)
		elif lower.contains("arm"):
			_arm_bones.append(i)


func _walk_active() -> bool:
	if _anim_player != null and is_instance_valid(_anim_player) and _anim_player.is_playing():
		if StringName(_anim_player.current_animation) == StringName(walk_parameter):
			return true
	if _anim_tree != null and is_instance_valid(_anim_tree) and _tree_param != "":
		var value: Variant = _anim_tree.get(_tree_param)
		if value is float and float(value) > 0.05:
			return true
	return false


func _find_skeleton(node: Node) -> Skeleton3D:
	if node == null:
		return null
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node == null:
		return null
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found != null:
			return found
	return null
