extends CanvasLayer
## Vélodrome Radio on every screen: a slim bar (play/pause, cover, podcast and
## episode, expand) that docks in the button row of the current screen, and a
## larger player card that opens from it. In the menus the bar sits in the
## header and opens downwards; in races and trainings race_hud._place_toolbar
## asks place() for its spot (bottom left, above a training graph, or in the
## ERG button stack) and it opens upwards.
const Style := preload("res://menu_theme.gd")
const Cover := preload("res://radio_cover.gd")
const MIC := preload("res://assets/radio/wielerpraat-mic.png")
const BAR_W := 460.0
const MENU_W := 340.0
const BAR_H := 52.0
const CARD_W := 460.0
var radio: Node
var page: Control
var menu_anchor: Control
var screen: Control
var bar: PanelContainer
var bar_play: Button
var bar_cover: Control
var bar_show: Label
var bar_episode: Label
var bar_expand: Button
var bar_progress: Control
var card: PanelContainer
var card_cover: Control
var card_show: Label
var card_title: Label
var card_meta: Label
var card_play: Button
var card_time: Label
var card_left: Label
var timeline: HSlider
var volume: HSlider
var next_box: VBoxContainer
var next_caption: Label
var hud_active := false
var expanded := false
var dragging := false
var shown := false

func _ready() -> void:
	layer = 99
	screen = Control.new()
	screen.name = "RadioDock"
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.theme = Style.create()
	add_child(screen)
	_build_bar()
	_build_card()
	if radio != null:
		radio.state_changed.connect(_refresh)
		radio.library_changed.connect(_refresh)
	_refresh()

static func svg(markup: String, width := 24) -> ImageTexture:
	var image := Image.new()
	image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24">%s</svg>' % [width, width, markup])
	return ImageTexture.create_from_image(image)

const PLAY := '<path d="M7 4.5v15l12.5-7.5z" fill="#%s"/>'
const PAUSE := '<rect x="5" y="4" width="5" height="16" rx="1.5" fill="#%s"/><rect x="14" y="4" width="5" height="16" rx="1.5" fill="#%s"/>'

func _round(fill: Color, radius: int, rim := Color.TRANSPARENT, rim_width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.border_color = rim
	box.set_border_width_all(rim_width)
	box.anti_aliasing = true
	return box

func _icon_button(parent: Control, size: float, fill: Color, hover: Color, radius: int, rim := Color.TRANSPARENT, rim_width := 0) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(size, size)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = false
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", _round(fill, radius, rim, rim_width))
	for state in ["hover", "pressed"]: button.add_theme_stylebox_override(state, _round(hover, radius, rim, rim_width))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	parent.add_child(button)
	return button

func _label(parent: Control, size: int, colour: Color, font: Font = null) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	if font != null: label.add_theme_font_override("font", font)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _build_bar() -> void:
	bar = PanelContainer.new()
	bar.name = "RadioBar"
	bar.add_to_group(&"hud_toolbar")
	bar.add_to_group(&"radio_dock_bar")
	bar.set_meta(&"radio_dock", self)
	var skin := Style.logo_card(Color("f9f7f1"), Style.NAVY, 3, Style.LOGO_BLUE, 12, 4)
	skin.content_margin_left = 7; skin.content_margin_right = 7
	bar.add_theme_stylebox_override("panel", skin)
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	screen.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(row)
	bar_play = _icon_button(row, 34, Style.NAVY, Style.LOGO_BLUE, 17)
	bar_play.tooltip_text = "RADIO_PLAY"
	bar_play.pressed.connect(func(): if radio != null: radio.toggle())
	bar_cover = Cover.new()
	bar_cover.custom_minimum_size = Vector2(34, 34)
	bar_cover.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar_cover)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", -2)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(copy)
	bar_show = _label(copy, 16, Style.NAVY, Style.display())
	bar_episode = _label(copy, 13, Style.SLATE)
	bar_expand = _icon_button(row, 32, Style.ICE, Color.WHITE, 9, Style.NAVY, 2)
	bar_expand.tooltip_text = "RADIO_TITLE"
	bar_expand.pressed.connect(func(): expanded = not expanded; _refresh())
	bar_progress = Control.new()
	bar_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_progress.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar_progress.offset_left = 12; bar_progress.offset_right = -12
	bar_progress.offset_top = -7; bar_progress.offset_bottom = -4
	bar_progress.draw.connect(_draw_progress)
	bar.add_child(bar_progress)
	bar.hide()

