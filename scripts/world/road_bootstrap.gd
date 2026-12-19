class_name RoadBootstrap
extends Node3D
## Builds a runtime pool of road segments under this node (port of Unity's
## CityRoadChainBootstrap). The template / first existing child counts as
## segment 00; copies are appended until the forced-odd count is reached.
## Runs in _ready (Unity used Awake with execution order -1000). A missing
## template is handled gracefully: existing children are simply renamed.

@export var segment_template: PackedScene
@export var segment_count: int = 3
@export var name_prefix: String = "CityRoadSegment_Runtime_"


func _ready() -> void:
	# Force an odd count, at least 3.
	var wanted: int = maxi(3, segment_count)
	if wanted % 2 == 0:
		wanted += 1

	# The first direct child (if any) is the template instance. If there is
	# none, create it from the PackedScene.
	if get_child_count() == 0:
		if segment_template == null:
			push_warning("RoadBootstrap: no segment_template and no existing child; nothing to pool.")
			return
		_add_preserving_transform(segment_template.instantiate())

	# Fill up to the wanted count (template already counts as the first one).
	var guard: int = 0
	while get_child_count() < wanted:
		if segment_template == null:
			push_warning("RoadBootstrap: cannot fill the pool without a segment_template.")
			break
		_add_preserving_transform(segment_template.instantiate())
		guard += 1
		if guard > 512: # safety valve against a runaway loop
			break

	# Deterministic names: prefix00, prefix01, ...
	var i: int = 0
	for child in get_children():
		child.name = "%s%02d" % [name_prefix, i]
		i += 1


func _add_preserving_transform(node: Node) -> void:
	# Mirrors Unity's SetParent(transform, worldPositionStays: true): when the
	# node already has a parent, reparent while keeping its global transform.
	if node.get_parent() != null:
		node.reparent(self, true)
	else:
		add_child(node)
