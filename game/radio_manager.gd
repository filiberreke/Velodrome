extends Node
## A single player owned by the menu scene (and therefore the active profile).
## All data paths are captured at creation; no account or playback data is public.
signal library_changed
signal state_changed
const Feed := preload("res://radio_feed.gd")
const PrivateState := preload("res://radio_private_state.gd")
const Storage := preload("res://player_storage.gd")
var private_state = PrivateState.new()
var sync_client: Node
var media_did := ""
var media_poll_clock := 0.0
var cloud_progress_clock := 0.0
var defer_progress := false
var media_polling := false
var media_feed_dirty := false
var media_snapshot_hash := ""
var media_status := ""
var media_rejected: Dictionary = {}
const CACHE_LIMIT := 500 * 1024 * 1024
const EPISODE_LIMIT := 200 * 1024 * 1024
const MAX_FEEDS := 31  # built-in WielerPraat feed + 30 custom feeds
var storage_root := ""
var feeds: Array[String] = [Feed.WIELERPRAAT]
var library: Array[Dictionary] = []
var progress: Dictionary = {}
var favourites: Dictionary = {}
## Start date (Unix time) per WielerPraat show slug, from enabled show feeds with &since=.
var show_since: Dictionary = {}
## Shows (lower case) that come from the player's own RSS feeds. They are always
## among the favourites, marked as custom, and managed in the feed settings.
var custom_shows: Dictionary = {}
## The shared playlist (#queue in the media Space): entries {mediaId, guid?, audioUrl?,
## title?, show?} in play order. A completed episode leaves the playlist.
var playlist: Array = []
var playlist_request: HTTPRequest
var playlist_fetching := false
var playlist_tried := {}
var volume := 0.8
var current: Dictionary = {}
var status := ""
var downloading := false
var refreshing := false
var continuous := false
var queue: Array[Dictionary] = []
## Every WielerPraat show (Feed.parse_directory), newest episode first. Kept between sessions.
var directory: Array[Dictionary] = []
var directory_request: HTTPRequest
## Opening a show that is not followed loads its own feed (Feed.SHOW_FEED, no start date)
## for this session. browsed/browse_failed are keyed by that feed URL.
var browse_request: HTTPRequest
var browsing := ""
var browse_next := ""
var browsed := {}
var browse_failed := {}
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
## Cover art cache (radio_art.gd), shared by the page and the HUD player.
var art: Node

func _ready() -> void:
	if storage_root.is_empty(): storage_root = ProjectSettings.globalize_path("user://radio")
	DirAccess.make_dir_recursive_absolute(storage_root)
	DirAccess.make_dir_recursive_absolute(storage_root.path_join("audio"))
	var idx := AudioServer.get_bus_index(audio_bus)
	if idx < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, audio_bus)
	art = preload("res://radio_art.gd").new()
	art.folder = storage_root.path_join("art")
	add_child(art)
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
	playlist_request = HTTPRequest.new()
	playlist_request.use_threads = true
	playlist_request.timeout = 20
	playlist_request.body_size_limit = 4 * 1024 * 1024
	add_child(playlist_request)
	playlist_request.request_completed.connect(_playlist_feed_done)
	directory_request = HTTPRequest.new()
	directory_request.use_threads = true
	directory_request.timeout = 20
	directory_request.body_size_limit = 2 * 1024 * 1024
	add_child(directory_request)
	directory_request.request_completed.connect(_directory_done)
	browse_request = HTTPRequest.new()
	browse_request.use_threads = true
	browse_request.timeout = 20
	browse_request.body_size_limit = 4 * 1024 * 1024
	add_child(browse_request)
	browse_request.request_completed.connect(_browse_done)
	sync_client = get_node_or_null("/root/AccountSync")
	if media_did.is_empty() and Storage.selection == "atproto" and sync_client != null:
		media_did = sync_client.did()
	_load()
	_set_volume()
	var dir := DirAccess.open(storage_root.path_join("audio"))
	if dir != null:
		for file in dir.get_files():
			if file.ends_with(".part"): dir.remove(file)
	_evict(0)

