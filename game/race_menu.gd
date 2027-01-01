extends Control
signal start_requested
signal difficulty_changed(value: float)
signal training_environment_requested(active: bool)
signal workout_environment_requested(active: bool)
signal piste_environment_requested(active: bool)
signal exercise_environment_requested(active: bool)
signal madison_environment_requested(active: bool)
signal training_upload_requested(activity: Dictionary)
signal account_sync_requested
const LocalizedText := preload("res://localized_text.gd")
const MenuStyle := preload("res://menu_theme.gd")
const Preview := preload("res://mode_preview.gd")
const Records := preload("res://pursuit_records.gd")
var keyboard_mapping: RefCounted = preload("res://keyboard_mapping.gd").new()
var library = Records.new()
var records_store = preload("res://performance_records.gd").new()
var performance_hub: VBoxContainer
var performance_races: VBoxContainer
var performance_page: VBoxContainer
var pursuit_flow: VBoxContainer
var startlist_page: VBoxContainer
var footer_label: Label
var team_options
var team_scroll: ScrollContainer
var pursuit_options
var demo_settings: VBoxContainer
var time_trial_settings: VBoxContainer
var time_trial_start: OptionButton
var time_trial_distance: OptionButton
var time_trial_reference: OptionButton
var flying_lap_settings: VBoxContainer
var flying_lap_variant: OptionButton
var flying_lap_record_label: Label
var flying_lap_records := preload("res://flying_lap_records.gd").new()
var flying_200_records = preload("res://flying_lap_records.gd").for_two_hundred()
var bridge_status_text := "MENU_DEMO_AVAILABLE"
var bridge_seen := false
var bridge_live := false
var bridge_virtual := false
var bridge_unavailable := false
const MODES := [
	{"key": "scratch", "title": "RACE_MENU_SCRATCH_RACE", "hint": "RACE_MENU_ONE_PELOTON_ONE_FINISH", "detail": "RACE_MENU_START_WITH_ONE_NEUTRALISED_LAP_STAY_SHELTERED_CHOOSE_YOUR_MOMENT_", "race_id": 0},
	{"key": "pursuit", "title": "RACE_MENU_INDIVIDUAL_PURSUIT", "hint": "RACE_MENU_YOU_YOUR_OPPONENT_AND_THE_CLOCK", "detail": "RACE_MENU_TWO_RIDERS_START_OPPOSITE_EACH_OTHER_CHASE_THE_FASTEST_TIME_OR_CA", "race_id": 4},
	{"key": "team_pursuit", "title": "RACE_MENU_TEAM_PURSUIT", "hint": "RACE_MENU_CHASE_THE_FASTEST_TIME_TOGETHER", "detail": "RACE_MENU_SET_THE_PACE_STEER_RIGHT_WHILE_LEADING_FOR_AN_AUTOMATIC_CHANGEOVE", "race_id": 5},
	{"key": "points", "title": "RACE_MENU_POINTS_RACE", "hint": "RACE_MENU_EVERY_SPRINT_IS_ANOTHER_CHANCE", "detail": "RACE_MENU_START_WITH_ONE_NEUTRALISED_LAP_EVERY_10_LAPS_5_3_2_1_POINTS_DOUBL", "race_id": 1},
	{"key": "madison", "title": "RACE_MENU_MADISON", "hint": "RACE_MENU_TAKE_TURNS_STAY_IN_THE_RACE", "detail": "RACE_MENU_RIDE_AS_A_PAIR_EXCHANGE_TURNS_AND_COMPETE_FOR_POINTS_AND_LAPS_TOG", "race_id": 6},
	{"key": "elimination", "title": "RACE_MENU_ELIMINATION_RACE", "hint": "RACE_MENU_THE_LAST_RIDER_IS_ELIMINATED_EVERY_TWO_LAPS", "detail": "RACE_MENU_START_WITH_ONE_NEUTRALISED_LAP_EVERY_TWO_LAPS_THE_LAST_RIDER_ACRO", "race_id": 2},
	{"key": "keirin", "title": "MENU_KEIRIN", "hint": "RACE_MENU_FOLLOW_THE_PACE_UNLEASH_YOUR_SPRINT", "detail": "RACE_MENU_SIX_RIDERS_RANDOMLY_DRAWN_STARTING_POSITIONS_THREE_LAPS_BEHIND_TH", "race_id": 3},
	{"key": "time_trial", "title": "RACE_MENU_TIME_TRIAL", "hint": "RACE_MENU_YOU_AGAINST_THE_CLOCK", "detail": "RACE_MENU_500_M_OR_1_KM_WITH_A_STANDING_OR_FLYING_START_AND_COMPARISONS_EVE", "race_id": 7},
	{"key": "tempo", "title": "RACE_MENU_TEMPO_RACE", "hint": "RACE_MENU_KEEP_THE_PACE_HIGH", "detail": "RACE_MENU_40_LAPS_FROM_LAP_5_THE_FIRST_RIDER_ACROSS_THE_LINE_EARNS_ONE_POIN", "race_id": 8},
	{"key": "flying_lap", "title": "FLYING_LAP_TITLE", "hint": "FLYING_LAP_HINT", "detail": "FLYING_LAP_DETAIL", "race_id": 9},
	{"key": "sprint", "title": "SPRINT_TITLE", "hint": "SPRINT_HINT", "detail": "SPRINT_DETAIL", "race_id": 11},
	{"key": "flying_200", "title": "FLYING_200_TITLE", "hint": "FLYING_200_HINT", "detail": "FLYING_200_DETAIL", "race_id": 12}
]
const INK := MenuStyle.INK
const MUTED := MenuStyle.MUTED
const ACCENT := MenuStyle.BLUE
const RADIO_PAGE := 26
const CONFIGURATION_PAGE := 21
const AVATAR_PAGE := 22
const RIDER_DATABASE_PAGE := 23
const RIDER_EDITOR_PAGE := 24
const RIDER_IMPORT_PAGE := 25
const SPRINT_INDEX := 10
const FLYING_LAP_INDEX := 9
const FLYING_200_INDEX := 11
const PLAYABLE := [0, 1, 2, 3, 5, 6, 7, 8, FLYING_LAP_INDEX, SPRINT_INDEX, FLYING_200_INDEX]
const DISPLAY_ORDER := [0, 1, 2, 3, 5, 4, 6, 7, 8, FLYING_LAP_INDEX, SPRINT_INDEX, FLYING_200_INDEX]
var gallery_grid: GridContainer
var page := 1
var venue_id := "velodrome"
var venue_picker: VBoxContainer
var training_venue_pickers: Array[VBoxContainer] = []
var selected := 0
var field_settings := {0: [8, 10], 3: [16, 40], 5: [12, 22], 6: [6, 6], 8: [16, 40]}
var cards: Array[Button] = []
var previews: Array[SubViewport] = []
var choice_page: VBoxContainer
var settings_page: ScrollContainer
var breadcrumb: Label
var page_title: Label
var page_header: HBoxContainer
var selected_title: Label
var selected_description: Label
var selected_art: TextureRect
var status_label: Label
var start_button: Button
var back_button: Button
var count_input: SpinBox
var elimination_count_picker: OptionButton
var laps_input: SpinBox
var demo_power_input: SpinBox
var difficulty_slider: HSlider
var difficulty_label: Label
var keirin_derny: SpinBox
var difficulty_preferences := ConfigFile.new()
var difficulty_preferences_path := "user://config/race_difficulty.cfg"

var race_settings: VBoxContainer
var radio_page: VBoxContainer
var radio_tile: Button
var radio_dock: CanvasLayer
var radio_tile_covers: Control
var radio_tile_badge: Label
var hub_page: VBoxContainer
var avatar_game: Node
var configuration_page: VBoxContainer
var avatar_editor: VBoxContainer
var configuration_tile: Button
var configuration_art: Array[Control] = []
var configuration_art_country := ""
var my_rider_tile: Button
var rider_database_tile: Button
var rider_database_page: VBoxContainer
var rider_editor: VBoxContainer
var rider_import_page: VBoxContainer
var training_page: VBoxContainer
var piste_page: VBoxContainer
var piste_tiles := {}
var derny_page: VBoxContainer
var exercise_page: VBoxContainer
var madison_page: VBoxContainer
var training_store = preload("res://training_store.gd").new()
var tournament_page: VBoxContainer
var sprint_tournament_page: VBoxContainer
var sprint_omnium_page: VBoxContainer
const SPRINT_OMNIUM_PAGE := 36
const ERG_HELP_PAGE := 37
const PISTE_HELP_PAGE := 38
var erg_help_page: Control
var erg_help_button: Button
var piste_help_page: Control
var help_return: Callable
var tournament_back: Button
var ftp_page
var workout_editor_page: VBoxContainer
var workout_play_page: VBoxContainer
var workout_library = preload("res://workout_library.gd").new()
var workout_grid: GridContainer
var fixed_workout_grid: GridContainer
var custom_workout_empty: Label
var custom_duration_filter: OptionButton
var custom_intensity_filter: OptionButton
var ftp_tile: Button
var editor_tile: Button
var saved_workout_tiles: Array[Button] = []
var hub_button: Button
var races_back: Button
var menu_margin: MarginContainer
var menu_layout: VBoxContainer
var menu_tint: ColorRect
var session_panel: PanelContainer
var ftp_ramp_hud: Control
var erg_pause: Control
var piste_pause: Control

static func panel_style(colour: Color, outline: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.border_color = outline
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(22)
	return style

func place_back(button: Button, screen: Control) -> void:
	button.reparent(page_header)
	page_header.move_child(button, 0)
	button.custom_minimum_size = Vector2(210, 48)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MenuStyle.primary(button)
	screen.visibility_changed.connect(func(): button.visible = screen.visible)
	button.visible = screen.visible

func label(text: String, font_size: int, colour: Color = INK) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_color_override("font_color", colour)
	node.add_theme_font_size_override("font_size", font_size)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node

func _ready() -> void:
	theme = MenuStyle.create()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var tint := ColorRect.new()
	menu_tint = tint
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.color = Color(MenuStyle.NAVY, 0.45)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)
	var margin := MarginContainer.new()
	menu_margin = margin
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]: margin.add_theme_constant_override("margin_" + side, 64)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 30)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 14)
	margin.add_child(outer)
	var brand_row := HBoxContainer.new()
	brand_row.add_theme_constant_override("separation", 22)
	outer.add_child(brand_row)
	brand_row.add_child(MenuStyle.logo())
	brand_row.add_spacer(false)
	var cloud := preload("res://account_cloud_button.gd").new()
	cloud.name = "AccountCloudStatus"
	cloud.custom_minimum_size = Vector2(48, 48)
	cloud.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cloud.pressed.connect(func(): account_sync_requested.emit())
	brand_row.add_child(cloud)
	# Reserve the shared status/setup button's space in the header. The button
	# lives above the pause layer, so the same control remains usable in a race.
	var bridge_space := Control.new()
	bridge_space.custom_minimum_size = Vector2(475, 52)
	bridge_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand_row.add_child(bridge_space)
	var settings_space := Control.new()
	settings_space.custom_minimum_size.x = 224
	brand_row.add_child(settings_space)
	var shell := PanelContainer.new()
	shell.name = "IvoryMenuSheet"
	shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_theme_stylebox_override("panel", MenuStyle.sheet(26))
	outer.add_child(shell)
	var layout := VBoxContainer.new()
	menu_layout = layout
	layout.add_theme_constant_override("separation", 16)
	shell.add_child(layout)
	var title_row := HBoxContainer.new()
	page_header = title_row
	title_row.add_theme_constant_override("separation", 20)
	layout.add_child(title_row)
	page_title = label("RACE_MENU_CHOOSE_YOUR_RACE", 44, MenuStyle.NAVY)
	page_title.add_theme_font_override("font", MenuStyle.display())
	page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(page_title)
	breadcrumb = label("", 18, MUTED)
	breadcrumb.hide()
	breadcrumb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_row.add_child(breadcrumb)
	choice_page = VBoxContainer.new()
	choice_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(choice_page)
	gallery_grid = GridContainer.new()
	gallery_grid.columns = 6
	gallery_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gallery_grid.add_theme_constant_override("h_separation", 18)
	gallery_grid.add_theme_constant_override("v_separation", 18)
	choice_page.add_child(gallery_grid)
	cards.resize(MODES.size())
	previews.resize(MODES.size())
	for i in DISPLAY_ORDER:
		previews[i] = Preview.make(self, MODES[i]["key"])
		var card := Button.new()
		card.name = MODES[i]["key"]
		card.custom_minimum_size = Vector2(0, 282)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.tooltip_text = MODES[i]["hint"]
		gallery_grid.add_child(card)
		cards[i] = card
		var content := VBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 12
		content.offset_right = -12
		content.offset_top = 12
		content.offset_bottom = -12
		content.add_theme_constant_override("separation", 10)
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(content)
		var art := TextureRect.new()
		art.texture = previews[i].get_texture()
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.custom_minimum_size = Vector2(0, 164)
		art.size_flags_vertical = Control.SIZE_EXPAND_FILL
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(art)
		var mode_title := label("RACE_TEAM_PURSUIT_TILE" if i == 2 else MODES[i]["title"], 26)
		mode_title.add_theme_font_override("font", MenuStyle.display())
		mode_title.custom_minimum_size.y = 62
		mode_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mode_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(mode_title)
		_logo_tile(card, mode_title)
		var status := label("MENU_PLAY" if i in PLAYABLE else "MENU_COMING_SOON", 13, MUTED)
		status.name = "Status"
		status.position = Vector2(20, 18)
		# Available modes need no extra badge; keep status available to accessibility/tests.
		status.visible = i not in PLAYABLE
		status.add_theme_stylebox_override("normal", MenuStyle.panel(MenuStyle.IVORY, MenuStyle.LINE, 5, 6))
		card.add_child(status)
		card.pressed.connect(select_mode.bind(i))
	_build_settings(layout)
	pursuit_flow = preload("res://pursuit_flow.gd").new()
	pursuit_flow.menu = self
	layout.add_child(pursuit_flow)
	startlist_page = preload("res://startlist_page.gd").new()
	startlist_page.menu = self
	layout.add_child(startlist_page)
	footer_label = label("MENU_ARROW_KEYS_SELECT_A_CONFIRM_B_BACK_Z_F10_SETTINGS", 17, MUTED)
	layout.add_child(footer_label)
	_build_hub(layout)
	_build_configuration(layout)
	_build_performance(layout)
	radio_page = preload("res://radio_page.gd").new()
	radio_page.hide()
	radio_page.back_requested.connect(_back_from_radio)
	layout.add_child(radio_page)
	# The radio keeps playing outside this page; the dock shows it in menus and HUDs.
	radio_dock = preload("res://radio_dock.gd").new()
	radio_dock.radio = radio_page.radio
	radio_dock.page = radio_page
	radio_dock.menu_anchor = find_child("AccountCloudStatus", true, false)
	add_child(radio_dock)
	if radio_tile != null:
		radio_page.radio.library_changed.connect(_refresh_radio_tile)
		radio_page.radio.state_changed.connect(_refresh_radio_tile)
		_refresh_radio_tile()
	show_hub()

