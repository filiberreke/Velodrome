extends VBoxContainer

const Style := preload("res://menu_theme.gd")
var handle: LineEdit
var sign_in: Button
var sign_out: Button
var reauthorize: Button
var auto: CheckButton
var ride_choices: Button
var ride_dialog: ConfirmationDialog
var ride_choice_buttons: Array[Button] = []
var shown_ride_account := ""
var presented_ride_account := ""
var manual: Button
var language: Button
var configuration: Button
var catalog: Button
var presented_field := ""
var resolve_conflict: Button
var conflict_dialog: ConfirmationDialog
var shown_conflict := ""
var presented_conflict := ""
var resolving_conflict := false
var account_label: Label
var space_label: Label
var detail: Label
var browser_pending := false
var local_rides: Button
var local_rides_dialog: ConfirmationDialog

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
	reauthorize = _button(sign_in_row, "SYNC_REAUTHORIZE", func(): sync_client.reauthorize())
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
	ride_choices = _button(self, "SYNC_RIDE_CONSENT_TITLE", _show_ride_consent)
	local_rides_dialog = preload("res://local_ride_transfer_dialog.gd").new()
	add_child(local_rides_dialog)
	local_rides = _button(self, "SYNC_LOCAL_RIDES", local_rides_dialog.open_for_current_account)
	ride_dialog = ConfirmationDialog.new()
	ride_dialog.title = "SYNC_RIDE_CONSENT_TITLE"
	ride_dialog.cancel_button_text = "SYNC_RIDE_CONSENT_LATER"
	ride_dialog.get_ok_button().hide()
	ride_dialog.canceled.connect(ride_dialog.hide)
	ride_dialog.close_requested.connect(ride_dialog.hide)
	var options := VBoxContainer.new()
	for mode in ["new", "all", "manual"]:
		ride_choice_buttons.append(_button(options, "SYNC_RIDE_CONSENT_" + mode.to_upper(),
			_choose_ride_consent.bind(mode)))
	ride_dialog.add_child(options)
	sync_client.add_child(ride_dialog)
	configuration = _button(self, "SYNC_CONFIGURATION_ENABLE", sync_client.enable_configuration)
	catalog = _button(self, "SYNC_CATALOG_ENABLE", sync_client.enable_catalog)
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
	sync_client.changed.connect(refresh)
	refresh()