func _load() -> void:
	var cfg := ConfigFile.new()
	cfg.load(storage_root.path_join("state.cfg"))
	var saved_feeds: Variant = cfg.get_value("radio", "feeds", [])
	if saved_feeds is Array:
		for url in saved_feeds:
			if url is String and url != Feed.LEGACY_WIELERPRAAT and Feed.web_url(url) and not feeds.has(url) and feeds.size() < MAX_FEEDS: feeds.append(url)
	var data: Variant = cfg.get_value("radio", "progress", {})
	if data is Dictionary: progress = data
	data = cfg.get_value("radio", "favourites", {})
	if data is Dictionary: favourites = data
	volume = clampf(float(cfg.get_value("radio", "volume", 0.8)), 0.0, 1.0)
	continuous = bool(cfg.get_value("radio", "continuous", false))
	data = cfg.get_value("radio", "playlist", [])
	if data is Array and PrivateState.valid_queue(data): playlist = data
	data = cfg.get_value("radio", "library", [])
	if data is Array:
		for episode in data:
			if episode is Dictionary and episode.get("feed") == Feed.LEGACY_WIELERPRAAT: episode["feed"] = Feed.WIELERPRAAT
			if episode is Dictionary and str(episode.get("id", "")).length() == 64 and str(episode.id).is_valid_hex_number(false) and Feed.web_url(str(episode.get("url", ""))) and (feeds.has(str(episode.get("feed", ""))) or (not Feed.show_feed(str(episode.get("feed", ""))).is_empty() and (progress.has(episode.id) or favourites.has(episode.id)))):
				library.append(episode)
	data = cfg.get_value("radio", "directory", [])
	if data is Array:
		for show in data:
			if show is Dictionary and show.get("name") is String and not str(show.name).is_empty() and show.get("feed") is String and not Feed.show_feed(show.feed).is_empty():
				directory.append(show)
	if not media_did.is_empty():
		var saved_private: Variant = cfg.get_value("radio", "private_media", {})
		if saved_private is Dictionary and not str(saved_private.get("owner", "")).is_empty() and saved_private.owner != media_did:
			# Defensive isolation even if a profile directory is accidentally reused.
			feeds.assign([Feed.WIELERPRAAT])
			library.clear()
			progress.clear()
			favourites.clear()
			playlist.clear()
			volume = 0.8
			continuous = false
		if not private_state.configure(media_did, saved_private):
			_migrate_private()
			save()
	_update_show_since()
	_update_custom_shows()

func _migrate_private() -> void:
	# Legacy progress has its real timestamp; preferences without a timestamp
	# are imported at epoch so existing remote preferences always win.
	for id in progress:
		var row: Dictionary = progress[id]
		_record_progress(str(id), row, int(float(row.get("updated_at", 0.0)) * 1000.0))
	for id in favourites:
		if favourites[id]: private_state.record(PrivateState.change("favourite", {"mediaId": str(id), "enabled": true}),0)
	for url in feeds:
		if url != Feed.WIELERPRAAT: private_state.record(PrivateState.change("feed", {"url": url, "enabled": true}),0)
	if not is_equal_approx(volume,0.8): private_state.record(PrivateState.change("volume", {"permille": roundi(volume * 1000)}),0)
	if continuous: private_state.record(PrivateState.change("continuous", {"enabled": true}),0)

func save() -> void:
	if storage_root.is_empty(): return
	var cfg := ConfigFile.new()
	for key in ["feeds", "progress", "favourites", "volume", "continuous", "library", "playlist", "directory"]:
		cfg.set_value("radio", key, get(key))
	if not media_did.is_empty(): cfg.set_value("radio", "private_media", private_state.serialize())
	var path := storage_root.path_join("state.cfg")
	if cfg.save(path + ".tmp") == OK: DirAccess.rename_absolute(path + ".tmp", path)

func add_feed(url: String) -> bool:
	url = url.strip_edges()
	if not Feed.web_url(url) or feeds.has(url) or feeds.size() >= MAX_FEEDS: return false
	feeds.append(url)
	_update_show_since()
	private_state.record(PrivateState.change("feed", {"url": url, "enabled": true}))
	save()
	if refreshing: pending.append(url)
	else: refresh()
	return true

func remove_feed(url: String) -> void:
	if url == Feed.WIELERPRAAT or not feeds.has(url): return
	_remove_feed_local(url)
	private_state.record(PrivateState.change("feed", {"url": url, "enabled": false}))
	save()
	library_changed.emit()

func _remove_feed_local(url: String) -> void:
	feeds.erase(url)
	_update_show_since()
	pending.erase(url)
	library = library.filter(func(episode): return episode.feed != url)
	queue = queue.filter(func(episode): return episode.feed != url)
	_update_custom_shows()

