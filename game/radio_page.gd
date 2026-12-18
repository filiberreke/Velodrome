extends VBoxContainer
## Vélodrome Radio page: the editors' favourites, the newest episodes, the
## podcasts the player follows and every podcast, with the player along the bottom.
## Playback keeps going when the page closes; radio_dock.gd shows it everywhere.
signal back_requested
const Style := preload("res://menu_theme.gd")
const Manager := preload("res://radio_manager.gd")
const Cover := preload("res://radio_cover.gd")
const MIC := preload("res://assets/radio/wielerpraat-mic.png")
# Editorial show selection; separate from each player’s personal favourites.
const CURATED_SHOWS := ["she rides", "la koers", "in de waaier", "de rode lantaarn"]
const WP_BLUE := Color("0a58b3")
const ORANGE := Color("ff6600")
const NEW_DAYS := 7
var radio: Node
var channels: OptionButton
var channel_ids: Array[String] = []
var channel_feeds: Dictionary = {}
## Feed URLs in the order of feed_picker (WielerPraat show feeds are not listed:
## their episodes are already in the WielerPraat feed and they are managed there).
var picker_urls: Array[String] = []
const RadioFeed := preload("res://radio_feed.gd")
## Marks a show from the player's own RSS feed (instead of the heart).
const CUSTOM_ICON := '<path d="M5 11a8 8 0 0 1 8 8M5 5a14 14 0 0 1 14 14" fill="none" stroke="#ff6600" stroke-width="2.6" stroke-linecap="round"/><circle cx="6" cy="18" r="2" fill="#ff6600"/>'
const PLAYLIST_ADD := '<path d="M4 6h12M4 11h12M4 16h7" fill="none" stroke="#0a1b49" stroke-width="2" stroke-linecap="round"/><path d="M18 13v7M14.5 16.5h7" fill="none" stroke="#0a1b49" stroke-width="2" stroke-linecap="round"/>'
const PLAYLIST_ON := '<path d="M4 6h12M4 11h12M4 16h7" fill="none" stroke="#0a1b49" stroke-width="2" stroke-linecap="round"/><path d="M14 16.5l2.4 2.4 4.6-5" fill="none" stroke="#ff6600" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>'
const CUSTOM_BADGE := '<circle cx="12" cy="12" r="11" fill="#ffffff" stroke="#0a1b49" stroke-width="2"/><path d="M8 12.5a4.5 4.5 0 0 1 4.5 4.5M8 8.5a8.5 8.5 0 0 1 8.5 8.5" fill="none" stroke="#ff6600" stroke-width="2" stroke-linecap="round"/><circle cx="8.8" cy="16.2" r="1.3" fill="#ff6600"/>'
var shown: Array[Dictionary] = []
var selected: Dictionary = {}
var search: LineEdit
var now_playing: Label
var now_show: Label
var now_cover: Control
var state_label: Label
var time_label: Label
var toggle_button: Button
var progress_slider: HSlider
var download_bar: ProgressBar
var volume_slider: HSlider
var continuous: CheckButton
var refresh_button: Button
var feed_input: LineEdit
var feed_picker: OptionButton
var remove_button: Button
var settings: VBoxContainer
var back_button: Button
var channel_button: Button
var follow_button: Button
var latest_rows: VBoxContainer
var latest_title: Label
var favourite_cards: HBoxContainer
var favourites_empty: Label
var mine_rows: VBoxContainer
var mine_count: Label
var shows_grid: GridContainer
var first_open := true
var dragging := false

func _ready() -> void:
	name = "RadioPage"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)
	radio = Manager.new()
	add_child(radio)
	_build_header()
	_build_settings()
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	add_child(body)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 18)
	body.add_child(left)
	_build_favourites(left)
	_build_latest(left)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 470
	right.add_theme_constant_override("separation", 18)
	body.add_child(right)
	_build_mine(right)
	_build_shows(right)
	_build_player()
	radio.library_changed.connect(_rebuild)
	radio.state_changed.connect(_update_player)
	visibility_changed.connect(_visibility)
	_rebuild()
	_update_player()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready(): _rebuild()

# ---------------------------------------------------------------- building blocks

func _row(parent: Container, gap := 12) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	return row

func _button(parent: Container, caption: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = caption
	btn.custom_minimum_size.y = 48
	btn.pressed.connect(action)
	parent.add_child(btn)
	return btn

func _label(parent: Container, caption: String, font_size: int, colour := Style.NAVY, display := false) -> Label:
	var lbl := Label.new()
	lbl.text = caption
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", colour)
	if display: lbl.add_theme_font_override("font", Style.display())
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl

func _data_label(parent: Container, font_size: int, colour := Style.NAVY, display := false) -> Label:
	var lbl := _label(parent, "", font_size, colour, display)
	lbl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.clip_text = true
	return lbl

func _card(parent: Container, fill := Style.PAPER, rim := Style.NAVY, rim_width := 3, padding := 16) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.logo_card(fill, rim, rim_width, Style.LOGO_BLUE if rim != Style.TRACK_GOLD else Style.NAVY, 18, 6, padding))
	parent.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	panel.add_child(stack)
	return stack

func _section_head(parent: Container, caption: String, mark: String, colour := Style.NAVY, mark_colour := Style.LOGO_BLUE) -> HBoxContainer:
	var head := _row(parent, 10)
	var icon := TextureRect.new()
	icon.texture = Style.icon(mark, mark_colour)
	icon.custom_minimum_size = Vector2(28, 28)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(icon)
	_label(head, caption, 26, colour, true)
	return head

