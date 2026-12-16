extends RefCounted

const Analysis := preload("res://ride_analysis.gd")
const DAYS := [0, 365, 30]
const DAY_SECONDS := 86400

var activities := {}
var projection := {}

static func eligible(entry: Dictionary) -> bool:
	# A dropout disqualifies its interval, not every measured effort in the ride.
	# The curve calculation already splits at missing and held samples.
	return entry.get("final", true) and not entry.get("demo", false) and (
		Analysis.measured_power(entry) or (entry.get("power_source") == "mixed" and not entry.has("control_mode")))

func observe(entry: Dictionary, now: float) -> void:
	var id: String = entry.id
	var curve: Dictionary = entry.get("best_power_w", {})
	var previous: Dictionary = activities.get(id, {})
	var next := {}
	if eligible(entry) and not curve.is_empty():
		var stamp: Variant = entry.get("ended_unix")
		if not Analysis.number(stamp) or float(stamp) == 0.0:
			stamp = entry.get("started_unix")
		next = {"id": id, "at": float(stamp) if Analysis.number(stamp) else 0.0,
			"local_date": str(entry.get("started_local", "")).left(10), "curve": curve.duplicate()}
	if next == previous: return
	forget(id)
	if next.is_empty(): return
	activities[id] = next
	if _current(projection, now):
		_consider(projection, next, now)

func forget(id: String) -> void:
	if not activities.has(id): return
	projection.clear()
	activities.erase(id)

func periods(now: float) -> Array:
	if not _current(projection, now):
		projection = {"as_of": now, "expires": INF, "periods": [{}, {}, {}]}
		for activity in activities.values(): _consider(projection, activity, now)
	return projection.periods

static func _current(projection: Dictionary, now: float) -> bool:
	return not projection.is_empty() and now >= projection.as_of and now < projection.expires

func _consider(projection: Dictionary, activity: Dictionary, now: float) -> void:
	var stamp: float = activity.at
	if stamp > now:
		projection.expires = minf(projection.expires, stamp)
		return
	for i in range(DAYS.size()):
		if DAYS[i] > 0:
			var expires: float = stamp + DAYS[i] * DAY_SECONDS
			if stamp <= 0.0 or expires <= now: continue
			projection.expires = minf(projection.expires, expires)
		var period: Dictionary = projection.periods[i]
		for key in activity.curve:
			var watts: Variant = activity.curve[key]
			if not Analysis.number(watts): continue
			var best: Dictionary = period.get(key, {})
			if best.is_empty() or float(watts) > best.watts or (float(watts) == best.watts and
					(stamp < best.at or (stamp == best.at and activity.id < best.id))):
				period[key] = {"watts": float(watts), "at": stamp, "id": activity.id, "local_date": activity.local_date}
