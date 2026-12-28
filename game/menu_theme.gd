extends RefCounted
## Shared menu/HUD palette. National-kit colours remain independent.
const INK := Color("122c50")
const MUTED := Color("536980")
const BLUE := Color("164e98")
const IVORY := Color("f5f1e7")
const PAPER := Color("fffdf8")
const PALE := Color("e0edf5")
const LINE := Color("d2d9df")
const WOOD := Color("bc8a43")
const GOLD := Color("f8e9c7")
static var cached: Theme

static func panel(fill: Color = IVORY, outline: Color = Color.TRANSPARENT, padding: int = 18, radius: int = 12) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = fill
	skin.border_color = outline
	skin.set_border_width_all(1 if outline.a > 0 else 0)
	skin.set_corner_radius_all(radius)
	skin.set_content_margin_all(padding)
	return skin

static func focus_ring(radius: int = 9) -> StyleBox:
	return preload("res://menu_focus_style.gd").new(radius)

static func toggle_focus(button: BaseButton) -> void:
	button.add_theme_stylebox_override("focus", focus_ring())

static func heading() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Arial", "Liberation Sans", "DejaVu Sans"])
	font.font_weight = 700
	font.font_italic = true
	return font

static func icon(mark: String, colour: Color = INK, side: int = 24) -> ImageTexture:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24"><g fill="none" stroke="#%s" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">%s</g></svg>' % [side, side, colour.to_html(false), mark]
	var image := Image.new()
	image.load_svg_from_string(svg)
	return ImageTexture.create_from_image(image)