func _hub_button(parent: Container, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 90
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _hub_tile(parent: Container, caption: String, description: String, preview_indices: Array[int], action: Callable, custom_preview: Texture2D = null) -> Button:
	var button := Button.new()
	button.name = caption
	button.custom_minimum_size.y = 200
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	LocalizedText.bind(button, &"tooltip_text", func(): return tr(caption) if description.is_empty() else "%s · %s" % [tr(caption), tr(description)])
	parent.add_child(button)
	var content := HBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 24
	content.offset_right = -16
	content.offset_top = 16
	content.offset_bottom = -16
	content.add_theme_constant_override("separation", 20)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(copy)
	var title := label(caption, 34)
	title.add_theme_font_override("font", MenuStyle.display())
	copy.add_child(title)
	var detail := label(description, 19, MUTED)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.visible = not description.is_empty()
	copy.add_child(detail)
	_logo_tile(button, title, detail)
	var images := HBoxContainer.new()
	images.name = "Afbeeldingen"
	images.add_theme_constant_override("separation", 10)
	images.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(images)
	if preview_indices.is_empty() and custom_preview == null:
		var chart := preload("res://training_tile_art.gd").new()
		chart.custom_minimum_size.x = 280
		chart.mouse_filter = Control.MOUSE_FILTER_IGNORE
		images.add_child(chart)
	var textures: Array[Texture2D] = []
	if custom_preview != null: textures.append(custom_preview)
	for index in preview_indices: textures.append(previews[index].get_texture())
	for texture in textures:
		var image := TextureRect.new(); image.texture = texture
		image.custom_minimum_size.x = 260
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		images.add_child(image)
	if action.is_valid():
		button.pressed.connect(action)
	else:
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_ARROW
	return button

func _personal_hub_tile(parent: Container, caption: String, description: String, art_kind: String, action: Callable, artwork_size := Vector2.ZERO) -> Button:
	var tile := _hub_tile(parent, caption, description, [], action)
	var images: HBoxContainer = tile.get_child(0).get_child(1)
	for child in images.get_children():
		images.remove_child(child)
		child.queue_free()
	var art := preload("res://personal_tile_art.gd").new()
	art.kind = art_kind
	if art_kind == "configuration_rider_box":
		artwork_size = Vector2(280, 200)
		configuration_art.append(art)
	art.custom_minimum_size = Vector2(180, 130) if artwork_size == Vector2.ZERO else artwork_size
	if artwork_size != Vector2.ZERO:
		images.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	images.add_child(art)
	return tile

## Main menu in the logo style: a see-through navy sheet with the white outlined title.
## The other pages keep the light sheet so their forms stay readable.
func _apply_logo_hub_style() -> void:
	var sheet := menu_layout.get_parent() as PanelContainer
	var original_sheet := sheet.get_theme_stylebox("panel")
	var hub_sheet := MenuStyle.panel(Color(MenuStyle.NAVY, 0.55), MenuStyle.NAVY, 26, 20)
	hub_sheet.set_border_width_all(3)
	# A separate title label: swapping the font of page_title in place trips the text server.
	var hub_title := label("MENU_WELCOME_TO_VELODROME", 48, Color.WHITE)
	hub_title.name = "HubTitle"
	hub_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MenuStyle.logo_lettering(hub_title, 12, 6)
	page_header.add_child(hub_title)
	page_header.move_child(hub_title, page_title.get_index())
	hub_title.hide()
	var active_player := label("", 21, MenuStyle.ICE)
	active_player.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	active_player.custom_minimum_size.x = 320
	active_player.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	active_player.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	active_player.hide()
	page_header.add_child(active_player)
	hub_page.visibility_changed.connect(func():
		var active := hub_page.visible
		sheet.add_theme_stylebox_override("panel", hub_sheet if active else original_sheet)
		hub_title.visible = active
		var player := preload("res://player_storage.gd").active_name
		active_player.visible = active and not player.is_empty()
		active_player.text = tr("PLAYER_ACTIVE_NAME") % player
		page_title.visible = not active
		footer_label.add_theme_color_override("font_color", MenuStyle.ICE if active else MUTED))

## Chunky tile in the logo style: navy rim with a blue drop; blue with a gold rim when selected.
## The Vélodrome Radio tile: WielerPraat blue, white logo lettering, the
## microphone credit, two podcast covers and a badge with the new episodes.
func _style_radio_tile() -> void:
	var blue := Color("0a58b3")
	radio_tile.add_theme_stylebox_override("normal", MenuStyle.logo_card(blue))
	var lit := MenuStyle.logo_card(blue, MenuStyle.TRACK_GOLD, 4, MenuStyle.NAVY)
	for state in ["hover", "pressed", "focus"]: radio_tile.add_theme_stylebox_override(state, lit)
	var title := radio_tile.get_meta(&"logo_title") as Label
	var detail := radio_tile.get_meta(&"logo_detail") as Label
	# Same text colours in every state, so the tile no longer repaints on focus.
	radio_tile.remove_meta(&"logo_title")
	radio_tile.remove_meta(&"logo_detail")
	title.add_theme_color_override("font_color", Color.WHITE)
	MenuStyle.logo_lettering(title, 8, 4)
	detail.add_theme_color_override("font_color", MenuStyle.ICE)
	var credit := HBoxContainer.new()
	credit.add_theme_constant_override("separation", 6)
	credit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.get_parent().add_child(credit)
	var mic := TextureRect.new()
	mic.texture = preload("res://assets/radio/wielerpraat-mic.png")
	mic.custom_minimum_size = Vector2(20, 20)
	mic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credit.add_child(mic)
	var powered := label("RADIO_CREDIT", 15, Color("ffb27a"))
	powered.mouse_filter = Control.MOUSE_FILTER_IGNORE
	credit.add_child(powered)
	var artwork: Control = radio_tile.get_child(0).get_child(1)
	for child in artwork.get_children(): child.queue_free()
	artwork.custom_minimum_size.x = 116
	radio_tile_covers = Control.new()
	radio_tile_covers.custom_minimum_size = Vector2(116, 80)
	radio_tile_covers.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	radio_tile_covers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork.add_child(radio_tile_covers)
	for i in 2:
		var cover := preload("res://radio_cover.gd").new()
		cover.position = Vector2(i * 40, 8 - i * 8)
		cover.size = Vector2(72, 72)
		radio_tile_covers.add_child(cover)
	radio_tile_badge = Label.new()
	radio_tile_badge.add_theme_font_override("font", MenuStyle.display())
	radio_tile_badge.add_theme_font_size_override("font_size", 14)
	radio_tile_badge.add_theme_color_override("font_color", MenuStyle.NAVY)
	var badge := StyleBoxFlat.new()
	badge.bg_color = MenuStyle.TRACK_GOLD
	badge.border_color = MenuStyle.NAVY
	badge.set_border_width_all(2)
	badge.set_corner_radius_all(7)
	badge.content_margin_left = 9; badge.content_margin_right = 9
	radio_tile_badge.add_theme_stylebox_override("normal", badge)
	radio_tile_badge.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	radio_tile_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radio_tile_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	radio_tile_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	radio_tile_badge.offset_right = -14
	radio_tile_badge.offset_top = -12
	radio_tile.add_child(radio_tile_badge)

func _refresh_radio_tile() -> void:
	if radio_tile_covers == null or radio_page == null or radio_page.radio == null: return
	var radio = radio_page.radio
	var picks: Array[Dictionary] = []
	var seen := {}
	for pass_curated in [true, false]:
		for episode in radio.library:
			var show := str(episode.get("show", "")).strip_edges()
			if show.is_empty() or seen.has(show.to_lower()) or picks.size() >= 2: continue
			if pass_curated and not radio_page.CURATED_SHOWS.has(show.to_lower()): continue
			seen[show.to_lower()] = true
			picks.append(episode)
	var covers := radio_tile_covers.get_children()
	for i in covers.size():
		var episode: Dictionary = picks[i] if i < picks.size() else {"show": "WielerPraat"}
		covers[i].visible = i < picks.size() or i == 0
		covers[i].setup(str(episode.get("show", "")), str(episode.get("art", "")), radio.art)
	var fresh: int = radio_page.new_favourite_count()
	radio_tile_badge.text = (tr("RADIO_NEW_COUNT") % fresh).to_upper()
	radio_tile_badge.visible = fresh > 0

func _logo_tile(tile: Button, title: Label, detail: Label = null) -> void:
	tile.add_theme_stylebox_override("normal", MenuStyle.logo_card())
	var lit := MenuStyle.logo_card(MenuStyle.LOGO_BLUE, MenuStyle.TRACK_GOLD, 4, MenuStyle.NAVY)
	for state in ["hover", "pressed", "focus"]: tile.add_theme_stylebox_override(state, lit)
	tile.add_theme_stylebox_override("disabled", MenuStyle.logo_card(MenuStyle.IVORY, MenuStyle.LINE, 3, MenuStyle.LINE))
	title.add_theme_font_override("font", MenuStyle.display())
	tile.set_meta(&"logo_title", title)
	if detail != null: tile.set_meta(&"logo_detail", detail)
	for event in [tile.focus_entered, tile.focus_exited, tile.mouse_entered, tile.mouse_exited]:
		event.connect(_paint_logo_tile.bind(tile), CONNECT_DEFERRED)
	_paint_logo_tile(tile)

## Light tiles get navy text; the selected (blue) tile gets white text.
func _paint_logo_tile(tile: Button) -> void:
	if not is_instance_valid(tile) or tile.is_queued_for_deletion(): return
	var lit_up := not tile.disabled and (tile.has_focus() or tile.is_hovered() or tile.button_pressed)
	var title := tile.get_meta(&"logo_title") as Label if tile.has_meta(&"logo_title") else null
	var detail := tile.get_meta(&"logo_detail") as Label if tile.has_meta(&"logo_detail") else null
	if is_instance_valid(title): title.add_theme_color_override("font_color", Color.WHITE if lit_up else MenuStyle.NAVY)
	if is_instance_valid(detail): detail.add_theme_color_override("font_color", MenuStyle.ICE if lit_up else MenuStyle.SLATE)

func _build_configuration(layout: VBoxContainer) -> void:
	if avatar_game == null: return
	configuration_page = VBoxContainer.new()
	configuration_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(configuration_page)
	var back := _hub_button(configuration_page, "RACE_MENU_MAIN_MENU", _back_from_configuration)
	place_back(back, configuration_page)
	var tiles := HBoxContainer.new()
	tiles.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tiles.add_theme_constant_override("separation", 16)
	configuration_page.add_child(tiles)
	my_rider_tile = _personal_hub_tile(tiles, "MENU_MY_RIDER", "AVATAR_CONFIGURATION_HINT", "configuration_rider_box", show_avatar_editor)
	rider_database_tile = _personal_hub_tile(tiles, "MENU_RIDER_DATABASE", "RIDER_DATABASE_HINT", "rides", show_rider_database, Vector2(280, 200))
	configuration_page.add_spacer(false)
	avatar_editor = preload("res://avatar_editor.gd").new()
	avatar_editor.game = avatar_game
	avatar_editor.closed.connect(show_configuration)
	layout.add_child(avatar_editor)
	rider_database_page = preload("res://rider_database_page.gd").new()
	rider_database_page.store = avatar_game.rider_catalog_store
	rider_database_page.edit_requested.connect(_show_rider_editor)
	rider_database_page.add_requested.connect(_show_rider_editor)
	rider_database_page.import_requested.connect(_show_rider_import)
	layout.add_child(rider_database_page)
	var database_back := _hub_button(rider_database_page, "MENU_CONFIGURATION", _back_from_rider_database)
	place_back(database_back, rider_database_page)
	rider_editor = preload("res://catalog_rider_editor.gd").new()
	rider_editor.game = avatar_game
	rider_editor.store = avatar_game.rider_catalog_store
	rider_editor.closed.connect(_back_from_rider_editor)
	rider_editor.rider_added.connect(show_rider_database)
	layout.add_child(rider_editor)
	rider_import_page = preload("res://rider_import_review.gd").new()
	rider_import_page.store = avatar_game.rider_catalog_store
	rider_import_page.closed.connect(_back_from_rider_import)
	rider_import_page.imported.connect(_riders_imported)
	layout.add_child(rider_import_page)
	var import_back := _hub_button(rider_import_page, "MENU_RIDER_DATABASE", rider_import_page.cancel)
	place_back(import_back, rider_import_page)

func _build_performance(layout: VBoxContainer) -> void:
	performance_hub = VBoxContainer.new()
	performance_races = VBoxContainer.new()
	for content in [performance_hub, performance_races]:
		content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		layout.add_child(content)
		var back := _hub_button(content, "RACE_MENU_MAIN_MENU" if content == performance_hub else "PERFORMANCE_TITLE", show_hub if content == performance_hub else show_performance)
		place_back(back, content)
	var tiles := HBoxContainer.new()
	tiles.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tiles.add_theme_constant_override("separation", 16)
	performance_hub.add_child(tiles)
	tiles.size_flags_stretch_ratio = 1.0
	performance_hub.add_spacer(false)
	_personal_hub_tile(tiles, "PERFORMANCE_RACES", "", "rider", show_performance_races)
	_personal_hub_tile(tiles, "MENU_RECORDS", "", "palmares", show_records)
	var races := HBoxContainer.new()
	races.size_flags_vertical = Control.SIZE_EXPAND_FILL
	races.add_theme_constant_override("separation", 16)
	performance_races.add_child(races)
	performance_races.add_spacer(false)
	_personal_hub_tile(races, "PERFORMANCE_STANDALONE", "", "rides", show_activity_history.bind("race"))
	_personal_hub_tile(races, "PERFORMANCE_OMNIUM_ARCHIVE", "", "palmares", show_performance_archive)
	performance_page = preload("res://performance_page.gd").new()
	performance_page.menu = self
	layout.add_child(performance_page)
	place_back(performance_page.back_button, performance_page)
	var analytics := preload("res://ride_analysis_theme.gd")
	var sheet := layout.get_parent() as PanelContainer
	var original_sheet := sheet.get_theme_stylebox("panel")
	var analytics_sheet := MenuStyle.panel(analytics.CANVAS, analytics.LINE, 26, 16)
	analytics.quiet_button(performance_page.back_button)
	performance_page.visibility_changed.connect(func():
		var active := performance_page.visible
		sheet.add_theme_stylebox_override("panel", analytics_sheet if active else original_sheet)
		page_title.add_theme_font_override("font", analytics.strong() if active else MenuStyle.display())
		page_title.add_theme_color_override("font_color", analytics.INK if active else MenuStyle.NAVY)
		footer_label.add_theme_color_override("font_color", analytics.MUTED if active else MUTED))

func show_performance() -> void:
	_show_section(18, "PERFORMANCE_TITLE", performance_hub)

func show_performance_races() -> void:
	_show_section(19, "PERFORMANCE_RACES", performance_races)

func show_activity_history(section: String) -> void:
	performance_page.open(section)
	var title: String = {"race":"PERFORMANCE_RACE_HISTORY", "records":"MENU_RECORDS", "rides":"MENU_MY_RIDES", "power_records":"POWER_RECORDS_TITLE"}[section]
	_show_section(20, title, performance_page)

func show_saved_ride(id: String) -> void:
	var entry: Dictionary = get_node("/root/ActivityUploads").store.load_activity(id)
	if entry.is_empty(): return
	show_activity_history("rides")
	performance_page.show_detail(entry, null, true)

func show_performance_archive() -> void:
	tournament_page.open_archive_list()
	_show_section(7, "PERFORMANCE_OMNIUM_ARCHIVE", tournament_page)
	tournament_back.grab_focus.call_deferred()

func _build_hub(layout: VBoxContainer) -> void:
	hub_page = VBoxContainer.new()
	hub_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hub_page.add_theme_constant_override("separation", 16)
	layout.add_child(hub_page)
	var first_row := HBoxContainer.new()
	first_row.name = "WedstrijdenEnToernooien"
	first_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	first_row.add_theme_constant_override("separation", 16)
	hub_page.add_child(first_row)
	hub_button = _hub_tile(first_row, "MENU_RACES", "MENU_CHOOSE_YOUR_DISCIPLINE_AND_RACE_TO_WIN", [0], show_choices)
	_hub_tile(first_row, "MENU_TOURNAMENTS", "MENU_MULTIPLE_RACES_ONE_SET_OF_STANDINGS", [0], show_tournaments)
	var second_row := HBoxContainer.new()
	second_row.name = "ErgEnPistetraining"
	second_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	second_row.add_theme_constant_override("separation", 16)
	hub_page.add_child(second_row)
	_hub_tile(second_row, "MENU_ERG_TRAINING", "MENU_POWER_BASED_WORKOUTS_AND_FTP_TESTS", [], show_training)
	_hub_tile(second_row, "MENU_TRACK_TRAINING", "MENU_FREE_RIDING_DERNY_AND_SPECIFIC_TRACK_SESSIONS", [7], show_piste_training)
	var personal_row := HBoxContainer.new()
	personal_row.name = "Persoonlijk"
	personal_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	personal_row.add_theme_constant_override("separation", 16)
	hub_page.add_child(personal_row)
	configuration_tile = _personal_hub_tile(personal_row, "MENU_CONFIGURATION", "AVATAR_CONFIGURATION_HINT", "configuration_rider_box", show_configuration)
	_personal_hub_tile(personal_row, "PERFORMANCE_TITLE", "PERFORMANCE_TILE_HINT", "performance_awards", show_performance)
	_personal_hub_tile(personal_row, "MENU_MY_RIDES", "RIDES_TILE_HINT", "ride_analysis", show_activity_history.bind("rides"))
	radio_tile = _hub_tile(personal_row, "RADIO_TITLE", "RADIO_TILE_HINT", [], show_radio, MenuStyle.icon('<path d="M3 14v-3a9 9 0 0 1 18 0v3M3 14v4a2 2 0 0 0 2 2h2v-8H5a2 2 0 0 0-2 2ZM21 14v4a2 2 0 0 1-2 2h-2v-8h2a2 2 0 0 1 2 2Z"/>', MenuStyle.NAVY))
	for tile_row in [first_row, second_row, personal_row]:
		for tile in tile_row.get_children():
			var artwork: Control = tile.get_child(0).get_child(1)
			artwork.custom_minimum_size = Vector2(140 if tile_row == personal_row else 280, 168 if tile_row == personal_row else 200)
			if tile == radio_tile: artwork.custom_minimum_size.x = 116
			artwork.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			for preview in artwork.get_children():
				preview.custom_minimum_size = artwork.custom_minimum_size
			if tile_row == personal_row:
				var title: Label = tile.get_child(0).get_child(0).get_child(0)
				title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				title.add_theme_font_size_override("font_size", 28)
	_style_radio_tile()
	_apply_logo_hub_style()
	races_back = _hub_button(choice_page, "RACE_MENU_MAIN_MENU", show_hub)
	races_back.reparent(page_header)
	page_header.move_child(races_back, 0)
	races_back.custom_minimum_size = Vector2(190, 48)
	races_back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	MenuStyle.primary(races_back)
	choice_page.visibility_changed.connect(func(): races_back.visible = choice_page.visible)
	races_back.visible = choice_page.visible
	training_page = VBoxContainer.new()
	training_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(training_page)
	var workout_scroll := ScrollContainer.new()
	workout_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	training_page.add_child(workout_scroll)
	var workout_margin := MarginContainer.new()
	workout_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]: workout_margin.add_theme_constant_override("margin_" + side, 8)
	workout_scroll.add_child(workout_margin)
	var workout_sections := VBoxContainer.new()
	workout_sections.add_theme_constant_override("separation", 20)
	workout_margin.add_child(workout_sections)
	fixed_workout_grid = GridContainer.new()
	fixed_workout_grid.name = "VasteTestsEnEditor"
	fixed_workout_grid.columns = 4
	fixed_workout_grid.add_theme_constant_override("h_separation", 16)
	workout_sections.add_child(fixed_workout_grid)
	var custom_header := HBoxContainer.new()
	custom_header.add_theme_constant_override("separation", 18)
	workout_sections.add_child(custom_header)
	var custom_title := label("MENU_CUSTOM_WORKOUTS", 27)
	custom_title.add_theme_font_override("font", MenuStyle.display())
	custom_header.add_child(custom_title)
	var divider := HSeparator.new()
	divider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	custom_header.add_child(divider)
	var import_button := Button.new()
	import_button.text = "MENU_IMPORT_ZWO"
	import_button.custom_minimum_size = Vector2(190, 48)
	import_button.pressed.connect(func(): show_workout_editor(); workout_editor_page._open())
	custom_header.add_child(import_button)
	var custom_filters := HBoxContainer.new()
	custom_filters.add_theme_constant_override("separation", 16)
	workout_sections.add_child(custom_filters)
	custom_filters.add_child(label("MENU_DURATION", 19, MUTED))
	custom_duration_filter = OptionButton.new()
	for caption in [String(TranslationServer.translate("MENU_ALL_DURATIONS")), String(TranslationServer.translate("MENU_UNDER_30_MIN")), String(TranslationServer.translate("MENU_30_60_MIN")), String(TranslationServer.translate("MENU_OVER_60_MIN"))]: custom_duration_filter.add_item(caption)
	custom_filters.add_child(custom_duration_filter)
	custom_filters.add_child(label("MENU_INTENSITY", 19, MUTED))
	custom_intensity_filter = OptionButton.new()
	custom_intensity_filter.add_item("MENU_ALL_INTENSITIES")
	var intensity_art := preload("res://workout_intensity.gd")
	for level in range(1, 6):
		custom_intensity_filter.add_icon_item(intensity_art.meter_texture(level), intensity_art.LABELS[level])
	custom_intensity_filter.add_item("MENU_FREE_RIDING_ONLY")
	custom_intensity_filter.tooltip_text = "MENU_AVERAGE_PLANNED_TARGET_POWER_AS_A_PERCENTAGE_OF_FTP_WEIGHTED_BY_DURATI"
	custom_filters.add_child(custom_intensity_filter)
	for filter in [custom_duration_filter, custom_intensity_filter]: filter.item_selected.connect(func(_index): apply_workout_filters())
	custom_workout_empty = label("MENU_NO_CUSTOM_WORKOUTS_YET_CREATE_A_WORKOUT_IN_THE_EDITOR_OR_IMPORT_A_ZWO_", 20, MUTED)
	custom_workout_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	workout_sections.add_child(custom_workout_empty)
	workout_grid = GridContainer.new()
	workout_grid.columns = 3
	workout_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workout_grid.add_theme_constant_override("h_separation",16)
	workout_grid.add_theme_constant_override("v_separation",16)
	workout_sections.add_child(workout_grid)
	var training_back := _hub_button(training_page,"RACE_MENU_MAIN_MENU",show_hub)
	place_back(training_back, training_page)
	erg_help_button = Button.new()
	erg_help_button.text = "TRAINING_MENU_CARD_INSTRUCTIONS_AND_CONTROLS"
	erg_help_button.icon = MenuStyle.icon(preload("res://training_menu_card.gd").HELP_MARK, MenuStyle.BLUE)
	erg_help_button.custom_minimum_size.y = 48
	erg_help_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	erg_help_button.pressed.connect(func(): show_piste_help() if piste_page.visible else show_erg_help())
	page_header.add_child(erg_help_button)
	erg_help_page = preload("res://erg_help.gd").new()
	piste_help_page = preload("res://piste_help.gd").new()
	for help in [erg_help_page, piste_help_page]:
		layout.add_child(help)
		place_back(help.back_button, help)
		help.back_requested.connect(func(): help_return.call())
		help.hide()
	piste_page = VBoxContainer.new()
	piste_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(piste_page)
	for screen in [training_page, piste_page]:
		screen.visibility_changed.connect(func(): erg_help_button.visible = training_page.visible or piste_page.visible)
	erg_help_button.visible = training_page.visible
	var piste_grid := GridContainer.new()
	piste_grid.columns = 3
	piste_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	piste_grid.add_theme_constant_override("h_separation", 16)
	piste_grid.add_theme_constant_override("v_separation", 16)
	piste_page.add_child(piste_grid)
	piste_tiles["free_ride"] = _hub_tile(piste_grid,"RACE_MENU_FREE_TRAINING","MENU_FREE_RIDING_LAP_TIMES_AND_FOUR_COLOURED_PACERS",[],show_piste_exercise.bind("free_ride"),Preview.make(self,"free_training").get_texture())
	piste_tiles["derny"] = _hub_tile(piste_grid,"TRAINING_HISTORY_DERNY_TRAINING","MENU_FOLLOW_THE_PACER_AND_INCREASE_THE_PACE_TOGETHER",[],show_derny,Preview.make(self,"derny_training").get_texture())
	piste_tiles["flying_start"] = _hub_tile(piste_grid,"RACE_MENU_FLYING_START","MENU_USE_THE_BANKING_AND_IMPROVE_YOUR_SPEED_AT_THE_LINE",[],show_piste_exercise.bind("flying_start"),Preview.make(self,"flying_training").get_texture())
	piste_tiles["take_lap"] = _hub_tile(piste_grid,"RACE_MENU_GAIN_A_LAP","MENU_GAIN_A_LAP_ON_A_PELOTON_RIDING_AT_A_CONSTANT_PACE",[0],show_piste_exercise.bind("take_lap"))
	piste_tiles["madison"] = _hub_tile(piste_grid,"MENU_MADISON_EXCHANGE_TRAINING","MENU_PRACTISE_10_OR_20_HAND_SLING_EXCHANGES_WITH_YOUR_TEAMMATE",[4],show_madison_training)
	var history_tile := _hub_tile(piste_grid,"RACE_MENU_SAVED_TRAINING_SESSIONS","MENU_VIEW_YOUR_PREVIOUS_TRAINING_SESSIONS_AND_PERFORMANCES",[],show_training_history)
	var history_images: HBoxContainer = history_tile.get_child(0).get_child(1)
	var old_history_art := history_images.get_child(0)
	history_images.remove_child(old_history_art)
	old_history_art.queue_free()
	history_images.add_child(preload("res://training_history_art.gd").new())
	for tile in piste_grid.get_children():
		var old_content: HBoxContainer = tile.get_child(0)
		var copy: VBoxContainer = old_content.get_child(0)
		var images: HBoxContainer = old_content.get_child(1)
		var gallery := VBoxContainer.new()
		gallery.name = "PisteTileContent"
		gallery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		gallery.offset_left = 12; gallery.offset_right = -12
		gallery.offset_top = 12; gallery.offset_bottom = -12
		gallery.add_theme_constant_override("separation", 10)
		gallery.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(gallery)
		images.reparent(gallery)
		images.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		images.size_flags_vertical = Control.SIZE_EXPAND_FILL
		copy.reparent(gallery)
		copy.size_flags_vertical = Control.SIZE_SHRINK_END
		var title: Label = copy.get_child(0)
		title.text = tile.name
		title.add_theme_font_size_override("font_size", 26)
		title.custom_minimum_size.y = 62
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		copy.get_child(1).hide()
		for artwork in images.get_children():
			if artwork is TextureRect:
				tile.set_meta("preview_texture", artwork.texture)
				artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			artwork.custom_minimum_size = Vector2(0, 180)
			artwork.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			artwork.size_flags_vertical = Control.SIZE_EXPAND_FILL
		old_content.free()
	var piste_back := _hub_button(piste_page,"RACE_MENU_MAIN_MENU",show_hub)
	place_back(piste_back, piste_page)
	derny_page = preload("res://derny_training.gd").new()
	layout.add_child(derny_page)
	derny_page.game = avatar_game
	var derny_card := preload("res://training_menu_card.gd").new()
	derny_card.configure(self, derny_page, [derny_page.start_speed_row, derny_page.pace_row, derny_page.blocks_row, derny_page.waits_choice], derny_page.motor_picker, show_piste_help)
	derny_page.set_meta("preparation_card", derny_card)
	derny_page.back_requested.connect(_piste_back_requested.bind(derny_page))
	derny_page.environment_requested.connect(_piste_environment)
	derny_page.details_requested.connect(show_saved_ride)
	derny_page.upload_requested.connect(func(activity): training_upload_requested.emit(activity))
	exercise_page = preload("res://piste_exercise_page.gd").new()
	exercise_page.records_store = training_store
	layout.add_child(exercise_page)
	exercise_page.game = avatar_game
	var exercise_card := preload("res://training_menu_card.gd").new()
	var exercise_art: Texture2D = piste_tiles["flying_start"].get_meta("preview_texture")
	exercise_card.configure(self, exercise_page, [exercise_page.tempo_row, exercise_page.limit_row, exercise_page.pacer_box], exercise_card.picture(exercise_art), show_piste_help)
	exercise_page.set_meta("preparation_card", exercise_card)
	for kind in ["free_ride", "flying_start", "take_lap"]:
		exercise_card.exercise_previews[kind] = piste_tiles[kind].get_meta("preview_texture")
	exercise_page.back_requested.connect(_piste_back_requested.bind(exercise_page))
	exercise_page.environment_requested.connect(_exercise_environment)
	exercise_page.details_requested.connect(show_saved_ride)
	exercise_page.upload_requested.connect(func(activity): training_upload_requested.emit(activity))
	madison_page = preload("res://madison_training.gd").new()
	layout.add_child(madison_page)
	madison_page.game = avatar_game
	var madison_card := preload("res://training_menu_card.gd").new()
	madison_card.configure(self, madison_page, [madison_page.difficulty, madison_page.count, madison_page.unlock_label], madison_card.picture(piste_tiles["madison"].get_meta("preview_texture")), show_piste_help)
	madison_page.set_meta("preparation_card", madison_card)
	madison_page.back_requested.connect(_piste_back_requested.bind(madison_page))
	madison_page.environment_requested.connect(_madison_environment)
	madison_page.upload_requested.connect(func(activity): training_upload_requested.emit(activity))
	tournament_page = preload("res://omnium/omnium_page.gd").new()
	tournament_page.menu = self
	layout.add_child(tournament_page)
	tournament_back = tournament_page.back_button
	place_back(tournament_back, tournament_page)
	sprint_tournament_page = preload("res://sprint_tournament/sprint_page.gd").new()
	sprint_tournament_page.menu = self
	layout.add_child(sprint_tournament_page)
	place_back(sprint_tournament_page.back_button, sprint_tournament_page)
	sprint_omnium_page = preload("res://sprint_omnium/sprint_omnium_page.gd").new()
	sprint_omnium_page.menu = self
	layout.add_child(sprint_omnium_page)
	place_back(sprint_omnium_page.back_button, sprint_omnium_page)
	workout_editor_page = preload("res://workout_editor.gd").new()
	workout_editor_page.library = workout_library
	layout.add_child(workout_editor_page)
	place_back(workout_editor_page.back_button, workout_editor_page)
	workout_editor_page.workout_saved.connect(func(_id): refresh_workout_tiles())
	workout_editor_page.workout_deleted.connect(func(_id): refresh_workout_tiles())
	workout_editor_page.back_requested.connect(show_training)
	workout_editor_page.start_requested.connect(func(id):
		show_workout(id)
		workout_play_page.begin()) # Without a trainer the start page stays open and says what is missing.
	ftp_page = preload("res://ftp_training.gd").new()
	layout.add_child(ftp_page)
	var ftp_card := preload("res://training_menu_card.gd").new()
	ftp_page.set_meta("preparation_card", ftp_card)
	ftp_card.configure(self, ftp_page, [ftp_page.warmup_hint], ftp_card.chart(preload("res://ftp_ramp.gd").preview_blocks(ftp_page.player_profile.ftp())), show_erg_help)
	ftp_page.back_requested.connect(show_training)
	ftp_page.upload_requested.connect(func(activity): training_upload_requested.emit(activity))
	ftp_page.environment_requested.connect(_training_environment)
	workout_play_page = preload("res://workout_training.gd").new()
	workout_play_page.menu = self
	layout.add_child(workout_play_page)
	var workout_card := preload("res://training_menu_card.gd").new()
	workout_card.configure(self, workout_play_page, [workout_play_page.ftp_caption, workout_play_page.ftp_input], workout_card.chart(), show_erg_help)
	workout_play_page.set_meta("preparation_card", workout_card)
	workout_play_page.back_requested.connect(show_training)
	workout_play_page.edit_requested.connect(edit_workout)
	workout_play_page.environment_requested.connect(_workout_environment)
	if workout_library.folder == workout_library.DEFAULT_FOLDER: preload("res://workout_starters.gd").offer(workout_library)
	refresh_workout_tiles()
	session_panel = PanelContainer.new()
	session_panel.position = Vector2(30, 30)
	session_panel.custom_minimum_size = Vector2(600, 0)
	session_panel.size = Vector2(600, 0)
	session_panel.add_theme_stylebox_override("panel", MenuStyle.panel(MenuStyle.IVORY, MenuStyle.LINE, 24, 14))
	add_child(session_panel)
	session_panel.hide()
	ftp_ramp_hud = preload("res://ftp_ramp_hud.gd").new()
	add_child(ftp_ramp_hud)
	ftp_ramp_hud.hide()
	erg_pause = preload("res://erg_pause.gd").new()
	erg_pause.workout_page = workout_play_page
	erg_pause.test_page = ftp_page
	add_child(erg_pause)
	piste_pause = preload("res://piste_pause.gd").new()
	add_child(piste_pause)
	ftp_ramp_hud.stop_requested.connect(erg_pause.ask)

