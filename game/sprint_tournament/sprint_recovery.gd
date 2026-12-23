extends CanvasLayer

const Style := preload("res://menu_theme.gd")
const VenueBuild := preload("res://venues/gent/gent_build.gd")
const CAPTURE_SIZE := Vector2i(1280, 720)
const TV_SIZE := Vector2i(768, 432)

var game: Node3D
var controller
var root: Control
var picture: TextureRect
var tv: Control
var feed: TextureRect
var status: Label
var heading: Label
var sensor: Label
var schedule: Label
var tv_status: Label
var tv_results: Label
var watch_button: Button
var start_button: Button
var skip_button: Button
var end_button: Button
var table_button: Button
var viewport: SubViewport
var broadcast_camera: Camera3D
var capture_in_progress := false
var capture_key := ""
var screen_box := Rect2(0.20, 0.06, 0.60, 0.60)
var pov := false
var shown := false
var live := false
var render_due := 0.0

func setup(owner_game: Node3D, owner_controller) -> void:
	game = owner_game
	controller = owner_controller
	layer = 12
	root = Control.new()
	root.theme = Style.create()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var matte := ColorRect.new()
	matte.color = Color("101829")
	matte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(matte)
	picture = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	root.add_child(picture)
	tv = Control.new()
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tv)
	var bezel := ColorRect.new()
	bezel.color = Color("071421")
	bezel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tv.add_child(bezel)
	feed = TextureRect.new()
	feed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	feed.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	feed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tv.add_child(feed)
	tv_status = Label.new()
	tv_status.add_theme_stylebox_override("normal", Style.panel(Color("122c50"), Color("547f9d"), 10, 4))
	tv_status.add_theme_color_override("font_color", Color.WHITE)
	tv_status.position = Vector2(12, 12)
	tv.add_child(tv_status)
	tv_results = Label.new()
	tv_results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tv_results.offset_left = 22
	tv_results.offset_right = -22
	tv_results.offset_top = 54
	tv_results.offset_bottom = -18
	tv_results.add_theme_color_override("font_color", Color("e1edf6"))
	tv_results.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv_results.clip_text = true
	tv_results.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tv.add_child(tv_results)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.panel(Style.PAPER, Style.LINE, 14))
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_left = 20
	bar.offset_right = -20
	bar.offset_top = -184
	bar.offset_bottom = -18
	root.add_child(bar)
	var content := VBoxContainer.new()
	bar.add_child(content)
	var top := HBoxContainer.new()
	content.add_child(top)
	heading = Label.new()
	heading.add_theme_font_size_override("font_size", 25)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	sensor = Label.new()
	top.add_child(sensor)
	schedule = Label.new()
	content.add_child(schedule)
	status = Label.new()
	status.add_theme_color_override("font_color", Style.MUTED)
	content.add_child(status)
	var actions := HBoxContainer.new()
	content.add_child(actions)
	start_button = _button(actions, "SPRINT_START_NEXT", func(): controller.request_start(game))
	watch_button = _button(actions, "SPRINT_WATCH", func(): controller.watch(game))
	skip_button = _button(actions, "SPRINT_SKIP", func(): controller.request_skip(game))
	_button(actions, "SPRINT_CAMERA", switch_camera)
	table_button = _button(actions, "SPRINT_OVERVIEW", _show_table)
	end_button = _button(actions, "SPRINT_SAVE_EXIT", _exit_stage)
	root.resized.connect(_layout)
	hide_stage()

