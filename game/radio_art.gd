extends Node
## Podcast cover art: downloads each image once, keeps it on disk next to the
## audio cache and hands out textures. Covers that are not loaded yet (or fail)
## fall back to the drawn placeholder in radio_cover.gd.
## Feeds often carry 3000 x 3000 px images. Decoding every one of them in the same frame
## froze the page for seconds, so worker threads do that and keep a small copy on disk.
signal art_ready(url: String)
const MAX_BYTES := 2 * 1024 * 1024
## Covers are drawn at most ~200 px; keep memory small for long podcast lists.
const MAX_SIDE := 400
const MAX_JOBS := 4
var folder := ""
var textures: Dictionary = {}
var failed: Dictionary = {}
## Covers downloaded in this session.
var fetched: Dictionary = {}
var waiting: Array[String] = []
var active := ""
var request: HTTPRequest
## Covers waiting for a worker thread, and the ones being decoded: url -> [task id, result].
var queued: Array[String] = []
var jobs: Dictionary = {}

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	request = HTTPRequest.new()
	request.use_threads = true
	request.timeout = 20
	request.body_size_limit = MAX_BYTES
	add_child(request)
	request.request_completed.connect(_done)
	set_process(false)

func _exit_tree() -> void:
	# Worker tasks must be collected, also when the player leaves in the middle of loading.
	queued.clear()
	for url in jobs: WorkerThreadPool.wait_for_task_completion(jobs[url][0])
	jobs.clear()

func texture(url: String) -> Texture2D:
	if url.is_empty() or failed.has(url): return null
	if textures.has(url): return textures[url]
	if url == active or jobs.has(url) or queued.has(url) or waiting.has(url): return null
	if FileAccess.file_exists(_file(url)): _queue(url)
	else: _download(url)
	return null

## True while covers that are already on disk are still being decoded.
func decoding() -> bool:
	return not jobs.is_empty() or not queued.is_empty()

func _queue(url: String) -> void:
	queued.append(url)
	set_process(true)

func _download(url: String) -> void:
	if not url.begins_with("https://") and not url.begins_with("http://"): return
	waiting.append(url)
	_next()

func _process(_delta: float) -> void:
	for url in jobs.keys():
		if not WorkerThreadPool.is_task_completed(jobs[url][0]): continue
		WorkerThreadPool.wait_for_task_completion(jobs[url][0])
		var image: Image = jobs[url][1].get("image")
		jobs.erase(url)
		if image != null:
			textures[url] = ImageTexture.create_from_image(image)
			art_ready.emit(url)
		else:
			# A damaged file: fetch the cover again, once.
			DirAccess.remove_absolute(_file(url))
			if fetched.has(url): failed[url] = true
			else: _download(url)
	while jobs.size() < MAX_JOBS and not queued.is_empty():
		var url: String = queued.pop_front()
		var result := {}
		jobs[url] = [WorkerThreadPool.add_task(_load_cover.bind(_file(url), result), false, "Podcast cover"), result]
	if not decoding(): set_process(false)

## Runs in a worker thread: touches nothing but the file and its own result.
static func _load_cover(path: String, result: Dictionary) -> void:
	var image := _decode(FileAccess.get_file_as_bytes(path))
	if image == null: return
	if image.get_width() > MAX_SIDE:
		image.resize(MAX_SIDE, maxi(1, roundi(float(MAX_SIDE) * image.get_height() / image.get_width())), Image.INTERPOLATE_LANCZOS)
		# The next start reads this small copy instead of the original.
		var small := image.save_png_to_buffer() if image.detect_alpha() != Image.ALPHA_NONE else image.save_jpg_to_buffer(0.9)
		var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
		if file != null:
			file.store_buffer(small)
			var saved := file.get_error() == OK
			file.close()
			if saved: DirAccess.rename_absolute(path + ".tmp", path)
	result["image"] = image

func _file(url: String) -> String:
	return folder.path_join(url.sha256_text() + ".img")

func _next() -> void:
	if not active.is_empty() or waiting.is_empty() or request == null: return
	active = waiting.pop_front()
	if request.request(active) != OK:
		failed[active] = true
		active = ""
		_next.call_deferred()

func _done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var url := active
	active = ""
	var file := FileAccess.open(_file(url), FileAccess.WRITE) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
	if file == null:
		failed[url] = true
	else:
		file.store_buffer(body)
		file.close()
		fetched[url] = true
		_queue(url)
	_next()

static func _decode(bytes: PackedByteArray) -> Image:
	if bytes.size() < 12: return null
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	if bytes[0] == 0x89 and bytes[1] == 0x50: error = image.load_png_from_buffer(bytes)
	elif bytes[0] == 0xFF and bytes[1] == 0xD8: error = image.load_jpg_from_buffer(bytes)
	elif bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP": error = image.load_webp_from_buffer(bytes)
	return null if error != OK or image.is_empty() else image
