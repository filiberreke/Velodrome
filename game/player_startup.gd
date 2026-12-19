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
var account_card: PanelContainer
var account_label: Label
var account_handle: Label
var avatar: TextureRect
var fallback_avatar: Texture2D
var identity_did := ""
var display_name := ""
var rider_name := ""
var profile_loading := false
var profile_request := 0
var switching_account := false
var sign_in: Button
var reauthorize: Button
var continue_button: Button
var notice: Label
var choices: VBoxContainer
var loading_label: Label
var progress: Control
var opening_game := false
var browser_pending := false
var sending_request := false
var renewal_notice := false
var local_rides: Button
var local_rides_dialog: ConfirmationDialog

func _ready() -> void:
	get_tree().auto_accept_quit = true
	get_window().content_scale_size = Vector2i(1920, 1080)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	Storage.clear_selection()
	preload("res://display_settings.gd").restore_language()
	theme = Style.create()
	sync_client = get_node("/root/AccountSync")
	sync_client.enter_profile_selection()
	sync_client.changed.connect(_refresh)
	get_node("/root/ActivityUploads").suspend_player_profile()
	resized.connect(queue_redraw)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	add_child(column)
	column.add_child(Style.logo())
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 620
	panel.add_theme_stylebox_override("panel", Style.logo_card(Style.PAPER, Style.NAVY, 3, Style.LOGO_BLUE, 24, 8, 28))
	column.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)
	choices = VBoxContainer.new()
	choices.add_theme_constant_override("separation", 16)
	content.add_child(choices)
	var title := Label.new()
	title.text = "PLAYER_CHOOSE_PROFILE"
	title.add_theme_font_override("font", Style.display())
	title.add_theme_font_size_override("font_size", 36)
	choices.add_child(title)
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 22)
	choices.add_child(modes)
	var group := ButtonGroup.new()
	local_mode = _radio(modes, group, "PLAYER_LOCAL_ACCOUNT")
	online_mode = _radio(modes, group, "PLAYER_ATPROTO_ACCOUNT")
	local_options = VBoxContainer.new()
	local_options.add_theme_constant_override("separation", 10)
	choices.add_child(local_options)
	names = OptionButton.new()
	names.custom_minimum_size.y = 42
	local_options.add_child(names)
	var create_row := HBoxContainer.new()
	create_row.add_theme_constant_override("separation", 12)
	local_options.add_child(create_row)
	new_name = LineEdit.new()
	new_name.placeholder_text = "PLAYER_NEW_NAME"
	new_name.max_length = 48
	new_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_name.text_submitted.connect(func(_value: String): _create_local())
	create_row.add_child(new_name)
	_button(create_row, "PLAYER_CREATE_LOCAL", _create_local)
	var backup_row := HBoxContainer.new()
	backup_row.add_theme_constant_override("separation", 12)
	local_options.add_child(backup_row)
	_button(backup_row, "PLAYER_SAVE_BACKUP", _backup.bind(false)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(backup_row, "PLAYER_RESTORE_BACKUP", _backup.bind(true)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	online_options = VBoxContainer.new()
	online_options.add_theme_constant_override("separation", 10)
	choices.add_child(online_options)
	_build_account_card()

	handle = LineEdit.new()
	handle.placeholder_text = "SYNC_HANDLE"
	handle.max_length = 254
	handle.text_submitted.connect(func(_value: String): _sign_in())
	online_options.add_child(handle)
	sign_in = _button(online_options, "SYNC_SIGN_IN", _sign_in)
	reauthorize = _button(online_options, "SYNC_REAUTHORIZE", _reauthorize)
	local_rides_dialog = preload("res://local_ride_transfer_dialog.gd").new()
	add_child(local_rides_dialog)
	local_rides = _button(online_options, "SYNC_LOCAL_RIDES", local_rides_dialog.open_for_current_account)
	continue_button = _button(choices, "PLAYER_CONTINUE", _continue)
	continue_button.custom_minimum_size.y = 56
	Style.primary(continue_button)
	notice = Label.new()
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	choices.add_child(notice)
	notice.hide()
	loading_label = Label.new()
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(loading_label)
	progress = preload("res://loading_track.gd").new()
	content.add_child(progress)
	var preferences := ConfigFile.new()
	preferences.load(Storage.shared_path(Storage.REGISTRY))
	_load_profiles(str(preferences.get_value("startup", "local_id", Storage.LEGACY)))
	var connected: bool = not sync_client.did().is_empty()
	var online: bool = connected and preferences.get_value("startup", "mode", "atproto") == "atproto"
	var selected := online_mode if online else local_mode
	selected.set_pressed_no_signal(true)
	_mode_changed()
	selected.grab_focus()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.NAVY)

func _show_notice(message: String) -> void:
	notice.text = message
	notice.visible = not message.is_empty()

func _radio(box: Container, group: ButtonGroup, key: String) -> CheckBox:
	var button := CheckBox.new()
	button.text = key
	button.button_group = group
	button.pressed.connect(_mode_changed)
	box.add_child(button)
	return button

func _button(box: Container, key: String, action: Callable) -> Button:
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
		names.add_item(Storage.local_name(id, str(profiles[id])))
		names.set_item_metadata(names.item_count - 1, id)
		if id == selected: names.select(names.item_count - 1)

func _create_local() -> void:
	var id := Storage.create_local(new_name.text)
	if id.is_empty():
		_show_notice("PLAYER_CREATE_FAILED")
		return
	new_name.clear()
	_show_notice("")
	_load_profiles(id)
	continue_button.grab_focus()

func _mode_changed() -> void:
	_show_notice("")
	if online_mode.button_pressed:
		var known := identity_did
		sync_client.request_service()
		if not known.is_empty() and known == identity_did and not profile_loading:
			_load_public_profile(known)
	else: switching_account = false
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
		_show_notice(("PLAYER_BACKUP_RESTORED" if restore else "PLAYER_BACKUP_SAVED") if ok else "PLAYER_BACKUP_FAILED")
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(850, 560))

