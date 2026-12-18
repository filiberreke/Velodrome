extends VBoxContainer
## Standalone radio prototype. No gameplay HUD or cloud writes in phase 1.
signal back_requested
const Style := preload("res://menu_theme.gd")
const Manager := preload("res://radio_manager.gd")
# Editorial show selection; separate from each player’s personal favourites.
const CURATED_SHOWS := ["she rides", "la koers", "in de waaier", "de rode lantaarn"]
var radio: Node
var channels: OptionButton
var channel_ids: Array[String] = []
var channel_feeds: Dictionary = {}
var episodes: ItemList
var shown: Array[Dictionary] = []
var selected: Dictionary = {}
var search: LineEdit
var title_label: Label
var episode_info: Label
var now_playing: Label
var state_label: Label
var time_label: Label
var play_button: Button
var favourite_button: Button
var toggle_button: Button
var progress_slider: HSlider
var download_bar: ProgressBar
var volume_slider: HSlider
var continuous: CheckBox
var refresh_button: Button
var feed_input: LineEdit
var feed_picker: OptionButton
var remove_button: Button
var settings: VBoxContainer
var back_button: Button
var channel_button: Button
var first_open := true
var dragging := false

func _ready() -> void:
	name = "RadioPage"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)
	radio = Manager.new()
	add_child(radio)
	var header := _row(self)
	back_button = _button(header, "COMMON_BACK", func(): back_requested.emit())
	var credit := _label(header, "RADIO_CREDIT", 22)
	credit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_button = _button(header, "RADIO_REFRESH", func(): radio.refresh())
	_button(header, "COMMON_SETTINGS", func(): settings.visible = not settings.visible)
	settings = VBoxContainer.new()
	add_child(settings)
	var feeds_row := _row(settings)
	feed_input = LineEdit.new()
	feed_input.placeholder_text = "RADIO_FEED_URL"
	feed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feeds_row.add_child(feed_input)
	_button(feeds_row, "RADIO_ADD_FEED", _add_feed)
	feed_picker = OptionButton.new()
	feed_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_picker.fit_to_longest_item = false
	feed_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	feeds_row.add_child(feed_picker)
	feed_picker.item_selected.connect(func(_index): _update_remove())
	remove_button = _button(feeds_row, "RADIO_REMOVE_FEED", _remove_feed)
	settings.hide()
	var filters := _row(self)
	channels = OptionButton.new()
	channels.custom_minimum_size.x = 340
	channels.fit_to_longest_item = false
	channels.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	channels.item_selected.connect(func(_index): _filter())
	filters.add_child(channels)
	search = LineEdit.new()
	search.placeholder_text = "RADIO_SEARCH"
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(func(_value): _filter())
	filters.add_child(search)
	continuous = CheckBox.new()
	continuous.text = "RADIO_CONTINUOUS"
	continuous.button_pressed = radio.continuous
	continuous.toggled.connect(func(value): radio.set_continuous(value))
	filters.add_child(continuous)
	channel_button = _button(filters, "RADIO_PLAY_CHANNEL", _play_channel)
	var body := _row(self)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	episodes = ItemList.new()
	episodes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	episodes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	episodes.add_theme_constant_override("v_separation", 14)
	episodes.add_theme_font_size_override("font_size", 22)
	episodes.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	episodes.item_selected.connect(_select)
	episodes.item_activated.connect(func(index): _select(index); _play_selected())
	body.add_child(episodes)
	var detail_panel := PanelContainer.new()
	detail_panel.custom_minimum_size.x = 480
	detail_panel.add_theme_stylebox_override("panel", Style.panel(Style.PAPER, Style.LINE, 14, 22))
	body.add_child(detail_panel)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 14)
	detail_panel.add_child(details)
	title_label = _label(details, "RADIO_SELECT_EPISODE", 30)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.custom_minimum_size.x = 420
	title_label.max_lines_visible = 3
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	episode_info = _label(details, "", 21)
	episode_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	episode_info.max_lines_visible = 4
	episode_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	play_button = _button(details, "RADIO_LISTEN", _play_selected)
	Style.primary(play_button)
	favourite_button = _button(details, "RADIO_FAVOURITE", func():
		if not selected.is_empty(): radio.toggle_favourite(selected))
	var player_panel := PanelContainer.new()
	player_panel.add_theme_stylebox_override("panel", Style.panel(Style.ICE, Style.LINE, 14, 16))
	add_child(player_panel)
	var player_box := VBoxContainer.new()
	player_box.add_theme_constant_override("separation", 8)
	player_panel.add_child(player_box)
	now_playing = _label(player_box, "RADIO_NOT_PLAYING", 23)
	now_playing.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	state_label = _label(player_box, "", 18)
	download_bar = ProgressBar.new()
	download_bar.max_value = 100
	download_bar.show_percentage = true
	player_box.add_child(download_bar)
	var timeline := _row(player_box)
	progress_slider = HSlider.new()
	progress_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_slider.step = 0.1
	progress_slider.drag_started.connect(func(): dragging = true)
	progress_slider.drag_ended.connect(func(changed):
		dragging = false
		if changed: radio.seek(progress_slider.value))
	progress_slider.value_changed.connect(func(value):
		if not dragging and progress_slider.has_focus(): radio.seek(value))
	timeline.add_child(progress_slider)
	time_label = _label(timeline, "0:00 / 0:00", 18)
	var controls := _row(player_box)
	_button(controls, "−15 s", func(): radio.seek(radio.position() - 15.0))
	toggle_button = _button(controls, "RADIO_PLAY", func(): radio.toggle())
	_button(controls, "+30 s", func(): radio.seek(radio.position() + 30.0))
	_button(controls, "RADIO_STOP", func(): radio.stop())
	controls.add_spacer(false)
	_label(controls, "RADIO_VOLUME", 19)
	volume_slider = HSlider.new()
	volume_slider.custom_minimum_size.x = 150
	volume_slider.max_value = 1.0
	volume_slider.step = 0.05
	volume_slider.value = radio.volume
	volume_slider.value_changed.connect(func(value): radio.set_volume(value))
	controls.add_child(volume_slider)
	radio.library_changed.connect(_rebuild)
	radio.state_changed.connect(_update_player)
	visibility_changed.connect(_visibility)
	_rebuild()
	_update_player()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready(): _rebuild()

