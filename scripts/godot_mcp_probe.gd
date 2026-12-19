extends Node

func _ready() -> void:
	var bridge := Engine.get_main_loop()
	# Locate the bridge/dock registered by the addon (autoload-like singleton).
	var bridge_node := _find_in_tree("MCPBridge")
	var dock := _find_in_tree("MCPStatusDock")
	print("MCP BRIDGE present=", bridge_node != null, " DOCK present=", dock != null)
	if dock != null and dock.has_method("get_status"):
		print("MCP STATUS=", dock.get_status())
	elif bridge_node != null and bridge_node.has_method("get_status"):
		print("MCP STATUS=", bridge_node.get_status())
	else:
		# Fallback: inspect the main loop / editor interface for the bridge.
		var loop := Engine.get_main_loop()
		print("MAIN LOOP=", loop, " class=", loop.get_class())
	get_tree().quit()

func _find_in_tree(nm: String) -> Node:
	for n in get_tree().root.get_children():
		if n.name == nm or n.get_class() == nm:
			return n
	for n in get_tree().root.find_children("*", nm):
		if n.get_class() == nm:
			return n
	return null
