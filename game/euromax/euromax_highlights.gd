extends RefCounted
## Neemt de beslissende momenten van een omnium-onderdeel op, zodat EuroMax Cycling ze later kan uitzenden.
##
## De recorder bewaart de hele koers in het geheugen (alle renners, 20 beelden per seconde) en knipt er op het
## einde stukken uit volgens de regels per discipline:
##   scratch      de laatste 5 ronden
##   tempo        elke tussensprint (laatste 40 m) en de laatste ronde
##   afvalling    de laatste 40 m van elke afvalling en de laatste 2 ronden
##   puntenkoers  de laatste 50 m van elke tussensprint, elk moment waarop iemand 20 punten pakt door een ronde
##                te nemen, en de laatste 5 ronden
## Bestanden: user://omnium/highlights/<id>.clip (zstd) en een index <sleutel>.json per onderdeel.
## Een clip is een reeks beelden [tijd, (afstand, baan, snelheid) per renner]; de renners staan in de header.

const HZ := 20
const MAX_FRAMES := HZ * 1200
const VERSION := 1
const DIRECTORY := "user://omnium/highlights"
const FINAL_LAPS := {"scratch": 5, "tempo": 1, "elimination": 2, "points": 5}
const SPRINT_WINDOW_M := {"tempo": 40.0, "points": 50.0}
const ELIMINATION_WINDOW_M := 40.0
const ELIMINATION_AFTER_S := 2.0
const SPRINT_AFTER_S := 3.0
const GAIN_BEFORE_S := 6.0
const GAIN_AFTER_S := 4.0
const FINISH_AFTER_S := 3.0
const FIELDS := 3

var key := ""
var discipline := ""
var rider_count := 0
var frames := PackedFloat32Array()
var frame_count := 0
var last_index := -1
## Open of geplande stukken: {kind, label_key, label_arg, start, end}. end < 0: loopt nog.
var clips: Array[Dictionary] = []
var saved: Array[Dictionary] = []
var final_started := false
var seen_sprints := 0
var seen_events := 0
var seen_eliminated := 0
var flushed := false

func begin(race_key: String, race_discipline: String, riders: int) -> void:
	key = sanitize(race_key)
	discipline = race_discipline
	rider_count = riders
	frames = PackedFloat32Array()
	frame_count = 0
	last_index = -1
	clips.clear()
	saved.clear()
	final_started = false
	seen_sprints = 0
	seen_events = 0
	seen_eliminated = 0
	flushed = false

static func sanitize(text: String) -> String:
	var result := ""
	for character in text:
		result += character if (character >= "a" and character <= "z") or (character >= "A" and character <= "Z") or (character >= "0" and character <= "9") or character == "_" or character == "-" else "_"
	return result

## Eén keer per physics-tick aanroepen terwijl de koers loopt.
func update(game: Node) -> void:
	if flushed or key.is_empty() or discipline not in FINAL_LAPS or game.rider_count != rider_count: return
	_record(game)
	_watch_final(game)
	match discipline:
		"tempo": _watch_sprints(game, game.tempo_rules, "tempo")
		"points":
			_watch_sprints(game, game.points_rules, "points")
			_watch_lap_gains(game)
		"elimination": _watch_eliminations(game)
	if game._all_riders_finished(): flush(game)

func _record(game: Node) -> void:
	var index := floori(game.clock * HZ + 0.000001)
	if index <= last_index or frame_count >= MAX_FRAMES: return
	last_index = index
	frames.append(float(game.clock))
	for i in range(rider_count):
		var shown: float = game.coast_distances[i] if game.finish_times[i] >= 0.0 else game.distances[i]
		frames.append(float(shown))
		frames.append(float(game.lane_offsets[i]))
		frames.append(float(game.coast_speeds[i] if game.finish_times[i] >= 0.0 else game.speeds[i]))
	frame_count += 1