func refresh() -> void:
	if refreshing: return
	media_feed_dirty = false
	refreshing = true
	feed_errors = 0
	browse_failed.clear()
	# Episodes of shows browsed earlier go, unless they hold progress, a download or a mark.
	library = library.filter(func(episode): return feeds.has(episode.feed) or browsed.has(episode.feed) or _kept(episode))
	if directory_request.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		directory_request.request(Feed.DIRECTORY)
	pending.assign(feeds)
	_next_feed()

func _kept(episode: Dictionary) -> bool:
	return cached(episode) or progress.has(episode.id) or favourites.has(episode.id) or in_playlist(str(episode.id))

func _directory_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200: return
	var shows := Feed.parse_directory(body)
	if shows.is_empty(): return
	directory = shows
	save()
	library_changed.emit()

## The show's entry in WielerPraat's list, or {} (own RSS feeds are not in it).
func directory_entry(show: String) -> Dictionary:
	var key := show.strip_edges().to_lower()
	for entry in directory:
		if str(entry.name).to_lower() == key: return entry
	return {}

## Loads every episode of a WielerPraat show (its own feed), e.g. one without recent episodes.
func browse_show(show: String) -> void:
	var entry := directory_entry(show)
	if entry.is_empty() or browsed.has(entry.feed) or browse_failed.has(entry.feed) or feeds.has(entry.feed) or browsing == show: return
	if not browsing.is_empty():
		browse_next = show
		return
	browsing = show
	if browse_request.request(entry.feed) != OK:
		browsing = ""
		browse_failed[entry.feed] = true
	state_changed.emit()

func _browse_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var entry := directory_entry(browsing)
	browsing = ""
	if not entry.is_empty():
		var episodes: Array[Dictionary] = []
		if result == HTTPRequest.RESULT_SUCCESS and code == 200: episodes = Feed.parse(body, entry.feed)
		if episodes.is_empty(): browse_failed[entry.feed] = true
		else: browsed[entry.feed] = true
		var have := {}
		for episode in library: have[episode.id] = true
		for episode in episodes:
			if not have.has(episode.id): library.append(episode)
	library_changed.emit()
	state_changed.emit()
	if not browse_next.is_empty():
		var next := browse_next
		browse_next = ""
		browse_show(next)

func _next_feed() -> void:
	if pending.is_empty():
		refreshing = false
		_update_custom_shows()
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
		var ok := result == HTTPRequest.RESULT_SUCCESS and code == 200
		# Typed on its own line: a failed request used to raise an error on "else []" here, and
		# the page kept loading forever instead of showing RADIO_FEED_ERROR.
		var episodes: Array[Dictionary] = []
		if ok: episodes = Feed.parse(body, active_feed)
		# A WielerPraat show feed with a recent start date may simply be empty.
		if episodes.is_empty() and not (ok and not Feed.show_feed(active_feed).is_empty()):
			feed_errors += 1
		else:
			var previous := library.filter(func(episode): return episode.feed == active_feed)
			library = library.filter(func(episode): return episode.feed != active_feed)
			library.append_array(episodes)
			# Preserve listening history and downloaded episodes when they drop from RSS.
			var ids := {}
			for episode in episodes: ids[episode.id] = true
			for episode in previous:
				if not ids.has(episode.id) and (cached(episode) or progress.has(episode.id) or favourites.has(episode.id) or in_playlist(str(episode.id))):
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

func _remember(completed := false, position_override := -1.0, sync_progress := true) -> void:
	if current.is_empty() or player.stream == null: return
	progress[current.id] = {"position": length() if completed else (position_override if position_override >= 0.0 else position()), "duration": length(), "completed": completed, "updated_at": Time.get_unix_time_from_system()}
	# Persist every local checkpoint, but deliver automatic checkpoints only once
	# per minute. A crash/restart retains the latest unsent progress.
	_record_progress(str(current.id), progress[current.id])
	defer_progress = not sync_progress
	if sync_progress: cloud_progress_clock = 0.0
	save()

func _record_progress(id: String, row: Dictionary, at_ms := -1) -> void:
	var duration_ms := clampi(roundi(float(row.get("duration", 0.0)) * 1000.0),0,PrivateState.MAX_DURATION)
	var completed := bool(row.get("completed", false)) and duration_ms > 0
	var position_ms := duration_ms if completed else clampi(roundi(float(row.get("position", 0.0)) * 1000.0),0,duration_ms)
	private_state.record(PrivateState.change("progress", {"mediaId": id, "positionMs": position_ms, "durationMs": duration_ms, "completed": completed}), at_ms)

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
	private_state.record(PrivateState.change("volume", {"permille": roundi(volume * 1000.0)}))
	save()

