extends RefCounted
## Ten fastest times per cobbled sector, per climb and per loop, with splits of the very best for
## the live gap. Lives in user://, which follows the player profile. Rides without a
## trainer keep a ranking of their own ("pc"), so a keyboard never beats real legs.
const PATH := "user://roubaix_tour.json"
const KEEP := 10
const SPLIT_M := 10.0
const SECTORS := ["crupelandt", "arbre", "arenberg", "kwaremont", "paterberg", "koppenberg", "nokere", "tiegem", "redoute", "rosier", "rosier_top", "stockeu", "faucons", "ambleve"]
const REGIONS := {"roubaix": ["crupelandt", "arbre", "arenberg"], "flanders": ["kwaremont", "paterberg", "koppenberg", "nokere", "tiegem"], "ardennes": ["redoute", "rosier", "rosier_top", "stockeu", "faucons", "ambleve"]}
const RIDES := ["city", "hell", "gent", "home", "ardennes", "luik", "doyenne", "valley", "flat", "hills"] ## Whole rides, from the track to the track; the last two per round.
var path := PATH
var data := {}

func _init(file := PATH) -> void:
	path = file
	refresh()

func refresh() -> void:
	data = {}
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate): continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(candidate))
		if parsed is Dictionary:
			data = parsed
			return

func save() -> bool:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var folder := DirAccess.open("user://")
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + ".bak"): folder.remove(path + ".bak")
		folder.rename(path, path + ".bak")
	return folder.rename(path + ".tmp", path) == OK

func _branch(names: Array) -> Dictionary:
	var here := data
	for key in names:
		if not here.get(key) is Dictionary: here[key] = {}
		here = here[key]
	return here

func times(mode: String, key: String) -> Array:
	var list: Variant = data.get("times", {}).get(mode, {}).get(key, [])
	return list if list is Array else []

func best(mode: String, key: String) -> float:
	var list := times(mode, key)
	return float(list[0].seconds) if not list.is_empty() else 0.0

## Adds a time and returns its place in the ranking; 0 = outside the first ten.
func add(mode: String, key: String, entry: Dictionary, splits := []) -> int:
	var seconds := float(entry.get("seconds", 0.0))
	if not is_finite(seconds) or seconds <= 0.0: return 0
	var list := times(mode, key).duplicate()
	var place := 0
	while place < list.size() and float(list[place].seconds) <= seconds: place += 1
	if place >= KEEP: return 0
	list.insert(place, entry)
	if list.size() > KEEP: list.resize(KEEP)
	_branch(["times", mode])[key] = list
	if place == 0: _branch(["splits", mode])[key] = splits
	return place + 1

## Time of the best ride after so many metres; negative when there is none yet.
func split(mode: String, key: String, metres: float) -> float:
	var list: Variant = data.get("splits", {}).get(mode, {}).get(key, [])
	if not list is Array or list.size() < 2: return -1.0
	var at := clampf(metres / SPLIT_M, 0.0, list.size() - 1.001)
	return lerpf(float(list[int(at)]), float(list[int(at) + 1]), at - int(at))

func has_times() -> bool:
	for mode in ["trainer", "pc"]:
		for key in SECTORS:
			if not times(mode, key).is_empty(): return true
	return false

func win(year: String, list := "wins") -> void:
	var wins := _branch([list])
	wins[year] = int(wins.get(year, 0)) + 1

## "2026" or "2026 (3×) · 2027"; empty without a victory.
func victories(list := "wins") -> String:
	var years := PackedStringArray()
	var wins: Dictionary = data.get(list, {})
	var keys := wins.keys()
	keys.sort()
	for year in keys: years.append(str(year) if int(wins[year]) < 2 else "%s (%d×)" % [year, int(wins[year])])
	return " · ".join(years)

static func clock(seconds: float) -> String:
	var text := "%d:%05.2f" % [int(seconds) / 60, fmod(seconds, 60.0)]
	return text.replace(".", ",") if TranslationServer.get_locale().begins_with("nl") else text

## Small print behind a time: a bidon helped, or it rained.
static func remarks(entry: Dictionary) -> String:
	return (" · bidon" if entry.get("bidon", false) else "") + (" · " + String(TranslationServer.translate("TOUR_WET")) if entry.get("wet", false) else "")

static func date(entry: Dictionary) -> String:
	var when := Time.get_datetime_dict_from_unix_time(int(entry.get("unix", 0)) + int(Time.get_time_zone_from_system().bias) * 60)
	return "%02d/%02d/%02d" % [when.day, when.month, when.year % 100]
