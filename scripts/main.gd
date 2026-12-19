extends Node
## Entry point. Mirrors RouteSelect -> Drive_Main / CityDrive flow.

func _ready() -> void:
	var target := "res://scenes/RouteSelect.tscn"
	if not ResourceLoader.exists(target):
		target = "res://scenes/Drive_Main.tscn"
	if ResourceLoader.exists(target):
		get_tree().change_scene_to_file(target)
	else:
		push_error("No playable scene found in the Godot project")
