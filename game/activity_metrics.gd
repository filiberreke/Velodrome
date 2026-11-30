extends RefCounted

const FIELDS := ["game_speed_kmh", "power_w", "heart_rate_bpm", "cadence_rpm"]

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
