extends Node
## Owns the render hooks only while recording and polls the worker only while busy.
signal changed
signal saved(group: String)
const Encoder := preload("res://video/video_encoder.gd")
const ConfigPaths := preload("res://config_paths.gd")
const Storage := preload("res://player_storage.gd")
const LIMIT_MS := 60000
## The ride comes first. Reading an image back costs a slow computer the most, so there only part
## of the images is read; the encoder repeats the last one and the clip keeps its speed.
const MAX_SLOWDOWN := 0.15
const MIN_CAPTURE_MS := 125.0 ## At least eight fresh images per second.
const CALM_FPS := 15 ## Clips from a game that itself does not reach SLOW_FPS.
const SLOW_FPS := 25.0
const CRAWL_MS := 150.0 ## Below seven images per second the recording has to go.
const CRAWL_LIMIT_MS := 4000.0
const SETTINGS := "video_capture.cfg"
## Off until the player turns video capture on in the settings: no Record button, no shortcut.
var enabled := false
var folder := ""
var height := 720
var fps := 30
var hud := true
var sound := true
var worker: RefCounted
var thread: Thread
var group := ""
var clips := {}
var last_clip := {}
var last_dropped := 0
var last_error := ""
var status := ""
var started := -1
var next_slot := 0
var pending_slot := -1
var pending_viewport: Viewport
var source: Viewport
var target: SubViewport
var alternate_camera: Camera3D
var audio_capture: AudioEffectCapture
var sound_configured := false
var stop_requested := false
var output_fps := 30
var automatic := false
var struggling := false ## Stopped because the game could hardly keep up.
var free_ms := 0.0 ## Usual time for a frame of the game ...
var busy_ms := 0.0 ## ... and for a frame that is recorded as well.
var crawl_ms := 0.0
var skip := 0
var last_frame_usec := 0
var last_captured := false

func _ready() -> void:
	set_process(false)
	var cfg := ConfigFile.new()
	# Like the display settings these belong to the computer, not to one player: the folder,
	# the size and the frame rate depend on it. Older versions kept them per player.
	if cfg.load(settings_path()) != OK: ConfigPaths.load_user(cfg, SETTINGS)
	enabled = bool(cfg.get_value("video", "enabled", false))
	folder = str(cfg.get_value("video", "folder", default_folder()))
	height = 1080 if cfg.get_value("video", "height", 720) == 1080 else 720
	fps = 25 if cfg.get_value("video", "fps", 30) == 25 else 30
	hud = bool(cfg.get_value("video", "hud", true))
	sound = bool(cfg.get_value("video", "sound", true))

static func settings_path() -> String:
	return Storage.shared_path("config").path_join(SETTINGS)

static func default_folder() -> String:
	var movies := OS.get_system_dir(OS.SYSTEM_DIR_MOVIES)
	if movies.is_empty(): return ProjectSettings.globalize_path("user://videos")
	return movies.path_join("Velodrome")

func save_preferences() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "enabled", enabled)
	cfg.set_value("video", "folder", folder)
	cfg.set_value("video", "height", height)
	cfg.set_value("video", "fps", fps)
	cfg.set_value("video", "hud", hud)
	cfg.set_value("video", "sound", sound)
	var path := settings_path()
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error == OK: error = cfg.save(path + ".tmp")
	if error == OK: error = DirAccess.rename_absolute(path + ".tmp", path)
	return error

func busy() -> bool:
	return thread != null

func elapsed_ms() -> int:
	return clampi(Time.get_ticks_msec() - started, 0, LIMIT_MS) if started >= 0 else 0

