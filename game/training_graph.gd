extends Control
const Meter := preload("res://power_meter.gd")
const Style := preload("res://menu_theme.gd")
const Intensity := preload("res://workout_intensity.gd")
## Full-session trends; separate labelled scales, gaps for missing sensors.
const SERIES := [["game_speed_kmh", "PERFORMANCE_SPEED", "COMMON_SPEED_UNIT", 40.0, Style.BLUE], ["power_w", "PERFORMANCE_POWER", "W", 200.0, Color("986b29")], ["heart_rate_bpm", "PERFORMANCE_HEART_RATE", "bpm", 160.0, Color("b03f52")], ["cadence_rpm", "PERFORMANCE_CADENCE", "rpm", 100.0, Color("2b8063")], ["derny_speed_kmh", "DERNY_MOTOR_SPEED", "COMMON_SPEED_UNIT", 40.0, Color("e08a00")]]
const MOTOR := 4 ## Only in derny trainings, on the scale of your own speed.
const MAX_GAP_S := 10.0
const MAX_BUCKETS := 800
var samples: Array = []
var marks := PackedFloat64Array() ## Steps of the derny or laps, in seconds.
## Every sample is added once to a time bucket. When there are too many, neighbours merge, so a
## long ride costs no more to draw than a short one.
var bucket_s := 1.0
var taken := 0
var sums := []
var weights := []
var highest := PackedFloat64Array()
var shown_buckets := -1
var ftp := 0.0 ## Colours the power by your own zones, as for an ERG workout.
var averages := false ## After the ride the averages say more than the last reading.

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = 190
	resized.connect(queue_redraw)

## A finished ride: its own zones, and averages above the lines.
func show_ride(activity: Dictionary) -> void:
	ftp = float(activity.get("analysis_references", {}).get("ftp_w", 0))
	averages = true
	set_samples(activity.get("samples", []))

func set_marks(times: Array) -> void: marks = PackedFloat64Array(times)

func set_samples(values: Array) -> void:
	if not is_same(values, samples) or values.size() < taken: _clear_buckets()
	samples = values
	while taken < samples.size():
		_take(taken)
		taken += 1
	# Once a bucket is narrower than a sample, a redraw per bucket shows everything.
	if bucket_s <= 1.0 or sums[0].size() != shown_buckets: queue_redraw()

