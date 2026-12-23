# =============================================================================
# res://scripts/car/car_controller.gd
# Unity original: SimpleCarController.cs  ->  Godot 4 (RigidBody3D)
#
# Raycast-suspension car on a single rigid body (no WheelCollider equivalents):
# 4 spring/damper struts + anti-roll bars, per-wheel tire forces with relaxation
# length / peak-then-slide curve / friction ellipse, ABS-lite + TC + ESP,
# automatic gearbox, RWD open differential, drag + downforce + yaw damping.
#
# COORDINATE SYSTEM / HANDEDNESS ------------------------------------------------
# Godot-native convention throughout: local -Z is forward, local +X is the
# car's right-hand side, and a positive `steer_angle` / `steer_input` turns the
# car RIGHT (which is a NEGATIVE rotation about world +Y in Godot's right-handed
# frame). The Unity original used left-handed +Z forward with a positive yaw
# rate meaning "right"; every yaw-rate / angular-velocity term below is mirrored
# accordingly, while the physical tuning numbers are identical.
# The lateral axis is `forward.cross(up)` (= +X for a -Z-facing car) and the
# tire lateral axis is `steered_forward.cross(normal)`.
# =============================================================================
class_name CarController
extends RigidBody3D

signal gear_changed(old_gear: int, new_gear: int)

# -----------------------------------------------------------------------------
# Orientation & wheels
# -----------------------------------------------------------------------------
@export var wheel_mounts: Array[Vector3] = [
	Vector3(-0.78, 0.37, -1.56),  # 0 = FL
	Vector3(0.78, 0.37, -1.56),   # 1 = FR
	Vector3(-0.78, 0.37, 1.51),   # 2 = RL
	Vector3(0.78, 0.37, 1.51),    # 3 = RR
]
## Explicit FL, FR, RL, RR Marker3D paths. When assigned, their local positions
## overwrite `wheel_mounts` and drive front_z / rear_z / track / wheel_radius.
@export var wheel_nodes: Array[NodePath] = []

# -----------------------------------------------------------------------------
# Engine & gearbox (automatic) -- LIVE scene values from section 3.1
# -----------------------------------------------------------------------------
@export var max_speed: float = 90.0
@export var peak_torque: float = 650.0
@export var idle_rpm: float = 900.0
@export var redline_rpm: float = 7000.0
@export var launch_rpm: float = 2600.0
@export var upshift_rpm: float = 6000.0
@export var downshift_rpm: float = 2300.0
@export var shift_time: float = 0.25
@export var final_drive: float = 4.0
@export var gear_ratios: Array = [3.8, 2.4, 1.7, 1.3, 1.05, 0.78]
@export var reverse_ratio: float = 3.4
@export var driveline_efficiency: float = 0.9

# -----------------------------------------------------------------------------
# Per-car realistic dynamics (opt-in). The live scene uses the legacy path.
# -----------------------------------------------------------------------------
@export var realistic_dynamics_enabled: bool = false
@export var wheel_mass: float = 22.0
@export var peak_longitudinal_slip_ratio: float = 0.12

# -----------------------------------------------------------------------------
# Brakes & drive limits
# -----------------------------------------------------------------------------
@export var brake_force: float = 12500.0
@export var engine_braking: float = 350.0
@export var max_reverse_speed: float = 10.0
@export var reverse_force_scale: float = 0.6
@export var brake_bias_front: float = 0.68
@export var abs_limit: float = 0.92

# -----------------------------------------------------------------------------
# Input response & simulation rate
# -----------------------------------------------------------------------------
@export var instant_input: bool = true
@export var physics_hz: float = 120.0
@export var tc_slip_target: float = 1.05
@export var throttle_rise: float = 5.0
@export var throttle_fall: float = 9.0
@export var brake_rise: float = 8.0
@export var brake_fall: float = 10.0
@export var keyboard_steer_rate_high_speed: float = 1.8

# -----------------------------------------------------------------------------
# Resistance
# -----------------------------------------------------------------------------
@export var drag_coefficient: float = 0.4
@export var rolling_resistance: float = 0.015
@export var downforce_coefficient: float = 1.0
@export var aero_grip_trust: float = 0.85

# -----------------------------------------------------------------------------
# Steering
# -----------------------------------------------------------------------------
@export var max_steer_angle: float = 36.0
@export var high_speed_steer_angle: float = 3.0
@export var steer_grip_factor: float = 1.0
@export var steer_speed: float = 140.0
@export var steer_return_speed: float = 220.0
@export var steer_rate_at_top_speed: float = 0.0
@export var visual_steer_gain_high_speed: float = 3.0
@export var visual_steer_gain: float = 1.5
@export var ackermann: float = 1.0

# -----------------------------------------------------------------------------
# Tires
# -----------------------------------------------------------------------------
@export var front_grip: float = 1.9
@export var rear_grip: float = 2.1
@export var peak_slip_deg: float = 10.0
@export var slide_grip_ratio: float = 0.82
@export var load_sensitivity: float = 0.12
@export var relaxation_length: float = 0.7
@export var handbrake_grip_scale: float = 0.45
@export var low_speed_slip_ref: float = 3.0

# -----------------------------------------------------------------------------
# Suspension
# -----------------------------------------------------------------------------
@export var static_sag: float = 0.12
@export var bump_travel: float = 0.14
@export var damper_bump: float = 1800.0
@export var damper_rebound: float = 2800.0
@export var anti_roll_front: float = 9000.0
@export var anti_roll_rear: float = 6000.0
@export var bump_stop_stiffness: float = 120000.0
@export var wheel_visual_smoothing: float = 30.0

