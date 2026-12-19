# =============================================================================
# res://scripts/car/vehicle_audio.gd
# Unity original: CarAudio.cs  ->  Godot 4
#
# 100% procedural: no audio files. Layers (identical structure to Unity):
#   engine harmonics + wind noise + road rumble + gear click + brake screech.
# Unity's OnAudioFilterRead is replaced by AudioStreamGeneratorPlayback.push_buffer.
# Everything below runs on the main thread; the generator buffers the samples.
# =============================================================================
class_name VehicleAudio
extends Node

@export var car_path: NodePath

# Master / layer volumes (Unity defaults).
@export var master: float = 0.72
@export var engine_vol: float = 1.0
@export var wind_vol: float = 0.85
@export var road_vol: float = 1.1
@export var gear_click_vol: float = 0.55
@export var screech_vol: float = 0.60

# Fallback engine model when no CarController is present.
@export var idle_rpm: float = 900.0
@export var max_rpm: float = 5500.0
@export var max_speed: float = 30.0

const BUFFER_FRAMES: int = 1024      # fixed-size push buffer (never reallocated beyond this)
const BUFFER_SECONDS: float = 0.1

# Per-sample smoothing time constants. The actual coefficient is
# 1 - exp(-(1/sampleRate) / tau), so it scales with AudioServer.get_mix_rate()
# exactly as the spec requires.
const RPM_TAU: float = 0.0595
const LOAD_TAU: float = 0.026
const SPEED_TAU: float = 0.034
const BRAKE_TAU: float = 0.011
const GAIN_TAU: float = 0.026
const TONE_TAU: float = 0.026

var car: CarController = null
var player: AudioStreamPlayer = null
var playback: AudioStreamGeneratorPlayback = null
var sample_rate: int = 48000
var chunk: PackedVector2Array = PackedVector2Array()

# Main-thread targets read from the controller.
var rpm_t: float = 900.0
var load_t: float = 0.0
var speed_t: float = 0.0
var brake_t: float = 0.0
var road_gain_t: float = 1.0
var road_tone_t: float = 0.012
var screech_on_t: bool = false

# Audio-thread-style state (kept here, advanced once per generated sample).
var rpm_s: float = 900.0
var load_s: float = 0.0
var speed_s: float = 0.0
var brake_s: float = 0.0
var road_gain_s: float = 1.0
var road_tone_s: float = 0.012
var eng_phase: float = 0.0
var lp_wind: float = 0.0
var lp_road: float = 0.0
var click_env: float = 0.0
var click_freq: float = 170.0
var click_trig: bool = false
var screech_env: float = 0.0
var screech_on: bool = false
var sample_index: int = 0

var _signal_connected: bool = false
var _prev_gear: int = -1

# XorShift32, same seed as Unity (0x9E3779B9).
var _seed: int = 0x9E3779B9


func _ready() -> void:
	sample_rate = int(AudioServer.get_mix_rate())
	if sample_rate < 8000:
		sample_rate = 48000

	var generator := AudioStreamGenerator.new()
	generator.mix_rate = sample_rate
	generator.buffer_length = BUFFER_SECONDS

	player = AudioStreamPlayer.new()
	player.name = "EngineAudio"
	player.stream = generator
	player.autoplay = false
	add_child(player)
	player.play()

	rpm_t = idle_rpm
	rpm_s = idle_rpm
	car = _find_car()
	if car != null and not car.gear_changed.is_connected(_on_gear_changed):
		car.gear_changed.connect(_on_gear_changed)
		_signal_connected = true

	# AudioStreamGeneratorPlayback is stereo: push_buffer expects interleaved
	# L/R float pairs, so the array holds BUFFER_FRAMES * 2 samples.
	chunk.resize(2 * BUFFER_FRAMES)


func _exit_tree() -> void:
	if car != null and is_instance_valid(car) and _signal_connected:
		if car.gear_changed.is_connected(_on_gear_changed):
			car.gear_changed.disconnect(_on_gear_changed)
	_signal_connected = false
	if player != null and is_instance_valid(player):
		player.stop()


func _find_car() -> CarController:
	var n := get_node_or_null(car_path)
	if n is CarController:
		return n as CarController
	if car_path == NodePath(""):
		for node in get_tree().get_nodes_in_group("car"):
			if node is CarController:
				return node as CarController
	return null


func _on_gear_changed(old_gear: int, new_gear: int) -> void:
	# Only forward-to-forward changes click, like the Unity callback.
	if old_gear < 1 or new_gear < 1:
		return
	click_freq = 170.0 + randf_range(-25.0, 25.0)
	click_trig = true


# =============================================================================
# Main thread: read controller state, then fill the generator buffer
# =============================================================================
func _process(_delta: float) -> void:
	if car == null or not is_instance_valid(car):
		car = _find_car()
	_update_targets()

	if playback == null and player != null and is_instance_valid(player):
		playback = player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return

	var available := playback.get_frames_available()
	if available <= 0:
		return
	var n: int = mini(available, BUFFER_FRAMES)
	if chunk.size() != 2 * n:
		chunk.resize(2 * n)

	# Snapshot the boolean flag once per callback (Unity copies volatile flags).
	screech_on = screech_on_t
	for i in range(n):
		var s := _next_sample()
		chunk[i] = Vector2(s, s)   # mono source duplicated to both channels
	playback.push_buffer(chunk)


