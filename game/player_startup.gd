extends CenterContainer

const Storage := preload("res://player_storage.gd")
const Backup := preload("res://player_backup.gd")
const Style := preload("res://menu_theme.gd")
var sync_client: Node
var profiles := {}
var local_mode: CheckBox
var online_mode: CheckBox
var local_options: VBoxContainer
var online_options: VBoxContainer
var names: OptionButton
var new_name: LineEdit
var handle: LineEdit
var account_label: Label
var sign_in: Button
var continue_button: Button
var notice: Label
var browser_pending := false
var sending_request := false

func _ready() -> void:
	get_tree().auto_accept_quit = true
	Storage.clear_selection()
	preload("res://display_settings.gd").restore_language()
	theme = Style.create()
	sync_client = get_node("/root/AccountSync")
	sync_client.enter_profile_selection()
	sync_client.changed.connect(_refresh)
	get_node("/root/ActivityUploads").suspend_player_profile()
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 550
	add_child(panel)
	var margin := MarginContainer.new()
	for edge in ["top","bottom","left","right"]: margin.add_theme_constant_override("margin_" + edge, 24)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)
	var title := Label.new()
	title.text = "PLAYER_CHOOSE_PROFILE"
	title.add_theme_font_size_override("font_size", 28)
	box.add_child(title)
	var group := ButtonGroup.new()
	local_mode = _radio(box, group, "PLAYER_LOCAL_ACCOUNT")
	online_mode = _radio(box, group, "PLAYER_ATPROTO_ACCOUNT")
	local_mode.set_pressed_no_signal(true)
	local_options = VBoxContainer.new()
	local_options.add_theme_constant_override("separation", 10)
	box.add_child(local_options)
	names = OptionButton.new()
	names.custom_minimum_size.y = 42
	local_options.add_child(names)
	new_name = LineEdit.new()
	new_name.placeholder_text = "PLAYER_NEW_NAME"
	new_name.max_length = 48
	local_options.add_child(new_name)
	_button(local_options, "PLAYER_CREATE_LOCAL", _create_local)
	_button(local_options, "PLAYER_SAVE_BACKUP", _backup.bind(false))
	_button(local_options, "PLAYER_RESTORE_BACKUP", _backup.bind(true))
	online_options = VBoxContainer.new()
	online_options.add_theme_constant_override("separation", 10)
	box.add_child(online_options)
	account_label = Label.new()
	online_options.add_child(account_label)
	handle = LineEdit.new()
	handle.placeholder_text = "SYNC_HANDLE"
	handle.max_length = 254
	handle.text_submitted.connect(func(_value: String): _sign_in())
	online_options.add_child(handle)
	sign_in = _button(online_options, "SYNC_SIGN_IN", _sign_in)
	continue_button = _button(box, "PLAYER_CONTINUE", _continue)
	notice = Label.new()
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(notice)
	_load_profiles()
	_refresh()
	local_mode.grab_focus()

func _radio(box: VBoxContainer, group: ButtonGroup, key: String) -> CheckBox:
	var button := CheckBox.new()
	button.text = key
	button.button_group = group
	button.pressed.connect(_mode_changed)
	box.add_child(button)
	return button