# -----------------------------------------------------------------------------
# Surfaces (probed under each axle)
# -----------------------------------------------------------------------------
## 3D physics layer mask; -1 = all layers (Unity's `~0`).
@export var surface_mask: int = -1
@export var surface_probe_height: float = 0.6
@export var surface_probe_distance: float = 2.5
@export var surface_blend_rate: float = 12.0

# -----------------------------------------------------------------------------
# Chassis
# -----------------------------------------------------------------------------
@export var center_of_mass_height: float = 0.45
@export var center_of_mass_bias: float = 0.52
@export var body_friction: float = 0.02
@export var yaw_damping: float = 150.0

# -----------------------------------------------------------------------------
# Driver aids & feel
# -----------------------------------------------------------------------------
@export var counter_steer_assist: float = 0.8
@export var counter_steer_deadzone_deg: float = 3.0
@export var steering_wheel_ratio: float = 13.0
@export var stability: float = 0.5
@export var stability_torque: float = 3500.0
@export var traction_control: float = 0.9
@export var traction_control_lat_g: float = 0.25
@export var esp_slip_deg: float = 7.5
@export var grip_aware_steering: float = 1.0
@export var steer_peak_slip_fraction: float = 0.9
@export var yaw_limit_start: float = 0.9
@export var yaw_limit_end: float = 1.4
@export var esp_smoothing: float = 10.0
@export var esp_slip_torque: float = 300.0
@export var steer_slip_allowance: float = 0.6
@export var high_speed_steer_rate: float = 0.3

# -----------------------------------------------------------------------------
# Scripted input (tests / replays). Use set_override_input() from other scripts.
# -----------------------------------------------------------------------------
@export var override_input: bool = false
@export var override_throttle: float = 0.0
@export var override_steer: float = 0.0
@export var override_handbrake: float = 0.0

# Hard-coded constants from the Unity source (section 3.1 "ثوابت مشفّرة").
const TORQUE_RISE_FRACTION: float = 0.55
const RAD_TO_RPM: float = 9.5493
const SLIDE_CURVE_SCALE: float = 1.6
const ELLIPSE_FLOOR: float = 0.05
const LATERAL_FORCE_CAP: float = 0.22
const ANTI_REVERSE_CAP: float = 0.25
const ABS_LOCK_START: float = -0.12
const ABS_LOCK_END: float = -0.35
const ABS_RELEASE: float = 0.8
const GRIP_AWARE_START: float = 10.0
const GRIP_AWARE_RANGE: float = 12.0
const RPM_SMOOTH_SHIFT: float = 6.0
const RPM_SMOOTH_NORMAL: float = 14.0

# -----------------------------------------------------------------------------
# Public read state for HUD / camera / audio / effects (section 3.1)
# -----------------------------------------------------------------------------
var steer_angle: float = 0.0
var forward_speed: float = 0.0
var grounded: bool = false
var rpm: float = 900.0
var gear: int = 1                       # 1..N forward, -1 reverse
var throttle_load: float = 0.0
var tire_slip: float = 0.0             # largest wheel slip angle (rad)
var surface_front: int = 0              # SurfaceZone.SurfaceKind.Asphalt
var surface_rear: int = 0
var body_slip_angle: float = 0.0        # rad, + = travelling right of the nose
var local_acceleration: Vector3 = Vector3.ZERO

var speed_kmh: float:
	get:
		return linear_velocity.length() * 3.6

var surface_grip: float:
	get:
		return 0.5 * (mix_f.grip + mix_r.grip)

var surface_noise: float:
	get:
		return 0.5 * (mix_f.noise + mix_r.noise)

var surface_noise_tone: float:
	get:
		return 0.5 * (mix_f.tone + mix_r.tone)

var surface_screech: float:
	get:
		return minf(mix_f.screech, mix_r.screech)   # sand cancels screech

var is_shifting: bool:
	get:
		return shift_timer > 0.0

# -----------------------------------------------------------------------------
# Internals
# -----------------------------------------------------------------------------
var mix_f = SurfaceZone.SurfaceMix.new()
var mix_r = SurfaceZone.SurfaceMix.new()
var surf_init: bool = false

var esp_torque_sm: float = 0.0
var front_z: float = -1.56
var rear_z: float = 1.51
var track: float = 1.56
var wheelbase: float = 3.07
var com_z: float = 0.0
var a: float = 0.0                     # COM -> front axle distance (positive)
var b: float = 0.0                     # COM -> rear axle distance (positive)

var steer_input: float = 0.0
var throttle_input: float = 0.0
var brake_input: float = 0.0
var handbrake: float = 0.0
var shift_timer: float = 0.0
var steer_l: float = 0.0
var steer_r: float = 0.0

var hard: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var spring: Array[float] = [0.0, 0.0, 0.0, 0.0]
var full_len: Array[float] = [0.0, 0.0, 0.0, 0.0]
var contact: Array[bool] = [false, false, false, false]
var fz: Array[float] = [0.0, 0.0, 0.0, 0.0]
var comp: Array[float] = [0.0, 0.0, 0.0, 0.0]
var comp_prev: Array[float] = [0.0, 0.0, 0.0, 0.0]
var spring_len: Array[float] = [0.0, 0.0, 0.0, 0.0]
var vis_len: Array[float] = [0.0, 0.0, 0.0, 0.0]
var slip_dyn: Array[float] = [0.0, 0.0, 0.0, 0.0]
var long_slip_dyn: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheel_angular_speed: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheel_visual_angle: Array[float] = [0.0, 0.0, 0.0, 0.0]
var fx_last: Array[float] = [0.0, 0.0, 0.0, 0.0]
var skid: Array[float] = [0.0, 0.0, 0.0, 0.0]
var hit_point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var hit_normal: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]
var mount_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]

