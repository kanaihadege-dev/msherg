# =============================================================================
# res://scripts/car/skid_effects.gd
# Unity original: CarSkidEffects.cs  ->  Godot 4
#
# Dark tire marks on asphalt are a dynamically rebuilt ImmediateMesh strip
# (Unity TrailRenderer replacement); smoke/dust are 4 CPUParticles3D emitters.
# Everything is driven by CarController's per-wheel methods, so visuals match
# the physics. All materials/textures are generated at runtime (no assets).
# =============================================================================
class_name SkidEffects
extends Node3D

@export var car_path: NodePath

# Mark geometry (Unity values).
@export var mark_width: float = 0.24
@export var mark_lifetime: float = 25.0
@export var mark_offset: float = 0.025
@export var mark_threshold: float = 0.25
## A point is added at most every X seconds and only after 0.2 m of travel,
## which keeps the 25 s trail cheap to rebuild every frame.
@export var mark_sample_interval: float = 0.05
@export var max_mark_points: int = 600

# Particle rates (Unity values).
@export var smoke_rate: float = 38.0
@export var dust_rate: float = 24.0

# SurfaceKind values (SurfaceZone.SurfaceKind).
const ASPHALT: int = 0
const SAND: int = 1
const GRAVEL: int = 2
const PACKED_DIRT: int = 3

# Colors from section 3.3 / CarSkidEffects.cs.
const SMOKE_COLOR: Color = Color(0.86, 0.86, 0.86, 0.50)
const SAND_COLOR: Color = Color(0.80, 0.67, 0.47, 0.42)
const DIRT_COLOR: Color = Color(0.58, 0.52, 0.43, 0.40)
const MARK_COLOR: Color = Color(0.04, 0.04, 0.04, 0.60)

var car: CarController = null
var mark_root: Node3D = null
var trails: Array[MeshInstance3D] = []
var trail_meshes: Array[ImmediateMesh] = []
## Each entry is [world_position, normal, birth_time].
var trail_points: Array = []
var puffs: Array[CPUParticles3D] = []
var trail_material: StandardMaterial3D = null
var puff_material: StandardMaterial3D = null

var _last_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _last_mark_time: Array[float] = [-10.0, -10.0, -10.0, -10.0]
var _now: float = 0.0


func _ready() -> void:
	trail_material = _make_trail_material()
	puff_material = _make_puff_material()

	# Marks live in world space: do NOT parent them to the (moving) car.
	var parent := get_tree().current_scene
	if parent == null:
		parent = get_tree().root
	mark_root = Node3D.new()
	mark_root.name = "SkidMarks"
	parent.add_child.call_deferred(mark_root)

	for i in range(4):
		_make_trail(i)
		puffs.append(_make_puff(i))

	car = _find_car()


func _find_car() -> CarController:
	var n := get_node_or_null(car_path)
	if n is CarController:
		return n as CarController
	if car_path == NodePath(""):
		for node in get_tree().get_nodes_in_group("car"):
			if node is CarController:
				return node as CarController
	return null


func _make_trail_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _make_puff_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _make_puff_texture()
	return mat


## 64x64 soft radial alpha texture, built at runtime like Unity's puff texture.
func _make_puff_texture() -> ImageTexture:
	var n_size: int = 64
	var img := Image.create(n_size, n_size, false, Image.FORMAT_RGBA8)
	for y in range(n_size):
		for x in range(n_size):
			var dx := (float(x) + 0.5) / float(n_size) * 2.0 - 1.0
			var dy := (float(y) + 0.5) / float(n_size) * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var alpha := clampf(1.0 - r, 0.0, 1.0)
			alpha = alpha * alpha * (3.0 - 2.0 * alpha)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(img)


func _make_trail(i: int) -> void:
	var mesh := ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.name = "SkidMark_%d" % i
	mi.mesh = mesh
	mi.material_override = trail_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark_root.add_child(mi)
	trail_meshes.append(mesh)
	trails.append(mi)
	trail_points.append([])


