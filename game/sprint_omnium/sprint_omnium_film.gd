extends RefCounted
## Opname van een wedstrijd uit het sprint-omnium: 1 tot 18 renners, 20 beelden per seconde.
## De hele wedstrijd staat in het geheugen; bewaard worden enkel de fragmenten die later uitgezonden worden:
##   kilometer    de start (eerste 80 m) en de laatste 250 m
##   baanronde    de volledige ronde of 200 m
##   afvalling    de laatste 40 m voor elke afvalling en de laatste 500 m
##   keirin       vanaf het moment dat de derny de baan verlaat
##   sprint       de laatste 600 m
## Een beeld is [tijd, (afstand, baan, snelheid, vermogen) per renner].

const HZ := 20
const MAX_FRAMES := HZ * 900
const FIELDS := 4
const VERSION := 1
const DIRECTORY := "user://sprint_omnium/replays"
const AFTER_S := 2.0
const KILO_START_M := 80.0
const KILO_END_M := 250.0
const SPRINT_M := 600.0
const ELIMINATION_M := 40.0
const ELIMINATION_FINAL_M := 500.0

var frames := PackedFloat32Array()
var count := 0
var last_index := -1
var cuts: Array[Dictionary] = []

func clear() -> void:
	frames = PackedFloat32Array()
	count = 0
	last_index = -1
	cuts.clear()

func record(game: Node) -> void:
	if game.start_state != "RACING": return
	var index := floori(game.clock * HZ + 0.000001)
	if index <= last_index or count >= MAX_FRAMES: return
	last_index = index
	var riders: int = game.rider_count
	frames.append(float(game.clock))
	var replaced: Array = game.sprint_event.get("replay_power", [])
	for i in riders:
		var done: bool = game.finish_times[i] >= 0.0
		frames.append(float(game.coast_distances[i] if done else game.distances[i]))
		frames.append(float(game.lane_offsets[i]))
		frames.append(float(game.coast_speeds[i] if done else game.speeds[i]))
		var watts: float = float(replaced[i]) if i < replaced.size() else (game.watts if i == 0 and not game.sprint_event.get("ai_only", false) else game.ai_power_w[i])
		frames.append(0.0 if done else watts)
	count += 1
	if game.race_mode == 2:
		while cuts.size() < game.elimination_rules.eliminated.size():
			cuts.append({"seconds": float(game.clock), "rider": int(game.elimination_rules.eliminated[cuts.size()])})

func seconds() -> float:
	return frames[(count - 1) * (1 + FIELDS * rider_total())] if count > 0 else 0.0

func rider_total() -> int:
	return (frames.size() / maxi(1, count) - 1) / FIELDS

## Tijdstip waarop de kop van de wedstrijd een afstand bereikt.
func _time_at(distance: float) -> float:
	var riders := rider_total()
	var stride := 1 + FIELDS * riders
	for frame in count:
		for i in riders:
			if frames[frame * stride + 1 + i * FIELDS] >= distance: return frames[frame * stride]
	return seconds()

func _segments(game: Node, race: Dictionary) -> Array:
	var length: float = game._race_length()
	var last := seconds()
	match race.kind:
		"kilo": return [{"label": "SPRINT_OMNIUM_CUT_START", "arg": "", "from": 0.0, "to": _time_at(KILO_START_M)},
			{"label": "SPRINT_OMNIUM_CUT_LAST", "arg": "%d m" % int(KILO_END_M), "from": _time_at(length - KILO_END_M), "to": last}]
		"keirin": return [{"label": "SPRINT_OMNIUM_CUT_DERNY", "arg": "", "from": maxf(0.0, _time_at(length * 0.5) - 2.0), "to": last}]
		"sprint": return [{"label": "SPRINT_OMNIUM_CUT_LAST", "arg": "%d m" % int(minf(SPRINT_M, length)), "from": _time_at(maxf(0.0, length - SPRINT_M)), "to": last}]
		"elimination":
			var result: Array = []
			var final_from := _time_at(length - ELIMINATION_FINAL_M)
			for cut: Dictionary in cuts:
				if cut.seconds + 1.0 >= final_from: continue
				result.append({"label": "SPRINT_OMNIUM_CUT_OUT", "arg": String(game.rider_identities[cut.rider].name), "focus": cut.rider,
					"from": maxf(0.0, cut.seconds - ELIMINATION_M / 13.0), "to": cut.seconds + 1.2})
			result.append({"label": "SPRINT_OMNIUM_CUT_LAST", "arg": "%d m" % int(ELIMINATION_FINAL_M), "from": final_from, "to": last})
			return result
	return [{"label": "", "arg": "", "from": 0.0, "to": last}]

