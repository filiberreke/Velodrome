extends VBoxContainer
## Edit an isolated copy. The game's avatar changes only after a successful save.
signal closed

const Appearance := preload("res://player_appearance.gd")
const PlayerProfile := preload("res://player_profile.gd")
const Catalog := preload("res://rider_catalog.gd")
const Countries := preload("res://rennersboxen/race_countries.gd")
const Preview := preload("res://player_appearance_preview.gd")
const Style := preload("res://menu_theme.gd")
const Visual := preload("res://rider_visual.gd")
const Flags := preload("res://national_flags.gd")
const BIKE_COLOR_LABELS := {
	"bike_frame_color": "AVATAR_BIKE_FRAME",
	"bike_accent_color": "AVATAR_BIKE_ACCENTS",
	"bike_disc_color": "AVATAR_BIKE_DISC",
}
const BIKE_COLOR_OPTIONS := {
	"": "APPEARANCE_DEFAULT_COLOURS",
	"#e33b26": "AVATAR_PAINT_RED",
	"#1d65b0": "AVATAR_PAINT_BLUE",
	"#23824e": "AVATAR_PAINT_GREEN",
	"#efbf27": "AVATAR_PAINT_YELLOW",
	"#20252b": "AVATAR_PAINT_BLACK",
	"#f4f4f4": "APPEARANCE_WHITE",
	"custom": "AVATAR_CUSTOM_COLOUR",
}
# Light to dark; the second stop keeps the original model material.
const SKIN_COLORS := ["#f9dccb", "", "#e2ad83", "#c99062", "#aa704a", "#885335", "#623c2b", "#40291f"]
const MORPH_LABELS := {
	"shoulder_width": "AVATAR_SHOULDER_WIDTH",
	"torso_mass": "AVATAR_TORSO_MASS",
	"hip_width": "AVATAR_HIP_WIDTH",
	"thigh_mass": "AVATAR_THIGH_MASS",
	"calf_mass": "AVATAR_CALF_MASS",
	"arm_mass": "AVATAR_ARM_MASS",
}
const TRAINING_LABELS := {
	"weight_kg": "DISPLAY_SETTINGS_RIDER_WEIGHT_KG",
	"ftp_w": "AVATAR_FTP",
	"hr_max_bpm": "RIDES_HR_MAX_PROFILE",
}

var game: Node
var draft: Dictionary
var training_profile := PlayerProfile.new()
var saved_training: Dictionary
var form: VBoxContainer
var fields: Dictionary = {}
var rows: Dictionary = {}
var preview: Preview
var preview_name: Label
var preview_flag: TextureRect
var preview_profile := 0
var restore_button: Button
var status: Label
var scroll: ScrollContainer
var syncing := false

func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)
	var content := HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 32)
	add_child(content)
	scroll = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	form = VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 9)
	scroll.add_child(form)
	_build_fields()
	_build_preview(content)

	status = Label.new()
	status.add_theme_color_override("font_color", Style.WOOD)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	add_child(actions)
	_button(actions, "WORKOUT_EDITOR_CANCEL", cancel)
	restore_button = _button(actions, "AVATAR_RESTORE_DEFAULTS", restore_defaults)
	actions.add_spacer(false)
	Style.primary(_button(actions, "WORKOUT_EDITOR_SAVE", save))

