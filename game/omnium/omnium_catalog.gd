extends RefCounted
const Catalog := preload("res://rider_catalog.gd")
const Countries := preload("res://rennersboxen/race_countries.gd")
const CatalogStore := preload("res://rider_catalog_store.gd")
var store: CatalogStore
var entries: Array[Dictionary] = []
var error := ""

func load_catalog() -> bool:
	entries.clear()
	var config: ConfigFile
	if store == null:
		config = ConfigFile.new()
		error = Catalog.load_config(config)
	else:
		store.ensure_loaded()
		config = store.config
		error = store.error
	if not error.is_empty(): return false
	entries.append_array(Catalog.entries(config))
	return true

func candidates(lineup: Array, category: String = "mixed", replacing: int = -1) -> Array[Dictionary]:
	var countries := {}; var ids := {}
	for i in range(lineup.size()):
		if i == replacing: continue
		countries[String(lineup[i].country)] = true
		ids[String(lineup[i].id)] = true
	var result: Array[Dictionary] = []
	for entry in entries:
		if category != "mixed" and entry.category != category: continue
		if not countries.has(entry.country) and not ids.has(entry.id): result.append(entry.duplicate(true))
	return result

func available_count(player: Dictionary, category: String) -> int:
	var countries := {}
	for entry in candidates([player], category):
		if int(entry.get("slot", 0)) not in range(1, 14):
			countries[entry.country] = true
	return mini(24, 1 + countries.size())

func generate(player: Dictionary, count: int, category: String, rng: RandomNumberGenerator, random: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if count < 8 or count > 24 or category not in ["men", "women", "mixed"]: return result
	var human := player.duplicate(true)
	human["is_player"] = true
	if String(human.get("id", "")).is_empty() or Countries.valid_country(String(human.get("country", ""))).is_empty(): return result
	result.append(human)
	var counts := {"men": 0, "women": 0}
	while result.size() < count:
		var available := candidates(result, category)
		available = available.filter(func(entry: Dictionary) -> bool: return int(entry.get("slot", 0)) not in range(1, 14))
		if available.is_empty(): return []
		if category == "mixed" and counts.men != counts.women:
			var wanted := "men" if counts.men < counts.women else "women"
			var preferred := available.filter(func(entry: Dictionary) -> bool: return entry.category == wanted)
			if not preferred.is_empty():
				available = preferred
		if not random:
			available.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return String(a.id) < String(b.id) if a.cp_w == b.cp_w else a.cp_w > b.cp_w)
		var rider := available[rng.randi_range(0, available.size() - 1) if random else 0]
		result.append(rider)
		counts[rider.category] += 1
	return result
