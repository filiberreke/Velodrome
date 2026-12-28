extends RefCounted
## Example workouts for a new player. They are ordinary workouts: ride, edit or delete them.
## A deleted one stays away, because the folder remembers what it has been given.
const MARKER := "starters.cfg"

static func _step(kind: String, seconds: float, power: float, high: float = -1.0, message: String = "", cadence: int = 0) -> Dictionary:
	var step := {"kind":kind, "duration":seconds, "power_low":power, "power_high":power if high < 0 else high, "events":[]}
	if not message.is_empty(): step.events.append({"time":5.0, "message":String(TranslationServer.translate(message))})
	if cadence > 0: step["cadence"] = cadence
	return step

static func _intervals(times: int, on: float, on_power: float, off: float, off_power: float, message: String = "", cadence: int = 0) -> Dictionary:
	var block := _step("IntervalsT", times * (on + off), on_power, -1.0, message)
	block.merge({"repeat":times, "on_duration":on, "off_duration":off, "on_power":on_power, "off_power":off_power})
	if cadence > 0: block["on_cadence"] = cadence
	return block

static func all() -> Array[Dictionary]:
	var pyramid: Array[Dictionary] = [_step("Warmup", 600, .45, .75, "STARTER_WARM_UP")]
	for step in [[60, 1.25], [120, 1.15], [180, 1.08], [240, 1.0], [180, 1.08], [120, 1.15], [60, 1.25]]:
		pyramid.append(_step("SteadyState", step[0], step[1], -1.0, "STARTER_PYRAMID_TOP" if step[0] == 240 else ""))
		if pyramid.size() < 14: pyramid.append(_step("Recovery", maxf(60, step[0] * 0.75), .5))
	pyramid.append(_step("Cooldown", 480, .6, .4))
	var sweet_spot: Array[Dictionary] = [_step("Warmup", 600, .45, .8, "STARTER_WARM_UP")]
	for part in [["STARTER_SWEET_SPOT_1", 90], ["STARTER_SWEET_SPOT_2", 75], ["STARTER_SWEET_SPOT_3", 95]]:
		sweet_spot.append(_step("SteadyState", 720, .9, -1.0, part[0], part[1]))
		if sweet_spot.size() < 6: sweet_spot.append(_step("Recovery", 240, .5))
	sweet_spot.append(_step("Cooldown", 480, .6, .4))
	var sprints: Array[Dictionary] = [_step("Warmup", 720, .45, .8, "STARTER_WARM_UP")]
	for i in range(6):
		sprints.append(_step("FreeRide", 15, 0, -1.0, "STARTER_SPRINT"))
		sprints.append(_step("Recovery", 225, .5, -1.0, "STARTER_SPRINT_REST" if i < 5 else ""))
	sprints.append(_step("Cooldown", 300, .55, .4))
	var over_unders: Array[Dictionary] = [_step("Warmup", 600, .45, .8, "STARTER_WARM_UP")]
	for set_index in range(3):
		if set_index > 0: over_unders.append(_step("Recovery", 240, .5))
		for i in range(3):
			over_unders.append(_step("SteadyState", 120, .95, -1.0, "STARTER_UNDER" if i == 0 else ""))
			over_unders.append(_step("SteadyState", 60, 1.05, -1.0, "STARTER_OVER" if i == 0 else ""))
	over_unders.append(_step("Cooldown", 480, .6, .4))
	var endurance: Array[Dictionary] = [_step("Warmup", 300, .45, .65, "STARTER_ENDURANCE_START")]
	for part in [[900, 0], [300, 100], [900, 0], [300, 100], [600, 0]]:
		endurance.append(_step("SteadyState", part[0], .65, -1.0, "STARTER_ENDURANCE_CADENCE" if part[1] > 0 else "", part[1]))
	endurance.append(_step("Cooldown", 300, .6, .4))
	return [
		{"id":"starter-vo2max", "name":"STARTER_VO2MAX", "blocks":[_step("Warmup", 600, .45, .75, "STARTER_WARM_UP"), _intervals(5, 180, 1.12, 180, .5, "STARTER_VO2MAX_TIP", 95), _step("Cooldown", 480, .6, .4)]},
		{"id":"starter-60-40-120", "name":"STARTER_60_40", "blocks":[_step("Warmup", 600, .45, .8, "STARTER_WARM_UP"), _intervals(8, 60, 1.2, 40, .5, "STARTER_60_40_TIP", 100), _step("Recovery", 300, .5, -1.0, "STARTER_HALFWAY"), _intervals(8, 60, 1.2, 40, .5, "", 100), _step("Cooldown", 480, .6, .4)]},
		{"id":"starter-pyramid-125", "name":"STARTER_PYRAMID", "blocks":pyramid},
		{"id":"starter-sweet-spot", "name":"STARTER_SWEET_SPOT", "blocks":sweet_spot},
		{"id":"starter-sprints", "name":"STARTER_SPRINTS", "blocks":sprints},
		{"id":"starter-over-unders", "name":"STARTER_OVER_UNDERS", "blocks":over_unders},
		{"id":"starter-endurance", "name":"STARTER_ENDURANCE", "blocks":endurance},
	]

## Each example is offered once per player.
static func offer(library) -> void:
	var path: String = library.folder.path_join(MARKER)
	var given := ConfigFile.new()
	given.load(path)
	var changed := false
	for workout in all():
		if given.has_section_key("given", workout.id): continue
		if library.save_workout(workout.id, String(TranslationServer.translate(workout.name)), workout.blocks).is_empty(): continue
		given.set_value("given", workout.id, true)
		changed = true
	if changed: given.save(path)
