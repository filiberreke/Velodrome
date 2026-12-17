extends Node
## A single player owned by the menu scene (and therefore the active profile).
## All data paths are captured at creation; no account or playback data is public.
signal library_changed
signal state_changed
const Feed := preload("res://radio_feed.gd")
const CACHE_LIMIT := 500 * 1024 * 1024
const EPISODE_LIMIT := 200 * 1024 * 1024
const MAX_FEEDS := 12
var storage_root := ""
var feeds: Array[String] = [Feed.WIELERPRAAT]
var library: Array[Dictionary] = []
var progress: Dictionary = {}
var favourites: Dictionary = {}
var volume := 0.8
var current: Dictionary = {}
var status := ""
var downloading := false
var refreshing := false
var continuous := false
var queue: Array[Dictionary] = []
var player: AudioStreamPlayer
var feed_request: HTTPRequest
var media_request: HTTPRequest
var pending: Array[String] = []
var active_feed := ""
var feed_errors := 0
var part := ""
var save_clock := 0.0
var paused_position := 0.0
var cache_limit := CACHE_LIMIT
var audio_bus: StringName = &"VelodromeRadio"

func _ready() -> void:
	if storage_root.is_empty(): storage_root = ProjectSettings.globalize_path("user://radio")
	DirAccess.make_dir_recursive_absolute(storage_root)
	DirAccess.make_dir_recursive_absolute(storage_root.path_join("audio"))
	var idx := AudioServer.get_bus_index(audio_bus)
	if idx < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, audio_bus)
	player = AudioStreamPlayer.new()
	player.bus = audio_bus
	add_child(player)
	player.finished.connect(_finished)
	feed_request = HTTPRequest.new()
	feed_request.use_threads = true
	feed_request.timeout = 20
	feed_request.body_size_limit = 4 * 1024 * 1024
	add_child(feed_request)
	feed_request.request_completed.connect(_feed_done)
	media_request = HTTPRequest.new()
	media_request.use_threads = true
	media_request.timeout = 300
	media_request.body_size_limit = EPISODE_LIMIT
	add_child(media_request)
	media_request.request_completed.connect(_download_done)
	_load()
	_set_volume()
	var dir := DirAccess.open(storage_root.path_join("audio"))
	if dir != null:
		for file in dir.get_files():
			if file.ends_with(".part"): dir.remove(file)
	_evict(0)

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(storage_root.path_join("state.cfg")) != OK: return
	var saved_feeds: Variant = cfg.get_value("radio", "feeds", [])
	if saved_feeds is Array:
		for url in saved_feeds:
			if url is String and Feed.web_url(url) and not feeds.has(url) and feeds.size() < MAX_FEEDS: feeds.append(url)
	var data: Variant = cfg.get_value("radio", "progress", {})
	if data is Dictionary: progress = data
	data = cfg.get_value("radio", "favourites", {})
	if data is Dictionary: favourites = data
	volume = clampf(float(cfg.get_value("radio", "volume", 0.8)), 0.0, 1.0)
	continuous = bool(cfg.get_value("radio", "continuous", false))
	data = cfg.get_value("radio", "library", [])
	if data is Array:
		for episode in data:
			if episode is Dictionary and str(episode.get("id", "")).length() == 64 and str(episode.id).is_valid_hex_number(false) and Feed.web_url(str(episode.get("url", ""))) and feeds.has(str(episode.get("feed", ""))):
				library.append(episode)

func save() -> void:
	if storage_root.is_empty(): return
	var cfg := ConfigFile.new()
	for key in ["feeds", "progress", "favourites", "volume", "continuous", "library"]:
		cfg.set_value("radio", key, get(key))
	var path := storage_root.path_join("state.cfg")
	if cfg.save(path + ".tmp") == OK: DirAccess.rename_absolute(path + ".tmp", path)

func add_feed(url: String) -> bool:
	url = url.strip_edges()
	if not Feed.web_url(url) or feeds.has(url) or feeds.size() >= MAX_FEEDS: return false
	feeds.append(url)
	save()
	if refreshing: pending.append(url)
	else: refresh()
	return true

func remove_feed(url: String) -> void:
	if url == Feed.WIELERPRAAT or not feeds.has(url): return
	feeds.erase(url)
	pending.erase(url)
	library = library.filter(func(episode): return episode.feed != url)
	queue = queue.filter(func(episode): return episode.feed != url)
	save()
	library_changed.emit()

func refresh() -> void:
	if refreshing: return
	refreshing = true
	feed_errors = 0
	pending.assign(feeds)
	_next_feed()

func _next_feed() -> void:
	if pending.is_empty():
		refreshing = false
		status = "RADIO_FEED_ERROR" if feed_errors > 0 else ""
		save()
		library_changed.emit()
		state_changed.emit()
		return
	active_feed = pending.pop_front()
	if feed_request.request(active_feed) != OK:
		feed_errors += 1
		_next_feed()
	state_changed.emit()

func _feed_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if feeds.has(active_feed):
		var episodes := Feed.parse(body, active_feed) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else []
		if episodes.is_empty():
			feed_errors += 1
		else:
			var previous := library.filter(func(episode): return episode.feed == active_feed)
			library = library.filter(func(episode): return episode.feed != active_feed)
			library.append_array(episodes)
			# Preserve listening history and downloaded episodes when they drop from RSS.
			var ids := {}
			for episode in episodes: ids[episode.id] = true
			for episode in previous:
				if not ids.has(episode.id) and (cached(episode) or progress.has(episode.id) or favourites.has(episode.id)):
					library.append(episode)
	_next_feed.call_deferred()

