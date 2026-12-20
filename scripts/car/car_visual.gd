extends Node
## Applies the converted NewCar4 PBR materials to the imported FBX meshes,
## which otherwise render with Godot's default untextured FBX material.

const BODY_MAT: StandardMaterial3D = preload("res://assets/cars/newcar4/NewCar4_Body_Mat.tres")
const WHEEL_MAT: StandardMaterial3D = preload("res://assets/cars/newcar4/NewCar4_Wheel_Mat.tres")


func _ready() -> void:
	var root: Node = get_parent()
	if root != null:
		_apply(root)


func _apply(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_name := String(node.name)
		if mesh_name.contains("Body"):
			(node as MeshInstance3D).material_override = BODY_MAT
		elif mesh_name.contains("Wheel"):
			(node as MeshInstance3D).material_override = WHEEL_MAT
	for child in node.get_children():
		_apply(child)
