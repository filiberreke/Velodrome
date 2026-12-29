extends VBoxContainer
## Settings → Strava: the rider account, by default through Vélodrome's own Strava app
## with an invitation code, or through an app that the player created.
const MenuStyle := preload("res://menu_theme.gd")
const AppCredentials := preload("res://strava_credentials.gd")
const API_SETTINGS_URL := "https://www.strava.com/settings/api"
var client: Node
var uploads: Node
var overview: VBoxContainer
var guide: VBoxContainer
var invite_box: VBoxContainer
var invite_input: LineEdit
var own_app: CheckButton
var own_box: VBoxContainer
var id_input: LineEdit
var secret_input: LineEdit
var reveal_button: Button
var save_button: Button
var app_message: Label
var account_status: Label
var account_message: Label
var connect_button: Button
var automatic: CheckBox
var guide_button: Button
var guide_back: Button
var saved_id := ""
var saved_secret := ""

func _ready() -> void:
	overview = _column(self, 12)
	guide = _column(self, 12)
	guide.hide()
	_build_account(overview)
	overview.add_child(HSeparator.new())
	_build_app(overview)
	_build_guide()
	if client != null: client.status_changed.connect(_on_status)
	uploads.status_changed.connect(_on_status)
	refresh()

func _column(parent: Control, separation: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box

func _text(parent: Control, text: String, size: int = 18, colour: Color = MenuStyle.INK) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label

func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	return row

func _form(parent: Control) -> GridContainer:
	var form := GridContainer.new()
	form.columns = 2
	form.add_theme_constant_override("h_separation", 20)
	form.add_theme_constant_override("v_separation", 10)
	parent.add_child(form)
	return form

func _field(form: GridContainer, caption: String) -> LineEdit:
	var label := Label.new()
	label.text = caption
	form.add_child(label)
	var input := LineEdit.new()
	input.accessibility_name = tr(caption)
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.custom_minimum_size.y = 48
	return input

func _build_app(box: VBoxContainer) -> void:
	own_app = CheckButton.new()
	own_app.text = "STRAVA_OWN_APP"
	own_app.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	own_app.toggled.connect(_toggle_own_app)
	box.add_child(own_app)
	own_box = _column(box, 10)
	box = own_box
	_text(box, "STRAVA_APP_INTRO", 18, MenuStyle.MUTED)
	var form := _form(box)
	id_input = _field(form, "STRAVA_APP_CLIENT_ID")
	form.add_child(id_input)
	secret_input = _field(form, "STRAVA_APP_CLIENT_SECRET")
	secret_input.secret = true
	var row := _row(form)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(secret_input)
	reveal_button = _button(row, "STRAVA_APP_SHOW", func(): _reveal(secret_input.secret))
	var actions := _row(box)
	save_button = _button(actions, "STRAVA_APP_SAVE", func(): apply(true))
	guide_button = _button(actions, "STRAVA_APP_GUIDE", func(): _show_guide(true))
	app_message = _text(box, "", 18, MenuStyle.WOOD)
	for input in [id_input, secret_input]:
		input.text_changed.connect(func(_text: String): app_message.text = "")

func _build_account(box: VBoxContainer) -> void:
	_text(box, "STRAVA_ACCOUNT_HEADING", 22, MenuStyle.BLUE)
	account_status = _text(box, "", 24)
	invite_box = _column(box, 8)
	invite_box.size_flags_vertical = Control.SIZE_FILL
	var form := _form(invite_box)
	invite_input = _field(form, "STRAVA_INVITE_CODE")
	form.add_child(invite_input)
	_text(invite_box, "STRAVA_INVITE_HINT", 17, MenuStyle.MUTED)
	automatic = CheckBox.new()
	automatic.text = "ACTIVITY_AUTO_UPLOAD"
	automatic.toggled.connect(uploads.set_auto_upload)
	box.add_child(automatic)
	connect_button = _button(box, "", _connect_account)
	MenuStyle.primary(connect_button)
	account_message = _text(box, "", 18, MenuStyle.WOOD)

func _build_guide() -> void:
	var actions := _row(guide)
	guide_back = _button(actions, "STRAVA_GUIDE_BACK", func(): _show_guide(false))
	_button(actions, "STRAVA_GUIDE_OPEN_API", func(): OS.shell_open(API_SETTINGS_URL))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	guide.add_child(scroll)
	var columns := _row(scroll)
	columns.add_theme_constant_override("separation", 36)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for sections in [["STEP_APP", "STEP_DETAILS", "STEP_CONNECT"], ["DIFFERENCE", "PROBLEMS"]]:
		var column := _column(columns, 8)
		for section in sections:
			_text(column, "STRAVA_GUIDE_%s_TITLE" % section, 19, MenuStyle.BLUE)
			_text(column, "STRAVA_GUIDE_%s" % section, 17)

func _show_guide(shown: bool) -> void:
	guide.visible = shown
	overview.visible = not shown
	(guide_back if shown else guide_button).grab_focus()

func _reveal(shown: bool) -> void:
	secret_input.secret = not shown
	reveal_button.text = "STRAVA_APP_HIDE" if shown else "STRAVA_APP_SHOW"

## Called whenever Settings opens; unsaved input is dropped, as on the other tabs.
func refresh() -> void:
	guide.hide()
	overview.show()
	_reveal(false)
	app_message.text = ""
	account_message.text = ""
	automatic.set_pressed_no_signal(uploads.auto_upload)
	if client != null:
		client.load_app_config()
		client.load_profile_tokens()
		invite_input.text = client.invite()
		own_app.set_pressed_no_signal(client.app_configured())
	_load_own_app()
	_refresh_account()

func _load_own_app() -> void:
	var details := AppCredentials.own_app()
	saved_id = details.id
	saved_secret = details.secret
	id_input.text = saved_id
	secret_input.text = saved_secret

func _toggle_own_app(own: bool) -> void:
	app_message.text = ""
	account_message.text = ""
	if own:
		_load_own_app()
		# Details that were switched off earlier are in use again right away.
		if AppCredentials.problem(saved_id, saved_secret).is_empty() and client.save_app(saved_id, saved_secret) != OK:
			app_message.text = "STRAVA_APP_SAVE_FAILED"
	elif client.app_configured() and client.use_shared_app() != OK:
		own_app.set_pressed_no_signal(true)
		app_message.text = "STRAVA_APP_SAVE_FAILED"
	_refresh_account()

func _refresh_account() -> void:
	own_box.visible = own_app.button_pressed
	invite_box.visible = not own_app.button_pressed
	var connected: bool = client != null and client.has_account()
	account_status.text = tr("DISPLAY_SETTINGS_ACCOUNT_CONNECTED") if connected else tr("DISPLAY_SETTINGS_NO_ACCOUNT_CONNECTED_YET")
	if connected:
		var athlete := str(client.tokens.get_value("tokens", "athlete_name", ""))
		if not athlete.is_empty(): account_status.text += " · " + athlete
	connect_button.text = "DISPLAY_SETTINGS_RECONNECT_STRAVA" if connected else "DISPLAY_SETTINGS_CONNECT_YOUR_STRAVA_ACCOUNT"

func _on_status(message: String) -> void:
	account_message.text = message
	_refresh_account()

## Saves the invitation code or edited app details. Returns false, with an explanation, when they are not usable.
func apply(confirm: bool = false) -> bool:
	if client == null: return true
	if not own_app.button_pressed:
		if invite_input.text.strip_edges() != client.invite() and client.save_invite(invite_input.text) != OK:
			account_message.text = "STRAVA_APP_SAVE_FAILED"
			return false
		return true
	var id := id_input.text.strip_edges()
	var secret := secret_input.text.strip_edges()
	id_input.text = id
	secret_input.text = secret
	var changed := id != saved_id or secret != saved_secret
	if not changed and not confirm: return true
	var removing := id.is_empty() and secret.is_empty()
	var problem := "" if removing and not saved_id.is_empty() else AppCredentials.problem(id, secret)
	if problem.is_empty() and client.save_app(id, secret) != OK: problem = "STRAVA_APP_SAVE_FAILED"
	app_message.text = problem
	if not problem.is_empty():
		_show_guide(false)
		(secret_input if problem == "STRAVA_APP_SECRET_INVALID" else id_input).grab_focus()
		return false
	var app_changed := id != saved_id
	# After removal, details from strava_config.cfg apply again, if there are any.
	_load_own_app()
	own_app.set_pressed_no_signal(client.app_configured())
	_reveal(false)
	if removing: account_message.text = "STRAVA_APP_REMOVED"
	app_message.text = "" if removing else "STRAVA_APP_SAVED_CONNECT" if app_changed else "STRAVA_APP_SAVED"
	_refresh_account()
	return true

func _connect_account() -> void:
	var empty := id_input.text.strip_edges().is_empty() and secret_input.text.strip_edges().is_empty()
	if own_app.button_pressed and empty:
		app_message.text = "STRAVA_APP_BOTH_REQUIRED"
		id_input.grab_focus()
	elif apply(): client.reconnect()