func _cover(parent: Container, side: float, episode: Dictionary) -> Control:
	var cover := Cover.new()
	cover.custom_minimum_size = Vector2(side, side)
	cover.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(cover)
	cover.setup(str(episode.get("show", "")), str(episode.get("art", "")), radio.art)
	return cover

func _round(fill: Color, radius: int, rim := Color.TRANSPARENT, rim_width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.border_color = rim
	box.set_border_width_all(rim_width)
	box.anti_aliasing = true
	return box

func _play_disc(parent: Container, side: float, fill: Color, glyph: Color) -> Button:
	var disc := Button.new()
	disc.custom_minimum_size = Vector2(side, side)
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	disc.icon = preload("res://radio_dock.gd").svg(preload("res://radio_dock.gd").PLAY % glyph.to_html(false), int(side * 0.4))
	disc.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	disc.add_theme_stylebox_override("normal", _round(fill, int(side / 2), Style.NAVY, 3))
	for state in ["hover", "pressed", "focus"]: disc.add_theme_stylebox_override(state, _round(fill.lightened(0.2), int(side / 2), Style.TRACK_GOLD, 3))
	disc.tooltip_text = "RADIO_PLAY"
	parent.add_child(disc)
	return disc

func _build_header() -> void:
	var header := _row(self, 14)
	back_button = _button(header, "COMMON_BACK", func(): back_requested.emit())
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", Style.logo_card(WP_BLUE, Style.NAVY, 3, Style.LOGO_BLUE, 12, 4, 6))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(badge)
	var mic := TextureRect.new()
	mic.texture = MIC
	mic.custom_minimum_size = Vector2(38, 38)
	mic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.add_child(mic)
	var credit := VBoxContainer.new()
	credit.alignment = BoxContainer.ALIGNMENT_CENTER
	credit.add_theme_constant_override("separation", -2)
	credit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(credit)
	_label(credit, "RADIO_TILE_HINT", 20, Style.NAVY, true)
	_label(credit, "RADIO_CREDIT", 15, Color("c4520a"))
	channels = OptionButton.new()
	channels.custom_minimum_size = Vector2(300, 48)
	channels.fit_to_longest_item = false
	channels.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	channels.item_selected.connect(func(_index): _filter())
	header.add_child(channels)
	search = LineEdit.new()
	search.placeholder_text = "RADIO_SEARCH"
	search.custom_minimum_size = Vector2(360, 48)
	search.right_icon = Style.icon('<circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/>', Style.SLATE)
	search.text_changed.connect(func(_value): _filter())
	header.add_child(search)
	refresh_button = _button(header, "", func(): radio.refresh())
	refresh_button.icon = Style.icon('<path d="M20 11a8 8 0 1 0-2.3 5.7"/><path d="M20 4v7h-7"/>', Style.NAVY)
	refresh_button.tooltip_text = "RADIO_REFRESH"
	refresh_button.custom_minimum_size.x = 48
	var feeds := _button(header, "", func(): settings.visible = not settings.visible)
	feeds.icon = Style.icon('<path d="M5 11a8 8 0 0 1 8 8M5 5a14 14 0 0 1 14 14"/><circle cx="6" cy="18" r="1.6" fill="#0a1b49"/>', Style.NAVY)
	feeds.tooltip_text = "COMMON_SETTINGS"
	feeds.custom_minimum_size.x = 48

func _build_settings() -> void:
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

func _build_favourites(parent: Container) -> void:
	var section := _card(parent, Style.LOGO_BLUE, Style.TRACK_GOLD, 4, 16)
	var head := _section_head(section, "RADIO_EDITORS_FAVOURITES", '<path d="M12 2.8l2.8 5.9 6.4.8-4.7 4.4 1.2 6.4L12 17.2l-5.7 3.1 1.2-6.4L2.8 9.5l6.4-.8z" fill="#ffd064"/>', Color.WHITE, Style.NAVY)
	var title := head.get_child(1) as Label
	Style.logo_lettering(title, 8, 4)
	_label(head, "RADIO_EDITORS_PICK", 15, Style.ICE).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_spacer(false)
	var play_all := _button(head, "RADIO_PLAY_ALL", func(): _play_list(_curated_episodes()))
	Style.primary(play_all)
	favourite_cards = _row(section, 14)
	favourite_cards.custom_minimum_size.y = 132
	favourites_empty = _label(section, "RADIO_CURATED_EMPTY", 17, Style.ICE)

func _build_latest(parent: Container) -> void:
	var section := _card(parent)
	section.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	var head := _section_head(section, "RADIO_LATEST", '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>')
	latest_title = head.get_child(1) as Label
	head.add_spacer(false)
	# With one podcast selected, this adds it to (or removes it from) the favourites.
	follow_button = _button(head, "RADIO_FOLLOW_SHOW", func(): radio.toggle_show_favourite(channel_ids[channels.selected].trim_prefix("show:")))
	channel_button = _button(head, "RADIO_PLAY_CHANNEL", _play_channel)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 120
	section.add_child(scroll)
	latest_rows = VBoxContainer.new()
	latest_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	latest_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(latest_rows)

func _build_mine(parent: Container) -> void:
	var section := _card(parent)
	var head := _section_head(section, "RADIO_MY_FAVOURITES", '<path d="M12 20.5C5 15.8 2.5 12 2.5 8.6 2.5 5.8 4.7 3.5 7.4 3.5c1.9 0 3.5 1 4.6 2.6 1.1-1.6 2.7-2.6 4.6-2.6 2.7 0 4.9 2.3 4.9 5.1 0 3.4-2.5 7.2-9.5 11.9z" fill="#dc140c"/>', Style.NAVY, Style.NAVY)
	head.add_spacer(false)
	mine_count = _data_label(head, 16, Style.SLATE, true)
	mine_rows = VBoxContainer.new()
	mine_rows.add_theme_constant_override("separation", 6)
	section.add_child(mine_rows)

func _build_shows(parent: Container) -> void:
	var section := _card(parent)
	section.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	_section_head(section, "RADIO_ALL", '<rect x="3" y="3" width="7.5" height="7.5" rx="2"/><rect x="13.5" y="3" width="7.5" height="7.5" rx="2"/><rect x="3" y="13.5" width="7.5" height="7.5" rx="2"/><rect x="13.5" y="13.5" width="7.5" height="7.5" rx="2"/>')
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 110
	section.add_child(scroll)
	shows_grid = GridContainer.new()
	shows_grid.columns = 4
	shows_grid.add_theme_constant_override("h_separation", 12)
	shows_grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(shows_grid)

func _build_player() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.logo_card(Color("0d2560"), Style.NAVY, 3, Style.LOGO_BLUE, 18, 6, 14))
	add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	panel.add_child(stack)
	var row := _row(stack, 16)
	now_cover = Cover.new()
	now_cover.custom_minimum_size = Vector2(68, 68)
	row.add_child(now_cover)
	var copy := VBoxContainer.new()
	copy.custom_minimum_size.x = 330
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 0)
	row.add_child(copy)
	now_show = _data_label(copy, 14, Style.SKY, true)
	now_playing = _label(copy, "RADIO_NOT_PLAYING", 21, Color.WHITE, true)
	now_playing.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	now_playing.clip_text = true
	now_playing.custom_minimum_size.x = 330
	var dock := preload("res://radio_dock.gd")
	var back := _player_button(row, 46, '<g fill="none" stroke="#ffffff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 12a8 8 0 1 0 2.4-5.7"/><path d="M4 3.5V8h4.5"/></g><text x="12.2" y="15.4" text-anchor="middle" font-family="Arial" font-size="7.5" font-weight="700" fill="#ffffff">15</text>', func(): radio.seek(radio.position() - 15.0))
	back.tooltip_text = "−15 s"
	toggle_button = Button.new()
	toggle_button.custom_minimum_size = Vector2(62, 62)
	toggle_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toggle_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toggle_button.add_theme_stylebox_override("normal", _round(Style.TRACK_GOLD, 31, Style.NAVY, 3))
	for state in ["hover", "pressed", "focus"]: toggle_button.add_theme_stylebox_override(state, _round(Color("ffe08f"), 31, Color.WHITE, 3))
	toggle_button.add_theme_stylebox_override("disabled", _round(Color(Style.TRACK_GOLD, 0.45), 31, Style.NAVY, 3))
	toggle_button.pressed.connect(func(): radio.toggle())
	row.add_child(toggle_button)
	var ahead := _player_button(row, 46, '<g fill="none" stroke="#ffffff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 12a8 8 0 1 1-2.4-5.7"/><path d="M20 3.5V8h-4.5"/></g><text x="11.8" y="15.4" text-anchor="middle" font-family="Arial" font-size="7.5" font-weight="700" fill="#ffffff">30</text>', func(): radio.seek(radio.position() + 30.0))
	ahead.tooltip_text = "+30 s"
	var stop := _player_button(row, 46, '<rect x="6" y="6" width="12" height="12" rx="2" fill="#ffffff"/>', func(): radio.stop())
	stop.tooltip_text = "RADIO_STOP"
	progress_slider = HSlider.new()
	progress_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress_slider.step = 0.1
	_style_slider(progress_slider, ORANGE, 10, 22)
	progress_slider.drag_started.connect(func(): dragging = true)
	progress_slider.drag_ended.connect(func(changed):
		dragging = false
		if changed: radio.seek(progress_slider.value))
	progress_slider.value_changed.connect(func(value):
		if not dragging and progress_slider.has_focus(): radio.seek(value))
	row.add_child(progress_slider)
	time_label = _data_label(row, 17, Color("cfe8f7"), true)
	time_label.clip_text = false
	time_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	time_label.text = "0:00 / 0:00"
	var speaker := TextureRect.new()
	speaker.texture = dock.svg('<g fill="none" stroke="#6ecbf4" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M11 5L6 9H3v6h3l5 4z" fill="#6ecbf4"/><path d="M15.5 8.5a5 5 0 0 1 0 7M18.5 5.5a9 9 0 0 1 0 13"/></g>', 24)
	speaker.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	speaker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	speaker.tooltip_text = "RADIO_VOLUME"
	row.add_child(speaker)
	volume_slider = HSlider.new()
	volume_slider.custom_minimum_size.x = 120
	volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume_slider.max_value = 1.0
	volume_slider.step = 0.05
	volume_slider.value = radio.volume
	_style_slider(volume_slider, Style.SKY, 6, 16)
	volume_slider.value_changed.connect(func(value): radio.set_volume(value))
	row.add_child(volume_slider)
	continuous = CheckButton.new()
	continuous.text = "RADIO_CONTINUOUS"
	# The shared menu theme uses a pale fill for selected check buttons.
	# Pair each state with its own readable foreground on the dark player bar.
	continuous.add_theme_color_override("font_color", Style.ICE)
	continuous.add_theme_color_override("font_hover_color", Color.WHITE)
	continuous.add_theme_color_override("font_pressed_color", Style.NAVY)
	continuous.add_theme_color_override("font_hover_pressed_color", Style.NAVY)
	continuous.add_theme_color_override("font_focus_color", Style.ICE)
	continuous.add_theme_stylebox_override("hover", Style.panel(Style.NAVY.lightened(0.1), Color.TRANSPARENT, 8))
	continuous.add_theme_stylebox_override("pressed", Style.panel(Style.PALE, Color.TRANSPARENT, 8))
	continuous.add_theme_stylebox_override("hover_pressed", Style.panel(Style.ICE, Color.TRANSPARENT, 8))
	continuous.add_theme_icon_override("unchecked", Style.icon('<rect x="3" y="3" width="18" height="18" rx="4"/>', Style.ICE))
	continuous.button_pressed = radio.continuous
	continuous.toggled.connect(func(value): radio.set_continuous(value))
	row.add_child(continuous)
	var status_row := _row(stack, 12)
	state_label = _data_label(status_row, 15, Style.SKY)
	state_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	download_bar = ProgressBar.new()
	download_bar.max_value = 100
	download_bar.show_percentage = true
	download_bar.custom_minimum_size.x = 360
	status_row.add_child(download_bar)

