extends VBoxContainer

## Settings > Account & sync: account, how and what it synchronizes, and the status.
const Style := preload("res://menu_theme.gd")
var handle: LineEdit
var sign_in: Button
var sign_out: Button
var reauthorize: Button
var presented_field := ""
var resolve_conflict: Button
var conflict_dialog: ConfirmationDialog
var shown_conflict := ""
var presented_conflict := ""
var resolving_conflict := false
var account_label: Label
var account_did: Label
var space_label: Label
var sign_in_row: HBoxContainer
var sync_section: Control
var data_section: Control
var status_section: Control
var status_tiles: HBoxContainer
var last_run: Label
var pending: Label
var detail: Label
## State rows by id: {"icon", "state"}.
var rows := {}
var browser_pending := false
var local_rides: Button
var local_rides_dialog: ConfirmationDialog

var sync_client

func _ready() -> void:
	sync_client = get_node("/root/AccountSync")
	# Long provider errors may need more room than the settings window has.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 8)
	scroll.add_child(margin)
	var sections := VBoxContainer.new()
	sections.add_theme_constant_override("separation", 12)
	margin.add_child(sections)
	_build_account(sections)
	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 16)
	sections.add_child(middle)
	_build_sync(middle)
	_build_data(middle)
	_build_status(sections)
	local_rides_dialog = preload("res://local_ride_transfer_dialog.gd").new()
	add_child(local_rides_dialog)
	local_rides.pressed.connect(local_rides_dialog.open_for_current_account)
	conflict_dialog = ConfirmationDialog.new()
	conflict_dialog.title = "SYNC_CONFLICT_TITLE"
	conflict_dialog.cancel_button_text = "SYNC_CONFLICT_LATER"
	conflict_dialog.get_ok_button().hide()
	conflict_dialog.add_button("SYNC_CONFLICT_SHARE", true, "share")
	conflict_dialog.add_button("SYNC_CONFLICT_SPACE", true, "space")
	conflict_dialog.custom_action.connect(_choose_conflict)
	sync_client.add_child(conflict_dialog)
	sync_client.changed.connect(refresh)
	refresh()

## Who is signed in, and everything that changes that.
func _build_account(parent: Container) -> void:
	var box := _section(parent, "SYNC_SECTION_ACCOUNT", '<circle cx="12" cy="8" r="4"/><path d="M4 21v-2a8 8 0 0 1 16 0v2"/>')
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = SIZE_EXPAND_FILL
	who.add_theme_constant_override("separation", 0)
	row.add_child(who)
	account_label = _label(who, 24)
	account_did = _label(who, 15, Style.MUTED)
	space_label = _label(who, 18, Style.MUTED)
	for label in [account_label, account_did]:
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	reauthorize = _button(row, "SYNC_REAUTHORIZE", func(): sync_client.reauthorize())
	sign_out = _button(row, "SYNC_SIGN_OUT", func(): sync_client.action("/signout"))
	sign_in_row = HBoxContainer.new()
	sign_in_row.add_theme_constant_override("separation", 14)
	box.add_child(sign_in_row)
	handle = LineEdit.new()
	handle.name = "AtprotoHandle"
	handle.placeholder_text = "SYNC_HANDLE"
	handle.max_length = 254
	handle.size_flags_horizontal = SIZE_EXPAND_FILL
	handle.text_submitted.connect(func(_value: String): _sign_in())
	sign_in_row.add_child(handle)
	sign_in = _button(sign_in_row, "SYNC_SIGN_IN", _sign_in)

## How it synchronizes, with importing local rides as an action of its own.
func _build_sync(parent: Container) -> void:
	var box := _section(parent, "SYNC_SECTION_SYNC", '<path d="M20.5 10A8.5 8.5 0 0 0 5 7L3 9.5M3 4v5.5h5.5M3.5 14A8.5 8.5 0 0 0 19 17l2-2.5M21 20v-5.5h-5.5"/>')
	sync_section = box.get_meta(&"section")
	rows["automatic"] = _state_row(box, "SYNC_AUTOMATIC")
	_label(box, 17, Style.MUTED).text = "SYNC_AUTOMATIC_HINT"
	box.add_child(HSeparator.new())
	_label(box, 17, Style.MUTED).text = "SYNC_LOCAL_RIDES_HINT"
	local_rides = _button(box, "SYNC_LOCAL_RIDES", Callable())

