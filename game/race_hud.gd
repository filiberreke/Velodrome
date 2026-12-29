extends Control
var lap_length_m := 250.0
## Compact race presentation. Classification and physics remain owned by main.gd.
const MiniMap := preload("res://minimap.gd")
const MenuStyle := preload("res://menu_theme.gd")
const Flags := preload("res://national_flags.gd")
# HUD text sits on navy logo-style surfaces: white values, sky captions, track-gold accents.
const INK := Color.WHITE
const MUTED := MenuStyle.SKY
const ACCENT := MenuStyle.TRACK_GOLD
const ICE_TEXT := Color("cfe8f7")
var pause_hint: Label
var settings_hint: Label
var signals: Control
var power_label: Label
var speed_label: Label
var slipstream_bar: ProgressBar
var slipstream_label: Label
var slipstream_heading: HBoxContainer
var left_stack: VBoxContainer
## Naam van de lopende wedstrijd (sprint-omnium), onder het logo.
var event_panel: PanelContainer
var event_head: Label
var event_name: Label
var event_shift := 0.0
const EVENT_SHIFT := 62.0
var map_panel: Control
var heart_label: Label
var cadence_label: Label
var gear_label: Label
var energy_panel: VBoxContainer
var energy_bar: ProgressBar
var energy_label: Label
var lap_label: Label
var time_label: Label
var gap_label: Label
var gap_caption: Label
var position_label: Label
var scratch_center: HBoxContainer
var pursuit_center: HBoxContainer
var right_caption: Label
var pursuit_time_label: Label
var pursuit_gap_label: Label
var pursuit_sides: Array[PanelContainer] = []
var pursuit_names: Array[Label] = []
var pursuit_laps: Array[Label] = []
var pursuit_stats: Array[Label] = []
var pursuit_lead_style: StyleBoxFlat
var pursuit_trail_style: StyleBoxFlat
var pursuit_tie_style: StyleBoxFlat
var pursuit_flags: Array[TextureRect] = []
var pursuit_badges: Array[Label] = []
var pursuit_side_gaps: Array[Label] = []
var pursuit_side_captions: Array[Label] = []
var pursuit_rider_rows: Array[HBoxContainer] = []
var pursuit_lap_label: Label
var lead_badge_style: StyleBoxFlat
var chase_badge_style: StyleBoxFlat
var map: Control
var rider_rows: Array[Dictionary] = []
var nearby_others: Label
var eliminated_panel: PanelContainer
var eliminated_rows: VBoxContainer
var eliminated_scroll: ScrollContainer
var nearby_panel: PanelContainer
var peloton_label: Label
const StandingsPanel := preload("res://omnium/omnium_hud.gd")
var points_panel: StandingsPanel
var team_laps_panel: PanelContainer
var team_laps_scroll: ScrollContainer
var team_lap_rows: Array[Dictionary] = []
var shown_team_laps := 0
var power_panel: PanelContainer
var bottom_bar: PanelContainer
var developer_panel: PanelContainer
var developer_enabled := false
var developer_body: VBoxContainer
var power_meter: Control
var status_panel: PanelContainer
var popup: Label
var status_label: Label
var madison_exchange: Control
var row_normal: StyleBoxFlat
var row_player: StyleBoxFlat
var solo_panel: PanelContainer
var solo_reference_label: Label
var solo_rows: Array[Dictionary] = []
var solo_bottom: HBoxContainer
var solo_elapsed_label: Label
var solo_estimate_label: Label
var metric_tiles: Array[PanelContainer] = []
var gear_tile: PanelContainer
var energy_tile: PanelContainer
var card_header: HBoxContainer
var card_clock: HBoxContainer
var card_position_label: Label
var card_gap_caption: Label
var card_gap_label: Label
var card_time_label: Label

static func style(fill: Color = Color(MenuStyle.NAVY, 0.82), border: Color = MenuStyle.NAVY) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(3 if border.a > 0.0 else 0)
	box.set_corner_radius_all(16)
	box.set_content_margin_all(18)
	if border.a > 0.0 and fill.a < 0.9:
		MenuStyle.see_through(box)
	elif border.a > 0.0:
		box.shadow_color = MenuStyle.LOGO_BLUE
		box.shadow_size = 1
		box.shadow_offset = Vector2(0, 5)
	return box

## Gives every card in this HUD its extrusion band (see MenuStyle.see_through).
func _add_card_depths() -> void:
	for node in find_children("*", "Control", true, false):
		var item := node as Control
		if item.has_theme_stylebox_override("panel"):
			var skin := item.get_theme_stylebox("panel") as StyleBoxFlat
			if skin != null and skin.border_width_bottom > 0:
				MenuStyle.card_depth(item)

func text(value: String, font_size: int, color: Color = INK) -> Label:
	var node := Label.new()
	node.text = value
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_font_size_override("font_size", font_size)
	if value in ["RACE_HUD_AROUND_YOU", "HUD_LAP_TIMES", "HUD_HALF_LAP_TIMES", "RACE_HUD_STANDINGS_POINTS"]:
		node.add_theme_font_override("font", MenuStyle.display())
	node.add_theme_color_override("font_color", color)
	return node

func panel(parent_node: Node, position_preset: int, left: float, top: float, right: float, bottom: float) -> PanelContainer:
	var node := PanelContainer.new()
	parent_node.add_child(node)
	node.set_anchors_preset(position_preset)
	node.offset_left = left
	node.offset_top = top
	node.offset_right = right
	node.offset_bottom = bottom
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_theme_stylebox_override("panel", style())
	MenuStyle.card_depth(node)
	return node

func _ready() -> void:
	theme = MenuStyle.create()
	var brand := MenuStyle.logo()
	brand.custom_minimum_size = Vector2.ZERO
	brand.position = Vector2(32, 24)
	brand.size = Vector2(348, 68)
	add_child(brand)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_stack = VBoxContainer.new()
	left_stack.set_anchors_preset(Control.PRESET_TOP_LEFT)
	left_stack.offset_left = 24
	left_stack.offset_top = 104
	left_stack.offset_right = 384
	left_stack.offset_bottom = 916
	left_stack.add_theme_constant_override("separation", 16)
	add_child(left_stack)
	_build_power()
	_build_event_title()
	row_normal = style(Color.TRANSPARENT, Color.TRANSPARENT)
	row_normal.set_content_margin_all(8)
	row_player = style(MenuStyle.TRACK_GOLD, MenuStyle.NAVY)
	row_player.set_content_margin_all(6)
	row_player.set_corner_radius_all(10)
	row_player.shadow_offset = Vector2(0, 3)
	_build_nearby()
	_build_eliminated()
	points_panel = StandingsPanel.new()
	add_child(points_panel)
	points_panel.hide()
	_build_team_laps()
	_build_solo_checkpoints()
	_build_bottom()
	_build_developer()
	status_panel = panel(self, Control.PRESET_CENTER_TOP, -410, 80, 410, 142)
	status_panel.add_theme_stylebox_override("panel", style(Color(MenuStyle.NAVY, 0.88), MenuStyle.TRACK_GOLD))
	status_label = text("", 22, INK)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_panel.add_child(status_label)
	status_panel.hide()
	popup = preload("res://race_popup.gd").new()
	add_child(popup)
	_build_power_meter()
	signals = preload("res://race_signals.gd").new()
	add_child(signals)
	resized.connect(_layout_signals)
	call_deferred("_layout_signals")
	madison_exchange = preload("res://madison_hud.gd").new()
	add_child(madison_exchange)
	madison_exchange.hide()
	move_child(developer_panel, -1)
	add_to_group(&"race_hud_layouts")
	_add_card_depths()
	visibility_changed.connect(_place_toolbar)
	tree_exiting.connect(func():
		visible = false
		_place_toolbar())

