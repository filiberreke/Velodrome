extends PanelContainer
## Page panel with the fastest times on each cobbled sector. Stays hidden until the
## player has found the road out of the stadium and set a first time.
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
const MenuTheme := preload("res://menu_theme.gd")
const PREVIEW := 3 ## Rows beside the start button; the result page shows all ten.
const NAMES := {"crupelandt": "Espace Charles Crupelandt", "arbre": "Carrefour de l'Arbre", "arenberg": "Trouée d'Arenberg"}
const STARS := {"crupelandt": 1, "arbre": 5, "arenberg": 5}
var records := Records.new()
var filled := false ## Known since the last refresh; the page asks every frame.
var columns: HBoxContainer
var title: Label

func _ready() -> void:
	name = "CobbleRanking"
	add_theme_stylebox_override("panel", MenuTheme.panel(Color("fffdf8"), Color("d2d9df"), 14, 10))
	custom_minimum_size = Vector2(900, 150)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	title = _label(box, "", 23)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_NONE
	box.add_child(scroll)
	columns = HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 26)
	scroll.add_child(columns)
	refresh()

func _label(parent: Node, text: String, size: int, width := 0.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var node := Label.new()
	node.text = text
	node.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	node.add_theme_font_size_override("font_size", size)
	node.custom_minimum_size.x = width
	node.horizontal_alignment = align
	parent.add_child(node)
	return node

func refresh(preview := false) -> void:
	if columns == null: return
	records.refresh()
	filled = records.has_times()
	var mode := "pc"
	for key in Records.SECTORS:
		if not records.times("trainer", key).is_empty(): mode = "trainer"
	title.text = tr("TOUR_RANKING") + ("" if mode == "trainer" else " · " + tr("TOUR_RANKING_PC"))
	var wins := records.victories()
	if not wins.is_empty(): title.text += "    ·    " + tr("TOUR_RANKING_WINS") % wins
	for child in columns.get_children():
		columns.remove_child(child)
		child.queue_free()
	for key in Records.SECTORS:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(column)
		_label(column, "%s  %s" % [NAMES[key], "★".repeat(STARS[key])], 19)
		var list := records.times(mode, key)
		if list.is_empty(): _label(column, tr("TOUR_RANKING_EMPTY"), 17)
		for i in mini(PREVIEW if preview else Records.KEEP, list.size()):
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			column.add_child(row)
			_label(row, "%d" % (i + 1), 18, 24.0, HORIZONTAL_ALIGNMENT_RIGHT)
			_label(row, Records.clock(float(list[i].seconds)), 18, 84.0, HORIZONTAL_ALIGNMENT_RIGHT)
			_label(row, "%.0f W" % float(list[i].get("watts", 0.0)), 18, 64.0, HORIZONTAL_ALIGNMENT_RIGHT)
			_label(row, Records.date(list[i]) + Records.remarks(list[i]), 16)
