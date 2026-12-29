extends Control
## EuroMax Cycling: studiobeeld (de cabine met de presentatoren) en de logo-overgang met swirl.
## De overgang is een zwart scherm waarop het EuroMax-logo inzwiert, even blijft staan en weer uitzwiert.
const S := preload("res://euromax/euromax_style.gd")
const Slab := preload("res://euromax/euromax_slab.gd")
const LOGO := preload("res://assets/commentary/textures/euromax_cycling_logo.png")
const DESIGN_W := 1920.0
const COMPACT_BELOW := 1300.0
const SWIRL_SHADER := """
shader_type canvas_item;
uniform sampler2D logo : filter_linear;
uniform float black = 0.0;
uniform float amount = 0.0;
uniform float aspect = 1.7778;
uniform float logo_aspect = 2.4;
void fragment() {
	vec2 p = UV - vec2(0.5);
	p.x *= aspect;
	float r = length(p);
	float twist = (1.0 - amount) * 9.0 * (1.0 - smoothstep(0.0, 0.85, r));
	float c = cos(twist);
	float s = sin(twist);
	vec2 q = vec2(c * p.x - s * p.y, s * p.x + c * p.y);
	q /= mix(0.35, 1.0, amount);
	float width = 0.46 * aspect;
	vec2 uv = q / vec2(width, width / logo_aspect) + vec2(0.5);
	vec4 tex = vec4(0.0);
	if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) tex = texture(logo, uv);
	float visible = tex.a * clamp(amount * 1.6, 0.0, 1.0);
	COLOR = vec4(mix(vec3(0.0), tex.rgb, visible), max(black, visible));
}
"""

## Ruimte onderaan die de Vélodrome-balk inneemt (alleen bij volledig scherm), in schermpixels.
var reserve_px := 0.0
var canvas: Control
var subtitles: Control
var veil: ColorRect
var material_veil: ShaderMaterial
var caption_text := ""
var studio_visible := false
var on_location := false
var built_key := ""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	canvas = Control.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	subtitles = Control.new()
	subtitles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(subtitles)
	subtitles.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil = ColorRect.new()
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.color = Color.WHITE
	var shader := Shader.new()
	shader.code = SWIRL_SHADER
	material_veil = ShaderMaterial.new()
	material_veil.shader = shader
	material_veil.set_shader_parameter("logo", LOGO)
	material_veil.set_shader_parameter("black", 0.0)
	material_veil.set_shader_parameter("amount", 0.0)
	material_veil.set_shader_parameter("aspect", 16.0 / 9.0)
	material_veil.set_shader_parameter("logo_aspect", float(LOGO.get_width()) / float(LOGO.get_height()))
	veil.material = material_veil
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.visible = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if is_instance_valid(material_veil) and size.y > 0.0: material_veil.set_shader_parameter("aspect", size.x / size.y)
		_rebuild(true)

## Zwart (0 tot 1) en logo-zichtbaarheid met swirl (0 tot 1); beide 0 betekent dat de sluier weg is.
func set_black(value: float) -> void:
	material_veil.set_shader_parameter("black", value)
	veil.visible = value > 0.001 or float(material_veil.get_shader_parameter("amount")) > 0.001

func set_amount(value: float) -> void:
	material_veil.set_shader_parameter("amount", value)
	veil.visible = value > 0.001 or float(material_veil.get_shader_parameter("black")) > 0.001

func get_black() -> float:
	return float(material_veil.get_shader_parameter("black"))

func get_amount() -> float:
	return float(material_veil.get_shader_parameter("amount"))

## `live`: de reporter ter plaatse in plaats van de cabine.
func show_studio(line: String, live := false) -> void:
	caption_text = line
	on_location = live
	studio_visible = true
	_rebuild(false)

func hide_studio() -> void:
	studio_visible = false
	_rebuild(false)

func _rebuild(force: bool) -> void:
	var key := "%s|%s|%s|%s|%s" % [studio_visible, caption_text, size, reserve_px, on_location]
	if not force and key == built_key: return
	built_key = key
	for child in canvas.get_children(): child.queue_free()
	for child in subtitles.get_children(): child.queue_free()
	if not studio_visible or size.x < 8.0: return
	var scale_factor := size.x / DESIGN_W
	canvas.scale = Vector2.ONE * scale_factor
	canvas.size = size / scale_factor
	# Logo linksboven.
	var logo := _slab(Rect2(-40, 34, 370, 84), S.NAVY, 16.0)
	logo.rule = S.YELLOW; logo.rule_h = 4.0
	var picture := TextureRect.new()
	picture.texture = LOGO
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.position = Vector2(26, 42); picture.size = Vector2(250, 68)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(picture)
	_slab(Rect2(316, 34, 250, 42), S.RED, 12.0)
	_label("LIVE" if on_location else "STUDIO", Rect2(340, 34, 220, 42), "xb", 24, S.WHITE, 2)
	if on_location:
		_slab(Rect2(316, 76, 250, 42), S.NAVY, 12.0)
		_label("MIXED ZONE", Rect2(340, 76, 220, 42), "xb", 22, S.WHITE, 2)
	# Ondertitel onderaan, op dezelfde manier als in de intro van een wedstrijd (broadcast_intro.gd).
	var factor := minf(1.0, size.x / 1280.0)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitles.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = 24.0 * factor
	panel.offset_right = -24.0 * factor
	panel.offset_bottom = -(65.0 * factor + reserve_px)
	panel.offset_top = panel.offset_bottom - 85.0 * factor
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.015, 0.035, 0.07, 0.92)
	style.content_margin_left = 20.0 * factor
	style.content_margin_right = 20.0 * factor
	style.content_margin_top = 12.0 * factor
	style.content_margin_bottom = 12.0 * factor
	panel.add_theme_stylebox_override("panel", style)
	var text := Label.new()
	text.text = caption_text
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size", roundi(24.0 * factor))
	text.add_theme_color_override("font_color", Color.WHITE)
	panel.add_child(text)

func _slab(r: Rect2, fill: Color, skew: float) -> Slab:
	var node := Slab.new()
	node.position = r.position; node.size = r.size
	node.fill = fill; node.skew = skew
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(node)
	return node

func _label(t: String, r: Rect2, kind: String, px: int, col: Color, tracking := 0) -> void:
	var label := Label.new()
	label.text = t
	label.position = r.position; label.size = r.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", S.font(kind, tracking))
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", col)
	canvas.add_child(label)
