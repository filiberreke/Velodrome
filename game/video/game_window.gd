extends SubViewportContainer
## Game pixels and UI share the inner viewport. The recording controls sit
## in the window canvas and never enter that texture.
const REFERENCE := Vector2(1920, 1080)

@onready var game := $GameViewport/Velodrome250

func _ready() -> void:
	var viewport := $GameViewport as SubViewport
	# Keep the logical UI size used by the former Window viewport.
	viewport.size_2d_override = Vector2i(1920, 1080)
	viewport.size_2d_override_stretch = true
	game.attach_video_controls(self)
	get_window().size_changed.connect(_resize_game)
	get_window().close_requested.connect(game.window_notification.bind(NOTIFICATION_WM_CLOSE_REQUEST))
	_resize_game()

func _resize_game() -> void:
	var window_size := Vector2(get_window().size)
	var factor := minf(window_size.x / REFERENCE.x, window_size.y / REFERENCE.y)
	if factor <= 0.0: return
	size = (REFERENCE * factor).round()
	position = ((window_size - size) / 2.0).floor()
	game.video_controls.transform = Transform2D(0.0, Vector2(factor, factor), 0.0, position)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(game):
		game.window_notification(what)
