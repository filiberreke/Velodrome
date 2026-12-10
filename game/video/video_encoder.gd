extends RefCounted
## Worker owns FFmpeg, socket, temporary files and all frame conversions.
## Main thread only uses the mailbox methods. Never hold the lock during IO.
const CAPACITY := 2
const MAX_AUDIO_BYTES := 512 * 1024
const IO_TIMEOUT_MS := 8000
const HARDWARE_PROBE_TIMEOUT_MS := 2500
const SOFTWARE_PROBE_TIMEOUT_MS := 10000
var lock := Mutex.new()
var wake := Semaphore.new()
var frames: Array = []
var audio := PackedByteArray()
var final_count := -1
var finish_deadline := 0
var available := false
var readback_count := 0
var pid := -1
var process_pipes: Dictionary
var server: TCPServer
var peer: StreamPeerTCP
var stage := ""
var options: Dictionary
var size: Vector2i
var fps: int
var wav: FileAccess
var audio_bytes := 0

func ready_for_frame() -> bool:
	lock.lock()
	var result := available and frames.size() < CAPACITY and final_count == -1
	lock.unlock()
	return result

func submit(image: Image, slot: int) -> void:
	lock.lock()
	if available and final_count == -1 and frames.size() < CAPACITY:
		frames.append([image, slot])
		readback_count += 1
		wake.post()
	lock.unlock()

func submit_audio(samples: PackedByteArray) -> void:
	lock.lock()
	if available and final_count == -1 and audio.size() + samples.size() <= MAX_AUDIO_BYTES:
		audio.append_array(samples)
	lock.unlock()

func finish(count: int) -> void:
	lock.lock()
	final_count = count
	finish_deadline = Time.get_ticks_msec() + 15000
	wake.post()
	lock.unlock()

static func executable() -> String:
	var platform := OS.get_name()
	var name := "ffmpeg.exe" if platform == "Windows" else "ffmpeg"
	var directory := OS.get_executable_path().get_base_dir()
	var directories := PackedStringArray()
	var editor := OS.has_feature("editor")
	if editor:
		directories.append(ProjectSettings.globalize_path("res://../tools/ffmpeg").simplify_path())
	directories.append(directory.path_join("video"))
	directories.append(directory.path_join("../Resources/video"))
	var delimiter := ";" if platform == "Windows" else ":"
	directories.append_array(OS.get_environment("PATH").split(delimiter, false))
	if editor and platform == "macOS":
		# Godot launched from Finder may not inherit the shell's Homebrew PATH.
		directories.append_array(PackedStringArray(["/opt/homebrew/bin", "/usr/local/bin"]))
	for folder in directories:
		var candidate := folder.strip_edges().trim_prefix('"').trim_suffix('"').path_join(name)
		if candidate.is_absolute_path() and FileAccess.file_exists(candidate):
			return candidate.simplify_path()
	return ""

func run(config: Dictionary) -> Dictionary:
	options = config
	size = options.size
	fps = options.fps
	var result := _run()
	if is_instance_valid(peer): peer.disconnect_from_host()
	if is_instance_valid(server): server.stop()
	_terminate()
	if wav != null:
		wav.close()
		wav = null
	if not stage.is_empty():
		for file in DirAccess.get_files_at(stage):
			DirAccess.remove_absolute(stage.path_join(file))
		DirAccess.remove_absolute(stage)
	return result

