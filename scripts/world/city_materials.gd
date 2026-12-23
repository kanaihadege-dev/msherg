extends Node3D
## Applies the Unity city material palette to the imported FBX models. The FBX
## files only carry material names (no colours/textures), so buildings would
## otherwise all render flat white. Textures come from the Unity City project;
## the Noor Tower palette is the exact colour set from Noor_*.mat.

const TEX_DIR := "res://assets/city/textures/"
const TEXTURED_MATS := [
	"Weathered_Brick", "Warm_Concrete", "Tinted_Glass", "Window_Reveal",
	"Cut_Stone", "Dark_Aluminum", "Entry_Wood", "Sign_Deep_Green", "Leaf_Green",
]

## Unity city-road flat materials (shared with CitySegment.tscn).
const ROAD_COLORS := {
	"City_Background_Pavement": [Color(0.22, 0.245, 0.27), 0.0, 0.92],
	"City_Sidewalk_Concrete": [Color(0.38, 0.4, 0.42), 0.0, 0.84],
	"City_Road_Marking": [Color(0.88, 0.86, 0.78), 0.0, 0.78],
	"USA_Park_Grass": [Color(0.16, 0.23, 0.13), 0.0, 0.95],
}
const ASPHALT_TEX := "res://assets/city/textures/City_Asphalt_Albedo.png"

## base colour (linear-ish sRGB), metallic, roughness, emission energy
const NOOR_COLORS := {
	"Noor_Glass_Deep_Teal": [Color(0.035, 0.15, 0.21), 0.62, 0.16, 0.0],
	"Noor_Glass_Lobby": [Color(0.018, 0.065, 0.078), 0.44, 0.17, 0.0],
	"Noor_Lobby_Warm_Light": [Color(0.78, 0.35, 0.08), 0.05, 0.28, 0.6],
	"Noor_Stone_Dark_Granite": [Color(0.12, 0.16, 0.17), 0.22, 0.38, 0.0],
	"Noor_Stone_Warm_Limestone": [Color(0.48, 0.41, 0.31), 0.05, 0.5, 0.0],
	"Noor_Titanium_Champagne": [Color(0.57, 0.34, 0.15), 0.78, 0.25, 0.0],
	"Noor_Titanium_Platinum": [Color(0.54, 0.64, 0.69), 0.8, 0.22, 0.0],
	"Noor_Water_Reflective_Teal": [Color(0.008, 0.085, 0.11), 0.68, 0.1, 0.0],
}

var _cache: Dictionary = {}

## When true, the node applies materials to its parent's subtree after one
## frame, so runtime-spawned props (CityFlow) exist by then.
@export var wait_for_frame: bool = false


func _ready() -> void:
	if wait_for_frame:
		await get_tree().process_frame
		if is_inside_tree() and get_parent() != null:
			_apply(get_parent())
	else:
		_apply(self)