## What synchronizes. Signing in turns all of it on, so these are states and not switches.
func _build_data(parent: Container) -> void:
	var box := _section(parent, "SYNC_SECTION_DATA", '<ellipse cx="12" cy="5.5" rx="8" ry="3"/><path d="M4 5.5v13c0 1.7 3.6 3 8 3s8-1.3 8-3v-13M4 12c0 1.7 3.6 3 8 3s8-1.3 8-3"/>')
	data_section = box.get_meta(&"section")
	for entry in [["rides", "SYNC_DATA_RIDES"], ["rider", "SYNC_DATA_RIDER"], ["catalog", "SYNC_FIELD_CATALOG_RIDER"],
			["tournaments", "SYNC_DATA_TOURNAMENTS"], ["radio", "SYNC_DATA_RADIO"]]:
		rows[entry[0]] = _state_row(box, entry[1])

## What happened last, what is waiting and what needs attention.
func _build_status(parent: Container) -> void:
	var box := _section(parent, "SYNC_SECTION_STATUS", '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>')
	status_section = box.get_meta(&"section")
	# What needs attention comes first, so it is in view without scrolling.
	detail = _label(box, 18)
	resolve_conflict = _button(box, "SYNC_CONFLICT_OPEN", _show_conflict)
	resolve_conflict.size_flags_horizontal = SIZE_SHRINK_BEGIN
	status_tiles = HBoxContainer.new()
	status_tiles.add_theme_constant_override("separation", 16)
	box.add_child(status_tiles)
	last_run = _tile(status_tiles, "SYNC_LAST_RUN_LABEL")
	pending = _tile(status_tiles, "SYNC_PENDING_LABEL")

func _section(parent: Container, title: String, mark: String) -> VBoxContainer:
	var section := VBoxContainer.new()
	section.size_flags_horizontal = SIZE_EXPAND_FILL
	section.size_flags_stretch_ratio = 1.0
	section.add_theme_constant_override("separation", 6)
	parent.add_child(section)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	section.add_child(head)
	var icon := TextureRect.new()
	icon.texture = Style.icon(mark, Style.LOGO_BLUE)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	head.add_child(icon)
	var heading := _label(head, 24, Style.NAVY)
	heading.text = title
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.add_theme_font_override("font", Style.display())
	var card := PanelContainer.new()
	card.size_flags_vertical = SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Style.panel(Style.IVORY, Style.LINE, 14, 12))
	section.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	box.set_meta(&"section", section)
	return box

func _state_row(parent: Container, caption: String) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var icon := TextureRect.new()
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(icon)
	var label := _label(row, 19)
	label.text = caption
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	var state := _label(row, 17)
	state.autowrap_mode = TextServer.AUTOWRAP_OFF
	return {"icon": icon, "state": state}

func _tile(parent: Container, caption: String) -> Label:
	var card := PanelContainer.new()
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Style.panel(Style.ICE, Color.TRANSPARENT, 10, 10))
	parent.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	card.add_child(box)
	_label(box, 16, Style.MUTED).text = caption
	return _label(box, 24)

func _set_state(id: String, state: String) -> void:
	var look: Array = {
		"SYNC_ON": ['<circle cx="12" cy="12" r="9" fill="#3a8b61"/><path d="m8 12.5 2.8 2.8L16 9.5" stroke="#ffffff"/>', Color("2a7a50")],
		"SYNC_NEEDS_PERMISSION": ['<circle cx="12" cy="12" r="9" fill="#b05224"/><path d="M12 7.5v5.5M12 16.4v.1" stroke="#ffffff"/>', Color("b05224")],
	}.get(state, ['<circle cx="12" cy="12" r="9"/><path d="M8 12h8"/>', Style.MUTED])
	rows[id].icon.texture = Style.icon(look[0], look[1])
	rows[id].state.text = state
	rows[id].state.add_theme_color_override("font_color", look[1])

