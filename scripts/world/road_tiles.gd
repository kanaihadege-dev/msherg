class_name RoadTiles
extends Node3D
## Moving tile grid (port of Unity's RoadTiles). Older script, kept for
## parity only; RoadChain is the active infinite-road implementation.
## Child i sits at Vector3(dx * k, 0, length * k) with
## k = floori(target.z / length) - 2 + i, recomputed when k changes.

@export var target: NodePath
@export var length: float = 116.0
@export var dx: float = 0.0

var _last: int = 0
var _has_last: bool = false
var _target_node: Node3D = null


func _ready() -> void:
	_target_node = get_node_or_null(target) as Node3D


func _process(_delta: float) -> void:
	if _target_node == null or not is_instance_valid(_target_node):
		return

	var c: int = floori(_target_node.global_position.z / length)
	if _has_last and c == _last:
		return
	_last = c
	_has_last = true

	var n: int = get_child_count()
	for i in range(n):
		var k: int = c - 2 + i
		var child: Node = get_child(i)
		if child is Node3D:
			(child as Node3D).position = Vector3(dx * float(k), 0.0, length * float(k))