func _apply(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var src: Material = mi.mesh.surface_get_material(s)
				var mat: Material = _resolve(src, mi)
				if mat != null:
					mi.set_surface_override_material(s, mat)
	for child in node.get_children():
		_apply(child)


func _resolve(src: Material, mi: MeshInstance3D) -> Material:
	if src == null:
		return null
	var rname: String = src.resource_name
	var key: String = ""
	var dot: int = rname.find(".")
	if dot > 0:
		rname = rname.substr(0, dot)

	# Noor Tower palette (exact Unity values).
	if NOOR_COLORS.has(rname):
		key = "noor:" + rname
		if not _cache.has(key):
			var d: Array = NOOR_COLORS[rname]
			var m := StandardMaterial3D.new()
			m.albedo_color = d[0]
			m.metallic = d[1]
			m.roughness = d[2]
			if float(d[3]) > 0.0:
				m.emission_enabled = true
				m.emission = d[0]
				m.emission_energy_multiplier = d[3]
			_cache[key] = m
		return _cache[key] as Material

	# Unity city-road materials (some FBX models carry them).
	if rname == "City_Asphalt_PBR":
		key = "road:asphalt"
		if not _cache.has(key):
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.78, 0.79, 0.8)
			m.metallic = 0.0
			m.roughness = 0.9
			m.albedo_texture = load(ASPHALT_TEX)
			m.uv1_scale = Vector3(2, 10, 1)
			_cache[key] = m
		return _cache[key] as Material
	if ROAD_COLORS.has(rname):
		key = "road:" + rname
		if not _cache.has(key):
			var d: Array = ROAD_COLORS[rname]
			var m := StandardMaterial3D.new()
			m.albedo_color = d[0]
			m.metallic = d[1]
			m.roughness = d[2]
			_cache[key] = m
		return _cache[key] as Material

	# Unity MAT_Warm_Sconce: warm emissive strip (no textures in the source).
	if rname == "MAT_Warm_Sconce":
		key = "mat:Warm_Sconce"
		if not _cache.has(key):
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(1.0, 0.72, 0.43)
			m.roughness = 0.8
			m.emission_enabled = true
			m.emission = Color(1.6, 1.152, 0.688)
			m.emission_energy_multiplier = 1.0
			_cache[key] = m
		return _cache[key] as Material

	# American district building materials (textured PBR sets). Metallic and
	# smoothness come straight from Unity's URP Lit values (roughness = 1 - smoothness).
	for base in TEXTURED_MATS:
		if rname.contains(base) or rname == "MAT_" + base:
			key = "mat:" + base
			if not _cache.has(key):
				var m := StandardMaterial3D.new()
				m.albedo_texture = load(TEX_DIR + "MAT_" + base + "_BaseColor.png")
				m.normal_enabled = true
				m.normal_texture = load(TEX_DIR + "MAT_" + base + "_Normal.png")
				m.metallic = 0.0
				m.roughness = 0.8
				match base:
					"Weathered_Brick":
						m.roughness = 0.88
					"Window_Reveal":
						m.metallic = 0.28
						m.roughness = 0.8
					"Dark_Aluminum":
						m.metallic = 0.72
						m.roughness = 0.42
					"Tinted_Glass":
						m.metallic = 0.12
						m.roughness = 0.22
					"Entry_Wood":
						m.roughness = 0.68
					"Sign_Deep_Green":
						m.metallic = 0.35
						m.roughness = 0.52
				_cache[key] = m
			return _cache[key] as Material

	# Props / cartoon assets: identify by the instancing ancestor's name.
	var owner_name: String = _ancestor_name(mi)
	var cyan := Color(0.32, 0.62, 0.66)
	if owner_name.contains("Palm"):
		key = "prop:palm"
		if not _cache.has(key):
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.30, 0.48, 0.22)
			m.roughness = 0.85
			_cache[key] = m
		return _cache[key] as Material
	if owner_name.contains("Bus_Stop"):
		key = "prop:busstop:" + rname
		if not _cache.has(key):
			var m := StandardMaterial3D.new()
			if rname == "Glass":
				m.albedo_color = Color(0.16, 0.26, 0.32)
				m.metallic = 0.4
				m.roughness = 0.15
			else:
				m.albedo_color = Color(0.22, 0.34, 0.38)
				m.roughness = 0.5
			_cache[key] = m
		return _cache[key] as Material
	if owner_name.contains("Traffic"):
		key = "prop:traffic:" + rname
		if not _cache.has(key):
			var m := StandardMaterial3D.new()
			if rname == "Emissive":
				m.albedo_color = Color(0.15, 0.95, 0.45)
				m.emission_enabled = true
				m.emission = Color(0.15, 0.95, 0.45)
				m.emission_energy_multiplier = 1.5
			else:
				m.albedo_color = Color(0.14, 0.16, 0.18)
				m.metallic = 0.5
				m.roughness = 0.45
			_cache[key] = m
		return _cache[key] as Material
	if owner_name.contains("Prop") or owner_name.begins_with("Car_"):
		key = "prop:car:" + rname
		if not _cache.has(key):
			var m := StandardMaterial3D.new()
			match rname:
				"Car_Color":
					m.albedo_color = cyan
					m.metallic = 0.55
					m.roughness = 0.28
				"Color_Glossy":
					m.albedo_color = Color(0.10, 0.11, 0.13)
					m.metallic = 0.5
					m.roughness = 0.2
				"Glass":
					m.albedo_color = Color(0.05, 0.09, 0.12)
					m.metallic = 0.5
					m.roughness = 0.1
				"Car_Headlights":
					m.albedo_color = Color(1.0, 0.95, 0.8)
					m.emission_enabled = true
					m.emission = Color(1.0, 0.95, 0.8)
					m.emission_energy_multiplier = 0.8
				"Car_Taillights":
					m.albedo_color = Color(0.8, 0.1, 0.08)
					m.emission_enabled = true
					m.emission = Color(0.8, 0.1, 0.08)
					m.emission_energy_multiplier = 0.6
				_:
					m.albedo_color = Color(0.12, 0.13, 0.15)
					m.roughness = 0.6
			_cache[key] = m
		return _cache[key] as Material
	return null


func _ancestor_name(node: Node) -> String:
	var n: Node = node
	while n != null and n != self:
		if n.name.begins_with("Palm") or n.name.begins_with("Bus_Stop") \
				or n.name.begins_with("Traffic") or n.name.begins_with("Car_") \
				or n.name == "Prop":
			return String(n.name)
		n = n.get_parent()
	return String(node.name)