func _make_puff(i: int) -> CPUParticles3D:
	var ps := CPUParticles3D.new()
	ps.name = "TirePuff_%d" % i
	var quad := QuadMesh.new()
	quad.size = Vector2(0.6, 0.6)
	ps.mesh = quad
	ps.material_override = puff_material
	ps.amount = 250
	ps.lifetime = 1.4
	ps.lifetime_randomness = 0.4
	ps.direction = Vector3.UP
	ps.spread = 60.0
	ps.gravity = Vector3(0.0, 0.3, 0.0)   # slight rise (Unity gravityModifier -0.03)
	# Godot 4 CPUParticles3D has no `initial_velocity` float property;
	# direction/spread above drive emission, quad size controls visible size.
	ps.color = SMOKE_COLOR
	ps.emitting = false
	add_child(ps)
	return ps


# =============================================================================
# Per-frame visual update
# =============================================================================
func _process(delta: float) -> void:
	if car == null or not is_instance_valid(car):
		car = _find_car()
	if car == null:
		return
	_now += delta
	var speed := car.speed_kmh / 3.6

	for i in range(4):
		var grounded := car.wheel_grounded(i)
		var sk := car.wheel_skid(i) if grounded else 0.0
		var kind := car.wheel_surface(i)
		var paved := kind == ASPHALT
		var p := car.wheel_contact_point(i) if grounded else global_position
		var n := car.wheel_contact_normal(i) if grounded else Vector3.UP

		# ---- tire marks: only paved ground and enough slip ----
		var marking := grounded and paved and sk > mark_threshold
		if marking:
			var pts: Array = trail_points[i]
			var far_enough := pts.is_empty() or p.distance_to(_last_pos[i]) > 0.2
			if far_enough and _now - _last_mark_time[i] >= mark_sample_interval:
				pts.append([p + n * mark_offset, n, _now])
				_last_pos[i] = p
				_last_mark_time[i] = _now
				if pts.size() > max_mark_points:
					pts.pop_front()
		# Existing marks fade out on their own (Unity: finished trail fades for 25 s).
		_rebuild_trail(i)

		# ---- smoke (asphalt) / dust (loose surfaces) ----
		var rate := 0.0
		var color := SMOKE_COLOR
		if paved:
			rate = sk * smoke_rate
			color = SMOKE_COLOR
		else:
			var look := 0.7 if i < 2 else 1.0
			var dust := (clampf((speed - 2.0) / 18.0, 0.0, 1.0) * 0.55 + sk * 0.8) * look
			rate = dust * dust_rate if grounded else 0.0
			color = SAND_COLOR if kind == SAND else DIRT_COLOR

		var ps := puffs[i]
		ps.global_position = p + n * 0.05
		ps.color = color
		# Godot 4 has no emission_rate on CPUParticles3D; amount/lifetime is the rate.
		ps.emitting = rate > 0.01
		if ps.emitting:
			ps.amount = maxi(1, int(round(rate * maxf(0.05, ps.lifetime))))


func _rebuild_trail(i: int) -> void:
	var mesh := trail_meshes[i]
	mesh.clear_surfaces()
	var pts: Array = trail_points[i]
	if pts.size() < 2:
		return

	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var half := 0.5 * mark_width
	for j in range(pts.size()):
		var entry: Array = pts[j]
		var pos: Vector3 = entry[0]
		var n: Vector3 = entry[1]
		var born: float = entry[2]

		var prev: Vector3 = pos
		var next: Vector3 = pos
		if j > 0:
			prev = pts[j - 1][0]
		if j < pts.size() - 1:
			next = pts[j + 1][0]
		var direction := next - prev
		var tangent := direction.normalized() if direction.length_squared() > 0.000001 else Vector3.FORWARD
		var side_dir := n.cross(tangent)
		var side := side_dir.normalized() * half if side_dir.length_squared() > 0.000001 else Vector3.RIGHT * half

		var age := (_now - born) / maxf(0.001, mark_lifetime)
		var alpha := 0.6 if age < 0.7 else lerpf(0.6, 0.0, clampf((age - 0.7) / 0.3, 0.0, 1.0))
		var col := Color(MARK_COLOR.r, MARK_COLOR.g, MARK_COLOR.b, alpha)

		mesh.surface_set_normal(n)
		mesh.surface_set_color(col)
		mesh.surface_add_vertex(pos + side)
		mesh.surface_add_vertex(pos - side)
	mesh.surface_end()


func _exit_tree() -> void:
	for mi in trails:
		if is_instance_valid(mi):
			mi.queue_free()
	trails.clear()
	trail_meshes.clear()
	for ps in puffs:
		if is_instance_valid(ps):
			ps.queue_free()
	puffs.clear()
	if is_instance_valid(mark_root):
		mark_root.queue_free()
	mark_root = null
