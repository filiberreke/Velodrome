extends Control
## Chromium renders into a Godot control within the training HUD.
signal mode_changed(enabled: bool)
signal graph_visibility_changed(shown: bool)

const PROVIDERS := {
	"YouTube": "https://www.youtube.com/",
	"Dailymotion": "https://www.dailymotion.com/",
	"Vimeo": "https://vimeo.com/",
	"PeerTube": "https://framatube.org/",
	"VRT MAX": "https://www.vrt.be/vrtmax/",
}

var active := false
var session_ready := false
var available := false
var graph_expanded := true
var toggle_button: Button
var toolbar: HBoxContainer
var address: LineEdit
var footer: HBoxContainer
var graph_toggle_button: Button
var status: Label
var browser_area: Control
var browser: Control
var audio_player: AudioStreamPlayer
var https_url := RegEx.create_from_string("^https://[a-zA-Z0-9.-]+(?::[0-9]+)?(?:[/?#][^\\s]*)?$")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var display := DisplayServer.get_name().to_lower()
	available = ClassDB.class_exists("CefTexture") and display != "headless"
	audio_player = AudioStreamPlayer.new()
	add_child(audio_player)
	set_process(false)

	toggle_button = Button.new()
	toggle_button.text = "TRAINING_MEDIA_MODE"
	toggle_button.disabled = true
	toggle_button.tooltip_text = "" if available else tr("TRAINING_MEDIA_CEF_UNAVAILABLE")
	_place(toggle_button, 442, 32, 582, 80)
	toggle_button.pressed.connect(func(): set_active(not active))

	toolbar = HBoxContainer.new()
	# Leave space for the trainer connection and settings buttons on the right.
	_place(toolbar, 594, 32, -804, 80, true)
	var providers := MenuButton.new()
	providers.text = "TRAINING_MEDIA_PROVIDER"
	providers.flat = false
	var provider_menu := providers.get_popup()
	for service in PROVIDERS:
		provider_menu.add_item(service)
	provider_menu.id_pressed.connect(func(index: int): _navigate(PROVIDERS.values()[index]))
	toolbar.add_child(providers)
	address = LineEdit.new()
	address.placeholder_text = "https://…"
	address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	address.text_submitted.connect(_navigate)
	toolbar.add_child(address)
	var open := Button.new()
	open.text = "TRAINING_MEDIA_OPEN"
	open.pressed.connect(func(): _navigate(address.text))
	toolbar.add_child(open)

	footer = HBoxContainer.new()
	_place(footer, 442, 0, -32, 0, true)
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	status = Label.new()
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(status)
	graph_toggle_button = Button.new()
	graph_toggle_button.pressed.connect(func():
		graph_expanded = not graph_expanded
		_update_graph_layout()
	)
	footer.add_child(graph_toggle_button)
	browser_area = Control.new()
	browser_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	browser_area.clip_contents = true
	_place(browser_area, 442, 250, -32, 250, true)
	browser_area.anchor_bottom = 1.0
	_update_graph_layout()

	toolbar.hide()
	footer.hide()
	browser_area.hide()
	visibility_changed.connect(func(): if not is_visible_in_tree(): set_active(false))


func _place(control: Control, left: float, top: float, right: float, bottom: float, stretch_right := false) -> void:
	add_child(control)
	control.anchor_right = 1.0 if stretch_right else 0.0
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom


func reserve_ftp_space(reserve: bool) -> void:
	var right_offset := -442.0 if reserve else -32.0
	footer.offset_right = right_offset
	browser_area.offset_right = right_offset


func set_session_ready(ready_to_show: bool) -> void:
	session_ready = ready_to_show
	toggle_button.disabled = not (available and session_ready)
	if not session_ready:
		graph_expanded = true
		set_active(false)


func set_active(enabled: bool) -> void:
	if enabled == active or (enabled and (not available or not session_ready or not is_visible_in_tree())):
		return
	active = enabled
	toolbar.visible = enabled
	footer.visible = enabled
	browser_area.visible = enabled
	toggle_button.text = "TRAINING_PISTE_MODE" if enabled else "TRAINING_MEDIA_MODE"
	_update_graph_layout()
	if enabled:
		mode_changed.emit(true)
		_open_browser()
	else:
		set_process(false)
		audio_player.stop()
		audio_player.stream = null
		if is_instance_valid(browser):
			browser.hide()
			browser.queue_free()
			browser = null
		mode_changed.emit(false)


func has_browser_focus() -> bool:
	if not active or not is_instance_valid(browser):
		return false
	var focused := get_viewport().gui_get_focus_owner()
	# CEF gives its own child LineEdit focus when editing a webpage field.
	return focused != null and (focused == browser or browser.is_ancestor_of(focused))


func _process(_delta: float) -> void:
	if not audio_player.playing:
		if not browser.has_audio_data():
			return
		audio_player.stream = browser.create_audio_stream()
		audio_player.play()
	var playback := audio_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback != null:
		browser.push_audio_to_playback(playback)


func _update_graph_layout() -> void:
	graph_visibility_changed.emit(not active or graph_expanded)
	var footer_top := -290.0 if graph_expanded else -60.0
	footer.offset_top = footer_top
	footer.offset_bottom = footer_top + 34.0
	browser_area.offset_bottom = footer_top - 8.0
	graph_toggle_button.text = "TRAINING_MEDIA_COLLAPSE_GRAPH" if graph_expanded else "TRAINING_MEDIA_EXPAND_GRAPH"


func _open_browser() -> void:
	browser = ClassDB.instantiate("CefTexture") as Control
	# Velodrome uses the Compatibility renderer on every platform.
	browser.set("enable_accelerated_osr", false)
	browser.set("background_color", Color("101722"))
	browser.set("url", "about:blank")
	browser.size = browser_area.size
	browser.load_started.connect(_page_loading.bind(browser), CONNECT_DEFERRED)
	browser.load_finished.connect(_page_loaded.bind(browser), CONNECT_DEFERRED)
	browser.load_error.connect(_page_load_failed.bind(browser), CONNECT_DEFERRED)
	browser_area.add_child(browser)
	browser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(browser.is_audio_capture_enabled())
	_navigate(PROVIDERS["YouTube"] if address.text.is_empty() else address.text)


func _navigate(raw_url: String) -> void:
	if not is_instance_valid(browser):
		return
	var url := raw_url.strip_edges()
	if https_url.search(url) == null:
		status.text = tr("TRAINING_MEDIA_INVALID_URL")
		return
	address.text = url
	status.text = tr("TRAINING_MEDIA_LOADING")
	browser.set("url", url)


func _page_loading(url: String, source: Control) -> void:
	if source == browser and url != "about:blank":
		status.text = tr("TRAINING_MEDIA_LOADING")


func _page_loaded(url: String, code: int, source: Control) -> void:
	if source == browser and url != "about:blank" and code > 0:
		status.text = tr("TRAINING_MEDIA_LOAD_FAILED") % code if code >= 400 else ""


func _page_load_failed(_url: String, code: int, _error: String, source: Control) -> void:
	if source == browser and code != -3: # CEF cancels the old request during navigation.
		status.text = tr("TRAINING_MEDIA_LOAD_FAILED") % code