var wheel_radius: float = 0.3686
var spin_angle: float = 0.0
var rear_spin_angle: float = 0.0
var wheel_dynamics_initialized: bool = false
var prev_vel: Vector3 = Vector3.ZERO
var prev_vel_init: bool = false

# =============================================================================
# Setup
# =============================================================================
func _ready() -> void:
	if not is_in_group("car"):
		add_to_group("car")

	# Mirrors the Unity Rigidbody setup. Drag is modelled explicitly; contact
	# friction is kept at ~0 so the simulated tires are the only tire model.
	linear_damp = 0.0
	angular_damp = 0.05
	# Godot 4.8 has no per-body CCD enum; high physics tick rate approximates Unity's ContinuousDynamic.
	mass = maxf(1.0, mass)
	if physics_hz > 1.0:
		Engine.physics_ticks_per_second = int(round(physics_hz))
	if physics_material_override == null:
		var pm := PhysicsMaterial.new()
		pm.friction = body_friction
		pm.rough = true
		pm.bounce = 0.0
		physics_material_override = pm

	_setup_wheels()

	wheelbase = maxf(0.5, absf(front_z - rear_z))
	com_z = lerpf(rear_z, front_z, center_of_mass_bias)
	a = absf(front_z - com_z)
	b = absf(com_z - rear_z)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, center_of_mass_height, com_z)

	# Spring rates from the static load per wheel so the body sits at the hard points.
	var g := gravity_mag()
	var load_f := 0.5 * mass * g * b / wheelbase
	var load_r := 0.5 * mass * g * a / wheelbase
	var sag := maxf(0.02, static_sag)
	for i in range(4):
		spring[i] = (load_f if i < 2 else load_r) / sag
		full_len[i] = bump_travel + sag
		spring_len[i] = bump_travel
		vis_len[i] = bump_travel

	rpm = idle_rpm
	gear = 1
	sleeping = false


func _setup_wheels() -> void:
	var have_mounts := wheel_mounts.size() >= 4
	if have_mounts:
		for i in range(4):
			hard[i] = wheel_mounts[i]

	var assigned := 0
	for i in range(4):
		if i >= wheel_nodes.size():
			continue
		var p: NodePath = wheel_nodes[i]
		if p == NodePath(""):
			continue
		var n := get_node_or_null(p)
		if n is Node3D:
			hard[i] = to_local((n as Node3D).global_position)
			assigned += 1

	front_z = hard[0].z
	rear_z = hard[2].z
	track = maxf(0.5, absf(hard[1].x - hard[0].x))
	wheel_radius = maxf(0.2, hard[0].y) if (assigned > 0 or have_mounts) else 0.3686


func gravity_mag() -> float:
	var g: float = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.81))
	return absf(float(g))


func _wheel_node(i: int) -> Node3D:
	if i < 0 or i >= wheel_nodes.size() or i >= 4:
		return null
	var n := get_node_or_null(wheel_nodes[i])
	return n as Node3D


# =============================================================================
# Input (_process): keyboard ramps + optional analog gamepad axes via InputMap
# =============================================================================
func _process(delta: float) -> void:
	if override_input:
		throttle_input = override_throttle
		steer_input = override_steer
		handbrake = override_handbrake
		brake_input = 0.0
		_update_wheel_visuals()
		return

	# InputMap actions: throttle, brake, steer_left, steer_right, handbrake.
	# Map the gamepad triggers/stick to these actions with a ~0.08 deadzone.
	var thr_pressed := Input.get_action_strength("throttle")
	var brk_pressed := Input.get_action_strength("brake")
	var s_right := Input.get_action_strength("steer_right")
	var s_left := Input.get_action_strength("steer_left")

	# S / down is a single negative throttle command in the legacy model;
	# FixedUpdate decides brake vs. reverse from the current speed.
	var t := thr_pressed - brk_pressed
	var s := s_right - s_left
	var hb := Input.get_action_strength("handbrake")
	if hb <= 0.0 and Input.is_action_pressed("handbrake"):
		hb = 1.0

	var analog_t := (thr_pressed > 0.001 and thr_pressed < 0.999) or (brk_pressed > 0.001 and brk_pressed < 0.999)
	var analog := false
	if absf(s) > 0.08:
		s = signf(s) * inverse_lerp(0.08, 1.0, minf(absf(s), 1.0))
		analog = true
	else:
		s = 0.0

	if realistic_dynamics_enabled:
		_apply_realistic_inputs(thr_pressed, brk_pressed, delta)
	elif analog_t:
		throttle_input = t
	else:
		var cur := throttle_input
		var rate := 0.0
		if t > cur:
			rate = brake_fall if cur < 0.0 else throttle_rise
		else:
			rate = throttle_fall if cur > 0.0 else brake_rise
		throttle_input = move_toward(cur, t, rate * delta)

	if realistic_dynamics_enabled:
		steer_input = s
	else:
		var spd01 := clampf(absf(forward_speed) / max_speed, 0.0, 1.0)
		var in_rate := 12.0 if analog else (8.0 if absf(s) < 0.001 else lerpf(6.0, keyboard_steer_rate_high_speed, spd01))
		if not analog and absf(s) > 0.001 and absf(steer_input) > 0.001 and signf(s) != signf(steer_input):
			in_rate = maxf(in_rate * 3.0, 9.0)
		steer_input = move_toward(steer_input, s, in_rate * delta)

	handbrake = hb
	_update_wheel_visuals()


