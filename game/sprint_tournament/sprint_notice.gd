extends CanvasLayer
## Korte melding bovenaan het scherm, bv. over de Strava-upload van een tornooisessie.
## Blijft zichtbaar na het verlaten van het tornooi en volgt de uploadstatus tot die klaar is.

const Style := preload("res://menu_theme.gd")
const GROUP := &"sprint_notice"
const SHOW_SECONDS := 9.0

var panel: PanelContainer
var label: Label
var remaining := 0.0
var uploads: Node

## Toont `message` en blijft daarna de status van ActivityUploads volgen.
static func show_message(game: Node, upload_node: Node, message: String) -> void:
	var tree := game.get_tree()
	var notice: CanvasLayer = tree.get_first_node_in_group(GROUP)
	if notice == null:
		notice = (load("res://sprint_tournament/sprint_notice.gd") as GDScript).new()
		tree.root.add_child(notice)
	notice.follow(upload_node)
	notice.say(message)

func _ready() -> void:
	layer = 40
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Style.panel(Style.PAPER, Style.BLUE, 14, 12))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 112)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.hide()
	add_child(panel)
	label = Label.new()
	label.add_theme_color_override("font_color", Style.INK)
	label.add_theme_font_size_override("font_size", 22)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)

func follow(upload_node: Node) -> void:
	if uploads == upload_node or upload_node == null: return
	uploads = upload_node
	uploads.status_changed.connect(say)

func say(message: String) -> void:
	if message.is_empty(): return
	label.text = tr(message)
	panel.show()
	panel.reset_size()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 112)
	remaining = SHOW_SECONDS

func _process(delta: float) -> void:
	if remaining <= 0.0: return
	remaining -= delta
	if remaining <= 0.0: panel.hide()