func set_continuous(value: bool) -> void:
	continuous = value
	private_state.record(PrivateState.change("continuous", {"enabled": value}))
	save()

func _set_volume() -> void:
	var idx := AudioServer.get_bus_index(audio_bus)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(idx, volume == 0.0)

## Favourites are podcasts (shows), not single episodes. A show is stored and
## synced under the SHA-256 of its normalised name, the same 64-hex form as a
## media id, so the private ATProto sync needs no new record type.
static func show_id(show: String) -> String:
	return ("show:" + show.strip_edges().to_lower()).sha256_text()

## Favourite: followed with the heart (synced with WielerPraat), or from an own RSS feed.
func favourite_show(show: String) -> bool:
	return followed_show(show) or custom_show(show)

func followed_show(show: String) -> bool:
	return not show.strip_edges().is_empty() and favourites.has(show_id(show))

## A feed the player added (not the WielerPraat feed or a WielerPraat show feed).
static func custom_feed(url: String) -> bool:
	return url != Feed.WIELERPRAAT and url != Feed.LEGACY_WIELERPRAAT and Feed.show_feed(url).is_empty()

func custom_show(show: String) -> bool:
	return custom_shows.has(show.strip_edges().to_lower())

func _update_custom_shows() -> void:
	custom_shows.clear()
	for episode in library:
		if custom_feed(str(episode.get("feed", ""))):
			var show := str(episode.get("show", "")).strip_edges().to_lower()
			if not show.is_empty(): custom_shows[show] = true

## Listened: the episode's own progress if any; otherwise an episode of a favourite
## WielerPraat show published at or before that show's start date (as on WielerPraat).
func completed(episode: Dictionary) -> bool:
	var row: Variant = progress.get(episode.get("id", ""), null)
	if row is Dictionary: return bool(row.get("completed", false))
	var show := str(episode.get("show", ""))
	if show_since.is_empty() or not followed_show(show): return false
	var since := int(show_since.get(Feed.slug(show), 0))
	if since <= 0: return false
	var stamp := Feed.published_unix(str(episode.get("pubDate", "")))
	return stamp > 0 and stamp <= since

func in_playlist(id: String) -> bool:
	for entry in playlist:
		if entry.get("mediaId") == id: return true
	return false

## A playlist entry: WielerPraat episodes by GUID, others with MP3 URL, title and show
## so that WielerPraat (which does not know the feed) can still play them.
func playlist_entry(episode: Dictionary) -> Dictionary:
	var guid := str(episode.get("guid", "")).strip_edges()
	if guid.begins_with(Feed.WP_GUID): return {"mediaId": str(episode.id), "guid": guid}
	var entry := {"mediaId": str(episode.id), "audioUrl": str(episode.get("url", ""))}
	var title := str(episode.get("title", "")).strip_edges().left(500)
	var show := str(episode.get("show", "")).strip_edges().left(200)
	if not title.is_empty(): entry["title"] = title
	if not show.is_empty(): entry["show"] = show
	return entry

func playlist_add(episode: Dictionary, next := false) -> bool:
	var entry := playlist_entry(episode)
	var items: Array = playlist.filter(func(item): return item.get("mediaId") != entry.mediaId)
	if items.size() >= 100 or not PrivateState.valid_queue([entry]): return false
	if next: items.push_front(entry)
	else: items.append(entry)
	_set_playlist(items)
	return true

## Move an entry one place up (delta -1) or down (delta 1).
func playlist_move(id: String, delta: int) -> void:
	var items: Array = playlist.duplicate(true)
	var index := -1
	for i in items.size():
		if items[i].get("mediaId") == id: index = i
	var target := index + delta
	if index < 0 or target < 0 or target >= items.size(): return
	var entry: Dictionary = items[index]
	items.remove_at(index)
	items.insert(target, entry)
	_set_playlist(items)

func playlist_remove(id: String) -> void:
	if not id.is_empty() and in_playlist(id):
		_set_playlist(playlist.filter(func(item): return item.get("mediaId") != id))

