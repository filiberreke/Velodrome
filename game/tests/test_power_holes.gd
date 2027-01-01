extends SceneTree
## A trainer that skips a measurement every few seconds still gives records, and a FIT without holes.
const Metrics := preload("res://activity_metrics.gd")
const Analysis := preload("res://ride_analysis.gd")
const Fit := preload("res://fit_export.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

## One measurement a second; `held` = seconds without one, as the race writes them.
func ride(seconds: int, held: Callable, watts: Callable) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for at in range(seconds + 1):
		if held.call(at): rows.append({"time_s": float(at), "distance_m": 10.0 * at, "game_speed_kmh": 36.0, "power_held": true})
		else: rows.append({"time_s": float(at), "distance_m": 10.0 * at, "game_speed_kmh": 36.0, "power_w": watts.call(at), "cadence_rpm": 90.0, "heart_rate_bpm": 150, "power_virtual": false})
	return rows

func _initialize() -> void:
	var steady := func(_at: int) -> float: return 250.0
	var never := func(_at: int) -> bool: return false
	var often := func(at: int) -> bool: return at % 4 == 2 or at % 30 in [10, 11]
	var clean := ride(1200, never, steady)
	var points := ride(1200, often, steady)
	check(is_same(Metrics.filled(clean), clean), "A complete ride stays as it is")
	var best := Metrics.best_average_power(points, Analysis.WINDOWS)
	for window in [5, 60, 300, 1200]: check(is_equal_approx(best.get(str(window), -1.0), 250.0), "Record over %d s (%s)" % [window, best.get(str(window))])
	var entry := {"kind": "race", "duration_s": 1200.0, "power_source": "mixed", "control_mode": "trainer", "analysis_references": {"ftp_w": 250.0, "weight_kg": 75.0, "hr_max_bpm": 190}}
	var data := Analysis.calculate(entry, points)
	check(is_equal_approx(data.get("np", 0.0), 250.0) and data.has("tss") and is_equal_approx(data.power_covered, 1200.0), "Normalised power and TSS over the whole ride")
	check(points[2].get("power_held", false) and not points[2].has("power_w"), "The recording itself does not change")
	# Never more than was measured around the hole.
	var peak := ride(20, func(at): return at in [9, 10, 11], func(at): return 900.0 if at == 8 else 300.0)
	var rows := Metrics.filled(peak)
	check(rows.size() == peak.size() and rows[10].power_w == 600.0 and rows[10].power_filled and rows[10].cadence_rpm == 90.0 and rows[10].heart_rate_bpm == 150, "In between the measurements on either side (%s)" % str(rows[10]))
	check(Metrics.best_average_power(peak, [1])["1"] == 900.0, "A hole never sets a peak of its own")
	# A real dropout is not effort.
	var gone := ride(200, func(at): return at > 90 and at < 96, steady)
	check(not Metrics.best_average_power(gone, [120]).has("120") and Metrics.best_average_power(gone, [90]).has("90"), "Six seconds without a measurement interrupt the record")
	var mixed := ride(20, func(at): return at == 10, steady)
	for i in range(11, 21): mixed[i].power_virtual = true
	check(not Metrics.best_average_power(mixed, [15]).has("15"), "Not between a real and a simulated trainer")
	# Rows that are missing altogether, as in a FIT of an older ride.
	var sparse := ride(60, never, steady)
	for at in [40, 39, 38, 20]: sparse.remove_at(at)
	check(is_equal_approx(Metrics.best_average_power(sparse, [60]).get("60", -1.0), 250.0) and Metrics.filled(sparse).size() >= 59, "Missing seconds are added")
	var path := "user://test_power_holes.fit"
	var file := FileAccess.open(path, FileAccess.WRITE); file.store_buffer(Fit.build(points, 1767100000, false)); file.close()
	var read := Metrics.fit_samples(path)
	check(read.size() == 1201 and read.all(func(row): return row.get("power_w", -1) == 250 and row.get("cadence_rpm") == 90 and row.get("heart_rate_bpm") == 150), "The FIT has power, cadence and heart rate in every second")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for argument in OS.get_cmdline_user_args(): # godot --headless --script ... -- ride.fit
		var samples := Metrics.fit_samples(argument)
		var after := Metrics.best_average_power(samples, Analysis.WINDOWS)
		print("RIDE %d rows, %d without power -> %d" % [samples.size(), samples.filter(func(row): return not row.has("power_w")).size(), Metrics.filled(samples).filter(func(row): return not row.has("power_w")).size()])
		print("RECORDS ", after)
	print("POWER_HOLES_OK" if failures == 0 else "POWER_HOLES_FAILED %d" % failures)
	quit(failures)
