extends SceneTree
## godot --headless --path game --script res://tools/generate_rider_time_records.gd
## Calculates the time records of every rider in the example catalogue (per venue: lap, 200 m,
## 1 km, 4 km at 100 % difficulty and the best daily form) and writes them into
## config/riders_config.example.cfg. Run generate_sprint_qualification.gd first so the base times
## are bundled; missing base times are measured here and cached locally.

const Catalog := preload("res://rider_catalog.gd")
const TimeRecords := preload("res://rider_time_records.gd")
const Simulation := preload("res://sprint_tournament/qualification_simulation.gd")
const PATH := "res://config/riders_config.example.cfg"

func _initialize() -> void:
	call_deferred("_generate")

func _generate() -> void:
	var cfg := ConfigFile.new()
	var error := Catalog.read_config(PATH, cfg)
	if not error.is_empty():
		push_error(error)
		quit(1)
		return
	var simulation := Simulation.new()
	root.add_child(simulation)
	var records := {}
	for rider in Catalog.entries(cfg):
		var values := TimeRecords.calculate(rider, simulation.measure)
		if values.size() != Catalog.TIME_RECORD_KEYS.size():
			push_error("Records failed: " + rider.id)
			quit(1)
			return
		records["rider_%02d" % rider.slot] = values
		print(rider.id, " ", values)
	var original := FileAccess.get_file_as_string(PATH)
	var windows := original.contains("\r\n")
	var output := PackedStringArray()
	var section := ""
	for line in original.replace("\r\n", "\n").split("\n"):
		var trimmed := line.strip_edges()
		if trimmed.begins_with("["):
			section = trimmed.trim_prefix("[").trim_suffix("]")
		elif records.has(section) and trimmed.get_slice("=", 0).strip_edges() in Catalog.TIME_RECORD_KEYS:
			continue
		output.append(line)
		if records.has(section) and trimmed.begins_with("id="):
			for key: String in Catalog.TIME_RECORD_KEYS:
				output.append("%s=%s" % [key, String.num(records[section][key], 3)])
	var text := "\n".join(output)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write " + PATH)
		quit(1)
		return
	file.store_string(text.replace("\n", "\r\n") if windows else text)
	file.close()
	simulation.queue_free()
	quit()
