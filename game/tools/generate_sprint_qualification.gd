extends SceneTree
## godot --headless --path game --script res://tools/generate_sprint_qualification.gd

const Catalog := preload("res://rider_catalog.gd")
const Qualification := preload("res://sprint_tournament/sprint_qualification.gd")
const Simulation := preload("res://sprint_tournament/qualification_simulation.gd")
const Venues := preload("res://venues/venue_catalog.gd")
const DISCIPLINES := ["flying_200", "flying_lap"]

func _initialize() -> void:
	call_deferred("_generate")

func _generate() -> void:
	var cfg := ConfigFile.new()
	var error := Catalog.read_config("res://config/riders_config.example.cfg", cfg)
	if not error.is_empty():
		push_error(error)
		quit(1)
		return
	var riders := Catalog.entries(cfg).filter(func(rider: Dictionary) -> bool: return rider.slot in range(100, 201))
	var simulation := Simulation.new()
	root.add_child(simulation)
	var artifact := {"version": Qualification.VERSION, "reference_strength": Qualification.REFERENCE_STRENGTH, "riders": {}, "calibration": {}}
	var samples := 0
	for venue: String in Venues.available_ids():
		artifact.calibration[venue] = {}
		for discipline: String in DISCIPLINES:
			for rider in riders:
				var reference := simulation.measure(rider, venue, discipline)
				if reference.is_empty():
					push_error("Qualification failed: %s %s %s" % [rider.id, venue, discipline])
					quit(1)
					return
				reference.fingerprint = Qualification.fingerprint(rider, venue, discipline)
				if not artifact.riders.has(rider.id):
					artifact.riders[rider.id] = {}
				if not artifact.riders[rider.id].has(venue):
					artifact.riders[rider.id][venue] = {}
				artifact.riders[rider.id][venue][discipline] = reference
				samples += 1
			artifact.calibration[venue][discipline] = _calibrate(simulation, artifact.riders, venue, discipline)
			print(venue, " ", discipline, " measured ", riders.size(), " (total ", samples, ")")
	var file := FileAccess.open(Qualification.BASICS_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Could not write " + Qualification.BASICS_PATH)
		quit(1)
		return
	file.store_string(JSON.stringify(artifact, "\t") + "\n")
	file.close()
	simulation.queue_free()
	quit()

func _calibrate(simulation: Node, references: Dictionary, venue: String, discipline: String) -> float:
	var numerator := 0.0
	var denominator := 0.0
	var observations := []
	# One rider per profile and gender, stratified across power levels.
	var cfg := ConfigFile.new()
	Catalog.read_config("res://config/riders_config.example.cfg", cfg)
	var riders := Catalog.entries(cfg).filter(func(rider: Dictionary) -> bool: return rider.slot in range(100, 201))
	for category in ["men", "women"]:
		for profile in [1, 2, 3]:
			var group := riders.filter(func(rider: Dictionary) -> bool: return rider.profile == profile and rider.category == category)
			var rider: Dictionary = group[group.size() / 2]
			var baseline := float(references[rider.id][venue][discipline].ms)
			for pair in [[40.0, 1.0], [80.0, 1.0], [120.0, 1.0], [100.0, 0.975], [100.0, 1.025]]:
				var result: Dictionary = simulation.measure(rider, venue, discipline, pair[0], pair[1])
				if result.is_empty():
					continue
				var x := log(pair[0] / 100.0 * pair[1])
				var y := log(float(result.ms) / baseline)
				numerator -= x * y
				denominator += x * x
				observations.append([baseline, x, float(result.ms)])
	var exponent := numerator / denominator if denominator > 0 else 1.0 / 3.0
	var worst := 0.0
	for row in observations:
		worst = maxf(worst, absf(row[0] * exp(-exponent * row[1]) / row[2] - 1.0))
	print("  calibration exponent %.5f, max relative time error %.2f%% over %d samples" % [exponent, worst * 100.0, observations.size()])
	return snappedf(exponent, 0.00001)
