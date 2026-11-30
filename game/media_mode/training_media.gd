extends Control
## WRY draws a native child window. Keep its rectangle clear of Godot HUD controls.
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
var https_url := RegEx.create_from_string("^https://[a-zA-Z0-9.-]+(?::[0-9]+)?(?:[/?#][^\\s]*)?$")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var display := DisplayServer.get_name().to_lower()
	available = ClassDB.class_exists("WebView") and display != "headless"
	if OS.get_name() == "Linux":
		available = available and display == "x11" and OS.get_environment("GDK_BACKEND") in ["", "x11"]

	toggle_button = Button.new()
	toggle_button.text = "TRAINING_MEDIA_MODE"
	toggle_button.disabled = true
	toggle_button.tooltip_text = "" if available else tr("TRAINING_MEDIA_WRY_UNAVAILABLE")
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
	_place(browser_area, 442, 250, -32, 250, true)
	browser_area.anchor_bottom = 1.0
	_update_graph_layout()
	browser_area.resized.connect(_resize_browser)
	# Stretch can change physical pixels with the logical HUD size held constant.
	get_window().size_changed.connect(_resize_browser, CONNECT_DEFERRED)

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
		if is_instance_valid(browser):
			browser.hide()
			browser.queue_free()
			browser = null
		mode_changed.emit(false)


func _update_graph_layout() -> void:
	graph_visibility_changed.emit(not active or graph_expanded)
	var footer_top := -290.0 if graph_expanded else -60.0
	footer.offset_top = footer_top
	footer.offset_bottom = footer_top + 34.0
	browser_area.offset_bottom = footer_top - 8.0
	graph_toggle_button.text = "TRAINING_MEDIA_COLLAPSE_GRAPH" if graph_expanded else "TRAINING_MEDIA_EXPAND_GRAPH"


func _open_browser() -> void:
	if OS.get_name() == "Linux" and OS.get_environment("GDK_BACKEND").is_empty():
		OS.set_environment("GDK_BACKEND", "x11")
	browser = ClassDB.instantiate("WebView") as Control
	browser.set("full_window_size", false)
	if OS.get_name() != "Linux":
		browser.set("data_directory", "user://training_media")
	browser.set("devtools", false)
	browser.set("clipboard", false)
	browser.set("focused_when_created", false)
	browser.set("forward_input_events", false)
	browser.set("url", "about:blank")
	if browser.has_signal("page_load_finished"):
		browser.page_load_started.connect(_page_loading.bind(browser), CONNECT_DEFERRED)
		browser.page_load_finished.connect(_page_loaded.bind(browser), CONNECT_DEFERRED)
	browser_area.add_child(browser)
	_resize_browser()
	_navigate(PROVIDERS["YouTube"] if address.text.is_empty() else address.text)


func _resize_browser() -> void:
	if not is_instance_valid(browser):
		return
	# WRY submits get_screen_position() with the unscaled Control size to WRY's
	# native bounds API. Convert both to client pixels using the window stretch.
	var window := get_window()
	var transform := window.get_final_transform() * browser_area.get_global_transform_with_canvas()
	var origin := transform.origin.round()
	browser.position = browser_area.get_screen_transform().affine_inverse() * origin
	browser.size = (transform.basis_xform(browser_area.size)).round()
	browser.call("resize")


func _navigate(raw_url: String) -> void:
	if not is_instance_valid(browser):
		return
	var url := raw_url.strip_edges()
	if https_url.search(url) == null:
		status.text = tr("TRAINING_MEDIA_INVALID_URL")
		return
	address.text = url
	status.text = tr("TRAINING_MEDIA_LOADING") if browser.has_signal("page_load_finished") else ""
	browser.call("load_url", url)


func _page_loading(url: String, source: Control) -> void:
	if source == browser and url != "about:blank":
		status.text = tr("TRAINING_MEDIA_LOADING")


func _page_loaded(url: String, source: Control) -> void:
	if source == browser and url != "about:blank":
		status.text = ""