func _show_progress(message: String, busy: bool) -> void:
	loading_label.text = message
	loading_label.visible = not message.is_empty()
	progress.visible = busy

func _refresh() -> void:
	if opening_game: return
	var online := online_mode.button_pressed
	local_options.visible = not online
	online_options.visible = online
	var account: Variant = sync_client.status.get("account")
	var current: String = sync_client.did()
	if not sending_request and (account is Dictionary or not str(sync_client.status.get("error", "")).is_empty()):
		if browser_pending:
			_show_notice("" if account is Dictionary else "SYNC_SIGN_IN_FAILED")
		browser_pending = false
	if current != identity_did:
		profile_request += 1
		identity_did = current
		display_name = ""
		rider_name = ""
		profile_loading = false
		avatar.texture = fallback_avatar
		if not current.is_empty():
			var cfg := ConfigFile.new()
			cfg.load(Storage.profile_root("atproto", current).path_join("config/player_appearance.cfg"))
			rider_name = str(cfg.get_value("avatar", "name", "")).strip_edges()
			if rider_name == "JIJ": rider_name = ""
			display_name = str(sync_client.local.get_value("account_display_names", current, ""))
			var cached := _avatar_path(current)
			if FileAccess.file_exists(cached):
				var image := Image.load_from_file(cached)
				if image != null: avatar.texture = ImageTexture.create_from_image(image)
			if online: _load_public_profile(current)
	var nickname: String = sync_client.account_handle(current)
	account_card.visible = not current.is_empty()
	var title := display_name
	if title.is_empty() and not nickname.is_empty(): title = "@" + nickname
	if title.is_empty(): title = rider_name
	if title.is_empty(): title = tr("PLAYER_PROFILE_LOADING" if profile_loading else "PLAYER_PROFILE_UNAVAILABLE")
	account_label.text = title
	account_handle.text = "@" + nickname if not nickname.is_empty() and not display_name.is_empty() else ""
	account_handle.visible = not account_handle.text.is_empty()
	handle.visible = current.is_empty() or switching_account
	sign_in.text = "SYNC_SIGN_IN" if handle.visible else "PLAYER_SWITCH_ATPROTO"
	sign_in.disabled = sync_client.port == 0 or browser_pending or sending_request or sync_client.reauthorizing()
	reauthorize.visible = not current.is_empty() and not switching_account
	reauthorize.disabled = sync_client.port == 0 or browser_pending or sending_request or sync_client.reauthorizing()
	local_rides.visible = not current.is_empty() and not switching_account
	local_rides.disabled = sending_request or browser_pending or sync_client.reauthorizing()
	continue_button.visible = not online or not current.is_empty()
	continue_button.disabled = sending_request or (online and (current.is_empty() or browser_pending or sync_client.reauthorizing()))
	if online and not sync_client.platform_available:
		_show_progress("SYNC_SERVICE_MISSING" if current.is_empty() else "SYNC_CACHED_PROFILE", false)
	elif online and sync_client.port == 0:
		var retrying: bool = sync_client.status.get("error") == "ServiceUnavailable"
		_show_progress(("PLAYER_SERVICE_RETRY" if retrying else "PLAYER_SERVICE_START") if current.is_empty() else "SYNC_CACHED_PROFILE", current.is_empty())
	else:
		_show_progress("", online and (sending_request or browser_pending or sync_client.reauthorizing()))
	if online and not sync_client.reauth_message().is_empty():
		renewal_notice = true
		_show_notice(sync_client.reauth_message())
	elif renewal_notice:
		renewal_notice = false
		_show_notice("")

