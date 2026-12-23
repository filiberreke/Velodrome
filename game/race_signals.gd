extends Control
## Screen-space race cues. Presentation never advances the race or its jury.
const MenuStyle := preload("res://menu_theme.gd")
const BELL_DURATION := 2.8
const LapCues := preload("res://race_lap_cues.gd")
var bell_active := false
var bell_audible := false
var free_view := Rect2()
var countdown_label: Label
var bell: TextureRect
var bell_audio: AudioStreamPlayer
var bell_age := BELL_DURATION
var last_lap_announced := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	countdown_label = Label.new()
	countdown_label.name = "ScreenCountdown"
	countdown_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	countdown_label.add_theme_font_override("font", MenuStyle.heading())
	countdown_label.add_theme_font_size_override("font_size", 310)
	countdown_label.add_theme_color_override("font_color", MenuStyle.PAPER)
	countdown_label.add_theme_color_override("font_outline_color", MenuStyle.INK)
	countdown_label.add_theme_constant_override("outline_size", 12)
	countdown_label.add_theme_color_override("font_shadow_color", MenuStyle.BLUE)
	countdown_label.add_theme_constant_override("shadow_offset_y", 10)
	add_child(countdown_label)
	bell = TextureRect.new()
	bell.name = "LastLapBell"
	bell.texture = preload("res://assets/branding/hud_last_lap_bell.png")
	bell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bell.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bell)
	bell_audio = AudioStreamPlayer.new()
	bell_audio.stream = preload("res://assets/audio/last_lap_bell.wav")
	add_child(bell_audio)
	bell_audio.finished.connect(func():
		if bell_active and bell_audible: bell_audio.play())
	resized.connect(_layout_bell)
	_layout_bell()
	clear()

func set_free_view(rect: Rect2) -> void:
	if free_view == rect: return
	free_view = rect
	_layout_bell()

func _layout_bell() -> void:
	if bell == null: return
	var area := free_view if free_view.size.x > 0.0 else Rect2(Vector2(24,24),size-Vector2(48,48))
	var old_edge := minf(430.0,minf(size.x*0.44,size.y*0.58))
	var edge := maxf(1.0,minf(old_edge*0.5,minf(area.size.x/1.65,area.size.y/1.4)))
	bell.size = Vector2.ONE*edge
	# Reserve the complete swing envelope, so the bell never swings into HUD cards.
	bell.position = area.position+Vector2(edge*0.32,edge*0.18)
	bell.pivot_offset = Vector2(edge*0.5,edge*0.17)

func stop_bell() -> void:
	bell_active = false
	bell_audible = false
	bell_age = BELL_DURATION
	if bell_audio != null: bell_audio.stop()
	if bell != null:
		bell.hide()
		bell.rotation = 0.0

func clear() -> void:
	last_lap_announced = false
	stop_bell()
	if bell_audio != null: bell_audio.stop()
	bell_age = BELL_DURATION
	if countdown_label != null:
		countdown_label.text = ""
		countdown_label.hide()
	if bell != null:
		bell.hide()
		bell.rotation = 0.0
		bell.modulate.a = 1.0

func set_countdown(value: String) -> void:
	countdown_label.text = value
	countdown_label.visible = not value.is_empty()
	var start_signal := value in ["START!", "GO!"]
	countdown_label.add_theme_font_size_override("font_size", 190 if start_signal else 310)
	countdown_label.add_theme_color_override("font_color", MenuStyle.GOLD if start_signal else MenuStyle.PAPER)

func update_last_lap(active: bool, remaining_m: float, length_m: float, finished: bool, lap_length: float = 250.0) -> void:
	update_bell(active and length_m > lap_length+0.001,remaining_m-lap_length,finished)

func update_bell(active: bool, distance_to_line: float, finished: bool) -> void:
	if finished or not active:
		stop_bell()
		return
	if distance_to_line <= 0.000001:
		last_lap_announced = true
		stop_bell()
	elif not last_lap_announced and LapCues.approaching(distance_to_line):
		ring_last_lap(true)

func ring_last_lap(audible: bool = false) -> void:
	if last_lap_announced: return
	last_lap_announced = true
	bell_active = true
	bell_audible = audible
	bell_age = 0.0
	bell.modulate.a = 1.0
	bell.show()
	if audible: bell_audio.play()

func _process(delta: float) -> void:
	if not bell_active: return
	bell_age += delta
	bell.rotation = deg_to_rad(17.0)*sin(bell_age*TAU/0.72)
	bell.visible = countdown_label.text.is_empty()
