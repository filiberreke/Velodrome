extends Control
## Resolution-independent chart. Saved tiles use their actual workout blocks.
const Style := preload("res://menu_theme.gd")
const Intensity := preload("res://workout_intensity.gd")
var workout_blocks: Array = []
var symbol: Texture2D ## For tiles that are not a workout.
var right_inset := 0.0 ## Room for a button in the corner.
func _ready() -> void:
	resized.connect(queue_redraw)
func set_workout(blocks: Array) -> void:
	workout_blocks = blocks.duplicate(true)
	queue_redraw()
static func chart_sections(blocks: Array) -> Array[Dictionary]:
	var sections: Array[Dictionary] = []
	for block in blocks:
		if block.kind == "IntervalsT":
			for i in range(int(block.repeat)):
				sections.append({"seconds":float(block.on_duration),"low":float(block.on_power),"high":float(block.on_power),"kind":"SteadyState"})
				sections.append({"seconds":float(block.off_duration),"low":float(block.off_power),"high":float(block.off_power),"kind":"Recovery"})
		else:
			var low := float(block.get("power_low",0))
			var high := float(block.get("power_high",low)) if block.kind in ["Warmup","Cooldown","Ramp"] else low
			sections.append({"seconds":float(block.duration),"low":low,"high":high,"kind":str(block.kind)})
	return sections
func _draw() -> void:
	var area := Rect2(Vector2(0, size.y * .08), Vector2(size.x - right_inset, size.y * .84))
	draw_style_box(Style.panel(Style.PALE, Style.LINE, 0, 12), area)
	if symbol != null:
		var side := area.size.y * .8
		draw_texture_rect(symbol, Rect2(area.get_center() - Vector2.ONE * side * .5, Vector2.ONE * side), false)
		return
	var padding := Vector2(18,minf(18,area.size.y*.15))
	var origin := area.position + padding
	var width := maxf(1,area.size.x - padding.x*2)
	var height := maxf(1,area.size.y - padding.y*2)
	for level in [.25, .5, .75]:
		var y: float = origin.y + height * float(level)
		draw_line(Vector2(origin.x, y), Vector2(origin.x + width, y), Style.LINE, 1, true)
	var blocks := workout_blocks
	if blocks.is_empty():
		blocks = [{"kind":"Warmup","duration":180,"power_low":.25,"power_high":.55},{"kind":"SteadyState","duration":180,"power_low":.65}]
		for i in range(3): blocks.append({"kind":"IntervalsT","repeat":1,"on_duration":70,"off_duration":40,"on_power":.95,"off_power":.35})
		blocks.append({"kind":"Cooldown","duration":230,"power_low":.55,"power_high":.2})
	# A self-paced test has a duration, but no prescribed power profile.
	if blocks.size() == 1 and blocks[0].kind == "FreeRide":
		var font := get_theme_default_font()
		var label := tr("WORKOUT_MINUTES_FREE") % roundi(float(blocks[0].duration)/60.0)
		var font_size := 18 if size.x >= 400 else 14
		var y := origin.y + height * .5
		draw_style_box(Style.panel(Style.PAPER,Color.TRANSPARENT,0,6),Rect2(origin.x,y-30,width,54))
		draw_string(font,Vector2(origin.x+(width-font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x)/2,y),label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Style.INK)
		var hint := String(TranslationServer.translate("WORKOUT_NO_ERG_TARGET"))
		draw_string(font,Vector2(origin.x+(width-font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)/2,y+19),hint,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Style.MUTED)
		return
	var sections := chart_sections(blocks)
	var total := 0.0
	var peak := 1.25
	for section in sections:
		total += section.seconds
		peak = maxf(peak,maxf(section.low,section.high))
	if total <= 0: return
	var base := origin.y + height
	var x := origin.x
	for section in sections:
		var span: float = width * section.seconds/total
		var free: bool = section.kind == "FreeRide"
		Intensity.draw_step(self, Rect2(x, origin.y, span, height), .06 * peak if free else section.low, .06 * peak if free else section.high, peak, free)
		x += span
	draw_line(Vector2(origin.x, base), Vector2(origin.x + width, base), Style.MUTED, 1, true)