func _player_button(parent: Container, side: float, markup: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(side, side)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.icon = preload("res://radio_dock.gd").svg(markup, 28)
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_stylebox_override("normal", _round(Color.TRANSPARENT, int(side / 2), Color(Style.SKY, 0.5), 2))
	for state in ["hover", "pressed", "focus"]: btn.add_theme_stylebox_override(state, _round(Color(Style.SKY, 0.22), int(side / 2), Style.TRACK_GOLD, 2))
	btn.pressed.connect(action)
	parent.add_child(btn)
	return btn

func _style_slider(slider: HSlider, fill: Color, thickness: int, grabber: int) -> void:
	var track := _round(Color(Style.SKY, 0.3), thickness / 2)
	track.content_margin_top = thickness / 2.0; track.content_margin_bottom = thickness / 2.0
	var done := _round(fill, thickness / 2)
	done.content_margin_top = thickness / 2.0; done.content_margin_bottom = thickness / 2.0
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", done)
	slider.add_theme_stylebox_override("grabber_area_highlight", done)
	var knob := preload("res://radio_dock.gd").svg('<circle cx="12" cy="12" r="9" fill="#ffffff" stroke="#0a1b49" stroke-width="3.5"/>', grabber)
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)

# ---------------------------------------------------------------- data

func _visibility() -> void:
	# Leaving the page no longer stops playback: the radio bar takes over.
	if is_visible_in_tree() and (first_open or radio.media_feed_dirty):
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
	if index >= 0 and index < picker_urls.size():
		radio.remove_feed(picker_urls[index])