func _draw_progress() -> void:
	var width := bar_progress.size.x
	bar_progress.draw_rect(Rect2(Vector2.ZERO, Vector2(width, 3)), Color("cfe8f7"))
	var length: float = radio.length() if radio != null else 0.0
	if length > 0.0: bar_progress.draw_rect(Rect2(Vector2.ZERO, Vector2(width * clampf(radio.position() / length, 0.0, 1.0), 3)), Color("ff6600"))

func _build_card() -> void:
	card = PanelContainer.new()
	card.name = "RadioCard"
	card.add_theme_stylebox_override("panel", Style.logo_card(Color("0d2560"), Style.NAVY, 3, Style.LOGO_BLUE, 16, 5, 14))
	card.custom_minimum_size.x = CARD_W
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	screen.add_child(card)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	card.add_child(stack)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	stack.add_child(head)
	var mic := TextureRect.new()
	mic.texture = MIC
	mic.custom_minimum_size = Vector2(36, 36)
	mic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(mic)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", -2)
	head.add_child(titles)
	var name_label := _label(titles, 22, Color.WHITE, Style.display())
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS
	name_label.text = "RADIO_TITLE"
	var credit := _label(titles, 13, Style.SKY)
	credit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_ALWAYS
	credit.text = "RADIO_CREDIT"
	var close := _icon_button(head, 34, Style.ICE, Color.WHITE, 9, Style.NAVY, 2)
	close.tooltip_text = "COMMON_BACK"
	close.pressed.connect(func(): expanded = false; _refresh())
	close.set_meta(&"chevron", true)
	var now := HBoxContainer.new()
	now.add_theme_constant_override("separation", 14)
	stack.add_child(now)
	card_cover = Cover.new()
	card_cover.custom_minimum_size = Vector2(88, 88)
	now.add_child(card_cover)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 2)
	now.add_child(info)
	card_show = _label(info, 13, Style.SKY, Style.display())
	card_title = _label(info, 19, Color.WHITE, Style.display())
	card_title.clip_text = false
	card_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_title.max_lines_visible = 2
	card_title.custom_minimum_size.x = 300
	card_meta = _label(info, 14, Color("cfe8f7"))
	timeline = HSlider.new()
	timeline.step = 0.1
	timeline.focus_mode = Control.FOCUS_NONE
	_style_slider(timeline, Color("ff6600"), 8, 18)
	timeline.drag_started.connect(func(): dragging = true)
	timeline.drag_ended.connect(func(changed):
		dragging = false
		if changed and radio != null: radio.seek(timeline.value))
	stack.add_child(timeline)
	var times := HBoxContainer.new()
	stack.add_child(times)
	card_time = _label(times, 14, Color("cfe8f7"), Style.display())
	card_time.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_left = _label(times, 14, Color("cfe8f7"), Style.display())
	card_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 10)
	stack.add_child(controls)
	var back := _icon_button(controls, 46, Color.TRANSPARENT, Color(Style.SKY, 0.2), 23, Color(Style.SKY, 0.5), 2)
	back.icon = svg('<g fill="none" stroke="#ffffff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 12a8 8 0 1 0 2.4-5.7"/><path d="M4 3.5V8h4.5"/></g><text x="12.2" y="15.4" text-anchor="middle" font-family="Arial" font-size="7.5" font-weight="700" fill="#ffffff">15</text>', 28)
	back.tooltip_text = "−15 s"
	back.pressed.connect(func(): if radio != null: radio.seek(radio.position() - 15.0))
	card_play = _icon_button(controls, 58, Style.TRACK_GOLD, Color("ffe08f"), 29, Style.NAVY, 3)
	card_play.pressed.connect(func(): if radio != null: radio.toggle())
	var ahead := _icon_button(controls, 46, Color.TRANSPARENT, Color(Style.SKY, 0.2), 23, Color(Style.SKY, 0.5), 2)
	ahead.icon = svg('<g fill="none" stroke="#ffffff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 12a8 8 0 1 1-2.4-5.7"/><path d="M20 3.5V8h-4.5"/></g><text x="11.8" y="15.4" text-anchor="middle" font-family="Arial" font-size="7.5" font-weight="700" fill="#ffffff">30</text>', 28)
	ahead.tooltip_text = "+30 s"
	ahead.pressed.connect(func(): if radio != null: radio.seek(radio.position() + 30.0))
	controls.add_spacer(false)
	var speaker := TextureRect.new()
	speaker.texture = svg('<g fill="none" stroke="#6ecbf4" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M11 5L6 9H3v6h3l5 4z" fill="#6ecbf4"/><path d="M15.5 8.5a5 5 0 0 1 0 7M18.5 5.5a9 9 0 0 1 0 13"/></g>', 22)
	speaker.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	speaker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	controls.add_child(speaker)
	volume = HSlider.new()
	volume.custom_minimum_size.x = 96
	volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume.max_value = 1.0
	volume.step = 0.05
	volume.focus_mode = Control.FOCUS_NONE
	_style_slider(volume, Style.SKY, 6, 14)
	volume.value_changed.connect(func(value): if radio != null: radio.set_volume(value))
	controls.add_child(volume)
	next_box = VBoxContainer.new()
	next_box.add_theme_constant_override("separation", 4)
	stack.add_child(next_box)
	next_caption = _label(next_box, 13, Style.SKY, Style.display())
	card.hide()

