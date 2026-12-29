extends SceneTree
class Game extends "res://main.gd":
	func _ready() -> void: set_physics_process(false)
	func _save_recording(_reason: String) -> void: pass
class Transport extends "res://strava_client.gd":
	var requests: Array[Dictionary] = []
	func _ready() -> void: pass
	func has_account() -> bool: return true
	func _save_tokens(_data: Dictionary) -> void: pass
	func _http(method: int, url: String, _headers: PackedStringArray, payload: PackedByteArray) -> Dictionary:
		requests.append({"method":method,"url":url,"payload":payload})
		if url == TOKEN_URL: return {"ok":true,"data":{"access_token":"fixture"}}
		return {"ok":true,"data":{"activity_id":12345,"error":null}}
var failures := 0
var status := ""
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var uploads := root.get_node("ActivityUploads")
	uploads.set_process(false)
	var original_folder: String = uploads.store.folder
	var original_client: Node = uploads.client
	var original_auto: bool = uploads.auto_upload
	uploads.store.folder = "user://training_upload_%d" % Time.get_ticks_usec()
	var client := Transport.new(); root.add_child(client); uploads.client = client
	uploads.status_changed.connect(func(message): status = message)
	var history := preload("res://training_store.gd").new()
	var samples: Array[Dictionary] = [{"time_s":0,"distance_m":0,"power_w":150,"game_speed_kmh":30},{"time_s":10,"distance_m":90,"power_w":200,"game_speed_kmh":35}]
	var activity := {"version":1,"id":"saved_virtual_derny","kind":"derny","title":"Dernytraining","started_unix":1730000000,"samples":samples,"demo":false,"trainer_virtual":true,"power_source":"manual","final":true}
	check(history.save(activity), "Existing virtual derny is saved locally")
	var saved: Dictionary = history.load_activity(activity.id)
	check(saved.status == "pending", "A virtual trainer ride enters the same queue as a physical trainer ride")
	var fit := FileAccess.get_file_as_bytes(uploads.store.path(activity.id,"fit"))
	uploads.auto_upload = true
	await uploads._run_next()
	check(history.load_activity(activity.id).status == "uploaded", "A virtual trainer ride uploads when Strava auto-upload is enabled")
	check(client.requests.size() == 2 and client.requests[-1].url == client.UPLOAD_URL, "Strava receives the token and original FIT")
	check(FileAccess.get_file_as_bytes(uploads.store.path(activity.id,"fit")) == fit, "Upload keeps the original FIT")
	uploads.auto_upload = false
	activity.id = "manual_virtual_derny"
	check(history.save(activity), "Save a second virtual trainer ride for the manual route")
	saved = history.load_activity(activity.id)
	var game := Game.new(); root.add_child(game)
	var page := preload("res://derny_training.gd").new(); root.add_child(page)
	page.upload_requested.connect(game._upload_training)
	uploads.status_changed.connect(func(message): page.upload_status = message)
	page.show_activity(saved)
	var button: Button = page.report.actions.upload
	check(button.visible and not button.disabled and not page.upload_button.visible, "Saved derny offers one upload button")
	button.pressed.emit()
	check(uploads.manual.has(activity.id), "Actual derny button queues existing virtual ride")
	check(page.upload_status == tr("ACTIVITY_UPLOAD_QUEUED"), "Button immediately shows queue feedback")
	check(uploads.store.load_activity(activity.id).manual_upload, "Explicit upload request persists")
	button.pressed.emit()
	check(uploads.manual.size() == 1, "Repeated clicks enqueue only once")
	await uploads._run_next()
	check(uploads.store.load_activity(activity.id).status == "uploaded", "Manual upload completes with auto-upload disabled")
	check(client.requests.size() == 4 and client.requests[-1].url == client.UPLOAD_URL, "Manual upload uses the same Strava transport")
	var local_copy := activity.duplicate(); local_copy.id = "actions_virtual_derny"
	check(history.save(local_copy), "Create second saved ride for shared history controls")
	var actions := preload("res://activity_actions.gd").new(); actions.activity_id = local_copy.id; root.add_child(actions)
	check(actions.upload.visible, "History controls expose manual upload for saved virtual FIT")
	check(actions.status.text == tr("ACTIVITY_PENDING"), "Uploadable local FIT does not claim upload is unavailable")
	actions.upload.pressed.emit()
	check(uploads.manual.has(local_copy.id), "History upload control queues same manual upload route")
	await uploads._run_next()
	check(actions.view.visible and not actions.upload.visible, "History controls show completed Strava link")
	uploads.request_upload("missing")
	check(status == tr("ACTIVITY_NO_DATA"), "Missing FIT reports a visible reason")
	local_copy.id = "checkpoint"; local_copy.final = false
	check(history.save(local_copy), "Checkpoint saves")
	uploads.request_upload(local_copy.id)
	check(not uploads.manual.has(local_copy.id), "Unfinished checkpoint cannot upload")
	local_copy.id = "keyboard"; local_copy.demo = true
	check(not history.save(local_copy), "Keyboard demo remains excluded")
	actions.free(); page.free(); game.free(); client.free()
	var directory := DirAccess.open(uploads.store.folder)
	for filename in directory.get_files(): directory.remove(filename)
	DirAccess.remove_absolute(uploads.store.folder)
	uploads.store.folder = original_folder; uploads.client = original_client; uploads.auto_upload = original_auto
	print("TRAINING_STRAVA_UPLOAD failures=",failures)
	quit(1 if failures else 0)