func _update_remove() -> void:
	remove_button.disabled = picker_urls.is_empty() or feed_picker.selected < 0

static func published(episode: Dictionary) -> int:
	# RSS pubDate, e.g. "Mon, 15 Dec 2026 08:00:00 +0000" (time zone ignored).
	var parts := str(episode.get("pubDate", "")).strip_edges().replace(",", " ").split(" ", false)
	if parts.size() < 4: return 0
	var start := 1 if not parts[0].is_valid_int() else 0
	if parts.size() < start + 3: return 0
	var months := ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
	var month := months.find(parts[start + 1].left(3).to_lower()) + 1
	if month <= 0 or not parts[start].is_valid_int() or not parts[start + 2].is_valid_int(): return 0
	return int(Time.get_unix_time_from_datetime_dict({"year": int(parts[start + 2]), "month": month, "day": int(parts[start]), "hour": 12, "minute": 0, "second": 0}))

static func is_new(episode: Dictionary, progress: Dictionary) -> bool:
	var stamp := published(episode)
	return stamp > 0 and Time.get_unix_time_from_system() - stamp <= NEW_DAYS * 86400 and not progress.has(episode.get("id", ""))

func new_favourite_count() -> int:
	# The hub badge represents the player's followed shows, not the editorial
	# favourites or the whole catalog. Count a shared RSS episode only once.
	var seen := {}
	for episode in radio.library:
		if radio.favourite_show(str(episode.get("show", ""))) and is_new(episode, radio.progress):
			seen[episode.id] = true
	return seen.size()

func _day(episode: Dictionary) -> String:
	var stamp := published(episode)
	if stamp <= 0: return ""
	var today := int(Time.get_unix_time_from_system()) / 86400
	var day := stamp / 86400
	if day == today: return tr("RADIO_TODAY")
	if day == today - 1: return tr("RADIO_YESTERDAY")
	var date := Time.get_date_dict_from_unix_time(stamp)
	var months := ["jan", "feb", "mrt", "apr", "mei", "jun", "jul", "aug", "sep", "okt", "nov", "dec"] if TranslationServer.get_locale().begins_with("nl") else ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%d %s" % [date.day, months[date.month - 1]]