func _build_fields() -> void:
	_line("name", "DISPLAY_SETTINGS_PLAYER_NAME")
	var countries := {}
	for country in Countries.Box.COUNTRIES:
		countries[country] = "RIDER_BELGIUM" if country == "belgium" else Appearance.COUNTRY_NAMES[country]
	_choice("country", "AVATAR_NATIONALITY", countries)
	_choice("category", "AVATAR_CATEGORY", {"men": "OMNIUM_CATEGORY_MEN", "women": "OMNIUM_CATEGORY_WOMEN"})

	var outfit := _choice("outfit", "DISPLAY_SETTINGS_JERSEY_SKINSUIT",
		{"default": "APPEARANCE_DEFAULT_COLOURS", "national": "AVATAR_NATIONAL_KIT", "custom": "AVATAR_CUSTOM_PNG"}, false)
	outfit.item_selected.connect(_change_outfit)
	var kits := {}
	for country in countries:
		if ResourceLoader.exists(Visual.national_kit_path(country, "skinsuit"), "Texture2D"):
			kits[country] = countries[country]
	var kit := _choice("country_kit", "AVATAR_NATIONAL_KIT", kits, false)
	kit.item_selected.connect(_change_outfit)
	_line("skinsuit_png", "AVATAR_SKINSUIT_PNG", "res://… / user://…")

	var helmets := {"auto": "AVATAR_AUTOMATIC_HELMET", "default": "AVATAR_STANDARD_HELMET", "custom": "AVATAR_CUSTOM_PNG"}
	for option in game.player_appearance.helmet_options:
		if not option.path.is_empty() and not helmets.has(option.path):
			helmets[option.path] = option.label
	var helmet := _choice("helmet", "SETTINGS_HELMET", helmets, false)
	helmet.item_selected.connect(_change_helmet)
	_line("helmet_png", "AVATAR_HELMET_PNG", "res://… / user://…")
	_choice("visor", "SETTINGS_VISOR", {"": "AVATAR_STANDARD_VISOR", "donker": "APPEARANCE_DARK_VISOR", "doorzichtig": "APPEARANCE_CLEAR_VISOR"})
	_choice("hair_style", "AVATAR_HAIR_STYLE",
		{"low_bun": "AVATAR_LOW_BUN", "ponytail": "AVATAR_PONYTAIL", "short": "AVATAR_SHORT_HAIR"})
	_line("hair_color", "AVATAR_HAIR_COLOR", "#713820")
	var skin_slider := HSlider.new()
	skin_slider.min_value = 0
	skin_slider.max_value = SKIN_COLORS.size() - 1
	skin_slider.step = 1
	skin_slider.tick_count = SKIN_COLORS.size()
	skin_slider.ticks_on_borders = true
	skin_slider.focus_mode = Control.FOCUS_ALL
	_add_field("skin_color_slider", "AVATAR_SKIN_COLOR", skin_slider)
	skin_slider.value_changed.connect(_change_skin_tone)
	_line("skin_color", "AVATAR_SKIN_HEX", "#b98160")
	_build_bike_fields()
	var shapes := Label.new()
	shapes.text = "AVATAR_BODY_SHAPES"
	shapes.add_theme_font_size_override("font_size", 25)
	form.add_child(shapes)
	for key in MORPH_LABELS:
		var slider := HSlider.new()
		slider.min_value = -1.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.focus_mode = Control.FOCUS_ALL
		slider.accessibility_name = tr(MORPH_LABELS[key])
		_add_field(key, MORPH_LABELS[key], slider)
		slider.value_changed.connect(func(value: float): _change(key, value))
	_build_training_fields()

func _build_training_fields() -> void:
	var heading := Label.new()
	heading.text = "AVATAR_TRAINING_PROFILE"
	heading.add_theme_font_size_override("font_size", 25)
	form.add_child(heading)
	for key in TRAINING_LABELS:
		var limits: Vector3 = PlayerProfile.EDITOR_RANGES[key]
		var input := SpinBox.new()
		input.min_value = limits.x
		input.max_value = limits.y
		input.step = limits.z
		input.get_line_edit().accessibility_name = tr(TRAINING_LABELS[key])
		_add_field(key, TRAINING_LABELS[key], input)
	rows.weight_kg.tooltip_text = "DISPLAY_SETTINGS_PROFILE_SETTING_DOES_NOT_CHANGE_RACE_PHYSICS"

