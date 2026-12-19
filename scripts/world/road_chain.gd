class_name RoadChain
extends Node3D
## Infinite road by recycling N direct-child segments around a moving target.
## Port of the Unity `RoadChain` (LateUpdate -> _process with a late priority).
## The segment at ring-buffer index `posmod(k, n)` is placed at `step * k`
## in local space, so keep this node's own transform at the origin (as in Unity).

@export var target: Node3D
@export var step: Vector3 = Vector3(650.002, 0.0, 1039.184)
@export var start_z: float = -60.0

# Direct-child segments, captured once in _ready.
var _segments: Array[Node3D] = []

# Last segment index the target was in. The bool doubles as the
# "not initialised" sentinel (Unity used int.MinValue for `last`).
var _last: int = -1
var _has_last: bool = false


func _ready() -> void:
	# Godot has no LateUpdate: a high priority makes this run after the car.
	process_priority = 100

	_segments.clear()
	for child in get_children():
		if child is Node3D:
			_segments.append(child as Node3D)


func _process(_delta: float) -> void:
	if target == null:
		return

	var n: int = _segments.size()
	if n == 0:
		return

	# Which segment index is the target currently "in"?
	var c: int = floori((target.global_position.z - start_z) / step.z)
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
