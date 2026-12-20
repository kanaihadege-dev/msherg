class_name RoadRecycler
extends Node3D
## Ends-of-list recycler for road strips (port of Unity's RoadRecycler).
## Children are sorted by Z once in _ready; in _process the front strip is
## sent past the back and the back strip before the front, with the same
## 100 / 200 guard loops as the original.

@export var target: NodePath
@export var length: float = 10.0

var _list: Array[Node3D] = []
var _half: float = 0.0
var _target_node: Node3D = null


func _ready() -> void:
	_target_node = get_node_or_null(target) as Node3D
	for child in get_children():
		if child is Node3D:
			_list.append(child as Node3D)
	# Sort by world Z, matching Unity's `position.z` comparison.
	_list.sort_custom(_sort_by_z)
	_half = float(_list.size()) * length * 0.5


func _sort_by_z(a: Node3D, b: Node3D) -> bool:
	return a.global_position.z < b.global_position.z


func _process(_delta: float) -> void:
	if _target_node == null or not is_instance_valid(_target_node) or _list.is_empty():
		return

	var tz: float = _target_node.global_position.z
	var guard: int = 0

	# Target moved ahead of the front strip -> recycle front to back.
	while tz - _list[0].global_position.z > _half + length and guard < 100:
		guard += 1
		var front: Node3D = _list[0]
		_list.remove_at(0)
		var tail: Node3D = _list[_list.size() - 1]
		front.global_position = Vector3(
			tail.global_position.x,
			tail.global_position.y,
			tail.global_position.z + length
		)
		_list.append(front)

	# Target fell behind the back strip -> recycle back to front.
	while _list[_list.size() - 1].global_position.z - tz > _half + length and guard < 200:
		guard += 1
		var back: Node3D = _list[_list.size() - 1]
		_list.remove_at(_list.size() - 1)
		var head: Node3D = _list[0]
		back.global_position = Vector3(
			head.global_position.x,
			head.global_position.y,
			head.global_position.z - length
		)
		_list.insert(0, back)