func _button(parent: Node, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func show_stage() -> void:
	shown = true
	root.show()
	end_broadcast()
	game.get_viewport().disable_3d = true
	_build_picture()
	_layout()

func hide_stage() -> void:
	shown = false
	root.hide()
	end_broadcast()
	game.get_viewport().disable_3d = false

func _layout() -> void:
	if not is_instance_valid(root):
		return
	var ratio := minf(root.size.x / CAPTURE_SIZE.x, root.size.y / CAPTURE_SIZE.y)
	picture.size = Vector2(CAPTURE_SIZE) * ratio
	picture.position = (root.size - picture.size) * 0.5
	picture.visible = not pov
	tv.position = Vector2.ZERO if pov else picture.position + picture.size * screen_box.position
	tv.size = root.size if pov else picture.size * screen_box.size
	if shown:
		_build_picture()

func switch_camera() -> void:
	pov = not pov
	_layout()

func broadcast(owner_game: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if viewport == null:
		viewport = SubViewport.new()
		viewport.size = TV_SIZE
		viewport.world_3d = owner_game.get_world_3d()
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(viewport)
		broadcast_camera = Camera3D.new()
		viewport.add_child(broadcast_camera)
		broadcast_camera.make_current()
		broadcast_camera.set_cull_mask_value(2, false)
	live = true
	feed.texture = viewport.get_texture()
	render_due = 0.0

func end_broadcast() -> void:
	live = false
	if is_instance_valid(viewport): viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if is_instance_valid(feed): feed.texture = null

func update_camera(owner_game: Node3D, seconds: float) -> void:
	if not live or seconds < render_due or owner_game.bikes.size() < 2:
		return
	render_due = seconds + 0.039
	var a: Vector3 = owner_game.bikes[0].position
	var b: Vector3 = owner_game.bikes[1].position
	var focus := (a + b) * 0.5 if a.distance_to(b) < 14.0 else (a if owner_game.distances[0] > owner_game.distances[1] else b)
	var progress: float = maxf(owner_game.distances[0], owner_game.distances[1])
	var direction: Vector3 = (owner_game._at(progress + 1.0, owner_game.LANES[0]) - owner_game._at(progress, owner_game.LANES[0])).normalized()
	var side := Vector3.UP.cross(direction).normalized()
	var shot := posmod(floori(seconds / 7.0) + (1 if not controller.playback.is_empty() else 0), 3)
	var offsets := [side * 12.0 + direction * 11.0 + Vector3.UP * 5.2,
		-side * 15.0 + direction * 7.0 + Vector3.UP * 7.0,
		-side * 9.0 - direction * 12.0 + Vector3.UP * 4.5]
	broadcast_camera.global_position = focus + offsets[shot]
	broadcast_camera.look_at(focus + Vector3.UP * 1.1)
	broadcast_camera.fov = [43.0, 46.0, 42.0][shot]
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _build_picture() -> void:
	if DisplayServer.get_name() == "headless" or capture_in_progress or not shown:
		return
	var tournament: Dictionary = controller.manager.state.active
	if tournament.is_empty(): return
	var snapshot: Dictionary = tournament.entrants[tournament.player]
	var key := "%s/%s/%s/%s" % [game.venue.id, root.size, game.get_viewport().msaa_3d, JSON.stringify([snapshot.jersey, snapshot.morphs])]
	if key == capture_key: return
	capture_in_progress = true
	var still := SubViewport.new()
	still.size = CAPTURE_SIZE
	still.world_3d = game.get_world_3d()
	still.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(still)
	var equipment := Node3D.new()
	still.add_child(equipment)
	var anchor := _roller_anchor()
	equipment.global_transform = anchor
	var avatar := preload("res://rider_visual.gd").new()
	avatar.set_meta("jersey_config", snapshot.jersey)
	avatar.set_meta("body_shapes", snapshot.morphs)
	avatar.set_meta("category", snapshot.category)
	avatar.position.y = 0.12
	equipment.add_child(avatar)
	var kit := VenueBuild.new()
	kit.box("RollerBase", Vector3(0, 0.07, 0), Vector3(0.9, 0.10, 1.95), kit.mat("263845"), equipment)
	for z in [-0.62, -0.37, 0.64]:
		kit.box("Roller", Vector3(0, 0.13, z), Vector3(0.76, 0.12, 0.13), kit.mat("798c95"), equipment)
	var tv_center := Vector3(0, 2.19, 3.2)
	var screen_width := 2.65
	var screen_height := screen_width * 9.0 / 16.0
	kit.box("Euromax", tv_center, Vector3(screen_width + 0.13, screen_height + 0.13, 0.10), kit.mat("152332"), equipment)
	kit.box("TVStand", Vector3(0, 1.12, 3.20), Vector3(0.1, 2.22, 0.10), kit.mat("152332"), equipment)
	kit.free()
	var cam := Camera3D.new()
	still.add_child(cam)
	cam.fov = 43.0
	cam.global_position = equipment.to_global(Vector3(0, 1.75, -1.60))
	cam.look_at(equipment.to_global(Vector3(0, 1.93, 3.0)))
	cam.set_cull_mask_value(2, false)
	cam.make_current()
	var top_left := tv_center + Vector3(screen_width * 0.5, screen_height * 0.5, -0.055)
	var bottom_right := tv_center + Vector3(-screen_width * 0.5, -screen_height * 0.5, -0.055)
	var first := cam.unproject_position(equipment.to_global(top_left)) / Vector2(CAPTURE_SIZE)
	var last := cam.unproject_position(equipment.to_global(bottom_right)) / Vector2(CAPTURE_SIZE)
	still.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := still.get_texture().get_image()
	if is_instance_valid(picture) and image != null and not image.is_empty():
		picture.texture = ImageTexture.create_from_image(image)
		screen_box = Rect2(first, last - first).abs()
		capture_key = key
	still.queue_free()
	capture_in_progress = false
	_layout()

func _roller_anchor() -> Transform3D:
	if game.venue.id == "gent":
		return Transform3D(Basis.IDENTITY, Vector3(-6.15, 0.0, 2.6))
	if game.venue.id == "roubaix" and is_instance_valid(game.arena.infield):
		var infield: Node3D = game.arena.infield
		return Transform3D(infield.global_basis, infield.to_global(Vector3(0.0, 0.0, 9.0)))
	var box := game.find_child("RiderBox", true, false) as Node3D
	if box != null:
		return Transform3D(box.global_basis, box.to_global(Vector3(0, 0, 2.6)))
	return Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(preload("res://infield_layout.gd").BOX_X - 3.3, 0, -7.7))

func refresh() -> void:
	if not shown or controller.manager.state.active.is_empty(): return
	var event: Dictionary = controller.manager.state.active
	var next: Dictionary = controller.manager.next_heat()
	var cooldown: bool = event.phase == "cooldown"
	heading.text = tr("SPRINT_COOLDOWN") if cooldown else tr("SPRINT_RECOVERY")
	var bpm := "—" if game.trainer_heart_rate_bpm == null else str(roundi(game.trainer_heart_rate_bpm))
	sensor.text = "%.0f W    %s rpm    %s bpm" % [game.watts, str(roundi(game.cadence)) if game.cadence >= 0.0 and game.connected else "—", bpm]
	var watched: float = controller.watched_seconds if controller.state == "ai" else 0.0
	var countdown := ceili(maxf(0.0, float(event.recovery) - controller.recovery_buffer - watched))
	var timer := "%d:%02d" % [countdown / 60, countdown % 60]
	schedule.text = tr("SPRINT_RECOMMENDED_RECOVERY") % timer if not cooldown else tr("SPRINT_FINAL_RANK") % (event.standings.find(event.player) + 1)
	if not next.is_empty():
		var own: Dictionary = event.duels[next.duel]
		var names: Array = next.riders.map(func(id: String) -> String: return event.entrants[id].name)
		schedule.text += "   ·   %s   ·   %s %d   ·   %s  %d–%d  %s" % [
			tr("SPRINT_ROUND_" + String(next.round).to_upper()), tr("SPRINT_HEAT"), next.number, names[0], own.score[0], own.score[1], names[1]]
	var error := String(controller.failure)
	status.text = tr(error) if not error.is_empty() else (tr("SPRINT_PREPARING_QUALIFICATION") if controller.state == "preparing" else (tr("SPRINT_FINISHING_AI") if controller.state == "ai" and controller.skip else ""))
	var has_replay: bool = not controller.playback.is_empty()
	tv_status.text = "EUROMAX   /   " + tr("SPRINT_REPLAY" if has_replay else "SPRINT_LIVE" if live else "SPRINT_OVERVIEW")
	if live and has_replay:
		var clip: Dictionary = controller.playback
		if not String(clip.get("round", "")).is_empty():
			tv_status.text += "\n%s  ·  %s %d\n%s  /  %s" % [tr("SPRINT_ROUND_" + String(clip.round).to_upper()),
				tr("SPRINT_HEAT"), int(clip.heat), _rider_caption(clip.riders[0]), _rider_caption(clip.riders[1])]
	if live and not has_replay and not controller.heat.is_empty():
		var duel: Dictionary = event.duels[controller.heat.duel]
		tv_status.text += "\n%s  ·  %s %d\n%s  %d–%d  %s" % [tr("SPRINT_ROUND_" + String(duel.round).to_upper()),
			tr("SPRINT_HEAT"), controller.heat.number, _rider_caption(event.entrants[controller.heat.riders[0]]), duel.score[0], duel.score[1], _rider_caption(event.entrants[controller.heat.riders[1]])]
	tv_results.visible = not live
	if not live:
		var lines := PackedStringArray()
		if cooldown:
			for i in mini(3, event.standings.size()):
				lines.append("%s   %s" % [tr(["SPRINT_MEDAL_GOLD", "SPRINT_MEDAL_SILVER", "SPRINT_MEDAL_BRONZE"][i]), _rider_caption(event.entrants[event.standings[i]])])
		elif not next.is_empty():
			var next_duel: Dictionary = event.duels[next.duel]
			lines.append(tr("SPRINT_ROUND_" + String(next.round).to_upper()))
			lines.append("%s   %d–%d   %s" % [_rider_caption(event.entrants[next.riders[0]]),
				next_duel.score[0], next_duel.score[1], _rider_caption(event.entrants[next.riders[1]])])
		tv_results.text = "\n".join(lines)
	start_button.visible = not cooldown and (event.phase == "knockout" or not error.is_empty())
	start_button.text = "SPRINT_RETRY" if not error.is_empty() else ("SPRINT_FINISH_REMAINING" if controller.player_eliminated() else "SPRINT_START_NEXT")
	start_button.disabled = controller.start_requested and error.is_empty()
	watch_button.visible = controller.state == "recovery" and not next.is_empty() and not next.own
	skip_button.visible = controller.state == "ai" and not controller.skip or watch_button.visible or has_replay or not controller.replay_queue.is_empty()
	end_button.text = "SPRINT_END_COOLDOWN" if cooldown else "SPRINT_SAVE_EXIT"

func _rider_caption(rider: Dictionary) -> String:
	var codes: Dictionary = preload("res://rennersboxen/race_countries.gd").CODES
	var country: Variant = codes.find_key(rider.country)
	return String(rider.name) if country == null else "%s · %s" % [rider.name, country]

func _show_table() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = tr("SPRINT_OVERVIEW")
	dialog.theme = root.theme
	root.add_child(dialog)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(665, 420)
	dialog.add_child(scroll)
	var list := VBoxContainer.new()
	scroll.add_child(list)
	preload("res://sprint_tournament/sprint_table.gd").fill(list, controller.manager.state.active)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

func _exit_stage() -> void:
	var archive: bool = controller.manager.state.active.phase == "cooldown"
	if controller.state == "ai":
		var dialog := ConfirmationDialog.new()
		dialog.dialog_text = tr("SPRINT_LEAVE_LIVE")
		root.add_child(dialog)
		dialog.confirmed.connect(func(): controller.leave(game, archive); dialog.queue_free())
		dialog.canceled.connect(dialog.queue_free)
		dialog.popup_centered()
	else:
		controller.leave(game, archive)
