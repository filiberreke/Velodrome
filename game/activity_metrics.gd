extends RefCounted

const FIELDS := ["game_speed_kmh", "power_w", "heart_rate_bpm", "cadence_rpm"]
const POWER_WINDOWS := [5, 30, 60, 120, 480, 1200]
const POWER_MAX_GAP_S := 2.0
const TIME_EPSILON := 0.000001

static func trainer_distance_delta(previous: Dictionary, seconds: float) -> float:
	if seconds <= 0 or seconds > preload("res://trainer_signal.gd").HOLD_SECONDS: return 0.0
	return float(previous.game_speed_kmh) * seconds / 3.6

## Native FTP/ERG recordings saved speed and timestamps even when distance was overcounted.
static func restore_trainer_distances(rows: Array) -> bool:
	if rows.size() < 2: return false
	for row in rows:
		if not row is Dictionary or not row.has("power_virtual"): return false
		for field in ["time_s", "game_speed_kmh"]:
			var v: Variant = row.get(field)
			if not (v is float or v is int) or not is_finite(v) or v < 0: return false
	var distance := 0.0
	rows[0].distance_m = distance
	for i in range(1, rows.size()):
		distance += trainer_distance_delta(rows[i-1], float(rows[i].time_s) - float(rows[i-1].time_s))
		rows[i].distance_m = distance
	return true

static func summary(samples: Array) -> Dictionary:
	var result := {}
	if samples.is_empty(): return result
	var first: Dictionary = samples[0]
	var last: Dictionary = samples[-1]
	if last.has("time_s") and first.has("time_s"):
		result.duration_s = maxf(0, float(last.time_s) - float(first.time_s))
	if last.has("distance_m") and first.has("distance_m"):
		result.distance_m = maxf(0, float(last.distance_m) - float(first.distance_m))
	for field in FIELDS:
		var total := 0.0
		var covered := 0.0
		var peak := -1.0
		for i in range(samples.size()):
			var value: Variant = samples[i].get(field)
			if not (value is int or value is float) or not is_finite(float(value)) or float(value) < 0: continue
			if field == "heart_rate_bpm" and float(value) == 0: continue
			peak = maxf(peak, float(value))
			if i + 1 == samples.size(): continue
			var dt := float(samples[i + 1].get("time_s", 0)) - float(samples[i].get("time_s", 0))
			if dt <= 0 or dt > 10: continue
			total += float(value) * dt
			covered += dt
		if peak >= 0: result["max_" + field] = peak
		if covered > 0: result["avg_" + field] = total / covered
	return result

## Integrate the last observed power up to the next reading. Start a new run
## at missing or held readings instead of counting a gap as measured effort.
static func best_average_power(samples: Array, windows: Array = POWER_WINDOWS) -> Dictionary:
	var best := {}
	var times := PackedFloat64Array()
	var energy := PackedFloat64Array()
	for i in range(1, samples.size()):
		var before: Dictionary = samples[i - 1]
		var after: Dictionary = samples[i]
		var start := _sample_seconds(before)
		var end := _sample_seconds(after)
		if end == start: continue
		if not _valid_power(before) or not _valid_power(after) or start < 0 or end < start or end - start > POWER_MAX_GAP_S + TIME_EPSILON:
			_measure_power_run(times, energy, best, windows)
			times.clear()
			energy.clear()
			continue
		if times.is_empty():
			times.append(start)
			energy.append(0.0)
		times.append(end)
		energy.append(energy[-1] + float(before.power_w) * (end - start))
	_measure_power_run(times, energy, best, windows)
	return best

static func _valid_power(sample: Dictionary) -> bool:
	var value: Variant = sample.get("power_w")
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0 and not sample.get("power_held", false)

static func _sample_seconds(sample: Dictionary) -> float:
	var value: Variant = sample.get("time_s")
	return float(value) if (value is int or value is float) and is_finite(float(value)) else -1.0

static func _measure_power_run(times: PackedFloat64Array, energy: PackedFloat64Array, best: Dictionary, windows: Array) -> void:
	if times.size() < 2: return
	for window in windows:
		if times[-1] - times[0] + TIME_EPSILON < window: break
		var highest := 0.0
		var left := 0
		var right := 0
		# A maximum occurs when either edge of a window meets a sample time.
		# Both interpolated edges move forward, so each pass is linear.
		for i in range(times.size()):
			var start: float = times[i] - window
			if start >= times[0] - TIME_EPSILON:
				while left + 1 < i and times[left + 1] < start: left += 1
				var from := _energy_at(times, energy, left, maxf(start, times[0]))
				highest = maxf(highest, energy[i] - from)
			var end: float = times[i] + window
			if end <= times[-1] + TIME_EPSILON:
				while right + 1 < times.size() - 1 and times[right + 1] < end: right += 1
				var until := _energy_at(times, energy, right, minf(end, times[-1]))
				highest = maxf(highest, until - energy[i])
		var key := str(window)
		best[key] = maxf(best.get(key, 0.0), highest / float(window))

static func _energy_at(times: PackedFloat64Array, energy: PackedFloat64Array, index: int, time: float) -> float:
	var fraction := (time - times[index]) / (times[index + 1] - times[index])
	return lerpf(energy[index], energy[index + 1], fraction)

## Read the record messages produced by our FIT writer. Keep unrecognised fields out of the UI.
static func fit_samples(filename: String) -> Array:
	if filename.is_empty() or not FileAccess.file_exists(filename): return []
	var bytes := FileAccess.get_file_as_bytes(filename)
	if bytes.size() < 16 or bytes.slice(8, 12).get_string_from_ascii() != ".FIT": return []
	var cursor := int(bytes[0])
	var end := cursor + bytes.decode_u32(4)
	if cursor < 12 or end > bytes.size() - 2: return []
	var definitions := {}
	var samples := []
	var start := -1
	while cursor < end:
		var header := int(bytes[cursor])
		cursor += 1
		var local := header & 15
		if header & 0x80 or header & 0x20: return []
		if header & 0x40:
			if cursor + 5 > end or bytes[cursor + 1] != 0: return []
			var number := bytes.decode_u16(cursor + 2)
			var count := int(bytes[cursor + 4])
			cursor += 5
			if cursor + count * 3 > end: return []
			var fields := []
			for i in range(count):
				fields.append([bytes[cursor], bytes[cursor + 1]])
				cursor += 3
			definitions[local] = [number, fields]
			continue
		if not definitions.has(local): return []
		var definition: Array = definitions[local]
		var record := {}
		for field in definition[1]:
			var length: int = field[1]
			if cursor + length > end: return []
			if definition[0] == 20:
				match int(field[0]):
					253:
						if length == 4:
							var stamp := bytes.decode_u32(cursor)
							if start < 0: start = stamp
							record.time_s = stamp - start
					5:
						if length == 4 and bytes.decode_u32(cursor) != 0xffffffff: record.distance_m = bytes.decode_u32(cursor) / 100.0
					6:
						if length == 2 and bytes.decode_u16(cursor) != 65535: record.game_speed_kmh = bytes.decode_u16(cursor) * 0.0036
					7:
						if length == 2 and bytes.decode_u16(cursor) != 65535: record.power_w = bytes.decode_u16(cursor)
					3:
						if length == 1 and bytes[cursor] not in [0, 255]: record.heart_rate_bpm = bytes[cursor]
					4:
						if length == 1 and bytes[cursor] != 255: record.cadence_rpm = bytes[cursor]
			cursor += length
		if record.has("time_s"): samples.append(record)
	return samples
