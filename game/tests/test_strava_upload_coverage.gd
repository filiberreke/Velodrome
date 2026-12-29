extends SceneTree
class Game extends "res://main.gd":
	func _ready() -> void: set_physics_process(false)
	# Fixtures represent completed recordings; exercise the real upload entry point.
	func _archive_completed_ride() -> void: pass
	func _save_recording(_reason: String) -> void: pass
class Transport extends "res://strava_client.gd":
	var posts := 0
	func _ready() -> void: pass
	func has_account() -> bool: return true
	func _save_tokens(_data: Dictionary) -> void: pass
	func _http(method: int, url: String, _headers: PackedStringArray, _payload: PackedByteArray) -> Dictionary:
		if url == TOKEN_URL: return {"ok":true,"data":{"access_token":"fixture"}}
		if method == HTTPClient.METHOD_POST: posts += 1
		return {"ok":true,"data":{"activity_id":12345,"error":null}}
var failures := 0
var cases := 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var uploads := root.get_node("ActivityUploads")
	uploads.set_process(false)
	var original_folder: String = uploads.store.folder
	var original_client: Node = uploads.client
	var original_auto: bool = uploads.auto_upload
	uploads.store.folder = "user://upload_coverage_%d" % Time.get_ticks_usec()
	uploads.auto_upload = false
	var client := Transport.new(); root.add_child(client); uploads.client = client
	var game := Game.new(); root.add_child(game)
	var menu := preload("res://race_menu.gd").new(); root.add_child(menu); menu.set_process(false)
	menu.training_upload_requested.connect(game._upload_training)
	var samples: Array[Dictionary] = [{"time_s":0,"distance_m":0,"power_w":150,"game_speed_kmh":30},{"time_s":10,"distance_m":90,"power_w":200,"game_speed_kmh":35}]
	for kind in ["derny","free_ride","flying_start","take_lap","madison","ftp_ramp","ftp_twenty","erg_workout"]:
		for source in ["physical","virtual","mixed"]:
			var id: String = kind + "_" + source
			var item := {"version":1,"id":id,"kind":"ftp_test" if kind.begins_with("ftp_") else kind,"title":kind,"started_unix":1730000000,"samples":samples,"final":true,"demo":false,"trainer_virtual":source == "virtual","power_source":"manual" if source == "virtual" else source}
			check(menu.training_store.save(item), "Save training " + id)
			var saved: Dictionary = menu.training_store.load_activity(id)
			check(menu.performance_page._status(saved) == tr("ACTIVITY_PENDING"), "Saved training list reports local availability " + id)
			var actions: Node
			if kind == "erg_workout":
				actions = preload("res://activity_actions.gd").new(); actions.activity_id = id; root.add_child(actions)
				check(actions.upload.visible, "Saved ERG exposes upload: " + id)
				actions.upload.pressed.emit()
			else:
				var page
				if kind == "derny": page = menu.derny_page; page.show_activity(saved)
				elif kind == "madison": page = menu.madison_page; page.show_activity(saved)
				elif kind.begins_with("ftp_"):
					page = menu.ftp_page; page.select_test(kind == "ftp_twenty")
					page.selected_activity = saved; page.activity_samples = samples
					page.test.phase = "RESULT"; page._refresh()
				else: page = menu.exercise_page; page.kind = kind; page.show_activity(saved)
				var button: Button = page.report.actions.upload if kind in ["derny", "free_ride"] else page.upload_button
				check(button.visible and not button.disabled, "Training offers upload: " + id)
				button.pressed.emit()
			check(uploads.manual.has(id), "Training button queues " + id)
			await uploads._run_next()
			check(uploads.store.load_activity(id).status == "uploaded", "Training uploads " + id)
			if actions != null: actions.free()
			cases += 1
	for mode in [0,1,2,3,4,5,6,7,8,9]:
		for source in ["physical","virtual","mixed"]:
			for omnium in ([false,true] if mode in [0,1,2,8] else [false]):
				var id := "race_%d_%s_%s" % [mode,source,str(omnium)]
				var metadata := {"id":id,"kind":"race","race_mode":mode,"title":"Original title","started_unix":1730000000,"power_source":"manual" if source == "virtual" else source,"trainer_virtual":source == "virtual","export_only":true,"fit_eligible":source == "physical","result_final":true}
				if omnium: metadata.omnium_id = "test_tournament"
				check(uploads.capture(metadata,samples) == id, "Save completed race " + id)
				game.ride_completed = true; game.ride_activity_saved = id
				game.strava_desired_title = "Chosen title " + id; game.strava_desired_description = "Chosen description"
				game._start_strava_upload()
				check(uploads.manual.has(id), "Result-screen upload queues " + id)
				await uploads._run_next()
				var saved: Dictionary = uploads.store.load_activity(id)
				check(saved.status == "uploaded" and saved.title == game.strava_desired_title, "Race uploads with chosen title " + id)
				cases += 1
	check(client.posts == cases, "Exactly one Strava upload per training/race fixture")
	menu.free(); game.free(); client.free()
	var directory := DirAccess.open(uploads.store.folder)
	for filename in directory.get_files(): directory.remove(filename)
	DirAccess.remove_absolute(uploads.store.folder)
	uploads.store.folder = original_folder; uploads.client = original_client; uploads.auto_upload = original_auto
	print("STRAVA_UPLOAD_COVERAGE cases=",cases," failures=",failures)
	quit(1 if failures else 0)
