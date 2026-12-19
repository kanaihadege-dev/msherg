extends Node3D
## Gives a road segment a concave collision shape generated from the exported
## Unity mesh. Avoids hand-authoring thousands of triangles in the .tscn file.

@export var collision_mesh: Mesh
@export var collision_node: CollisionShape3D

func _ready() -> void:
	if collision_mesh == null or collision_node == null:
		return
	var shape: ConcavePolygonShape3D = collision_mesh.create_concave_collision_shape()
	if shape != null:
		collision_node.shape = shape