static func create() -> Theme:
	if cached != null: return cached
	cached = Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Arial", "Liberation Sans", "DejaVu Sans"])
	cached.default_font = font
	cached.default_font_size = 20
	for kind in ["Label", "Button", "OptionButton", "CheckBox", "CheckButton", "LineEdit", "PopupMenu", "TabContainer", "TabBar", "TextEdit", "AcceptDialog"]:
		for name in ["font_color", "font_hover_color", "font_focus_color", "font_uneditable_color", "font_unselected_color"]:
			cached.set_color(name, kind, INK)
		cached.set_color("font_disabled_color", kind, MUTED)
		cached.set_color("font_pressed_color", kind, Color.WHITE)
		cached.set_color("font_selected_color", kind, Color.WHITE)
		cached.set_color("font_outline_color", kind, Color.TRANSPARENT)
	for kind in ["Button", "OptionButton"]:
		cached.set_stylebox("normal", kind, logo_card(PAPER, NAVY, 2, LOGO_BLUE, 10, 4, 12))
		cached.set_stylebox("hover", kind, logo_card(ICE, NAVY, 2, LOGO_BLUE, 10, 4, 12))
		cached.set_stylebox("pressed", kind, logo_card(LOGO_BLUE, NAVY, 2, NAVY, 10, 2, 12))
		cached.set_stylebox("disabled", kind, logo_card(IVORY, LINE, 2, LINE, 10, 4, 12))
		cached.set_stylebox("focus", kind, focus_ring())
		cached.set_constant("outline_size", kind, 0)
	cached.set_icon("arrow", "OptionButton", icon('<path d="m7 10 5 5 5-5"/>', Color.WHITE))
	cached.set_constant("modulate_arrow", "OptionButton", 1)
	cached.set_icon("updown", "SpinBox", icon('<path d="m8 8 4-4 4 4M8 16l4 4 4-4"/>'))
	for state in ["up", "up_hover", "up_pressed", "up_disabled"]:
		cached.set_icon(state, "SpinBox", icon('<path d="m7 15 5-5 5 5"/>'))
	for state in ["down", "down_hover", "down_pressed", "down_disabled"]:
		cached.set_icon(state, "SpinBox", icon('<path d="m7 9 5 5 5-5"/>'))
	for kind in ["LineEdit", "TextEdit"]:
		cached.set_stylebox("normal", kind, panel(PAPER, LINE, 10, 8))
		cached.set_stylebox("read_only", kind, panel(PALE, LINE, 10, 8))
		cached.set_stylebox("focus", kind, focus_ring(8))
		cached.set_color("caret_color", kind, BLUE)
		cached.set_color("selection_color", kind, BLUE)
		cached.set_color("font_placeholder_color", kind, MUTED)
	for kind in ["CheckBox", "CheckButton"]:
		cached.set_stylebox("focus", kind, focus_ring())
		cached.set_color("font_pressed_color", kind, INK)
		cached.set_icon("checked", kind, icon('<rect x="3" y="3" width="18" height="18" rx="4"/><path d="m7 12 3 3 7-7"/>', BLUE))
		cached.set_icon("unchecked", kind, icon('<rect x="3" y="3" width="18" height="18" rx="4"/>', MUTED))
		cached.set_stylebox("normal", kind, panel(Color.TRANSPARENT, Color.TRANSPARENT, 8))
		cached.set_stylebox("pressed", kind, panel(PALE, Color.TRANSPARENT, 8))
	for kind in ["PopupMenu", "AcceptDialog", "Window", "PanelContainer", "TooltipPanel"]:
		cached.set_stylebox("panel", kind, panel(PAPER, LINE))
	cached.set_color("font_color", "TooltipLabel", INK)
	cached.set_stylebox("hover", "PopupMenu", panel(PALE, Color.TRANSPARENT, 6))
	cached.set_color("font_hover_color", "PopupMenu", INK)
	cached.set_stylebox("panel", "TabContainer", panel(PAPER, LINE, 18))
	for kind in ["TabContainer", "TabBar"]:
		cached.set_stylebox("tab_focus", kind, focus_ring(8))
		cached.set_color("font_hovered_color", kind, INK)
		cached.set_stylebox("tab_selected", kind, logo_card(LOGO_BLUE, NAVY, 2, NAVY, 8, 3, 14))
		cached.set_stylebox("tab_unselected", kind, logo_card(PAPER, NAVY, 2, LOGO_BLUE, 8, 3, 14))
		cached.set_stylebox("tab_hovered", kind, logo_card(ICE, NAVY, 2, LOGO_BLUE, 8, 3, 14))
		cached.set_color("font_selected_color", kind, Color.WHITE)
	for kind in ["HSlider", "VSlider"]:
		cached.set_stylebox("slider", kind, panel(LINE, Color.TRANSPARENT, 3, 4))
		cached.set_stylebox("grabber_area", kind, panel(BLUE, Color.TRANSPARENT, 3, 4))
		cached.set_stylebox("grabber_area_highlight", kind, panel(BLUE, Color.TRANSPARENT, 3, 4))
		var knob := icon('<circle cx="12" cy="12" r="8" fill="#164e98" stroke="#fffdf8"/>', BLUE)
		cached.set_icon("grabber", kind, knob)
		cached.set_icon("grabber_highlight", kind, knob)
	for kind in ["VScrollBar", "HScrollBar"]:
		cached.set_stylebox("scroll", kind, panel(IVORY, Color.TRANSPARENT, 3, 4))
		for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
			cached.set_stylebox(state, kind, panel(MUTED, Color.TRANSPARENT, 4, 4))
	cached.set_stylebox("separator", "HSeparator", panel(LINE, Color.TRANSPARENT, 1, 0))
	var window_border := panel(IVORY, NAVY, 12, 12)
	window_border.set_border_width_all(2)
	window_border.border_width_top = 32
	window_border.expand_margin_top = 32
	window_border.expand_margin_left = 2
	window_border.expand_margin_right = 2
	window_border.expand_margin_bottom = 2
	for state in ["embedded_border", "embedded_unfocused_border"]: cached.set_stylebox(state, "Window", window_border)
	cached.set_color("title_color", "Window", PAPER)
	cached.set_font("title_font", "Window", heading())
	cached.set_font_size("title_font_size", "Window", 20)
	cached.set_constant("title_height", "Window", 32)
	for state in ["close", "close_pressed"]: cached.set_icon(state, "Window", icon('<path d="m6 6 12 12M18 6 6 18"/>', PAPER))
	for kind in ["Tree", "ItemList"]:
		cached.set_stylebox("panel", kind, panel(PAPER, LINE, 10, 8))
		cached.set_color("font_color", kind, INK)
		cached.set_color("font_selected_color", kind, Color.WHITE)
		for state in ["selected", "selected_focus"]: cached.set_stylebox(state, kind, panel(BLUE, BLUE, 4, 4))
	cached.set_stylebox("background", "ProgressBar", panel(PALE, Color.TRANSPARENT, 4, 6))
	cached.set_stylebox("fill", "ProgressBar", panel(LOGO_BLUE, Color.TRANSPARENT, 4, 6))
	return cached

