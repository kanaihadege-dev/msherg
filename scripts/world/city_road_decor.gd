extends Node3D
## Paints lane markings onto a city road segment at runtime. The city block
## tile is shared by every RoadChain segment, so the markings stay in sync
## with the pavement and street meshes without bloating the scene file.
## Values mirror Unity's CityRoad_Prototype (City_Road_Marking material:
## base colour 0.88/0.86/0.78, smoothness 0.22 -> roughness 0.78; centre dashes
## 0.12 x 0.008 x 2.6 every 8 m, edge lines at x = +/-5.45, top at y 0.038).

const LINE_COLOR := Color(0.88, 0.86, 0.78, 1.0)
const MARK_Y := 0.034
const DASH_SIZE := Vector3(0.12, 0.008, 2.6)
const EDGE_X := 5.45

@export var center_z: float = -40.0
@export var block_length: float = 160.0
@export var street_width: float = 12.0


func _ready() -> void:
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = LINE_COLOR
	line_mat.metallic = 0.0
	line_mat.roughness = 0.78

	# Dashed centre line: 20 dashes every 8 m, offset 1.5 m inside each end.
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = DASH_SIZE
	dash_mesh.material = line_mat
	var dash_count: int = int(round(block_length / 8.0))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dash_mesh
	mm.instance_count = dash_count
	var z_start: float = center_z + block_length * 0.5 - 1.5
	for i in range(dash_count):
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0.0, MARK_Y, z_start - float(i) * 8.0)))
	var dashes := MultiMeshInstance3D.new()
	dashes.name = "CenterDashes"
	dashes.multimesh = mm
	add_child(dashes)

	# Solid edge lines.
	var edge_mesh := BoxMesh.new()
	edge_mesh.size = Vector3(0.12, 0.008, block_length)
	edge_mesh.material = line_mat
	for side in [-1.0, 1.0]:
		var line := MeshInstance3D.new()
		line.name = "EdgeLineLeft" if side < 0.0 else "EdgeLineRight"
		line.mesh = edge_mesh
		line.position = Vector3(side * EDGE_X, MARK_Y, center_z)
		add_child(line)