func _run() -> Dictionary:
	var ffmpeg := executable()
	if ffmpeg.is_empty(): return {"error": "VIDEO_ERROR_ENCODER"}
	var folder: String = options.folder
	if not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return {"error": "VIDEO_ERROR_FOLDER"}
	var directory := DirAccess.open(folder)
	if directory == null: return {"error": "VIDEO_ERROR_FOLDER"}
	if _low_space(directory): return {"error": "VIDEO_ERROR_SPACE"}
	var temporary := folder.path_join(".velodrome-" + options.id)
	if DirAccess.make_dir_absolute(temporary) != OK: return {"error": "VIDEO_ERROR_FOLDER"}
	stage = temporary
	var silent := stage.path_join("video.mp4")
	var encoder := _choose_encoder(ffmpeg)
	if _stopped_before_start(): return {"error": "VIDEO_ERROR_EMPTY"}
	if encoder.is_empty(): return {"error": "VIDEO_ERROR_CODEC"}

	server = TCPServer.new()
	var ports := RandomNumberGenerator.new()
	ports.randomize()
	var port := 0
	# TCPServer has no API to return the OS-assigned port after listen(0).
	for attempt in 16:
		port = ports.randi_range(20000, 59999)
		if server.listen(port, "127.0.0.1") == OK: break
	if not server.is_listening(): return {"error": "VIDEO_ERROR_ENCODE"}
	var args := _base_args()
	args.append_array(["-f", "rawvideo", "-pixel_format", "rgba", "-video_size", "%dx%d" % [size.x, size.y],
		"-framerate", str(fps), "-i", "tcp://127.0.0.1:%d?timeout=8000000" % port])
	args.append_array(_codec_args(encoder))
	args.append_array(["-an", "-movflags", "+faststart", silent])
	_start_process(ffmpeg, args)
	var until := Time.get_ticks_msec() + IO_TIMEOUT_MS
	while pid > 0 and OS.is_process_running(pid) and not server.is_connection_available():
		if Time.get_ticks_msec() >= until: return {"error": "VIDEO_ERROR_ENCODE"}
		OS.delay_msec(4)
	peer = server.take_connection()
	server.stop()
	if peer == null: return {"error": "VIDEO_ERROR_ENCODE"}
	if options.rate > 0: _open_audio()
	lock.lock()
	available = true
	lock.unlock()

	var written := 0
	var last := PackedByteArray()
	while true:
		wake.wait()
		lock.lock()
		var frame: Array = frames.pop_front() if not frames.is_empty() else []
		var samples := audio
		audio = PackedByteArray()
		var count := final_count
		lock.unlock()
		if wav != null and not samples.is_empty():
			wav.store_buffer(samples)
			audio_bytes += samples.size()
		if not frame.is_empty():
			var image: Image = frame[0]
			image.convert(Image.FORMAT_RGBA8)
			var pixels := image.get_data()
			var slot: int = frame[1]
			if last.is_empty(): last = pixels
			while written < slot:
				if not _send(last): return _encoding_error(directory)
				written += 1
			if not _send(pixels): return _encoding_error(directory)
			written += 1
			last = pixels
			continue
		if count < 0: continue
		if last.is_empty(): return {"error": "VIDEO_ERROR_EMPTY"}
		while written < count:
			if not _send(last): return _encoding_error(directory)
			written += 1
		break
	peer.disconnect_from_host()
	if not _wait_for_exit(IO_TIMEOUT_MS, "%s finalization" % encoder) or not FileAccess.file_exists(silent):
		return _encoding_error(directory)
	var output := silent
	if wav != null:
		_close_audio()
		if audio_bytes > 0:
			var mixed := stage.path_join("mixed.mp4")
			var mix := _base_args()
			mix.append_array(["-i", silent, "-i", stage.path_join("audio.wav"), "-map", "0:v:0", "-map", "1:a:0",
				"-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-af", "apad", "-t",
				"%.6f" % (float(written) / fps), "-movflags", "+faststart", mixed])
			_start_process(ffmpeg, mix)
			if _wait_for_exit(IO_TIMEOUT_MS, "AAC mux") and FileAccess.file_exists(mixed):
				output = mixed
			else:
				_terminate()
	var path: String = folder.path_join(options.name + "_" + options.id + ".mp4")
	if FileAccess.file_exists(path) or DirAccess.rename_absolute(output, path) != OK:
		return _encoding_error(directory)
	return {"path": path, "duration": float(written) / fps, "dropped": maxi(0, written - readback_count),
		"encoder": encoder, "audio": output != silent, "audio_warning": options.rate > 0 and output == silent}

func _stopped_before_start() -> bool:
	lock.lock()
	var stopped := final_count >= 0
	lock.unlock()
	return stopped

func _low_space(directory: DirAccess) -> bool:
	var bytes := directory.get_space_left()
	return bytes < 128 * 1024 * 1024

func _encoding_error(directory: DirAccess) -> Dictionary:
	return {"error": "VIDEO_ERROR_SPACE" if _low_space(directory) else "VIDEO_ERROR_ENCODE"}

func _base_args() -> PackedStringArray:
	return ["-hide_banner", "-loglevel", "error", "-nostdin", "-y", "-filter_threads", "1"]

func _codec_args(encoder: String) -> PackedStringArray:
	var args := PackedStringArray()
	if encoder == "h264_vaapi":
		args.append_array(["-vf", "format=nv12,hwupload", "-vaapi_device", "/dev/dri/renderD128"])
	else:
		args.append_array(["-pix_fmt", "yuv420p"])
	args.append_array(["-c:v", encoder, "-threads", "2"])
	if encoder == "h264_mf": args.append_array(["-hw_encoding", "1"])
	if encoder == "libx264":
		args.append_array(["-preset", "ultrafast", "-crf", "23"])
	else:
		args.append_array(["-b:v", "10M" if size.y == 1080 else "6M"])
	return args