static func catalogue_table(table: Tree) -> void:
	table.add_theme_stylebox_override("focus", focus_ring())
	table.add_theme_color_override("title_button_color", INK)
	for state in ["hovered", "hovered_dimmed"]:
		table.add_theme_stylebox_override(state, panel(PALE, Color.TRANSPARENT, 4, 4))
		table.add_theme_color_override("font_" + state + "_color", INK)
	for state in ["hovered_selected", "hovered_selected_focus"]:
		table.add_theme_stylebox_override(state, panel(BLUE.lightened(0.10), Color.TRANSPARENT, 4, 4))
	table.add_theme_color_override("font_hovered_selected_color", Color.WHITE)
	var heading := panel(PALE, LINE, 8, 4)
	for state in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		table.add_theme_stylebox_override(state, heading)

static func primary(button: Button) -> void:
	button.add_theme_stylebox_override("focus", focus_ring(10))
	for state in ["normal", "pressed", "hover"]:
		button.add_theme_stylebox_override(state, logo_card(LOGO_BLUE.lightened(.10) if state == "hover" else LOGO_BLUE, NAVY, 3, NAVY, 10, 2 if state == "pressed" else 4, 14))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_stylebox_override("disabled", logo_card(LINE, LINE, 3, LINE, 10, 4, 14))
	button.add_theme_color_override("font_disabled_color", MUTED)

static func destructive(button: Button) -> void:
	var warning := Color("a44135")
	button.add_theme_stylebox_override("normal", panel(PAPER, warning, 14, 10))
	button.add_theme_stylebox_override("hover", panel(warning.lightened(.88), warning, 14, 10))
	button.add_theme_stylebox_override("pressed", panel(warning, warning, 14, 10))
	for state in ["font_color", "font_hover_color", "font_focus_color"]: button.add_theme_color_override(state, warning)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_stylebox_override("focus", focus_ring(10))

static func logo() -> TextureRect:
	var image: Texture2D = preload("res://assets/branding/velodrome_wordmark.png")
	var atlas := AtlasTexture.new()
	atlas.atlas = image
	# This source includes transparent export padding; frame the actual wordmark.
	atlas.region = Rect2(28, 142, 2138, 414)
	var node := TextureRect.new()
	node.texture = atlas
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.custom_minimum_size = Vector2(600, 112)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node

## Logo style (main menu): navy rims, a blue "extrusion" and track gold, as in the wordmark.
const NAVY := Color("0a1b49")
const LOGO_BLUE := Color("0062c5")
const SKY := Color("6ecbf4")
const ICE := Color("e3f1f7")
const TRACK_GOLD := Color("ffd064")
const SLATE := Color("3a5577")
const DISPLAY_FONT_PATH := "res://assets/fonts/Saira-BlackItalic.ttf"
static var cached_display: Font

## Heavy italic display face (Saira Black Italic, OFL). Falls back to the system heading font.
static func display() -> Font:
	if cached_display != null: return cached_display
	if ResourceLoader.exists(DISPLAY_FONT_PATH):
		cached_display = load(DISPLAY_FONT_PATH)
	if cached_display == null:
		var fallback := heading()
		fallback.font_weight = 900
		cached_display = fallback
	return cached_display

