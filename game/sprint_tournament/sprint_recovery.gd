extends CanvasLayer

const Style := preload("res://menu_theme.gd")
const RollerRoom := preload("res://sprint_tournament/sprint_roller_room.gd")
const BroadcastCamera := preload("res://sprint_tournament/sprint_broadcast_camera.gd")
const Overview := preload("res://sprint_tournament/sprint_overview.gd")
const CAPTURE_SIZE := Vector2i(1280, 720)
const TV_SIZE := Vector2i(960, 540)
const FRAME_INTERVAL := 1.0 / 30.0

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
var broadcast_camera: BroadcastCamera
var overview: AcceptDialog
var capture_in_progress := false
var capture_key := ""
var screen_box := Rect2(0.26, 0.06, 0.48, 0.48)
var pov := false
var shown := false
var live := false
var render_credit := 0.0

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
	tv.add_child(bezel)
	bezel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	feed = TextureRect.new()
	feed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	feed.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tv.add_child(feed)
	feed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tv_status = Label.new()
	tv_status.add_theme_stylebox_override("normal", Style.panel(Color("122c50"), Color("547f9d"), 10, 4))
	tv_status.add_theme_color_override("font_color", Color.WHITE)
	tv_status.position = Vector2(12, 12)
	tv.add_child(tv_status)
	tv_results = Label.new()
	tv.add_child(tv_results)
	tv_results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tv_results.offset_left = 22
	tv_results.offset_right = -22
	tv_results.offset_top = 54
	tv_results.offset_bottom = -18
	tv_results.add_theme_color_override("font_color", Color("e1edf6"))
	tv_results.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv_results.clip_text = true
	tv_results.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.panel(Style.PAPER, Style.LINE, 14))
	root.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_left = 20
	bar.offset_right = -20
	bar.offset_top = -18
	bar.offset_bottom = -18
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
	var actions := HFlowContainer.new()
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
	_close_overview()
	end_broadcast()
	game.get_viewport().disable_3d = false

func _layout() -> void:
	if not is_instance_valid(root):
		return
	var ratio := minf(root.size.x / CAPTURE_SIZE.x, root.size.y / CAPTURE_SIZE.y)
	picture.size = Vector2(CAPTURE_SIZE) * ratio
	picture.position = (root.size - picture.size) * 0.5
	picture.visible = not pov
	var rect := Rect2(Vector2.ZERO, root.size) if pov else Rect2(picture.position + picture.size * screen_box.position, picture.size * screen_box.size)
	tv.position = rect.position
	tv.size = rect.size
	_resize_broadcast()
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
		viewport.world_3d = owner_game.get_world_3d()
		viewport.msaa_3d = owner_game.get_viewport().msaa_3d
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(viewport)
		broadcast_camera = BroadcastCamera.new()
		viewport.add_child(broadcast_camera)
	live = true
	render_credit = FRAME_INTERVAL
	_resize_broadcast()
	feed.texture = viewport.get_texture()

func _resize_broadcast() -> void:
	if not is_instance_valid(viewport):
		return
	var fullscreen_width := clampi(game.get_window().size.x, 1280, 1920)
	var width := fullscreen_width - posmod(fullscreen_width, 16)
	var quality := Vector2i(width, width * 9 / 16) if pov else TV_SIZE
	if viewport.size != quality:
		viewport.size = quality
		if live: viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func end_broadcast() -> void:
	live = false
	if is_instance_valid(viewport): viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if is_instance_valid(feed): feed.texture = null

func update_camera(owner_game: Node3D, seconds: float, delta: float) -> void:
	if not live or owner_game.bikes.size() < 2: return
	render_credit += delta
	if render_credit + 0.000001 < FRAME_INTERVAL: return
	render_credit = fposmod(render_credit + 0.000001, FRAME_INTERVAL)
	broadcast_camera.follow_race(owner_game, seconds, not controller.playback.is_empty())
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

func _build_picture() -> void:
	if DisplayServer.get_name() == "headless" or capture_in_progress or not shown:
		return
	var tournament: Dictionary = controller.manager.state.active
	if tournament.is_empty(): return
	var snapshot: Dictionary = tournament.entrants[tournament.player]
	var msaa: Viewport.MSAA = game.get_viewport().msaa_3d
	var key := "%s/%s/%s" % [game.venue.id, msaa, JSON.stringify([snapshot.jersey, snapshot.morphs])]
	if key == capture_key: return
	capture_in_progress = true
	var still := SubViewport.new()
	still.size = CAPTURE_SIZE
	still.own_world_3d = true
	still.msaa_3d = msaa
	still.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(still)
	var room := RollerRoom.new()
	still.add_child(room)
	room.build(game.venue.id, snapshot)
	still.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := still.get_texture().get_image()
	var projected := room.screen_rect(Vector2(still.size))
	if is_instance_valid(picture) and image != null and not image.is_empty():
		picture.texture = ImageTexture.create_from_image(image)
		if projected.has_area() and Rect2(Vector2.ZERO, Vector2.ONE).encloses(projected):
			screen_box = projected
	capture_key = key
	still.queue_free()
	capture_in_progress = false
	_layout()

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
	status.visible = not status.text.is_empty()
	table_button.visible = not event.qualification.is_empty()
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

func is_overview_open() -> bool:
	return is_instance_valid(overview) and overview.visible

func show_qualification_results() -> void:
	_show_table(true)

func _show_table(after_qualification: bool = false) -> void:
	if is_overview_open(): return
	overview = Overview.new()
	overview.build(controller.manager.state.active, root.size, after_qualification)
	root.add_child(overview)
	overview.confirmed.connect(_close_overview)
	overview.canceled.connect(_close_overview)
	overview.close_requested.connect(_close_overview)
	overview.popup_centered()

func _close_overview() -> void:
	if not is_instance_valid(overview): return
	overview.hide()
	overview.queue_free()
	overview = null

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