func _exit_tree() -> void:
	if is_instance_valid(conflict_dialog): conflict_dialog.queue_free()
	if is_instance_valid(ride_dialog): ride_dialog.queue_free()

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
	var startup_managed := not preload("res://player_storage.gd").selection.is_empty()
	handle.visible = not connected and not startup_managed
	sign_in.visible = not connected and not startup_managed
	sign_out.visible = connected and not startup_managed
	handle.editable = transport and not connected and not browser_pending
	sign_in.disabled = not handle.editable
	sign_out.disabled = not transport or not connected or sync_client.reauthorizing()
	reauthorize.visible = not sync_client.did().is_empty()
	reauthorize.disabled = not transport or sync_client.reauthorizing()
	if connected and not sign_out.disabled and focused in [handle, sign_in]:
		sign_out.grab_focus()
	elif handle.editable and focused == sign_out:
		handle.grab_focus()
	auto.disabled = not transport or not connected
	auto.set_pressed_no_signal(connected and bool(account.get("auto", false)))
	ride_choices.disabled = not transport or not connected
	var mode: String = sync_client.ride_consent().mode
	local_rides.visible = not sync_client.did().is_empty()
	ride_choices.text = tr("SYNC_RIDE_CONSENT_CURRENT") % tr("SYNC_RIDE_CONSENT_" + mode.to_upper())
	if not connected:
		shown_ride_account = ""
		ride_dialog.hide()
	elif not transport or (ride_dialog.visible and presented_ride_account != account.did):
		ride_dialog.hide()
	if transport and connected and mode == "unset" and shown_ride_account != account.did:
		_show_ride_consent()
	manual.disabled = not transport or not connected or state.get("syncing", false)
	language.disabled = not transport or not connected
	var enrolled: bool = sync_client.configuration_enabled()
	configuration.disabled = not connected or not transport or enrolled
	configuration.text = "SYNC_CONFIGURATION_ENABLED" if enrolled else "SYNC_CONFIGURATION_ENABLE"
	catalog.disabled = not connected or not transport or sync_client.catalog_enabled()
	catalog.text = "SYNC_CATALOG_ENABLED" if sync_client.catalog_enabled() else "SYNC_CATALOG_ENABLE"
	var conflict: Variant = _current_conflict()
	var can_resolve: bool = transport and connected and not state.get("syncing", false) and conflict is Dictionary
	resolve_conflict.visible = transport and connected and conflict is Dictionary
	resolve_conflict.disabled = not can_resolve
	language.disabled = language.disabled or conflict is Dictionary
	if not transport or not connected or not conflict is Dictionary:
		conflict_dialog.hide()
		if not conflict is Dictionary: shown_conflict = ""
	elif can_resolve and not ride_dialog.visible and str(conflict.get("version", "")) != shown_conflict:
		_show_conflict()
	account_label.text = tr("SYNC_SIGNED_IN") % [account.handle, account.did] if connected else tr("SYNC_SIGNED_OUT")
	if preload("res://player_storage.gd").selection == "local":
		space_label.text = "PLAYER_LOCAL_SYNC_NOTE"
	elif not connected and not sync_client.did().is_empty():
		space_label.text = "SYNC_CACHED_PROFILE"
	elif not sync_client.platform_available:
		space_label.text = "SYNC_SERVICE_MISSING"
	elif sync_client.gameplay:
		space_label.text = "SYNC_PAUSED"
	elif not sync_client.reauth_message().is_empty():
		space_label.text = sync_client.reauth_message()
	elif browser_pending:
		space_label.text = "SYNC_BROWSER_PENDING"
	else:
		space_label.text = "SYNC_SPACE_READY" if state.get("spaceReady", false) else "SYNC_SPACE_WAITING"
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
	if not error.is_empty() and not sync_client.reauthorizing(): messages.append(tr(_error_text(error)))
	if state.get("mediaError") == "MissingPermission" and error != "MissingPermission" and not sync_client.reauthorizing():
		messages.append(tr("RADIO_SYNC_PERMISSION"))
	detail.text = "\n".join(messages)

func _show_ride_consent() -> void:
	var account: Variant = sync_client.status.get("account")
	if not account is Dictionary or account.did != sync_client.did() or sync_client.gameplay: return
	shown_ride_account = account.did
	presented_ride_account = account.did
	var label := str(account.get("handle", ""))
	ride_dialog.dialog_text = tr("SYNC_RIDE_CONSENT_ACCOUNT") % [label, account.did]
	ride_dialog.popup_centered()
	ride_dialog.get_cancel_button().grab_focus()

func _choose_ride_consent(mode: String) -> void:
	if not sync_client.ride_consent_changing.is_empty(): return
	var account := presented_ride_account
	for button in ride_choice_buttons: button.disabled = true
	var accepted: bool = await sync_client.choose_ride_consent(account, mode)
	for button in ride_choice_buttons: button.disabled = false
	if account != presented_ride_account or not ride_dialog.visible: return
	if accepted:
		ride_dialog.hide()
		refresh()
	else:
		ride_dialog.dialog_text += "\n" + tr("SYNC_RIDE_CONSENT_RETRY")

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
		var caption := tr("SYNC_FIELD_CATALOG_RIDER") if presented_field.begins_with("settings:catalogRiderDelta:") else tr("SYNC_FIELD_" + presented_field.trim_prefix("settings:").to_upper())
		conflict_dialog.dialog_text = tr("SYNC_CONFIGURATION_VALUES") % [caption,copies[0],copies[1]]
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