## White lettering with a navy outline and a blue drop underneath, like the wordmark.
static func logo_lettering(text: Label, outline: int = 10, depth: int = 5) -> void:
	text.begin_bulk_theme_override()
	text.add_theme_font_override("font", display())
	text.add_theme_color_override("font_color", Color.WHITE)
	text.add_theme_color_override("font_outline_color", NAVY)
	text.add_theme_constant_override("outline_size", outline)
	text.add_theme_color_override("font_shadow_color", LOGO_BLUE)
	text.add_theme_constant_override("shadow_offset_x", 0)
	text.add_theme_constant_override("shadow_offset_y", depth)
	text.add_theme_constant_override("shadow_outline_size", outline)
	text.end_bulk_theme_override()

## Makes a translucent card really see-through. Godot also paints a StyleBoxFlat shadow
## behind the fill, so a see-through card with the blue extrusion looked solid. The
## extrusion is kept as a separate band that card_depth() draws behind the panel.
static func see_through(skin: StyleBoxFlat, depth: Color = LOGO_BLUE, lift: int = 5) -> StyleBoxFlat:
	skin.shadow_size = 0
	skin.shadow_offset = Vector2.ZERO
	skin.shadow_color = Color.TRANSPARENT
	var band := StyleBoxFlat.new()
	band.draw_center = false
	band.border_color = depth
	band.border_width_bottom = lift + skin.border_width_bottom
	band.corner_radius_top_left = skin.corner_radius_top_left
	band.corner_radius_top_right = skin.corner_radius_top_right
	band.corner_radius_bottom_left = skin.corner_radius_bottom_left
	band.corner_radius_bottom_right = skin.corner_radius_bottom_right
	band.corner_detail = skin.corner_detail
	skin.set_meta(&"card_depth", band)
	skin.set_meta(&"card_lift", lift)
	return skin

## Adds the extrusion band behind a panel. It follows the panel's current "panel" style,
## so a panel that switches between solid and see-through styles keeps the right look.
static func card_depth(panel: Control) -> void:
	if panel.has_meta(&"card_depth_layer"): return
	var layer := Control.new()
	layer.name = "CardDepth"
	layer.show_behind_parent = true
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_meta(&"card_depth_layer", layer)
	# Internal, so it is not counted as a child. A container may still move it, so the
	# band is drawn relative to the panel, not the layer.
	panel.add_child(layer, false, Node.INTERNAL_MODE_FRONT)
	layer.draw.connect(func(): _paint_card_depth(layer, panel))
	panel.draw.connect(layer.queue_redraw)

static func _paint_card_depth(layer: Control, panel: Control) -> void:
	var skin := panel.get_theme_stylebox(&"panel")
	if skin == null or not skin.has_meta(&"card_depth"): return
	var lift := float(skin.get_meta(&"card_lift", 5))
	(skin.get_meta(&"card_depth") as StyleBox).draw(layer.get_canvas_item(), Rect2(Vector2(0.0, lift) - layer.position, panel.size))

## Chunky card: a thick rim with a solid "extrusion" below it instead of a soft shadow.
static func logo_card(fill: Color = PAPER, rim: Color = NAVY, rim_width: int = 3, depth: Color = LOGO_BLUE, radius: int = 20, lift: int = 7, padding: int = 0) -> StyleBoxFlat:
	var skin := panel(fill, rim, padding, radius)
	skin.set_border_width_all(rim_width)
	skin.shadow_color = depth
	skin.shadow_size = 1
	skin.shadow_offset = Vector2(0, lift)
	return skin

## Large menu sheet or dialog in the logo style (replaces the ivory sheet with the wood edge).
static func sheet(padding: int = 26, fill: Color = IVORY) -> StyleBoxFlat:
	return logo_card(fill, NAVY, 3, LOGO_BLUE, 20, 8, padding)
