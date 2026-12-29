extends RefCounted
## Only user-authored workouts; built-in FTP tests never enter this collection.
const DEFAULT_FOLDER := "user://workouts"
var folder := DEFAULT_FOLDER
var error := ""
func _path(id: String) -> String:
	return folder.path_join(id+".json") if not id.is_empty() and id == id.validate_filename() and not id.contains("..") else ""
func save_workout(id: String, title: String, blocks: Array) -> String:
	error = ""
	if blocks.is_empty(): error = String(TranslationServer.translate("WORKOUT_LIBRARY_ADD_AT_LEAST_ONE_BLOCK")); return ""
	if id.is_empty(): id = "workout-%d-%08x" % [Time.get_ticks_usec(),randi()]
	var path := _path(id)
	if path.is_empty(): error = String(TranslationServer.translate("WORKOUT_LIBRARY_INVALID_WORKOUT")); return ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file == null: error = String(TranslationServer.translate("WORKOUT_LIBRARY_WORKOUT_COULD_NOT_BE_SAVED")); return ""
	file.store_string(JSON.stringify({"version":1,"id":id,"name":title.strip_edges() if not title.strip_edges().is_empty() else String(TranslationServer.translate("WORKOUT_LIBRARY_UNTITLED_WORKOUT")),"blocks":blocks,"favorite":is_favorite(id),"updated":Time.get_unix_time_from_system()}))
	file.close()
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path)) != OK: error = String(TranslationServer.translate("WORKOUT_LIBRARY_FAILED_TO_SAVE")); return ""
	return id
func get_workout(id: String) -> Dictionary:
	var path := _path(id)
	if path.is_empty() or not FileAccess.file_exists(path): return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary and value.get("version") == 1 and value.get("blocks") is Array else {}
func is_favorite(id: String) -> bool: return get_workout(id).get("favorite", false) == true

func set_favorite(id: String, favorite: bool) -> bool:
	var value := get_workout(id)
	if value.is_empty(): return false
	value["favorite"] = favorite
	var path := ProjectSettings.globalize_path(_path(id))
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(value))
	file.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

func delete_workout(id: String) -> bool:
	error = ""
	var path := _path(id)
	if path.is_empty() or get_workout(id).is_empty():
		error = String(TranslationServer.translate("WORKOUT_LIBRARY_WORKOUT_NOT_FOUND"))
		return false
	if DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) != OK:
		error = String(TranslationServer.translate("WORKOUT_LIBRARY_WORKOUT_COULD_NOT_BE_DELETED"))
		return false
	return true
func all_workouts() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var directory := DirAccess.open(folder)
	if directory == null: return result
	for filename in directory.get_files():
		if not filename.ends_with(".json"): continue
		var value := get_workout(filename.get_basename())
		if not value.is_empty(): result.append(value)
	result.sort_custom(func(a,b):
		var first: bool = a.get("favorite", false) == true
		if first != (b.get("favorite", false) == true): return first
		return str(a.name).naturalnocasecmp_to(str(b.name)) < 0)
	return result
static func duration(block: Dictionary) -> float:
	return float(block.get("repeat",1))*(float(block.get("on_duration",0))+float(block.get("off_duration",0))) if block.kind == "IntervalsT" else float(block.duration)
## One IntervalsT block as separate steps. Text messages count from the start of
## the whole block, so each one moves to the step in which it falls.
static func expand_intervals(block: Dictionary) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	for i in range(int(block.repeat)):
		for part in [["SteadyState", "on"], ["Recovery", "off"]]:
			var power := float(block[part[1] + "_power"])
			var step := {"kind":part[0], "duration":float(block[part[1] + "_duration"]), "power_low":power, "power_high":power, "events":[]}
			if block.has(part[1] + "_cadence"): step["cadence"] = int(block[part[1] + "_cadence"])
			steps.append(step)
	place_events(steps, block.get("events", []))
	return steps

## Returns the number of messages that fall outside the steps.
static func place_events(steps: Array, events: Array) -> int:
	var outside := 0
	for event in events:
		var offset := float(event.time)
		for i in range(steps.size()):
			var length := float(steps[i].duration)
			if offset < length or (i == steps.size() - 1 and offset <= length):
				steps[i].events.append({"time":offset, "message":str(event.message)})
				steps[i].events.sort_custom(func(a, b): return float(a.time) < float(b.time))
				break
			offset -= length
			if i == steps.size() - 1: outside += 1
	return outside

static func total_seconds(blocks: Array) -> float:
	var result := 0.0
	for block in blocks: result += duration(block)
	return result

## The planned ride judged as the analysis judges it afterwards: 30 s averages to the fourth power.
## "power" is a fraction of FTP and -1 when there is no target at all. "open" means that some
## riding has no target and is left out.
const SPRINT_SECONDS := 30.0
const SPRINT_POWER := 2.0 ## Assumed: a free step this short is an all-out sprint.
static func expected_effort(blocks: Array) -> Dictionary:
	var steps: Array[Dictionary] = []
	for block in blocks:
		if block.kind != "IntervalsT": steps.append(block)
		else:
			for i in range(int(block.get("repeat", 1))):
				for part in ["on", "off"]: steps.append({"kind":"SteadyState", "duration":block[part + "_duration"], "power_low":block[part + "_power"]})
	var window := PackedFloat64Array()
	window.resize(30)
	var filled := 0
	var at := 0
	var sum := 0.0
	var fourth := 0.0
	var windows := 0
	var energy := 0.0
	var covered := 0
	var open := false
	for step in steps:
		var seconds := roundi(float(step.duration))
		if seconds <= 0: continue
		var low := float(step.get("power_low", 0))
		var high := float(step.get("power_high", low)) if step.kind in ["Warmup", "Cooldown", "Ramp"] else low
		if step.kind == "FreeRide":
			if seconds > SPRINT_SECONDS:
				open = true
				filled = 0
				sum = 0.0
				window.fill(0.0)
				continue
			low = SPRINT_POWER
			high = SPRINT_POWER
		energy += (low + high) * 0.5 * seconds
		covered += seconds
		# After 30 steady seconds the window no longer changes.
		var walk := mini(seconds, 30) if low == high else seconds
		for i in range(walk):
			var power := lerpf(low, high, (i + 0.5) / seconds)
			sum += power - window[at]
			window[at] = power
			at = (at + 1) % 30
			filled += 1
			if filled >= 30:
				fourth += pow(maxf(0.0, sum / 30.0), 4)
				windows += 1
		fourth += pow(low, 4) * (seconds - walk)
		windows += seconds - walk
	if covered == 0: return {"power":-1.0, "tss":0.0, "open":open}
	var result := pow(fourth / windows, 0.25) if windows > 0 else energy / covered
	return {"power":snappedf(result, 0.0001), "tss":covered / 36.0 * result * result, "open":open}

static func tss_text(effort: Dictionary) -> String:
	return "TSS %d%s" % [roundi(effort.tss), "+" if effort.open else ""]

static func intensity_level(target: float) -> int:
	if target < 0: return 0
	if target < .55: return 1
	if target < .7: return 2
	if target < .85: return 3
	if target < 1.0: return 4
	return 5