func _encoder_candidates() -> Array[String]:
	var candidates: Array[String] = []
	var vendor: String = options.vendor.to_lower()
	if OS.get_name() == "macOS":
		candidates.append("h264_videotoolbox")
	elif OS.get_name() == "Windows":
		if "nvidia" in vendor: candidates.append("h264_nvenc")
		if "intel" in vendor: candidates.append("h264_qsv")
		if "amd" in vendor or "ati" in vendor: candidates.append("h264_amf")
		candidates.append("h264_mf")
	elif OS.get_name() == "Linux":
		if "nvidia" in vendor: candidates.append("h264_nvenc")
		if DirAccess.dir_exists_absolute("/dev/dri") and DirAccess.get_files_at("/dev/dri").has("renderD128"): candidates.append("h264_vaapi")
	candidates.append("libx264")
	return candidates

func _choose_encoder(ffmpeg: String) -> String:
	var sample := stage.path_join("encoder-probe.mp4")
	for encoder in _encoder_candidates():
		if _stopped_before_start(): break
		var args := _base_args()
		args.append_array(["-f", "lavfi", "-i", "color=c=black:s=%dx%d:r=%d,format=rgba" % [size.x, size.y, fps],
			"-frames:v", "1"])
		args.append_array(_codec_args(encoder))
		args.append_array(["-an", sample])
		var timeout := SOFTWARE_PROBE_TIMEOUT_MS if encoder == "libx264" else HARDWARE_PROBE_TIMEOUT_MS
		_start_process(ffmpeg, args)
		var encoded := _wait_for_exit(timeout, "%s probe" % encoder)
		_terminate()
		if FileAccess.file_exists(sample):
			DirAccess.remove_absolute(sample)
			if encoded: return encoder
	return ""

func _send(bytes: PackedByteArray) -> bool:
	# Bounded chunks avoid copying the entire frame on partial socket writes.
	var until := Time.get_ticks_msec() + IO_TIMEOUT_MS
	var position := 0
	while position < bytes.size():
		var end := mini(position + 65536, bytes.size())
		var result := peer.put_partial_data(bytes.slice(position, end))
		if result[0] != OK: return false
		if result[1] > 0:
			position += int(result[1])
		else:
			lock.lock()
			var deadline := finish_deadline
			lock.unlock()
			var now := Time.get_ticks_msec()
			if now >= until or (deadline > 0 and now >= deadline) or not OS.is_process_running(pid): return false
			OS.delay_msec(2)
	return true

func _start_process(ffmpeg: String, args: PackedStringArray) -> void:
	# GUI exports on Windows have no console. Supply the child with standard
	# handles and retain its error output for the Godot log.
	process_pipes = OS.execute_with_pipe(ffmpeg, args, false)
	pid = int(process_pipes.get("pid", -1))

func _wait_for_exit(timeout_ms: int, step: String) -> bool:
	if pid <= 0:
		push_warning("Video capture: FFmpeg could not start (%s)." % step)
		return false
	var until := Time.get_ticks_msec() + timeout_ms
	while OS.is_process_running(pid):
		if Time.get_ticks_msec() >= until:
			push_warning("Video capture: FFmpeg timed out after %d ms (%s)." % [timeout_ms, step])
			return false
		OS.delay_msec(5)
	var code := OS.get_process_exit_code(pid)
	if code != 0:
		var stderr: FileAccess = process_pipes.get("stderr")
		var detail := stderr.get_buffer(4096).get_string_from_utf8().strip_edges() if stderr != null else ""
		push_warning("Video capture: FFmpeg exit %d (%s). %s" % [code, step, detail])
	pid = -1
	process_pipes.clear()
	return code == 0

func _terminate() -> void:
	if pid > 0 and OS.is_process_running(pid): OS.kill(pid)
	pid = -1
	process_pipes.clear()

func _open_audio() -> void:
	wav = FileAccess.open(stage.path_join("audio.wav"), FileAccess.WRITE)
	if wav != null:
		var header := PackedByteArray()
		header.resize(44)
		wav.store_buffer(header)

func _close_audio() -> void:
	wav.seek(0)
	wav.store_buffer("RIFF".to_ascii_buffer())
	wav.store_32(audio_bytes + 36)
	wav.store_buffer("WAVEfmt ".to_ascii_buffer())
	wav.store_32(16)
	wav.store_16(3) # IEEE float, stereo.
	wav.store_16(2)
	wav.store_32(options.rate)
	wav.store_32(options.rate * 8)
	wav.store_16(8)
	wav.store_16(32)
	wav.store_buffer("data".to_ascii_buffer())
	wav.store_32(audio_bytes)
	wav.close()
	wav = null
