extends VBoxContainer

const Style := preload("res://menu_theme.gd")
var handle: LineEdit
var sign_in: Button
var sign_out: Button
var auto: CheckButton
var auto_rides: CheckButton
var manual: Button
var language: Button
var configuration: Button
var presented_field := ""
var resolve_conflict: Button
var conflict_dialog: ConfirmationDialog
var shown_conflict := ""
var presented_conflict := ""
var resolving_conflict := false
var create_ride: Button
var delete_ride: Button
var export_fit: Button
var account_label: Label
var space_label: Label
var detail: Label
var activity_label: Label
var browser_pending := false

var sync_client

func _ready() -> void:
	sync_client = get_node("/root/AccountSync")
	add_theme_constant_override("separation", 14)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_top", 20)
	add_child(margin)
	account_label = _label()
	space_label = _label()
	var sign_in_row := HBoxContainer.new()
	sign_in_row.add_theme_constant_override("separation", 14)
	add_child(sign_in_row)
	handle = LineEdit.new()
	handle.name = "AtprotoHandle"
	handle.placeholder_text = "SYNC_HANDLE"
	handle.max_length = 254
	handle.size_flags_horizontal = SIZE_EXPAND_FILL
	handle.text_submitted.connect(func(_value: String): _sign_in())
	sign_in_row.add_child(handle)
	sign_in = _button(sign_in_row, "SYNC_SIGN_IN", _sign_in)
	sign_out = _button(sign_in_row, "SYNC_SIGN_OUT", func(): sync_client.action("/signout"))
	var sync_row := HBoxContainer.new()
	sync_row.add_theme_constant_override("separation", 14)
	add_child(sync_row)
	auto = CheckButton.new()
	auto.text = "SYNC_AUTOMATIC"
	auto.toggled.connect(func(enabled: bool): sync_client.action("/auto", {"enabled": enabled}))
	sync_row.add_child(auto)
	manual = _button(sync_row, "SYNC_NOW", func(): sync_client.action("/sync"))
	language = _button(sync_row, "SYNC_SEND_LANGUAGE",
		func(): sync_client.queue_change({"locale": TranslationServer.get_locale(), "share": true}))
	auto_rides = CheckButton.new()
	auto_rides.text = "SYNC_AUTO_RIDES"
	auto_rides.button_pressed = true
	auto_rides.toggled.connect(func(enabled: bool): sync_client.action("/auto-rides", {"enabled": enabled}))
	add_child(auto_rides)
	configuration = _button(self, "SYNC_CONFIGURATION_ENABLE", sync_client.enable_configuration)
	resolve_conflict = _button(self, "SYNC_CONFLICT_OPEN", _show_conflict)
	conflict_dialog = ConfirmationDialog.new()
	conflict_dialog.title = "SYNC_CONFLICT_TITLE"
	conflict_dialog.cancel_button_text = "SYNC_CONFLICT_LATER"
	conflict_dialog.get_ok_button().hide()
	conflict_dialog.add_button("SYNC_CONFLICT_LOCAL", true, "local")
	conflict_dialog.add_button("SYNC_CONFLICT_SHARE", true, "share")
	conflict_dialog.add_button("SYNC_CONFLICT_SPACE", true, "space")
	conflict_dialog.custom_action.connect(_choose_conflict)
	sync_client.add_child(conflict_dialog)
	detail = _label()
	activity_label = _label()
	var activity_row := HBoxContainer.new()
	activity_row.add_theme_constant_override("separation", 14)
	add_child(activity_row)
	create_ride = _button(activity_row, "SYNC_RIDE_CREATE", func(): sync_client.queue_change({"activity": "create"}))
	delete_ride = _button(activity_row, "SYNC_RIDE_DELETE", func(): sync_client.queue_change({"activity": "delete"}))
	export_fit = _button(activity_row, "SYNC_RIDE_EXPORT", _export_fit)
	sync_client.changed.connect(refresh)
	refresh()

func _exit_tree() -> void:
	if is_instance_valid(conflict_dialog): conflict_dialog.queue_free()