## A workout or FTP test is being ridden, so buttons control the ride and not the menu.
func erg_running() -> bool:
	return ftp_ramp_hud != null and ftp_ramp_hud.visible and (workout_play_page.active_environment or ftp_page.test.running() or ftp_page.twenty_warmup)

func _process(_delta: float) -> void:
	if ftp_ramp_hud != null and ftp_ramp_hud.visible and ftp_page != null:
		if workout_play_page.active_environment: ftp_ramp_hud.update_workout(workout_play_page)
		else: ftp_ramp_hud.update_ftp(ftp_page)
	if erg_pause != null: erg_pause.refresh()
	if piste_pause != null: piste_pause.refresh()

func _training_environment(active: bool) -> void:
	if active:
		ftp_ramp_hud.reset_for_session()
		if ftp_page.get_parent() != session_panel: ftp_page.reparent(session_panel)
		menu_margin.hide()
		menu_tint.hide()
		# Keep the session controller processing offscreen, never draw its menu layout
		# over the velodrome. The race-style HUD owns all visible training widgets.
		session_panel.position = Vector2(-3000, -3000)
		session_panel.show()
		ftp_ramp_hud.show()
	else:
		ftp_ramp_hud.hide()
		if ftp_page.get_parent() != menu_layout: ftp_page.reparent(menu_layout)
		session_panel.hide()
		session_panel.position = Vector2(30, 30)
		menu_margin.show()
		menu_tint.show()
	training_environment_requested.emit(active)