func start(viewport: Viewport, session: String, venue: String, discipline: String) -> void:
	if busy(): return
	last_clip = {}
	last_error = ""
	last_dropped = 0
	if DisplayServer.get_name() == "headless":
		status = "VIDEO_ERROR_DISPLAY"
		changed.emit()
		return
	source = viewport
	group = session
	started = -1
	next_slot = 0
	pending_slot = -1
	stop_requested = false
	automatic = false
	struggling = false
	free_ms = 0.0
	busy_ms = 0.0
	crawl_ms = 0.0
	skip = 0
	last_frame_usec = 0
	last_captured = false
	output_fps = fps_for(fps, Engine.get_frames_per_second())
	sound_configured = sound
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "").replace(" ", "_").replace("T", "_")
	var output_size := Vector2i(1920, 1080) if height == 1080 else Vector2i(1280, 720)
	worker = Encoder.new()
	thread = Thread.new()
	var options := {"size": output_size, "fps": output_fps, "folder": folder.strip_edges(),
		"rate": int(AudioServer.get_mix_rate()) if sound else 0, "vendor": RenderingServer.get_video_adapter_vendor(),
		"name": "Velodrome_%s_%s_%s" % [stamp, venue, discipline],
		"id": Crypto.new().generate_random_bytes(8).hex_encode()}
	var error := thread.start(worker.run.bind(options), Thread.PRIORITY_LOW)
	if error != OK:
		thread = null
		worker = null
		source = null
		status = "VIDEO_ERROR_ENCODE"
		changed.emit()
		return
	_setup_target(output_size)
	RenderingServer.frame_pre_draw.connect(_before_frame)
	RenderingServer.frame_post_draw.connect(_after_frame)
	status = "VIDEO_STARTING"
	set_process(true)
	changed.emit()

func stop(timed_out: bool = false) -> void:
	if not busy() or stop_requested: return
	var count := ceili(elapsed_ms() * output_fps / 1000.0)
	_drain_audio()
	stop_requested = true
	automatic = timed_out
	worker.finish(maxi(next_slot, count) if started >= 0 else 0)
	_release_capture()
	status = "VIDEO_SLOW_STOPPED" if struggling else ("VIDEO_AUTO_STOPPED" if automatic else "VIDEO_STOPPED")
	changed.emit()

func _setup_target(output_size: Vector2i) -> void:
	target = SubViewport.new()
	target.size = output_size
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(target)
	if hud:
		target.disable_3d = true
		var copy := TextureRect.new()
		copy.texture = source.get_texture()
		copy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		copy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		target.add_child(copy)
		copy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		target.world_3d = source.find_world_3d()
		target.scaling_3d_scale = source.scaling_3d_scale
		target.msaa_3d = source.msaa_3d
		alternate_camera = Camera3D.new()
		target.add_child(alternate_camera)
		alternate_camera.make_current()

## A game that runs at 15 frames per second has nothing to show for 30.
static func fps_for(wanted: int, game_fps: float) -> int:
	return CALM_FPS if game_fps > 1.0 and game_fps < SLOW_FPS else wanted

## Learns what a recorded frame costs on this computer, in this scenery.
func _measure(frame_ms: float) -> void:
	if frame_ms <= 0.0 or frame_ms > 1000.0: return # Loading, not drawing.
	if last_captured: busy_ms = frame_ms if busy_ms <= 0.0 else lerpf(busy_ms, frame_ms, 0.15)
	else: free_ms = frame_ms if free_ms <= 0.0 else lerpf(free_ms, frame_ms, 0.15)
	crawl_ms = crawl_ms + frame_ms if frame_ms > CRAWL_MS else maxf(0.0, crawl_ms - frame_ms * 2.0)

## Frames to leave alone after a recorded one, so the game slows down by MAX_SLOWDOWN at most.
func _rest() -> int:
	if free_ms <= 0.0: return 1
	var wanted := ceili(maxf(0.0, busy_ms - free_ms) / (MAX_SLOWDOWN * free_ms))
	# The recorded frame counts as well: eight images a second is the least worth watching.
	return clampi(wanted, 0, maxi(1, floori((MIN_CAPTURE_MS - busy_ms) / free_ms)))

