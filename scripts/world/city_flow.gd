class_name CityFlow
extends Node3D
## Minimal deterministic decoration flow for UrbanPlayerFlow: a handful of
## pedestrian/car props drift along the road on sinusoids. No RNG is used,
## so the motion is identical on every run. Set `enabled` to pause it.

@export var enabled: bool = true
@export var prop_count: int = 4
@export var prop_scene: PackedScene
@export var lateral_amplitude: float = 3.0
@export var travel: float = 40.0
@export var speed: float = 0.15

var _time: float = 0.0
var _props: Array[Node3D] = []


func _ready() -> void:
	var count: int = clampi(prop_count, 0, 64)
	for i in range(count):
		var node: Node3D = null
		if prop_scene != null:
			node = prop_scene.instantiate() as Node3D
		if node == null:
			node = Node3D.new()
		add_child(node)
		_props.append(node)
	_apply(0.0)


func _process(delta: float) -> void:
	if not enabled:
		return
	_time += delta
	_apply(_time)


func _apply(t: float) -> void:
	var n: int = _props.size()
	if n == 0:
		return
	for i in range(n):
		var phase: float = TAU * float(i) / float(n)
		var prop: Node3D = _props[i]
		# Keep traffic in its own lane (right-hand traffic) with a slight sway
		# instead of letting the cars cut straight through the parked player car.
		var lane: float = -3.0 if (i % 2) == 0 else 3.0
		var lateral: float = lane + sin(t * speed + phase) * minf(lateral_amplitude, 0.8)
		var forward: float = fposmod(t * speed * 2.0 + float(i) * (travel / float(n)), travel) - travel * 0.5
		prop.position = Vector3(lateral, 0.0, forward)