func _build_account_card() -> void:
	account_card = PanelContainer.new()
	account_card.add_theme_stylebox_override("panel", Style.panel(Style.ICE, Style.LINE, 14, 14))
	online_options.add_child(account_card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	account_card.add_child(row)
	fallback_avatar = Style.icon('<circle cx="12" cy="8" r="4"/><path d="M4 21v-2a8 8 0 0 1 16 0v2"/>')
	avatar = TextureRect.new()
	avatar.custom_minimum_size = Vector2(64, 64)
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	avatar.texture = fallback_avatar
	row.add_child(avatar)
	var labels := VBoxContainer.new()
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(labels)
	account_label = Label.new()
	account_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	account_label.add_theme_font_size_override("font_size", 26)
	account_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	labels.add_child(account_label)
	account_handle = Label.new()
	account_handle.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	account_handle.add_theme_color_override("font_color", Style.MUTED)
	account_handle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	labels.add_child(account_handle)

func _download(url: String, limit: int) -> PackedByteArray:
	var req := HTTPRequest.new()
	req.timeout = 6.0
	req.body_size_limit = limit
	req.max_redirects = 0
	add_child(req)
	if req.request(url) != OK:
		req.queue_free()
		return PackedByteArray()
	var result: Array = await req.request_completed
	req.queue_free()
	return result[3] if result[0] == HTTPRequest.RESULT_SUCCESS and result[1] == 200 else PackedByteArray()

func _avatar_path(id: String) -> String:
	return Storage.profile_root("atproto", id).path_join("account-avatar.png")

func _load_public_profile(id: String) -> void:
	profile_request += 1
	var request := profile_request
	profile_loading = true
	var body := await _download("https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor=" + id.uri_encode(), 65536)
	var profile: Variant = JSON.parse_string(body.get_string_from_utf8()) if not body.is_empty() else null
	if request != profile_request or id != sync_client.did(): return
	profile_loading = false
	if not profile is Dictionary or profile.get("did") != id:
		_refresh()
		return
	display_name = str(profile.get("displayName", "")).strip_edges().left(64)
	var nickname := str(profile.get("handle", "")).strip_edges()
	if not nickname.is_empty() and nickname != "handle.invalid":
		sync_client.local.set_value("account_handles", id, nickname)
	sync_client.local.set_value("account_display_names", id, display_name)
	sync_client.local.save(sync_client.config_path)
	_refresh()
	var url := str(profile.get("avatar", ""))
	if url.is_empty():
		avatar.texture = fallback_avatar
		if FileAccess.file_exists(_avatar_path(id)): DirAccess.remove_absolute(_avatar_path(id))
		return
	if not url.begins_with("https://cdn.bsky.app/"): return
	var bytes := await _download(url, 512 * 1024)
	if request != profile_request or id != sync_client.did() or bytes.is_empty(): return
	var image := Image.new()
	var signature := bytes.slice(0, 12).hex_encode()
	var error := ERR_FILE_UNRECOGNIZED
	if signature.begins_with("ffd8ff"):
		error = image.load_jpg_from_buffer(bytes)
	elif signature.begins_with("89504e470d0a1a0a"):
		error = image.load_png_from_buffer(bytes)
	elif signature.begins_with("52494646") and signature.ends_with("57454250"):
		error = image.load_webp_from_buffer(bytes)
	if error != OK: return
	image.resize(128, 128, Image.INTERPOLATE_LANCZOS)
	avatar.texture = ImageTexture.create_from_image(image)
	var path := _avatar_path(id)
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) == OK and image.save_png(path + ".tmp.png") == OK:
		DirAccess.rename_absolute(path + ".tmp.png", path)

