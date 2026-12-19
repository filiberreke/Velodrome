extends SceneTree

const Visual := preload("res://rider_visual.gd")
const Appearance := preload("res://player_appearance.gd")
const Catalog := preload("res://rider_catalog.gd")
const Import := preload("res://rider_cfg_import.gd")
const TINT := "#885335"
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func check_materials(rider: Node, neighbor: Node, paint: String, covered: bool) -> void:
	var body: MeshInstance3D = rider.body_mesh
	var count := 0
	var coverage_count := 0
	for surface in body.mesh.get_surface_count():
		var source := body.mesh.surface_get_material(surface) as StandardMaterial3D
		if source == null: continue
		var active := body.get_active_material(surface)
		var other: Material = neighbor.body_mesh.get_active_material(surface)
		if source.resource_name == "skin" or (source.resource_name == "skin_kit" and not covered):
			count += 1
			var desired := source.albedo_color if paint.is_empty() else Color.html(paint)
			check(active is StandardMaterial3D and active.albedo_color.is_equal_approx(desired), "Wrong model skin: " + source.resource_name)
			check(other is StandardMaterial3D and other.albedo_color.is_equal_approx(source.albedo_color), "Neighbor was tinted")
		if covered and source.resource_name.ends_with("_kit"):
			coverage_count += 1
			check(active is ShaderMaterial and active.get_shader_parameter("skin_color").is_equal_approx(rider._skin_tint()), "Wrong skin beneath short kit")
			check(other is ShaderMaterial and other.get_shader_parameter("skin_color").is_equal_approx(neighbor._skin_tint()), "Neighbor shader was changed")
	check(count > 0 and (not covered or coverage_count > 0), "Expected actual skin and kit surfaces")

func run() -> void:
	check(Appearance.normalize({"skin_color":" 885335 "}).skin_color == TINT, "Normalize player hex")
	check(Appearance.normalize({"skin_color":"#123"}).skin_color == "", "Invalid config falls back")
	var cfg := ConfigFile.new()
	cfg.set_value("rider_01", "skin_color", TINT)
	var entry := Catalog.entry(cfg, 1, 1)
	check(entry.jersey.skin_color == TINT, "Catalogue passes colour")
	check(Import._value("skin_color", "885335", "", {}) == TINT, "Import normalizes colour")
	check(Import._value("skin_color", "#12345678", "", {}) == null, "Reject alpha colour")
	var png := "user://skin-color-test.png"
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.5, 0.6, 0.7, 0.5))
	check(image.save_png(png) == OK, "Write short-sleeve test atlas")
	for category in ["men", "women"]:
		for pursuit in [false, true]:
			var rider := Visual.new()
			var neighbor := Visual.new()
			for v in [rider, neighbor]:
				v.set_meta("pursuit_mode", pursuit)
				v.set_meta("category", category)
			rider.set_meta("jersey_config", entry.jersey)
			root.add_child(neighbor)
			root.add_child(rider)
			check_materials(rider, neighbor, TINT, false)
			rider.set_skinsuit_png(png)
			neighbor.set_skinsuit_png(png)
			check_materials(rider, neighbor, TINT, true)
			check(rider.set_skin_color("#40291f"), "Live tint accepted")
			check_materials(rider, neighbor, "#40291f", true)
			check(not rider.set_skin_color("invalid"), "Bad colour rejected")
			check_materials(rider, neighbor, "", true)
			rider.set_skin_color(TINT)
			rider.set_skinsuit_png("")
			neighbor.set_skinsuit_png("")
			check_materials(rider, neighbor, TINT, false)
			rider.set_skin_color("")
			check_materials(rider, neighbor, "", false)
			rider.free()
			neighbor.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(png))
	print("SKIN_COLOR: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures)")
	quit(0 if failures == 0 else 1)