func _curated_episodes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for episode in radio.library:
		if CURATED_SHOWS.has(str(episode.get("show", "")).strip_edges().to_lower()): result.append(episode)
	return result

func _rebuild() -> void:
	var previous: String = channel_ids[channels.selected] if channels.selected >= 0 and channels.selected < channel_ids.size() else "all"
	channels.clear()
	channel_ids.clear()
	channel_feeds.clear()
	for entry in [["all", "RADIO_ALL"], ["curated", "RADIO_EDITORS_FAVOURITES"], ["mine", "RADIO_MY_FAVOURITES"], ["playlist", "RADIO_PLAYLIST"], ["lang:nl", "RADIO_DUTCH"], ["lang:en", "RADIO_ENGLISH"], ["lang:fr", "RADIO_FRENCH"]]:
		_add_channel(entry[0], tr(entry[1]))
	for episode in radio.library:
		var show: String = episode.get("show", "")
		if not show.is_empty() and not channel_feeds.has(show):
			channel_feeds[show] = episode
			_add_channel("show:" + show, show)
	channels.select(maxi(0, channel_ids.find(previous)))
	feed_picker.clear()
	picker_urls.clear()
	# Feed settings list only the player's own feeds; WielerPraat feeds are built in
	# or managed on WielerPraat (show feeds with a start date).
	for url in radio.feeds:
		if not radio.custom_feed(url): continue
		picker_urls.append(url)
		feed_picker.add_item(url)
	if picker_urls.is_empty():
		feed_picker.add_item(tr("RADIO_NO_CUSTOM_FEEDS"))
		feed_picker.set_item_disabled(0, true)
	_update_remove()
	_build_favourite_cards()
	_build_mine_rows()
	_build_show_grid()
	_filter()

func _add_channel(id: String, caption: String) -> void:
	channel_ids.append(id)
	channels.add_item(caption)

func _choose_channel(id: String) -> void:
	var index := channel_ids.find(id)
	if index >= 0:
		channels.select(index)
		_filter()

func _filter() -> void:
	var id := channel_ids[channels.selected] if channels.selected >= 0 else "all"
	var old: String = selected.get("id", "")
	shown.clear()
	var seen := {}
	# The playlist keeps its own order (not sorted by date) and may hold episodes outside the library.
	var source: Array[Dictionary] = radio.playlist_episodes() if id == "playlist" else radio.library
	for episode in source:
		if seen.has(episode.id): continue
		if id == "curated" and not CURATED_SHOWS.has(str(episode.get("show", "")).strip_edges().to_lower()): continue
		if id == "mine" and not radio.favourite_show(str(episode.get("show", ""))): continue
		if id.begins_with("lang:") and not str(episode.language).begins_with(id.trim_prefix("lang:")): continue
		if id.begins_with("show:") and episode.show != id.trim_prefix("show:"): continue
		if not search.text.is_empty() and not (str(episode.title) + " " + str(episode.show)).to_lower().contains(search.text.to_lower()): continue
		seen[episode.id] = true
		shown.append(episode)
	if id != "playlist" and shown.size() > 1 and published(shown[0]) > 0:
		shown.sort_custom(func(a, b): return published(a) > published(b))
	selected = {}
	for episode in shown:
		if episode.id == old: selected = episode
	latest_title.text = tr("RADIO_LATEST") if id == "all" and search.text.is_empty() else channels.get_item_text(channels.selected)
	channel_button.disabled = shown.is_empty()
	follow_button.visible = id.begins_with("show:") and not radio.custom_show(id.trim_prefix("show:"))
	if follow_button.visible:
		var loved: bool = radio.favourite_show(id.trim_prefix("show:"))
		follow_button.text = "RADIO_UNFOLLOW_SHOW" if loved else "RADIO_FOLLOW_SHOW"
		follow_button.icon = preload("res://radio_dock.gd").svg('<path d="M12 20.5C5 15.8 2.5 12 2.5 8.6 2.5 5.8 4.7 3.5 7.4 3.5c1.9 0 3.5 1 4.6 2.6 1.1-1.6 2.7-2.6 4.6-2.6 2.7 0 4.9 2.3 4.9 5.1 0 3.4-2.5 7.2-9.5 11.9z" fill="%s" stroke="#dc140c" stroke-width="2" stroke-linejoin="round"/>' % ("#dc140c" if loved else "none"), 20)
	_build_latest_rows()

func _build_latest_rows() -> void:
	for child in latest_rows.get_children(): child.queue_free()
	if shown.is_empty():
		_label(latest_rows, "RADIO_EMPTY", 18, Style.SLATE)
		return
	for i in mini(shown.size(), 60):
		latest_rows.add_child(_episode_row(shown[i], i))