func _hide_hub_pages() -> void:
	if hub_page == null: return
	# A finished FTP session must never leave its floating session panel over races or menus.
	if ftp_ramp_hud != null: ftp_ramp_hud.hide()
	if session_panel != null:
		session_panel.hide()
		if ftp_page != null and ftp_page.get_parent() == session_panel:
			ftp_page.reparent(menu_layout)
		if workout_play_page != null and workout_play_page.get_parent() == session_panel:
			workout_play_page.reparent(menu_layout)
	menu_margin.show()
	menu_tint.show()
	if avatar_editor != null: avatar_editor.stop_preview()
	if rider_editor != null: rider_editor.stop_preview()
	for node in [hub_page, radio_page, configuration_page, avatar_editor, rider_database_page, rider_editor, rider_import_page, performance_hub, performance_races, performance_page, training_page, piste_page, derny_page, exercise_page, madison_page, tournament_page, sprint_tournament_page, sprint_omnium_page, ftp_page, workout_editor_page, workout_play_page, erg_help_page, piste_help_page]:
		if node != null: node.hide()

func set_breadcrumb(caption: String) -> void:
	breadcrumb.text = caption
	breadcrumb.visible = not caption.is_empty()

func _show_section(index: int, caption: String, node: Control) -> void:
	if madison_page.scene != null and madison_page.scene.active: _madison_environment(false)
	if derny_page.scene != null and derny_page.scene.active: _piste_environment(false)
	if exercise_page.scene != null and exercise_page.scene.active: _exercise_environment(false)
	if workout_play_page.test.running(): workout_play_page.finish(String(TranslationServer.translate("MAIN_LEAVE_TRAINING")))
	if ftp_page.test.running() or ftp_page.twenty_warmup: ftp_page.finish(String(TranslationServer.translate("MENU_EXIT_TEST")))
	_hide_hub_pages()
	for child in [choice_page, settings_page, pursuit_flow, startlist_page]: child.hide()
	page = index
	page_title.add_theme_font_size_override("font_size", 44)
	page_title.text = caption
	set_breadcrumb("")
	footer_label.show()
	node.show()
	var candidates: Array[Control] = preload("res://ride_navigation.gd").controls(node)
	if candidates.is_empty(): candidates = preload("res://ride_navigation.gd").controls(page_header)
	var focus: Control = candidates[0] if not candidates.is_empty() else null
	if node == hub_page: focus = hub_button
	if node == radio_page: focus = radio_page.back_button
	if node == configuration_page: focus = my_rider_tile
	if node == training_page: focus = ftp_tile
	if node == piste_page: focus = piste_tiles["free_ride"]
	if node == derny_page: focus = derny_page.derny_motor_button if derny_page.selected_activity.is_empty() else _result_focus(derny_page)
	if node == exercise_page: focus = exercise_page.tempo_input.get_line_edit() if exercise_page.kind == "take_lap" else _result_focus(exercise_page)
	if node == madison_page: focus = madison_page.difficulty if madison_page.selected_activity.is_empty() else _result_focus(madison_page)
	if node == workout_editor_page: focus = workout_editor_page.name_edit
	if node == workout_play_page: focus = workout_play_page.start_button if not workout_play_page.start_button.disabled else workout_play_page.back_button
	if node == ftp_page: focus = ftp_page.start_button if not ftp_page.start_button.disabled else ftp_page.back_button
	if focus != null:
		var reference: WeakRef = weakref(focus)
		(func():
			var target := reference.get_ref() as Control
			if target != null and target.is_visible_in_tree(): target.grab_focus()).call_deferred()

