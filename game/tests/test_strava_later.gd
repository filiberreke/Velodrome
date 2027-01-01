extends SceneTree
## A sprint tournament ridden before Strava was connected can still be uploaded afterwards: on the
## same computer, after a restart, and from another computer that received the ride.
const Session := preload("res://sprint_tournament/sprint_session.gd")
const Actions := preload("res://activity_actions.gd")
const Ride := preload("res://atproto_ride.gd")
class Strava extends "res://strava_client.gd":
	var connected := false
	var asked := 0
	var posted: Array[String] = []
	func _ready() -> void: pass
	func has_account() -> bool: return connected
	func reconnect() -> void: asked += 1
	func load_profile_tokens() -> void: pass
	func archive_step(entry: Dictionary, _path: String, checkpoint: Callable) -> void:
		posted.append(str(entry.id))
		entry.status = "uploaded"; entry.activity_id = "123"
		checkpoint.call(entry)
class Rider extends Node:
	var trainer_seen := true
	var connected := true
	var trainer_ready := true
	var trainer_virtual := false
	var watts := 200.0
	var cadence := 90.0
	var trainer_speed_kmh := 30.0
	var trainer_heart_rate_bpm = 140
	var speeds := [8.0]
	func _power_hold_active() -> bool: return false
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error(message)

func ride_session(uploads: Node) -> String:
	var session := Session.new()
	session.path = "user://test_strava_later/session.json"
	var rider := Rider.new()
	session.begin({"id": "0123456789abcdef0123456789abcdef", "player": "me", "entrants": {"me": {"name": "Tim"}}, "setup": {"venue": "velodrome"}}, rider)
	for i in 30: session.tick(rider, 1.0, false)
	rider.free()
	return session.finish(uploads)

func buttons(uploads: Node, id: String) -> HBoxContainer:
	var row := Actions.new()
	row.activity_id = id
	root.add_child(row)
	row.uploads = uploads
	row._refresh()
	return row

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var uploads := root.get_node("ActivityUploads")
	uploads.set_process(false)
	uploads.store.folder = "user://test_strava_later/%d" % Time.get_ticks_usec()
	uploads.auto_upload = false
	uploads.client.free()
	var strava := Strava.new(); uploads.add_child(strava); uploads.client = strava
	var said: Array[String] = []
	uploads.status_changed.connect(func(message: String): said.append(message))
	# 1. Leaving the tournament without Strava: nothing is sent, nothing is lost.
	var id := ride_session(uploads)
	check(not id.is_empty(), "The session is saved")
	uploads.request_upload(id)
	await uploads._run_next()
	check(strava.posted.is_empty() and uploads.store.load_activity(id).get("manual_upload", false), "It waits for an account")
	var row := buttons(uploads, id)
	check(row.upload.visible and not row.upload.disabled, "And can be asked for again")
	check(row.status.text == tr("ACTIVITY_WAITS_FOR_ACCOUNT"), "The ride says what is missing (%s)" % row.status.text)
	var asked := strava.asked
	row.upload.pressed.emit()
	check(strava.asked == asked + 1, "Asking again opens the way to connect")
	# 2. Connected later: it goes by itself, also after a restart.
	uploads.manual.clear()
	strava.connected = true
	await uploads._run_next()
	check(strava.posted == [id] and uploads.store.load_activity(id).status == "uploaded", "Uploaded as soon as there is an account")
	# 3. A ride that was never asked for.
	var later := ride_session(uploads)
	row.activity_id = later; row._refresh()
	check(row.upload.visible and not row.upload.disabled, "A session from before can be uploaded by hand")
	# 4. The copy on another computer.
	var original: Dictionary = uploads.store.load_activity(later)
	var copy := Ride.decode(JSON.parse_string(JSON.stringify(Ride.encode(original))))
	uploads.store.synced_folder = uploads.store.folder.path_join("synced")
	check(uploads.store.save(copy), "The copy is stored")
	DirAccess.copy_absolute(ProjectSettings.globalize_path(uploads.store.path(later, "fit")), ProjectSettings.globalize_path(uploads.store.path(copy.id, "fit")))
	row.activity_id = copy.id; row._refresh()
	check(row.upload.visible and not row.upload.disabled, "The copy offers the upload as well")
	uploads.auto_upload = true
	strava.posted.clear()
	uploads.store.indexed_folder = ""
	await uploads._run_next()
	check(not strava.posted.has(copy.id), "But never goes by itself")
	strava.posted.clear()
	row.upload.pressed.emit()
	await uploads._run_next()
	check(strava.posted == [copy.id] and uploads.store.load_activity(copy.id).status == "uploaded", "Only when asked (%s)" % str(strava.posted))
	check(not str(uploads.store.load_activity(copy.id).title).is_empty(), "With a title")
	row._refresh()
	check(not row.upload.visible and row.view.visible, "Then it links to Strava")
	print("STRAVA_LATER_OK" if failures == 0 else "STRAVA_LATER_FAILED %d" % failures)
	quit(failures)