func _style_slider(slider: HSlider, fill: Color, thickness: int, grabber: int) -> void:
	var track := _round(Color(Style.SKY, 0.3), thickness / 2)
	track.content_margin_top = thickness / 2.0; track.content_margin_bottom = thickness / 2.0
	var done := _round(fill, thickness / 2)
	done.content_margin_top = thickness / 2.0; done.content_margin_bottom = thickness / 2.0
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", done)
	slider.add_theme_stylebox_override("grabber_area_highlight", done)
	var knob := svg('<circle cx="12" cy="12" r="9" fill="#ffffff" stroke="#0a1b49" stroke-width="3.5"/>', grabber)
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)

static func clock(seconds: float) -> String:
	var total := maxi(0, int(seconds))
	return "%d:%02d:%02d" % [total / 3600, (total % 3600) / 60, total % 60] if total >= 3600 else "%d:%02d" % [total / 60, total % 60]

func playing() -> bool:
	return radio != null and radio.player != null and radio.player.playing and not radio.player.stream_paused

## Called from race_hud._place_toolbar for the bar (it is in the hud_toolbar group).
func place(active: bool, hud: Control) -> void:
	hud_active = active
	if not active: _place_menu(); return
	bar.anchor_left = 0.0; bar.anchor_right = 0.0; bar.anchor_top = 1.0; bar.anchor_bottom = 1.0
	bar.offset_left = 24.0; bar.offset_right = 24.0 + BAR_W
	bar.offset_bottom = -24.0; bar.offset_top = -24.0 - BAR_H
	if hud != null and hud.has_method("place_radio_dock"): hud.call("place_radio_dock", bar)
	_place_card()

func _place_menu() -> void:
	bar.anchor_left = 0.0; bar.anchor_right = 0.0; bar.anchor_top = 0.0; bar.anchor_bottom = 0.0
	var right := screen.size.x - 560.0
	var middle := 60.0
	var left_limit := 0.0
	if is_instance_valid(menu_anchor) and menu_anchor.is_visible_in_tree():
		var anchor := menu_anchor.get_global_rect()
		right = anchor.position.x - screen.get_global_rect().position.x - 14.0
		middle = anchor.get_center().y - screen.get_global_rect().position.y
		# Never run into the logo at the start of the header row.
		var logo := menu_anchor.get_parent().get_child(0) as Control if menu_anchor.get_parent() != null else null
		if logo != null and logo != menu_anchor:
			left_limit = logo.get_global_rect().end.x - screen.get_global_rect().position.x + 18.0
	bar.offset_right = right; bar.offset_left = maxf(right - MENU_W, minf(left_limit, right - 220.0))
	bar.offset_top = middle - BAR_H * 0.5; bar.offset_bottom = middle + BAR_H * 0.5

func _place_card() -> void:
	if not card.visible: return
	var area := screen.size
	var rect := Rect2(bar.position, bar.size)
	var height := card.get_combined_minimum_size().y
	var x := clampf(rect.position.x, 16.0, area.x - CARD_W - 16.0)
	var y := rect.position.y - height - 12.0 if hud_active else rect.end.y + 12.0
	card.position = Vector2(x, clampf(y, 16.0, area.y - height - 16.0))
	card.size = Vector2(CARD_W, height)