func _build_bike_fields() -> void:
	var heading := Label.new()
	heading.text = "AVATAR_BIKE"
	heading.add_theme_font_size_override("font_size", 25)
	form.add_child(heading)

	var swatches := {}
	for paint in BIKE_COLOR_OPTIONS:
		if paint.begins_with("#"):
			var image := Image.create_empty(24, 16, false, Image.FORMAT_RGBA8)
			image.fill(Color.html(paint))
			swatches[paint] = ImageTexture.create_from_image(image)
	for key in BIKE_COLOR_LABELS:
		var choice := _choice(key + "_mode", BIKE_COLOR_LABELS[key], BIKE_COLOR_OPTIONS, false)
		for index in choice.item_count:
			var paint: String = choice.get_item_metadata(index)
			if swatches.has(paint): choice.set_item_icon(index, swatches[paint])
		choice.item_selected.connect(func(_index: int): _change_bike_color(key))
		_line(key, "AVATAR_BIKE_HEX", "#3459A8")

func _build_preview(content: HBoxContainer) -> void:
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(right)
	var identity := HBoxContainer.new()
	identity.add_theme_constant_override("separation", 10)
	right.add_child(identity)
	preview_flag = TextureRect.new()
	preview_flag.custom_minimum_size = Vector2(42, 28)
	preview_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	identity.add_child(preview_flag)
	preview_name = Label.new()
	preview_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	preview_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	preview_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_name.add_theme_font_size_override("font_size", 24)
	identity.add_child(preview_name)
	preview = Preview.new()
	preview.show_bike = true
	preview.mouse_orbit = true
	preview.custom_minimum_size = Vector2(450, 390)
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(preview)
	var views := HBoxContainer.new()
	right.add_child(views)
	for view in [["SETTINGS_FRONT", 0.0], ["SETTINGS_REAR", 180.0], ["AVATAR_SIDE", 90.0]]:
		_button(views, view[0], preview.set_orbit.bind(view[1])).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var orbit := HSlider.new()
	orbit.max_value = 360.0
	orbit.step = 1.0
	orbit.focus_mode = Control.FOCUS_ALL
	orbit.tooltip_text = "AVATAR_ROTATE_PREVIEW"
	orbit.accessibility_name = tr("AVATAR_ROTATE_PREVIEW")
	orbit.set_value_no_signal(preview.orbit_angle)
	right.add_child(orbit)
	orbit.value_changed.connect(preview.set_orbit)
	preview.orbit_changed.connect(orbit.set_value_no_signal)

