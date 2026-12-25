extends RefCounted
## Zendt de opgenomen beslissende momenten van één omnium-onderdeel uit als EuroMax Cycling-herhaling.
## Het spel staat dan stil: de renners worden uit de opname geplaatst en een infield-camera volgt de kop van de koers.

const Highlights := preload("res://euromax/euromax_highlights.gd")
const ELIMINATED_VISIBLE_S := 2.5
const EuroMaxHud := preload("res://euromax/euromax_hud.gd")
const EuroMaxStyle := preload("res://euromax/euromax_style.gd")
const EuroMaxTicker := preload("res://euromax/euromax_ticker.gd")
const Style := preload("res://menu_theme.gd")
const LOGO := preload("res://assets/commentary/textures/euromax_cycling_logo.png")
const SHOTS := [Vector3(13.0, -9.0, 5.0), Vector3(1.0, -11.0, 6.4), Vector3(-11.0, -8.0, 4.7)]
const SHOT_SECONDS := 6.0
const FADE := 0.7
const ORDER_SLOTS := 6
const DISCIPLINE_KEYS := {"scratch": "RACE_MENU_SCRATCH_RACE", "tempo": "RACE_MENU_TEMPO_RACE", "elimination": "RACE_MENU_ELIMINATION_RACE", "points": "RACE_MENU_POINTS_RACE"}

var active := false
var clips: Array = []
var clip_number := 0
var header := {}
var frames := PackedFloat32Array()
var stride := 0
var time := 0.0
var index := 0
var phase := "in"
var phase_time := 0.0
var return_archive := {}
var layer: CanvasLayer
var hud
var veil: Control
var camera: Camera3D
var previous_camera: Camera3D
var overlay_was_visible := true
var focus_name := ""
var title_text := ""
var stop_action := Callable()
## De kijker stopte zelf, in plaats van alles uit te kijken.
var interrupted := false
var back_key := "OMNIUM_HL_BACK"

## Of er opnames bestaan voor dit onderdeel (voor het tv-icoon).
## Start een uitzending met fragmenten die al in het geheugen zitten; `on_stop` toont daarna de juiste pagina.
func start_clips(game: Node3D, loaded: Array, caption: String, on_stop: Callable) -> bool:
	if active or loaded.is_empty(): return false
	clips = loaded
	title_text = caption
	stop_action = on_stop
	back_key = "COMMON_BACK"
	return _start(game, loaded[0], {})

static func available(race_key: String) -> bool:
	return not Highlights.index_of(race_key).is_empty()

## `on_stop` vervangt de pagina die erna verschijnt; `newest` > 0 toont enkel de laatste zoveel fragmenten.
func start(game: Node3D, race_key: String, archive: Dictionary = {}, on_stop := Callable(), newest := 0) -> bool:
	if active: return false
	clips = Highlights.index_of(race_key).duplicate()
	if newest > 0: clips = clips.slice(-newest)
	if clips.is_empty(): return false
	var first := Highlights.read(String(clips[0].id))
	if first.is_empty(): return false
	title_text = "Omnium · " + String(TranslationServer.translate(DISCIPLINE_KEYS.get(String(first.header.discipline), "")))
	stop_action = on_stop
	back_key = "OMNIUM_HL_BACK"
	return _start(game, first, archive)

func _start(game: Node3D, first: Dictionary, archive: Dictionary) -> bool:
	var riders: Array = first.header.riders
	game._reset()
	game.highlight_riders = riders.duplicate(true)
	game.race_mode = 0
	game.race_laps = maxi(1, int(first.header.get("laps", 1)))
	game.rider_count = riders.size()
	if not game._use_venue(String(first.header.venue)):
		game.highlight_riders = []
		return false
	game._configure_peloton()
	game._set_menu_visible(false)
	game.start_state = "RACING"
	return_archive = archive
	active = true
	interrupted = false
	clip_number = -1
	previous_camera = game.get_viewport().get_camera_3d()
	if game.race_overlay != null and "visible" in game.race_overlay:
		overlay_was_visible = game.race_overlay.visible
		game.race_overlay.visible = false
	camera = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Laag 2: naamkaartjes en energiemeters van het spel horen niet in een uitzending.
	camera.set_cull_mask_value(2, false)
	game.add_child(camera)
	camera.make_current()
	_build_ui(game)
	_load_next(game)
	return true

func _build_ui(game: Node3D) -> void:
	layer = CanvasLayer.new()
	layer.layer = 14
	game.add_child(layer)
	hud = EuroMaxHud.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(hud)
	hud.show_state({"mode": "replay", "riders": [], "order_slots": mini(ORDER_SLOTS, game.rider_count), "ticker": EuroMaxTicker.lines({}),
		"round_text": title_text, "heat_text": ""})
	veil = ColorRect.new()
	(veil as ColorRect).color = Color.BLACK
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(veil)
	var logo := TextureRect.new()
	logo.texture = LOGO
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	logo.custom_minimum_size = Vector2(520, 220)
	logo.offset_left = -260; logo.offset_right = 260; logo.offset_top = -110; logo.offset_bottom = 110
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.add_child(logo)
	var buttons := HBoxContainer.new()
	buttons.theme = Style.create()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	buttons.offset_left = -620; buttons.offset_top = -168; buttons.offset_right = -24; buttons.offset_bottom = -112
	buttons.add_theme_constant_override("separation", 14)
	layer.add_child(buttons)
	var next := Button.new()
	next.text = String(TranslationServer.translate("OMNIUM_HL_NEXT"))
	next.pressed.connect(func(): _skip(game))
	buttons.add_child(next)
	var back := Button.new()
	back.text = String(TranslationServer.translate(back_key))
	back.pressed.connect(func(): interrupted = true; stop(game))
	buttons.add_child(back)

