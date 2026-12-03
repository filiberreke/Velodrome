extends VBoxContainer

const Style := preload("res://menu_theme.gd")
var handle: LineEdit
var sign_in: Button
var sign_out: Button
var auto: CheckButton
var manual: Button
var language: Button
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
		func(): sync_client.queue_change({"locale": TranslationServer.get_locale()}))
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

func _label() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", Style.INK)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)
	return label

func _button(row: HBoxContainer, key: String, action: Callable) -> Button:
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
	handle.editable = transport and not connected and not browser_pending
	sign_in.disabled = not handle.editable
	sign_out.disabled = not transport or not connected
	auto.disabled = not transport or not connected
	auto.set_pressed_no_signal(connected and bool(account.get("auto", false)))
	manual.disabled = not transport or not connected or state.get("syncing", false)
	language.disabled = not transport or not connected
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
	if state.get("conflicts", 0) > 0:
		messages.append(tr("SYNC_CONFLICT"))
	if state.get("syncing", false): messages.append(tr("SYNC_WORKING"))
	if not error.is_empty(): messages.append(tr(_error_text(error)))
	detail.text = "\n".join(messages)

func _error_text(error: String) -> String:
	match error:
		"Offline": return "SYNC_OFFLINE"
		"ProviderUnsupported": return "SYNC_PROVIDER"
		"StorageLimit": return "SYNC_LIMIT"
		"MissingPermission", "SignInAgain": return "SYNC_SIGN_IN_AGAIN"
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