func _apply_realistic_inputs(throttle_command: float, brake_command: float, delta: float) -> void:
	var reverse_at_stop := brake_command > 0.01 and forward_speed < 0.5
	var target := -brake_command if reverse_at_stop else (0.0 if brake_command > 0.01 else throttle_command)
	var cur := throttle_input
	var rate := 0.0
	if target > cur:
		rate = brake_fall if cur < 0.0 else throttle_rise
	else:
		rate = throttle_fall if cur > 0.0 else brake_rise
	throttle_input = target if instant_input else move_toward(cur, target, rate * delta)
	brake_input = 0.0 if reverse_at_stop else clampf(brake_command, 0.0, 1.0)


# =============================================================================
# Physics (_physics_process): exact operation order from the Unity FixedUpdate
# =============================================================================
func _physics_process(delta: float) -> void:
	var dt := delta
	if dt <= 0.0:
		return

	var vel := linear_velocity
	var up := global_transform.basis.y.normalized()
	var fwd := -global_transform.basis.z.normalized()
	var right := fwd.cross(up).normalized()
	var v_f := vel.dot(fwd)
	var speed := vel.length()
	forward_speed = v_f

	if realistic_dynamics_enabled and not wheel_dynamics_initialized:
		for i in range(4):
			wheel_angular_speed[i] = v_f / wheel_radius
		wheel_dynamics_initialized = true

	if prev_vel_init:
		var la := global_transform.basis.inverse() * ((vel - prev_vel) / dt)
		local_acceleration = lerp(local_acceleration, la, 1.0 - exp(-8.0 * dt))
	prev_vel = vel
	prev_vel_init = true

	if absf(throttle_input) > 0.01 or brake_input > 0.01 or absf(steer_input) > 0.01:
		sleeping = false

	# --- surface under each axle scales tire friction and stiffness ---
	update_surfaces(dt)
	var f_grip: float = front_grip * mix_f.grip
	var aero_d := downforce_coefficient * speed * speed / maxf(1.0, mass * gravity_mag())
	var aero_grip := lerpf(1.0, (1.0 + aero_d) * maxf(0.6, 1.0 - load_sensitivity * aero_d), aero_grip_trust)
	var f_grip_cap: float = f_grip * aero_grip

	# --- steering: kinematic angle + slip angle of peak grip, rate limited ---
	var peak_slip_f := peak_slip_deg * deg_to_rad(1.0) / maxf(0.3, mix_f.stiffness)
	var kin := atan(steer_grip_factor * f_grip_cap * 9.81 * wheelbase / (v_f * v_f + 1.0))
	var grip_limit := (kin + peak_slip_f * steer_slip_allowance) * rad_to_deg(1.0)
	var limit := clampf(grip_limit, high_speed_steer_angle, max_steer_angle)

	var beta := atan2(vel.dot(right), maxf(absf(v_f), low_speed_slip_ref))
	body_slip_angle = beta
	var assist := 0.0
	if counter_steer_assist > 0.0 and v_f > 6.0:
		var bd := beta * rad_to_deg(1.0)
		var dz := counter_steer_deadzone_deg * (1.0 + 1.5 * clampf(v_f / max_speed, 0.0, 1.0))
		assist = signf(bd) * maxf(0.0, absf(bd) - dz) * counter_steer_assist
	if assist != 0.0 and signf(steer_input) != signf(assist):
		assist *= 1.0 - clampf(absf(steer_input) * 3.0, 0.0, 1.0)
	var target_steer := clampf(steer_input * limit + assist, -max_steer_angle, max_steer_angle)

	# Grip-aware limit + yaw limiter (front slip must stay near its peak).
	var theta_f := atan2(
		vel.dot(right) - angular_velocity.y * a,
		maxf(absf(v_f), low_speed_slip_ref)
	) * rad_to_deg(1.0)
	var peak_deg := peak_slip_deg / maxf(0.3, mix_f.stiffness) * steer_peak_slip_fraction
	# Unity: Clamp01((|vF| - 10) / 12) -> blends in above ~10 m/s.
	var w_grip := clampf((absf(v_f) - GRIP_AWARE_START) / GRIP_AWARE_RANGE, 0.0, 1.0) * grip_aware_steering
	var hi_v := lerpf(max_steer_angle, theta_f + peak_deg, w_grip)
	var lo_v := lerpf(-max_steer_angle, theta_f - peak_deg, w_grip)
	var yaw_max := maxf(0.05, f_grip_cap * 9.81 / maxf(absf(v_f), 5.0))
	var yaw_dir := -angular_velocity.y * signf(target_steer) / yaw_max
	if yaw_dir > yaw_limit_start:
		var ky := clampf((yaw_dir - yaw_limit_start) / maxf(0.05, yaw_limit_end - yaw_limit_start), 0.0, 1.0)
		target_steer *= 1.0 - w_grip * (ky * ky * (3.0 - 2.0 * ky))
	target_steer = clampf(target_steer, lo_v, hi_v)

	# The assist may ease off but must never reverse the driver's input.
	if absf(steer_input) > 0.05 and signf(target_steer) != signf(steer_input):
		target_steer = 0.0
	var steering_in := (absf(target_steer) > absf(steer_angle) and signf(target_steer) == signf(steer_angle)) or absf(steer_angle) < 0.01
	var rate := steer_speed if steering_in else steer_return_speed
	var speed01 := clampf(absf(v_f) / max_speed, 0.0, 1.0)
	var rate_at_speed := lerpf(rate, steer_rate_at_top_speed, speed01) if steer_rate_at_top_speed > 0.0 else rate * lerpf(1.0, high_speed_steer_rate, speed01)
	steer_angle = move_toward(steer_angle, target_steer, rate_at_speed * dt)
	var angs := compute_ackermann(steer_angle)
	steer_l = float(angs[0])
	steer_r = float(angs[1])

	update_gearbox(v_f, dt)

	# --- suspension ---
	var contacts := probe_wheels(dt)
	grounded = contacts > 0
	if not grounded:
		tire_slip = 0.0
		for k in range(4):
			skid[k] = 0.0
		if not realistic_dynamics_enabled:
			return

	var m := mass
	var g := gravity_mag()
	var downforce := downforce_coefficient * speed * speed
	for i in range(4):
		if contact[i]:
			# Godot's apply_force position is an offset from the body origin (world axes),
			# not an absolute world point like Unity's AddForceAtPosition.
			apply_force(up * fz[i], mount_pos[i] - global_position)

	# --- longitudinal: drive / brake request for the whole car ---
	var drive_force := 0.0
	var brake_total := 0.0
	if throttle_input > 0.01:
		if v_f < -0.5:
			brake_total = brake_force * throttle_input
		else:
			var taper := clampf((1.0 - v_f / max_speed) / 0.1, 0.0, 1.0)
			drive_force = wheel_force(gear) * taper * throttle_input
	elif throttle_input < -0.01:
		if v_f > 0.5:
			brake_total = brake_force * -throttle_input
		else:
			var taper_r := clampf(1.0 - (-v_f) / max_reverse_speed, 0.0, 1.0)
			drive_force = -wheel_force(-1) * reverse_force_scale * taper_r * -throttle_input
	elif absf(v_f) > 0.2:
		brake_total = engine_braking * clampf(absf(v_f) / 2.0, 0.0, 1.0)
	if realistic_dynamics_enabled and brake_input > 0.01:
		drive_force = 0.0
		brake_total = maxf(brake_total, brake_force * brake_input)
	var handbrake_force := handbrake * brake_force * 0.5

	# --- tire forces at each contact patch ---
	var static_fz := maxf(1.0, m * g * 0.25)
	var max_slip := 0.0
	for i in range(4):
		if not contact[i] or fz[i] <= 1.0:
			slip_dyn[i] = 0.0
			long_slip_dyn[i] = 0.0
			skid[i] = 0.0
			fx_last[i] = 0.0
			if realistic_dynamics_enabled:
				var drive_torque_air := drive_force * wheel_radius * 0.5 if i >= 2 else 0.0
				var share_air := 0.5 * brake_bias_front if i < 2 else 0.5 * (1.0 - brake_bias_front)
				var brake_force_air := brake_total * share_air + (handbrake_force * 0.5 if i >= 2 else 0.0)
				var inertia_air := maxf(0.1, 0.5 * maxf(1.0, wheel_mass) * wheel_radius * wheel_radius)
				var direction_air := signf(wheel_angular_speed[i]) if absf(wheel_angular_speed[i]) > 0.5 else signf(v_f)
				wheel_angular_speed[i] += (drive_torque_air - direction_air * brake_force_air * wheel_radius) / inertia_air * dt
			continue

		var front := i < 2
		var mix = mix_f if front else mix_r
		var n := hit_normal[i]
		var steer_deg := steer_l if i == 0 else (steer_r if i == 1 else 0.0)
		var hf := Basis(up, -deg_to_rad(steer_deg)) * fwd
		hf = project_on_plane(hf, n).normalized()
		var hr := hf.cross(n)               # car-right lateral axis of the tire
		var vp := point_velocity(hit_point[i])
		var vl := vp.dot(hf)
		var vs := vp.dot(hr)

		var load := clampf(1.0 - load_sensitivity * (fz[i] / static_fz - 1.0), 0.6, 1.25)
		var mu: float = (front_grip if front else rear_grip) * mix.grip * load
		if not front and handbrake > 0.5:
			mu *= handbrake_grip_scale

		var fx_max: float = mu * fz[i]
		var fx := 0.0
		var bf := 0.0
		if realistic_dynamics_enabled:
			var drive_torque := 0.0 if front else drive_force * wheel_radius * 0.5
			var brake_share_r := 0.5 * brake_bias_front if front else 0.5 * (1.0 - brake_bias_front)
			var service_brake := minf(brake_total * brake_share_r, abs_limit * fx_max)
			var hand_brake := 0.0 if front else handbrake_force * 0.5   # bypasses ABS
			var inertia := maxf(0.1, 0.5 * maxf(1.0, wheel_mass) * wheel_radius * wheel_radius)
			var omega := wheel_angular_speed[i]
			var direction := signf(omega) if absf(omega) > 0.5 else signf(vl)
			var service_scale := 1.0
			var drive_scale := 1.0
			var omega_free := omega + (drive_torque - direction * (service_brake + hand_brake) * wheel_radius) / inertia * dt
			var slip_ratio := (omega_free * wheel_radius - vl) / maxf(absf(vl), 2.0)

			if service_brake > 0.0 and slip_ratio < ABS_LOCK_START:
				var lock_demand := inv_lerp01(ABS_LOCK_START, ABS_LOCK_END, slip_ratio)
				service_scale = 1.0 - ABS_RELEASE * lock_demand

			if not front and drive_torque != 0.0 and traction_control > 0.0 and handbrake < 0.5:
				var sgn := signf(drive_torque)
				var v_drive := sgn * vl
				if v_drive > -0.5:
					var cap_w := (v_drive + peak_longitudinal_slip_ratio * tc_slip_target * maxf(absf(vl), 2.0)) / wheel_radius
					var allow := maxf(0.0, (cap_w - sgn * omega) * inertia / dt + sgn * fx_last[i] * wheel_radius)
					var mag_d := absf(drive_torque)
					drive_torque = sgn * lerpf(mag_d, minf(mag_d, allow), clampf(traction_control, 0.0, 1.0))
				var lat_g := absf(local_acceleration.x) / g
				var lateral_demand := clampf((lat_g - traction_control_lat_g) / 0.5, 0.0, 1.0)
				drive_scale = 1.0 - 0.5 * lateral_demand * traction_control

			omega_free = omega + (drive_torque * drive_scale - direction * (service_brake * service_scale + hand_brake) * wheel_radius) / inertia * dt
			var slip_target := (omega_free * wheel_radius - vl) / maxf(absf(vl), 2.0)
			var long_tau := maxf(0.01, relaxation_length / maxf(absf(vl), 5.0))
			long_slip_dyn[i] = lerpf(long_slip_dyn[i], slip_target, 1.0 - exp(-dt / long_tau))
			fx = signf(long_slip_dyn[i]) * fx_max * tire_curve(absf(long_slip_dyn[i]) / maxf(0.01, peak_longitudinal_slip_ratio))
			fx = clampf(fx, -fx_max, fx_max)
			bf = service_brake * service_scale + hand_brake
			wheel_angular_speed[i] = omega_free - fx * wheel_radius / inertia * dt
			if absf(wheel_angular_speed[i]) < 0.02 and absf(vl) < 0.2:
				wheel_angular_speed[i] = 0.0
		else:
			fx = 0.0 if front else drive_force * 0.5
			if not front and traction_control > 0.0 and handbrake < 0.5 and fx > 0.0:
				var peak_tc := peak_slip_deg * deg_to_rad(1.0) / maxf(0.3, mix.stiffness)
				var slip_demand_tc := clampf((absf(slip_dyn[i]) / peak_tc - 0.2) / 0.6, 0.0, 1.0)
				var lat_g_tc := absf(local_acceleration.x) / g
				var acc_demand := clampf((lat_g_tc - traction_control_lat_g) / 0.5, 0.0, 1.0)
				var demand := maxf(slip_demand_tc, acc_demand) * traction_control
				var tc_cap: float = lerpf(1.0, 0.3, demand) * mu * fz[i]
				fx = minf(fx, tc_cap)
			var brake_share := 0.5 * brake_bias_front if front else 0.5 * (1.0 - brake_bias_front)
			bf = minf(brake_total * brake_share, abs_limit * mu * fz[i])   # ABS-lite
			if not front:
				bf += handbrake_force * 0.5                                 # handbrake bypasses ABS
			bf = minf(bf, m * absf(vl) / dt * ANTI_REVERSE_CAP)
			fx += (-1.0 if vl >= 0.0 else 1.0) * bf
			fx = clampf(fx, -fx_max, fx_max)

		fx_last[i] = fx
		var used: float = absf(fx) / fx_max if fx_max > 0.01 else 0.0
		var lat_scale := sqrt(maxf(ELLIPSE_FLOOR, 1.0 - used * used))   # friction ellipse

		var target := atan2(vs, maxf(absf(vl), low_speed_slip_ref))
		var tau := maxf(0.01, relaxation_length / maxf(absf(vl), 2.0))
		slip_dyn[i] = lerpf(slip_dyn[i], target, 1.0 - exp(-dt / tau))
		var peak := peak_slip_deg * deg_to_rad(1.0) / maxf(0.3, mix.stiffness)
		var fy: float = -signf(slip_dyn[i]) * fz[i] * mu * lat_scale * tire_curve(absf(slip_dyn[i]) / peak)
		var cap_fy := LATERAL_FORCE_CAP * m * absf(vs) / dt
		fy = clampf(fy, -cap_fy, cap_fy)
		max_slip = maxf(max_slip, absf(slip_dyn[i]))
		var lat_skid := inv_lerp01(0.9, 1.6, absf(slip_dyn[i]) / peak) * clampf(absf(vs) / 1.5, 0.0, 1.0)
		var lon_skid := 0.0
		if realistic_dynamics_enabled:
			lon_skid = inv_lerp01(peak_longitudinal_slip_ratio, peak_longitudinal_slip_ratio * 3.0, absf(long_slip_dyn[i])) * clampf(maxf(absf(vl), absf(wheel_angular_speed[i] * wheel_radius - vl)) / 4.0, 0.0, 1.0)
		elif bf > 0.0 and used > 0.98:
			lon_skid = clampf(absf(vl) / 4.0, 0.0, 1.0)
		skid[i] = maxf(lat_skid, lon_skid)

		apply_force(hr * fy + hf * fx, hit_point[i] - global_position)

	tire_slip = max_slip

	# --- resistance at the centre of mass ---
	# Apply explicitly at the COM world point (Unity Rigidbody.AddForce).
	var com_world := to_global(center_of_mass)
	if speed > 0.01:
		var resist: float = drag_coefficient * speed * speed + rolling_resistance * 0.5 * (mix_f.roll + mix_r.roll) * m * g
		resist = minf(resist, m * speed / dt)
		apply_force(-vel / speed * resist, com_world - global_position)
	apply_force(-up * downforce, com_world - global_position)

	# --- small yaw damping (world up, like Unity's Vector3.up) ---
	var av := angular_velocity
	apply_torque(Vector3.UP * (-av.y * yaw_damping))

	# --- ESP-like stabiliser: yaw error + slip, released under handbrake ---
	var esp_target := 0.0
	if stability > 0.0 and handbrake < 0.5 and v_f > 8.0:
		var desired := -v_f * tan(steer_angle * deg_to_rad(1.0)) / wheelbase
		var yaw_ref := maxf(0.05, f_grip_cap * 9.81 / maxf(absf(v_f), 5.0))
		desired = clampf(desired, -yaw_ref, yaw_ref)
		var err := av.y - desired
		var mag := maxf(0.0, absf(err) - 0.12 - 0.1 * absf(desired))
		if mag > 0.0 and absf(av.y) > absf(desired):
			esp_target += -signf(err) * mag * stability_torque * stability
		var excess := maxf(0.0, absf(beta) * rad_to_deg(1.0) - esp_slip_deg)
		# Godot: positive yaw rate is a LEFT turn, so the slide term triggers when
		# the yaw rate carries the same sign as the body slip (velocity to the right
		# of the nose + right-hand yaw = spinning further into a right-hand slide).
		if excess > 0.0 and signf(av.y) == signf(beta):
			esp_target += -signf(av.y) * excess * esp_slip_torque * stability
	esp_torque_sm = lerpf(esp_torque_sm, esp_target, 1.0 - exp(-esp_smoothing * dt))
	if absf(esp_torque_sm) > 0.01:
		apply_torque(Vector3.UP * esp_torque_sm)