func _load_next(game: Node3D) -> bool:
	while true:
		clip_number += 1
		if clip_number >= clips.size(): return false
		var clip: Dictionary = clips[clip_number] if clips[clip_number].has("frames") else Highlights.read(String(clips[clip_number].id))
		if clip.is_empty() or clip.header.riders.size() != game.rider_count: continue
		header = clip.header
		frames = clip.frames
		stride = int(header.stride)
		time = frames[0]
		index = 0
		focus_name = String(header.get("label_arg", "")) if header.kind == "lap_gain" else ""
		var label := String(TranslationServer.translate(String(header.label_key)))
		# JSON maakt van elk getal een kommagetal: "5" en niet "5.0".
		var argument := str(int(header.label_arg)) if header.label_arg is float else str(header.label_arg)
		label = label.replace("{n}", argument).replace("{name}", EuroMaxStyle.display_name(argument))
		_set_heat_text(label)
		phase = "in"
		phase_time = 0.0
		return true
	return false

func _set_heat_text(text: String) -> void:
	var state: Dictionary = hud.state.duplicate()
	state.heat_text = text
	hud.show_state(state)

func _skip(game: Node3D) -> void:
	if phase == "play": phase = "out"; phase_time = 0.0

func advance(game: Node3D, delta: float) -> void:
	if not active: return
	phase_time += delta
	match phase:
		"in":
			_apply(game, 0.0)
			veil.modulate.a = 1.0 - clampf(phase_time / FADE, 0.0, 1.0)
			if phase_time >= FADE: phase = "play"; phase_time = 0.0
		"play":
			time += delta
			if time >= frames[frames.size() - stride]: phase = "out"; phase_time = 0.0
			else: _apply(game, delta)
		"out":
			veil.modulate.a = clampf(phase_time / FADE, 0.0, 1.0)
			if phase_time >= FADE and not _load_next(game): stop(game)

func _apply(game: Node3D, delta: float) -> void:
	var count: int = game.rider_count
	while index + stride * 2 < frames.size() and frames[index + stride] < time: index += stride
	var next := mini(index + stride, frames.size() - stride)
	var weight := clampf(inverse_lerp(frames[index], frames[next], time), 0.0, 1.0)
	for i in range(count):
		var base := 1 + i * Highlights.FIELDS
		game.distances[i] = lerpf(frames[index + base], frames[next + base], weight)
		game.lane_offsets[i] = lerpf(frames[index + base + 1], frames[next + base + 1], weight)
		game.speeds[i] = lerpf(frames[index + base + 2], frames[next + base + 2], weight)
		game.finish_times[i] = -1.0
	game._update_visuals(delta)
	var out: Array = header.get("out", [])
	for i in range(mini(count, game.bikes.size())):
		var gone := float(out[i]) if i < out.size() else -1.0
		game.bikes[i].visible = gone < 0.0 or time < gone + ELIMINATED_VISIBLE_S
	_place_camera(game)
	_update_order(game)

func _focus(game: Node3D) -> int:
	var best := 0
	for i in range(game.rider_count):
		if focus_name != "" and String(game.rider_identities[i].get("name", "")) == focus_name: return i
		if game.distances[i] > game.distances[best]: best = i
	return best

func _place_camera(game: Node3D) -> void:
	if game.bikes.size() < game.rider_count: return
	var focus := _focus(game)
	var progress: float = game.distances[focus]
	var shot := posmod(floori(time / SHOT_SECONDS), SHOTS.size())
	var offset: Vector3 = SHOTS[shot]
	var camera_progress := progress + offset.x
	var position: Vector3 = game._at(camera_progress, offset.y)
	position.y += offset.z
	for step in range(5):
		var section := lerpf(progress, camera_progress, float(step) / 4.0)
		position.y = maxf(position.y, game._at(section, game.TRACK_OUTER_EDGE).y + 1.6)
	camera.global_position = position
	camera.look_at(game.bikes[focus].position + Vector3.UP * 1.1)
	camera.fov = [38.0, 46.0, 40.0][shot]

func _update_order(game: Node3D) -> void:
	var order: Array[int] = []
	for i in range(game.rider_count): order.append(i)
	order.sort_custom(func(a: int, b: int): return game.distances[a] > game.distances[b])
	var rows: Array = []
	for rank in range(mini(ORDER_SLOTS, order.size())):
		var i := order[rank]
		var identity: Dictionary = game.rider_identities[i]
		rows.append({"name": EuroMaxStyle.surname(String(identity.get("name", ""))), "country": String(identity.get("country", "")),
			"gap": "" if rank == 0 or roundi(game.distances[order[0]] - game.distances[i]) == 0 else "-%d m" % roundi(game.distances[order[0]] - game.distances[i])})
	hud.update_order(rows)

## Ruimt camera, overlay en uitzending op zonder het menu terug te tonen.
func cleanup(game: Node3D) -> void:
	if not active: return
	active = false
	if is_instance_valid(layer): layer.queue_free()
	if is_instance_valid(camera): camera.queue_free()
	if is_instance_valid(previous_camera): previous_camera.make_current()
	if game.race_overlay != null and "visible" in game.race_overlay: game.race_overlay.visible = overlay_was_visible
	game.highlight_riders = []

func stop(game: Node3D) -> void:
	if not active: return
	var archive := return_archive
	var action := stop_action
	cleanup(game)
	game._reset()
	if game.setup_panel == null: return
	if action.is_valid():
		action.call()
		return
	if archive.is_empty(): game.setup_panel.show_omnium_details()
	else: game.setup_panel.show_omnium_archive(archive)
