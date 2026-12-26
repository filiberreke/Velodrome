extends Control
## Mini-tv bij een wedstrijd waarvan een opname bestaat; klikken zendt die opnieuw uit op EuroMax.

signal pressed

var hovered := false
var enabled := true

func _init() -> void:
	custom_minimum_size = Vector2(26, 20)
	size = Vector2(26, 20)
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "SPRINT_REPLAY_TOOLTIP"

func _ready() -> void:
	mouse_entered.connect(func(): hovered = true; queue_redraw())
	mouse_exited.connect(func(): hovered = false; queue_redraw())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func _gui_input(event: InputEvent) -> void:
	if enabled and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
		accept_event()

func _draw() -> void:
	if has_focus(): draw_rect(Rect2(-3, -3, size.x + 6, size.y + 6), Color("ffb000"), false, 3.0)
	var body := Color("0a1b49")
	var screen := Color("ffd064") if hovered or has_focus() else Color("6ecbf4")
	# Antennes, kast, scherm en voetjes.
	draw_line(Vector2(9, 5), Vector2(5, 0.5), body, 1.6, true)
	draw_line(Vector2(15, 5), Vector2(19, 0.5), body, 1.6, true)
	draw_rect(Rect2(1, 5, 24, 13), body)
	draw_rect(Rect2(3, 7, 15, 9), screen)
	draw_circle(Vector2(21.5, 9), 1.3, Color("ffd064"))
	draw_circle(Vector2(21.5, 13), 1.3, Color("6ecbf4"))
	draw_rect(Rect2(4, 18, 3, 2), body)
	draw_rect(Rect2(19, 18, 3, 2), body)
	# Afspeeldriehoek in het scherm.
	draw_colored_polygon(PackedVector2Array([Vector2(8.5, 8.5), Vector2(13.5, 11.5), Vector2(8.5, 14.5)]), body)
