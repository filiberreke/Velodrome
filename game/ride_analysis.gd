extends RefCounted

const Metrics := preload("res://activity_metrics.gd")
const Library := preload("res://workout_library.gd")
const VERSION := 5 # 5: short holes in the power are filled in, also in older rides.
const WINDOWS := [1, 3, 5, 10, 15, 20, 30, 45, 60, 90, 120, 150, 180, 240, 300, 480, 600, 900, 1200, 1800, 2700, 3600, 5400, 7200]
const POWER_BANDS := [0.55, 0.75, 0.90, 1.05, 1.20, 1.50]
const HR_BANDS := [0.60, 0.70, 0.80, 0.90]
const MIN_COVERAGE := 0.90
const EFFICIENCY := 0.24

static func number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0

static func value(sample: Dictionary, field: String) -> Variant:
	var reading: Variant = sample.get(field)
	if not number(reading): return null
	if field == "heart_rate_bpm" and float(reading) == 0.0: return null
	if field == "power_w" and sample.get("power_held", false): return null
	return float(reading)

static func references(entry: Dictionary) -> Dictionary:
	if entry.has("analysis_references"): return entry.analysis_references.duplicate()
	var saved := {}
	var ftp: Variant = entry.get("ftp_reference_w")
	if number(ftp) and float(ftp) >= 20 and float(ftp) <= 1000:
		saved.ftp_w = float(ftp)
	return saved

static func measured_power(entry: Dictionary) -> bool:
	return preload("res://ride_input.gd").trainer(entry)

static func power_comparison_percent(watts: Variant, previous_best: Variant) -> float:
	if not number(watts) or not number(previous_best) or float(previous_best) <= 0.0: return -1.0
	return float(watts) / float(previous_best) * 100.0

static func calculate(entry: Dictionary, samples: Array) -> Dictionary:
	samples = Metrics.filled(samples)
	var out := Metrics.summary(samples)
	var refs := references(entry)
	var ftp := float(refs.get("ftp_w", 0))
	var hr_max := float(refs.get("hr_max_bpm", 0))
	var weight := float(refs.get("weight_kg", 0))
	var duration := float(out.get("duration_s", 0))
	var saved_duration: Variant = entry.get("duration_s")
	if number(saved_duration): duration = maxf(duration, float(saved_duration))
	var power := _signal(samples, "power_w", ftp, POWER_BANDS)
	var heart := _signal(samples, "heart_rate_bpm", hr_max, HR_BANDS)
	var power_time: float = power.covered
	var hr_time: float = heart.covered
	var reliable := measured_power(entry)
	var power_ok := reliable and power_time >= maxf(5.0, duration * MIN_COVERAGE)
	var hr_ok: bool = not entry.get("demo", false) and hr_time >= maxf(30.0, duration * MIN_COVERAGE)
	out["power_covered"] = power_time
	out["hr_covered"] = hr_time
	if reliable and ftp > 0 and power_time > 0: out["power_zones"] = power.zones
	if hr_max > 0 and hr_time > 0: out["hr_zones"] = heart.zones
	var power_score := -1.0
	var hr_score := -1.0
	if power_ok:
		var average: float = power.energy / power_time
		out["work_kj"] = power.energy / 1000.0
		out["kcal"] = out.work_kj / (4.184 * EFFICIENCY)
		if weight > 0: out["watts_kg"] = average / weight
		if power.windows > 0:
			out["np"] = pow(power.fourth / power.windows, 0.25)
			if average > 0: out["vi"] = out.np / average
			if ftp > 0:
				out["if"] = out.np / ftp
				out["tss"] = 100.0 * power_time / 3600.0 * pow(out["if"], 2)
		if ftp > 0:
			power_score = float(out.get("if", average / ftp))
			if duration <= 120.0:
				# Elevate genuine short efforts without letting a single spike set the score.
				var sprint := Metrics.best_average_power(samples, [5])
				power_score = maxf(power_score, float(sprint.get("5", 0)) / (1.45 * ftp))
	if hr_ok and hr_max > 0:
		# Map 50% to 95% of HRmax onto the ERG effort scale.
		var average_pct: float = heart.energy / hr_time / hr_max
		var hard_fraction: float = (heart.zones[3] + heart.zones[4]) / hr_time
		hr_score = clampf((average_pct - 0.50) / 0.45, 0.0, 1.10) + 0.10 * hard_fraction
	if power_score >= 0 or hr_score >= 0:
		var score := maxf(power_score, hr_score)
		if power_score >= 0 and hr_score >= 0:
			score = 0.70 * power_score + 0.30 * hr_score if duration > 60.0 else power_score
		out["intensity"] = Library.intensity_level(score)
	return out

