extends Node
## Applies the Unity NewCar3 PBR materials to the imported city car FBX and
## builds the four rolling wheels under the car's wheel markers (the FBX has
## every wheel mesh as a separate top-level mesh at the origin, while the Unity
## prefab positions them on RMCar26_Wheel* nodes).

const BODY_MAT: StandardMaterial3D = preload("res://assets/cars/newcar3/NewCar3_Body_Mat.tres")
const WHEEL_MAT: StandardMaterial3D = preload("res://assets/cars/newcar3/NewCar3_Wheel_Mat.tres")

## Marker node name -> which FBX wheel mesh is mounted there (FL, FR, RL, RR).
const WHEEL_MOUNTS := {
	"RMCar26_WheelFrontLeft": "NewCar3_WheelL_LOD0",
	"RMCar26_WheelFrontRight": "NewCar3_WheelR_LOD0",
	"RMCar26_WheelRearLeft": "NewCar3_WheelL_LOD0",
	"RMCar26_WheelRearRight": "NewCar3_WheelR_LOD0",
}


func _ready() -> void:
	var car := get_parent()
	if car == null:
		return
	var sources: Dictionary = {}
	_collect_meshes(car, sources)

	# The FBX body LOD0 becomes the visible shell; every other embedded body /
	# wheel LOD is hidden because the wheels live under the marker nodes now.
	for mesh_name in sources.keys():
		var mi: MeshInstance3D = sources[mesh_name]
		if mesh_name == "NewCar3_Body_LOD0":
			mi.visible = true
			mi.material_override = BODY_MAT
		elif mesh_name.begins_with("NewCar3_"):
			mi.visible = false

	for marker_name in WHEEL_MOUNTS.keys():
		var marker := car.get_node_or_null(NodePath(marker_name)) as Node3D
		if marker == null:
			continue
		for old in marker.get_children():
			if old.name.begins_with("WheelVisual"):
				old.queue_free()
		var src: MeshInstance3D = sources.get(WHEEL_MOUNTS[marker_name])
		if src == null or src.mesh == null:
			continue
		var wheel := MeshInstance3D.new()
		wheel.name = "WheelVisual"
		wheel.mesh = src.mesh
		wheel.material_override = WHEEL_MAT
		marker.add_child(wheel)


func _collect_meshes(node: Node, out: Dictionary) -> void:
	if node is MeshInstance3D and String(node.name).begins_with("NewCar3_"):
		out[String(node.name)] = node
	for child in node.get_children():
		if child.name == "WheelVisual":
			continue
		_collect_meshes(child, out)
