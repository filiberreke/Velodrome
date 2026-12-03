extends Button

var sync_client

func _ready() -> void:
	sync_client = get_node("/root/AccountSync")
	focus_mode = Control.FOCUS_ALL
	tooltip_text = "SYNC_TAB"
	accessibility_name = tr("SYNC_TAB")
	sync_client.changed.connect(queue_redraw)

func _draw() -> void:
	var ink := Color("#234363")
	var center := size / 2.0
	draw_circle(center + Vector2(-7, 0), 6, ink)
	draw_circle(center + Vector2(0, -4), 8, ink)
	draw_circle(center + Vector2(8, 0), 6, ink)
	draw_rect(Rect2(center + Vector2(-8, 0), Vector2(16, 6)), ink)
	var connected: bool = sync_client.status.get("spaceReady", false)
	var error := str(sync_client.status.get("error", ""))
	var color := Color("#b05224") if not error.is_empty() else (Color("#3a8b61") if connected else Color("#7d8992"))
	draw_circle(center + Vector2(10, 7), 4, color)
