extends RefCounted
# FIT activity writer, no third-party dependencies. All numeric values little-endian.
# GPS is a clearly fictional 250 m track near 53N, 30W, not an actual location.
const FIT_EPOCH_UNIX: int = 631065600
const CRC_TABLE := [0x0, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401, 0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400]
const TRACK_LENGTH := 250.0
const TRACK_RADIUS := 18.0
const STRAIGHT_LENGTH := (TRACK_LENGTH - 2.0 * PI * TRACK_RADIUS) / 2.0
const CENTER_LAT := 53.0
const CENTER_LON := -30.0
const DEGREES_PER_METER_LAT := 1.0 / 111320.0
const DEGREES_PER_METER_LON := 1.0 / (111320.0 * 0.60181502315)
const SEMICIRCLE_M := PI * TRACK_RADIUS

static func _field(value: int, count: int) -> PackedByteArray:
    var b := PackedByteArray()
    for i in range(count):
        b.append((value >> (i * 8)) & 0xff)
    return b

static func _crc(buffer: PackedByteArray) -> int:
    var crc := 0
    for byte in buffer:
        var tmp: int = CRC_TABLE[crc & 0xf]
        crc = ((crc >> 4) & 0xfff) ^ tmp ^ CRC_TABLE[byte & 0xf]
        tmp = CRC_TABLE[crc & 0xf]
        crc = ((crc >> 4) & 0xfff) ^ tmp ^ CRC_TABLE[(byte >> 4) & 0xf]
    return crc & 0xffff

# tuples: [field_number, byte_length, FIT_base_type]
static func _definition(local: int, global_message: int, fields: Array) -> PackedByteArray:
    var result := PackedByteArray([0x40 | local, 0x00, 0x00])
    result.append_array(_field(global_message, 2))
    result.append(fields.size())
    for f in fields:
        result.append(int(f[0]))
        result.append(int(f[1]))
        result.append(int(f[2]))
    return result

static func _message(local: int, fields: Array, values: Array) -> PackedByteArray:
    var result := PackedByteArray([local])
    for i in range(fields.size()):
        result.append_array(_field(int(values[i]), int(fields[i][1])))
    return result

# Distance along oval: long top straight, right-hand semicircle, bottom, left semicircle.
static func _point_at(distance_m: float) -> Vector2:
    var t: float = fposmod(distance_m, TRACK_LENGTH)
    var half: float = STRAIGHT_LENGTH * 0.5
    if t < STRAIGHT_LENGTH:
        return Vector2(-half + t, TRACK_RADIUS)
    t -= STRAIGHT_LENGTH
    if t < SEMICIRCLE_M:
        var a: float = PI * 0.5 - t / TRACK_RADIUS
        return Vector2(half + TRACK_RADIUS * cos(a), TRACK_RADIUS * sin(a))
    t -= SEMICIRCLE_M
    if t < STRAIGHT_LENGTH:
        return Vector2(half - t, -TRACK_RADIUS)
    t -= STRAIGHT_LENGTH
    var a: float = -PI * 0.5 - t / TRACK_RADIUS
    return Vector2(-half + TRACK_RADIUS * cos(a), TRACK_RADIUS * sin(a))

static func _semicircles_position(distance_m: float) -> Array[int]:
    var point := _point_at(distance_m)
    var lat: float = CENTER_LAT + point.y * DEGREES_PER_METER_LAT
    var lon: float = CENTER_LON + point.x * DEGREES_PER_METER_LON
    return [roundi(lat / 180.0 * 2147483648.0), roundi(lon / 180.0 * 2147483648.0)]

# FIT uint8 uses 255 for unavailable data; never fabricate zero heart rate.
static func heart_rate_value(value: Variant) -> int:
    if not (value is int or value is float):
        return 255
    var number := float(value)
    if not is_finite(number) or number < 1.0 or number > 254.0 or floor(number) != number:
        return 255
    return int(number)