func _add_field(key: String, caption: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	form.add_child(row)
	var title := Label.new()
	title.text = caption
	title.custom_minimum_size.x = 205
	row.add_child(title)
	control.name = key
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.y = 42
	control.accessibility_name = tr(caption)
	row.add_child(control)
	fields[key] = control
	rows[key] = row

func _line(key: String, caption: String, placeholder: String = "") -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	if key == "name": field.max_length = 64
	_add_field(key, caption, field)
	field.text_changed.connect(func(value: String): _change(key, value))
	return field

func _choice(key: String, caption: String, options: Dictionary, store: bool = true) -> OptionButton:
	var field := OptionButton.new()
	for id in options:
		field.add_item(options[id])
		field.set_item_metadata(field.item_count - 1, id)
	_add_field(key, caption, field)
	if store: field.item_selected.connect(func(_index: int): _change(key, field.get_selected_metadata()))
	return field

func _button(parent: Container, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 46
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func begin() -> void:
	draft = game.get_player_appearance_base()
	_populate_training(training_profile.editor_values())
	saved_training = {}
	for key in TRAINING_LABELS:
		saved_training[key] = fields[key].value
	_populate()
	preview.set_active(true)
	scroll.set_deferred("scroll_vertical", 0)

func stop_preview() -> void:
	preview.set_active(false)

func _populate_training(values: Dictionary) -> void:
	for key in TRAINING_LABELS:
		fields[key].value = values[key]

func _select(key: String, id: String) -> void:
	var field: OptionButton = fields[key]
	for i in field.item_count:
		if field.get_item_metadata(i) == id:
			field.select(i)
			return
	field.select(0)

func _selected(key: String) -> String:
	return str(fields[key].get_selected_metadata())

func _populate() -> void:
	syncing = true
	for key in ["name", "skinsuit_png", "helmet_png", "hair_color", "skin_color"]:
		fields[key].text = draft[key]
	fields.skin_color_slider.set_value_no_signal(_skin_tone_index(draft.skin_color))
	for key in ["country", "category", "visor", "hair_style"]:
		_select(key, draft[key])
	for key in BIKE_COLOR_LABELS:
		fields[key].text = draft[key]
		var paint: String = draft[key]
		_select(key + "_mode", paint if BIKE_COLOR_OPTIONS.has(paint) else "custom")
	var national_path := Visual.national_kit_path(draft.country_kit, "skinsuit")
	var custom: bool = not draft.skinsuit_png.is_empty() and draft.skinsuit_png != national_path
	_select("outfit", "custom" if custom else ("default" if draft.country_kit.is_empty() else "national"))
	_select("country_kit", draft.country if draft.country_kit.is_empty() else draft.country_kit)
	var helmet := "default" if bool(draft.helmet_default) else "auto"
	if not draft.helmet_default and not draft.helmet_png.is_empty():
		helmet = "custom"
		var options: OptionButton = fields.helmet
		for i in options.item_count:
			if options.get_item_metadata(i) == draft.helmet_png:
				helmet = draft.helmet_png
				break
	_select("helmet", helmet)
	for key in Catalog.MORPHS:
		fields[key].set_value_no_signal(_shape_value(key))
	syncing = false
	_update_preview()

func _change(key: String, value: Variant) -> void:
	if syncing: return
	draft[key] = value
	if key == "skin_color":
		fields.skin_color_slider.set_value_no_signal(_skin_tone_index(value))
	_update_preview()

func _change_skin_tone(value: float) -> void:
	if syncing: return
	var paint: String = SKIN_COLORS[roundi(value)]
	fields.skin_color.text = paint
	_change("skin_color", paint)

func _skin_tone_index(value: String) -> int:
	var hex := Visual.normalized_hex_color(value)
	var index := SKIN_COLORS.find(hex)
	if index >= 0: return index
	# A custom CFG colour stays exact; the slider indicates the nearest preset.
	var color := Color.html(hex)
	var target := Vector3(color.r, color.g, color.b)
	var distance := INF
	var nearest := 1
	for i in SKIN_COLORS.size():
		var candidate := Color.html(SKIN_COLORS[i] if not SKIN_COLORS[i].is_empty() else "#f5b88f")
		var delta := target.distance_squared_to(Vector3(candidate.r, candidate.g, candidate.b))
		if delta < distance:
			distance = delta
			nearest = i
	return nearest

func _change_outfit(_index: int) -> void:
	var mode := _selected("outfit")
	draft.country_kit = _selected("country_kit") if mode == "national" else ""
	draft.skinsuit_png = fields.skinsuit_png.text if mode == "custom" else ""
	_update_preview()

func _change_helmet(_index: int) -> void:
	var selection := _selected("helmet")
	draft.helmet_default = selection == "default"
	if selection == "custom":
		draft.helmet_png = fields.helmet_png.text
	elif selection in ["auto", "default"]:
		draft.helmet_png = ""
	else:
		draft.helmet_png = selection
	_update_preview()

func _change_bike_color(key: String) -> void:
	var selection := _selected(key + "_mode")
	if selection == "custom":
		if fields[key].text.is_empty():
			fields[key].text = draft[key]
		selection = fields[key].text
	_change(key, selection)

func _shape_value(key: String) -> float:
	return float(draft.get(key, 0.0))

func _preview_values() -> Dictionary:
	return Appearance.normalize(draft)

func _validation(original: Dictionary = {}) -> String:
	if str(draft.name).strip_edges().is_empty(): return "AVATAR_NAME_REQUIRED"
	if draft.skinsuit_png != original.get("skinsuit_png") and _selected("outfit") == "custom" and Visual.load_outfit_png(draft.skinsuit_png) == null:
		return "AVATAR_INVALID_SKINSUIT"
	if draft.country_kit != original.get("country_kit") and _selected("outfit") == "national" and not ResourceLoader.exists(Visual.national_kit_path(draft.country_kit, "skinsuit"), "Texture2D"):
		return "AVATAR_INVALID_KIT"
	if draft.helmet_png != original.get("helmet_png") and _selected("helmet") == "custom" and Visual.load_outfit_png(draft.helmet_png) == null:
		return "AVATAR_INVALID_HELMET"
	var color := str(draft.hair_color).strip_edges().to_lower()
	if draft.hair_color != original.get("hair_color") and not color.is_empty() and not Visual.HAIR_COLORS.has(color) and not color.is_valid_html_color():
		return "AVATAR_INVALID_HAIR_COLOR" if draft.category == "women" else "AVATAR_INVALID_HAIR_COLOR_HIDDEN"
	if not str(draft.skin_color).strip_edges().is_empty() and Visual.normalized_hex_color(draft.skin_color).is_empty():
		return "AVATAR_INVALID_SKIN_COLOR"
	for key in BIKE_COLOR_LABELS:
		if draft[key] != original.get(key) and _selected(key + "_mode") == "custom" and Visual.normalized_bike_color(draft[key]).is_empty():
			return "AVATAR_INVALID_BIKE_COLOR"
	return ""

func _update_preview() -> void:
	var female: bool = draft.category == "women"
	rows.country_kit.visible = _selected("outfit") == "national"
	rows.skinsuit_png.visible = _selected("outfit") == "custom"
	rows.helmet_png.visible = _selected("helmet") == "custom"
	rows.hair_style.visible = female
	rows.hair_color.visible = female
	for key in BIKE_COLOR_LABELS:
		rows[key].visible = _selected(key + "_mode") == "custom"
	status.text = _validation()
	preview_name.text = tr("RECORDS_YOU") if preview_profile == 0 and draft.name == "JIJ" else draft.name
	preview_flag.texture = Flags.texture(draft.country)
	preview.show_configuration(_preview_values(), preview_profile)
	if is_visible_in_tree() and game.ride_navigation != null:
		game.ride_navigation.refresh_focus.call_deferred()

func restore_defaults() -> void:
	draft = Appearance.defaults()
	_populate_training(PlayerProfile.DEFAULTS)
	_populate()

func save() -> void:
	var current_avatar: Dictionary = game.get_player_appearance_base()
	if draft != current_avatar:
		var issue := _validation()
		if not issue.is_empty():
			status.text = issue
			return
	var training_changes := {}
	for key in TRAINING_LABELS:
		var input: SpinBox = fields[key]
		if input.get_line_edit().is_editing(): input.apply()
		if input.value != saved_training[key]:
			training_changes[key] = input.value
	var max_hr := float(training_changes.get("hr_max_bpm", 0))
	if max_hr > 0.0 and max_hr < 60.0:
		status.text = "AVATAR_INVALID_MAX_HR"
		fields.hr_max_bpm.get_line_edit().grab_focus()
		return

	if training_profile.save_editor_values(training_changes) != OK:
		status.text = "AVATAR_TRAINING_SAVE_ERROR"
		return
	saved_training.merge(training_changes, true)
	if training_changes.has("weight_kg"):
		game.player_weight_kg = training_changes.weight_kg
	if Appearance.normalize(draft) != current_avatar:
		if game.player_appearance.save_profile(draft) != OK:
			status.text = "AVATAR_SAVE_ERROR_AFTER_TRAINING" if not training_changes.is_empty() else "WORKOUT_EDITOR_FAILED_TO_SAVE"
			return
		game.apply_player_appearance(true)
	closed.emit()

func cancel() -> void:
	draft.clear()
	closed.emit()