## After a ride the report comes first; a stray button press must not start the next one.
func _result_focus(training: Control) -> Control:
	var target: Control = training.report.focus_target() if training.report != null and training.report.visible else null
	if target != null: return target
	return training.back_button if training.start_button.disabled or not training.selected_activity.is_empty() else training.start_button

func _refresh_configuration_art() -> void:
	if avatar_game == null: return
	var country: String = avatar_game.get_player_appearance_base().get("country", "belgium")
	if country == configuration_art_country: return
	configuration_art_country = country
	for art in configuration_art:
		art.set_configuration_country(country)

func show_radio() -> void:
	if radio_page == null or page == RADIO_PAGE: return
	_show_section(RADIO_PAGE, "RADIO_TITLE", radio_page)

func _back_from_radio() -> void:
	show_hub()
	radio_tile.grab_focus.call_deferred()

func show_hub() -> void:
	_refresh_configuration_art()
	_refresh_radio_tile()
	_show_section(0, "MENU_WELCOME_TO_VELODROME", hub_page)

func show_configuration() -> void:
	if configuration_page == null: return
	_refresh_configuration_art()
	_show_section(CONFIGURATION_PAGE, "MENU_CONFIGURATION", configuration_page)

func _back_from_configuration() -> void:
	show_hub()
	configuration_tile.grab_focus.call_deferred()

func show_avatar_editor() -> void:
	_show_section(AVATAR_PAGE, "MENU_MY_RIDER", avatar_editor)
	avatar_editor.begin()

func show_rider_database(preferred_id: String = "") -> void:
	rider_database_page.reload(preferred_id)
	_show_section(RIDER_DATABASE_PAGE, "MENU_RIDER_DATABASE", rider_database_page)
	if not preferred_id.is_empty():
		rider_database_page.table.grab_focus.call_deferred()

func _back_from_rider_database() -> void:
	show_configuration()
	rider_database_tile.grab_focus.call_deferred()

func _show_rider_editor(rider: Dictionary = {}) -> void:
	if page != RIDER_DATABASE_PAGE: return
	_show_section(RIDER_EDITOR_PAGE, "RIDER_DATABASE_ADD" if rider.is_empty() else "RIDER_DATABASE_EDIT", rider_editor)
	rider_editor.begin_rider(rider)

func _back_from_rider_editor() -> void:
	show_rider_database()
	if rider_editor.creating:
		rider_database_page.add_button.grab_focus.call_deferred()
	elif rider_database_page.table.get_selected() != null:
		rider_database_page.table.grab_focus.call_deferred()

func _show_rider_import() -> void:
	if page != RIDER_DATABASE_PAGE: return
	_show_section(RIDER_IMPORT_PAGE, "RIDER_IMPORT_IMPORT", rider_import_page)
	rider_import_page.begin()
	rider_import_page.open_file()

func _back_from_rider_import() -> void:
	show_rider_database()
	rider_database_page.import_button.grab_focus.call_deferred()

func _riders_imported(added: int, replaced: int) -> void:
	_back_from_rider_import()
	rider_database_page.status.text = tr("RIDER_IMPORT_RESULT") % [added, replaced]

func show_training() -> void:
	refresh_workout_tiles()
	_show_section(6, "MENU_ERG_TRAINING", training_page)

func show_erg_help() -> void:
	_show_help(ERG_HELP_PAGE, "ERG_HELP_TITLE", erg_help_page, show_training, [ftp_page, workout_play_page])

func show_piste_help() -> void:
	var topic := ""
	for item in [[derny_page, "derny"], [exercise_page, exercise_page.kind], [madison_page, "madison"]]:
		if item[0].is_visible_in_tree(): topic = item[1]
	piste_help_page.topic = topic
	var title: String = "PISTE_HELP_TITLE" if topic.is_empty() else tr("PISTE_HELP_TOPIC") % tr(piste_help_page.TITLES[topic])
	_show_help(PISTE_HELP_PAGE, title, piste_help_page, show_piste_training, [derny_page, exercise_page, madison_page])

## Opens from a training menu and from a preparation card, and goes back to the same place.
func _show_help(index: int, title: String, help: Control, go_back: Callable, screens: Array) -> void:
	var opener: Button = erg_help_button
	for screen in screens:
		if screen.is_visible_in_tree():
			opener = screen.get_meta("preparation_card").help_toggle
			go_back = _show_section.bind(page, page_title.text, screen)
	help_return = func():
		go_back.call()
		opener.grab_focus.call_deferred()
	help.keyboard = keyboard_mapping
	help.handlebar = avatar_game.ride_mapping if avatar_game != null else preload("res://ride_mapping.gd").new()
	help.refresh()
	_show_section(index, title, help)

func _piste_back_requested(training) -> void:
	if training == exercise_page and not exercise_page.omnium_origin.is_empty():
		exercise_page.omnium_origin = ""
		tournament_page.opened = true
		tournament_page.editing = false
		tournament_page.refresh()
		_show_section(7, "MENU_OMNIUM", tournament_page)
		tournament_back.grab_focus.call_deferred()
		return
	show_piste_training()

func show_piste_training() -> void:
	_show_section(11, "MENU_TRACK_TRAINING", piste_page)

func show_madison_training(new_training: bool = true) -> void:
	if new_training:
		_clear_training_videos(madison_page)
		madison_page.prepare_new_training()
	_show_section(16,"MENU_MADISON_EXCHANGE_TRAINING",madison_page)

func _madison_environment(active: bool) -> void:
	madison_environment_requested.emit(active)
	if active and not madison_page.session.running(): return
	session_panel.hide()
	menu_margin.visible = not active
	menu_tint.visible = not active

func show_derny(new_training: bool = true) -> void:
	if new_training:
		_clear_training_videos(derny_page)
		derny_page.prepare_new_training()
	_show_section(12, "TRAINING_HISTORY_DERNY_TRAINING", derny_page)

func show_piste_exercise(kind: String, new_training: bool = true) -> void:
	# Opening the result of the same ride must preserve its return destination.
	if new_training:
		exercise_page.omnium_origin = ""
		_clear_training_videos(exercise_page)
		exercise_page.prepare_new_training()
		if kind == "flying_start": exercise_page.records_table.set_venue(venue_id)
	exercise_page.configure(kind)
	_show_section(15,preload("res://piste_exercise_session.gd").title(kind),exercise_page)
func _exercise_environment(active: bool) -> void:
	exercise_environment_requested.emit(active)
	if active and not exercise_page.session.running(): return
	session_panel.hide()
	menu_margin.visible = not active
	menu_tint.visible = not active

func _clear_training_videos(page: Control) -> void:
	if is_instance_valid(avatar_game): avatar_game.clear_training_videos(page)

## The same list and analysis as My Rides, limited to the trainings of one menu.
func show_erg_history() -> void:
	_clear_training_videos(ftp_page)
	_clear_training_videos(workout_play_page)
	performance_page.open("rides", "erg")
	_show_section(20, "MENU_HISTORY_ERG_TRAINING", performance_page)

func show_training_history() -> void:
	for page in [derny_page, exercise_page, madison_page]: _clear_training_videos(page)
	performance_page.open("rides", "piste")
	_show_section(20, "PISTE_HISTORY", performance_page)

func _piste_environment(active: bool) -> void:
	piste_environment_requested.emit(active)
	if active:
		if not derny_page.session.running(): return
		menu_margin.hide()
		menu_tint.hide()
		session_panel.hide()
	else:
		session_panel.hide()
		menu_margin.show()
		menu_tint.show()

func show_sprint_tournament() -> void:
	sprint_tournament_page.refresh()
	_show_section(29, "SPRINT_TOURNAMENT", sprint_tournament_page)

func show_sprint_omnium() -> void:
	sprint_omnium_page.refresh()
	_show_section(SPRINT_OMNIUM_PAGE, "SPRINT_OMNIUM", sprint_omnium_page)

## Herhaling van een bewaarde finale, vanuit de uitslagenpagina van het sprint-omnium.
func play_sprint_omnium_film(film_id: String, tournament: Dictionary) -> void:
	var film := preload("res://sprint_omnium/sprint_omnium_film.gd").read(film_id)
	if film.is_empty() or avatar_game == null: return
	var lines := preload("res://sprint_omnium/sprint_omnium_lines.gd")
	avatar_game.highlight_player.start_clips(avatar_game, preload("res://sprint_omnium/sprint_omnium_film.gd").to_clips(film),
		"%s · %s" % [tr("SPRINT_OMNIUM"), lines.title(film.kind)], func():
			show_sprint_omnium()
			sprint_omnium_page.show_result(tournament))

func show_tournaments() -> void:
	tournament_page.result_index = -1
	tournament_page.archived_tournament = {}; tournament_page.archive_list = false
	tournament_page.opened = false
	tournament_page.editing = false
	tournament_page.choosing_startlist = false
	tournament_page.refresh()
	_show_section(7, "MENU_TOURNAMENTS", tournament_page)
	tournament_back.grab_focus.call_deferred()

