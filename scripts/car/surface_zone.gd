# =============================================================================
# res://scripts/car/surface_zone.gd
# Unity original: SurfaceZone.cs  ->  Godot 4
#
# Put this script on any object whose collider declares a driving surface
# (road mesh, sand patch, ...). A collider with no SurfaceZone in its parent
# chain is treated as FALLBACK (sand), exactly like the Unity version.
# =============================================================================
class_name SurfaceZone
extends Node3D

## Integer order MUST match Unity's `enum SurfaceKind`.
enum SurfaceKind { Asphalt, Sand, Gravel, PackedDirt }

## Unity: `public static SurfaceKind Fallback = SurfaceKind.Sand;`
const FALLBACK: int = SurfaceKind.Sand

@export var kind: SurfaceKind = SurfaceKind.Asphalt

# -----------------------------------------------------------------------------
# Constants for the six surface multipliers:
# (grip, stiffness, roll, noise, tone, screech)
# These are the exact values from section 3.2 / SurfaceZone.Defaults().
# -----------------------------------------------------------------------------
const PROFILE_DEFS: Dictionary = {
	SurfaceKind.Asphalt:    {"grip": 1.00, "stiffness": 1.00, "roll": 1.0, "noise": 1.00, "tone": 0.012, "screech": 1.00},
	SurfaceKind.Sand:       {"grip": 0.72, "stiffness": 0.78, "roll": 2.2, "noise": 0.55, "tone": 0.030, "screech": 0.00},
	SurfaceKind.Gravel:     {"grip": 0.80, "stiffness": 0.85, "roll": 1.6, "noise": 1.30, "tone": 0.060, "screech": 0.30},
	SurfaceKind.PackedDirt: {"grip": 0.85, "stiffness": 0.90, "roll": 1.5, "noise": 0.80, "tone": 0.020, "screech": 0.15},
}
const NEUTRAL_TONE: float = 0.012

# -----------------------------------------------------------------------------
# Inner classes keep everything in this single file (no extra .gd files).
# Access them from other scripts as SurfaceZone.SurfaceMix / SurfaceZone.SurfaceProfile.
# -----------------------------------------------------------------------------
class SurfaceProfile:
	var kind: int = 0
	var grip: float = 1.0
	var stiffness: float = 1.0
	var roll: float = 1.0
	var noise: float = 1.0
	var tone: float = 0.012
	var screech: float = 1.0

	func _init(
		p_kind: int = 0,
		p_grip: float = 1.0,
		p_stiffness: float = 1.0,
		p_roll: float = 1.0,
		p_noise: float = 1.0,
		p_tone: float = 0.012,
		p_screech: float = 1.0
	) -> void:
		kind = p_kind
		grip = p_grip
		stiffness = p_stiffness
		roll = p_roll
		noise = p_noise
		tone = p_tone
		screech = p_screech


## Smoothed surface values for one axle (Unity: `struct SurfaceMix`).
class SurfaceMix:
	var grip: float = 1.0
	var stiffness: float = 1.0
	var roll: float = 1.0
	var noise: float = 1.0
	var tone: float = 0.012
	var screech: float = 1.0

	static func neutral() -> SurfaceMix:
		return SurfaceMix.new()

	## k is normally 1 - exp(-surfaceBlendRate * dt); k = 1 snaps instantly.
	func blend(p: SurfaceProfile, k: float) -> void:
		grip = lerpf(grip, p.grip, k)
		stiffness = lerpf(stiffness, p.stiffness, k)
		roll = lerpf(roll, p.roll, k)
		noise = lerpf(noise, p.noise, k)
		tone = lerpf(tone, p.tone, k)
		screech = lerpf(screech, p.screech, k)


static var _profiles: Array = []

static func _ensure_profiles() -> void:
	if _profiles.size() == 4:
		return
	_profiles.clear()
	for k in [SurfaceKind.Asphalt, SurfaceKind.Sand, SurfaceKind.Gravel, SurfaceKind.PackedDirt]:
		var d: Dictionary = PROFILE_DEFS[k]
		_profiles.append(SurfaceProfile.new(
			k,
			float(d["grip"]),
			float(d["stiffness"]),
			float(d["roll"]),
			float(d["noise"]),
			float(d["tone"]),
			float(d["screech"])
		))


## Returns the immutable profile table entry for a SurfaceKind value.
static func profile(kind_value: int) -> SurfaceProfile:
	_ensure_profiles()
	return _profiles[clampi(kind_value, 0, 3)] as SurfaceProfile


## Unity: `SurfaceZone.Resolve(Collider col)`. `collider` is the dictionary
## entry returned by PhysicsDirectSpaceState3D.intersect_ray (a Node3D / body).
## Walks up the parent chain looking for a SurfaceZone.
static func resolve(collider) -> int:
	if collider == null:
		return FALLBACK
	var node := collider as Node
	while node != null:
		if node is SurfaceZone:
			return (node as SurfaceZone).kind
		node = node.get_parent()
	return FALLBACK


func _ready() -> void:
	# T03 defines the group "surface"; harmless if the scene already assigned it.
	if not is_in_group("surface"):
		add_to_group("surface")
