extends SceneTree
# Run with: godot --headless --path game --script res://tests/test_radio_wielerpraat.gd
# WielerPraat show feeds with a start date, own (custom) feeds, and the www default feed.
const Feed := preload("res://radio_feed.gd")
const Manager := preload("res://radio_manager.gd")
const Page := preload("res://radio_page.gd")
var failures := 0

func _initialize() -> void: call_deferred("run_test")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func episode(id: String, show: String, feed: String, pub: String) -> Dictionary:
	return {"id": id.sha256_text(), "title": id, "show": show, "feed": feed, "url": "https://example.test/" + id + ".mp3", "pubDate": pub, "language": "nl", "duration": 60}

func run_test() -> void:
	# Same slugs as WielerPraat (Python: NFD, drop marks, non-alphanumerics → "-").
	var slugs := {"She Rides": "she-rides", "Kopstukken & Co": "kopstukken-co", "  Één Café — Ploeg!  ": "een-cafe-ploeg",
		"Radio Tour - Der Radsport-Podcast": "radio-tour-der-radsport-podcast", "Ça Roule Ålesund Øst": "ca-roule-alesund-st",
		"La Flèche Wallonne 2026": "la-fleche-wallonne-2026"}
	for name in slugs: check(Feed.slug(name) == slugs[name], "Slug of %s: %s" % [name, Feed.slug(name)])
	check(Feed.published_unix("Wed, 16 Dec 2026 05:00:00 +0000") == 1797397200, "pubDate in UTC")
	check(Feed.published_unix("Wed, 16 Dec 2026 06:00:00 +0100") == 1797397200, "pubDate with offset")
	check(Feed.published_unix("16 Dec 2026 05:00:00 GMT") == 1797397200, "pubDate without weekday")
	check(Feed.published_unix("nonsense") == 0, "Unreadable pubDate")
	var since_url := Feed.SHOW_FEED + "she-rides&since=2026-11-20T00:00:00Z"
	check(Feed.show_feed(since_url) == {"slug": "she-rides", "since": 1795132800}, "Show feed with start date")
	check(Feed.show_feed(Feed.SHOW_FEED + "she-rides") == {"slug": "she-rides", "since": 0}, "Show feed without start date")
	check(Feed.show_feed(Feed.WIELERPRAAT).is_empty() and Feed.show_feed("https://example.test/rss").is_empty(), "Other feeds are no show feeds")
	check(Feed.WIELERPRAAT == "https://www.wielerpraat.be/feed?type=podcast", "Default feed on www")

	# Legacy default feed (without www) is migrated when a profile loads.
	var data_dir := ProjectSettings.globalize_path("user://radio-wp-test-" + str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(data_dir)
	var cfg := ConfigFile.new()
	var custom := "https://example.test/rss"
	cfg.set_value("radio", "feeds", [Feed.LEGACY_WIELERPRAAT, custom, since_url])
	cfg.set_value("radio", "library", [episode("legacy", "She Rides", Feed.LEGACY_WIELERPRAAT, "Wed, 16 Dec 2026 05:00:00 +0000")])
	cfg.save(data_dir.path_join("state.cfg"))
	var radio := Manager.new()
	radio.storage_root = data_dir
	root.add_child(radio)
	check(radio.feeds == [Feed.WIELERPRAAT, custom, since_url], "Legacy feed replaced by www feed: %s" % [radio.feeds])
	check(radio.library.size() == 1 and radio.library[0].feed == Feed.WIELERPRAAT, "Library entry moved to www feed")

	# Start date of a favourite WielerPraat show.
	var old := episode("old", "She Rides", Feed.WIELERPRAAT, "Thu, 19 Nov 2026 18:00:00 +0000")
	var edge := episode("edge", "She Rides", Feed.WIELERPRAAT, "Fri, 20 Nov 2026 01:00:00 +0100")
	var fresh := episode("fresh", "She Rides", Feed.WIELERPRAAT, "Fri, 11 Dec 2026 18:00:00 +0000")
	var other := episode("other", "Radio Tour", Feed.WIELERPRAAT, "Thu, 19 Nov 2026 18:00:00 +0000")
	var own := episode("own", "My Club Podcast", custom, "Thu, 19 Nov 2026 18:00:00 +0000")
	radio.library.assign([old, edge, fresh, other, own])
	radio._update_custom_shows()
	check(not radio.completed(old), "No start date without the heart")
	radio.toggle_show_favourite("She Rides")
	check(radio.followed_show("She Rides") and radio.completed(old) and radio.completed(edge), "Older than or equal to the start date counts as listened")
	check(not radio.completed(fresh) and not radio.completed(other), "Newer episodes and other shows are not")
	radio.progress[old.id] = {"position": 0.0, "duration": 60.0, "completed": false, "updated_at": 0.0}
	check(not radio.completed(old), "Own progress overrides the start date")
	radio.progress[fresh.id] = {"position": 60.0, "duration": 60.0, "completed": true, "updated_at": 0.0}
	check(radio.completed(fresh), "Completed progress")
	check(radio.show_since.has("she-rides"), "Start date from the feed list")

	# Own feeds: always favourite, no heart, listed in the feed settings; WielerPraat feeds are not.
	check(radio.custom_show("My Club Podcast") and radio.favourite_show("my club podcast") and not radio.followed_show("My Club Podcast"), "Own feed show is a favourite")
	var before := radio.favourites.size()
	radio.toggle_show_favourite("My Club Podcast")
	check(radio.favourites.size() == before, "Heart does not toggle an own feed show")
	check(Manager.custom_feed(custom) and not Manager.custom_feed(Feed.WIELERPRAAT) and not Manager.custom_feed(since_url) and not Manager.custom_feed(Feed.LEGACY_WIELERPRAAT), "Custom feed detection")
	var page := Page.new()
	page.hide()
	root.add_child(page)
	page.radio.feeds.assign([Feed.WIELERPRAAT, custom, since_url])
	page.radio.library.assign([old, own])
	page.radio._update_custom_shows()
	page._rebuild()
	check(page.picker_urls == [custom] and page.feed_picker.item_count == 1, "Feed settings list only own feeds")
	check(not page.remove_button.disabled or page.feed_picker.selected < 0, "Own feed can be removed")
	page.channels.select(page.channel_ids.find("mine"))
	page._filter()
	check(page.shown.size() == 1 and page.shown[0].show == "My Club Podcast", "Own feed is among the favourites: %s" % [page.shown.map(func(e): return e.show)])
	page.channels.select(page.channel_ids.find("show:My Club Podcast"))
	page._filter()
	check(not page.follow_button.visible, "No heart button for an own feed show")
	page.radio.feeds.assign([Feed.WIELERPRAAT, since_url])
	page.radio.library.assign([old])
	page.radio._update_custom_shows()
	page._rebuild()
	check(page.picker_urls.is_empty() and page.feed_picker.item_count == 1 and page.feed_picker.is_item_disabled(0) and page.remove_button.disabled, "Empty feed settings")
	# Shared playlist (#queue): validation, order, merge from the other player, resolving, auto-remove.
	const PrivateState := preload("res://radio_private_state.gd")
	var guid_ep := episode("wp", "She Rides", Feed.WIELERPRAAT, "Fri, 11 Dec 2026 18:00:00 +0000")
	guid_ep["guid"] = Feed.WP_GUID + "abc123"
	check(radio.playlist_entry(guid_ep) == {"mediaId": guid_ep.id, "guid": Feed.WP_GUID + "abc123"}, "WielerPraat episode by GUID")
	check(radio.playlist_entry(own) == {"mediaId": own.id, "audioUrl": own.url, "title": "own", "show": "My Club Podcast"}, "Own episode with MP3 URL, title and show")
	check(PrivateState.valid_queue([radio.playlist_entry(own)]) and not PrivateState.valid_queue([{"mediaId": own.id}]) and not PrivateState.valid_queue([{"mediaId": own.id, "guid": "x y"}]) and not PrivateState.valid_queue([radio.playlist_entry(own), radio.playlist_entry(own)]), "Playlist validation")
	radio.private_state.configure("did:plc:test", {})
	radio.library.assign([fresh, own])
	radio.playlist.clear()
	check(radio.playlist_add(own) and radio.playlist_add(fresh, true), "Add to playlist")
	check(radio.playlist.map(func(e): return e.mediaId) == [fresh.id, own.id], "Play next goes first")
	check(radio.private_state.outbox.has("queue") and radio.private_state.outbox.queue.change.items.size() == 2, "Playlist change queued for sync")
	radio.progress.erase(fresh.id)
	check(radio.playlist_episodes().map(func(e): return e.id) == [fresh.id, own.id], "Playlist episodes in order")
	radio.current = fresh
	radio._finished()
	check(radio.playlist.map(func(e): return e.mediaId) == [own.id], "Completed episode leaves the playlist")
	# The other player (WielerPraat) sets a playlist with a WielerPraat episode not in the library and a foreign MP3.
	var remote_item := {"$type": PrivateState.TYPE, "id": "4b2ab9e2-55f7-4af0-9f35-9b421e47fcf3", "changedAtMs": int(Time.get_unix_time_from_system() * 1000.0) + 60000,
		"change": {"$type": PrivateState.TYPE + "#queue", "items": [{"mediaId": (Feed.WP_GUID + "zz9").sha256_text(), "guid": Feed.WP_GUID + "zz9"}, {"mediaId": "e".repeat(64), "audioUrl": "https://own.example/x.mp3", "title": "Other", "show": "Elsewhere"}]}}
	radio._apply_private({"did": "did:plc:test", "events": [remote_item]})
	check(radio.playlist.size() == 2 and not radio.playlist[0].has("$type"), "Remote playlist wins")
	radio.playlist_tried["zz9"] = true   # no network in this test
	var listed := radio.playlist_episodes()
	check(listed.size() == 1 and listed[0].title == "Other" and listed[0].url == "https://own.example/x.mp3", "Foreign MP3 entry is playable")
	var rss := '<?xml version="1.0"?><rss version="2.0"><channel><title>WP</title><item><title>From ids</title><guid isPermaLink="false">%szz9</guid><source url="https://x">She Rides</source><pubDate>Fri, 11 Dec 2026 18:00:00 +0000</pubDate><enclosure url="https://cdn.example/zz9.mp3" type="audio/mpeg"/></item></channel></rss>' % Feed.WP_GUID
	radio._playlist_feed_done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), rss.to_utf8_buffer())
	listed = radio.playlist_episodes()
	check(listed.size() == 2 and listed[0].title == "From ids" and listed[0].id == (Feed.WP_GUID + "zz9").sha256_text(), "WielerPraat entry resolved through the ids feed: %s" % [listed.map(func(e): return e.title)])
	page = Page.new()
	page.hide()
	root.add_child(page)
	page.radio.private_state.configure("did:plc:page", {})
	page.radio.library.assign([fresh, own])
	page.radio.playlist.assign([radio.playlist_entry(own), radio.playlist_entry(fresh)])
	page._rebuild()
	page.channels.select(page.channel_ids.find("playlist"))
	page._filter()
	check(page.shown.map(func(e): return e.id) == [own.id, fresh.id], "Playlist channel keeps playlist order")
	page._toggle_playlist(own)
	check(not page.radio.in_playlist(own.id), "Row button removes from playlist")
	page.queue_free()

	# WielerPraat's OPML list of every show: tiles, language chips and channels for shows
	# without a recent episode; opening one loads its own feed.
	var opml := '<?xml version="1.0" encoding="UTF-8"?><opml version="2.0"><head><title>WP</title></head><body>' + \
		'<outline type="rss" text="Kopstukken &amp; Co" title="Kopstukken &amp; Co" xmlUrl="%skopstukken-co" imageUrl="https://img.example/k.jpg" language="nl" latestEpisode="Wed, 16 Dec 2026 05:00:00 +0000" latestEpisodeTitle="Laatste" episodes="120" showId="%s"/>' % [Feed.SHOW_FEED, "a".repeat(64)] + \
		'<outline type="rss" text="Ciclismo a Fondo" xmlUrl="%sciclismo-a-fondo" language="es" latestEpisode="Tue, 01 Sep 2026 10:00:00 +0000" episodes="7"/>' % Feed.SHOW_FEED + \
		'<outline type="rss" text="Elders" xmlUrl="https://example.test/rss"/><outline text="Map"/></body></opml>'
	var shows := Feed.parse_directory(opml.to_utf8_buffer())
	check(shows.size() == 2, "Only WielerPraat show feeds from the OPML list: %d" % shows.size())
	check(shows[0].name == "Kopstukken & Co" and shows[0].art == "https://img.example/k.jpg" and shows[0].language == "nl" and shows[0].episodes == 120 and shows[0].latest == 1797397200 and shows[0].latest_title == "Laatste", "OPML attributes: %s" % [shows[0]])
	check(shows[1].art == "" and shows[1].language == "es" and shows[1].latest_title == "", "Missing OPML attributes stay empty")
	page = Page.new()
	page.hide()
	root.add_child(page)
	page.radio.storage_root = data_dir.path_join("dir")
	DirAccess.make_dir_recursive_absolute(page.radio.storage_root)
	page.radio.private_state.configure("did:plc:dir", {})
	page.radio.library.assign([episode("k1", "Kopstukken & Co", Feed.WIELERPRAAT, "Wed, 16 Dec 2026 05:00:00 +0000")])
	page.radio._directory_done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), opml.to_utf8_buffer())
	check(page.radio.directory.size() == 2, "Show list kept")
	check(page.channel_ids.has("show:Ciclismo a Fondo"), "A show without recent episodes is a channel")
	var names := page._all_shows().map(func(e): return e.name)
	check(names == ["Kopstukken & Co", "Ciclismo a Fondo"], "Every show once, newest first: %s" % [names])
	check(page.shows_grid.get_children().filter(func(c): return not c.is_queued_for_deletion()).size() == 2, "A tile per show")
	var chips := page.lang_row.get_children().filter(func(c): return not c.is_queued_for_deletion()).map(func(c): return c.text)
	check(chips.has("ES") and chips.has("NL"), "Language chips from the show list: %s" % [chips])
	page._set_language("es")
	check(page.shows_grid.get_children().filter(func(c): return not c.is_queued_for_deletion()).size() == 1, "Language filter on the show list")
	page._set_language("all")
	# Opening the show loads its own feed; the episodes join the library.
	page.radio.browse_request.cancel_request()
	page.radio.browse_show("Ciclismo a Fondo")
	check(page.radio.browsing == "Ciclismo a Fondo", "Opening an unlisted show loads its feed")
	page.radio.browse_request.cancel_request()
	var show_rss := '<?xml version="1.0"?><rss version="2.0"><channel><title>WP</title><item><title>Oud</title><guid isPermaLink="false">%sc01</guid><source url="https://x">Ciclismo a Fondo</source><pubDate>Tue, 01 Sep 2026 10:00:00 +0000</pubDate><dc:language>es</dc:language><enclosure url="https://cdn.example/c01.mp3" type="audio/mpeg"/></item></channel></rss>' % Feed.WP_GUID
	page.radio._browse_done(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), show_rss.to_utf8_buffer())
	page._choose_channel("show:Ciclismo a Fondo")
	check(page.shown.size() == 1 and page.shown[0].title == "Oud", "Browsed show lists its episodes")
	check(page.radio.browsed.has(Feed.SHOW_FEED + "ciclismo-a-fondo") and page.radio.browsing.is_empty(), "Browsed once per session")
	# A refresh keeps the browsed show; without progress it is not saved in the library.
	page.radio.save()
	var reloaded := Manager.new()
	reloaded.storage_root = page.radio.storage_root
	reloaded._load()
	check(reloaded.directory.size() == 2, "Show list survives a restart")
	check(not reloaded.library.any(func(e): return e.title == "Oud"), "Browsed episodes without progress are not kept")
	reloaded.free()
	page.queue_free()
	radio._remove_feed_local(since_url)
	check(not radio.show_since.has("she-rides") and not radio.completed(edge), "Start date ends with its feed")
	radio.queue_free()
	await process_frame
	print("RADIO_WIELERPRAAT failures=", failures)
	quit(1 if failures else 0)