func _workout_tile(caption: String, description: String, action: Callable, workout_blocks: Array = [], destination: GridContainer = null, badge_text: String = "") -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0,210)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.tooltip_text = caption
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.accessibility_name = caption
	(workout_grid if destination == null else destination).add_child(button)
	var content := VBoxContainer.new()
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 18; content.offset_right = -18; content.offset_top = 14; content.offset_bottom = -14
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := preload("res://training_tile_art.gd").new()
	if not workout_blocks.is_empty(): art.set_workout(workout_blocks)
	art.custom_minimum_size.y = 64
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(art)
	var title := label(caption,26)
	# One line: with a second one the lowest row falls out of the tile. The tooltip has the full name.
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_override("font",MenuStyle.display())
	content.add_child(title)
	if not badge_text.is_empty():
		var badge := label(badge_text, 13, MenuStyle.BLUE)
		badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		badge.add_theme_stylebox_override("normal", MenuStyle.panel(MenuStyle.PALE, Color.TRANSPARENT, 6, 6))
		content.add_child(badge)
	var detail := label(description,18,MUTED)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(detail)
	_logo_tile(button, title, detail)
	button.pressed.connect(action)
	return button
func refresh_workout_tiles() -> void:
	for child in workout_grid.get_children(): workout_grid.remove_child(child); child.queue_free()
	for child in fixed_workout_grid.get_children(): fixed_workout_grid.remove_child(child); child.queue_free()
	ftp_tile = _workout_tile("MENU_FTP_RAMP_TEST","MENU_DETERMINE_YOUR_FTP_AND_SAVE_IT_IN_YOUR_PROFILE",show_ftp,preload("res://ftp_ramp.gd").preview_blocks(preload("res://player_profile.gd").new().ftp()),fixed_workout_grid,"MENU_STANDARD_VELODROME_TEST")
	_workout_tile("MENU_20_MINUTE_FTP_TEST","MENU_5_MINUTES_OF_WARM_UP_20_MINUTES_OF_SELF_PACED_POWER_FTP_95_OF_AVERAGE_",show_ftp_twenty,_twenty_ftp_preview(),fixed_workout_grid,"MENU_STANDARD_TEST")
	editor_tile = _workout_tile("MENU_WORKOUT_EDITOR","MENU_CREATE_A_CUSTOM_WORKOUT_OR_EDIT_AN_EXISTING_ONE",show_workout_editor,[],fixed_workout_grid,"MENU_EDITOR")
	_tile_symbol(editor_tile, '<path d="M14.5 5.5l4 4L8 20H4v-4zM12.5 7.5l4 4"/>')
	var history := _workout_tile("MENU_HISTORY","MENU_ALL_COMPLETED_ERG_SESSIONS_AND_FTP_TESTS",show_erg_history,[],fixed_workout_grid,"MENU_RESULTS")
	_tile_symbol(history, '<path d="M4 5v14h16M7.5 15l3.5-4 3 2.500 5-6"/>')
	for tile in fixed_workout_grid.get_children(): tile.custom_minimum_size.y = 224
	saved_workout_tiles.clear()
	for item in workout_library.all_workouts():
		var seconds: float = workout_library.total_seconds(item.blocks)
		var effort: Dictionary = workout_library.expected_effort(item.blocks)
		var intensity: float = effort.power
		var intensity_text := String(TranslationServer.translate("MENU_FREE_RIDING")) if intensity < 0 else workout_library.tss_text(effort)
		var tile := _workout_tile(item.name,String(TranslationServer.translate("MENU_D_S_D_MINUTES_S")) % [item.blocks.size(),tr("MENU_BLOCK") if item.blocks.size() == 1 else tr("MENU_BLOCKS"),int(ceil(seconds/60)),intensity_text],show_workout.bind(str(item.id)),item.blocks)
		var intensity_badge := preload("res://workout_intensity.gd").new()
		intensity_badge.configure(intensity)
		tile.get_child(0).add_child(intensity_badge)
		tile.tooltip_text += "\n" + intensity_badge.tooltip_text
		tile.set_meta("duration_s", seconds)
		tile.set_meta("intensity", intensity)
		tile.set_meta("workout_id", str(item.id))
		_favorite_star(tile, str(item.id), item.get("favorite", false) == true)
		saved_workout_tiles.append(tile)
	apply_workout_filters()

func _tile_symbol(tile: Button, mark: String) -> void:
	tile.get_child(0).get_child(0).symbol = MenuStyle.icon(mark, MenuStyle.LOGO_BLUE, 96)

## A star in the corner. Favourites come first in the list.
func _favorite_star(tile: Button, id: String, favorite: bool) -> void:
	tile.get_child(0).get_child(0).right_inset = 56.0
	var star := Button.new()
	star.name = "Favorite"
	star.toggle_mode = true
	star.button_pressed = favorite
	star.icon = _star_icon(favorite)
	star.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	star.tooltip_text = "ERG_FAVORITE_REMOVE" if favorite else "ERG_FAVORITE_ADD"
	star.accessibility_name = star.tooltip_text
	star.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "pressed", "hover_pressed", "hover"]:
		star.add_theme_stylebox_override(state, MenuStyle.panel(MenuStyle.PALE, MenuStyle.TRACK_GOLD if state.begins_with("hover") else MenuStyle.LINE, 4, 10))
	star.add_theme_stylebox_override("focus", MenuStyle.focus_ring(10))
	tile.add_child(star)
	star.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	star.offset_left = -66; star.offset_right = -18; star.offset_top = 18; star.offset_bottom = 66
	star.pressed.connect(_toggle_favorite.bind(id, not favorite), CONNECT_DEFERRED)

static func _star_icon(filled: bool) -> Texture2D:
	var image := Image.new()
	image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 24 24"><path d="M12 2.800l2.850 5.900 6.450.900-4.700 4.500 1.150 6.450L12 17.450 6.250 20.550 7.400 14.100 2.700 9.600l6.450-.900z" fill="%s" stroke="#0a1b49" stroke-width="1.600" stroke-linejoin="round"/></svg>' % ("#ffd064" if filled else "none"))
	return ImageTexture.create_from_image(image)

func _toggle_favorite(id: String, favorite: bool) -> void:
	if not workout_library.set_favorite(id, favorite): return
	refresh_workout_tiles()
	for tile in saved_workout_tiles:
		if tile.get_meta("workout_id") == id and tile.is_visible_in_tree(): tile.get_node("Favorite").grab_focus()

func apply_workout_filters() -> void:
	var visible_count := 0
	for tile in saved_workout_tiles:
		var seconds: float = tile.get_meta("duration_s")
		var intensity: float = tile.get_meta("intensity")
		var duration_matches: bool = [true, seconds < 1800, seconds >= 1800 and seconds <= 3600, seconds > 3600][custom_duration_filter.selected]
		var level: int = workout_library.intensity_level(intensity)
		var selected_level := custom_intensity_filter.selected
		var intensity_matches: bool = selected_level == 0 or (level == selected_level if selected_level < 6 else level == 0)
		tile.visible = duration_matches and intensity_matches
		if tile.visible: visible_count += 1
	custom_workout_empty.visible = visible_count == 0
	custom_workout_empty.text = "MENU_NO_CUSTOM_WORKOUTS_YET_CREATE_A_WORKOUT_IN_THE_EDITOR_OR_IMPORT_A_ZWO_" if saved_workout_tiles.is_empty() else "MENU_NO_CUSTOM_WORKOUTS_MATCH_THESE_FILTERS_CHOOSE_ANOTHER_DURATION_OR_INTE"
func show_workout(id: String) -> void:
	var item: Dictionary = workout_library.get_workout(id)
	if item.is_empty(): return
	_clear_training_videos(workout_play_page)
	workout_play_page.load_workout(item)
	_show_section(14,str(item.name),workout_play_page)
func edit_workout(id: String) -> void:
	show_workout_editor()
	workout_editor_page.load_workout(id)
func _workout_environment(active: bool) -> void:
	if active:
		ftp_ramp_hud.reset_for_session()
		session_panel.position = Vector2(-3000,-3000)
		ftp_ramp_hud.show()
		if workout_play_page.get_parent() != session_panel: workout_play_page.reparent(session_panel)
		menu_margin.hide(); menu_tint.hide(); session_panel.show()
	else:
		ftp_ramp_hud.hide()
		session_panel.position = Vector2(30,30)
		if workout_play_page.get_parent() != menu_layout: workout_play_page.reparent(menu_layout)
		session_panel.hide(); menu_margin.show(); menu_tint.show()
	workout_environment_requested.emit(active)

func show_workout_editor() -> void:
	workout_editor_page.refresh_workout_choices()
	_show_section(10, String(TranslationServer.translate("MENU_WORKOUT_EDITOR")), workout_editor_page)

func show_ftp() -> void:
	_clear_training_videos(ftp_page)
	ftp_page.select_test(false)
	ftp_page.get_meta("preparation_card").preview.set_workout(preload("res://ftp_ramp.gd").preview_blocks(ftp_page.player_profile.ftp()))
	_show_section(8, "MENU_FTP_RAMP_TEST", ftp_page)

# Five minutes of free warmup followed by a 20-minute voluntary target at 95% of current FTP.
func _twenty_ftp_preview() -> Array:
	return [
		{"kind":"FreeRide","duration":300.0,"power_low":0.0,"power_high":0.0},
		{"kind":"SteadyState","duration":1200.0,"power_low":0.95,"power_high":0.95}
	]

func show_ftp_twenty() -> void:
	_clear_training_videos(ftp_page)
	ftp_page.select_test(true)
	ftp_page.get_meta("preparation_card").preview.set_workout(_twenty_ftp_preview())
	_show_section(8, "MENU_20_MINUTE_FTP_TEST", ftp_page)

