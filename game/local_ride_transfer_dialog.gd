extends ConfirmationDialog

const Storage := preload("res://player_storage.gd")
const Transfer := preload("res://local_ride_transfer.gd")
var sync_client: Node
var account := ""
var source: OptionButton
var explanation: Label
var outcome: Label
var body: ScrollContainer

func _ready() -> void:
	sync_client = get_node("/root/AccountSync")
	title = "SYNC_LOCAL_RIDES"
	ok_button_text = "SYNC_LOCAL_RIDES_CONFIRM"
	cancel_button_text = "SYNC_CONFLICT_LATER"
	dialog_hide_on_ok = false
	# Wrapped labels can briefly report a very tall minimum before layout.
	# Keep that minimum inside a scrollable body, above the dialog buttons.
	body = ScrollContainer.new()
	body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	body.add_child(content)
	source = OptionButton.new()
	source.custom_minimum_size.y = 44
	source.fit_to_longest_item = false
	source.clip_text = true
	source.item_selected.connect(func(_index: int): _preview())
	content.add_child(source)
	explanation = Label.new()
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(explanation)
	outcome = Label.new()
	outcome.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(outcome)
	confirmed.connect(_transfer)
	sync_client.changed.connect(func():
		if visible and sync_client.did() != account: hide())
	get_parent().get_window().size_changed.connect(_on_parent_size_changed)

func open_for_current_account() -> void:
	account = sync_client.did()
	if account.is_empty(): return
	source.clear()
	for id in Storage.profiles():
		source.add_item(Storage.local_name(id, str(Storage.profiles()[id])))
		source.set_item_metadata(source.item_count - 1, id)
	outcome.text = ""
	_preview()
	body.scroll_vertical = 0
	_fit_to_parent()
	get_cancel_button().grab_focus()

func _fit_to_parent() -> void:
	var available := get_parent().get_window().get_visible_rect().size
	body.custom_minimum_size = Vector2(minf(640.0, maxf(0.0, available.x * 0.9 - 36.0)), minf(320.0, available.y * 0.4))
	popup_centered_clamped(Vector2i(720, 460), 0.9)

func _on_parent_size_changed() -> void:
	if visible: _fit_to_parent()

func _preview() -> void:
	var count := Transfer.candidates(str(source.get_selected_metadata()), account).size()
	var label: String = sync_client.account_handle(account)
	label = account if label.is_empty() else "@" + label + " (" + account + ")"
	explanation.text = tr("SYNC_LOCAL_RIDES_EXPLAIN") % [count, label]
	get_ok_button().disabled = count == 0

func _transfer() -> void:
	if sync_client.did() != account: return
	get_ok_button().disabled = true
	var result: Dictionary = sync_client.import_local_rides(str(source.get_selected_metadata()), account)
	outcome.text = tr("SYNC_LOCAL_RIDES_RESULT") % [result.copied, result.existing, result.failed]
	_preview()
