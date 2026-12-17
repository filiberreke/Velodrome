extends Control
## Step countdown inspired by the existing derny training dial.
const Palette := preload("res://menu_theme.gd")
var current_w := 0
var next_w := 100
var seconds_left := 300.0
var phase := "WARMUP"
var block_duration := 60.0
var last_block := false
var instruction := ""
var connection_status := ""

func _ready() -> void:
	custom_minimum_size = Vector2(0, 212)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func update_step(watts: int, following: int, seconds: float, current_phase: String) -> void:
	current_w = watts
	next_w = following
	seconds_left = maxf(0.0, seconds)
	phase = current_phase
	queue_redraw()

func update_workout(watts: int, following: int, seconds: float, duration: float, final_block: bool, message: String, status: String) -> void:
	update_step(watts,following,seconds,"WORKOUT")
	block_duration = duration
	last_block = final_block
	instruction = message
	connection_status = status

func _draw() -> void:
	var font := get_theme_default_font()
	var center := Vector2(size.x * 0.5, 70)
	var radius := 61.0
	draw_arc(center, radius, 0.0, TAU, 96, Palette.LOGO_BLUE, 10.0, true)
	var total: float = 300.0 if phase in ["WARMUP","WARMUP20"] else (1200.0 if phase == "TWENTY" else 60.0)
	if phase == "WORKOUT": total = block_duration
	var progress := clampf(1.0 - seconds_left / total, 0.0, 1.0) if phase != "CONNECTING" else 0.0
	if progress > 0.001:
		draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * progress, 96, Palette.SKY, 10.0, true)
	var current_text := tr("ERG_DIAL_FREE") if phase in ["WARMUP","WARMUP20","TWENTY"] else ("%d W" % current_w if phase == "RAMP" else "ERG")
	if phase == "WORKOUT": current_text = "%d W" % current_w if current_w > 0 else tr("ERG_DIAL_FREE")
	draw_string(font, Vector2(center.x - 100, center.y + 10), current_text, HORIZONTAL_ALIGNMENT_CENTER, 200, 37, Palette.ICE)
	var caption := tr("ERG_DIAL_TWENTY") if phase == "TWENTY" else (String(TranslationServer.translate("WORKOUT_EDITOR_WARM_UP")) if phase in ["WARMUP","WARMUP20"] else (tr("ERG_DIAL_CONFIRMING") if phase == "CONNECTING" else tr("ERG_DIAL_TARGET")))
	draw_string(font, Vector2(center.x - 95, center.y + 35), caption, HORIZONTAL_ALIGNMENT_CENTER, 190, 17, Palette.SKY)
	var display_seconds := ceili(seconds_left)
	var upcoming := tr("ERG_DIAL_GUIDE") % [display_seconds / 60, display_seconds % 60, float(next_w)] if phase == "TWENTY" else tr("ERG_DIAL_NEXT_W") % [next_w, display_seconds / 60, display_seconds % 60]
	if phase == "WARMUP20": upcoming = tr("ERG_DIAL_FREE_TEST") % [display_seconds / 60, display_seconds % 60]
	if phase == "WORKOUT":
		upcoming = tr("ERG_DIAL_FINISH") % [display_seconds/60,display_seconds%60] if last_block else tr("ERG_DIAL_NEXT") % ["%d W" % next_w if next_w > 0 else tr("ERG_DIAL_FREE"),display_seconds/60,display_seconds%60]
		var message := connection_status if not connection_status.is_empty() else instruction
		draw_string(font,Vector2(12,size.y-40),message,HORIZONTAL_ALIGNMENT_CENTER,size.x-24,16,Palette.SKY)
	if phase == "CONNECTING": upcoming = String(TranslationServer.translate("FTP_RAMP_HUD_WAITING_FOR_ERG_CONFIRMATION"))
	draw_string(font, Vector2(12, size.y - 10), upcoming, HORIZONTAL_ALIGNMENT_CENTER, size.x - 24, 18, Palette.ICE)
