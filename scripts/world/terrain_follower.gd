class_name TerrainFollower
extends Node3D
## Keeps a flat terrain centred under the target without per-frame jitter:
## it only re-centres in whole texture tiles once the target drifts further
## than `recenter_distance` from the terrain centre (port of Unity's
## TerrainFollower).
##
## NOTE: `target` is a NodePath export (not a Node export): Node-typed exports
## stored as NodePath in hand-authored .tscn files are not resolved on load.

@export var target: NodePath
@export var step: float = 12.0              # must match the terrain tile size
@export var half_size: float = 1000.0       # half of the terrain size
@export var recenter_distance: float = 300.0

var _initialised: bool = false
var _target_node: Node3D = null


func _ready() -> void:
	_target_node = get_node_or_null(target) as Node3D


func _process(_delta: float) -> void:
	if _target_node == null or not is_instance_valid(_target_node):
		return

	var p: Vector3 = _target_node.global_position
	var pos: Vector3 = global_position
	var cx: float = pos.x + half_size
	var cz: float = pos.z + half_size

	var dx: float = p.x - cx
	var dz: float = p.z - cz
	if _initialised and dx * dx + dz * dz < recenter_distance * recenter_distance:
		return
	_initialised = true

	# Snap to whole steps so the ground texture never slides and the
	# collider is not touched every frame. The terrain mesh/collider are
	# centred on this node, so keep the node itself under the target.
	var x: float = roundf(p.x / step) * step
	var z: float = roundf(p.z / step) * step
	var np: Vector3 = Vector3(x, pos.y, z)
	if np != pos:
		global_position = np