func cached(episode: Dictionary) -> bool:
	return not episode.is_empty() and FileAccess.file_exists(_path(episode))

func _path(episode: Dictionary) -> String:
	return storage_root.path_join("audio").path_join(str(episode.id) + ".mp3")

func _size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_length() if file != null else 0

func _evict(reserve: int) -> bool:
	var dir := DirAccess.open(storage_root.path_join("audio"))
	if dir == null: return false
	var files: Array[Dictionary] = []
	var total := 0
	for file in dir.get_files():
		if not file.ends_with(".mp3"): continue
		var path := storage_root.path_join("audio").path_join(file)
		var bytes := _size(path)
		total += bytes
		if current.is_empty() or path != _path(current):
			files.append({"path": path, "bytes": bytes, "time": FileAccess.get_modified_time(path)})
	files.sort_custom(func(a, b): return a.time < b.time)
	for file in files:
		if total + reserve <= cache_limit: break
		if DirAccess.remove_absolute(file.path) == OK: total -= int(file.bytes)
	return total + reserve <= cache_limit

func select_episode(episode: Dictionary, channel: Array[Dictionary] = []) -> void:
	stop()
	current = episode.duplicate(true)
	queue.assign(channel)
	status = ""
	if cached(current):
		if _play_file(): return
		DirAccess.remove_absolute(_path(current))
	var expected := int(current.get("bytes", 0))
	if expected > EPISODE_LIMIT or not _evict(EPISODE_LIMIT):
		status = "RADIO_TOO_LARGE"
		state_changed.emit()
		return
	part = _path(current) + ".part"
	media_request.download_file = part
	downloading = true
	status = "RADIO_DOWNLOADING"
	if media_request.request(str(current.url)) != OK:
		_cancel_download()
		status = "RADIO_DOWNLOAD_ERROR"
	state_changed.emit()

func _download_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if not downloading: return
	downloading = false
	var ok := result == HTTPRequest.RESULT_SUCCESS and code == 200 and _size(part) > 0 and _size(part) <= EPISODE_LIMIT
	if ok: ok = DirAccess.rename_absolute(part, _path(current)) == OK
	if FileAccess.file_exists(part): DirAccess.remove_absolute(part)
	part = ""
	if ok and _play_file(): return
	if cached(current): DirAccess.remove_absolute(_path(current))
	status = "RADIO_DOWNLOAD_ERROR"
	state_changed.emit()

func _play_file() -> bool:
	var stream := AudioStreamMP3.load_from_file(_path(current))
	if stream == null or stream.get_length() <= 0.0: return false
	player.stream = stream
	var item: Dictionary = progress.get(current.id, {})
	var position := 0.0 if bool(item.get("completed", false)) else clampf(float(item.get("position", 0.0)), 0.0, maxf(0.0, stream.get_length() - 0.1))
	paused_position = position
	player.stream_paused = false
	player.play(position)
	status = ""
	state_changed.emit()
	return true

func _cancel_download() -> void:
	if not downloading: return
	media_request.cancel_request()
	downloading = false
	if FileAccess.file_exists(part): DirAccess.remove_absolute(part)
	part = ""

func position() -> float:
	if player.stream_paused: return paused_position
	return player.get_playback_position() if player.playing else 0.0

func length() -> float:
	return player.stream.get_length() if player.stream != null else 0.0

func _remember(completed := false, position_override := -1.0) -> void:
	if current.is_empty() or player.stream == null: return
	progress[current.id] = {"position": length() if completed else (position_override if position_override >= 0.0 else position()), "duration": length(), "completed": completed, "updated_at": Time.get_unix_time_from_system()}
	save()

func pause() -> void:
	if player != null and player.playing and not player.stream_paused:
		paused_position = position()
		_remember(false, paused_position)
		player.stream_paused = true
		state_changed.emit()

func toggle() -> void:
	if player.stream_paused:
		player.stream_paused = false
		player.play(paused_position)
		state_changed.emit()
	elif player.playing: pause()
	elif not current.is_empty(): select_episode(current, queue.duplicate())

func seek(seconds: float) -> void:
	if player.playing or player.stream_paused:
		var target := clampf(seconds, 0.0, maxf(0.0, length() - 0.1))
		if player.stream_paused: paused_position = target
		else: player.seek(target)
		_remember(false, target)
		state_changed.emit()

func stop() -> void:
	_cancel_download()
	if player != null:
		if player.playing or player.stream_paused: _remember()
		player.stop()
		player.stream_paused = false
		player.stream = null
	queue.clear()
	status = ""
	state_changed.emit()

func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	_set_volume()
	save()

func _set_volume() -> void:
	var idx := AudioServer.get_bus_index(audio_bus)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(idx, volume == 0.0)

func toggle_favourite(episode: Dictionary) -> void:
	if favourites.has(episode.id): favourites.erase(episode.id)
	else: favourites[episode.id] = true
	save()
	library_changed.emit()

func _finished() -> void:
	_remember(true)
	player.stream = null
	if continuous:
		var next := queue.find_custom(func(episode): return episode.id == current.id)
		if next >= 0:
			var items := queue.duplicate()
			for i in range(next + 1, items.size()):
				if not progress.get(items[i].id, {}).get("completed", false):
					select_episode(items[i], items)
					return
	state_changed.emit()

func _process(delta: float) -> void:
	if player != null and player.playing and not player.stream_paused:
		save_clock += delta
		if save_clock >= 15.0:
			save_clock = 0.0
			_remember()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and player != null and (player.playing or player.stream_paused): _remember()

func _exit_tree() -> void:
	if player != null and (player.playing or player.stream_paused): _remember()
	_cancel_download()
