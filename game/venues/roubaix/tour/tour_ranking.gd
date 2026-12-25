extends PanelContainer
## Page panel with the fastest times on each cobbled sector. Stays hidden until the
## player has found the road out of the stadium and set a first time.
const Records := preload("res://venues/roubaix/tour/tour_records.gd")
const MenuTheme := preload("res://menu_theme.gd")
const PREVIEW := 3 ## Rows beside the start button; the result page shows all ten.
const NAMES := {"crupelandt": "Espace Charles Crupelandt", "arbre": "Carrefour de l'Arbre", "arenberg": "Trouée d'Arenberg",
	"kwaremont": "Oude Kwaremont", "paterberg": "Paterberg", "koppenberg": "Koppenberg", "nokere": "Nokereberg", "tiegem": "Tiegemberg",
	"redoute": "La Redoute", "rosier": "Col du Rosier", "stockeu": "Stockeu", "faucons": "Roche-aux-Faucons"}
const STARS := {"crupelandt": 1, "arbre": 5, "arenberg": 5, "kwaremont": 4, "paterberg": 5, "koppenberg": 5, "nokere": 2, "tiegem": 2, "redoute": 5, "rosier": 4, "stockeu": 5, "faucons": 4}
var records := Records.new()
var flanders := false ## Rode climbs too, in Flanders or in the Ardennes.
var filled := false ## Known since the last refresh; the page asks every frame.
var columns: GridContainer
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
	columns = GridContainer.new()
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("h_separation", 26)
	columns.add_theme_constant_override("v_separation", 4)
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
	# The climbs of a region join the list once somebody has ridden there.
	var keys := Records.SECTORS.slice(0, 3)
	flanders = false
	for region in Records.REGIONS.values():
		if not region.any(func(key: String) -> bool: return not records.times(mode, key).is_empty()): continue
		flanders = true
		keys.append_array(region)
	columns.columns = 4 if flanders else 3
	custom_minimum_size.y = 158 if keys.size() <= 8 and flanders else (212 if flanders else 150)
	if flanders: title.text = title.text.replace(tr("TOUR_RANKING"), tr("TOUR_RANKING_FLANDERS"))
	var rows := Records.KEEP if not preview else (1 if flanders else PREVIEW)
	for key in keys:
		var column := VBoxContainer.new()
		if flanders: column.add_theme_constant_override("separation", 0)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(column)
		_label(column, "%s  %s" % [NAMES[key], "★".repeat(STARS[key])], 19)
		var list := records.times(mode, key)
		if list.is_empty(): _label(column, tr("TOUR_RANKING_EMPTY"), 17)
		for i in mini(rows, list.size()):
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			column.add_child(row)
			_label(row, "%d" % (i + 1), 18, 24.0, HORIZONTAL_ALIGNMENT_RIGHT)
			_label(row, Records.clock(float(list[i].seconds)), 18, 84.0, HORIZONTAL_ALIGNMENT_RIGHT)
			_label(row, "%.0f W" % float(list[i].get("watts", 0.0)), 18, 64.0, HORIZONTAL_ALIGNMENT_RIGHT)
			_label(row, Records.date(list[i]) + Records.remarks(list[i]), 16)
