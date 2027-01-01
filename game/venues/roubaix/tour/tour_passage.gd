extends RefCounted
## The dark at the end of a tunnel. The next landscape is finished there and then handed to the
## video card piece by piece, one piece per frame. The first picture of a new landscape compiles
## its shaders: in one go that froze an older computer for seconds, long enough to lose the trainer.
const BUILD_MS := 30.0 ## Building per frame while everything is black.
const FIRST_PIECE := 1.0 / 40.0 ## Share of the landscape in the first picture ...
const LARGEST_PIECE := 1.0 / 8.0 ## ... and at most, once the video card turns out to keep up.
const LAP_AFTER_S := 0.5 ## Only a longer wait shows the rider on the track.
const DRAW_USEC := 50000
var patient := DisplayServer.get_name() != "headless" ## Nobody looks at a headless game: nothing has to wait.
var hud: Control
var viewport: Viewport ## Of the game; behind the curtain it need not draw a landscape.
var land: Node3D ## Landscape that is still being built.
var arrive := Callable()
var known := {} ## What the video card has drawn before.
var hidden: Array = [] ## [node, layers]
var shown := 0
var piece := FIRST_PIECE
var usual_ms := 0.0 ## A frame with everything still hidden.
var drawn_at := 0
var since := 0
var frame := -1
var lapping := false
var screens: Array[SubViewport] = [] ## Of the new stadium; they wait until it stands.
var last_draw := 0
var drawing := false

func busy() -> bool: return land != null or not hidden.is_empty()

## Calls `then` once `next` stands. The curtain closes only when there is something to wait for.
func wait_for(next: Node3D, text: String, then: Callable) -> void:
	if not patient:
		then.call()
		return
	if next.done >= next.tasks.size() and known.has(next.get_instance_id()):
		then.call()
		return
	hud.curtain(text, 1.0, true)
	lapping = false
	since = Time.get_ticks_msec()
	land = next
	arrive = then
	viewport.disable_3d = true

## Shows everything below `roots` in parts, then opens the curtain.
func unveil(roots: Array, key: Variant) -> void:
	if not patient or known.has(key):
		known[key] = true
		hud.curtain("", 0.0)
		return
	known[key] = true
	if since == 0: since = Time.get_ticks_msec()
	hud.curtain_level = 1.0
	hud.curtain_aim = 1.0
	shown = 0
	piece = FIRST_PIECE
	usual_ms = 0.0
	drawn_at = 0
	for root: Node in roots:
		for node: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
			if node.layers == 0 or not node.is_visible_in_tree(): continue
			hidden.append([node, node.layers])
			node.layers = 0
	if hidden.is_empty(): _open()

## One piece of work per drawn frame, however many steps the game takes in between.
func advance() -> void:
	if not busy() or frame == Engine.get_process_frames(): return
	frame = Engine.get_process_frames()
	lapping = lapping or Time.get_ticks_msec() - since > LAP_AFTER_S * 1000.0
	if land != null:
		if not land.work(BUILD_MS): return
		viewport.disable_3d = false
		var then := arrive
		land = null
		arrive = Callable()
		then.call()
		return
	_adapt()
	_show(mini(hidden.size(), shown + maxi(1, ceili(hidden.size() * piece))))
	if shown >= hidden.size(): _open()

## Nothing new in the last picture? Then the next piece may be larger.
func _adapt() -> void:
	var now := Time.get_ticks_msec()
	var ms := float(now - drawn_at) if drawn_at > 0 else 0.0
	drawn_at = now
	if ms <= 0.0: return
	if usual_ms <= 0.0: usual_ms = ms
	if ms < usual_ms * 1.4 + 30.0: piece = minf(piece * 2.0, LARGEST_PIECE)
	else: piece = maxf(piece * 0.5, FIRST_PIECE)

func _show(until: int) -> void:
	while shown < until:
		if is_instance_valid(hidden[shown][0]): hidden[shown][0].layers = hidden[shown][1]
		shown += 1

func _open() -> void:
	hidden.clear()
	since = 0
	hud.curtain("", 0.0)

# --- a whole stadium ------------------------------------------------------------------

## Building a stadium is one long call. Every node that enters the tree is a chance to draw the
## rider on the track, as in loading_screen.gd.
func begin_long_call() -> void:
	if not patient: return
	viewport.disable_3d = true
	lapping = true
	since = Time.get_ticks_msec()
	last_draw = Time.get_ticks_usec()

func node_added(node: Node) -> void:
	if not patient: return
	if node is SubViewport: screens.append(node)
	var now := Time.get_ticks_usec()
	if drawing or now - last_draw < DRAW_USEC: return
	drawing = true
	DisplayServer.force_process_and_drop_events() # Or Windows calls the game unresponsive.
	hud.shade_track.show()
	hud.shade_track.modulate.a = 1.0
	hud.shade_track.advance(minf((now - last_draw) / 1000000.0, 0.1))
	for screen in screens:
		if is_instance_valid(screen): RenderingServer.viewport_set_update_mode(screen.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_DISABLED)
	RenderingServer.force_draw()
	last_draw = Time.get_ticks_usec()
	drawing = false

func end_long_call() -> void:
	if not patient: return
	viewport.disable_3d = false
	for screen in screens:
		if is_instance_valid(screen): screen.render_target_update_mode = screen.render_target_update_mode
	screens.clear()

## The training stops, or starts again: nothing stays hidden.
func clear() -> void:
	_show(hidden.size())
	hidden.clear()
	if land != null: viewport.disable_3d = false
	land = null
	arrive = Callable()
	lapping = false
	since = 0