## Afstand die de renner in de koers zelf heeft gereden (een gewonnen ronde telt niet mee in de lengte).
func _race_distance(game: Node, i: int, credits: Array[int]) -> float:
	return float(game.distances[i]) - float(credits[i]) * float(game.LAP) if game.race_mode in [0, 1, 8] else float(game.distances[i])

func _leader_distance(game: Node) -> float:
	var credits: Array[int] = game._lap_credits()
	var best := 0.0
	for i in range(rider_count):
		if game.finish_times[i] < 0.0: best = maxf(best, _race_distance(game, i, credits))
	return best

func _leader_speed(game: Node) -> float:
	var best := 0.0
	for i in range(rider_count):
		best = maxf(best, float(game.speeds[i]))
	return clampf(best, 8.0, 22.0)

func _watch_final(game: Node) -> void:
	if final_started: return
	var laps: int = FINAL_LAPS[discipline]
	if _leader_distance(game) < float(game._race_length()) - float(laps) * float(game.LAP): return
	final_started = true
	_open("final", "OMNIUM_HL_LAST_LAP" if laps == 1 else "OMNIUM_HL_FINAL_LAPS", laps if laps > 1 else 0, game.clock, -1.0)

func _watch_sprints(game: Node, rules: Object, mode: String) -> void:
	while seen_sprints < rules.sprints.size():
		var sprint: Dictionary = rules.sprints[seen_sprints]
		seen_sprints += 1
		# De recorder merkt de sprint op wanneer de eerste renner de lijn kruist; de aanloop staat in het geheugen.
		var start := float(sprint.seconds) - float(SPRINT_WINDOW_M[mode]) / _leader_speed(game)
		_open("sprint", "OMNIUM_HL_SPRINT", int(sprint.lap), start, float(sprint.seconds) + SPRINT_AFTER_S)

func _watch_lap_gains(game: Node) -> void:
	var rules = game.points_rules
	while seen_events < rules.events.size():
		var event: Dictionary = rules.events[seen_events]
		seen_events += 1
		if int(event.delta) <= 0: continue
		var name := String(game.rider_identities[int(event.rider)].name)
		_open("lap_gain", "OMNIUM_HL_LAP_GAIN", name, float(event.seconds) - GAIN_BEFORE_S, float(event.seconds) + GAIN_AFTER_S)

func _watch_eliminations(game: Node) -> void:
	var rules = game.elimination_rules
	while seen_eliminated < rules.eliminated.size():
		seen_eliminated += 1
		var speed := _leader_speed(game) * 0.85
		_open("elimination", "OMNIUM_HL_ELIMINATION", seen_eliminated, game.clock - ELIMINATION_WINDOW_M / speed, game.clock + ELIMINATION_AFTER_S)

func _open(kind: String, label_key: String, label_arg: Variant, start: float, end: float) -> void:
	clips.append({"kind": kind, "label_key": label_key, "label_arg": label_arg, "start": maxf(0.0, start), "end": end})

## Zet alle stukken op schijf. Het einde van "laatste ronden"-stukken is het einde van de koers.
func flush(game: Node) -> Array[Dictionary]:
	if flushed: return saved
	flushed = true
	var end_clock := float(game.clock) + FINISH_AFTER_S
	for clip in clips:
		if float(clip.end) < 0.0: clip.end = float(game.clock)
		clip.end = minf(float(clip.end), end_clock)
	var number := 0
	for clip in clips:
		var first := _frame_at(float(clip.start))
		var last := _frame_at(float(clip.end))
		if last - first < HZ: continue
		number += 1
		var id := "%s_%02d_%s" % [key, number, clip.kind]
		if _write(id, clip, first, last, game):
			saved.append({"id": id, "kind": clip.kind, "label_key": clip.label_key, "label_arg": clip.label_arg,
				"start_s": snappedf(float(clip.start), 0.01), "end_s": snappedf(float(clip.end), 0.01)})
	_write_index()
	frames = PackedFloat32Array()
	frame_count = 0
	clips.clear()
	return saved

