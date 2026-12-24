extends "res://sprint_tournament/sprint_overview.gd"
## Overzicht op de rollen: links het klassement per onderdeel, rechts de wedstrijden met een mini-tv bij elke opname.

const Rules := preload("res://sprint_omnium/sprint_omnium_rules.gd")
const Table := preload("res://sprint_omnium/sprint_omnium_table.gd")

func build_omnium(active: Dictionary, canvas_size: Vector2) -> void:
	theme = Style.create()
	title = tr("SPRINT_OMNIUM")
	ok_button_text = "SPRINT_BACK_TO_ROLLERS"
	var content := HBoxContainer.new()
	content.custom_minimum_size = Vector2(clampf(canvas_size.x - 100, 820, 1640), clampf(canvas_size.y - 218, 430, 800))
	content.add_theme_constant_override("separation", 16)
	add_child(content)
	var left := _column(content)
	left.get_parent().size_flags_stretch_ratio = 1.05
	left.add_child(_heading("SPRINT_OMNIUM_STANDING"))
	left.add_child(_scrolled(Table.standing(active)))
	var right := _column(content)
	right.add_child(_heading("SPRINT_OMNIUM_PROGRAMME"))
	var events := VBoxContainer.new()
	events.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	events.add_theme_constant_override("separation", 10)
	for i in range(active.events.size() - 1, -1, -1):
		events.add_child(Table.event_card(active, active.events[i], func(film_id: String): replay_requested.emit(film_id)))
	right.add_child(_scrolled(events))

func _scrolled(node: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(node)
	return scroll