func _set_playlist(items: Array) -> void:
	playlist = items
	private_state.record(PrivateState.change("queue", {"items": items.duplicate(true)}))
	save()
	library_changed.emit()

## Playlist entries as playable episodes, in order, without listened ones. WielerPraat
## episodes that are not in the library are fetched through the public ids feed.
func playlist_episodes() -> Array[Dictionary]:
	var by_id := {}
	for episode in library: by_id[episode.id] = episode
	var result: Array[Dictionary] = []
	var missing: Array[String] = []
	for entry in playlist:
		var id := str(entry.get("mediaId", ""))
		var episode: Dictionary = by_id.get(id, {})
		var url := str(entry.get("audioUrl", ""))
		if episode.is_empty() and Feed.web_url(url):
			var title := str(entry.get("title", ""))
			episode = {"id": id, "url": url, "title": title if not title.is_empty() else url.get_file(), "show": str(entry.get("show", "")), "feed": "", "duration": 0, "language": ""}
		if episode.is_empty():
			var guid := str(entry.get("guid", ""))
			if guid.begins_with(Feed.WP_GUID): missing.append(guid.trim_prefix(Feed.WP_GUID).get_slice("?", 0).get_slice("#", 0))
			continue
		if not completed(episode): result.append(episode)
	if not missing.is_empty(): _fetch_playlist(missing)
	return result

func _fetch_playlist(ids: Array[String]) -> void:
	var key := ",".join(ids.slice(0, 100))
	if playlist_fetching or playlist_tried.has(key) or playlist_request == null: return
	playlist_tried[key] = true
	playlist_fetching = playlist_request.request(Feed.IDS_FEED + key) == OK

func _playlist_feed_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	playlist_fetching = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200: return
	var known := {}
	for episode in library: known[episode.id] = true
	var added := false
	for episode in Feed.parse(body, Feed.WIELERPRAAT):
		if not known.has(episode.id):
			library.append(episode)
			added = true
	if added:
		save()
		library_changed.emit()

func _update_show_since() -> void:
	show_since.clear()
	for url in feeds:
		var info := Feed.show_feed(url)
		if not info.is_empty() and int(info.since) > 0:
			show_since[info.slug] = maxi(int(info.since), int(show_since.get(info.slug, 0)))

func toggle_show_favourite(show: String) -> void:
	# Shows from own feeds stay favourites while the feed exists; they have no heart.
	if show.strip_edges().is_empty() or (custom_show(show) and not followed_show(show)): return
	toggle_favourite({"id": show_id(show)})

func toggle_favourite(episode: Dictionary) -> void:
	if favourites.has(episode.id): favourites.erase(episode.id)
	else: favourites[episode.id] = true
	private_state.record(PrivateState.change("favourite", {"mediaId": str(episode.id), "enabled": favourites.has(episode.id)}))
	save()
	library_changed.emit()

func _finished() -> void:
	_remember(true)
	playlist_remove(str(current.get("id", "")))
	player.stream = null
	if continuous:
		var next := queue.find_custom(func(episode): return episode.id == current.id)
		if next >= 0:
			var items := queue.duplicate()
			for i in range(next + 1, items.size()):
				if not completed(items[i]):
					select_episode(items[i], items)
					return
	state_changed.emit()

func _process(delta: float) -> void:
	if player != null and player.playing and not player.stream_paused:
		save_clock += delta
		cloud_progress_clock += delta
		if save_clock >= 15.0:
			save_clock = 0.0
			_remember(false, -1.0, cloud_progress_clock >= 60.0)
	if not media_did.is_empty():
		media_poll_clock += delta
		if media_poll_clock >= 2.0 and not media_polling:
			media_poll_clock = 0.0
			_poll_private.call_deferred()

func _correct_account() -> bool:
	if sync_client == null or Storage.selection != "atproto" or sync_client.did() != media_did or sync_client.gameplay or sync_client.choosing_profile: return false
	var account: Variant = sync_client.status.get("account")
	return account is Dictionary and account.get("did") == media_did and not sync_client.status.get("paused", true)

