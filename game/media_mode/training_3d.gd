extends RefCounted
## Suspend the visual branches while main, the HUD and the workout controllers run.

var node_modes: Dictionary = {}
var viewport_modes: Dictionary = {}
var disabled_3d := false


func suspend(game: Node3D) -> void:
	var viewport := game.get_viewport()
	disabled_3d = viewport.disable_3d
	viewport.disable_3d = true
	for child in game.get_children():
		if child is Node3D:
			_suspend_branch(child, true)
		elif child is SubViewport:
			_suspend_branch(child, true)


func _suspend_branch(node: Node, branch_root: bool) -> void:
	if branch_root or node.process_mode != Node.PROCESS_MODE_INHERIT:
		node_modes[node] = node.process_mode
		node.process_mode = Node.PROCESS_MODE_DISABLED
	if node is SubViewport:
		viewport_modes[node] = node.render_target_update_mode
		node.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for child in node.get_children():
		_suspend_branch(child, false)


func restore(game: Node3D) -> void:
	for node in node_modes:
		if is_instance_valid(node):
			node.process_mode = node_modes[node]
	node_modes.clear()
	for viewport in viewport_modes:
		if is_instance_valid(viewport):
			viewport.render_target_update_mode = viewport_modes[viewport]
	viewport_modes.clear()
	game.get_viewport().disable_3d = disabled_3d