func _frame_at(seconds: float) -> int:
	if frame_count == 0: return 0
	var stride := 1 + FIELDS * rider_count
	var index := clampi(floori(seconds * HZ), 0, frame_count - 1)
	while index > 0 and frames[index * stride] > seconds: index -= 1
	while index < frame_count - 1 and frames[(index + 1) * stride] <= seconds: index += 1
	return index

func _write(id: String, clip: Dictionary, first: int, last: int, game: Node) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIRECTORY)) != OK: return false
	var stride := 1 + FIELDS * rider_count
	var riders: Array[Dictionary] = []
	for i in range(rider_count):
		var identity: Dictionary = game.rider_identities[i]
		riders.append(identity.duplicate(true))
	# Tijdstip van afvallen per renner (-1: nog in koers), zodat de herhaling hem na het uitrollen van de baan haalt.
	var out: Array[float] = []
	for i in range(rider_count):
		out.append(float(game.finish_times[i]) if discipline == "elimination" and i in game.elimination_rules.eliminated else -1.0)
	var header := {"version": VERSION, "kind": clip.kind, "label_key": clip.label_key, "label_arg": clip.label_arg,
		"discipline": discipline, "venue": game.venue.id, "lap_length_m": game.LAP, "hz": HZ, "stride": stride,
		"riders": riders, "out": out, "laps": game.race_laps, "start_s": clip.start, "end_s": clip.end}
	var path := DIRECTORY.path_join(id + ".clip")
	var file := FileAccess.open_compressed(path + ".tmp", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if file == null: return false
	file.store_line(JSON.stringify(header))
	var slice := frames.slice(first * stride, (last + 1) * stride)
	file.store_32(slice.size())
	file.store_buffer(slice.to_byte_array())
	file.close()
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

func _write_index() -> void:
	if saved.is_empty(): return
	var file := FileAccess.open(DIRECTORY.path_join(key + ".json"), FileAccess.WRITE)
	if file == null: return
	file.store_string(JSON.stringify({"version": VERSION, "discipline": discipline, "clips": saved}))
	file.close()

## Leest één opname: {header, frames} of leeg als het bestand ontbreekt of niet klopt.
static func read(id: String) -> Dictionary:
	if id != sanitize(id): return {}
	var file := FileAccess.open_compressed(DIRECTORY.path_join(id + ".clip"), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null: return {}
	var header: Variant = JSON.parse_string(file.get_line())
	if not header is Dictionary or header.get("version") != VERSION or not header.get("riders") is Array: return {}
	var stride := int(header.get("stride", 0))
	var size := int(file.get_32())
	if stride < 4 or size < stride * 2 or size % stride != 0 or size > MAX_FRAMES * stride: return {}
	var data := file.get_buffer(size * 4).to_float32_array()
	if data.size() != size or stride != 1 + FIELDS * header.riders.size(): return {}
	return {"header": header, "frames": data}

## Alle opnames van één onderdeel, of leeg als er geen zijn.
static func index_of(race_key: String) -> Array:
	var file := FileAccess.open(DIRECTORY.path_join(sanitize(race_key) + ".json"), FileAccess.READ)
	if file == null: return []
	var data: Variant = JSON.parse_string(file.get_as_text())
	return data.get("clips", []) if data is Dictionary else []

## Verwijdert alle opnames van een omnium (alle onderdelen), bv. bij het opruimen van oude tornooien.
static func delete_for(tournament_id: String) -> int:
	var prefix := sanitize(tournament_id) + "_"
	var removed := 0
	var directory := DirAccess.open(DIRECTORY)
	if directory == null: return 0
	for name in directory.get_files():
		if name.begins_with(prefix) and (name.ends_with(".clip") or name.ends_with(".json")):
			if directory.remove(name) == OK: removed += 1
	return removed
