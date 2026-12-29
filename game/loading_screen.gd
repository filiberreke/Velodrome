extends CanvasLayer
## Covers the window while the game loads; a rider keeps lapping the track of the wordmark.
##
## Building the game scene is one long call on the main thread. Godot draws nothing until it
## returns, so the rider used to stand still for seconds. Now every node that enters the tree
## is a chance to draw this layer straight away (see keep_alive). The order in which the game
## builds stays the same and nothing half-built is shown or processed.
const Style := preload("res://menu_theme.gd")
const Track := preload("res://loading_track.gd")
const REFERENCE := Vector2(1920, 1080)
const FRAME_USEC := 30000
## The first image of the arena compiles shaders and uploads meshes: hand it over in parts.
const REVEAL_STEPS := 12
## The loading screen on display, or null. Untyped: a script cannot name itself here.
static var active = null
var label: Label
var track: Control
var viewports: Array[SubViewport] = []
var last_draw := 0
var drawing := false
var close_requested := false

func _ready() -> void:
	active = self
	layer = 128
	# A fixed 1920 x 1080 page, scaled by _fit(): the game changes the window mode while it
	# builds, and containers only follow such a change once the main thread is free again.
	var page := Control.new()
	page.theme = Style.create()
	page.size = REFERENCE
	add_child(page)
	var shade := ColorRect.new()
	shade.color = Style.NAVY
	shade.position = -REFERENCE
	shade.size = REFERENCE * 3.0
	page.add_child(shade)
	var center := CenterContainer.new()
	center.size = REFERENCE
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	center.add_child(column)
	column.add_child(Style.logo())
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 620
	panel.add_theme_stylebox_override("panel", Style.logo_card(Style.PAPER, Style.NAVY, 3, Style.LOGO_BLUE, 24, 8, 28))
	column.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)
	label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(label)
	track = Track.new()
	content.add_child(track)
	get_window().close_requested.connect(func(): close_requested = true)
	_fit()

func _exit_tree() -> void:
	if active == self: active = null

func _process(_delta: float) -> void:
	_fit()
	last_draw = Time.get_ticks_usec()

## Nothing under the loading screen may react yet.
func _input(_event: InputEvent) -> void:
	get_viewport().set_input_as_handled()

func _fit() -> void:
	var area := get_viewport().get_visible_rect().size
	var factor := minf(area.x / REFERENCE.x, area.y / REFERENCE.y)
	if factor <= 0.0: return
	var target := Transform2D(0.0, Vector2(factor, factor), 0.0, (area - REFERENCE * factor) / 2.0)
	if transform != target: transform = target

## Shows a stage and waits until it is on screen, before work that blocks the main thread.
func stage(message: String) -> void:
	label.text = message
	for i in 2: await get_tree().process_frame

## Call this from long loops on the main thread. It costs nothing without a loading screen.
static func keep_alive() -> void:
	if active != null: active.draw_now()

func draw_now() -> void:
	var now := Time.get_ticks_usec()
	if drawing or now - last_draw < FRAME_USEC or OS.get_thread_caller_id() != OS.get_main_thread_id(): return
	drawing = true
	# Keeps the window alive for the OS. Clicks and keys during loading are dropped on purpose.
	DisplayServer.force_process_and_drop_events()
	_fit()
	track.advance(minf((now - last_draw) / 1000000.0, 0.1))
	_hold_viewports()
	RenderingServer.force_draw()
	last_draw = Time.get_ticks_usec()
	drawing = false

## The game's own viewports wait until they are complete; only this layer is drawn.
func _hold_viewports() -> void:
	for viewport in viewports:
		if is_instance_valid(viewport):
			RenderingServer.viewport_set_update_mode(viewport.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_DISABLED)

func _node_added(node: Node) -> void:
	if node is SubViewport: viewports.append(node)
	draw_now()

## Replaces the current scene. Returns null if the scene cannot be created; else the loading
## screen removes itself once the new scene is on display.
func open(packed: PackedScene) -> Node:
	var scene := packed.instantiate()
	if scene == null: return null
	var tree := get_tree()
	var previous := tree.current_scene
	tree.node_added.connect(_node_added)
	tree.root.add_child(scene)
	tree.current_scene = scene
	if previous != null: previous.queue_free()
	# Last in the tree is first in line for input.
	tree.root.move_child(self, -1)
	_reveal(scene)
	return scene

func _reveal(scene: Node) -> void:
	var mode := scene.process_mode
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	# Building steps the game deferred to its first frame (the riders' boxes) still belong here.
	_hold_viewports()
	for i in 2: await get_tree().process_frame
	get_tree().node_added.disconnect(_node_added)
	# Hide the meshes in the renderer only, so the nodes keep their own visibility.
	var world: Array[GeometryInstance3D] = []
	var main_viewport: Viewport = viewports[0] if not viewports.is_empty() else null
	for node: GeometryInstance3D in scene.find_children("*", "GeometryInstance3D", true, false):
		if node.is_visible_in_tree() and node.get_viewport() == main_viewport:
			world.append(node)
			RenderingServer.instance_set_visible(node.get_instance(), false)
	var share := ceili(world.size() / float(REVEAL_STEPS))
	var pictures := ceili(viewports.size() / float(REVEAL_STEPS))
	for step in REVEAL_STEPS:
		# The game itself comes first, then the pictures on the menu tiles.
		for i in mini(pictures, viewports.size()):
			var viewport: SubViewport = viewports.pop_front()
			if is_instance_valid(viewport): viewport.render_target_update_mode = viewport.render_target_update_mode
		for i in range(step * share, mini((step + 1) * share, world.size())):
			if is_instance_valid(world[i]):
				RenderingServer.instance_set_visible(world[i].get_instance(), world[i].is_visible_in_tree())
		await get_tree().process_frame
	for i in 2: await get_tree().process_frame
	active = null
	if is_instance_valid(scene): scene.process_mode = mode
	var window := get_window()
	queue_free()
	if close_requested: window.close_requested.emit.call_deferred()
