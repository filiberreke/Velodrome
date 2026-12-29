extends RefCounted
const Library := preload("res://workout_library.gd")
var blocks: Array[Dictionary] = []
var phase := "IDLE"
var reason := ""
var elapsed := 0.0
var step_power: Dictionary = {}
var ftp_w := 200
const MAX_TARGET_W := 1300
const INTENSITY_STEP := 0.05
var intensity := 1.0 ## Rider's own adjustment during the session.
var skipped := {}
var intervals: Array[int] = [] ## Indices of the hard steps, for "interval 4/12".
var name := ""
func load_workout(item: Dictionary) -> bool:
	blocks.clear()
	name = str(item.get("name","Workout"))
	for source in item.get("blocks",[]):
		if source.kind == "IntervalsT":
			blocks.append_array(Library.expand_intervals(source))
		else: blocks.append(source.duplicate(true))
	if blocks.is_empty() or duration() > 86400: return false
	for block in blocks:
		if float(block.duration) <= 0 or float(block.get("power_low",0)) < 0 or float(block.get("power_high",0)) < 0: return false
	phase = "IDLE"; elapsed = 0; reason = ""
	intensity = 1.0
	skipped.clear()
	intervals.clear()
	for i in range(blocks.size()):
		if _is_interval(i): intervals.append(i)
	return true

## A steady step that is harder than the steps beside it.
func _is_interval(index: int) -> bool:
	if blocks[index].kind != "SteadyState": return false
	for beside in [index - 1, index + 1]:
		if beside < 0 or beside >= blocks.size() or blocks[beside].kind not in ["SteadyState", "Recovery"]: continue
		if float(blocks[beside].power_low) >= float(blocks[index].power_low): return false
	return true

func watts(fraction: float) -> int: return mini(MAX_TARGET_W, roundi(fraction * ftp_w * intensity))

func adjust_intensity(steps: int) -> void:
	intensity = clampf(snappedf(intensity + steps * INTENSITY_STEP, INTENSITY_STEP), 0.5, 1.5)

func skip() -> void:
	var part := current()
	if not running() or part.is_empty(): return
	skipped[int(part.index)] = true
	# The small margin keeps rounding from leaving a sliver of the old step.
	elapsed = minf(duration(), elapsed - float(part.seconds) + float(part.block.duration) + 0.0001)
	if elapsed >= duration(): stop(TranslationServer.translate("WORKOUT_COMPLETE"))
func duration() -> float: return Library.total_seconds(blocks)
func running() -> bool: return phase in ["CONNECTING","ERG","FREE"]
func start(_now: float) -> void:
	step_power.clear()
	skipped.clear()
	intensity = 1.0
	elapsed = 0
	phase = "CONNECTING"
	reason = ""
func stop(message: String) -> void:
	if running(): phase = "RESULT"; reason = message
func sample(_now: float,_watts: float,_cadence: float = -1) -> void: pass
func current() -> Dictionary:
	var remaining := elapsed
	for i in range(blocks.size()):
		if remaining < float(blocks[i].duration): return {"block":blocks[i],"index":i,"seconds":remaining}
		remaining -= float(blocks[i].duration)
	return {}
func target(_now: float) -> int:
	var part := current()
	if part.is_empty() or part.block.kind == "FreeRide": return 0
	var block: Dictionary = part.block
	var power := float(block.power_low)
	if block.kind in ["Warmup","Cooldown","Ramp"]: power = lerpf(power,float(block.power_high),float(part.seconds)/float(block.duration))
	return watts(power)
func average_watts(index: int) -> float:
	if not step_power.has(index): return -1.0
	var totals: Dictionary = step_power[index]
	return totals.energy / totals.seconds

## Average target of a ridden step, including the rider's own adjustments.
func average_target(index: int) -> float:
	if not step_power.has(index): return -1.0
	var totals: Dictionary = step_power[index]
	return totals.target_energy / totals.seconds

func step_passed(index: int) -> bool:
	return blocks[index].kind == "FreeRide" or step_verdict(index) == 0

## Within 5 % or 10 W counts as on target. -1 too easy, 0 on target, 1 too hard, 2 unknown.
static func verdict(actual: float, goal: float) -> int:
	if actual < 0 or goal <= 0: return 2
	var gap := actual - goal
	if absf(gap) <= maxf(10.0, goal * 0.05): return 0
	return 1 if gap > 0 else -1

func step_verdict(index: int) -> int:
	return 2 if blocks[index].kind == "FreeRide" else verdict(average_watts(index), average_target(index))

func _record_step_power(dt: float, measured_w: float) -> void:
	if measured_w < 0 or not is_finite(measured_w) or dt <= 0: return
	var part := current()
	if part.is_empty(): return
	var index := int(part.index)
	var offset := float(part.seconds)
	var remaining := dt
	while remaining > 0 and index < blocks.size():
		var block := blocks[index]
		var duration := float(block.duration)
		var span := minf(remaining, duration - offset)
		var goal := float(block.get("power_low", 0))
		if block.kind in ["Ramp","Warmup","Cooldown"]:
			goal = lerpf(goal, float(block.power_high), (offset + span * 0.5) / duration)
		var totals: Dictionary = step_power.get(index, {"seconds":0.0, "energy":0.0, "target_energy":0.0})
		totals.seconds += span
		totals.energy += measured_w * span
		totals.target_energy += minf(MAX_TARGET_W, goal * ftp_w * intensity) * span
		step_power[index] = totals
		remaining -= span
		index += 1
		offset = 0

func advance(dt: float, measured_w: float = -1.0) -> void:
	if not running(): return
	_record_step_power(dt, measured_w)
	elapsed = minf(duration(),elapsed+maxf(0,dt))
	if elapsed >= duration(): stop(TranslationServer.translate("WORKOUT_COMPLETE"))
func instruction() -> String:
	var part := current()
	if part.is_empty(): return ""
	var result := ""
	for event in part.block.get("events",[]):
		if float(event.time) <= float(part.seconds): result = str(event.message)
	return result