func _poll_private() -> void:
	if media_polling or not _correct_account(): return
	media_polling = true
	var new_status := str(sync_client.status.get("mediaError", ""))
	for field in media_rejected.keys():
		if not private_state.outbox.has(field) or private_state.outbox[field].id != media_rejected[field]: media_rejected.erase(field)
	if new_status.is_empty() and not media_rejected.is_empty(): new_status = "InvalidMedia"
	if new_status.is_empty() and sync_client.status.get("mediaReady", false):
		new_status = "Pending" if not private_state.outbox.is_empty() or int(sync_client.status.get("mediaPending",0)) > 0 else "Ready"
	if new_status != media_status:
		media_status = new_status
		state_changed.emit()
	var filename := Storage.shared_path("atproto-sync/received").path_join(media_did.sha256_text()).path_join("media.json")
	# The sidecar only writes this atomically after a verified private Space pull.
	if FileAccess.file_exists(filename):
		var encoded := FileAccess.get_file_as_string(filename)
		var fingerprint := encoded.sha256_text()
		if fingerprint != media_snapshot_hash and not encoded.is_empty():
			var snapshot: Variant = JSON.parse_string(encoded)
			if snapshot is Dictionary and snapshot.get("did") == media_did and snapshot.get("events") is Array:
				_apply_private(snapshot)
				media_snapshot_hash = fingerprint
	if sync_client.port != 0:
		# Send at most ten events per poll. Acknowledge only after the sidecar's
		# DID-scoped durable SQLite stage succeeds; never drop failed events.
		var events: Array = private_state.outbox.values().duplicate(true)
		var attempts := 0
		for item: Dictionary in events:
			if attempts >= 10 or not _correct_account(): break
			var field := PrivateState.key(item.change)
			if media_rejected.get(field) == item.id: continue
			if defer_progress and player.playing and not player.stream_paused and not current.is_empty() and PrivateState.key(item.change) == "progress:" + str(current.id): continue
			attempts += 1
			var result: Dictionary = await sync_client.action("/media-event", {"event": item})
			if not _correct_account(): break
			# A malformed feed must not block other valid changes. Keep it locally.
			if result.get("error") == "InvalidMedia":
				media_rejected[field] = item.id
				continue
			if not result.get("accepted", false): break
			private_state.acknowledge(item)
			save()
	media_polling = false

func _apply_private(snapshot: Dictionary) -> void:
	var changed: Array[Dictionary] = private_state.merge(snapshot)
	if changed.is_empty(): return
	var feeds_changed := false
	for item in changed:
		var change: Dictionary = item.change
		match str(change["$type"]).trim_prefix(PrivateState.TYPE + "#"):
			"progress":
				progress[change.mediaId] = {"position": float(change.positionMs) / 1000.0, "duration": float(change.durationMs) / 1000.0, "completed": change.completed, "updated_at": float(item.changedAtMs) / 1000.0}
			"favourite":
				if change.enabled: favourites[change.mediaId] = true
				else: favourites.erase(change.mediaId)
			"feed": feeds_changed = true
			"volume":
				volume = float(change.permille) / 1000.0
				_set_volume()
			"continuous": continuous = bool(change.enabled)
			"queue":
				playlist = change.items.duplicate(true)
				for entry in playlist: entry.erase("$type")
				playlist_tried.clear()
	if feeds_changed: feeds_changed = _reconcile_media_feeds()
	save()
	library_changed.emit()
	state_changed.emit()
	if feeds_changed:
		media_feed_dirty = true
		if refreshing:
			for url in feeds:
				if url != active_feed and not pending.has(url): pending.append(url)
		elif get_parent() is Control and get_parent().is_visible_in_tree(): refresh()

func _reconcile_media_feeds() -> bool:
	var target: Array[String] = [Feed.WIELERPRAAT]
	# Non-syncable local URLs (e.g. explicit credentials) stay device-local.
	for url in feeds:
		if url != Feed.WIELERPRAAT and not PrivateState.safe_feed(url) and target.size() < MAX_FEEDS: target.append(url)
	var values: Array = private_state.events.values().filter(func(item): return item.change["$type"] == PrivateState.TYPE + "#feed" and item.change.enabled and item.change.url != Feed.WIELERPRAAT and item.change.url != Feed.LEGACY_WIELERPRAAT)
	values.sort_custom(func(a,b): return PrivateState.newer(a,b))
	for item in values:
		if target.size() >= MAX_FEEDS: break
		target.append(str(item.change.url))
	var previous := feeds.duplicate()
	for url in previous:
		if not target.has(url): _remove_feed_local(url)
	feeds.assign(target)
	_update_show_since()
	return previous != feeds

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and player != null and (player.playing or player.stream_paused): _remember()

func _exit_tree() -> void:
	if player != null and (player.playing or player.stream_paused): _remember()
	_cancel_download()