# =============================================================================
# Suspension / surface probes
# =============================================================================
func probe_wheels(dt: float) -> int:
	var up := global_transform.basis.y.normalized()
	var count := 0
	for i in range(4):
		var mount := to_global(hard[i] + Vector3(0.0, bump_travel, 0.0))
		mount_pos[i] = mount
		var full := full_len[i]
		var hit := _raycast(mount, mount - up * (full + wheel_radius))
		if hit.is_empty():
			contact[i] = false
			fz[i] = 0.0
			comp[i] = 0.0
			comp_prev[i] = 0.0
			spring_len[i] = full
			continue
		# Godot's intersect_ray result has no "distance" key (Unity's RaycastHit.distance
		# is measured along the ray); derive it from the hit position.
		var hit_pos: Vector3 = hit.get("position", Vector3.ZERO) as Vector3
		var hit_dist := (hit_pos - mount).dot(-up)
		var raw := hit_dist - wheel_radius
		var spring_len_now := clampf(raw, 0.0, full)
		var c := (full - spring_len_now) + maxf(0.0, -raw)
		var cv := clampf((c - comp_prev[i]) / dt, -8.0, 8.0) if contact[i] else 0.0
		var f := spring[i] * minf(c, full) + (damper_bump if cv > 0.0 else damper_rebound) * cv
		if raw < 0.0:
			f += bump_stop_stiffness * (-raw)
		contact[i] = true
		hit_point[i] = hit.get("position", Vector3.ZERO) as Vector3
		hit_normal[i] = hit.get("normal", Vector3.UP) as Vector3
		comp[i] = c
		comp_prev[i] = c
		spring_len[i] = spring_len_now
		fz[i] = maxf(0.0, f)
		count += 1

	# Anti-roll bars move load from the inner to the outer wheel of an axle.
	for axle in range(2):
		var l := axle * 2
		var r := l + 1
		if not contact[l] or not contact[r]:
			continue
		var arb := (comp[l] - comp[r]) * (anti_roll_front if axle == 0 else anti_roll_rear)
		fz[l] = maxf(0.0, fz[l] + arb)
		fz[r] = maxf(0.0, fz[r] - arb)
	return count


