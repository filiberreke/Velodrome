extends HBoxContainer
## Shared saved-activity controls, also usable without an active race scene.
var activity_id := ""
var uploads: Node
var status: Label
var upload: Button
var export: Button
var view: Button
var share: Label
var sync_client: Node

func _ready() -> void:
	uploads = get_node("/root/ActivityUploads")
	status = Label.new()
	status.custom_minimum_size.x = 180
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	upload = Button.new(); upload.text = "TRAINING_MENU_CARD_UPLOAD_TO_STRAVA"; add_child(upload)
	upload.pressed.connect(func(): uploads.request_upload(activity_id))
	export = Button.new(); export.text = "WORKOUT_DOWNLOAD_FIT"; add_child(export)
	export.pressed.connect(_export)
	view = Button.new(); view.text = "ACTIVITY_VIEW_STRAVA"; add_child(view)
	view.pressed.connect(func():
		var entry: Dictionary = uploads.store.load_activity(activity_id)
		if not str(entry.get("activity_id", "")).is_empty(): OS.shell_open("https://www.strava.com/activities/" + str(entry.activity_id)))
	sync_client = get_node("/root/AccountSync")
	share = Label.new()
	add_child(share)
	sync_client.changed.connect(_refresh_share)
	uploads.changed.connect(_changed)
	_refresh()

func _changed(id: String) -> void:
	if id == activity_id: _refresh()

func _refresh() -> void:
	_refresh_share()
	var entry: Dictionary = uploads.store.load_activity(activity_id)
	var available := not entry.is_empty() and FileAccess.file_exists(uploads.store.path(activity_id, "fit"))
	export.visible = available
	upload.visible = uploads.can_upload(entry)
	upload.disabled = not entry.get("needs_auth", false) and (entry.get("status") in ["submitting", "processing"] or uploads.manual.has(activity_id))
	view.visible = entry.get("status") == "uploaded" and not str(entry.get("activity_id", "")).is_empty()
	if entry.get("needs_auth", false):
		status.text = tr("ACTIVITY_RECONNECT"); return
	if upload.visible and entry.get("manual_upload", false) and entry.get("status") == "pending" and not uploads.client.has_account():
		status.text = tr("ACTIVITY_WAITS_FOR_ACCOUNT"); return
	if entry.get("status") == "unavailable" and upload.visible:
		status.text = tr("ACTIVITY_PENDING"); return
	status.text = tr("ACTIVITY_" + str(entry.get("status", "pending")).to_upper()) if available or view.visible else tr("ACTIVITY_UNAVAILABLE") if entry.get("status") == "unavailable" else tr("ACTIVITY_NO_DATA")

func _refresh_share() -> void:
	share.visible = sync_client.can_share_ride(activity_id)
	var state: String = sync_client.ride_share_state(activity_id) if share.visible else ""
	match state:
		"SYNC_MEASURED_FAILED": share.text = state
		"SYNC_MEASURED_SHARED": share.text = state
		_: share.text = "SYNC_MEASURED_QUEUED"

func _export() -> void:
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.fit ; FIT"])
	dialog.current_file = activity_id + ".fit"
	var downloads := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if not downloads.is_empty(): dialog.current_dir = downloads
	dialog.file_selected.connect(func(destination: String):
		var result: Error = uploads.store.export_fit(activity_id, destination)
		status.text = tr("ACTIVITY_EXPORTED") if result == OK else tr("ACTIVITY_SAVE_FAILED")
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog); dialog.popup_centered(Vector2i(900, 600))