func write(id: String, game: Node, race: Dictionary) -> bool:
	if count < HZ or not _valid_id(id): return false
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY)) != OK: return false
	var riders: Array = []
	for i in game.rider_count: riders.append(game.rider_identities[i])
	var stride := 1 + FIELDS * riders.size()
	var picked := PackedFloat32Array()
	var segments: Array = []
	for segment: Dictionary in _segments(game, race):
		var first := _frame(float(segment.from), stride)
		var last := _frame(float(segment.to), stride)
		if last - first < 4: continue
		segment.first = picked.size() / stride
		picked.append_array(frames.slice(first * stride, (last + 1) * stride))
		segment.last = picked.size() / stride - 1
		segments.append(segment)
	if segments.is_empty(): return false
	var finish: Array = []
	for time in game.finish_times: finish.append(time)
	var header := {"version": VERSION, "kind": race.kind, "round": race.round, "race": race.id, "mode": game.race_mode, "laps": game.race_laps,
		"venue": game.venue.id, "riders": riders, "finish": finish, "seconds": seconds(), "length_m": game._race_length(), "interval_m": float(game.sprint_event.get("interval_m", game.LAP)), "segments": segments}
	var path := DIRECTORY.path_join(id + ".film")
	var file := FileAccess.open_compressed(path + ".tmp", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null: return false
	file.store_line(JSON.stringify(header))
	file.store_32(picked.size())
	file.store_buffer(picked.to_byte_array())
	var error := file.get_error()
	file.close()
	return error == OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path)) == OK

func _frame(time: float, stride: int) -> int:
	var index := clampi(floori(time * HZ), 0, count - 1)
	while index > 0 and frames[index * stride] > time: index -= 1
	while index < count - 1 and frames[(index + 1) * stride] <= time: index += 1
	return index

## Leest een opname: de header plus `frames`, of leeg als het bestand ontbreekt of niet klopt.
static func read(id: String) -> Dictionary:
	if not exists(id): return {}
	var file := FileAccess.open_compressed(DIRECTORY.path_join(id + ".film"), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null: return {}
	var header: Variant = JSON.parse_string(file.get_line())
	if not header is Dictionary or header.get("version") != VERSION or not header.get("riders") is Array or not header.get("segments") is Array or header.segments.is_empty(): return {}
	var stride: int = 1 + FIELDS * header.riders.size()
	var size := int(file.get_32())
	if header.riders.is_empty() or size < stride * 2 or size % stride != 0 or size > MAX_FRAMES * stride: return {}
	var data := file.get_buffer(size * 4).to_float32_array()
	if data.size() != size: return {}
	for segment in header.segments:
		if not segment is Dictionary or int(segment.get("first", -1)) < 0 or int(segment.get("last", 0)) * stride + stride > size or int(segment.last) <= int(segment.first): return {}
	header.frames = data
	header.stride = stride
	return header

## Plaatst de renners op tijdstip `time` binnen een fragment. Geeft het gebruikte beeld terug.
static func apply(game: Node, film: Dictionary, segment: Dictionary, time: float, index: int) -> int:
	var stride := int(film.stride)
	var data: PackedFloat32Array = film.frames
	var last := int(segment.last)
	index = clampi(index, int(segment.first), last - 1)
	while index < last - 1 and data[(index + 1) * stride] < time: index += 1
	var a := index * stride
	var b := a + stride
	var weight := clampf(inverse_lerp(data[a], data[b], time), 0.0, 1.0)
	var power: Array[float] = []
	for i in film.riders.size():
		var base: int = 1 + i * FIELDS
		game.distances[i] = lerpf(data[a + base], data[b + base], weight)
		game.lane_offsets[i] = lerpf(data[a + base + 1], data[b + base + 1], weight)
		game.speeds[i] = lerpf(data[a + base + 2], data[b + base + 2], weight)
		power.append(lerpf(data[a + base + 3], data[b + base + 3], weight))
	game.sprint_event.replay_power = power
	game.sprint_event.replay_cadence = clampf(game.speeds[0] * 6.4, 0.0, 130.0)
	return index

## Zet een opname om naar fragmenten voor omnium_highlight_player.gd (herhaling vanuit het menu).
static func to_clips(film: Dictionary) -> Array:
	var clips: Array = []
	var riders: int = film.riders.size()
	for segment: Dictionary in film.segments:
		var frames := PackedFloat32Array()
		for frame in range(int(segment.first), int(segment.last) + 1):
			var base: int = frame * int(film.stride)
			frames.append(film.frames[base])
			for i in riders:
				for field in 3: frames.append(film.frames[base + 1 + i * FIELDS + field])
		clips.append({"header": {"kind": "film", "label_key": segment.label, "label_arg": segment.arg, "riders": film.riders,
			"venue": film.venue, "laps": film.laps, "stride": 1 + 3 * riders, "discipline": film.kind}, "frames": frames})
	return clips

static func all_ids() -> Array[String]:
	var result: Array[String] = []
	if not DirAccess.dir_exists_absolute(DIRECTORY): return result
	for file in DirAccess.get_files_at(DIRECTORY):
		if file.ends_with(".film"): result.append(file.trim_suffix(".film"))
	return result

static func ids_for(tournament_id: String) -> Array[String]:
	var result: Array[String] = []
	for id in all_ids():
		if id.begins_with(tournament_id + "_"): result.append(id)
	return result

static func exists(id: String) -> bool:
	return _valid_id(id) and FileAccess.file_exists(DIRECTORY.path_join(id + ".film"))

static func bytes_of(ids: Array) -> int:
	var total := 0
	for id in ids:
		var file := FileAccess.open(DIRECTORY.path_join(String(id) + ".film"), FileAccess.READ)
		if file != null: total += file.get_length()
	return total

static func delete_ids(ids: Array) -> void:
	for id in ids:
		if _valid_id(String(id)): DirAccess.remove_absolute(ProjectSettings.globalize_path(DIRECTORY.path_join(String(id) + ".film")))

static func _valid_id(id: String) -> bool:
	return id.length() <= 80 and not id.is_empty() and id == id.validate_filename() and not id.contains("..")
