extends Node
## Podcast cover art: downloads each image once, keeps it on disk next to the
## audio cache and hands out textures. Covers that are not loaded yet (or fail)
## fall back to the drawn placeholder in radio_cover.gd.
signal art_ready(url: String)
const MAX_BYTES := 2 * 1024 * 1024
var folder := ""
var textures: Dictionary = {}
var failed: Dictionary = {}
var waiting: Array[String] = []
var active := ""
var request: HTTPRequest

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	request = HTTPRequest.new()
	request.use_threads = true
	request.timeout = 20
	request.body_size_limit = MAX_BYTES
	add_child(request)
	request.request_completed.connect(_done)

func texture(url: String) -> Texture2D:
	if url.is_empty() or failed.has(url): return null
	if textures.has(url): return textures[url]
	var cached := _decode(FileAccess.get_file_as_bytes(_file(url))) if FileAccess.file_exists(_file(url)) else null
	if cached != null:
		textures[url] = cached
		return cached
	if url != active and not waiting.has(url) and (url.begins_with("https://") or url.begins_with("http://")):
		waiting.append(url)
		_next()
	return null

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
	var image := _decode(body) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else null
	if image == null:
		failed[url] = true
	else:
		textures[url] = image
		var file := FileAccess.open(_file(url), FileAccess.WRITE)
		if file != null: file.store_buffer(body)
		art_ready.emit(url)
	_next()

static func _decode(bytes: PackedByteArray) -> Texture2D:
	if bytes.size() < 12: return null
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	if bytes[0] == 0x89 and bytes[1] == 0x50: error = image.load_png_from_buffer(bytes)
	elif bytes[0] == 0xFF and bytes[1] == 0xD8: error = image.load_jpg_from_buffer(bytes)
	elif bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP": error = image.load_webp_from_buffer(bytes)
	if error != OK or image.is_empty(): return null
	# Covers are drawn at most ~200 px; keep memory small for long podcast lists.
	if image.get_width() > 400: image.resize(400, int(400.0 * image.get_height() / image.get_width()), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)
