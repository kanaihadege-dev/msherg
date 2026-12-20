class_name RoadSegment
extends Node3D
## Gives a road segment a concave collision shape generated from the exported
## Unity mesh. Avoids hand-authoring thousands of triangles in the .tscn file.
##
## NOTE: `collision_node` is a NodePath export (not a Node export): Node-typed
## exports stored as NodePath in hand-authored .tscn files are not resolved.

@export var collision_mesh: Mesh
@export var collision_node: NodePath

var _shape_set: bool = false


func _ready() -> void:
	_apply_collision()


func _apply_collision() -> void:
	if _shape_set or collision_mesh == null:
		return
	var cs := get_node_or_null(collision_node) as CollisionShape3D
	if cs == null:
		return
	var shape: ConcavePolygonShape3D = collision_mesh.create_trimesh_shape()
	if shape != null:
		# OBJ meshes exported from Unity can carry flipped winding; allow
		# collision from both sides so the road is solid regardless.
		shape.backface_collision = true
		cs.shape = shape
		_shape_set = true