func _reauthorize() -> void:
	if reauthorize.disabled: return
	await sync_client.reauthorize()
	_refresh()

func _sign_in() -> void:
	if sign_in.disabled: return
	if not handle.visible:
		switching_account = true
		_refresh()
		handle.grab_focus()
		return
	var target := handle.text.strip_edges().trim_prefix("@").to_lower()
	if target.is_empty():
		handle.grab_focus()
		return
	sending_request = true
	_show_notice("SYNC_REAUTH_PREPARING")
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
	switching_account = false
	browser_pending = true
	_show_notice("SYNC_BROWSER_PENDING")
	_refresh()
	get_tree().create_timer(300).timeout.connect(func():
		if browser_pending: _sign_in_failed())

func _sign_in_failed() -> void:
	sending_request = false
	browser_pending = false
	_show_notice("SYNC_SIGN_IN_FAILED")
	_refresh()

func _loading_stage(message: String) -> void:
	_show_progress(message, true)
	# Paint the stage before synchronous profile work or scene initialization.
	await get_tree().process_frame
	await get_tree().process_frame

func _open_failed(message: String) -> void:
	Storage.clear_selection()
	opening_game = false
	choices.show()
	_refresh()
	_show_notice(message)

func _continue() -> void:
	if opening_game or continue_button.disabled: return
	var kind := "atproto" if online_mode.button_pressed else "local"
	var id: String = sync_client.did() if kind == "atproto" else str(names.get_selected_metadata())
	opening_game = true
	choices.hide()
	await _loading_stage("PLAYER_LOADING_GAME")
	const GAME := "res://game_window.tscn"
	if ResourceLoader.load_threaded_request(GAME, "PackedScene") != OK:
		_open_failed("PLAYER_GAME_LOAD_FAILED")
		return
	while ResourceLoader.load_threaded_get_status(GAME) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	if ResourceLoader.load_threaded_get_status(GAME) != ResourceLoader.THREAD_LOAD_LOADED:
		_open_failed("PLAYER_GAME_LOAD_FAILED")
		return
	var scene := ResourceLoader.load_threaded_get(GAME) as PackedScene
	await _loading_stage("PLAYER_LOADING_DATA")
	if kind == "atproto" and sync_client.did() != id:
		_open_failed("SYNC_SIGN_IN_FAILED")
		return
	if not Storage.activate(kind, id):
		_open_failed("PLAYER_CREATE_FAILED")
		return
	if kind == "atproto" and (not Storage.migrate_owned_rides(id) or not sync_client.initialize_online_profile(id)):
		_open_failed("PLAYER_CREATE_FAILED")
		return
	Storage.active_name = names.get_item_text(names.selected) if kind == "local" else account_label.text
	if kind == "atproto" and display_name.is_empty() and rider_name.is_empty() and sync_client.account_handle(id).is_empty():
		Storage.active_name = ""
	var uploads := get_node("/root/ActivityUploads")
	uploads.load_player_profile()
	preload("res://display_settings.gd").restore_language()
	sync_client.enter_player_profile()
	await _loading_stage("PLAYER_LOADING_ARENA")
	if get_tree().change_scene_to_packed(scene) != OK:
		sync_client.enter_profile_selection()
		uploads.suspend_player_profile()
		_open_failed("PLAYER_GAME_LOAD_FAILED")
		return
	uploads.set_process(true)
	if not Storage.remember_player(kind, id):
		push_warning("Could not save the last player selection.")
