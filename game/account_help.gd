extends "res://erg_help.gd"
## Login screen: what a local and an ATProto account do, so a player can choose with confidence.
signal chosen(online: bool)
const WEBSITE := "https://velodrome.wielerpraat.be/"
var later: VBoxContainer
var website_button: Button

func _ready() -> void:
	super()
	add_theme_constant_override("separation", 16)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	add_child(head)
	move_child(head, 0)
	back_button.reparent(head)
	back_button.custom_minimum_size = Vector2(150, 48)
	Style.primary(back_button)
	_text(head, "PLAYER_HELP_TITLE", Style.NAVY, 36).add_theme_font_override("font", Style.display())
	_text(self, "PLAYER_HELP_INTRO", Style.INK, 22)

func refresh() -> void:
	if later != null: later.get_parent().free()
	super()
	later = _card(self, "PLAYER_HELP_LATER")
	_text(later, "PLAYER_HELP_LATER_TEXT", Style.INK)

func _fill(left: VBoxContainer, right: VBoxContainer) -> void:
	var local := _account(left, "PLAYER_LOCAL_ACCOUNT", "PLAYER_HELP_LOCAL")
	_choice(local, "PLAYER_HELP_CHOOSE_LOCAL", func(): chosen.emit(false))
	var online := _account(right, "PLAYER_ATPROTO_ACCOUNT", "PLAYER_HELP_ATPROTO")
	website_button = _choice(online, "PLAYER_HELP_CREATE_ACCOUNT", func(): OS.shell_open(website()))
	_choice(online, "PLAYER_HELP_CHOOSE_ATPROTO", func(): chosen.emit(true))

static func website() -> String:
	return WEBSITE + ("nl/account-aanmaken/" if TranslationServer.get_locale().begins_with("nl") else "en/create-account/")

## A card with who it is for, the points, and room for its buttons at the bottom.
func _account(parent: Control, caption: String, key: String) -> HBoxContainer:
	var box := _card(parent, caption)
	box.get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text(box, key + "_FOR", Style.LOGO_BLUE, 21).add_theme_font_override("font", bold(self))
	_points(box, key + "_TEXT")
	var buttons := HBoxContainer.new()
	buttons.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	return buttons

func _choice(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button
