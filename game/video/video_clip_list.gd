extends PanelContainer
const MenuStyle := preload("res://menu_theme.gd")
var rows: VBoxContainer

func _ready() -> void:
	hide()
	add_theme_stylebox_override("panel", MenuStyle.panel(MenuStyle.IVORY, MenuStyle.LINE, 14))
	var box := VBoxContainer.new()
	add_child(box)
	var title := Label.new()
	title.text = "VIDEO_CLIPS"
	title.add_theme_color_override("font_color", MenuStyle.INK)
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 145
	box.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 10)
	scroll.add_child(rows)

func show_clips(clips: Array) -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	visible = not clips.is_empty()
	for clip in clips:
		var path: String = clip.path
		var headline := Label.new()
		headline.text = tr("VIDEO_CLIP_TITLE") % [path.get_file(), clip.duration]
		headline.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		headline.add_theme_color_override("font_color", MenuStyle.INK)
		rows.add_child(headline)
		var location := LineEdit.new()
		location.text = path
		location.editable = false
		location.tooltip_text = path
		rows.add_child(location)
		var actions := HBoxContainer.new()
		rows.add_child(actions)
		var error := Label.new()
		error.add_theme_color_override("font_color", MenuStyle.INK)
		for action in [["VIDEO_OPEN", path], ["VIDEO_OPEN_FOLDER", path.get_base_dir()]]:
			var button := Button.new()
			button.text = action[0]
			button.pressed.connect(func():
				error.text = "" if OS.shell_open(action[1]) == OK else "VIDEO_ERROR_OPEN")
			actions.add_child(button)
		rows.add_child(error)
