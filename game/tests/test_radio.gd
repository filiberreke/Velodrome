extends SceneTree
# Run with: godot --headless --path game --script res://tests/test_radio.gd -- <fixture-dir>
# The fixture directory contains feed.xml and a locally generated test.mp3.
const Feed := preload("res://radio_feed.gd")
const Manager := preload("res://radio_manager.gd")
const Page := preload("res://radio_page.gd")
var failures := 0

func _initialize() -> void: call_deferred("run_test")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func wait_for(predicate: Callable, timeout := 10.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000)
	while Time.get_ticks_msec() < deadline:
		if predicate.call(): return true
		await create_timer(0.05).timeout
	return false

func run_test() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Pass the generated fixture directory.")
		quit(1)
		return
	var directory := args[0]
	var url := "http://127.0.0.1:18765/feed.xml"
	var parsed := Feed.parse(FileAccess.get_file_as_bytes(directory.path_join("feed.xml")), url)
	check(parsed.size() == 2, "Deduplicate GUIDs and reject non-MP3 enclosures")
	if parsed.size() != 2:
		quit(1)
		return
	check(parsed[0].title == "Road &amp; Track", "CDATA title")
	check(parsed[0].duration == 12 and parsed[0].language == "nl" and parsed[0].show == "Test Show", "RSS metadata")
	check(Feed.duration("1:28:35") == 5315 and Feed.duration("159") == 159, "Duration formats")
	var live := directory.path_join("wielerpraat.xml")
	if FileAccess.file_exists(live):
		var actual := Feed.parse(FileAccess.get_file_as_bytes(live), Feed.WIELERPRAAT)
		check(actual.size() > 0, "Parse current WielerPraat feed")
		print("Current WielerPraat episodes: ", actual.size())
	var data_dir := ProjectSettings.globalize_path("user://radio-test-" + str(Time.get_ticks_usec()))
	var radio := Manager.new()
	radio.storage_root = data_dir
	root.add_child(radio)
	radio.feeds.assign([url])
	radio.refresh()
	check(await wait_for(func(): return not radio.refreshing), "RSS HTTP request completes")
	check(radio.library.size() == 2, "Download and parse HTTP feed")
	if radio.library.size() != 2:
		quit(1)
		return
	var episode: Dictionary = radio.library[0]
	radio.select_episode(episode)
	check(await wait_for(func(): return radio.player.playing), "Download MP3, validate and play")
	check(radio.cached(episode) and not radio.downloading, "Only completed download is cached")
	if not radio.player.playing:
		quit(1)
		return
	check(radio.length() >= 11.0, "Native MP3 playback length")
	await create_timer(0.3).timeout
	radio.seek(4.0)
	await create_timer(0.2).timeout
	radio.pause()
	check(radio.player.stream_paused and radio.position() > 3.0, "Seek and pause")
	radio.seek(6.0)
	check(is_equal_approx(radio.position(), 6.0), "Seek while paused")
	radio.toggle()
	await create_timer(0.2).timeout
	check(radio.player.playing and not radio.player.stream_paused and radio.position() > 5.0, "Resume after paused seek")
	radio.pause()
	radio.toggle_favourite(episode)
	radio.set_volume(0.35)
	radio.stop()
	check(radio.progress.has(episode.id) and float(radio.progress[episode.id].position) > 3.0, "Remember progress")
	radio.queue_free()
	await process_frame
	var resumed := Manager.new()
	resumed.storage_root = data_dir
	root.add_child(resumed)
	check(resumed.favourites.has(episode.id) and is_equal_approx(resumed.volume, 0.35), "Persist favourites and volume across restart")
	check(resumed.cached(episode), "Offline cached episode")
	resumed.select_episode(episode)
	await create_timer(0.3).timeout
	check(resumed.player.playing and resumed.position() > 3.0, "Resume cached playback at persisted position")
	resumed.stop()
	# Also validate a real episode if provided by the caller (never committed).
	var real := directory.path_join("wielerpraat-episode.mp3")
	if FileAccess.file_exists(real):
		var actual_episode := {"id": "actual-podcast".sha256_text(), "title": "Live-feed episode", "url": "http://127.0.0.1:18765/wielerpraat-episode.mp3"}
		resumed.select_episode(actual_episode)
		check(await wait_for(func(): return resumed.player.playing), "Download and play actual RSS episode")
		check(resumed.length() > 5.0, "Real MP3 duration")
		print("Real episode length: ", resumed.length(), " seconds")
		resumed.stop()
	# Verify completed state and continuous playback advance to a new episode.
	resumed.continuous = true
	resumed.select_episode(episode, parsed)
	resumed.seek(resumed.length() - 0.1)
	check(await wait_for(func(): return resumed.current.id == parsed[1].id and resumed.player.playing), "Channel advances after completion")
	check(resumed.progress[episode.id].completed, "Completed episode persisted")
	resumed.stop()
	var invalid := {"id": "invalid".sha256_text(), "title": "Invalid audio", "url": url}
	resumed.select_episode(invalid)
	check(await wait_for(func(): return not resumed.downloading), "Invalid download completes")
	check(not resumed.cached(invalid) and resumed.status == "RADIO_DOWNLOAD_ERROR", "Non-audio file rejected and removed")
	resumed.queue_free()
	await process_frame
	var other := Manager.new()
	other.storage_root = data_dir + "-other"
	root.add_child(other)
	check(other.progress.is_empty() and other.favourites.is_empty() and not other.cached(episode), "Separate player storage")
	other.queue_free()
	await process_frame
	var page := Page.new()
	page.hide()
	root.add_child(page)
	page.radio.library.assign(parsed)
	page._rebuild()
	check(page.shown.size() == 2, "Radio page displays episodes")
	check(page.volume_slider.max_value == 1.0, "Volume slider uses the normalized audio range")
	page.channels.select(page.channel_ids.find("lang:nl"))
	page._filter()
	check(page.shown.size() == 1, "Language channel filters episodes")
	page.channels.select(page.channel_ids.find("curated"))
	page._filter()
	check(page.shown.is_empty(), "Curated channel excludes unrelated shows")
	for show in ["She Rides", "La Koers", "In de waaier", "De Rode Lantaarn", "  DE RODE LANTAARN  ", "The Cycling Podcast"]:
		var sample: Dictionary = parsed[0].duplicate(true)
		sample["id"] = show.sha256_text()
		sample["show"] = show
		page.radio.library.append(sample)
	page._rebuild()
	check(page.shown.size() == 5, "Curated channel includes exactly the four editorial shows, regardless of case/whitespace")
	if FileAccess.file_exists(live):
		page.radio.library.assign(Feed.parse(FileAccess.get_file_as_bytes(live), Feed.WIELERPRAAT))
		page._rebuild()
		print("Vélodrome’s Favourites episodes in RSS: ", page.shown.size())
		for entry in page.shown:
			check(Page.CURATED_SHOWS.has(str(entry.show).strip_edges().to_lower()), "Real feed matches editorial selection")
	page.queue_free()
	await process_frame
	print("Radio tests: ", "PASS" if failures == 0 else str(failures) + " failure(s)")
	quit(1 if failures else 0)
