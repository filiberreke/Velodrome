extends SceneTree
const Library := preload("res://workout_library.gd")
const Menu := preload("res://race_menu.gd")
const Intensity := preload("res://workout_intensity.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void: call_deferred("run_test")

## The same plan as recorded samples at 200 W FTP, judged by the ride analysis.
func as_ridden(blocks: Array) -> Dictionary:
	var samples := []
	for section in preload("res://training_tile_art.gd").chart_sections(blocks):
		for second in range(int(section.seconds)):
			var share := lerpf(section.low, section.high, (second + .5) / section.seconds)
			samples.append({"time_s":float(samples.size()), "power_w":200.0 * (Library.SPRINT_POWER if section.kind == "FreeRide" else share)})
	samples.append({"time_s":float(samples.size()), "power_w":0.0})
	return preload("res://ride_analysis.gd").calculate({"kind":"erg_workout", "control_mode":"trainer", "demo":false, "trainer_virtual":false, "power_source":"trainer", "ftp_reference_w":200.0, "duration_s":float(samples.size() - 1)}, samples)

func run_test() -> void:
	var intervals := [{"kind":"IntervalsT", "repeat":4, "on_duration":60, "off_duration":180, "on_power":1.2, "off_power":.4}]
	var ramp := [{"kind":"Warmup", "duration":600, "power_low":.4, "power_high":.8}]
	var mixed := ramp + intervals + [{"kind":"SteadyState", "duration":900, "power_low":.9}, {"kind":"FreeRide", "duration":15}, {"kind":"Recovery", "duration":225, "power_low":.5}]
	for plan in [intervals, ramp, mixed, [{"kind":"IntervalsT", "repeat":12, "on_duration":30, "off_duration":30, "on_power":1.2, "off_power":.5}]]:
		var expected: Dictionary = Library.expected_effort(plan)
		var ridden: Dictionary = as_ridden(plan)
		check(absf(expected.power - ridden["if"]) < .005 and absf(expected.tss - ridden.tss) < 1.0 and Library.intensity_level(expected.power) == ridden.intensity, "The tile judges as the analysis does: %s, %s" % [expected, ridden["if"]])
	var free: Dictionary = Library.expected_effort([{"kind":"FreeRide", "duration":600}])
	check(free.power < 0 and free.open, "Free riding has no invented FTP intensity")
	var partly: Dictionary = Library.expected_effort([{"kind":"SteadyState", "duration":3600, "power_low":1.0}, {"kind":"FreeRide", "duration":600}])
	check(is_equal_approx(partly.power, 1.0) and Library.tss_text(partly) == "TSS 100+", "Longer free riding is left out and shown as such")
	for sample in [[-.1, 0], [.54, 1], [.55, 2], [.7, 3], [.85, 4], [1.0, 5]]:
		check(Library.intensity_level(sample[0]) == sample[1], "Intensity levels handle each FTP boundary")
	for level in range(6):
		var texture := Intensity.meter_texture(level)
		var image := texture.get_image()
		check(texture == Intensity.meter_texture(level), "The same meter texture is reused at level %d" % level)
		for bar in range(5):
			var x := 4 + bar * 9
			var top: int = Intensity.ICON_SIZE.y - 1 - Intensity.BAR_HEIGHTS[bar]
			var color: Color = Intensity.BAR_COLORS[bar] if bar < level else Intensity.INACTIVE
			check(image.get_pixel(x, top).to_html() == color.to_html()
				and image.get_pixel(x, top - 1).a == 0.0, "Level %d has the right height and fill for bar %d" % [level, bar])
	var menu := Menu.new()
	root.add_child(menu)
	menu.workout_library.folder = "user://menu_cleanup_filter_test"
	var fixtures := [
		["short", 1799, .69], ["medium", 1800, .7],
		["long", 3600, .9], ["longer", 3601, 1.0]
	]
	for entry in fixtures:
		menu.workout_library.save_workout(entry[0], entry[0], [{"kind":"SteadyState", "duration":entry[1], "power_low":entry[2]}])
	menu.workout_library.save_workout("free", "free", [{"kind":"FreeRide", "duration":1200}])
	menu.refresh_workout_tiles()
	menu.show_training()
	check(menu.fixed_workout_grid.get_child_count() == 4 and not menu.fixed_workout_grid.get_child(1).disabled, "Both FTP tests, the editor and history keep their slots")
	for level in range(1, 6):
		check(menu.custom_intensity_filter.get_item_icon(level) == Intensity.meter_texture(level), "ERG filter uses the shared meter")
	for tile in menu.saved_workout_tiles:
		var meter := tile.find_child("IntensityMeter", true, false) as TextureRect
		var level := Library.intensity_level(tile.get_meta("intensity"))
		check(meter != null and meter.texture == Intensity.meter_texture(level), "ERG workout tile shows its planned intensity")
	menu.custom_duration_filter.select(2)
	menu.apply_workout_filters()
	check(visible_tiles(menu) == 2, "Thirty and sixty minutes are both included in the middle duration band")
	menu.custom_intensity_filter.select(3)
	menu.apply_workout_filters()
	check(visible_tiles(menu) == 1, "Duration and intensity filters intersect")
	menu.custom_duration_filter.select(3)
	menu.apply_workout_filters()
	check(visible_tiles(menu) == 0 and menu.custom_workout_empty.visible, "No matches provides a visible explanation")
	menu.custom_duration_filter.select(0)
	menu.custom_intensity_filter.select(6)
	menu.apply_workout_filters()
	check(visible_tiles(menu) == 1, "Free riding remains separately filterable")
	check(menu.ftp_tile.visible and menu.editor_tile.visible, "Custom filters leave fixed tests and editor visible")
	for entry in fixtures: menu.workout_library.delete_workout(entry[0])
	menu.workout_library.delete_workout("free")
	menu.free()
	print("WORKOUT_FILTERS failures=", failures)
	quit(0 if failures == 0 else 1)

func visible_tiles(menu: Control) -> int:
	var count := 0
	for tile in menu.saved_workout_tiles:
		if tile.visible: count += 1
	return count
