extends SceneTree
## The Windows package uses the two named rosters, not the legacy demo slots.
const Migration := preload("res://tools/rider_catalog_migration.gd")
const Catalog := preload("res://rider_catalog.gd")
const SOURCES := ["res://config/omnium_mannen_24_riders_config.cfg",
	"res://config/omnium_vrouwen_24_riders_config.cfg"]

func _initialize() -> void:
	var result := Migration.merge(PackedStringArray(SOURCES))
	if not result.errors.is_empty():
		for error in result.errors: printerr(error)
		quit(1)
		return

	var source: ConfigFile = result.config
	var output := ConfigFile.new()
	var counts := {"men": 0, "women": 0}
	var slot := 0
	# Fill slots 1..48 so the standalone race picker doesn't generate reserve
	# riders for the old empty slots. Keep stable IDs rather than section names.
	for section in source.get_sections():
		if Catalog.rider_slot(section) == 0: continue
		var id := Catalog.stable_id(source, section)
		var category := Catalog.normalized_category(source, section)
		var rider_name := str(source.get_value(section, "name", "")).strip_edges()
		if not source.has_section_key(section, "id") or id.is_empty() or id.begins_with("demo_rider_") or rider_name.is_empty() or not counts.has(category):
			printerr("Ongeldige Windows-renner: " + section)
			quit(1)
			return
		if Catalog.profile_kind(source, section, 0) == 0 or str(source.get_value(section, "country", "")).is_empty():
			printerr("Windows-renner zonder expliciet profiel of land: " + section)
			quit(1)
			return
		slot += 1
		counts[category] += 1
		var target := "rider_%02d" % slot
		for key in source.get_section_keys(section):
			output.set_value(target, key, source.get_value(section, key))
		output.set_value(target, "id", id)

	var validation := Catalog.validate(output)
	if counts != {"men": 24, "women": 24} or not validation.is_empty():
		printerr("Windows-catalogus moet 24 mannen en 24 vrouwen bevatten: " + str(counts) + " " + validation)
		quit(1)
		return
	print(output.encode_to_text())
	quit()
