extends SceneTree
## Drive the production encoder worker on build machines without a GPU.
const Encoder := preload("res://video/video_encoder.gd")

class SoftwareFallback extends "res://video/video_encoder.gd":
	func _encoder_candidates() -> Array[String]:
		return ["velodrome_unavailable_encoder", "libx264"]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var folder := OS.get_user_data_dir().path_join("FFmpeg proef - vidéo")
	var id := Crypto.new().generate_random_bytes(6).hex_encode()
	var options := {"folder": folder, "name": "Velodrome", "id": id, "size": Vector2i(1280, 720),
		"fps": 30, "vendor": "", "rate": 48000}
	var worker := SoftwareFallback.new()
	var thread := Thread.new()
	if thread.start(worker.run.bind(options)) != OK:
		quit(1)
		return
	var deadline := Time.get_ticks_msec() + 18000
	while thread.is_alive() and not worker.ready_for_frame() and Time.get_ticks_msec() < deadline:
		await process_frame
	if worker.ready_for_frame():
		var audio := PackedByteArray()
		audio.resize(3200 * 8)
		worker.submit_audio(audio)
		worker.submit(Image.create_empty(1280, 720, false, Image.FORMAT_RGBA8), 0)
		worker.submit(Image.create_empty(1280, 720, false, Image.FORMAT_RGBA8), 1)
	worker.finish(2)
	while thread.is_alive():
		await process_frame
	var result: Dictionary = thread.wait_to_finish()
	print("Video encoder result: ", result)
	if result.get("encoder", "") != "libx264" or not result.get("audio", false):
		quit(1)
		return
	var output: Array = []
	var code := OS.execute(Encoder.executable(), ["-v", "error", "-i", result.path, "-map", "0:v:0",
		"-map", "0:a:0", "-f", "null", "-"], output, true)
	DirAccess.remove_absolute(result.path)
	if code != 0:
		push_error(str(output))
	quit(0 if code == 0 else 1)
