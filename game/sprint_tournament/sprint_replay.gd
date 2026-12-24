extends RefCounted

const HZ := 20
const STRIDE := 10
const MAX_FRAMES := HZ * 300
const DIRECTORY := "user://sprint_tournament/replays"
const VERSION := 1
const Venues := preload("res://venues/venue_catalog.gd")

var frames := PackedFloat32Array()

func record(game: Node) -> void:
	var index := floori(game.clock * HZ + 0.000001)
	if index < frames.size() / STRIDE or frames.size() >= MAX_FRAMES * STRIDE:
		return
	frames.append(float(game.clock))
	for i in range(2):
		# Na de finish telt de uitrolafstand, anders blijft de winnaar in de herhaling op de meet staan.
		var done: bool = game.finish_times[i] >= 0.0
		frames.append(float(game.coast_distances[i] if done else game.distances[i]))
		frames.append(float(game.lane_offsets[i]))
		frames.append(float(game.coast_speeds[i] if done else game.speeds[i]))
		frames.append(float(game.watts if i == 0 else game.ai_power_w[i]))
	frames.append(float(game.cadence))

func write(id: String, game: Node) -> bool:
	if frames.size() < STRIDE * 2 or not _valid_id(id):
		return false
	var path := DIRECTORY.path_join(id + ".replay")
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY)) != OK:
		return false
	var file := FileAccess.open_compressed(path + ".tmp", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return false
	var context := {"version": VERSION, "venue": game.venue.id, "laps": game.race_laps,
		"finish": Array(game.finish_times), "riders": game.rider_identities,
		"geometry": Venues.metadata(game.venue.id), "round": game.sprint_controller.heat.get("round", ""),
		"heat": int(game.sprint_controller.heat.get("number", 0))}
	file.store_line(JSON.stringify(context))
	file.store_32(frames.size())
	file.store_buffer(frames.to_byte_array())
	file.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

func read(id: String) -> Dictionary:
	if not _valid_id(id): return {}
	var file := FileAccess.open_compressed(DIRECTORY.path_join(id + ".replay"), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null or file.get_length() > MAX_FRAMES * STRIDE * 4 + 16384:
		return {}
	var context: Variant = JSON.parse_string(file.get_line())
	if not context is Dictionary or context.get("version") != VERSION or not context.get("riders") is Array or context.riders.size() != 2 or not context.get("finish") is Array or context.finish.size() != 2:
		return {}
	if not context.get("geometry") is Dictionary or context.get("venue") not in Venues.available_ids() or not Venues.compatible(context.geometry, context.venue): return {}
	var size := int(file.get_32())
	if size < STRIDE * 2 or size > MAX_FRAMES * STRIDE or size % STRIDE != 0:
		return {}
	var data := file.get_buffer(size * 4).to_float32_array()
	if data.size() != size: return {}
	var previous := -1.0
	for i in range(0, size, STRIDE):
		if not is_finite(data[i]) or data[i] <= previous:
			return {}
		previous = data[i]
		for j in range(1, STRIDE):
			if not is_finite(data[i + j]):
				return {}
	context.frames = data
	return context

func apply(game: Node, data: PackedFloat32Array, seconds: float, index: int) -> int:
	while index + STRIDE * 2 < data.size() and data[index + STRIDE] < seconds:
		index += STRIDE
	var next := index + STRIDE
	var weight := clampf(inverse_lerp(data[index], data[next], seconds), 0.0, 1.0)
	var power: Array[float] = []
	for i in range(2):
		var base := 1 + i * 4
		game.distances[i] = lerpf(data[index + base], data[next + base], weight)
		game.lane_offsets[i] = lerpf(data[index + base + 1], data[next + base + 1], weight)
		game.speeds[i] = lerpf(data[index + base + 2], data[next + base + 2], weight)
		power.append(lerpf(data[index + base + 3], data[next + base + 3], weight))
	if game.get("sprint_event") is Dictionary:
		game.sprint_event.replay_power = power
		game.sprint_event.replay_cadence = lerpf(data[index + 9], data[next + 9], weight)
	return index

## Alle opgeslagen herhaling-ids (bestandsnamen zonder extensie).
static func all_ids() -> Array[String]:
	var result: Array[String] = []
	if not DirAccess.dir_exists_absolute(DIRECTORY): return result
	for file in DirAccess.get_files_at(DIRECTORY):
		if file.ends_with(".replay"): result.append(file.trim_suffix(".replay"))
	return result

## Herhalingen van één tornooi: de id begint met de tornooi-id.
static func ids_for(tournament_id: String) -> Array[String]:
	var result: Array[String] = []
	for id in all_ids():
		if id.begins_with(tournament_id + "_"): result.append(id)
	return result

static func exists(id: String) -> bool:
	return not id.is_empty() and FileAccess.file_exists(DIRECTORY.path_join(id + ".replay"))

static func bytes_of(ids: Array) -> int:
	var total := 0
	for id in ids:
		var file := FileAccess.open(DIRECTORY.path_join(String(id) + ".replay"), FileAccess.READ)
		if file != null: total += file.get_length()
	return total

static func delete_ids(ids: Array) -> void:
	for id in ids:
		var name := String(id)
		if name.is_empty() or name != name.validate_filename() or name.contains(".."): continue
		DirAccess.remove_absolute(ProjectSettings.globalize_path(DIRECTORY.path_join(name + ".replay")))

func _valid_id(id: String) -> bool:
	return id.length() <= 80 and not id.is_empty() and id == id.validate_filename() and not id.contains("..")
