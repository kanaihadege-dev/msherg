class_name RoadChain
extends Node3D
## Infinite road by recycling N direct-child segments around a moving target.
## Port of the Unity `RoadChain` (LateUpdate -> _process with a late priority).
## The segment at ring-buffer index `posmod(k, n)` is placed at `step * k`
## in local space, so keep this node's own transform at the origin (as in Unity).
##
## NOTE: `target` is a NodePath export (not a Node export): Node-typed exports
## stored as NodePath in hand-authored .tscn files are not resolved on load.

@export var target: NodePath
@export var step: Vector3 = Vector3(650.002, 0.0, 1039.184)
@export var start_z: float = -60.0

# Direct-child segments, captured once in _ready.
var _segments: Array[Node3D] = []
var _last: int = -1
var _has_last: bool = false
var _target_node: Node3D = null


func _ready() -> void:
	# Godot has no LateUpdate: a high priority makes this run after the car.
	process_priority = 100
	_target_node = get_node_or_null(target) as Node3D

	_segments.clear()
	for child in get_children():
		if child is Node3D:
			_segments.append(child as Node3D)


func _process(_delta: float) -> void:
	if _target_node == null or not is_instance_valid(_target_node):
		return

	var n: int = _segments.size()
	if n == 0:
		return

	# Which segment index is the target currently "in"?
	var c: int = floori((_target_node.global_position.z - start_z) / step.z)
	if _has_last and c == _last:
		return
	_last = c
	_has_last = true

	# Recycle the window c-half .. c+half into the ring buffer.
	var half: int = n / 2
	for k in range(c - half, c + half + 1):
		var idx: int = posmod(k, n)
		var seg: Node3D = _segments[idx]
		var wanted: Vector3 = step * k
		if seg.position != wanted:
			seg.position = wanted