func _episode_row(episode: Dictionary, index: int) -> Button:
	var row := Button.new()
	row.custom_minimum_size.y = 64
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var playing_now: bool = radio.current.get("id", "") == episode.id
	row.add_theme_stylebox_override("normal", _round(Style.ICE if playing_now else Color(Style.ICE, 0.0), 12))
	for state in ["hover", "focus", "pressed"]: row.add_theme_stylebox_override(state, _round(Style.ICE, 12, Style.TRACK_GOLD if state == "focus" else Style.ICE, 3 if state == "focus" else 0))
	row.tooltip_text = str(episode.title)
	row.pressed.connect(func(): _select(index); _play_selected())
	var line := HBoxContainer.new()
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 8; line.offset_right = -8
	line.add_theme_constant_override("separation", 14)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	_cover(line, 50, episode)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 0)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(copy)
	_data_label(copy, 13, Style.SLATE, true).text = str(episode.show).to_upper()
	_data_label(copy, 18, Style.NAVY).text = str(episode.title)
	var info: Dictionary = radio.progress.get(episode.id, {})
	var chip_text := ""
	var chip := Style.TRACK_GOLD
	if radio.completed(episode): chip_text = tr("RADIO_COMPLETED"); chip = Color("e5f6ec")
	elif float(info.get("position", 0.0)) > 0.0: chip_text = tr("RADIO_RESUME_AT") % _clock(float(info.get("position", 0.0))); chip = Style.ICE
	elif radio.downloading and playing_now: chip_text = tr("RADIO_DOWNLOADING")
	elif is_new(episode, radio.progress): chip_text = tr("RADIO_NEW").to_upper()
	elif radio.cached(episode): chip_text = "↓"; chip = Style.ICE
	if not chip_text.is_empty():
		var tag := _data_label(line, 13, Style.NAVY if chip == Style.TRACK_GOLD else (Color("2a8a55") if chip == Color("e5f6ec") else Style.LOGO_BLUE), chip == Style.TRACK_GOLD)
		tag.text = chip_text
		tag.clip_text = false
		tag.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var skin := _round(chip, 7, Style.NAVY if chip == Style.TRACK_GOLD else Color.TRANSPARENT, 2 if chip == Style.TRACK_GOLD else 0)
		skin.content_margin_left = 8; skin.content_margin_right = 8; skin.content_margin_top = 1; skin.content_margin_bottom = 1
		tag.add_theme_stylebox_override("normal", skin)
	var day := _data_label(line, 15, Style.SLATE)
	day.text = _day(episode)
	day.custom_minimum_size.x = 84
	var length := _data_label(line, 15, Style.SLATE, true)
	length.text = _clock(float(episode.get("duration", 0))) if int(episode.get("duration", 0)) > 0 else ""
	length.custom_minimum_size.x = 64
	length.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if radio.custom_show(str(episode.get("show", ""))):
		var custom := TextureRect.new()
		custom.texture = preload("res://radio_dock.gd").svg(CUSTOM_ICON, 20)
		custom.custom_minimum_size = Vector2(42, 42)
		custom.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		custom.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		custom.tooltip_text = "RADIO_CUSTOM_FEED"
		custom.mouse_filter = Control.MOUSE_FILTER_PASS
		line.add_child(custom)
	var listed: bool = radio.in_playlist(str(episode.id))
	var add := Button.new()
	add.custom_minimum_size = Vector2(42, 42)
	add.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add.focus_mode = Control.FOCUS_NONE
	add.icon = preload("res://radio_dock.gd").svg(PLAYLIST_ON if listed else PLAYLIST_ADD, 20)
	add.tooltip_text = "RADIO_REMOVE_FROM_PLAYLIST" if listed else "RADIO_ADD_TO_PLAYLIST"
	add.add_theme_stylebox_override("normal", _round(Color.TRANSPARENT, 10, Color("cfe8f7"), 2))
	add.add_theme_stylebox_override("hover", _round(Color.WHITE, 10, Color("cfe8f7"), 2))
	add.add_theme_stylebox_override("pressed", _round(Color.WHITE, 10, Color("cfe8f7"), 2))
	add.pressed.connect(func(): _toggle_playlist(episode))
	add.mouse_filter = Control.MOUSE_FILTER_STOP
	line.add_child(add)
	var heart := Button.new()
	heart.visible = not radio.custom_show(str(episode.get("show", "")))
	heart.custom_minimum_size = Vector2(42, 42)
	heart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heart.focus_mode = Control.FOCUS_NONE
	var loved: bool = radio.favourite_show(str(episode.get("show", "")))
	heart.icon = preload("res://radio_dock.gd").svg('<path d="M12 20.5C5 15.8 2.5 12 2.5 8.6 2.5 5.8 4.7 3.5 7.4 3.5c1.9 0 3.5 1 4.6 2.6 1.1-1.6 2.7-2.6 4.6-2.6 2.7 0 4.9 2.3 4.9 5.1 0 3.4-2.5 7.2-9.5 11.9z" fill="%s" stroke="#dc140c" stroke-width="2" stroke-linejoin="round"/>' % ("#dc140c" if loved else "none"), 20)
	heart.tooltip_text = "RADIO_UNFOLLOW_SHOW" if loved else "RADIO_FOLLOW_SHOW"
	heart.add_theme_stylebox_override("normal", _round(Color.TRANSPARENT, 10, Color("cfe8f7"), 2))
	heart.add_theme_stylebox_override("hover", _round(Color.WHITE, 10, Color("cfe8f7"), 2))
	heart.add_theme_stylebox_override("pressed", _round(Color.WHITE, 10, Color("cfe8f7"), 2))
	heart.pressed.connect(func(): radio.toggle_show_favourite(str(episode.get("show", ""))))
	heart.mouse_filter = Control.MOUSE_FILTER_STOP
	line.add_child(heart)
	var play := TextureRect.new()
	play.texture = preload("res://radio_dock.gd").svg('<circle cx="12" cy="12" r="11" fill="#0a1b49"/>' + ('<rect x="8" y="7" width="3" height="10" fill="#ffd064"/><rect x="13" y="7" width="3" height="10" fill="#ffd064"/>' if playing_now and _playing() else '<path d="M9.5 7v10l8-5z" fill="#ffd064"/>'), 44)
	play.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	play.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(play)
	return row

