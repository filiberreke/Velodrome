extends SceneTree
## godot --headless --path game --script res://tools/analyze_standing_tactics.gd
## Reads the bundled standing-start base times (sprint_qualification.json, regenerate it first) and
## reports per rider type, venue and distance how often a start sprint beats one constant effort
## and by how much. The per-rider rows go to user://standing_tactics.csv.

const Catalog := preload("res://rider_catalog.gd")
const Qualification := preload("res://sprint_tournament/sprint_qualification.gd")
const PROFILES := ["", "time trialist", "sprinter", "attacker"]
const DISCIPLINES := ["standing_1000", "standing_4000"]

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var times := Qualification.new()
	times.load_times()
	var cfg := ConfigFile.new()
	var error := Catalog.read_config("res://config/riders_config.example.cfg", cfg)
	if not error.is_empty():
		push_error(error)
		quit(1)
		return
	var riders := {}
	for rider in Catalog.entries(cfg): riders[rider.id] = rider
	var rows := PackedStringArray(["rider,profile,category,venue,discipline,tactic,constant_s,start_sprint_s,gain_percent"])
	var groups := {}
	for id: String in times.basics.get("riders", {}):
		if not riders.has(id): continue
		var rider: Dictionary = riders[id]
		for venue: String in times.basics.riders[id]:
			for discipline: String in DISCIPLINES:
				var reference: Dictionary = times.basics.riders[id][venue].get(discipline, {})
				if not reference.has("tactic"): continue
				var constant := float(reference.constant_ms) / 1000.0
				var sprint := float(reference.start_sprint_ms) / 1000.0
				var gain := (constant - sprint) / constant * 100.0 if sprint > 0.0 and constant > 0.0 else 0.0
				rows.append("%s,%s,%s,%s,%s,%s,%.3f,%.3f,%.2f" % [id, PROFILES[int(rider.profile)], rider.category, venue, discipline, reference.tactic, constant, sprint, gain])
				var key := "%s | %s | %s" % [PROFILES[int(rider.profile)], venue, discipline]
				var group: Dictionary = groups.get(key, {"n": 0, "wins": 0, "gain_sum": 0.0, "gain_max": 0.0})
				group.n += 1
				if reference.tactic == "start_sprint":
					group.wins += 1
					group.gain_sum += gain
					group.gain_max = maxf(group.gain_max, gain)
				groups[key] = group
	if groups.is_empty():
		push_error("No standing-start data: run generate_sprint_qualification.gd first")
		quit(1)
		return
	var keys := groups.keys()
	keys.sort()
	for key: String in keys:
		var group: Dictionary = groups[key]
		print("%s: start sprint faster for %d of %d riders; mean gain %.2f%%, max %.2f%%" % [key, group.wins, group.n, group.gain_sum / maxf(1.0, group.wins), group.gain_max])
	var file := FileAccess.open("user://standing_tactics.csv", FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(rows) + "\n")
		file.close()
		print("Per-rider rows: ", ProjectSettings.globalize_path("user://standing_tactics.csv"))
	quit()