static func _signal(samples: Array, field: String, reference: float, bands: Array) -> Dictionary:
	var zones: Array[float] = []
	zones.resize(bands.size() + 1)
	zones.fill(0.0)
	var energy := 0.0
	var covered := 0.0
	var fourth := 0.0
	var windows := 0
	var times := PackedFloat64Array()
	var integrals := PackedFloat64Array()
	var edge := 0
	var next_second := 0.0
	for i in range(1, samples.size()):
		var first: Dictionary = samples[i - 1]
		var second: Dictionary = samples[i]
		var start := Metrics._sample_seconds(first)
		var end := Metrics._sample_seconds(second)
		var dt := end - start
		if dt == 0.0: continue
		var reading: Variant = value(first, field)
		if start < 0 or dt < 0 or dt > Metrics.POWER_MAX_GAP_S + Metrics.TIME_EPSILON or reading == null or value(second, field) == null:
			times.clear()
			integrals.clear()
			edge = 0
			continue
		var joules := float(reading) * dt
		energy += joules
		covered += dt
		if reference > 0:
			var zone := 0
			while zone < bands.size() and float(reading) / reference >= bands[zone]: zone += 1
			zones[zone] += dt
		if field != "power_w": continue
		if times.is_empty():
			times.append(start)
			integrals.append(0.0)
			next_second = start + 30.0
		times.append(end)
		integrals.append(integrals[-1] + joules)
		while next_second <= end + Metrics.TIME_EPSILON:
			var from := next_second - 30.0
			while edge + 1 < times.size() - 1 and times[edge + 1] < from: edge += 1
			var work := Metrics._energy_at(times, integrals, times.size() - 2, minf(next_second, end)) - Metrics._energy_at(times, integrals, edge, from)
			fourth += pow(maxf(0.0, work / 30.0), 4)
			windows += 1
			next_second += 1.0
	return {"energy":energy, "covered":covered, "zones":zones, "fourth":fourth, "windows":windows}

static func laps(entry: Dictionary, samples: Array) -> Array:
	samples = Metrics.filled(samples)
	var official: Array = entry.get("lap_times_s", [])
	var recorded: Array = entry.get("laps", [])
	var result := []
	var length := float(entry.get("lap_length_m", 0))
	if not official.is_empty():
		var elapsed := float(entry.get("lap_timer_offset_s", 0))
		for duration in official:
			if not number(duration) or float(duration) <= 0: break
			result.append(_lap(samples, elapsed, elapsed + float(duration), length))
			elapsed += float(duration)
		return result
	var splits: Array = entry.get("result", {}).get("splits", [])
	if entry.get("kind") == "race" and splits.size() >= 2:
		var before := 0.0
		for i in range(1, splits.size(), 2):
			var crossing: Variant = splits[i]
			if not number(crossing) or float(crossing) <= before: break
			# Old races may include an untimed run-up in their sensor timeline.
			var row := {"seconds":float(crossing) - before}
			if length > 0: row.game_speed_kmh = 3.6 * length / float(row.seconds)
			result.append(row)
			before = float(crossing)
		if not result.is_empty(): return result
	if not recorded.is_empty():
		for lap in recorded:
			if lap is Dictionary:
				var seconds: Variant = lap.get("seconds")
				if number(seconds) and float(seconds) > 0:
					var end: Variant = lap.get("elapsed_s")
					var row: Dictionary = _lap(samples, float(end) - float(seconds), float(end), float(lap.length_m) if number(lap.get("length_m")) else length) if number(end) else {"seconds":seconds}
					for mark in ["tour", "leg"]:
						if lap.has(mark): row[mark] = lap[mark]
					result.append(row)
		if not result.is_empty(): return result
	# Race distance can include a rolling approach. Use official splits for races.
	if length <= 0 or entry.get("kind") == "race" or samples.size() < 2: return result
	var origin: Variant = samples[0].get("distance_m")
	if not number(origin) or not number(samples[0].get("time_s")): return result
	var next_crossing := float(origin) + length
	var start := float(samples[0].time_s)
	for i in range(1, samples.size()):
		var a: Dictionary = samples[i - 1]
		var b: Dictionary = samples[i]
		var from: Variant = a.get("distance_m")
		var to: Variant = b.get("distance_m")
		var dt := Metrics._sample_seconds(b) - Metrics._sample_seconds(a)
		if not number(from) or not number(to) or dt <= 0 or dt > Metrics.POWER_MAX_GAP_S or float(to) < float(from) or float(from) >= next_crossing or float(to) - float(from) > length: break
		if float(to) < next_crossing: continue
		var end := float(a.time_s) + dt * (next_crossing - float(from)) / (float(to) - float(from))
		if end > start: result.append(_lap(samples, start, end, length))
		start = end
		next_crossing += length
	return result

static func _lap(samples: Array, start: float, end: float, length: float) -> Dictionary:
	var row := {"seconds":end - start, "start_s":start, "end_s":end}
	if length > 0: row.game_speed_kmh = 3.6 * length / float(row.seconds)
	row.merge(segment(samples, start, end))
	return row

static func segment(samples: Array, start: float, end: float) -> Dictionary:
	var totals := {}
	var covered := {}
	var left := 0
	var right := samples.size()
	while left < right:
		var middle := (left + right) >> 1
		if Metrics._sample_seconds(samples[middle]) < start: left = middle + 1
		else: right = middle
	for i in range(maxi(0, left - 1), samples.size() - 1):
		var a: Dictionary = samples[i]
		var b: Dictionary = samples[i + 1]
		var from := Metrics._sample_seconds(a)
		var to := Metrics._sample_seconds(b)
		if from >= end: break
		var dt := minf(to, end) - maxf(from, start)
		if from < 0 or dt <= 0 or to - from > Metrics.POWER_MAX_GAP_S: continue
		for field in Metrics.FIELDS:
			var reading: Variant = value(a, field)
			if reading == null or value(b, field) == null: continue
			totals[field] = totals.get(field, 0.0) + float(reading) * dt
			covered[field] = covered.get(field, 0.0) + dt
	var averages := {}
	for field in totals:
		if covered[field] >= (end - start) * MIN_COVERAGE:
			averages[field] = totals[field] / covered[field]
	return averages