func _raycast(from: Vector3, to: Vector3) -> Dictionary:
	var world := get_world_3d()
	if world == null:
		return {}
	var exclude: Array[RID] = [get_rid()]
	var query := PhysicsRayQueryParameters3D.create(from, to, surface_mask, exclude)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return world.direct_space_state.intersect_ray(query)


func probe_surface(local_point: Vector3, previous: int) -> int:
	var up := global_transform.basis.y.normalized()
	var origin := to_global(local_point) + up * surface_probe_height
	var hit := _raycast(origin, origin - up * surface_probe_distance)
	if hit.is_empty():
		return previous
	return SurfaceZone.resolve(hit.get("collider"))


func update_surfaces(dt: float) -> void:
	var kf := probe_surface(Vector3(0.0, 0.0, front_z), surface_front)
	var kr := probe_surface(Vector3(0.0, 0.0, rear_z), surface_rear)
	surface_front = kf
	surface_rear = kr
	var k := (1.0 - exp(-surface_blend_rate * dt)) if surf_init else 1.0
	surf_init = true
	mix_f.blend(SurfaceZone.profile(kf), k)
	mix_r.blend(SurfaceZone.profile(kr), k)


# =============================================================================
# Tire model helpers
# =============================================================================
## 0..1 grip coefficient for a normalised slip (1 = slip of peak grip).
func tire_curve(u: float) -> float:
	if u < 1.0:
		return sin(1.5707963 * u)
	var t := SLIDE_CURVE_SCALE * (u - 1.0)
	return slide_grip_ratio + (1.0 - slide_grip_ratio) * exp(-t * t)