func _exit_tree() -> void:
	if is_instance_valid(conflict_dialog): conflict_dialog.queue_free()

func _label(parent: Container, font_size: int, colour := Style.INK) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(row: Control, key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.custom_minimum_size.y = 48
	button.size_flags_vertical = SIZE_SHRINK_CENTER
	if action.is_valid(): button.pressed.connect(action)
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
	sign_in_row.visible = handle.visible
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
	local_rides.visible = not sync_client.did().is_empty()
	var conflict: Variant = _current_conflict()
	var can_resolve: bool = transport and connected and not state.get("syncing", false) and conflict is Dictionary
	resolve_conflict.visible = transport and connected and conflict is Dictionary
	resolve_conflict.disabled = not can_resolve
	if not transport or not connected or not conflict is Dictionary:
		conflict_dialog.hide()
		if not conflict is Dictionary: shown_conflict = ""
	elif can_resolve and str(conflict.get("version", "")) != shown_conflict:
		_show_conflict()
	var known: String = sync_client.did()
	var nickname: String = str(account.handle) if connected else sync_client.account_handle(known)
	account_label.text = "@" + nickname.trim_prefix("@") if not nickname.is_empty() else (tr("SYNC_SIGNED_OUT") if known.is_empty() else known)
	account_did.text = known
	account_did.visible = not known.is_empty() and account_label.text != known
	for section in [sync_section, data_section]: section.visible = not known.is_empty()
	_refresh_rows(state, account)
	if preload("res://player_storage.gd").selection == "local":
		space_label.text = "PLAYER_LOCAL_SYNC_NOTE"
	elif not connected and not sync_client.did().is_empty():
		space_label.text = "SYNC_CACHED_PROFILE"
	elif not sync_client.platform_available:
		space_label.text = "SYNC_SERVICE_MISSING"
	elif not sync_client.reauth_message().is_empty():
		space_label.text = sync_client.reauth_message()
	elif browser_pending:
		space_label.text = "SYNC_BROWSER_PENDING"
	else:
		space_label.text = "SYNC_SPACE_READY" if state.get("spaceReady", false) else "SYNC_SPACE_WAITING"
	var messages: PackedStringArray = []
	status_tiles.visible = not known.is_empty()
	last_run.text = _moment(str(account.get("lastSync", ""))) if connected else "–"
	var local_pending: Array = sync_client.local.get_value("outbox", known, []) if not known.is_empty() else []
	pending.text = str(int(state.get("pending", 0)) + local_pending.size())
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
	detail.visible = not messages.is_empty()
	status_section.visible = status_tiles.visible or detail.visible or resolve_conflict.visible

func _refresh_rows(state: Dictionary, account: Variant) -> void:
	# Signing in turns everything on. Only an older sync service can still report otherwise.
	var automatic: bool = not account is Dictionary or bool(account.get("auto", true))
	_set_state("automatic", "SYNC_ON" if automatic else "SYNC_OFF")
	var rides: bool = automatic and (not account is Dictionary or sync_client.ride_consent().mode in ["new", "all"])
	_set_state("rides", "SYNC_ON" if rides else "SYNC_OFF")
	for id in ["rider", "catalog", "tournaments"]: _set_state(id, "SYNC_ON" if automatic else "SYNC_OFF")
	_set_state("radio", "SYNC_NEEDS_PERMISSION" if state.get("mediaError") == "MissingPermission" else ("SYNC_ON" if automatic else "SYNC_OFF"))

func _moment(iso: String) -> String:
	if iso in ["", "<null>"]: return tr("SYNC_NEVER")
	return preload("res://local_time.gd").moment(iso)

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