static func build(samples: Array[Dictionary], start_unix: int, with_gps: bool, location: Dictionary = {}, laps: Array = []) -> PackedByteArray:
    if samples.size() < 2:
        return PackedByteArray()
    # Strava and others see the same ride as the game: without the holes of a hesitating sensor.
    samples = Array(preload("res://activity_metrics.gd").filled(samples), TYPE_DICTIONARY, "", null)
    var fields_file := [[0, 1, 0x00], [1, 2, 0x84], [2, 2, 0x84], [4, 4, 0x86]]
    var fields_record := [[253, 4, 0x86], [5, 4, 0x86], [6, 2, 0x84], [7, 2, 0x84], [4, 1, 0x02], [3, 1, 0x02]]
    if with_gps:
        fields_record.append_array([[0, 4, 0x85], [1, 4, 0x85]])
    var fields_lap := [[254, 2, 0x84], [253, 4, 0x86], [2, 4, 0x86], [7, 4, 0x86], [8, 4, 0x86], [9, 4, 0x86], [25, 1, 0x00], [26, 1, 0x00]]
    var fields_session := [[253, 4, 0x86], [2, 4, 0x86], [7, 4, 0x86], [8, 4, 0x86], [9, 4, 0x86], [5, 1, 0x00], [6, 1, 0x00], [25, 2, 0x84], [26, 2, 0x84]]
    var fields_activity := [[253, 4, 0x86], [0, 4, 0x86], [1, 2, 0x84], [2, 1, 0x00], [3, 1, 0x00], [4, 1, 0x00]]
    var body := PackedByteArray()
    var first_t: float = float(samples[0]["time_s"])
    var first_d: float = float(samples[0]["distance_m"])
    var elapsed: float = maxf(0.0, float(samples[-1]["time_s"]) - first_t)
    var metres: float = maxf(0.0, float(samples[-1]["distance_m"]) - first_d)
    var start_fit: int = maxi(0, start_unix - FIT_EPOCH_UNIX)
    var end_fit: int = start_fit + roundi(elapsed)
    body.append_array(_definition(0, 0, fields_file))
    body.append_array(_message(0, fields_file, [4, 255, 0, start_fit])) # activity file, development manufacturer
    body.append_array(_definition(1, 20, fields_record))
    var prior_timestamp: int = -1
    for s in samples:
        var seconds: float = maxf(0.0, float(s["time_s"]) - first_t)
        var ts: int = start_fit + roundi(seconds)
        if ts == prior_timestamp:
            continue # FIT timestamps use whole seconds; emit at most one per second
        prior_timestamp = ts
        var distance: float = maxf(0.0, float(s["distance_m"]) - first_d)
        var speed: float = float(s.get("game_speed_kmh", -1)) / 3.6
        var speed_mm_s := clampi(roundi(speed * 1000.0), 0, 65534) if speed >= 0 else 65535
        var watts: float = float(s.get("power_w", -1))
        var power := clampi(roundi(watts), 0, 65534) if watts >= 0 else 65535
        var rpm: float = float(s.get("cadence_rpm", -1))
        var cadence_value: int = clampi(roundi(rpm), 0, 254) if rpm >= 0.0 else 255
        var values: Array = [ts, clampi(roundi(distance * 100.0), 0, 2147483647), speed_mm_s, power, cadence_value, heart_rate_value(s.get("heart_rate_bpm"))]
        if with_gps:
            values.append_array(_semicircles_position(distance) if location.is_empty() else _location_position(distance, location))
        body.append_array(_message(1, fields_record, values))
    body.append_array(_definition(2, 19, fields_lap))
    var bounds := _lap_bounds(samples, laps)
    for i in range(bounds.size() - 1):
        var lap_ms := roundi((bounds[i + 1].x - bounds[i].x) * 1000.0)
        body.append_array(_message(2, fields_lap, [i, start_fit + roundi(bounds[i + 1].x), start_fit + roundi(bounds[i].x), lap_ms, lap_ms, roundi((bounds[i + 1].y - bounds[i].y) * 100.0), 2, 58]))
    body.append_array(_definition(3, 18, fields_session))
    body.append_array(_message(3, fields_session, [end_fit, start_fit, roundi(elapsed * 1000.0), roundi(elapsed * 1000.0), roundi(metres * 100.0), 2, 58, 0, bounds.size() - 1]))
    body.append_array(_definition(4, 34, fields_activity))
    body.append_array(_message(4, fields_activity, [end_fit, roundi(elapsed * 1000.0), 1, 0, 26, 1]))
    var header := PackedByteArray([14, 0x20])
    header.append_array(_field(100, 2))
    header.append_array(_field(body.size(), 4))
    header.append_array(".FIT".to_ascii_buffer())
    header.append_array(_field(_crc(header), 2))
    var result := header
    result.append_array(body)
    result.append_array(_field(_crc(result), 2))
    return result

# Time and distance since the start at every lap line: Vector2(seconds, metres). Without laps the
# whole ride is one lap; what follows the last line is the last lap.
static func _lap_bounds(samples: Array[Dictionary], laps: Array) -> Array[Vector2]:
    var first: Dictionary = samples[0]
    var whole := Vector2(maxf(0.0, float(samples[-1].time_s) - float(first.time_s)), maxf(0.0, float(samples[-1].distance_m) - float(first.distance_m)))
    var result: Array[Vector2] = [Vector2.ZERO]
    var i := 1
    for lap in laps:
        if not lap is Dictionary or not lap.has("elapsed_s"): return [Vector2.ZERO, whole]
        var line := float(lap.elapsed_s)
        while i < samples.size() - 1 and float(samples[i].time_s) < line: i += 1
        var a: Dictionary = samples[i - 1]
        var b: Dictionary = samples[i]
        var span := float(b.time_s) - float(a.time_s)
        var metres := lerpf(float(a.distance_m), float(b.distance_m), clampf((line - float(a.time_s)) / span, 0.0, 1.0) if span > 0 else 1.0) - float(first.distance_m)
        # FIT counts in whole seconds, so a lap needs at least one.
        if line - float(first.time_s) >= result[-1].x + 1.0 and line - float(first.time_s) <= whole.x - 1.0: result.append(Vector2(line - float(first.time_s), metres))
    result.append(whole)
    return result

# Optional real venue coordinates; older callers retain their original virtual track.
static func _location_position(distance_m: float, location: Dictionary) -> Array[int]:
    var scale := maxf(0.01, float(location.get("lap_length_m", TRACK_LENGTH)) / TRACK_LENGTH)
    var point := _point_at(distance_m / scale) * scale
    var latitude := float(location.get("latitude", CENTER_LAT))
    var longitude := float(location.get("longitude", CENTER_LON))
    var lat := latitude + point.y / 111320.0
    var lon := longitude + point.x / (111320.0 * maxf(0.01, cos(deg_to_rad(latitude))))
    return [roundi(lat / 180.0 * 2147483648.0), roundi(lon / 180.0 * 2147483648.0)]
