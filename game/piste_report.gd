extends RefCounted
## Everything the report of a derny or free training shows, calculated from the saved ride.
const Analysis := preload("res://ride_analysis.gd")
const Metrics := preload("res://activity_metrics.gd")
const Derny := preload("res://derny_session.gd")
const STEP_DONE_S := Derny.STEP_SECONDS-3.0 ## The samples are a second apart.
const WAKE_PCT := 5.0

static func covers(entry: Dictionary) -> bool:
	return entry.get("kind") in ["derny", "free_ride"]

static func _motor(entry: Dictionary) -> Dictionary:
	return Derny.MOTORS.get(str(entry.get("motor", "derny")), Derny.MOTORS.derny)

static func _seconds(samples: Array, i: int) -> float:
	var dt := Metrics._sample_seconds(samples[i+1])-Metrics._sample_seconds(samples[i])
	return dt if dt > 0 and dt <= Metrics.POWER_MAX_GAP_S else 0.0

## One row per speed of the derny, without the lead-in lap.
static func steps(entry: Dictionary, samples: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var wheel: float = float(_motor(entry).max_draft)*50.0
	for i in range(samples.size()-1):
		var sample: Dictionary = samples[i]
		if sample.get("assisted", false) or not Analysis.number(sample.get("target_kmh")): continue
		var kmh := roundi(float(sample.target_kmh))
		if result.is_empty() or result[-1].kmh != kmh:
			result.append({"kmh":kmh, "start_s":float(sample.time_s), "end_s":float(sample.time_s), "wheel_s":0.0, "gap_sum":0.0, "gap_s":0.0})
		var step: Dictionary = result[-1]
		var dt := _seconds(samples, i)
		step.end_s = float(samples[i+1].time_s)
		if float(sample.get("draft_pct", 0)) < wheel: continue
		step.wheel_s += dt
		if Analysis.number(sample.get("gap_m")):
			step.gap_sum += float(sample.gap_m)*dt
			step.gap_s += dt
	for step in result:
		step.done = step.wheel_s >= STEP_DONE_S
		if step.gap_s > 0: step.gap_m = maxf(0.0, step.gap_sum/step.gap_s-float(_motor(entry).tail)-Derny.FRONT_TYRE) # From tyre to motor.
		step.merge(Analysis.segment(samples, step.start_s, step.end_s))
	return result

## Seconds out of the wind, and the average power it saved while riding by yourself.
static func shelter(samples: Array) -> Dictionary:
	var seconds := 0.0
	var ridden := 0.0
	var saved := 0.0
	for i in range(samples.size()-1):
		var sample: Dictionary = samples[i]
		if sample.get("assisted", false): continue
		var dt := _seconds(samples, i)
		var share := float(sample.get("draft_pct", 0))/100.0
		var speed := float(sample.get("game_speed_kmh", 0))/3.6
		ridden += dt
		if share*100.0 > WAKE_PCT: seconds += dt
		saved += (Derny.required_power(speed, 0.0)-Derny.required_power(speed, share))*dt
	return {"seconds":seconds, "ridden":ridden, "saved_w":saved/ridden if ridden > 0 else 0.0}

## Laps on the track only; roads outside the stadium have no lap times to compare.
static func lap_stats(laps: Array) -> Dictionary:
	var track := []
	for i in range(laps.size()):
		if not laps[i].get("tour", false): track.append([i, float(laps[i].seconds)])
	if track.is_empty(): return {}
	var stats := {"fastest":-1.0, "fastest_index":-1, "count":track.size()}
	for lap in track:
		if stats.fastest < 0 or lap[1] < stats.fastest:
			stats.fastest = lap[1]
			stats.fastest_index = lap[0]
	# The first lap starts from a standstill or behind the derny, so it says nothing about regularity.
	var flying := track.filter(func(lap): return lap[0] > 0)
	if flying.is_empty(): return stats
	var total := 0.0
	for lap in flying: total += lap[1]
	stats.average = total/flying.size()
	if flying.size() > 1:
		var squares := 0.0
		for lap in flying: squares += pow(lap[1]-stats.average, 2)
		stats.spread = sqrt(squares/flying.size())
	for count in [4, 10]:
		var best := -1.0
		for i in range(track.size()-count+1):
			if track[i+count-1][0]-track[i][0] != count-1: continue
			var sum := 0.0
			for k in range(count): sum += track[i+k][1]
			if best < 0 or sum < best: best = sum
		if best > 0: stats["best_%d" % count] = best
	return stats

## The figure of this ride that counts as a record, or nothing.
static func achievement(entry: Dictionary) -> Dictionary:
	if not covers(entry) or not entry.get("final", true) or not Analysis.measured_power(entry): return {}
	if entry.kind == "derny":
		return {"metric":"speed_kmh", "value":float(entry.completed_kmh)} if float(entry.get("completed_kmh", 0)) > 0 else {}
	var stats := lap_stats(entry.get("laps", []).filter(func(lap): return lap is Dictionary and Analysis.number(lap.get("seconds")) and float(lap.seconds) > 0))
	return {"metric":"lap_seconds", "value":float(stats.fastest)} if not stats.is_empty() else {}

static func same_contest(a: Dictionary, b: Dictionary) -> bool:
	return a.kind == b.get("kind") and str(a.get("venue_id", "")) == str(b.get("venue_id", "")) and str(a.get("motor", "derny")) == str(b.get("motor", "derny"))

## Was this the best so far when it was ridden? "previous" is missing for a first one.
static func new_record(entry: Dictionary, earlier: Array) -> Dictionary:
	var mine := achievement(entry)
	if mine.is_empty(): return {}
	var higher: bool = mine.metric == "speed_kmh"
	var stamp := float(entry.get("started_unix", 0))
	for other in earlier:
		if str(other.get("id", "")) == str(entry.id) or float(other.get("started_unix", 0)) > stamp or not same_contest(entry, other): continue
		var before := achievement(other)
		if before.is_empty(): continue
		if before.value >= mine.value if higher else before.value <= mine.value: return {}
		mine.previous = (maxf(mine.previous, before.value) if higher else minf(mine.previous, before.value)) if mine.has("previous") else before.value
	return mine