func _before_frame() -> void:
	if started >= 0 and elapsed_ms() >= LIMIT_MS:
		stop(true)
		return
	var now := Time.get_ticks_usec()
	if started >= 0 and last_frame_usec > 0: _measure((now - last_frame_usec) / 1000.0)
	last_frame_usec = now
	last_captured = false
	if crawl_ms >= CRAWL_LIMIT_MS:
		struggling = true
		stop()
		return
	if not worker.ready_for_frame(): return
	var slot := int(elapsed_ms() * output_fps / 1000.0)
	if slot < next_slot: return
	if skip > 0:
		skip -= 1
		return
	if alternate_camera != null:
		var camera := source.get_camera_3d()
		if camera == null: return
		alternate_camera.global_transform = camera.get_global_transform_interpolated()
		alternate_camera.projection = camera.projection
		alternate_camera.fov = camera.fov
		alternate_camera.size = camera.size
		alternate_camera.frustum_offset = camera.frustum_offset
		alternate_camera.h_offset = camera.h_offset
		alternate_camera.v_offset = camera.v_offset
		alternate_camera.near = camera.near
		alternate_camera.far = camera.far
		alternate_camera.keep_aspect = camera.keep_aspect
		alternate_camera.cull_mask = camera.cull_mask
		alternate_camera.environment = camera.environment
		alternate_camera.attributes = camera.attributes
	pending_slot = slot
	pending_viewport = source if alternate_camera == null and source.get_texture().get_size() == Vector2(target.size) else target
	if pending_viewport == target: target.render_target_update_mode = SubViewport.UPDATE_ONCE

func _after_frame() -> void:
	if pending_slot < 0: return
	var slot := pending_slot
	pending_slot = -1
	var image := pending_viewport.get_texture().get_image()
	if image == null or image.is_empty(): return
	if started < 0:
		started = Time.get_ticks_msec()
		if sound_configured:
			audio_capture = AudioEffectCapture.new()
			audio_capture.buffer_length = 1.0
			AudioServer.add_bus_effect(0, audio_capture)
		status = ""
		changed.emit()
	worker.submit(image, slot)
	next_slot = slot + 1
	last_captured = true
	skip = _rest()

func _drain_audio() -> void:
	if audio_capture == null: return
	var frames := audio_capture.get_frames_available()
	if frames > 0: worker.submit_audio(audio_capture.get_buffer(frames).to_byte_array())

func _release_capture() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_before_frame):
		RenderingServer.frame_pre_draw.disconnect(_before_frame)
	if RenderingServer.frame_post_draw.is_connected(_after_frame):
		RenderingServer.frame_post_draw.disconnect(_after_frame)
	if target != null:
		target.render_target_update_mode = SubViewport.UPDATE_DISABLED
		target.queue_free()
		target = null
	source = null
	pending_viewport = null
	alternate_camera = null
	if audio_capture != null:
		for index in AudioServer.get_bus_effect_count(0):
			if AudioServer.get_bus_effect(0, index) == audio_capture:
				AudioServer.remove_bus_effect(0, index)
				break
		audio_capture = null

func _process(_delta: float) -> void:
	if not stop_requested:
		if started >= 0 and elapsed_ms() >= LIMIT_MS: stop(true)
		else: _drain_audio()
	if not thread.is_alive(): _collect()

func _collect() -> void:
	var result: Dictionary = thread.wait_to_finish()
	thread = null
	worker = null
	_release_capture()
	set_process(false)
	last_error = result.get("error", "")
	if result.has("path"):
		last_clip = result
		last_dropped = result.dropped
		if not clips.has(group): clips[group] = []
		clips[group].append(result)
		status = "VIDEO_AUDIO_WARNING" if result.audio_warning else ("VIDEO_SLOW_SAVED" if struggling else ("VIDEO_AUTO_SAVED" if automatic else "VIDEO_SAVED"))
		saved.emit(group)
	else:
		status = last_error
		if last_error == "VIDEO_ERROR_ENCODER" and OS.has_feature("editor"):
			status = "VIDEO_ERROR_ENCODER_EDITOR"
	changed.emit()

func _exit_tree() -> void:
	if not busy(): return
	stop()
	# Normal close awaits asynchronously; direct SceneTree teardown still joins.
	_collect()
