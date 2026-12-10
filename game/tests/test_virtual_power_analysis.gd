extends SceneTree
const Analysis := preload("res://ride_analysis.gd")
const Metrics := preload("res://activity_metrics.gd")
class Training extends "res://ftp_training.gd":
	var clock := 0.0
	func now_s() -> float: return clock
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run")
func packet(id: int) -> Dictionary:
	return {"type":"telemetry","valid":true,"power_sample_id":id,"power_age_s":0.0,"power_w":250.0,"cadence_rpm":90.0,"speed_kmh":35.0,"virtual":true}
func run() -> void:
	var entry := {"power_source":"manual","trainer_virtual":true,"demo":false,"analysis_references":{"ftp_w":200},"duration_s":1200}
	check(Analysis.measured_power(entry), "Virtual trainer participates in power comparisons")
	check(not Analysis.measured_power({"power_source":"manual","demo":true}), "Keyboard demo excluded from comparisons")
	check(not Analysis.measured_power({"power_source":"mixed","trainer_virtual":true}), "Mixed or held power retains its existing quality checks")
	var samples: Array[Dictionary] = []
	for i in range(1201): samples.append({"time_s":i,"power_w":250.0})
	var data := Analysis.calculate(entry,samples)
	check(is_equal_approx(data.get("np",0),250.0) and data.has("tss") and data.has("power_zones"), "Virtual trainer receives FTP-based analysis")
	var curve := Metrics.best_average_power(samples, Analysis.WINDOWS)
	for seconds in [1,5,30,60,300,1200]:
		check(is_equal_approx(curve.get(str(seconds),0),250.0), "Virtual trainer supplies best %d-second power" % seconds)
	var uploads := root.get_node("ActivityUploads")
	var original: String = uploads.store.folder
	uploads.store.folder = "user://virtual_ftp_%d" % Time.get_ticks_usec()
	var page := Training.new()
	root.add_child(page); page.set_process(false)
	page.player_profile.path = uploads.store.folder.path_join("profile.cfg")
	page.player_profile.set_ftp(200,"test")
	page.select_test(true)
	page.receive(packet(0),0)
	page.begin()
	for i in range(1,1501):
		page.clock = float(i)
		page.receive(packet(i),page.clock)
		page._process(1.0)
	page._refresh()
	check(page.test.complete() and page.player_profile.ftp() == 238, "Virtual bridge completes twenty-minute FTP and saves 95 percent to player profile")
	var saved: Dictionary = preload("res://training_store.gd").new().load_activity(page.selected_activity.get("id",""))
	check(saved.get("trainer_virtual",false) and not saved.get("demo",true), "Virtual FTP result is archived as a trainer session")
	check(Analysis.measured_power(saved), "Saved virtual FTP result counts towards power records")
	page.free()
	var directory := DirAccess.open(uploads.store.folder)
	for filename in directory.get_files(): directory.remove(filename)
	DirAccess.remove_absolute(uploads.store.folder)
	uploads.store.folder = original
	print("VIRTUAL_POWER_ANALYSIS failures=",failures)
	quit(1 if failures else 0)
