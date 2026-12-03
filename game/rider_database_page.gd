extends VBoxContainer

signal edit_requested(rider: Dictionary)
signal add_requested

const Catalog := preload("res://rider_catalog.gd")
const Flags := preload("res://national_flags.gd")
const Passport := preload("res://rider_passport.gd")
const Style := preload("res://menu_theme.gd")
const CatalogStore := preload("res://rider_catalog_store.gd")
const CATEGORY_LABELS := {"": "RIDER_DATABASE_ALL_CATEGORIES", "men": "OMNIUM_CATEGORY_MEN", "women": "OMNIUM_CATEGORY_WOMEN"}
const COLUMN_LABELS := ["RIDER_DATABASE_NAME", "AVATAR_NATIONALITY", "AVATAR_CATEGORY", "RIDER_DATABASE_SPECIALITY"]

var source: Label
var search: LineEdit
var category: OptionButton
var table: Tree
var status: Label
var details: Label
var add_button: Button
var store: CatalogStore
var riders: Array[Dictionary] = []
var source_path := ""
var load_error := ""

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	source = Label.new()
	source.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	source.add_theme_color_override("font_color", Style.MUTED)
	add_child(source)

	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 12)
	add_child(filters)
	search = LineEdit.new()
	search.placeholder_text = "RIDER_DATABASE_SEARCH"
	search.clear_button_enabled = true
	search.custom_minimum_size.y = 46
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filters.add_child(search)
	category = OptionButton.new()
	for key in CATEGORY_LABELS:
		category.add_item(CATEGORY_LABELS[key])
		category.set_item_metadata(category.item_count - 1, key)
	filters.add_child(category)
	var refresh := Button.new()
	refresh.text = "RIDER_DATABASE_RELOAD"
	refresh.pressed.connect(func(): store.reload(); reload())
	filters.add_child(refresh)
	add_button = Button.new()
	add_button.text = "RIDER_DATABASE_ADD"
	Style.primary(add_button)
	add_button.pressed.connect(func(): add_requested.emit())
	filters.add_child(add_button)

	table = Tree.new()
	table.columns = COLUMN_LABELS.size()
	table.column_titles_visible = true
	table.hide_root = true
	table.select_mode = Tree.SELECT_ROW
	table.custom_minimum_size.y = 190
	table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table.set_column_expand_ratio(0, 3)
	table.set_column_expand_ratio(1, 2)
	table.add_theme_stylebox_override("focus", Style.focus_ring())
	table.add_theme_color_override("title_button_color", Style.INK)
	for state in ["hovered", "hovered_dimmed"]:
		table.add_theme_stylebox_override(state, Style.panel(Style.PALE, Color.TRANSPARENT, 4, 4))
		table.add_theme_color_override("font_" + state + "_color", Style.INK)
	for state in ["hovered_selected", "hovered_selected_focus"]:
		table.add_theme_stylebox_override(state, Style.panel(Style.BLUE.lightened(0.10), Color.TRANSPARENT, 4, 4))
	table.add_theme_color_override("font_hovered_selected_color", Color.WHITE)
	var heading := Style.panel(Style.PALE, Style.LINE, 8, 4)
	for state in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		table.add_theme_stylebox_override(state, heading)
	add_child(table)

	details = Label.new()
	details.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(details)
	status = Label.new()
	status.add_theme_color_override("font_color", Style.MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	search.text_changed.connect(func(_value: String): _populate())
	category.item_selected.connect(func(_index: int): _populate())
	table.item_selected.connect(_update_details)
	table.item_activated.connect(func(): _edit_row(table.get_selected()))
	table.gui_input.connect(_table_input)
	_localize()

func reload(preferred_id: String = "") -> void:
	store.ensure_loaded()
	source_path = store.source_path
	load_error = store.error
	riders.clear()
	if load_error.is_empty():
		riders = Catalog.entries(store.config)
	if not preferred_id.is_empty():
		search.text = ""
		category.select(0)
	_localize(preferred_id)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_localize()

func _localize(preferred_id: String = "") -> void:
	search.accessibility_name = tr("RIDER_DATABASE_SEARCH")
	category.accessibility_name = tr("AVATAR_CATEGORY")
	table.accessibility_name = tr("MENU_RIDER_DATABASE")
	for column in COLUMN_LABELS.size():
		table.set_column_title(column, tr(COLUMN_LABELS[column]))
	source.text = tr("RIDER_DATABASE_SOURCE") % source_path if not source_path.is_empty() else ""
	source.tooltip_text = source_path
	source.visible = not source_path.is_empty()
	_populate(preferred_id)

func _populate(preferred_id: String = "") -> void:
	var previous := table.get_selected()
	var selected_id := preferred_id
	if selected_id.is_empty() and previous != null:
		selected_id = String(previous.get_metadata(0).id)
	add_button.disabled = not load_error.is_empty()
	table.clear()
	var root := table.create_item()
	var query := search.text.strip_edges().to_lower()
	var filter := String(category.get_selected_metadata())
	var selected: TreeItem
	var count := 0
	for rider in riders:
		if not filter.is_empty() and rider.category != filter: continue
		var country := Passport.country_name(rider.country)
		var searchable := "%s %s %s %s" % [rider.name, country, rider.country, rider.id]
		if not query.is_empty() and not searchable.to_lower().contains(query): continue
		var row := table.create_item(root)
		row.set_metadata(0, rider)
		row.set_text(0, rider.name)
		row.set_tooltip_text(0, tr("RIDER_DATABASE_EDIT"))
		row.set_text(1, country)
		row.set_icon(1, Flags.texture(rider.country))
		row.set_icon_max_width(1, 26)
		row.set_text(2, tr(CATEGORY_LABELS[rider.category]))
		row.set_text(3, tr(Catalog.TYPES[rider.profile]))
		if selected == null or rider.id == selected_id:
			selected = row
		count += 1
	if selected != null:
		selected.select(0)
		table.scroll_to_item(selected)
	_update_details()
	if not load_error.is_empty():
		status.text = tr("RIDER_DATABASE_LOAD_ERROR") + "\n" + load_error
	elif riders.is_empty():
		status.text = "RIDER_DATABASE_EMPTY"
	elif count == 0:
		status.text = "RIDER_DATABASE_NO_MATCH"
	else:
		status.text = tr("RIDER_DATABASE_COUNT") % [count, riders.size()]

func _update_details() -> void:
	var row := table.get_selected()
	details.visible = row != null
	if row == null: return
	var rider: Dictionary = row.get_metadata(0)
	details.text = tr("RIDER_DATABASE_DETAILS") % [rider.id, roundi(rider.cp_w), roundi(rider.max_power_w), roundi(rider.w_prime_j)]

func _table_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if table.get_column_at_position(event.position) == 0:
			_edit_row(table.get_item_at_position(event.position))

func _edit_row(row: TreeItem) -> void:
	if row != null and row.get_metadata(0) is Dictionary:
		edit_requested.emit(row.get_metadata(0))