func _row(parent: Container) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	return row

func _button(parent: Container, caption: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.custom_minimum_size.y = 48
	btn.pressed.connect(action)
	parent.add_child(btn)
	return btn

func _label(parent: Container, caption: String, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.text = caption
	lbl.add_theme_font_size_override("font_size", font_size)
	parent.add_child(lbl)
	return lbl

func _visibility() -> void:
	if not is_visible_in_tree():
		# Phase 1 must not play audio in races/training or after logout.
		radio.stop()
	elif first_open or radio.media_feed_dirty:
		first_open = false
		radio.refresh()

func _add_feed() -> void:
	if radio.add_feed(feed_input.text):
		feed_input.clear()
		_rebuild()
	else:
		state_label.text = "RADIO_INVALID_FEED"

func _remove_feed() -> void:
	var index := feed_picker.selected
	if index > 0 and index < radio.feeds.size():
		radio.remove_feed(radio.feeds[index])

func _update_remove() -> void:
	remove_button.disabled = feed_picker.selected <= 0

func _rebuild() -> void:
	var previous: String = channel_ids[channels.selected] if channels.selected >= 0 and channels.selected < channel_ids.size() else "all"
	channels.clear()
	channel_ids.clear()
	channel_feeds.clear()
	for entry in [["all", "RADIO_ALL"], ["curated", "Vélodrome’s Favourites"], ["mine", "RADIO_MY_FAVOURITES"], ["lang:nl", "RADIO_DUTCH"], ["lang:en", "RADIO_ENGLISH"], ["lang:fr", "RADIO_FRENCH"]]:
		_add_channel(entry[0], tr(entry[1]))
	for episode in radio.library:
		var show: String = episode.get("show", "")
		if not show.is_empty() and not channel_feeds.has(show):
			channel_feeds[show] = true
			_add_channel("show:" + show, show)
	channels.select(maxi(0, channel_ids.find(previous)))
	feed_picker.clear()
	for url in radio.feeds: feed_picker.add_item("WielerPraat" if url == preload("res://radio_feed.gd").WIELERPRAAT else url)
	_update_remove()
	_filter()

func _add_channel(id: String, caption: String) -> void:
	channel_ids.append(id)
	channels.add_item(caption)

func _filter() -> void:
	var id := channel_ids[channels.selected] if channels.selected >= 0 else "all"
	var old: String = selected.get("id", "")
	shown.clear()
	episodes.clear()
	var seen := {}
	for episode in radio.library:
		if seen.has(episode.id): continue
		if id == "curated" and not CURATED_SHOWS.has(str(episode.get("show", "")).strip_edges().to_lower()): continue
		if id == "mine" and not radio.favourites.has(episode.id): continue
		if id.begins_with("lang:") and not str(episode.language).begins_with(id.trim_prefix("lang:")): continue
		if id.begins_with("show:") and episode.show != id.trim_prefix("show:"): continue
		if not search.text.is_empty() and not (str(episode.title) + " " + str(episode.show)).to_lower().contains(search.text.to_lower()): continue
		seen[episode.id] = true
		shown.append(episode)
		var marker := "✓ " if radio.progress.get(episode.id, {}).get("completed", false) else ("↓ " if radio.cached(episode) else "")
		var caption := marker + str(episode.title) + "  ·  " + str(episode.show)
		episodes.add_item(caption)
	selected = {}
	for i in shown.size():
		if shown[i].id == old:
			episodes.select(i)
			selected = shown[i]
			break
	channel_button.disabled = shown.is_empty()
	_update_selection()
	if shown.is_empty():
		title_label.text = "RADIO_EMPTY"

func _select(index: int) -> void:
	if index < 0 or index >= shown.size(): return
	selected = shown[index]
	_update_selection()

func _update_selection() -> void:
	play_button.disabled = selected.is_empty()
	favourite_button.disabled = selected.is_empty()
	if selected.is_empty():
		title_label.text = "RADIO_SELECT_EPISODE"
		title_label.tooltip_text = ""
		episode_info.text = ""
		return
	title_label.text = str(selected.title)
	title_label.tooltip_text = str(selected.title)
	var info: Dictionary = radio.progress.get(selected.id, {})
	episode_info.text = "%s\n%s\n%s" % [selected.show, _time(float(selected.duration)), tr("RADIO_COMPLETED") if info.get("completed", false) else (tr("RADIO_RESUME_AT") % _time(float(info.get("position", 0.0))))]
	play_button.text = "RADIO_PLAY" if radio.cached(selected) else "RADIO_LISTEN"
	favourite_button.text = "RADIO_UNFAVOURITE" if radio.favourites.has(selected.id) else "RADIO_FAVOURITE"

func _play_selected() -> void:
	if selected.is_empty(): return
	radio.select_episode(selected, shown.duplicate())

func _play_channel() -> void:
	if shown.is_empty(): return
	continuous.button_pressed = true
	var start := shown[0]
	for episode in shown:
		if not radio.progress.get(episode.id, {}).get("completed", false):
			start = episode
			break
	radio.select_episode(start, shown.duplicate())

func _update_player() -> void:
	if radio == null: return
	continuous.set_pressed_no_signal(radio.continuous)
	volume_slider.set_value_no_signal(radio.volume)
	refresh_button.disabled = radio.refreshing
	toggle_button.disabled = radio.current.is_empty() or radio.downloading
	toggle_button.text = "RADIO_PAUSE" if radio.player.playing and not radio.player.stream_paused else "RADIO_PLAY"
	now_playing.text = "RADIO_NOT_PLAYING" if radio.current.is_empty() else str(radio.current.title)
	var sync_text: String = {"MissingPermission": "RADIO_SYNC_PERMISSION", "Ready": "RADIO_SYNC_READY", "Pending": "RADIO_SYNC_PENDING"}.get(radio.media_status, "RADIO_SYNC_LOCAL" if not radio.media_status.is_empty() else "")
	state_label.text = radio.status if not radio.status.is_empty() else ("RADIO_REFRESHING" if radio.refreshing else sync_text)
	download_bar.visible = radio.downloading
	progress_slider.editable = radio.player.playing or radio.player.stream_paused
	# Refresh downloaded/listened markers without rebuilding or stealing focus.
	for i in shown.size():
		var episode := shown[i]
		var marker := "✓ " if radio.progress.get(episode.id, {}).get("completed", false) else ("↓ " if radio.cached(episode) else "")
		episodes.set_item_text(i, marker + str(episode.title) + "  ·  " + str(episode.show))
	_update_selection()

func _process(_delta: float) -> void:
	if not is_visible_in_tree() or radio == null: return
	if radio.downloading:
		var total: int = radio.media_request.get_body_size()
		var received: int = radio.media_request.get_downloaded_bytes()
		download_bar.value = 100.0 * received / total if total > 0 else 0.0
		state_label.text = tr("RADIO_DOWNLOADING") + " · %.1f MB" % (received / 1048576.0)
	if not dragging:
		progress_slider.max_value = maxf(radio.length(), 1.0)
		progress_slider.set_value_no_signal(radio.position())
	time_label.text = "%s / %s" % [_time(progress_slider.value), _time(radio.length())]

func _time(seconds: float) -> String:
	var total := maxi(0, int(seconds))
	return "%d:%02d:%02d" % [total / 3600, (total % 3600) / 60, total % 60] if total >= 3600 else "%d:%02d" % [total / 60, total % 60]
