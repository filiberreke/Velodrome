extends SceneTree
## Recording on a slow computer: the clip may miss images, the ride may not suffer.
const Capture := preload("res://video/video_capture.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

## Frames of `free` ms, or `busy` ms when they are recorded: [slowdown, images per second].
func record(video, free: float, busy: float, wanted_ms: float) -> Array:
	video.free_ms = 0.0; video.busy_ms = 0.0; video.crawl_ms = 0.0; video.last_captured = false
	var time := 0.0
	var frames := 0
	var images := 0
	var skip := 0
	var next := 0.0
	while time < 20000.0:
		var captured := false
		if time >= next:
			if skip > 0: skip -= 1
			else:
				captured = true
				images += 1
				next = (floorf(time / wanted_ms) + 1.0) * wanted_ms
		var spent := busy if captured else free
		time += spent
		frames += 1
		video.last_captured = captured
		video._measure(spent)
		if captured: skip = video._rest()
	return [time / frames / free - 1.0, images / time * 1000.0]

func _initialize() -> void:
	var video := Capture.new()
	var fast := record(video, 16.7, 18.0, 33.3)
	check(fast[1] > 27.0, "A fast computer keeps every image (%s)" % str(fast))
	var laptop := record(video, 40.0, 75.0, 33.3)
	check(laptop[0] < 0.45 and laptop[1] > 7.5, "A slow one skips images but keeps at least eight a second (%s)" % str(laptop))
	check(laptop[0] < 0.6 * 35.0 / 40.0, "And loses much less speed than when it reads every image")
	record(video, 200.0, 260.0, 33.3)
	check(video.crawl_ms >= Capture.CRAWL_LIMIT_MS, "Below seven images a second recording gives way to the ride")
	record(video, 60.0, 100.0, 33.3)
	check(video.crawl_ms < Capture.CRAWL_LIMIT_MS, "A merely slow game goes on recording")
	check(Capture.fps_for(30, 60.0) == 30 and Capture.fps_for(30, 14.0) == 15 and Capture.fps_for(25, 0.0) == 25, "A slow game records half the images")
	video.free()
	print("VIDEO_PACING_OK" if failures == 0 else "VIDEO_PACING_FAILED %d" % failures)
	quit(failures)