func _build_favourite_cards() -> void:
	for child in favourite_cards.get_children(): child.queue_free()
	var latest_per_show: Dictionary = {}
	for episode in radio.library:
		var key := str(episode.get("show", "")).strip_edges().to_lower()
		if CURATED_SHOWS.has(key) and (not latest_per_show.has(key) or published(episode) > published(latest_per_show[key])): latest_per_show[key] = episode
	favourites_empty.visible = latest_per_show.is_empty()
	favourite_cards.visible = not latest_per_show.is_empty()
	for key in CURATED_SHOWS:
		if not latest_per_show.has(key): continue
		var episode: Dictionary = latest_per_show[key]
		var card := Button.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 132)
		card.add_theme_stylebox_override("normal", _round(Color(Style.NAVY, 0.35), 14))
		for state in ["hover", "pressed", "focus"]: card.add_theme_stylebox_override(state, _round(Color(Style.NAVY, 0.55), 14, Style.TRACK_GOLD, 3))
		card.tooltip_text = str(episode.title)
		card.pressed.connect(func(): radio.select_episode(episode, _curated_episodes()))
		favourite_cards.add_child(card)
		var line := HBoxContainer.new()
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 10; line.offset_right = -10; line.offset_top = 10; line.offset_bottom = -10
		line.add_theme_constant_override("separation", 12)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(line)
		_cover(line, 110, episode)
		var copy := VBoxContainer.new()
		copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		copy.alignment = BoxContainer.ALIGNMENT_CENTER
		copy.add_theme_constant_override("separation", 4)
		copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(copy)
		_data_label(copy, 16, Style.TRACK_GOLD, true).text = str(episode.show)
		var title := _data_label(copy, 15, Color.WHITE)
		title.text = str(episode.title)
		title.clip_text = false
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.max_lines_visible = 3
		title.custom_minimum_size.x = 120
		var meta := _data_label(copy, 13, Color("cfe8f7"), true)
		meta.text = " · ".join(PackedStringArray([str(episode.get("language", "")).to_upper(), _clock(float(episode.get("duration", 0))) if int(episode.get("duration", 0)) > 0 else ""])).strip_edges().trim_prefix("· ").trim_suffix(" ·")

func _build_mine_rows() -> void:
	for child in mine_rows.get_children(): child.queue_free()
	# Followed podcasts, each with its newest episode.
	var newest: Dictionary = {}
	var order: Array[String] = []
	for episode in radio.library:
		var show := str(episode.get("show", ""))
		if not radio.favourite_show(show): continue
		if not newest.has(show): order.append(show)
		if not newest.has(show) or published(episode) > published(newest[show]): newest[show] = episode
	mine_count.text = str(order.size()) if not order.is_empty() else ""
	if order.is_empty():
		var hint := _label(mine_rows, "RADIO_MY_FAVOURITES_EMPTY", 15, Style.SLATE)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return
	for show in order.slice(0, 3):
		var episode: Dictionary = newest[show]
		var fresh := 0
		for item in radio.library:
			if item.get("show", "") == show and is_new(item, radio.progress): fresh += 1
		var row := Button.new()
		row.custom_minimum_size.y = 56
		row.add_theme_stylebox_override("normal", _round(Style.ICE, 12))
		for state in ["hover", "pressed", "focus"]: row.add_theme_stylebox_override(state, _round(Style.ICE, 12, Style.TRACK_GOLD, 3))
		row.tooltip_text = show
		row.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.pressed.connect(func(): _choose_channel("show:" + show))
		mine_rows.add_child(row)
		var line := HBoxContainer.new()
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 8; line.offset_right = -10
		line.add_theme_constant_override("separation", 12)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(line)
		_cover(line, 42, episode)
		var copy := VBoxContainer.new()
		copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		copy.alignment = BoxContainer.ALIGNMENT_CENTER
		copy.add_theme_constant_override("separation", -2)
		copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(copy)
		_data_label(copy, 16, Style.NAVY, true).text = show
		_data_label(copy, 14, Style.SLATE).text = str(episode.title)
		if radio.custom_show(show):
			var custom := TextureRect.new()
			custom.texture = preload("res://radio_dock.gd").svg(CUSTOM_ICON, 18)
			custom.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			custom.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			custom.tooltip_text = "RADIO_CUSTOM_FEED"
			custom.mouse_filter = Control.MOUSE_FILTER_IGNORE
			line.add_child(custom)
		if fresh > 0:
			var note := _data_label(line, 13, Style.NAVY, true)
			note.clip_text = false
			note.text = (tr("RADIO_NEW_COUNT") % fresh).to_upper()
			note.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var skin := _round(Style.TRACK_GOLD, 7, Style.NAVY, 2)
			skin.content_margin_left = 8; skin.content_margin_right = 8
			note.add_theme_stylebox_override("normal", skin)

