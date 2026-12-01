extends SceneTree
class Game extends "res://main.gd":
	func _now_s() -> float: return 100.0
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
class FakeTrainer extends "res://trainer_control.gd":
	func tick(enabled: bool, _grade: float, _aero: float, now: float, _target: int = 0, _push_grade: float = 0.0, _push_seconds: float = 0.0) -> void:
		enabled_before = enabled; owned = enabled; last_response = now; phase = "ACTIVE" if enabled else "IDLE"
		state = {"mode":"SIM" if enabled else "RELEASED","desired_mode":"SIM","udp_owned":enabled,"release_confirmed":not enabled}
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var uploads := root.get_node("ActivityUploads")
	var original: String = uploads.store.folder
	uploads.store.folder = "user://training_save_sources_%d" % Time.get_ticks_usec()
	var history := preload("res://training_store.gd").new()
	var samples: Array[Dictionary] = [{"time_s":0,"distance_m":0,"power_w":150,"game_speed_kmh":30}, {"time_s":10,"distance_m":90,"power_w":200,"game_speed_kmh":35}]
	for kind in ["derny", "free_ride", "flying_start", "take_lap", "madison", "ftp_test", "erg_workout"]:
		for source in ["keyboard", "virtual", "physical"]:
			var id: String = kind + "_" + source
			var activity := {"version":1,"id":id,"kind":kind,"title":kind,"started_unix":1730000000,"samples":samples,"demo":source == "keyboard","trainer_virtual":source == "virtual","power_source":"physical" if source == "physical" else "manual","final":false}
			if source == "keyboard":
				check(not history.save(activity), "Keyboard %s is excluded even through training history" % kind)
				check(uploads.store.load_activity(id).is_empty(), "Keyboard %s creates no archive files" % kind)
				continue
			check(history.save(activity), "%s %s checkpoint saves" % [source,kind])
			check(not FileAccess.file_exists(uploads.store.path(id,"fit")), "Checkpoint has no final FIT")
			activity.final = true
			check(history.save(activity), "%s %s final saves under the same ID" % [source,kind])
			var saved: Dictionary = history.load_activity(id)
			check(saved.get("final",false) and saved.get("samples",[]).size() == 2, "Final training survives reload with samples")
			check(saved.get("status") == ("pending" if source == "physical" else "unavailable"), "Virtual rides stay local; physical rides retain upload eligibility")
			check(FileAccess.file_exists(uploads.store.path(id,"fit")), "Saved trainer ride has an exportable FIT")
	check(history.recent(0).size() == 14, "History includes both trainer sources and excludes keyboard demos")
	var scene := preload("res://derny_environment.gd").new()
	scene.session = preload("res://derny_session.gd").new()
	scene.store = history
	scene.demo = true
	scene.activity = {"id":"keyboard_derny_stop","kind":"derny","demo":true}
	scene.samples = samples
	scene._persist(true)
	check(uploads.store.load_activity("keyboard_derny_stop").is_empty(), "Stopping a keyboard derny session never saves")
	check(not scene.saved_final and not scene.save_status.begins_with("Opslaan mislukt"), "Keyboard result does not report a save failure")
	scene.activity = {}; scene.free()
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	game.trainer_control.close()
	game.trainer_control = FakeTrainer.new()
	for source in ["keyboard", "virtual", "physical"]:
		game.trainer_seen = source != "keyboard"
		if game.trainer_seen:
			game._process_bridge_packet({"type":"telemetry","valid":true,"power_w":150.0,"speed_kmh":25.0,"cadence_rpm":85.0,"power_sample_id":1 if source == "virtual" else 2,"power_age_s":0.0,"virtual":source == "virtual"})
		game.setup_panel.show_derny()
		game.setup_panel.derny_page.begin()
		var environment = game.piste_training
		check(environment != null and environment.active, "%s derny starts through the actual menu" % source)
		if environment == null or not environment.active: continue
		environment.advance(1.1)
		environment.advance(1.1)
		var id: String = environment.activity.id
		game.setup_panel.derny_page.finish("Handmatig gestopt")
		var saved: Dictionary = history.load_activity(id)
		check(saved.is_empty() == (source == "keyboard"), "%s derny stop follows the requested save policy" % source)
		if source != "keyboard":
			check(saved.get("final",false) and saved.get("samples",[]).size() >= 2, "Stopped trainer ride reloads measurements")
			check(saved.get("trainer_virtual",false) == (source == "virtual"), "Actual bridge source reaches archive")
	game.free()
	var reopened := preload("res://activity_store.gd").new()
	reopened.folder = uploads.store.folder
	check(reopened.all().size() == 16, "Trainer archive survives a fresh store instance")
	var directory := DirAccess.open(uploads.store.folder)
	for filename in directory.get_files(): directory.remove(filename)
	DirAccess.remove_absolute(uploads.store.folder)
	uploads.store.folder = original
	print("TRAINING_SAVE_SOURCES failures=",failures)
	quit(1 if failures else 0)