func _build_event_title() -> void:
	event_panel = panel(self, Control.PRESET_TOP_LEFT, 24, 98, 384, 156)
	var skin := style(Color(MenuStyle.NAVY, 0.88), MenuStyle.TRACK_GOLD)
	skin.content_margin_left = 14.0
	skin.content_margin_right = 14.0
	skin.content_margin_top = 5.0
	skin.content_margin_bottom = 5.0
	skin.set_corner_radius_all(12)
	event_panel.add_theme_stylebox_override("panel", skin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	event_panel.add_child(column)
	event_head = text("", 13, MUTED)
	column.add_child(event_head)
	event_name = text("", 20, ACCENT)
	event_name.clip_text = true
	event_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(event_name)
	event_panel.hide()

## Zet de naam van de lopende wedstrijd in beeld en schuift de linkerkolom er net onder.
func _update_event_title(event: Dictionary) -> void:
	var shown := not event.is_empty()
	event_panel.visible = shown
	if shown:
		event_head.text = str(event.get("head", ""))
		event_name.text = str(event.get("name", ""))
		event_panel.tooltip_text = event_name.text
	var shift := EVENT_SHIFT if shown else 0.0
	if shift == event_shift: return
	left_stack.offset_top += shift - event_shift
	left_stack.offset_bottom += shift - event_shift
	event_shift = shift

func _build_power_meter() -> void:
	power_meter = preload("res://power_meter.gd").new()
	add_child(power_meter)
	power_meter.anchor_left = 0.5
	power_meter.anchor_right = 0.5
	power_meter.offset_left = -220.0
	power_meter.offset_right = 220.0
	power_meter.offset_top = 14.0
	power_meter.offset_bottom = 110.0
	power_label = power_meter.value_label

const HEART_ICON := '<path d="M24 41 C10 32 5 24 5 17 C5 11 9.5 7 15 7 C19 7 22 9.5 24 13 C26 9.5 29 7 33 7 C38.5 7 43 11 43 17 C43 24 38 32 24 41 Z" fill="#dc140c" stroke="#6ecbf4" stroke-width="3.5" stroke-linejoin="round"/>'
const CRANK_ICON := '<circle cx="21" cy="21" r="16" fill="none" stroke="#6ecbf4" stroke-width="5.5" stroke-dasharray="4.2 4.2"/><circle cx="21" cy="21" r="13" fill="#6ecbf4"/><circle cx="21" cy="21" r="6" fill="#0a1b49"/><path d="M21 21 L37 37" stroke="#ffd064" stroke-width="6" stroke-linecap="round"/>'
const CASSETTE_ICON := '<g stroke="#0a1b49" stroke-width="2"><rect x="6" y="5" width="8" height="38" rx="3" fill="#6ecbf4"/><rect x="15" y="9" width="8" height="30" rx="3" fill="#6ecbf4"/><rect x="24" y="13" width="8" height="22" rx="3" fill="#6ecbf4"/><rect x="33" y="17" width="8" height="14" rx="3" fill="#ffd064"/></g>'
const ENERGY_ICON := '<path d="M27 4 L10 27 H22 L19 44 L38 19 H26 Z" fill="#ffd064" stroke="#6ecbf4" stroke-width="3" stroke-linejoin="round"/>'

static func hud_icon(svg: String) -> ImageTexture:
	var image := Image.new()
	image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 48 48">%s</svg>' % svg)
	return ImageTexture.create_from_image(image)

## Left card: values that come from the game (position, bunch, time, speed, slipstream).
## Physical trainer values sit in the top bar around the power meter.
func _build_power() -> void:
	power_panel = panel(left_stack, Control.PRESET_TOP_LEFT, 0, 0, 0, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	power_panel.add_child(column)
	card_header = HBoxContainer.new()
	card_header.add_theme_constant_override("separation", 12)
	column.add_child(card_header)
	var place := VBoxContainer.new()
	place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	place.add_theme_constant_override("separation", 0)
	card_header.add_child(place)
	place.add_child(text("HUD_POSITION", 14, MUTED))
	card_position_label = text("1/8", 50)
	MenuStyle.logo_lettering(card_position_label, 9, 4)
	place.add_child(card_position_label)
	var bunch := VBoxContainer.new()
	bunch.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	bunch.add_theme_constant_override("separation", 6)
	card_header.add_child(bunch)
	card_gap_caption = text("HUD_PELOTON", 14, MUTED)
	card_gap_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bunch.add_child(card_gap_caption)
	card_gap_label = text("", 17, MenuStyle.NAVY)
	card_gap_label.add_theme_font_override("font", MenuStyle.display())
	card_gap_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	var chip := style(MenuStyle.TRACK_GOLD, MenuStyle.NAVY)
	chip.set_content_margin_all(3)
	chip.content_margin_left = 10
	chip.content_margin_right = 10
	chip.set_corner_radius_all(8)
	chip.shadow_offset = Vector2(0, 3)
	card_gap_label.add_theme_stylebox_override("normal", chip)
	bunch.add_child(card_gap_label)
	card_header.hide()
	card_clock = HBoxContainer.new()
	card_clock.add_theme_constant_override("separation", 16)
	column.add_child(card_clock)
	var clock := VBoxContainer.new()
	clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clock.add_theme_constant_override("separation", 0)
	card_clock.add_child(clock)
	clock.add_child(text("HUD_TIME", 14, MUTED))
	card_time_label = text("00:00.0", 28)
	card_time_label.add_theme_font_override("font", MenuStyle.display())
	clock.add_child(card_time_label)
	clock.hide()
	var pace := VBoxContainer.new()
	pace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pace.add_theme_constant_override("separation", 0)
	card_clock.add_child(pace)
	pace.add_child(text("HUD_SPEED", 14, MUTED))
	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 4)
	pace.add_child(speed_row)
	speed_label = text("0.0", 28)
	speed_label.add_theme_font_override("font", MenuStyle.display())
	speed_row.add_child(speed_label)
	var speed_unit := text("COMMON_SPEED_UNIT", 15, MUTED)
	speed_unit.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_row.add_child(speed_unit)
	heart_label = _metric_tile(-408.0, -228.0, "HUD_HEART_RATE", "— bpm", HEART_ICON)
	cadence_label = _metric_tile(228.0, 398.0, "HUD_CADENCE", "— rpm", CRANK_ICON)
	heart_label.tooltip_text = "RACE_HUD_HEART_RATE_IS_CURRENTLY_A_PLACEHOLDER"
	gear_label = _metric_tile(406.0, 576.0, "HUD_GEAR", "—", CASSETTE_ICON)
	gear_tile = metric_tiles[-1]
	gear_label.add_theme_font_size_override("font_size", 22)
	gear_label.custom_minimum_size.x = 100
	gear_label.clip_text = true
	gear_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	gear_label.tooltip_text = "RACE_HUD_SELECTED_GEAR_FROM_THE_TRAINER_BRIDGE_WHEN_AVAILABLE"
	_build_energy(column)
	slipstream_heading = HBoxContainer.new()
	column.add_child(slipstream_heading)
	var slipstream_caption := text("HUD_SLIPSTREAM", 14, MUTED)
	slipstream_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slipstream_heading.add_child(slipstream_caption)
	slipstream_label = text("0%", 17, INK)
	slipstream_label.add_theme_font_override("font", MenuStyle.display())
	slipstream_heading.add_child(slipstream_label)
	slipstream_bar = ProgressBar.new()
	slipstream_bar.custom_minimum_size.y = 10
	slipstream_bar.show_percentage = false
	slipstream_bar.max_value = 69.0
	slipstream_bar.step = 0.01
	var track := style(Color(MenuStyle.SKY, 0.25), Color.TRANSPARENT)
	track.set_content_margin_all(0)
	track.set_corner_radius_all(5)
	var fill := style(ACCENT, Color.TRANSPARENT)
	fill.set_content_margin_all(0)
	fill.set_corner_radius_all(5)
	slipstream_bar.add_theme_stylebox_override("background", track)
	slipstream_bar.add_theme_stylebox_override("fill", fill)
	column.add_child(slipstream_bar)

## A navy tile in the top bar with an icon, a caption and one value.
func _metric_tile(left: float, right: float, title: String, value: String, icon_svg: String) -> Label:
	var tile := PanelContainer.new()
	add_child(tile)
	tile.anchor_left = 0.5
	tile.anchor_right = 0.5
	tile.offset_left = left
	tile.offset_right = right
	tile.offset_top = 14.0
	tile.offset_bottom = 110.0
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := style()
	skin.set_content_margin_all(10)
	skin.content_margin_left = 14
	tile.add_theme_stylebox_override("panel", skin)
	metric_tiles.append(tile)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	tile.add_child(row)
	var icon := TextureRect.new()
	icon.texture = hud_icon(icon_svg)
	icon.custom_minimum_size = Vector2(30, 30)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	column.add_child(text(String(TranslationServer.translate(title)), 13, MUTED))
	var number := text(value, 24)
	number.add_theme_font_override("font", MenuStyle.display())
	column.add_child(number)
	# Hiding the value column (e.g. the gear row under PC control) hides the whole tile.
	column.visibility_changed.connect(func(): tile.visible = column.visible)
	return number

func _build_energy(_column: VBoxContainer) -> void:
	energy_tile = PanelContainer.new()
	add_child(energy_tile)
	energy_tile.anchor_left = 0.5
	energy_tile.anchor_right = 0.5
	energy_tile.offset_left = 406.0
	energy_tile.offset_right = 576.0
	energy_tile.offset_top = 14.0
	energy_tile.offset_bottom = 110.0
	energy_tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := style()
	skin.set_content_margin_all(10)
	skin.content_margin_left = 14
	energy_tile.add_theme_stylebox_override("panel", skin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	energy_tile.add_child(row)
	var icon := TextureRect.new()
	icon.texture = hud_icon(ENERGY_ICON)
	icon.custom_minimum_size = Vector2(30, 30)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	energy_panel = VBoxContainer.new()
	energy_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	energy_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	energy_panel.add_theme_constant_override("separation", 4)
	row.add_child(energy_panel)
	var heading := HBoxContainer.new()
	energy_panel.add_child(heading)
	var caption := text("HUD_ENERGY_RESERVE", 13, MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(caption)
	energy_label = text("—", 22, INK)
	energy_label.add_theme_font_override("font", MenuStyle.display())
	heading.add_child(energy_label)
	energy_bar = ProgressBar.new()
	energy_bar.custom_minimum_size.y = 10
	energy_bar.max_value = 100.0
	energy_bar.step = 0.01
	energy_bar.show_percentage = false
	var track := style(Color(MenuStyle.SKY, 0.25), Color.TRANSPARENT)
	track.set_content_margin_all(0)
	track.set_corner_radius_all(5)
	var fill := style(MenuStyle.SKY, Color.TRANSPARENT)
	fill.set_content_margin_all(0)
	fill.set_corner_radius_all(5)
	energy_bar.add_theme_stylebox_override("background", track)
	energy_bar.add_theme_stylebox_override("fill", fill)
	energy_panel.add_child(energy_bar)
	energy_panel.tooltip_text = "RACE_HUD_AVAILABLE_W_RESERVE_RECOVERS_AT_LOW_INTENSITY"
	energy_panel.visibility_changed.connect(func(): energy_tile.visible = energy_panel.visible)
	energy_panel.hide()
	energy_tile.hide()

func _update_energy(data: Dictionary) -> void:
	var pc_control := bool(data.get("pc_control", false))
	gear_label.get_parent().visible = not pc_control
	energy_panel.visible = pc_control
	if not pc_control:
		return
	var reserve: Variant = data.get("pc_energy_fraction", null)
	var available: bool = (reserve is int or reserve is float) and is_finite(float(reserve))
	var percent: float = clampf(float(reserve), 0.0, 1.0) * 100.0 if available else 0.0
	energy_bar.value = percent
	energy_label.text = "%d%%" % roundi(percent) if available else "—"

func _metric(parent_node: VBoxContainer, title: String, value: String) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent_node.add_child(row)
	var caption := text(title, 16, MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(caption)
	var number := text(value, 24)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	return number

func _build_nearby() -> void:
	# The miniature track is drawn as the gold piste-O from the logo, without a panel behind it.
	map_panel = panel(self, Control.PRESET_TOP_RIGHT, -364, RIGHT_TOP, -24, RIGHT_TOP + 164)
	var bare := StyleBoxEmpty.new()
	bare.set_content_margin_all(0)
	map_panel.add_theme_stylebox_override("panel", bare)
	map = MiniMap.new()
	map_panel.add_child(map)
	map.custom_minimum_size = Vector2(340, 164)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var laps := Control.new()
	map.add_child(laps)
	laps.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	laps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lap_label = text("1/1", 30, MenuStyle.NAVY)
	lap_label.add_theme_font_override("font", MenuStyle.display())
	lap_label.name = "MinimapLap"
	lap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lap_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	laps.add_child(lap_label)
	lap_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	nearby_panel = panel(left_stack, Control.PRESET_TOP_LEFT, 0, 0, 0, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	nearby_panel.add_child(column)
	column.add_child(text("RACE_HUD_AROUND_YOU", 20, INK))
	peloton_label = text("", 17, ACCENT)
	peloton_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(peloton_label)
	for i in range(6):
		var shell := PanelContainer.new()
		shell.custom_minimum_size.y = 42
		shell.add_theme_stylebox_override("panel", row_normal)
		column.add_child(shell)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		shell.add_child(row)
		var rank := text("", 22, MUTED)
		rank.custom_minimum_size.x = 30
		row.add_child(rank)
		var marker := text("●", 15)
		row.add_child(marker)
		var name_label := text("", 20)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.clip_text = true
		row.add_child(name_label)
		var gap := text("", 18, MUTED)
		gap.custom_minimum_size.x = 84
		gap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(gap)
		rider_rows.append({"shell": shell, "rank": rank, "marker": marker, "name": name_label, "gap": gap})

	nearby_others = text("", 17, MUTED)
	column.add_child(nearby_others)
	nearby_others.hide()

func _build_eliminated() -> void:
	eliminated_panel = panel(self, Control.PRESET_TOP_RIGHT, -364, RIGHT_TOP + 182, -24, RIGHT_TOP + 710)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	eliminated_panel.add_child(column)
	column.add_child(text("RACE_HUD_STANDINGS_ELIMINATED", 18, ACCENT))
	eliminated_scroll = ScrollContainer.new()
	eliminated_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(eliminated_scroll)
	eliminated_rows = VBoxContainer.new()
	eliminated_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eliminated_rows.add_theme_constant_override("separation", 8)
	eliminated_scroll.add_child(eliminated_rows)
	eliminated_panel.hide()

func _update_eliminated(data: Dictionary) -> void:
	eliminated_panel.visible = bool(data.get("elimination", false)) and not bool(data.get("omnium", false))
	if not eliminated_panel.visible: return
	var out: Array = data.get("eliminated", [])
	eliminated_scroll.custom_minimum_size.y = minf(360.0, out.size() * 30.0)
	eliminated_panel.offset_bottom = RIGHT_TOP + 182.0 + minf(528.0, 100.0 + out.size() * 30.0)
	while eliminated_rows.get_child_count() < out.size():
		var line := text("", 19)
		# Zelfde grijze lijn als in de omniumstand: deze plaats staat vast.
		line.draw.connect(func() -> void: line.draw_rect(Rect2(Vector2(-6, -1), line.size + Vector2(12, 2)), StandingsPanel.OUT_BAND))
		eliminated_rows.add_child(line)
	for i in range(eliminated_rows.get_child_count()):
		var row: Label = eliminated_rows.get_child(i)
		row.visible = i < out.size()
		if i >= out.size(): continue
		var index: int = out.size() - 1 - i
		var id: int = int(out[index])
		row.text = "%d.  %s" % [data.names.size() - index, data.names[id]]
		row.add_theme_color_override("font_color", ACCENT if id == 0 else StandingsPanel.OUT_TEXT)

func _build_team_laps() -> void:
	team_laps_panel = panel(left_stack, Control.PRESET_TOP_LEFT, 0, 0, 0, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	team_laps_panel.add_child(column)
	column.add_child(text("HUD_HALF_LAP_TIMES", 16, MUTED))
	column.add_child(text("RACE_HUD_DISTANCE_TIME_GAP", 16, MUTED))
	team_laps_scroll = ScrollContainer.new()
	team_laps_scroll.custom_minimum_size.y = 330
	team_laps_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	team_laps_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	column.add_child(team_laps_scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	team_laps_scroll.add_child(rows)
	for i in range(48):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		rows.add_child(row)
		var lap := text("%d m" % roundi((i + 1) * lap_length_m * .5), 19, MUTED)
		lap.custom_minimum_size.x = 76
		row.add_child(lap)
		var value := text("", 20)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		team_lap_rows.append({"row": row, "distance": lap, "value": value})
		row.hide()
	team_laps_panel.tooltip_text = "HUD_HALF_LAP_TEAM_HELP"
	team_laps_panel.hide()

static func team_half_summary(own: Array, opponent: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in range(own.size()):
		var delta: Variant = null
		if i < opponent.size():
			delta = float(opponent[i]) - float(own[i])
		var prior: float = float(own[i - 1]) if i > 0 else 0.0
		result.append({"seconds": float(own[i]) - prior, "delta": delta})
	return result

func _update_team_laps(data: Dictionary) -> void:
	var team: bool = bool(data.get("team_mode", false))
	var active: bool = team or bool(data.get("pursuit", false))
	nearby_panel.visible = not active
	team_laps_panel.visible = active
	if not active:
		shown_team_laps = 0
		return
	var laps := team_half_summary(data.get("team_half_crossings", []), data.get("opponent_half_crossings", []))
	for i in range(team_lap_rows.size()):
		var row: Dictionary = team_lap_rows[i]
		row["row"].visible = i < laps.size()
		if i >= laps.size(): continue
		var lap_index: int = laps.size() - 1 - i
		row["distance"].text = "%d m" % roundi((lap_index + 1) * lap_length_m * .5)
		var delta: Variant = laps[lap_index]["delta"]
		var gap := "…" if delta == null else ("0.00 s" if absf(float(delta)) < 0.005 else "%s%.2f s" % ["+" if float(delta) > 0.0 else "−", absf(float(delta))])
		row["value"].text = "%.2f s (%s)" % [float(laps[lap_index]["seconds"]), gap]
	if laps.size() != shown_team_laps:
		team_laps_scroll.set_deferred("scroll_vertical", 0)
	shown_team_laps = laps.size()

func _build_bottom() -> void:
	# Only the pursuit uses the bottom bar; it sits above the row of status/settings buttons.
	bottom_bar = panel(self, Control.PRESET_BOTTOM_WIDE, 442, -212, -32, -96)
	bottom_bar.hide()
	var bar_skin: StyleBoxFlat = bottom_bar.get_theme_stylebox("panel").duplicate()
	bar_skin.set_content_margin_all(12)
	bottom_bar.add_theme_stylebox_override("panel", bar_skin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	bottom_bar.add_child(row)
	var center := HBoxContainer.new()
	scratch_center = center
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 48)
	row.add_child(center)
	var time := VBoxContainer.new()
	center.add_child(time)
	time.add_child(text("HUD_TIME", 16, MUTED))
	time_label = text("00:00.0", 40)
	time.add_child(time_label)
	var leader := VBoxContainer.new()
	center.add_child(leader)
	gap_caption = text("HUD_LEAD_POSITION", 16, MUTED)
	leader.add_child(gap_caption)
	gap_label = text("RACE_HUD_LEADING", 28, ACCENT)
	leader.add_child(gap_label)
	_build_pursuit_bar(row)
	var position := VBoxContainer.new()
	position.custom_minimum_size.x = 230
	row.add_child(position)
	var caption := text("HUD_POSITION", 16, MUTED)
	right_caption = caption
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	position.add_child(caption)
	position_label = text("1/8", 40)
	position_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	position.add_child(position_label)
	pursuit_time_label = text("00:00.00", 40)
	MenuStyle.logo_lettering(pursuit_time_label, 9, 4)
	pursuit_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	position.add_child(pursuit_time_label)
	pursuit_time_label.hide()
	# Time trials: the running clock sits in a box under the piste-O, the prediction below it.
	var solo_box := panel(self, Control.PRESET_TOP_RIGHT, -364, RIGHT_TOP + 182, -24, RIGHT_TOP + 346)
	solo_box.name = "SoloClock"
	solo_bottom = HBoxContainer.new()
	solo_box.add_child(solo_bottom)
	var clock_column := VBoxContainer.new()
	clock_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clock_column.add_theme_constant_override("separation", 2)
	solo_bottom.add_child(clock_column)
	clock_column.add_child(text("RACE_HUD_ELAPSED_TIME", 14, MUTED))
	solo_elapsed_label = text("—", 54)
	MenuStyle.logo_lettering(solo_elapsed_label, 10, 5)
	clock_column.add_child(solo_elapsed_label)
	var estimate_caption := text("RACE_HUD_ESTIMATED_FINISH_TIME", 14, MUTED)
	estimate_caption.custom_minimum_size.y = 26
	estimate_caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	clock_column.add_child(estimate_caption)
	solo_estimate_label = text("—", 30)
	solo_estimate_label.add_theme_font_override("font", MenuStyle.display())
	clock_column.add_child(solo_estimate_label)
	solo_bottom.visibility_changed.connect(func(): solo_box.visible = solo_bottom.visible)
	solo_bottom.hide()
	solo_box.hide()
	var help := VBoxContainer.new()
	help.name = "HudShortcuts"
	help.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	help.add_theme_constant_override("separation", 8)
	row.add_child(help)
	pause_hint = text("RACE_HUD_ESC_PAUSE", 17, MUTED)
	settings_hint = text("RACE_HUD_F10_SETTINGS", 17, MUTED)
	help.add_child(pause_hint)
	help.add_child(settings_hint)
	# ESC and F10 are on the button row right below the bar now.
	help.hide()

func set_keyboard_hints(mapping: RefCounted, profile: String) -> void:
	pause_hint.text = mapping.caption(profile, "pause") + String(TranslationServer.translate("HUD_PAUSE"))
	settings_hint.text = mapping.caption("global", "settings") + String(TranslationServer.translate("HUD_SETTINGS"))

func _build_solo_checkpoints() -> void:
	solo_panel = panel(left_stack, Control.PRESET_TOP_LEFT, 0, 0, 0, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	solo_panel.add_child(column)
	column.add_child(text("HUD_HALF_LAP_TIMES", 16, MUTED))
	solo_reference_label = text("", 16, MUTED)
	column.add_child(solo_reference_label)
	for i in range(12):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		column.add_child(row)
		var distance := text("%d m" % roundi((i + 1) * lap_length_m * .5), 19, MUTED)
		distance.custom_minimum_size.x = 72
		row.add_child(distance)
		var elapsed := text("—", 20)
		elapsed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elapsed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(elapsed)
		var delta := text("", 19)
		delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(delta)
		solo_rows.append({"row": row, "distance": distance, "elapsed": elapsed, "delta": delta})
	solo_panel.tooltip_text = "HUD_HALF_LAP_SOLO_HELP"
	solo_panel.hide()

static func solo_clock(seconds: float) -> String:
	var ticks := maxi(0, int(floor(seconds * 1000.0 + 0.00001)))
	return "%02d:%02d.%03d" % [ticks / 60000, (ticks / 1000) % 60, ticks % 1000]

static func estimated_finish(elapsed: float, remaining_m: float, speed_kmh: float) -> Variant:
	if not is_finite(elapsed) or not is_finite(remaining_m): return null
	if remaining_m <= 0.0: return maxf(0.0, elapsed)
	# Below walking speed the instantaneous prediction is not useful.
	if not is_finite(speed_kmh) or speed_kmh < 1.0: return null
	return maxf(0.0, elapsed) + remaining_m / (speed_kmh / 3.6)

func _update_solo(data: Dictionary) -> void:
	var solo := bool(data.get("solo_time_trial", false))
	solo_panel.visible = solo
	solo_bottom.visible = solo
	lap_label.get_parent().visible = true
	position_label.get_parent().visible = not solo
	if not solo: return
	nearby_panel.hide()
	team_laps_panel.hide()
	scratch_center.hide()
	pursuit_center.hide()
	var elapsed := float(data["seconds"])
	solo_elapsed_label.text = clock_text(elapsed)
	var estimate: Variant = estimated_finish(elapsed, float(data.get("solo_remaining_m", 0.0)), float(data.get("speed_kmh", 0.0)))
	solo_estimate_label.text = "—" if data.get("run_up", false) or estimate == null else solo_clock(float(estimate)).get_slice(".", 0)
	var reference: Dictionary = data.get("solo_reference", {})
	var kind := str(data.get("solo_reference_kind", "none"))
	var reference_splits: Array = reference.get("splits", []) if kind != "none" else []
	var titles := {"last": String(TranslationServer.translate("RACE_MENU_LAST_RIDE")), "recent": String(TranslationServer.translate("MENU_RECENT_PB_60_DAYS")), "alltime": String(TranslationServer.translate("MENU_ALL_TIME_PB"))}
	solo_reference_label.text = String(TranslationServer.translate("HUD_LEAD_IN_LAP_CLOCK_STARTS_AT_GO")) if data.get("run_up", false) else (String(TranslationServer.translate("HUD_TIME_PER_HALF_LAP")) if reference_splits.is_empty() else str(titles.get(kind, String(TranslationServer.translate("HUD_REFERENCE")))))
	if data.get("flying_lap", false) and data.get("run_up", false):
		solo_reference_label.text = tr("FLYING_LAP_CLOCK_AT_BELL")
	var crossings: Array = data.get("solo_crossings", [])
	var count := roundi(float(data.get("solo_distance_m", 500)) / (lap_length_m * .5))
	var completed: int = mini(crossings.size(), count)
	# Past elke halve ronde op een eigen rij (zoals de 1 km), dan blijft elke tijd op zijn vaste rij staan:
	# ronde 1 bovenaan en de tijden worden ingevuld. Anders schuift de nieuwste tijd bovenaan.
	var fixed_rows := count <= solo_rows.size()
	for i in range(solo_rows.size()):
		var row: Dictionary = solo_rows[i]
		row.row.visible = i < count
		var split_index: int = i if fixed_rows else (completed - 1 - i if i < completed else i)
		row.distance.text = "%d m" % roundi((split_index + 1) * lap_length_m * .5)
		var segment: float = float(crossings[split_index]) - (float(crossings[split_index - 1]) if split_index > 0 else 0.0) if split_index < completed else 0.0
		row.elapsed.text = "%.3f" % segment if split_index < completed else "—"
		row.delta.text = ""
		if split_index >= completed or split_index >= reference_splits.size(): continue
		var reference_segment := float(reference_splits[split_index]) - (float(reference_splits[split_index - 1]) if split_index > 0 else 0.0)
		var delta := snappedf(segment - reference_segment, 0.001)
		row.delta.text = "%+.3f s" % delta if delta != 0.0 else "0.000 s"
		row.delta.add_theme_color_override("font_color", Color("7ee2a8") if delta < 0.0 else (Color("ff9a9a") if delta > 0.0 else MUTED))

## Pursuit bar: one box per rider or team with flag and full name. The side in front is
## logo blue with a gold rim and a KOP badge; the chasing side is dark red.
func _build_pursuit_bar(row: HBoxContainer) -> void:
	pursuit_center = HBoxContainer.new()
	pursuit_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pursuit_center.add_theme_constant_override("separation", 12)
	row.add_child(pursuit_center)
	pursuit_lead_style = style(Color(MenuStyle.LOGO_BLUE, 0.94), MenuStyle.TRACK_GOLD)
	pursuit_lead_style.shadow_color = MenuStyle.NAVY
	pursuit_trail_style = style(Color(0.62, 0.106, 0.196, 0.94), MenuStyle.NAVY)
	pursuit_trail_style.shadow_color = Color("4a0b17")
	pursuit_tie_style = style(Color(MenuStyle.SKY, 0.16), MenuStyle.NAVY)
	for box in [pursuit_lead_style, pursuit_trail_style, pursuit_tie_style]:
		box.set_content_margin_all(8)
		box.content_margin_left = 14
		box.content_margin_right = 14
		box.set_corner_radius_all(12)
		box.shadow_offset = Vector2(0, 4)
	lead_badge_style = style(MenuStyle.TRACK_GOLD, MenuStyle.NAVY)
	chase_badge_style = style(Color("ffd7dd"), MenuStyle.NAVY)
	for badge in [lead_badge_style, chase_badge_style]:
		badge.set_border_width_all(2)
		badge.set_content_margin_all(1)
		badge.content_margin_left = 8
		badge.content_margin_right = 8
		badge.set_corner_radius_all(7)
		badge.shadow_size = 0
		badge.shadow_offset = Vector2.ZERO
	for i in range(2):
		if i == 1:
			var middle := VBoxContainer.new()
			middle.custom_minimum_size.x = 104
			middle.alignment = BoxContainer.ALIGNMENT_CENTER
			middle.add_theme_constant_override("separation", 0)
			pursuit_center.add_child(middle)
			var lap_caption := text(String(TranslationServer.translate("RIDES_LAP")).to_upper(), 13, MUTED)
			lap_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			middle.add_child(lap_caption)
			pursuit_lap_label = text("1/1", 30)
			pursuit_lap_label.add_theme_font_override("font", MenuStyle.display())
			pursuit_lap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			middle.add_child(pursuit_lap_label)
			# The signed gap stays available as text; each side shows its own lead or deficit.
			pursuit_gap_label = text("--", 16, MUTED)
			pursuit_gap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pursuit_gap_label.hide()
			middle.add_child(pursuit_gap_label)
		var shell := PanelContainer.new()
		shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shell.size_flags_stretch_ratio = 1.0
		shell.add_theme_stylebox_override("panel", pursuit_tie_style)
		pursuit_center.add_child(shell)
		pursuit_sides.append(shell)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		shell.add_child(line)
		var flag := TextureRect.new()
		flag.custom_minimum_size = Vector2(38, 26)
		flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(flag)
		pursuit_flags.append(flag)
		var identity := VBoxContainer.new()
		identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		identity.alignment = BoxContainer.ALIGNMENT_CENTER
		identity.add_theme_constant_override("separation", 2)
		line.add_child(identity)
		var heading := HBoxContainer.new()
		heading.add_theme_constant_override("separation", 8)
		identity.add_child(heading)
		var name_label := text("", 22)
		name_label.add_theme_font_override("font", MenuStyle.display())
		heading.add_child(name_label)
		var badge := text("", 12, MenuStyle.NAVY)
		badge.add_theme_font_override("font", MenuStyle.display())
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.hide()
		heading.add_child(badge)
		pursuit_badges.append(badge)
		var split := HBoxContainer.new()
		split.add_theme_constant_override("separation", 8)
		identity.add_child(split)
		split.add_child(text("HUD_PURSUIT_LAST_HALF_LAP", 12, ICE_TEXT))
		var lap_time := text("--", 17)
		lap_time.add_theme_font_override("font", MenuStyle.display())
		split.add_child(lap_time)
		var details := text("", 13, ICE_TEXT)
		details.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		split.add_child(details)
		pursuit_stats.append(details)
		var riders := HBoxContainer.new()
		riders.add_theme_constant_override("separation", 5)
		riders.hide()
		identity.add_child(riders)
		pursuit_rider_rows.append(riders)
		var gap_column := VBoxContainer.new()
		gap_column.alignment = BoxContainer.ALIGNMENT_CENTER
		gap_column.add_theme_constant_override("separation", 0)
		gap_column.custom_minimum_size.x = 112
		line.add_child(gap_column)
		var gap_caption := text("", 12, ICE_TEXT)
		gap_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		gap_column.add_child(gap_caption)
		pursuit_side_captions.append(gap_caption)
		var gap := text("", 28)
		gap.add_theme_font_override("font", MenuStyle.display())
		gap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		gap_column.add_child(gap)
		pursuit_side_gaps.append(gap)
		pursuit_names.append(name_label)
		pursuit_laps.append(lap_time)
	pursuit_center.hide()

## Team pursuit: the riders of each team as small labels; the one on the front is gold.
func _show_pursuit_riders(teams: Array) -> void:
	for side in range(2):
		var row := pursuit_rider_rows[side]
		var riders: Array = teams[side] if side < teams.size() else []
		row.visible = not riders.is_empty()
		var signature := str(riders)
		if row.get_meta(&"signature", "") == signature: continue
		row.set_meta(&"signature", signature)
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
		for rider in riders:
			var front := bool(rider.get("front", false))
			var pill := text(short_name(str(rider.get("name", ""))), 13, MenuStyle.NAVY if front else INK)
			pill.add_theme_font_override("font", MenuStyle.display())
			var skin := style(MenuStyle.TRACK_GOLD if front else Color(1, 1, 1, 0.18), Color.TRANSPARENT)
			skin.set_content_margin_all(1)
			skin.content_margin_left = 7
			skin.content_margin_right = 7
			skin.set_corner_radius_all(6)
			pill.add_theme_stylebox_override("normal", skin)
			if bool(rider.get("out", false)): pill.modulate.a = 0.45
			row.add_child(pill)

## "Lucía Navarro" -> "L. Navarro"; short or single names stay as they are.
static func short_name(full: String) -> String:
	var parts := full.strip_edges().split(" ", false)
	if parts.size() < 2 or full.strip_edges().length() <= 12: return full.strip_edges()
	return "%s. %s" % [parts[0].left(1), parts[parts.size() - 1]]

static func precise_clock(seconds: float) -> String:
	var ticks := maxi(0, int(floor(seconds * 100.0 + 0.00001)))
	return "%02d:%02d.%02d" % [ticks / 6000, (ticks / 100) % 60, ticks % 100]

func _update_pursuit_bar(data: Dictionary) -> void:
	var active := bool(data.get("pursuit", false))
	scratch_center.visible = not active
	pursuit_center.visible = active
	position_label.visible = not active
	pursuit_time_label.visible = active
	right_caption.text = "RACE_HUD_TOTAL_TIME" if active else "HUD_POSITION"
	if not active:
		return
	pursuit_time_label.text = precise_clock(float(data["seconds"]))
	pursuit_lap_label.text = "%d/%d" % [int(data.get("lap", 1)), int(data.get("laps", 1))]
	var countries: Array = data.get("pursuit_countries", ["", ""])
	for i in range(2):
		var country := str(countries[i]) if i < countries.size() else ""
		pursuit_flags[i].texture = Flags.texture(country) if not country.is_empty() else null
		pursuit_flags[i].visible = pursuit_flags[i].texture != null
	_show_pursuit_riders(data.get("pursuit_riders", [[], []]))
	pursuit_names[0].text = str(data.get("pursuit_player", data["names"][0]))
	pursuit_names[1].text = str(data.get("pursuit_opponent", "AI")).left(20)
	pursuit_names[1].tooltip_text = pursuit_names[1].text
	var times: Array = data.get("pursuit_laps", [-1.0, -1.0])
	for i in range(2):
		pursuit_laps[i].text = "%.2f s" % float(times[i]) if float(times[i]) >= 0.0 else ""
		var stats: Dictionary = data.get("pursuit_stats", [{}, {}])[i]
		pursuit_stats[i].text = String(TranslationServer.translate("HUD_1F_KM_H_0F_W")) % [float(stats["kmh"]), float(stats["watts"])] if float(times[i]) >= 0.0 and not stats.is_empty() else ""
	var live: Variant = data.get("pursuit_live_gap", null)
	pursuit_gap_label.text = ""
	if live != null:
		var gap: float = float(live)
		pursuit_gap_label.text = "0.00 s" if absf(gap) < 0.005 else "%s%.2f s" % ["+" if gap > 0.0 else "-", absf(gap)]
	# Each side shows the same gap from its own point of view: lead in gold, deficit in white.
	for i in range(2):
		var own: float = 0.0 if live == null else float(live) * (1.0 if i == 0 else -1.0)
		var shown := live != null
		pursuit_side_gaps[i].text = ("%.2f s" % absf(own)) if shown else ""
		pursuit_side_captions[i].text = "" if not shown else ("HUD_PURSUIT_EVEN" if absf(own) < 0.005 else ("HUD_PURSUIT_AHEAD" if own > 0.0 else "HUD_PURSUIT_BEHIND"))
		pursuit_side_gaps[i].add_theme_color_override("font_color", ACCENT if shown and own >= 0.005 else INK)
	# Race leadership uses equal-distance elapsed times, not a single fast lap.
	var delta: float = float(data.get("pursuit_split_delta", 0.0))
	var tied := absf(delta) < 0.005
	for i in range(2):
		var leads := (delta < 0.0) if i == 0 else (delta > 0.0)
		pursuit_sides[i].add_theme_stylebox_override("panel", pursuit_tie_style if tied else (pursuit_lead_style if leads else pursuit_trail_style))
		pursuit_badges[i].visible = not tied
		pursuit_badges[i].text = "HUD_PURSUIT_FRONT" if leads else "HUD_PURSUIT_CHASER"
		pursuit_badges[i].add_theme_color_override("font_color", MenuStyle.NAVY if leads else Color("4a0b17"))
		pursuit_badges[i].add_theme_stylebox_override("normal", lead_badge_style if leads else chase_badge_style)
		var ink := INK
		pursuit_names[i].add_theme_color_override("font_color", ink)
		pursuit_laps[i].add_theme_color_override("font_color", ink)
		pursuit_stats[i].add_theme_color_override("font_color", ink)

func _build_developer() -> void:
	developer_panel = panel(self, Control.PRESET_CENTER_TOP, -550, 160, 550, 888)
	developer_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	developer_panel.add_theme_stylebox_override("panel", style(Color(MenuStyle.NAVY, 0.94), ACCENT))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	developer_panel.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	var title := text("HUD_DEVELOPER_HUD", 24, ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var close := Button.new()
	close.text = "HUD_X_CLOSE"
	close.custom_minimum_size = Vector2(150, 42)
	close.pressed.connect(toggle_developer)
	heading.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	developer_body = VBoxContainer.new()
	developer_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	developer_body.add_theme_constant_override("separation", 18)
	scroll.add_child(developer_body)
	developer_panel.hide()

func toggle_developer() -> void:
	developer_enabled = not developer_enabled
	developer_panel.visible = developer_enabled and visible

func set_developer_texts(labels: Array[Label]) -> void:
	for item in labels:
		item.add_theme_font_size_override("font_size", 19)
		item.add_theme_color_override("font_color", INK)
		item.add_theme_constant_override("outline_size", 0)
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		developer_body.add_child(item)

static func clock_text(seconds: float) -> String:
	# Integer tenths avoid 00:60.0 on rounding at a minute boundary.
	var tenths: int = maxi(0, int(floor(seconds * 10.0 + 0.00001)))
	var minutes: int = tenths / 600
	return "%02d:%02d.%d" % [minutes, (tenths / 10) % 60, tenths % 10]

static func nearby_ids(order: Array[int], player: int = 0) -> Array[int]:
	if order.is_empty():
		return []
	var count: int = mini(6, order.size())
	if order.size() <= count or order[0] == player:
		return order.slice(0, count)
	# Pin the actual race leader, then reserve five places for the local window.
	var others: Array[int] = order.slice(1)
	var slots: int = count - 1
	var start: int = clampi(others.find(player) - 2, 0, others.size() - slots)
	var result: Array[int] = []
	result.append(order[0])
	for index in range(start, start + slots):
		result.append(others[index])
	return result

func update_madison_exchange(state: Dictionary) -> void:
	madison_exchange.update_state(state)
	if madison_exchange.visible:
		status_panel.hide()

func _layout_signals() -> void:
	if signals == null or left_stack == null: return
	var left := left_stack.get_rect().end.x+16.0
	var right := size.x-16.0
	for card in [map_panel,points_panel,eliminated_panel]:
		if card != null and card.visible: right = minf(right,card.get_rect().position.x-16.0)
	var top := power_meter.get_rect().end.y+16.0
	var bottom := size.y-24.0
	if bottom_bar.visible: bottom = minf(bottom,bottom_bar.get_rect().position.y-16.0)
	signals.set_free_view(Rect2(Vector2(left,top),Vector2(maxf(1.0,right-left),maxf(1.0,bottom-top))))

func update_race(data: Dictionary) -> void:
	_layout_signals()
	_update_energy(data)
	_update_pursuit_bar(data)
	_update_team_laps(data)
	_update_solo(data)
	_update_event_title(data.get("event", {}))
	slipstream_heading.visible = bool(data.get("draft_enabled", true))
	slipstream_bar.visible = bool(data.get("draft_enabled", true))
	var team: bool = bool(data.get("team_mode", false))
	var active: bool = team and bool(data.get("team_active", false))
	var target: float = float(data.get("team_target", -1.0))
	var out: bool = bool(data.get("team_out", false))
	var role := ""
	if active:
		role = String(TranslationServer.translate("HUD_COAST_AUTOMATICALLY_REJOIN_AT_THE_BACK")) if out else (String(TranslationServer.translate("HUD_FIRST_TURN_ON_THE_FRONT_STEER_RIGHT_TO_CHANGE_OVER")) if target < 0.0 else (String(TranslationServer.translate("HUD_LEADING_STEER_RIGHT_TO_CHANGE_OVER")) if bool(data.get("team_leading", false)) else "Positie %d/%d" % [int(data.get("team_rank", 1)), int(data.get("team_count", 3))]))
	var following: bool = not bool(data.get("team_leading", false))
	var pc_control := bool(data.get("pc_control", false))
	var ceiling: float = float(data.get("pc_power_limit_watts", -1.0)) if pc_control else -1.0
	var actual: float = float(data.get("pc_delivered_watts", data["watts"])) if pc_control and ceiling >= 0.0 else float(data["watts"])
	var reserve: Variant = data.get("pc_energy_fraction", null) if pc_control else null
	var energy: float = float(reserve) if (reserve is int or reserve is float) and is_finite(float(reserve)) else -1.0
	power_meter.set_power(actual, target, active and following and not out and target >= 0.0, role, ceiling, float(data["watts"]) if pc_control else -1.0, energy)
	status_panel.offset_top = 260.0
	status_panel.offset_bottom = 322.0
	speed_label.text = "%.1f" % float(data.get("speed_kmh", 0.0))
	var maximum: float = maxf(0.01, float(data.get("draft_max", 0.69)) * 100.0)
	var reduction: float = clampf(float(data.get("draft_reduction", 0.0)) * 100.0, 0.0, maximum)
	slipstream_bar.max_value = maximum
	slipstream_bar.value = reduction
	slipstream_label.text = "%d%%" % roundi(reduction)
	slipstream_bar.tooltip_text = String(TranslationServer.translate("HUD_0F_LESS_AIR_RESISTANCE_MAXIMUM_0F")) % [reduction, maximum]
	var bpm: Variant = data.get("heart_rate_bpm", null)
	heart_label.text = "%d bpm" % int(bpm) if (bpm is int or bpm is float) and int(bpm) > 0 else "— bpm"
	var rpm: Variant = data.get("cadence_rpm", null)
	cadence_label.text = "%d rpm" % roundi(float(rpm)) if (rpm is int or rpm is float) and is_finite(float(rpm)) and float(rpm) >= 0.0 else "— rpm"
	# Selection alone never means ERG is active. Future bridge integration supplies
	# these two fields only after confirming the actual trainer state.
	var erg_watts: Variant = data.get("erg_target_w", null)
	var erg_active: bool = bool(data.get("erg_active", false)) and (erg_watts is int or erg_watts is float)
	if erg_active:
		erg_active = is_finite(float(erg_watts)) and float(erg_watts) >= 0.0
	gear_label.text = "ERG %.0f W" % float(erg_watts) if erg_active else str(data["gear"])
	gear_label.get_parent().get_child(0).text = "HUD_RESISTANCE" if erg_active else "HUD_GEAR"
	var lap_suffix: int = int(data.get("lap_credit", 0))
	lap_label.text = String(TranslationServer.translate("HUD_NEUTRAL")) if data.get("neutralised", false) else ("%d/%d %+d" % [data["lap"], data["laps"], lap_suffix] if lap_suffix != 0 else "%d/%d" % [data["lap"], data["laps"]])
	time_label.text = clock_text(data["seconds"])
	position_label.text = "%d/%d" % [data["position"], data["count"]]
	gap_label.text = data["leader_gap"]
	gap_caption.text = String(TranslationServer.translate("RACE_HUD_TO_LAST")) if bool(data.get("elimination", false)) else (String(TranslationServer.translate("HUD_PELOTON")) if not str(data.get("peloton_gap", "")).is_empty() else String(TranslationServer.translate("HUD_LEAD_POSITION")))
	status_label.text = data.get("notice", "")
	status_panel.visible = not madison_exchange.visible and not status_label.text.is_empty() and signals.countdown_label.text.is_empty()
	# In de afvalling verdwijnt het bolletje van wie niet meer rijdt: afgevallen of in de finale over de streep.
	map.set_eliminated_riders(data.get("off_track", data.get("eliminated", [])) if bool(data.get("elimination", false)) else [])
	map.set_progress(data["distances"])
	map.set_race_leader(data.get("race_positions", []) if bool(data.get("points_race", false)) else [])
	map.set_colors(data["colours"])
	map.set_peloton(data.get("peloton", {}))
	card_position_label.text = position_label.text
	card_gap_caption.text = gap_caption.text
	card_gap_label.text = str(gap_label.text)
	card_gap_label.visible = not card_gap_label.text.is_empty()
	card_time_label.text = time_label.text
	var bunch_race := not bool(data.get("pursuit", false)) and not bool(data.get("solo_time_trial", false))
	card_header.visible = bunch_race
	card_time_label.get_parent().visible = bunch_race
	bottom_bar.visible = bool(data.get("pursuit", false))
	peloton_label.text = str(data.get("peloton_gap", ""))
	peloton_label.visible = not peloton_label.text.is_empty()
	_update_eliminated(data)
	var order: Array[int] = data["order"].duplicate()
	if bool(data.get("elimination", false)):
		for id in data.get("eliminated", []): order.erase(int(id))
	var ids: Array[int] = nearby_ids(order)
	var positions: Array = data.get("race_positions", [])
	if positions.size() == order.size(): ids = closest_race_ids(order, positions)
	var hidden_count: int = order.size() - ids.size()
	nearby_others.text = String(TranslationServer.translate("RACE_HUD_D_OTHERS")) % hidden_count
	nearby_others.visible = hidden_count > 0
	for index in range(rider_rows.size()):
		var row: Dictionary = rider_rows[index]
		row["shell"].visible = index < ids.size()
		if index >= ids.size():
			continue
		var id: int = ids[index]
		row["shell"].set_meta("rider_id", id)
		row["rank"].text = str(order.find(id) + 1)
		row["name"].text = data["names"][id]
		row["name"].tooltip_text = data["names"][id]
		row["marker"].add_theme_color_override("font_color", data["colours"][id])
		row["gap"].text = data["gaps"][id]
		row["shell"].add_theme_stylebox_override("panel", row_player if id == 0 else row_normal)
		for key in ["rank", "name", "gap"]:
			row[key].add_theme_color_override("font_color", MenuStyle.NAVY if id == 0 else (INK if key == "name" else MUTED))

## While a race HUD is on screen the shared status, settings and exit buttons move to the
## bottom right (above the bottom bar when it is shown); they return when every HUD hides.
## Trainings put the exit button in the top-right corner (8..60 px); races keep it at the
## right end of the bottom row, where there is room.
const HUD_CORNER_TOP := 8.0
const RIGHT_TOP := 14.0
## Set by training HUDs that want the exit button in the corner.
var exit_in_corner := false
## Room of the Record button in the race row, including the space next to it.
const RECORD_SLOT := 132.0

## Record only has a place once video capture is on (settings, issue #125).
func record_shown() -> bool:
	if not is_inside_tree(): return false
	return get_tree().get_nodes_in_group(&"hud_toolbar").any(func(item): return item.has_meta(&"hud_optional") and item.visible)

func _place_toolbar() -> void:
	if not is_inside_tree(): return
	var active := false
	var workout_hud: Control
	var radio_hud: Control
	var corner := false
	var record := record_shown()
	for hud in get_tree().get_nodes_in_group(&"race_hud_layouts"):
		if hud is Control and hud.is_visible_in_tree():
			active = true
			if hud.has_method("place_workout_button"):
				workout_hud = hud
			if hud.has_method("place_radio_dock"):
				radio_hud = hud
			if hud.get(&"exit_in_corner"):
				corner = true
	for item in get_tree().get_nodes_in_group(&"hud_toolbar"):
		var control := item as Control
		if control == null: continue
		# Vélodrome Radio chooses its own spot (radio_dock.gd), with the HUD's help.
		if control.has_meta(&"radio_dock"):
			control.get_meta(&"radio_dock").place(active, radio_hud)
			continue
		if not control.has_meta(&"menu_offsets"):
			control.set_meta(&"menu_offsets", [control.anchor_top, control.anchor_bottom, control.offset_top, control.offset_bottom, control.offset_left, control.offset_right])
		var home: Array = control.get_meta(&"menu_offsets")
		control.set_meta(&"hud_active", active)
		if not active:
			control.anchor_top = home[0]
			control.anchor_bottom = home[1]
			control.offset_top = home[2]
			control.offset_bottom = home[3]
			control.offset_left = home[4]
			control.offset_right = home[5]
		elif corner and control.has_meta(&"hud_corner"):
			control.anchor_top = 0.0
			control.anchor_bottom = 0.0
			control.offset_top = HUD_CORNER_TOP
			control.offset_bottom = HUD_CORNER_TOP + float(home[3]) - float(home[2])
			control.offset_left = home[4]
			control.offset_right = home[5]
		else:
			# A button can ask for the row height (Record is 44 px tall in the menus, 52 here).
			var height: float = float(control.get_meta(&"hud_height", float(home[3]) - float(home[2])))
			control.anchor_top = 1.0
			control.anchor_bottom = 1.0
			control.offset_bottom = -24.0
			control.offset_top = -24.0 - height
			# Buttons may name their own x position in the race row (room for Record).
			var x: Array = control.get_meta(&"hud_x", [home[4], home[5]])
			# Without the exit button at its end, the row moves right to the card margin.
			var shift := 44.0 if corner and control.has_meta(&"hud_x") else 0.0
			if not record and control.has_meta(&"hud_x") and not control.has_meta(&"hud_optional"): shift += RECORD_SLOT
			control.offset_left = float(x[0]) + shift
			control.offset_right = float(x[1]) + shift
		if workout_hud != null and control.has_meta(&"workout_row"):
			workout_hud.call("place_workout_button", control, int(control.get_meta(&"workout_row")))
		if control.has_method("refresh_hud_layout"): control.refresh_hud_layout()

## True while the Vélodrome Radio bar is shown in a race or training.
func radio_bar_shown() -> bool:
	if not is_inside_tree(): return false
	var radio_bar := get_tree().get_first_node_in_group(&"radio_dock_bar") as Control
	return radio_bar != null and radio_bar.visible

static func closest_race_ids(order: Array[int], positions: Array) -> Array[int]:
	var close: Array[int] = order.duplicate()
	close.sort_custom(func(a: int, b: int) -> bool:
		var first: float = absf(float(positions[a])-float(positions[0]))
		var second: float = absf(float(positions[b])-float(positions[0]))
		return a < b if first == second else first < second)
	close.resize(mini(6,close.size()))
	close.sort_custom(func(a: int, b: int) -> bool: return order.find(a) < order.find(b))
	return close