func _build_settings(layout: VBoxContainer) -> void:
	settings_page = ScrollContainer.new()
	settings_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	settings_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(settings_page)
	var shell := PanelContainer.new()
	shell.custom_minimum_size = Vector2(1260, 0)
	shell.add_theme_stylebox_override("panel", MenuStyle.panel(MenuStyle.PAPER, MenuStyle.LINE, 22))
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_page.add_child(center)
	center.add_child(shell)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 48)
	shell.add_child(row)
	var info := VBoxContainer.new()
	info.custom_minimum_size.x = 540
	info.add_theme_constant_override("separation", 18)
	row.add_child(info)
	selected_art = TextureRect.new()
	selected_art.custom_minimum_size = Vector2(540, 260)
	selected_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	selected_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	info.add_child(selected_art)
	selected_title = label("", 36)
	info.add_child(selected_title)
	selected_description = label("", 22, MUTED)
	selected_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(selected_description)
	venue_picker = preload("res://venues/venue_selector.gd").new()
	info.add_child(venue_picker)
	venue_picker.selected.connect(select_venue)
	var options := VBoxContainer.new()
	options.custom_minimum_size.x = 570
	options.add_theme_constant_override("separation", 18)
	row.add_child(options)
	options.add_child(label("RACE_MENU_YOUR_RACE", 30))
	status_label = label("", 21, ACCENT)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	options.add_child(status_label)
	race_settings = VBoxContainer.new()
	race_settings.add_theme_constant_override("separation", 16)
	options.add_child(race_settings)
	count_input = _number(race_settings, String(TranslationServer.translate("MENU_RIDERS_INCLUDING_YOU")), 6, 12, 8)
	elimination_count_picker = OptionButton.new()
	for amount in [4, 12, 16]: elimination_count_picker.add_item(String(TranslationServer.translate("OMNIUM_OMNIUM_DETAILS_D_RIDERS")) % amount, amount)
	elimination_count_picker.select(1)
	race_settings.add_child(elimination_count_picker)
	elimination_count_picker.visible = false
	laps_input = _number(race_settings, String(TranslationServer.translate("MENU_LAPS_250_METRES_PER_LAP")), 1, 30, 10)
	difficulty_preferences.load(difficulty_preferences_path)
	keirin_derny = _number(race_settings, String(TranslationServer.translate("MENU_DERNY_PACE_70_45_KM_H_100_50_KM_H")), 40, 120, 80)
	keirin_derny.step = 5
	keirin_derny.value = clampf(snappedf(float(difficulty_preferences.get_value("race", "derny", 80.0)), 5.0), 40.0, 120.0)
	keirin_derny.value_changed.connect(func(value: float): _save_difficulty("derny", value))
	difficulty_label = label(tr("RACE_AI_STRENGTH") % 80, 22)
	race_settings.add_child(difficulty_label)
	difficulty_slider = HSlider.new()
	difficulty_slider.min_value = 40
	difficulty_slider.max_value = 120
	difficulty_slider.step = 5
	difficulty_slider.value = clampf(snappedf(float(difficulty_preferences.get_value("race", "ai", 80.0)), 5.0), 40.0, 120.0)
	LocalizedText.bind(difficulty_label, &"text", func(): return tr("RACE_AI_STRENGTH") % int(difficulty_slider.value))
	difficulty_slider.custom_minimum_size.y = 36
	race_settings.add_child(difficulty_slider)
	difficulty_slider.value_changed.connect(func(value: float) -> void:
		difficulty_label.text = String(TranslationServer.translate("RACE_AI_STRENGTH")) % int(value)
		_save_difficulty("ai", value)
		difficulty_changed.emit(value))
	pursuit_options = preload("res://pursuit_options.gd").new()
	pursuit_options.library = library
	options.add_child(pursuit_options)
	pursuit_options.changed.connect(_pursuit_changed)
	team_options = preload("res://team_pursuit_options.gd").new()
	team_scroll = ScrollContainer.new()
	team_scroll.custom_minimum_size.y = 350
	team_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	options.add_child(team_scroll)
	team_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	team_scroll.add_child(team_options)
	team_options.changed.connect(_pursuit_changed)
	time_trial_settings = VBoxContainer.new()
	time_trial_settings.add_theme_constant_override("separation", 12)
	race_settings.get_parent().add_child(time_trial_settings)
	time_trial_settings.add_child(label("MENU_START_TYPE", 22))
	time_trial_start = OptionButton.new()
	time_trial_start.add_item("RACE_MENU_STANDING_START")
	time_trial_start.add_item("MENU_FLYING_START_1_LEAD_IN_LAP")
	time_trial_settings.add_child(time_trial_start)
	time_trial_settings.add_child(label("RECORDS_PAGE_DISTANCE", 22))
	time_trial_distance = OptionButton.new()
	time_trial_distance.add_item("MENU_500_METRES_2_LAPS", 500)
	time_trial_distance.add_item("MENU_1_KILOMETRE_4_LAPS", 1000)
	time_trial_distance.select(1)
	time_trial_settings.add_child(time_trial_distance)
	time_trial_settings.add_child(label("RACE_MENU_COMPARE_WITH", 22))
	time_trial_reference = OptionButton.new()
	for item in [String(TranslationServer.translate("RACE_MENU_LAST_RIDE")), String(TranslationServer.translate("MENU_RECENT_PB_60_DAYS")), String(TranslationServer.translate("MENU_ALL_TIME_PB")), String(TranslationServer.translate("RACE_MENU_NO_COMPARISON"))]:
		time_trial_reference.add_item(item)
	time_trial_settings.add_child(time_trial_reference)
	flying_lap_settings = VBoxContainer.new()
	flying_lap_settings.add_theme_constant_override("separation", 12)
	options.add_child(flying_lap_settings)
	flying_lap_settings.add_child(label("FLYING_LAP_VARIANT", 22))
	flying_lap_variant = OptionButton.new()
	flying_lap_variant.add_item("FLYING_LAP_SOLO")
	flying_lap_variant.add_item("FLYING_LAP_LEADOUT")
	flying_lap_variant.item_selected.connect(func(_index: int): _refresh_flying_lap_record())
	flying_lap_settings.add_child(flying_lap_variant)
	flying_lap_record_label = label("", 22)
	flying_lap_record_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flying_lap_settings.add_child(flying_lap_record_label)
	LocalizedText.bind(flying_lap_record_label, &"text", _flying_lap_record_text)
	demo_settings = VBoxContainer.new()
	demo_settings.add_theme_constant_override("separation", 8)
	options.add_child(demo_settings)
	demo_power_input = _number(demo_settings, String(TranslationServer.translate("MENU_DEMO_STARTING_POWER_WITHOUT_TRAINER_W")), 0, 900, 300)
	demo_power_input.step = 25
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 14)
	options.add_child(navigation)
	back_button = Button.new()
	back_button.text = "MENU_RACE_MODES"
	back_button.custom_minimum_size = Vector2(210, 60)
	back_button.add_theme_font_size_override("font_size", 21)
	back_button.pressed.connect(show_choices)
	navigation.add_child(back_button)
	place_back(back_button, settings_page)
	navigation.add_spacer(false)
	start_button = Button.new()
	start_button.custom_minimum_size = Vector2(310, 60)
	start_button.add_theme_font_size_override("font_size", 22)
	start_button.add_theme_color_override("font_color", Color.WHITE)
	start_button.add_theme_color_override("font_hover_color", Color.WHITE)
	start_button.add_theme_stylebox_override("normal", panel_style(ACCENT))
	start_button.add_theme_stylebox_override("hover", panel_style(MenuStyle.BLUE.lightened(.10)))
	MenuStyle.primary(start_button)
	start_button.pressed.connect(func() -> void:
		if not start_button.disabled and (selected in [0, 3, 5, 6, 7, 8, FLYING_LAP_INDEX, SPRINT_INDEX, FLYING_200_INDEX] or (selected in [1, 2] and (pursuit_options if selected == 1 else team_options).can_start())):
			if selected in [0, 3, 5, 6, 8, SPRINT_INDEX]: show_startlist()
			else: start_requested.emit())
	navigation.add_child(start_button)
	select_venue(String(difficulty_preferences.get_value("race", "venue_id", "velodrome")))

func _number(parent_node: VBoxContainer, title: String, minimum: int, maximum: int, initial: int) -> SpinBox:
	var caption := label(title, 22)
	parent_node.add_child(caption)
	var input := SpinBox.new()
	input.set_meta("caption", caption)
	input.min_value = minimum
	input.max_value = maximum
	input.step = 1
	input.value = initial
	input.rounded = true
	input.custom_minimum_size.y = 52
	input.add_theme_font_size_override("font_size", 24)
	input.get_line_edit().add_theme_font_size_override("font_size", 24)
	parent_node.add_child(input)
	return input

func show_choices() -> void:
	_hide_hub_pages()
	footer_label.show()
	page_title.add_theme_font_size_override("font_size",44)
	if startlist_page != null: startlist_page.hide()
	if pursuit_flow != null: pursuit_flow.hide()
	if page == 2 and selected in [0, 3, 5, 6, 8]: field_settings[selected] = [elimination_count_picker.get_selected_id() if selected == 5 else int(count_input.value), int(laps_input.value)]
	page = 1
	page_title.text = "RACE_MENU_CHOOSE_YOUR_RACE"
	choice_page.show()
	settings_page.hide()
	set_breadcrumb("MENU_01_RACE_MODE_02_SETTINGS")
	if not cards.is_empty():
		cards[selected].grab_focus.call_deferred()

func select_mode(index: int) -> void:
	_hide_hub_pages()
	if page == 2 and selected in [0, 3, 5, 6, 8]: field_settings[selected] = [elimination_count_picker.get_selected_id() if selected == 5 else int(count_input.value), int(laps_input.value)]
	footer_label.show()
	page_title.add_theme_font_size_override("font_size",44)
	selected = clampi(index, 0, MODES.size() - 1)
	if not DISPLAY_ORDER.has(selected): selected = DISPLAY_ORDER[0]
	if startlist_page != null: startlist_page.hide()
	if pursuit_flow != null: pursuit_flow.hide()
	page = 2
	page_title.text = "RACE_MENU_CONFIGURE_YOUR_RACE"
	choice_page.hide()
	settings_page.show()
	set_breadcrumb("MENU_01_RACE_MODE_02_SETTINGS")
	selected_title.text = MODES[selected]["title"]
	selected_description.text = MODES[selected]["detail"]
	selected_art.texture = previews[selected].get_texture()
	race_settings.visible = selected in [0, 3, 5, 6, 8, SPRINT_INDEX]
	time_trial_settings.visible = selected == 7
	flying_lap_settings.visible = selected in [FLYING_LAP_INDEX, FLYING_200_INDEX]
	if flying_lap_settings.visible:
		flying_lap_settings.get_child(0).visible = selected == FLYING_LAP_INDEX
		flying_lap_variant.visible = selected == FLYING_LAP_INDEX
		_refresh_flying_lap_record()
	count_input.visible = selected not in [5,6,SPRINT_INDEX]
	count_input.get_meta("caption").visible = selected not in [5,6,SPRINT_INDEX]
	elimination_count_picker.visible = selected == 5
	laps_input.visible = selected not in [5,6,SPRINT_INDEX]
	laps_input.get_meta("caption").visible = selected not in [5,6,SPRINT_INDEX]
	keirin_derny.visible = selected == 6
	keirin_derny.get_meta("caption").visible = selected == 6
	if selected == 6:
		count_input.value = 6
		laps_input.min_value = 1
		laps_input.step = 1
		laps_input.value = 6
	if selected in [0, 3, 8]:
		count_input.max_value = 16 if selected in [3, 8] else 12
		laps_input.max_value = 120 if selected in [3, 8] else 30
		laps_input.min_value = 10 if selected in [3, 8] else 1
		laps_input.step = 10 if selected in [3, 8] else 1
		count_input.value = field_settings[selected][0]
		laps_input.value = field_settings[selected][1]
	if selected == 5:
		for idx in range(elimination_count_picker.item_count):
			if elimination_count_picker.get_item_id(idx) == field_settings[5][0]: elimination_count_picker.select(idx)
	pursuit_options.visible = selected == 1
	team_options.visible = selected == 2
	team_scroll.visible = selected == 2
	demo_settings.visible = selected in PLAYABLE and not bridge_seen and not bridge_unavailable
	status_label.text = "MENU_READY_TO_START_CONFIGURE_YOUR_RACE" if selected in PLAYABLE else "MENU_PLAYABLE_SOON_THIS_RACE_MODE_IS_STILL_IN_DEVELOPMENT"
	start_button.disabled = selected not in PLAYABLE
	start_button.text = "RACE_OPEN_START_LIST" if selected in [0, 3, 5, 6, 8, SPRINT_INDEX] else "RACE_MENU_START_RACE" if selected in PLAYABLE else "MENU_COMING_SOON_3"
	if selected in [1, 2]:
		(pursuit_options if selected == 1 else team_options).refresh_rides()
	update_bridge_status(bridge_seen, bridge_live, bridge_unavailable)
	back_button.grab_focus.call_deferred()
	if selected in [1,2]:
		settings_page.hide()
		footer_label.hide()
		pursuit_flow.begin(selected == 2)

func update_bridge_status(seen: bool, live: bool, unavailable: bool, virtual: bool = bridge_virtual) -> void:
	bridge_virtual = virtual
	bridge_seen = seen
	bridge_live = live
	bridge_unavailable = unavailable
	bridge_status_text = String(TranslationServer.translate("MENU_TRAINER_CONNECTED")) if live else (String(TranslationServer.translate("MENU_TRAINER_FOUND_WAITING_FOR_DATA")) if seen else String(TranslationServer.translate("MENU_DEMO_AVAILABLE_NO_TRAINER")))
	if unavailable:
		bridge_status_text = String(TranslationServer.translate("MENU_CONNECTION_BUSY_CLOSE_THE_OTHER_GAME_INSTANCE"))
	demo_settings.visible = selected in PLAYABLE and not seen and not unavailable
	start_button.disabled = unavailable or selected not in PLAYABLE
	if selected in [1, 2]:
		start_button.disabled = start_button.disabled or not (pursuit_options if selected == 1 else team_options).can_start()
	if pursuit_flow != null and pursuit_flow.visible: pursuit_flow.update_bridge()
	if startlist_page != null and startlist_page.visible: startlist_page.update_bridge()

func _pursuit_changed() -> void:
	if selected not in [1, 2] or start_button == null:
		return
	var current = pursuit_options if selected == 1 else team_options
	start_button.disabled = bridge_unavailable or not current.can_start()
	status_label.text = "MENU_CHOOSE_YOUR_DISTANCE_AND_OPPONENT" if current.can_start() else "MENU_NO_SAVED_RIDE_AT_THIS_DISTANCE_YET_RACE_AGAINST_THE_AI_FIRST_AND_SAVE_"