static func valid(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0

func _clear_buckets() -> void:
	bucket_s = 1.0
	taken = 0
	shown_buckets = -1
	sums = SERIES.map(func(_series): return PackedFloat64Array())
	weights = SERIES.map(func(_series): return PackedFloat64Array())
	highest = PackedFloat64Array(SERIES.map(func(_series): return -1.0))

## The previous reading lasts until this one.
func _take(index: int) -> void:
	for i in range(SERIES.size()):
		var value: Variant = samples[index].get(SERIES[i][0])
		if valid(value): highest[i] = maxf(highest[i], float(value))
	if index == 0: return
	var start := float(samples[index-1].time_s)
	var end := float(samples[index].time_s)
	while end > bucket_s*MAX_BUCKETS: _merge_buckets()
	var count := ceili(end/bucket_s)
	for i in range(SERIES.size()):
		if sums[i].size() < count:
			sums[i].resize(count)
			weights[i].resize(count)
	if end <= start or end-start > MAX_GAP_S: return
	for i in range(SERIES.size()):
		var value: Variant = samples[index-1].get(SERIES[i][0])
		if not valid(value): continue
		for bucket in range(floori(start/bucket_s), count):
			var part := minf(end, (bucket+1)*bucket_s)-maxf(start, bucket*bucket_s)
			if part <= 0: continue
			sums[i][bucket] += float(value)*part
			weights[i][bucket] += part

func _merge_buckets() -> void:
	bucket_s *= 2.0
	for list in [sums, weights]:
		for i in range(list.size()):
			var before: PackedFloat64Array = list[i]
			var after := PackedFloat64Array()
			after.resize((before.size()+1)/2)
			for bucket in range(before.size()): after[bucket/2] += before[bucket]
			list[i] = after

func _average(index: int) -> Variant:
	var total := 0.0
	var seconds := 0.0
	for bucket in range(sums[index].size()):
		total += sums[index][bucket]
		seconds += weights[index][bucket]
	return total/seconds if seconds > 0 else null

func _maximum(index: int) -> float:
	var top := highest[index]
	if index in [0, MOTOR]: top = maxf(highest[0], highest[MOTOR])
	return maxf(SERIES[index][3], ceil(top/20)*20)

func _draw() -> void:
	draw_style_box(Style.panel(Style.PAPER, Style.LINE, 0, 12), Rect2(Vector2.ZERO, size))
	if sums.is_empty(): _clear_buckets()
	shown_buckets = sums[0].size()
	var font := get_theme_default_font()
	var shown := [1, 0, 2, 3]
	if highest[MOTOR] > 0: shown.append(MOTOR)
	var columns := 2 if size.x < 1100 else shown.size()
	var top := 16.0+20.0*ceili(float(shown.size())/columns)
	var area := Rect2(16, top, maxf(1, size.x-32), maxf(1, size.y-top-24))
	for fraction in [.25, .5, .75]:
		var y: float = area.end.y-float(fraction)*area.size.y
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Style.LINE)
	var duration := maxf(1.0, float(samples[-1].time_s)) if not samples.is_empty() else 1.0
	for index in shown:
		var series: Array = SERIES[index]
		var maximum := _maximum(index)
		var latest: Variant = _average(index) if averages else samples[-1].get(series[0]) if not samples.is_empty() else null
		var label := tr("PERFORMANCE_GRAPH_AVERAGE" if averages else "PERFORMANCE_GRAPH_SCALE") % [tr(series[1]), "%.0f" % float(latest) if valid(latest) else "—", tr(series[2]), maximum]
		draw_string(font, Vector2(16+(index%columns)*(size.x-32)/columns, 24+(index/columns)*20), label, HORIZONTAL_ALIGNMENT_LEFT, (size.x-32)/columns-8, 15, series[4])
		if index == 1: _draw_power(area, duration, maximum)
		else: _draw_line(area, duration, maximum, index)
		if index == 1: _draw_marks(area, duration)
	for tick in range(5):
		var seconds := int(duration*tick/4)
		var x := clampf(area.position.x+area.size.x*tick/4.0-18, 16, size.x-58)
		draw_string(font, Vector2(x, size.y-9), "%d:%02d" % [seconds/60, seconds%60], HORIZONTAL_ALIGNMENT_LEFT, 60, 13, Style.MUTED)

func _draw_power(area: Rect2, duration: float, maximum: float) -> void:
	for bucket in range(sums[1].size()):
		if weights[1][bucket] <= 0: continue
		var watts: float = sums[1][bucket]/weights[1][bucket]
		var x := area.position.x+bucket*bucket_s/duration*area.size.x
		var right := area.position.x+minf(duration, (bucket+1)*bucket_s)/duration*area.size.x
		var height := watts/maximum*area.size.y
		draw_rect(Rect2(x, area.end.y-height, right-x, height), _power_color(watts))

func _power_color(watts: float) -> Color:
	if ftp > 0: return Color(Intensity.zone_color(watts/ftp), .45) # Light enough for the lines on top.
	return Meter.zone_color(watts) if watts > 100.0 else Color("b9c6d3") # White is invisible on this paper.

func _draw_line(area: Rect2, duration: float, maximum: float, index: int) -> void:
	var points := PackedVector2Array()
	for bucket in range(sums[index].size()+1):
		if bucket == sums[index].size() or weights[index][bucket] <= 0:
			if points.size() > 1: draw_polyline(points, SERIES[index][4], 2, true)
			points.clear()
			continue
		var x := minf(duration, (bucket+.5)*bucket_s)/duration
		points.append(Vector2(area.position.x+x*area.size.x, area.end.y-sums[index][bucket]/weights[index][bucket]/maximum*area.size.y))

## Laps of a long ride stand too close together to show them all.
func _draw_marks(area: Rect2, duration: float) -> void:
	var stride := 1
	while marks.size()/float(stride) > area.size.x/14.0: stride += 1 if stride < 2 else 2 if stride < 4 else stride
	for i in range(stride-1, marks.size(), stride):
		var x := area.position.x+marks[i]/duration*area.size.x
		if marks[i] > 0 and x < area.end.x: draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), Color(Style.INK, .28), 1)