func _label() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Style.INK)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)
	return label

func _button(row: Control, key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.custom_minimum_size.y = 48
	button.pressed.connect(action)
	row.add_child(button)
	return button

func _sign_in() -> void:
	if sign_in.disabled: return
	var value := handle.text.strip_edges().trim_prefix("@").to_lower()
	if value.is_empty():
		handle.grab_focus()
		return
	browser_pending = true
	refresh()
	var result: Dictionary = await sync_client.action("/signin", {"handle": value})
	var url := str(result.get("url", ""))
	if not url.begins_with("https://") or OS.shell_open(url) != OK:
		browser_pending = false
		refresh()
	else:
		get_tree().create_timer(300.0).timeout.connect(func():
			browser_pending = false
			refresh())

func refresh() -> void:
	var state: Dictionary = sync_client.status
	var account: Variant = state.get("account")
	var connected := account is Dictionary
	var transport: bool = sync_client.port > 0 and not sync_client.gameplay
	var error := str(state.get("error", ""))
	if connected or not error.is_empty(): browser_pending = false
	var focused := get_viewport().gui_get_focus_owner()
	handle.visible = not connected
	sign_in.visible = not connected
	sign_out.visible = connected
	handle.editable = transport and not connected and not browser_pending
	sign_in.disabled = not handle.editable
	sign_out.disabled = not transport or not connected
	if connected and not sign_out.disabled and focused in [handle, sign_in]:
		sign_out.grab_focus()
	elif handle.editable and focused == sign_out:
		handle.grab_focus()
	auto.disabled = not transport or not connected
	auto.set_pressed_no_signal(connected and bool(account.get("auto", false)))
	auto_rides.disabled = not transport or not connected
	auto_rides.set_pressed_no_signal(bool(state.get("autoRides", true)))
	manual.disabled = not transport or not connected or state.get("syncing", false)
	language.disabled = not transport or not connected
	var enrolled: bool = sync_client.configuration_enabled()
	configuration.disabled = not connected or not transport or enrolled
	configuration.text = "SYNC_CONFIGURATION_ENABLED" if enrolled else "SYNC_CONFIGURATION_ENABLE"
	var conflict: Variant = _current_conflict()
	var can_resolve: bool = transport and connected and not state.get("syncing", false) and conflict is Dictionary
	resolve_conflict.visible = transport and connected and conflict is Dictionary
	resolve_conflict.disabled = not can_resolve
	language.disabled = language.disabled or conflict is Dictionary
	if not transport or not connected or not conflict is Dictionary:
		conflict_dialog.hide()
		if not conflict is Dictionary: shown_conflict = ""
	elif can_resolve and str(conflict.get("version", "")) != shown_conflict:
		_show_conflict()
	var ride_state := str(state.get("activity", ""))
	create_ride.disabled = not transport or not connected or not ride_state.is_empty()
	delete_ride.disabled = not transport or not connected or ride_state == "deleted"
	export_fit.disabled = not connected or ride_state != "ready"
	account_label.text = tr("SYNC_SIGNED_IN") % [account.handle, account.did] if connected else tr("SYNC_SIGNED_OUT")
	if not sync_client.platform_available:
		space_label.text = "SYNC_SERVICE_MISSING"
	elif sync_client.gameplay:
		space_label.text = "SYNC_PAUSED"
	elif browser_pending:
		space_label.text = "SYNC_BROWSER_PENDING"
	else:
		space_label.text = "SYNC_SPACE_READY" if state.get("spaceReady", false) else "SYNC_SPACE_WAITING"
	activity_label.text = "SYNC_RIDE_READY" if ride_state == "ready" else ("SYNC_RIDE_DELETED" if ride_state == "deleted" else "SYNC_RIDE_EXPLANATION")
	var messages: PackedStringArray = []
	if connected:
		var last := str(account.get("lastSync", ""))
		messages.append(tr("SYNC_LAST_RUN") % (tr("SYNC_NEVER") if last in ["", "<null>"] else last))
		var local_pending: Array = sync_client.local.get_value("outbox", sync_client.did(), [])
		messages.append(tr("SYNC_PENDING") % (int(state.get("pending", 0)) + local_pending.size()))
	if conflict is Dictionary:
		messages.append(tr("SYNC_CONFIGURATION_CONFLICT") if conflict.has("field") else tr("SYNC_CONFLICT"))
	elif state.get("localLanguageOnly", false):
		messages.append(tr("SYNC_LANGUAGE_LOCAL"))
	if state.get("syncing", false): messages.append(tr("SYNC_WORKING"))
	if not sync_client.activity_error.is_empty(): messages.append(tr("SYNC_CONFIGURATION_REJECTED"))
	if not error.is_empty(): messages.append(tr(_error_text(error)))
	detail.text = "\n".join(messages)

func _current_conflict() -> Variant:
	var language_conflict: Variant = sync_client.status.get("languageConflict")
	if language_conflict is Dictionary: return language_conflict
	var preference_conflict: Dictionary = sync_client.configuration_conflict()
	return null if preference_conflict.is_empty() else preference_conflict

func _show_conflict() -> void:
	var conflict: Variant = _current_conflict()
	if not conflict is Dictionary: return
	presented_conflict = str(conflict.get("version", ""))
	presented_field = str(conflict.get("field",""))
	if presented_conflict.is_empty(): return
	shown_conflict = presented_conflict
	if presented_field.is_empty():
		conflict_dialog.dialog_text = tr("SYNC_CONFLICT_VALUES") % [
			_language_name(str(conflict.get("local", ""))), _language_name(str(conflict.get("space", "")))]
	else:
		var copies := []
		for origin in ["local","space"]:
			var value: Dictionary = conflict[origin].duplicate(true)
			value.erase("$type")
			copies.append(JSON.stringify(value," ",true))
		conflict_dialog.dialog_text = tr("SYNC_CONFIGURATION_VALUES") % [
			tr("SYNC_FIELD_" + presented_field.trim_prefix("settings:").to_upper()),copies[0],copies[1]]
	conflict_dialog.popup_centered()
	conflict_dialog.get_cancel_button().grab_focus()

func _choose_conflict(choice: StringName) -> void:
	if resolving_conflict: return
	resolving_conflict = true
	var version := presented_conflict
	var result: Dictionary
	if presented_field.is_empty():
		result = await sync_client.resolve_language_conflict(version,String(choice))
	else:
		result = await sync_client.action("/configuration-conflict", {"field":presented_field, "version":version,
			"choice":String(choice),"id":sync_client._operation_id()})
	resolving_conflict = false
	if version != presented_conflict or not conflict_dialog.visible: return
	if result.get("accepted", false):
		conflict_dialog.hide()
	else:
		var error := "SYNC_WORKING" if result.get("error", "") == "SyncBusy" else "SYNC_CONFLICT_RETRY"
		conflict_dialog.dialog_text += "\n" + tr(error)

func _language_name(locale: String) -> String:
	return "Nederlands" if locale == "nl" else "English"

func _error_text(error: String) -> String:
	match error:
		"Offline": return "SYNC_OFFLINE"
		"ProviderUnsupported": return "SYNC_PROVIDER"
		"StorageLimit": return "SYNC_LIMIT"
		"MissingPermission": return "SYNC_PERMISSION"
		"SignInAgain": return "SYNC_SIGN_IN_AGAIN"
		"UnsafeSpace": return "SYNC_UNSAFE_SPACE"
		"WrongAccount", "InvalidHandle", "SignInFailed": return "SYNC_SIGN_IN_FAILED"
		"CredentialStoreUnavailable", "SignOutFailed": return "SYNC_VAULT"
		"ServiceUnavailable": return "SYNC_SERVICE_MISSING"
		_: return "SYNC_FAILED"

func _export_fit() -> void:
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.add_filter("*.fit")
	dialog.current_file = "velodrome-test.fit"
	add_child(dialog)
	dialog.file_selected.connect(func(filename: String):
		sync_client.uploads.store.export_fit(sync_client._activity_id(), filename)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(850, 540))