func _button(box: VBoxContainer, key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.custom_minimum_size.y = 44
	button.pressed.connect(action)
	box.add_child(button)
	return button

func _load_profiles(selected: String = "") -> void:
	profiles = Storage.profiles()
	names.clear()
	for id in profiles:
		names.add_item(tr(profiles[id]) if id == Storage.LEGACY else str(profiles[id]))
		names.set_item_metadata(names.item_count - 1, id)
		if id == selected: names.select(names.item_count - 1)

func _create_local() -> void:
	var id := Storage.create_local(new_name.text)
	if id.is_empty():
		notice.text = "PLAYER_CREATE_FAILED"
		return
	new_name.clear()
	notice.text = ""
	_load_profiles(id)
	continue_button.grab_focus()

func _mode_changed() -> void:
	notice.text = ""
	if online_mode.button_pressed: sync_client.request_service()
	_refresh()

func _backup(restore: bool) -> void:
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE if restore else FileDialog.FILE_MODE_SAVE_FILE
	dialog.add_filter("*.velodrome-backup.json")
	if not restore: dialog.current_file = "player.velodrome-backup.json"
	add_child(dialog)
	var id := str(names.get_selected_metadata())
	dialog.file_selected.connect(func(path: String):
		var ok := false
		if restore:
			var restored := Backup.restore_local(path)
			ok = not restored.is_empty()
			if ok: _load_profiles(restored)
		else:
			ok = Backup.save_local(id, path)
		notice.text = ("PLAYER_BACKUP_RESTORED" if restore else "PLAYER_BACKUP_SAVED") if ok else "PLAYER_BACKUP_FAILED"
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(850, 560))

func _refresh() -> void:
	var online := online_mode.button_pressed
	local_options.visible = not online
	online_options.visible = online
	var account: Variant = sync_client.status.get("account")
	var current: String = sync_client.did()
	if not sending_request and (account is Dictionary or not str(sync_client.status.get("error", "")).is_empty()):
		if browser_pending:
			notice.text = "" if account is Dictionary else "SYNC_SIGN_IN_FAILED"
		browser_pending = false
	account_label.text = tr("SYNC_SIGNED_IN") % [account.handle, account.did] if account is Dictionary else (
		current if not current.is_empty() else tr("SYNC_SIGNED_OUT"))
	sign_in.text = "SYNC_SIGN_IN" if current.is_empty() else "PLAYER_SWITCH_ATPROTO"
	sign_in.disabled = sync_client.port == 0 or browser_pending or sending_request
	continue_button.disabled = sending_request or (online and (current.is_empty() or browser_pending))
	if online and not sync_client.platform_available: notice.text = "SYNC_SERVICE_MISSING"

func _sign_in() -> void:
	if sign_in.disabled: return
	var target := handle.text.strip_edges().trim_prefix("@").to_lower()
	if target.is_empty():
		handle.grab_focus()
		return
	sending_request = true
	notice.text = "SYNC_BROWSER_PENDING"
	_refresh()
	# While the chooser is open the sidecar remains paused, even during OAuth.
	if not sync_client.did().is_empty():
		await sync_client.action("/signout")
		var state: Dictionary = await sync_client._request("/status")
		if not state.has("paused") or state.get("account") is Dictionary:
			_sign_in_failed()
			return
		sync_client.clear_startup_account()
	var result: Dictionary = await sync_client.action("/signin", {"handle":target})
	var url := str(result.get("url", ""))
	if not url.begins_with("https://") or OS.shell_open(url) != OK:
		_sign_in_failed()
		return
	sending_request = false
	browser_pending = true
	get_tree().create_timer(300).timeout.connect(func():
		if browser_pending: _sign_in_failed())

func _sign_in_failed() -> void:
	sending_request = false
	browser_pending = false
	notice.text = "SYNC_SIGN_IN_FAILED"
	_refresh()

func _continue() -> void:
	if continue_button.disabled: return
	var kind := "atproto" if online_mode.button_pressed else "local"
	var id: String = sync_client.did() if kind == "atproto" else str(names.get_selected_metadata())
	if not Storage.activate(kind, id):
		notice.text = "PLAYER_CREATE_FAILED"
		return
	if kind == "atproto" and (not Storage.migrate_owned_rides(id) or not sync_client.initialize_online_profile(id)):
		Storage.clear_selection()
		notice.text = "PLAYER_CREATE_FAILED"
		return
	var uploads := get_node("/root/ActivityUploads")
	uploads.load_player_profile()
	uploads.set_process(true)
	preload("res://display_settings.gd").restore_language()
	sync_client.enter_player_profile()
	get_tree().change_scene_to_file("res://game_window.tscn")
