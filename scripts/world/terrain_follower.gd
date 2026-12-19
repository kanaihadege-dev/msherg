class_name TerrainFollower
extends Node3D
## Keeps a flat terrain centred under the target without per-frame jitter:
## it only re-centres in whole texture tiles once the target drifts further
## than `recenter_distance` from the terrain centre (port of Unity's
## TerrainFollower).

@export var target: Node3D
@export var step: float = 12.0              # must match the terrain tile size
@export var half_size: float = 1000.0       # half of the terrain size
@export var recenter_distance: float = 300.0

var _initialised: bool = false


func _process(_delta: float) -> void:
	if target == null:
		return

	var p: Vector3 = target.global_position
	var pos: Vector3 = global_position
	var cx: float = pos.x + half_size
	var cz: float = pos.z + half_size

	var dx: float = p.x - cx
	var dz: float = p.z - cz
	if _initialised and dx * dx + dz * dz < recenter_distance * recenter_distance:
		return
	_initialised = true

	# Snap to whole steps so the ground texture never slides and the
	# collider is not touched every frame.
	var x: float = roundf(p.x / step) * step - half_size
	var z: float = roundf(p.z / step) * step - half_size
	var np: Vector3 = Vector3(x, pos.y, z)
	if np != pos:
		global_position = np
