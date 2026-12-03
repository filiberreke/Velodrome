extends "res://avatar_editor.gd"
## Shares the player editor's appearance controls and preview. Writes only the selected AI rider.

const PROFILE_IDS := ["", "tt", "sprinter", "attacker"]
const CatalogStore := preload("res://rider_catalog_store.gd")
const STAT_LABELS := {
	"cp_factor": "RIDER_DATABASE_CP_FACTOR",
	"max_power_factor": "RIDER_DATABASE_SPRINT_FACTOR",
	"w_prime_factor": "RIDER_DATABASE_RESERVE_FACTOR",
	"record_250m_s": "RIDER_DATABASE_RECORD_250",
	"record_1000m_s": "RIDER_DATABASE_RECORD_1000",
	"record_4000m_s": "RIDER_DATABASE_RECORD_4000",
	"best_5s_w": "RIDER_DATABASE_BEST_5",
	"best_15s_w": "RIDER_DATABASE_BEST_15",
	"best_60s_w": "RIDER_DATABASE_BEST_60",
}

var store: CatalogStore
var baseline: ConfigFile
var rider_entry: Dictionary
var saved_draft: Dictionary
var saved_stats: Dictionary
var id_label: Label
var base_power: Label

func _ready() -> void:
	super._ready()
	restore_button.hide()

func _build_fields() -> void:
	id_label = Label.new()
	id_label.add_theme_color_override("font_color", Style.MUTED)
	form.add_child(id_label)
	super._build_fields()
	rows.name.get_child(0).text = "RIDER_DATABASE_NAME"
	fields.name.accessibility_name = tr("RIDER_DATABASE_NAME")
	fields.name.max_length = 0

func _build_training_fields() -> void:
	var specialities := {}
	for index in range(1, PROFILE_IDS.size()):
		specialities[PROFILE_IDS[index]] = Catalog.TYPES[index]
	var profile_choice := _choice("profile", "RIDER_DATABASE_SPECIALITY", specialities, false)
	form.move_child(rows.profile, rows.category.get_index() + 1)
	profile_choice.item_selected.connect(func(_index: int):
		preview_profile = PROFILE_IDS.find(_selected("profile"))
		_update_preview())
	var heading := Label.new()
	heading.text = "RIDER_DATABASE_PERFORMANCE"
	heading.add_theme_font_size_override("font_size", 25)
	form.add_child(heading)
	base_power = Label.new()
	base_power.add_theme_color_override("font_color", Style.MUTED)
	form.add_child(base_power)
	for key in STAT_LABELS:
		var input := SpinBox.new()
		var factor: bool = key in Catalog.FACTORS
		input.min_value = 0.1 if factor else 0.0
		input.max_value = 3.0 if factor else 10000.0
		input.allow_greater = not factor
		input.step = 0.001 if factor else (0.01 if key.begins_with("record_") else 1.0)
		input.get_line_edit().accessibility_name = tr(STAT_LABELS[key])
		_add_field(key, STAT_LABELS[key], input)
		if factor: input.value_changed.connect(func(_value: float): _update_base_power())

func begin_rider(entry: Dictionary) -> void:
	baseline = store.config
	rider_entry = entry
	var values: Dictionary = entry.jersey.duplicate()
	values.merge({"name": entry.name, "country": entry.country, "category": entry.category}, true)
	for key in Catalog.MORPHS:
		if entry.morphs.has(Catalog.MORPHS[key]):
			values[key] = entry.morphs[Catalog.MORPHS[key]]
	draft = Appearance.normalize(values)
	for key in Catalog.MORPHS:
		if not values.has(key): draft.erase(key)
	saved_draft = draft.duplicate()
	preview_profile = int(entry.profile)
	_select("profile", PROFILE_IDS[preview_profile])
	saved_stats = {}
	for key in STAT_LABELS:
		var input: SpinBox = fields[key]
		input.set_value_no_signal(entry.get(key, entry.records.get(key, 0.0)))
		saved_stats[key] = input.value
	id_label.text = tr("RIDER_DATABASE_FIXED_ID") % entry.id
	_populate()
	preview.set_active(true)
	scroll.set_deferred("scroll_vertical", 0)

func _shape_value(key: String) -> float:
	var shape := Visual.SHAPE_KEYS.find(Catalog.MORPHS[key])
	return float(draft.get(key, Visual.profile_shape(preview_profile, shape, draft.category == "women")))

func _preview_values() -> Dictionary:
	var config := super._preview_values()
	for key in Catalog.MORPHS:
		if not draft.has(key): config.erase(key)
	return config

func _validation(original: Dictionary = {}) -> String:
	return super._validation(saved_draft if original.is_empty() else original)

func _update_preview() -> void:
	for key in Catalog.MORPHS:
		fields[key].set_value_no_signal(_shape_value(key))
	_update_base_power()
	super._update_preview()

func _update_base_power() -> void:
	var cp: float = Catalog.CP[preview_profile] * fields.cp_factor.value
	var peak := maxf(cp + 1.0, Catalog.PMAX[preview_profile] * fields.max_power_factor.value)
	var reserve: float = Catalog.WPRIME[preview_profile] * fields.w_prime_factor.value
	base_power.text = tr("RIDER_DATABASE_DETAILS") % [rider_entry.id, roundi(cp), roundi(peak), roundi(reserve)]

func save() -> void:
	var issue := _validation()
	if not issue.is_empty():
		status.text = issue
		return
	var changes := {}
	var normalized := Appearance.normalize(draft)
	for key in draft:
		if draft[key] != saved_draft.get(key):
			changes[key] = normalized[key]
	if changes.has("country_kit") or changes.has("skinsuit_png"):
		var section := "rider_%02d" % int(rider_entry.slot)
		if String(baseline.get_value(section, "country", "")).strip_edges().is_empty():
			# Legacy entries may infer nationality from their old outfit.
			changes["country"] = normalized.country
	if preview_profile != rider_entry.profile:
		changes["profile"] = PROFILE_IDS[preview_profile]
	for key in STAT_LABELS:
		var input: SpinBox = fields[key]
		if input.get_line_edit().is_editing(): input.apply()
		if input.value != saved_stats[key]:
			changes[key] = input.value
	issue = store.save_rider(baseline, rider_entry.slot, rider_entry.id, changes)
	if not issue.is_empty():
		status.text = issue
		return
	closed.emit()