func _update_targets() -> void:
	if car == null or not is_instance_valid(car):
		rpm_t = idle_rpm + load_s * 400.0
		load_t = 0.0
		speed_t = 0.0
		road_gain_t = 1.0
		road_tone_t = 0.012
		brake_t = 0.0
		screech_on_t = false
		return

	rpm_t = car.rpm
	load_t = car.throttle_load
	speed_t = clampf(absf(car.forward_speed) / maxf(0.001, max_speed), 0.0, 1.0)
	road_gain_t = car.surface_noise
	road_tone_t = car.surface_noise_tone

	# Brake screech follows tire slip; sand has screech = 0 and cancels it.
	var slip_level := clampf((car.tire_slip - 0.14) / 0.12, 0.0, 1.0)
	var brake_input := 1.0 if Input.is_action_pressed("brake") else 0.0
	brake_t = maxf(brake_input, slip_level) * car.surface_screech
	screech_on_t = brake_t > 0.1 and (car.speed_kmh / 3.6) > 3.0

	var g := car.gear
	if not _signal_connected and g >= 1 and _prev_gear >= 1 and g != _prev_gear and speed_t > 0.05:
		click_freq = 170.0 + randf_range(-25.0, 25.0)
		click_trig = true
	_prev_gear = g


# =============================================================================
# One sample of the DSP chain
# =============================================================================
func _next_sample() -> float:
	var dt := 1.0 / float(sample_rate)

	# Smooth the targets per sample (rate derived from the mix rate).
	rpm_s += (rpm_t - rpm_s) * (1.0 - exp(-dt / RPM_TAU))
	load_s += (load_t - load_s) * (1.0 - exp(-dt / LOAD_TAU))
	speed_s += (speed_t - speed_s) * (1.0 - exp(-dt / SPEED_TAU))
	brake_s += (brake_t - brake_s) * (1.0 - exp(-dt / BRAKE_TAU))
	road_gain_s += (road_gain_t - road_gain_s) * (1.0 - exp(-dt / GAIN_TAU))
	road_tone_s += (road_tone_t - road_tone_s) * (1.0 - exp(-dt / TONE_TAU))

	# Engine oscillator: twice per revolution (firing frequency).
	var f := rpm_s / 60.0 * 2.0
	eng_phase += f * dt
	if eng_phase >= 1.0:
		eng_phase -= 1.0
	var p := eng_phase * TAU

	# Harmonic stack: 1, .65@2, .50@3, .28@4, .16@5, .10@7, .30@0.5
	var eng := (sin(p)
		+ 0.65 * sin(2.0 * p)
		+ 0.50 * sin(3.0 * p)
		+ 0.28 * sin(4.0 * p)
		+ 0.16 * sin(5.0 * p)
		+ 0.10 * sin(7.0 * p)
		+ 0.30 * sin(0.5 * p))
	eng *= engine_vol * 0.11 * (0.45 + 0.55 * load_s)

	# One noise source feeds both filtered layers (wind = bright, road = dark).
	var w := _noise()
	lp_wind += (w - lp_wind) * 0.22
	var wind := lp_wind * speed_s * speed_s * wind_vol * 0.40

	var tone_comp := sqrt(0.012 / maxf(0.004, road_tone_s))
	lp_road += (w - lp_road) * road_tone_s
	var road := lp_road * tone_comp * speed_s * road_vol * road_gain_s * 1.35

	# Gear-change click: short decaying metallic tap around 170 +/- 25 Hz.
	if click_trig:
		click_env = 1.0
		click_trig = false
	var click := 0.0
	if click_env > 0.001:
		click = sin(click_freq * TAU * (1.0 - click_env)) * click_env
		click *= gear_click_vol * 0.22
		click_env *= 0.986

	# Brake screech: band-limited noise centred near 700 Hz.
	var screech := 0.0
	if screech_on:
		screech_env = minf(screech_env + dt * 8.0, 1.0)
		var sf := 700.0 + _noise() * 30.0
		screech = _noise() * sin(sf * TAU * float(sample_index) * dt)
		screech *= screech_vol * 0.16 * screech_env * brake_s
	else:
		screech_env = maxf(screech_env - dt * 14.0, 0.0)
	sample_index += 1

	# Final mix + soft clip: mix / (1 + |mix|) * master.
	var mix := eng + wind + road + click + screech
	mix = mix / (1.0 + absf(mix))
	return mix * master


## XorShift32 -> [-1, 1]. Masks emulate C# uint wraparound on 64-bit ints.
func _noise() -> float:
	_seed = (_seed ^ ((_seed << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF
	# Logical >> 17: after masking to 32 bits only the low 15 bits survive,
	# so an arithmetic shift on a 64-bit int gives the same result there.
	_seed = (_seed ^ ((_seed >> 17) & 0x7FFF)) & 0xFFFFFFFF
	_seed = (_seed ^ ((_seed << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF
	return float(_seed & 0xFFFFFF) / 8388608.0 - 1.0