func point_velocity(world_point: Vector3) -> Vector3:
	# Unity: rb.GetPointVelocity(p) = linearVelocity + angularVelocity x (p - position)
	return linear_velocity + angular_velocity.cross(world_point - global_position)


func project_on_plane(v: Vector3, n: Vector3) -> Vector3:
	# Unity: Vector3.ProjectOnPlane
	return v - n * v.dot(n)


func inv_lerp01(a: float, b: float, v: float) -> float:
	# Godot's inverse_lerp does NOT clamp; Unity's Mathf.InverseLerp does.
	return clampf(inverse_lerp(a, b, v), 0.0, 1.0)


## deg > 0 = turning right. Returns [left_deg, right_deg].
func compute_ackermann(deg: float) -> Array:
	var left := deg
	var right := deg
	if ackermann <= 0.0 or absf(deg) < 0.05:
		return [left, right]
	var cotangent := 1.0 / tan(absf(deg) * deg_to_rad(1.0))
	var half := 0.5 * track
	var inner := atan(wheelbase / maxf(0.01, wheelbase * cotangent - half)) * rad_to_deg(1.0)
	var outer := atan(wheelbase / (wheelbase * cotangent + half)) * rad_to_deg(1.0)
	inner = lerpf(absf(deg), inner, ackermann)
	outer = lerpf(absf(deg), outer, ackermann)
	if deg > 0.0:
		right = inner
		left = outer
	else:
		left = -inner
		right = -outer
	return [left, right]


