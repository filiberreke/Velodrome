extends "res://avatar_editor.gd"
## Shares the player editor's appearance controls and preview for catalogue riders.

signal rider_added(id: String)

const PROFILE_IDS := ["", "tt", "sprinter", "attacker"]
const CatalogStore := preload("res://rider_catalog_store.gd")
const TimeRecords := preload("res://rider_time_records.gd")
const Qualification := preload("res://sprint_tournament/sprint_qualification.gd")
const Simulation := preload("res://sprint_tournament/qualification_simulation.gd")
## Changing one of these changes the rider's base times and calculated records.
const BASE_TIME_KEYS := ["profile", "cp_factor", "max_power_factor", "w_prime_factor"]
const STAT_LABELS := {
	"cp_factor": "RIDER_DATABASE_CP_FACTOR",
	"max_power_factor": "RIDER_DATABASE_SPRINT_FACTOR",
	"w_prime_factor": "RIDER_DATABASE_RESERVE_FACTOR",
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
var creating := false
var saving := false
## Tests switch this off: calculating needs the full game simulation.
var recalculate_times := true
var records_label: Label
var delete_button: Button
var delete_dialog: ConfirmationDialog

func _ready() -> void:
	super._ready()
	restore_button.hide()
	var actions := restore_button.get_parent() as HBoxContainer
	delete_button = _button(actions, "RIDER_DATABASE_DELETE", _request_delete)
	actions.move_child(delete_button, restore_button.get_index() + 1)
	Style.destructive(delete_button)
	delete_dialog = ConfirmationDialog.new()
	delete_dialog.transient = true
	delete_dialog.exclusive = true
	delete_dialog.ok_button_text = "WORKOUT_EDITOR_DELETE"
	delete_dialog.cancel_button_text = "WORKOUT_EDITOR_CANCEL"
	delete_dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Style.destructive(delete_dialog.get_ok_button())
	delete_dialog.confirmed.connect(_delete_rider)
	delete_dialog.canceled.connect(_cancel_delete)
	add_child(delete_dialog)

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
	records_label = Label.new()
	records_label.add_theme_color_override("font_color", Style.MUTED)
	records_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(records_label)

func begin_rider(entry: Dictionary) -> void:
	baseline = store.config
	creating = entry.is_empty()
	rider_entry = {"profile": 1, "jersey": {}, "morphs": {}, "records": {}} if creating else entry
	var values: Dictionary = rider_entry.jersey.duplicate()
	if not creating:
		values.merge({"name": entry.name, "country": entry.country, "category": entry.category}, true)
	for key in Catalog.MORPHS:
		if rider_entry.morphs.has(Catalog.MORPHS[key]):
			values[key] = rider_entry.morphs[Catalog.MORPHS[key]]
	draft = Appearance.normalize(values)
	if creating: draft.name = ""
	for key in Catalog.MORPHS:
		if not values.has(key): draft.erase(key)
	saved_draft = draft.duplicate()
	preview_profile = int(rider_entry.profile)
	_select("profile", PROFILE_IDS[preview_profile])
	saved_stats = {}
	for key in STAT_LABELS:
		var input: SpinBox = fields[key]
		var default := 1.0 if key in Catalog.FACTORS else 0.0
		input.set_value_no_signal(rider_entry.get(key, rider_entry.records.get(key, default)))
		saved_stats[key] = input.value
	var timed := TimeRecords.lines(TimeRecords.known(rider_entry))
	records_label.text = tr("RIDER_DATABASE_RECORDS_PENDING") if timed.is_empty() else tr("RIDER_DATABASE_RECORDS_CALCULATED") + "\n" + "\n".join(timed)
	id_label.visible = not creating
	delete_button.visible = not creating
	if not creating: id_label.text = tr("RIDER_DATABASE_FIXED_ID") % entry.id
	_populate()
	if creating: status.text = ""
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
	base_power.text = tr("RIDER_DATABASE_POWER_VALUES") % [roundi(cp), roundi(peak), roundi(reserve)]

func save() -> void:
	if saving: return
	var issue := _validation()
	if not issue.is_empty():
		status.text = issue
		return
	var changes := {}
	var normalized := Appearance.normalize(draft)
	for key in draft:
		if creating or draft[key] != saved_draft.get(key):
			changes[key] = normalized[key]
	if not creating and (changes.has("country_kit") or changes.has("skinsuit_png")):
		var section := "rider_%02d" % int(rider_entry.slot)
		if String(baseline.get_value(section, "country", "")).strip_edges().is_empty():
			# Legacy entries may infer nationality from their old outfit.
			changes["country"] = normalized.country
	if creating or preview_profile != rider_entry.profile:
		changes["profile"] = PROFILE_IDS[preview_profile]
	for key in STAT_LABELS:
		var input: SpinBox = fields[key]
		if input.get_line_edit().is_editing(): input.apply()
		if input.value != saved_stats[key]:
			changes[key] = input.value
	if creating:
		var result := store.add_rider(baseline, changes)
		if not result.error.is_empty():
			status.text = result.error
		else:
			await _refresh_base_times(result.id)
			rider_added.emit(result.id)
		return
	issue = store.save_rider(baseline, rider_entry.slot, rider_entry.id, changes)
	if not issue.is_empty():
		status.text = issue
		return
	for key in BASE_TIME_KEYS:
		if changes.has(key):
			await _refresh_base_times(rider_entry.id)
			break
	closed.emit()

## Recalculates the base times of a saved rider (flying and standing start, every venue)
## and stores the resulting records in the profile. A failure is not fatal: the base times
## are measured again when a tournament needs them.
func _refresh_base_times(id: String) -> void:
	if not recalculate_times: return
	var rider := {}
	for entry in Catalog.entries(store.config):
		if entry.id == id:
			rider = entry
			break
	if rider.is_empty(): return
	# Same extra fields as a tournament entrant; they do not affect the stored time.
	rider.form = 1.0
	rider.reserve = 0.65
	saving = true
	var simulator := Simulation.new()
	game.add_child(simulator)
	var times := Qualification.new()
	times.load_times()
	var complete: bool = await times.refresh_rider(rider, simulator.measure, _show_base_time_progress)
	var records := TimeRecords.calculate(rider, simulator.measure)
	simulator.queue_free()
	saving = false
	if not complete:
		push_warning("Base times incomplete for " + id)
	if not records.is_empty() and not store.save_rider(store.config, rider.slot, id, records).is_empty():
		push_warning("Records could not be stored for " + id)

func _show_base_time_progress(done: int, total: int) -> void:
	status.text = tr("RIDER_DATABASE_BASE_TIMES") % [done + 1, total]
	await get_tree().process_frame

func _request_delete() -> void:
	if creating: return
	delete_dialog.title = tr("RIDER_DATABASE_DELETE")
	delete_dialog.dialog_text = tr("RIDER_DATABASE_DELETE_CONFIRM") % rider_entry.name
	delete_dialog.popup_centered(Vector2i(610, 200))
	delete_dialog.get_cancel_button().grab_focus.call_deferred()

func _cancel_delete() -> void:
	delete_dialog.hide()
	delete_button.grab_focus()

func cancel() -> void:
	if saving: return
	if delete_dialog.visible: _cancel_delete()
	else: super.cancel()

func _delete_rider() -> void:
	delete_dialog.hide()
	var issue := store.delete_rider(baseline, rider_entry.slot, rider_entry.id)
	if not issue.is_empty():
		status.text = issue
		delete_button.grab_focus()
		return
	closed.emit()

func handle_delete_navigation(button: String) -> bool:
	if not delete_dialog.visible: return false
	var focused := delete_dialog.gui_get_focus_owner()
	match button:
		"B": _cancel_delete()
		"LEFT", "RIGHT":
			var target := delete_dialog.get_cancel_button() if focused == delete_dialog.get_ok_button() else delete_dialog.get_ok_button()
			target.grab_focus()
		"A":
			if focused == delete_dialog.get_ok_button(): _delete_rider()
			else: _cancel_delete()
	return true