func _relayout() -> void:
	for hud in get_tree().get_nodes_in_group(&"race_hud_layouts"):
		if hud is Control and hud.is_visible_in_tree() and hud.has_method("_place_toolbar"):
			hud.call("_place_toolbar")
			return
	place(false, null)

func _refresh() -> void:
	if bar == null: return
	var has_episode: bool = radio != null and not radio.current.is_empty()
	var on_page := is_instance_valid(page) and page.is_visible_in_tree()
	var visible_now: bool = has_episode and not on_page
	if visible_now != shown:
		shown = visible_now
		bar.visible = visible_now
		_relayout()
	if not visible_now: expanded = false
	card.visible = visible_now and expanded
	# The open card is a popover: above the HUD buttons, below them when closed.
	layer = 121 if card.visible else 99
	var colour := "ffd064"
	bar_play.icon = svg(PAUSE % [colour, colour] if playing() else PLAY % colour, 14)
	bar_play.tooltip_text = "RADIO_PAUSE" if playing() else "RADIO_PLAY"
	bar_expand.icon = Style.icon('<path d="M6 9l6 6 6-6"/>' if expanded == hud_active else '<path d="M6 15l6-6 6 6"/>', Style.NAVY)
	if not has_episode: return
	var episode: Dictionary = radio.current
	var show := str(episode.get("show", ""))
	bar_show.text = show if not show.is_empty() else tr("RADIO_TITLE")
	bar_episode.text = str(episode.get("title", ""))
	bar_cover.setup(show, str(episode.get("art", "")), radio.art)
	card_cover.setup(show, str(episode.get("art", "")), radio.art)
	card_show.text = show.to_upper()
	card_title.text = str(episode.get("title", ""))
	var duration := float(episode.get("duration", 0))
	card_meta.text = tr(radio.status) if not str(radio.status).is_empty() else (clock(duration) if duration > 0 else "")
	card_play.icon = svg(PAUSE % ["0a1b49", "0a1b49"] if playing() else PLAY % "0a1b49", 24)
	card_play.tooltip_text = "RADIO_PAUSE" if playing() else "RADIO_PLAY"
	for child in card.find_children("*", "Button", true, false):
		if child.has_meta(&"chevron"): child.icon = Style.icon('<path d="M6 9l6 6 6-6"/>' if hud_active else '<path d="M6 15l6-6 6 6"/>', Style.NAVY)
	volume.set_value_no_signal(radio.volume)
	_refresh_next()
	_place_card()

func _refresh_next() -> void:
	for child in next_box.get_children():
		if child != next_caption: child.queue_free()
	var upcoming: Array[Dictionary] = []
	var found := false
	for episode in radio.queue:
		if found and upcoming.size() < 2: upcoming.append(episode)
		if episode.get("id", "") == radio.current.get("id", ""): found = true
	next_caption.text = tr("RADIO_UP_NEXT").to_upper()
	next_box.visible = not upcoming.is_empty()
	for episode in upcoming:
		var row := Button.new()
		row.custom_minimum_size.y = 36
		row.focus_mode = Control.FOCUS_NONE
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text = "  " + str(episode.get("title", ""))
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.clip_text = true
		row.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_theme_font_size_override("font_size", 14)
		row.add_theme_color_override("font_color", Color.WHITE)
		row.add_theme_color_override("font_hover_color", Color.WHITE)
		row.add_theme_stylebox_override("normal", _round(Color(Style.SKY, 0.1), 9))
		row.add_theme_stylebox_override("hover", _round(Color(Style.SKY, 0.22), 9))
		row.add_theme_stylebox_override("pressed", _round(Color(Style.SKY, 0.22), 9))
		var picked := episode
		row.pressed.connect(func(): radio.select_episode(picked, radio.queue.duplicate()))
		next_box.add_child(row)

func _process(_delta: float) -> void:
	if radio == null or bar == null: return
	var on_page := is_instance_valid(page) and page.is_visible_in_tree()
	if (not radio.current.is_empty() and not on_page) != shown: _refresh()
	if not shown: return
	if not hud_active: _place_menu()
	bar_progress.queue_redraw()
	if card.visible:
		var length: float = radio.length()
		if not dragging:
			timeline.max_value = maxf(length, 1.0)
			timeline.set_value_no_signal(radio.position())
		timeline.editable = radio.player.playing or radio.player.stream_paused
		card_time.text = clock(timeline.value)
		card_left.text = "−" + clock(maxf(0.0, length - timeline.value)) if length > 0.0 else ""
		_place_card()