# =============================================================================
# Gearbox
# =============================================================================
func total_ratio(g: int) -> float:
	if g < 0:
		return reverse_ratio * final_drive
	var n := clampi(g - 1, 0, gear_ratios.size() - 1)
	return float(gear_ratios[n]) * final_drive


func torque_at(rpm_value: float) -> float:
	var x := inv_lerp01(idle_rpm, redline_rpm, rpm_value)
	var up := clampf(x / TORQUE_RISE_FRACTION, 0.0, 1.0)
	var down := clampf((x - TORQUE_RISE_FRACTION) / (1.0 - TORQUE_RISE_FRACTION), 0.0, 1.0)
	return peak_torque * (0.65 + 0.35 * sin(up * PI * 0.5)) * (1.0 - 0.25 * down)


## Traction force at the contact patch (0 while torque is cut for a shift).
func wheel_force(g: int) -> float:
	if shift_timer > 0.0 or rpm >= redline_rpm:
		return 0.0
	return torque_at(rpm) * total_ratio(g) * driveline_efficiency / wheel_radius


func set_gear(g: int) -> void:
	var old := gear
	if old == g:
		return
	gear = g
	gear_changed.emit(old, g)


func update_gearbox(v_f: float, dt: float) -> void:
	if shift_timer > 0.0:
		shift_timer -= dt
	var thr := maxf(0.0, throttle_input)

	if throttle_input < -0.01 and v_f < 0.5 and gear > 0:
		set_gear(-1)
	elif throttle_input > 0.01 and v_f > -0.5 and gear < 0:
		set_gear(1)

	var wheel_rpm := absf(v_f) / wheel_radius * RAD_TO_RPM * total_ratio(gear)
	if realistic_dynamics_enabled and wheel_dynamics_initialized:
		wheel_rpm = 0.5 * (absf(wheel_angular_speed[2]) + absf(wheel_angular_speed[3])) * RAD_TO_RPM * total_ratio(gear)
	var load := maxf(0.0, -throttle_input) if gear < 0 else thr
	throttle_load = move_toward(throttle_load, load, dt * 5.0)
	var target := minf(maxf(wheel_rpm, lerpf(idle_rpm, launch_rpm, load)), redline_rpm)
	var smooth := RPM_SMOOTH_SHIFT if shift_timer > 0.0 else RPM_SMOOTH_NORMAL
	rpm = lerpf(rpm, target, 1.0 - exp(-smooth * dt))

	if gear >= 1 and shift_timer <= 0.0:
		if gear < gear_ratios.size() and rpm > upshift_rpm and thr > 0.3:
			set_gear(gear + 1)
			shift_timer = shift_time
		elif gear > 1 and wheel_rpm < downshift_rpm:
			set_gear(gear - 1)
			shift_timer = shift_time * 0.6


# =============================================================================
# Visual wheels (optional; only touches the Marker3D nodes assigned in the scene)
# =============================================================================
func _update_wheel_visuals() -> void:
	var dt := get_process_delta_time()
	if realistic_dynamics_enabled:
		for i in range(4):
			wheel_visual_angle[i] = fposmod(wheel_visual_angle[i] + wheel_angular_speed[i] * rad_to_deg(1.0) * dt, 360.0)
	else:
		var spin_deg := (forward_speed / wheel_radius) * rad_to_deg(1.0) * dt
		spin_angle = fposmod(spin_angle + spin_deg, 360.0)
		if handbrake <= 0.5:
			rear_spin_angle = fposmod(rear_spin_angle + spin_deg, 360.0)

	var v_gain := lerpf(visual_steer_gain, visual_steer_gain_high_speed, clampf(absf(forward_speed) / max_speed, 0.0, 1.0))
	var vis := clampf(steer_angle * v_gain, -max_steer_angle, max_steer_angle)
	var angs := compute_ackermann(vis)
	var v_steer_l := float(angs[0])
	var v_steer_r := float(angs[1])
	var k := 1.0 - exp(-wheel_visual_smoothing * dt)
	for i in range(4):
		vis_len[i] = lerpf(vis_len[i], spring_len[i], k)
		var n := _wheel_node(i)
		if n == null or not is_instance_valid(n):
			continue
		if i < 2:
			# Positive steer = right turn, which is negative rotation about +Y.
			n.rotation.y = -deg_to_rad(v_steer_l if i == 0 else v_steer_r)
		var spin := wheel_visual_angle[i] if realistic_dynamics_enabled else (spin_angle if i < 2 else rear_spin_angle)
		# Rolling toward local -Z is negative rotation about the +X axle.
		n.rotation.x = -deg_to_rad(spin)


# =============================================================================
# Public API consumed by HUD / camera / audio / skid effects
# =============================================================================
func wheel_skid(i: int) -> float:
	return skid[i] if i >= 0 and i < 4 else 0.0


func wheel_grounded(i: int) -> bool:
	return contact[i] if i >= 0 and i < 4 else false


func wheel_contact_point(i: int) -> Vector3:
	return hit_point[i] if i >= 0 and i < 4 else Vector3.ZERO


func wheel_contact_normal(i: int) -> Vector3:
	return hit_normal[i] if i >= 0 and i < 4 else Vector3.UP


func wheel_surface(i: int) -> int:
	# Returns a SurfaceZone.SurfaceKind value; front axle shares SurfaceFront.
	return surface_front if i < 2 else surface_rear


func set_override_input(throttle: float, steer: float, handbrake_value: float) -> void:
	override_input = true
	override_throttle = throttle
	override_steer = steer
	override_handbrake = handbrake_value
