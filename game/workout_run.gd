extends RefCounted
const Library := preload("res://workout_library.gd")
var blocks: Array[Dictionary] = []
var phase := "IDLE"
var reason := ""
var elapsed := 0.0
var step_power: Dictionary = {}
var ftp_w := 200
var name := ""
func load_workout(item: Dictionary) -> bool:
	blocks.clear()
	name = str(item.get("name","Workout"))
	for source in item.get("blocks",[]):
		if source.kind == "IntervalsT":
			for i in range(int(source.repeat)):
				blocks.append({"kind":"SteadyState","duration":float(source.on_duration),"power_low":float(source.on_power),"power_high":float(source.on_power),"events":[]})
				blocks.append({"kind":"Recovery","duration":float(source.off_duration),"power_low":float(source.off_power),"power_high":float(source.off_power),"events":[]})
		else: blocks.append(source.duplicate(true))
	if blocks.is_empty() or duration() > 86400: return false
	for block in blocks:
		if float(block.duration) <= 0 or float(block.get("power_low",0)) < 0 or float(block.get("power_high",0)) < 0: return false
	phase = "IDLE"; elapsed = 0; reason = ""
	return true
func duration() -> float: return Library.total_seconds(blocks)
func running() -> bool: return phase in ["CONNECTING","ERG","FREE"]
func start(_now: float) -> void:
	step_power.clear()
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
	return roundi(power*ftp_w)
func average_watts(index: int) -> float:
	if not step_power.has(index): return -1.0
	var totals: Dictionary = step_power[index]
	return totals.energy / totals.seconds

func step_passed(index: int) -> bool:
	if blocks[index].kind == "FreeRide": return true
	if not step_power.has(index): return false
	var totals: Dictionary = step_power[index]
	return preload("res://power_meter.gd").meets_target(average_watts(index), totals.target_energy / totals.seconds)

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
		totals.target_energy += goal * ftp_w * span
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
