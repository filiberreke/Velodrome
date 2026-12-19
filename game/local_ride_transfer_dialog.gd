extends ConfirmationDialog

const Storage := preload("res://player_storage.gd")
const Transfer := preload("res://local_ride_transfer.gd")
var sync_client: Node
var account := ""
var source: OptionButton
var explanation: Label
var outcome: Label

func _ready() -> void:
	sync_client = get_node("/root/AccountSync")
	title = "SYNC_LOCAL_RIDES"
	ok_button_text = "SYNC_LOCAL_RIDES_CONFIRM"
	cancel_button_text = "SYNC_CONFLICT_LATER"
	dialog_hide_on_ok = false
	var content := VBoxContainer.new()
	content.custom_minimum_size.x = 560
	content.add_theme_constant_override("separation", 14)
	add_child(content)
	source = OptionButton.new()
	source.custom_minimum_size.y = 44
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

func open_for_current_account() -> void:
	account = sync_client.did()
	if account.is_empty(): return
	source.clear()
	for id in Storage.profiles():
		source.add_item(Storage.local_name(id, str(Storage.profiles()[id])))
		source.set_item_metadata(source.item_count - 1, id)
	outcome.text = ""
	_preview()
	popup_centered(Vector2i(640, 360))
	get_cancel_button().grab_focus()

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