func _build_show_grid() -> void:
	for child in shows_grid.get_children(): child.queue_free()
	for show in channel_feeds:
		var episode: Dictionary = channel_feeds[show]
		var tile := Button.new()
		tile.custom_minimum_size = Vector2(96, 96)
		tile.tooltip_text = str(show)
		tile.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		tile.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		for state in ["hover", "pressed"]: tile.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		var ring := _round(Color.TRANSPARENT, 16, Style.TRACK_GOLD, 4)
		ring.expand_margin_left = 4; ring.expand_margin_right = 4; ring.expand_margin_top = 4; ring.expand_margin_bottom = 4
		tile.add_theme_stylebox_override("focus", ring)
		tile.pressed.connect(func(): _choose_channel("show:" + str(show)))
		shows_grid.add_child(tile)
		var cover := Cover.new()
		cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tile.add_child(cover)
		cover.setup(str(show), str(episode.get("art", "")), radio.art)
		if radio.custom_show(str(show)):
			var badge := TextureRect.new()
			badge.texture = preload("res://radio_dock.gd").svg(CUSTOM_BADGE, 30)
			badge.tooltip_text = "RADIO_CUSTOM_FEED"
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			badge.offset_left = -24; badge.offset_top = -6; badge.offset_right = 6; badge.offset_bottom = 24
			tile.add_child(badge)
		elif radio.favourite_show(str(show)):
			var heart := TextureRect.new()
			heart.texture = preload("res://radio_dock.gd").svg('<circle cx="12" cy="12" r="11" fill="#ffffff" stroke="#0a1b49" stroke-width="2"/><path d="M12 18C7.6 15.1 6 12.7 6 10.6 6 8.9 7.4 7.5 9 7.5c1.2 0 2.2.6 3 1.6.8-1 1.8-1.6 3-1.6 1.6 0 3 1.4 3 3.1 0 2.1-1.6 4.5-6 7.4z" fill="#dc140c"/>', 30)
			heart.mouse_filter = Control.MOUSE_FILTER_IGNORE
			heart.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			heart.offset_left = -24; heart.offset_top = -6; heart.offset_right = 6; heart.offset_bottom = 24
			tile.add_child(heart)

func _toggle_playlist(episode: Dictionary) -> void:
	if radio.in_playlist(str(episode.id)): radio.playlist_remove(str(episode.id))
	else: radio.playlist_add(episode)

func _select(index: int) -> void:
	if index < 0 or index >= shown.size(): return
	selected = shown[index]

func _play_selected() -> void:
	if selected.is_empty(): return
	radio.select_episode(selected, shown.duplicate())

func _play_list(list: Array[Dictionary]) -> void:
	if list.is_empty(): return
	continuous.button_pressed = true
	list.sort_custom(func(a, b): return published(a) > published(b))
	var start := list[0]
	for episode in list:
		if not radio.completed(episode):
			start = episode
			break
	radio.select_episode(start, list)

func _play_channel() -> void:
	_play_list(shown.duplicate())

func _playing() -> bool:
	return radio.player != null and radio.player.playing and not radio.player.stream_paused

func _update_player() -> void:
	if radio == null or now_playing == null: return
	continuous.set_pressed_no_signal(radio.continuous)
	volume_slider.set_value_no_signal(radio.volume)
	refresh_button.disabled = radio.refreshing
	toggle_button.disabled = radio.current.is_empty() or radio.downloading
	var dock := preload("res://radio_dock.gd")
	toggle_button.icon = dock.svg(dock.PAUSE % ["0a1b49", "0a1b49"] if _playing() else dock.PLAY % "0a1b49", 26)
	toggle_button.tooltip_text = "RADIO_PAUSE" if _playing() else "RADIO_PLAY"
	now_playing.text = "RADIO_NOT_PLAYING" if radio.current.is_empty() else str(radio.current.title)
	now_playing.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS if radio.current.is_empty() else Node.AUTO_TRANSLATE_MODE_DISABLED
	now_show.text = str(radio.current.get("show", "")).to_upper()
	now_cover.visible = not radio.current.is_empty()
	if not radio.current.is_empty(): now_cover.setup(str(radio.current.get("show", "")), str(radio.current.get("art", "")), radio.art)
	var sync_text: String = {"MissingPermission": "RADIO_SYNC_PERMISSION", "SignInAgain": "RADIO_SYNC_PERMISSION", "Ready": "RADIO_SYNC_READY", "Pending": "RADIO_SYNC_PENDING"}.get(radio.media_status, "RADIO_SYNC_LOCAL" if not radio.media_status.is_empty() else "")
	state_label.text = tr(radio.status) if not radio.status.is_empty() else tr("RADIO_REFRESHING" if radio.refreshing else sync_text)
	download_bar.visible = radio.downloading
	progress_slider.editable = radio.player.playing or radio.player.stream_paused
	# Refresh markers (new, resume, listened, favourite) without losing focus.
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focused == null or not latest_rows.is_ancestor_of(focused):
		_build_latest_rows()
		_build_mine_rows()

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
	time_label.text = "%s / %s" % [_clock(progress_slider.value), _clock(radio.length())]

func _clock(seconds: float) -> String:
	var total := maxi(0, int(seconds))
	return "%d:%02d:%02d" % [total / 3600, (total % 3600) / 60, total % 60] if total >= 3600 else "%d:%02d" % [total / 60, total % 60]