func _unhandled_key_input(event: InputEvent) -> void:
	if keyboard_mapping == null or not keyboard_mapping.enabled: return
	if visible and event is InputEventKey and event.is_pressed() and not event.is_echo() and keyboard_mapping.action_for("menu", event) == "back" and page in [0, 1, 6, 7, 8, 10, 11, 12, 14, 17, 18, 19, 20, CONFIGURATION_PAGE, AVATAR_PAGE, RIDER_DATABASE_PAGE, RIDER_EDITOR_PAGE, RIDER_IMPORT_PAGE, RADIO_PAGE, ERG_HELP_PAGE, PISTE_HELP_PAGE]:
		bridge_action("B")
		get_viewport().set_input_as_handled()
		return
	if visible and page in [29, SPRINT_OMNIUM_PAGE] and event is InputEventKey and event.is_pressed() and keyboard_mapping.action_for("menu", event) == "back":
		(sprint_tournament_page if page == 29 else sprint_omnium_page)._back()
		get_viewport().set_input_as_handled()
		return
	if visible and page in [2, 3, 4, 5] and event is InputEventKey and event.is_pressed() and keyboard_mapping.action_for("menu", event) == "back":
		if page == 5: startlist_page.back()
		elif selected in [1,2] and pursuit_flow.visible: pursuit_flow.back()
		else: show_choices()
		get_viewport().set_input_as_handled()

func bridge_action(button: String) -> void:
	if not visible:
		return
	if erg_running():
		if button == "B":
			if erg_pause.visible: erg_pause.cancel()
			else: erg_pause.ask()
		return
	if page == 10 and workout_editor_page.dialog_action(button): return
	if page == 7 and tournament_page.handle_navigation(button): return
	if page in [29, SPRINT_OMNIUM_PAGE] and button == "B":
		(sprint_tournament_page if page == 29 else sprint_omnium_page)._back()
		return
	if page == 20 and is_instance_valid(performance_page.reset_dialog):
		var dialog: ConfirmationDialog = performance_page.reset_dialog
		if button == "B": dialog.canceled.emit()
		elif button in ["LEFT", "RIGHT"]:
			var target := dialog.get_cancel_button() if dialog.gui_get_focus_owner() == dialog.get_ok_button() else dialog.get_ok_button()
			target.grab_focus()
		elif button == "A":
			if dialog.gui_get_focus_owner() == dialog.get_ok_button(): dialog.confirmed.emit()
			else: dialog.canceled.emit()
		return
	if page == 20:
		for option in performance_page.find_children("*", "OptionButton", true, false):
			if not option.is_visible_in_tree(): continue
			var popup: PopupMenu = option.get_popup()
			if not popup.visible: continue
			if button == "B": popup.hide()
			var action: String = {"UP":"ui_up", "DOWN":"ui_down", "A":"ui_accept"}.get(button, "")
			if not action.is_empty():
				for pressed in [true, false]:
					var popup_event := InputEventAction.new()
					popup_event.action = action
					popup_event.pressed = pressed
					popup.push_input(popup_event)
			return
	if page == 5:
		startlist_page.bridge_action(button)
		return
	if pursuit_options != null and is_instance_valid(pursuit_options.active_picker):
		pursuit_options.active_picker.bridge_action(button)
		return
	if selected in [1,2] and pursuit_flow.visible:
		pursuit_flow.bridge_action(button)
		return
	if button == "B":
		if page in [2, 3]: show_choices()
		elif page in [1, 6, 7, 11]: show_hub()
		elif page == 8: ftp_page.leave()
		elif page == 10: workout_editor_page.leave()
		elif page == 12: derny_page.leave()
		elif page == 14: workout_play_page.leave()
		elif page == 15: exercise_page.leave()
		elif page == 16: madison_page.leave()
		elif page == 18: show_hub()
		elif page == 19: show_performance()
		elif page == 20: performance_page.go_back()
		elif page == CONFIGURATION_PAGE: _back_from_configuration()
		elif page == AVATAR_PAGE: avatar_editor.cancel()
		elif page == RIDER_DATABASE_PAGE: _back_from_rider_database()
		elif page == RIDER_EDITOR_PAGE: rider_editor.cancel()
		elif page == RIDER_IMPORT_PAGE: rider_import_page.cancel()
		elif page == RADIO_PAGE: _back_from_radio()
		elif page in [ERG_HELP_PAGE, PISTE_HELP_PAGE]: help_return.call()
		return
	var actions := {"LEFT": "ui_left", "RIGHT": "ui_right", "UP": "ui_up", "DOWN": "ui_down", "A": "ui_accept"}
	if not actions.has(button): return
	var focused: Control = get_viewport().gui_get_focus_owner()
	var available := preload("res://ride_navigation.gd").controls(self)
	if not available.has(focused):
		# Results can hide the preparation control that previously had focus.
		# Recover using the visible, enabled controls of the current screen.
		if available.is_empty(): return
		available[0].grab_focus()
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = actions[button]
		event.pressed = pressed
		get_viewport().push_input(event)

func show_records() -> void:
	show_activity_history("records")

func best_flying_lap(id: String, leadout: bool, source: String, mode: int = 9) -> float:
	if not is_instance_valid(performance_page):
		return float((flying_lap_records if mode == 9 else flying_200_records).best(id, leadout)) if source == "unknown" else 0.0
	var model = performance_page.model
	var best := 0.0
	model.flying = flying_lap_records
	for record in model.best(model.candidates([], mode)):
		var entry: Dictionary = record.entry
		if entry.get("race_mode") != mode or entry.get("venue_id") != id or entry.get("leadout") != leadout: continue
		if preload("res://performance_catalog.gd").source(entry) != source: continue
		if best <= 0.0 or float(record.value) < best: best = float(record.value)
	return best

func show_startlist() -> void:
	if selected not in [0, 3, 5, 6, 8, SPRINT_INDEX] or bridge_unavailable: return
	if selected != SPRINT_INDEX: field_settings[selected] = [elimination_count_picker.get_selected_id() if selected == 5 else int(count_input.value), int(laps_input.value)]
	page = 5
	choice_page.hide()
	settings_page.hide()
	pursuit_flow.hide()
	footer_label.hide()
	page_title.text = "RACE_MENU_YOUR_START_LIST"
	set_breadcrumb("MENU_01_RACE_SETTINGS_02_START_LIST")
	startlist_page.begin()

func apply_synced_configuration(field: String) -> void:
	if field.begins_with("settings:catalogRiderDelta:"):
		avatar_game.rider_catalog_store.reload()
		avatar_game._load_rider_config()
		rider_database_page.reload()
		return
	if field.begins_with("settings:riderSegmentTimes:"):
		if not exercise_page.session.running():
			exercise_page.cobble_ranking.refresh()
			exercise_page._refresh()
		return
	if field == "settings:racePreferences":
		difficulty_preferences = preload("res://atproto_configuration.gd").load_file("race_difficulty.cfg")
		var ai := float(difficulty_preferences.get_value("race","ai",80.0))
		difficulty_slider.set_value_no_signal(ai)
		keirin_derny.set_value_no_signal(float(difficulty_preferences.get_value("race","derny",80.0)))
		difficulty_label.text = tr("RACE_AI_STRENGTH") % int(ai)
		difficulty_changed.emit(ai)
		select_venue(str(difficulty_preferences.get_value("race","venue_id","velodrome")))
	elif field == "settings:madisonProgress":
		madison_page.progress.load_progress()
		madison_page._refresh()

func _save_difficulty(key: String, value: Variant) -> void:
	difficulty_preferences.set_value("race", key, value)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(difficulty_preferences_path.get_base_dir()))
	difficulty_preferences.save(difficulty_preferences_path)

func start_omnium_warmup() -> void:
	if tournament_page.manager.state.active.is_empty(): return
	show_piste_exercise("free_ride")
	exercise_page.omnium_origin = String(tournament_page.manager.state.active.id)
	exercise_page.begin()
	exercise_page.back_button.text = "RACE_MENU_OMNIUM"

func start_omnium_scratch() -> void:
	_start_omnium_race(preload("res://omnium/omnium_scratch_controller.gd").new(), String(TranslationServer.translate("RACE_MENU_SCRATCH_RACE")))

func start_omnium_tempo() -> void:
	_start_omnium_race(preload("res://omnium/omnium_tempo_controller.gd").new(), String(TranslationServer.translate("RACE_MENU_TEMPO_RACE")))

func start_omnium_points() -> void:
	_start_omnium_race(preload("res://omnium/omnium_points_controller.gd").new(), String(TranslationServer.translate("RACE_MENU_POINTS_RACE")))

func start_omnium_elimination() -> void:
	_start_omnium_race(preload("res://omnium/omnium_elimination_controller.gd").new(), String(TranslationServer.translate("RACE_MENU_ELIMINATION_RACE")))

func _start_omnium_race(controller: RefCounted, caption: String) -> void:
	var game: Node = self
	while game != null and not game.has_method("_configure_peloton"): game = game.get_parent()
	if game == null or game.omnium_race.enabled(): return
	game.omnium_race = controller
	if not controller.start(game, tournament_page.manager):
		var dialog := AcceptDialog.new()
		dialog.dialog_text = caption + String(TranslationServer.translate("MENU_COULD_NOT_BE_STARTED")) + controller.error
		dialog.confirmed.connect(dialog.queue_free); dialog.canceled.connect(dialog.queue_free)
		add_child(dialog); dialog.popup_centered()

## Zendt de opgenomen beslissende momenten van een omnium-onderdeel uit op EuroMax Cycling.
func play_omnium_highlights(race_key: String, archive: Dictionary = {}) -> void:
	var game: Node = self
	while game != null and not game.has_method("_configure_peloton"): game = game.get_parent()
	if game == null or game.omnium_race.enabled(): return
	game.highlight_player.start(game, race_key, archive)

func show_omnium_details() -> void:
	tournament_page.result_index = -1
	tournament_page.archived_tournament = {}; tournament_page.archive_list = false
	tournament_page.opened = true; tournament_page.editing = false
	tournament_page.refresh()
	_show_section(7, "MENU_OMNIUM", tournament_page)
	tournament_back.grab_focus.call_deferred()

func show_omnium_archive(tournament: Dictionary) -> void:
	tournament_page.open_archive(tournament)
	_show_section(7,"PERFORMANCE_OMNIUM_ARCHIVE",tournament_page)
	tournament_back.grab_focus.call_deferred()

func distance_caption(metres: int) -> String:
	var profile = preload("res://venues/venue_catalog.gd").resolved(venue_id)
	var distance := "%d m" % metres if metres < 1000 else "%d km" % (metres / 1000)
	return tr("VENUE_DISTANCE_LAPS") % [distance, roundi(float(metres) / profile.lap_length_m)]

func select_venue(id: String) -> void:
	venue_id = preload("res://venues/venue_catalog.gd").resolved(id).id
	if is_instance_valid(venue_picker): venue_picker.select(venue_id, false)
	for picker in training_venue_pickers: picker.select(venue_id, false)
	library.venue_id = venue_id
	records_store.venue_id = venue_id
	if is_instance_valid(pursuit_options): pursuit_options.library.venue_id = venue_id
	if is_instance_valid(team_options): team_options.library.venue_id = venue_id
	if is_instance_valid(laps_input):
		var catalog := preload("res://venues/venue_catalog.gd")
		laps_input.get_meta("caption").text = tr("VENUE_LAPS_CAPTION") % catalog.lap_length_label(catalog.resolved(venue_id).lap_length_m)
	if is_instance_valid(time_trial_distance):
		for i in time_trial_distance.item_count: time_trial_distance.set_item_text(i, distance_caption(time_trial_distance.get_item_id(i)))
	if is_instance_valid(pursuit_flow): pursuit_flow.venue_changed()
	if is_instance_valid(exercise_page):
		exercise_page.records_table.set_venue(venue_id)
		exercise_page._refresh()
	if selected in [FLYING_LAP_INDEX, FLYING_200_INDEX]: _refresh_flying_lap_record()
	_save_difficulty("venue_id", venue_id)

func _refresh_flying_lap_record() -> void:
	flying_lap_record_label.text = _flying_lap_record_text()

func _flying_lap_record_text() -> String:
	var venues := preload("res://venues/venue_catalog.gd")
	var source := "physical" if bridge_seen else "manual"
	var mode := 12 if selected == FLYING_200_INDEX else 9
	var leadout := mode == 9 and flying_lap_variant.selected == 1
	var seconds := best_flying_lap(venue_id, leadout, source, mode)
	if seconds <= 0.0: seconds = best_flying_lap(venue_id, leadout, "unknown", mode)
	var result := "%.3f s" % seconds if seconds > 0.0 else tr("FLYING_LAP_NO_RECORD")
	return tr("FLYING_LAP_TRACK_RECORD") % [venues.lap_length_label(venues.resolved(venue_id).lap_length_m), result]
