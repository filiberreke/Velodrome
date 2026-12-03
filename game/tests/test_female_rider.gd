extends SceneTree
# Female rider variant: same rig/clips as the original, three hair meshes, config keys.
const Visual := preload("res://rider_visual.gd")
const Catalog := preload("res://rider_catalog.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run_test")

# name -> [parent name, global rest origin]; bone order may differ between Blender versions
func _skeleton(scene: Node) -> Dictionary:
	var skel := scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var out := {}
	for i in skel.get_bone_count():
		var parent := skel.get_bone_parent(i)
		out[skel.get_bone_name(i)] = [skel.get_bone_name(parent) if parent >= 0 else "", skel.get_bone_global_rest(i).origin]
	return out

func _same_skeleton(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for bone in a:
		if not b.has(bone) or a[bone][0] != b[bone][0] or not (a[bone][1] as Vector3).is_equal_approx(b[bone][1]):
			push_warning("Skeleton differs at " + String(bone))
			return false
	return true

func run_test() -> void:
	var male = Visual.new()
	root.add_child(male)
	var woman = Visual.new()
	woman.set_meta("jersey_config", {"category": "women", "hair_style": "ponytail", "hair_color": "blond", "country_kit": "belgium"})
	root.add_child(woman)
	await process_frame
	check(male.rig_scene.scene_file_path.ends_with("velodrome_rider.glb") and not male.female, "Default stays the original rider")
	check(male.rig_scene.find_child("Hair_ponytail", true, false) == null, "Original rider has no female hair meshes")
	check(woman.female and woman.rig_scene.scene_file_path.ends_with("velodrome_rider_female.glb"), "category=women selects female GLB")
	check(_same_skeleton(_skeleton(male), _skeleton(woman)), "Same bones, parents and rest positions")
	check(woman.resolved_poses.size() == 4 and woman.animator != null, "All four clips resolve on the female rider")
	var body: MeshInstance3D = woman.rig_scene.find_child("Rider", true, false)
	var shapes := []
	for i in body.mesh.get_blend_shape_count():
		shapes.append(String(body.mesh.get_blend_shape_name(i)))
	check(shapes == Visual.SHAPE_KEYS, "Body shape keys preserved: " + str(shapes))
	check(woman.get_visible_hair_style() == "ponytail", "Configured hair style visible")
	var visible := 0
	for style in Visual.HAIR_STYLES:
		var node: MeshInstance3D = woman.rig_scene.find_child("Hair_" + style, true, false)
		check(node != null and node.skin != null, "Hair mesh %s present and skinned" % style)
		if node != null and node.visible: visible += 1
	check(visible == 1, "Exactly one hair style visible")
	var tail: MeshInstance3D = woman.rig_scene.find_child("Hair_ponytail", true, false)
	var tinted := tail.get_surface_override_material(0) as StandardMaterial3D
	check(tinted != null and tinted.albedo_color.is_equal_approx(Visual.HAIR_COLORS["blond"]), "Hair colour by name")
	check(woman.set_hair_style("short") and woman.get_visible_hair_style() == "short", "Hair style switch at runtime")
	check(woman.set_hair_color("#7a5230"), "Hair colour by hex")
	check(not woman.set_hair_style("mohawk") and woman.get_visible_hair_style() == "short", "Unknown style ignored")
	check(not male.set_hair_style("ponytail"), "Male rider reports no hair meshes")
	woman.pedal(0.25, 90.0, 1200.0)
	check(woman.current_pose == 2 and woman.standing_active, "Female rider uses the same pose switching")
	var sprinter = Visual.new()
	sprinter.set_meta("rider_index", 2)
	sprinter.set_meta("category", "women")
	root.add_child(sprinter)
	var custom = Visual.new()
	custom.set_meta("rider_index", 2)
	custom.set_meta("category", "women")
	custom.set_meta("body_shapes", {"ShoulderWidth": 0.9})
	root.add_child(custom)
	await process_frame
	var sb: MeshInstance3D = sprinter.rig_scene.find_child("Rider", true, false)
	var cb: MeshInstance3D = custom.rig_scene.find_child("Rider", true, false)
	check(is_equal_approx(sb.get_blend_shape_value(sb.find_blend_shape_by_name("ShoulderWidth")), 0.75 * 0.7), "Sprinter profile shoulders toned down for rensters")
	check(is_equal_approx(sb.get_blend_shape_value(sb.find_blend_shape_by_name("ArmMass")), 0.57 * 0.7), "Sprinter profile arms toned down for rensters")
	check(is_equal_approx(sb.get_blend_shape_value(sb.find_blend_shape_by_name("ThighMass")), 0.9), "Other profile shapes unchanged")
	check(is_equal_approx(cb.get_blend_shape_value(cb.find_blend_shape_by_name("ShoulderWidth")), 0.9), "Explicit config value never scaled")
	var _pursuit_male = Visual.new()
	_pursuit_male.set_meta("pursuit_mode", true)
	root.add_child(_pursuit_male)
	var pursuit = Visual.new()
	pursuit.set_meta("rider_index", 2)
	pursuit.set_meta("pursuit_mode", true)
	pursuit.set_meta("jersey_config", {"category": "women", "hair_style": "ponytail"})
	root.add_child(pursuit)
	await process_frame
	check(pursuit.female and pursuit.rig_scene.scene_file_path.ends_with("velodrome_pursuit_female.glb"), "Women in pursuit get the female pursuit model")
	check(_same_skeleton(_skeleton(pursuit), _skeleton(_pursuit_male)), "Female pursuit rider has the pursuit skeleton")
	check(pursuit.resolved_poses.size() == 4 and pursuit.animator != null, "All four clips resolve on the female pursuit rider")
	check(pursuit.get_visible_hair_style() == "ponytail", "Hair style works on the pursuit model")
	check(pursuit.set_hair_color("rood") and pursuit.set_hair_style("low_bun"), "Hair colour and style switch on the pursuit model")
	check(pursuit.rig_scene.find_child("Bike", true, false) != null, "Pursuit bike present")
	# Service Course can change body shapes after the rider has spawned.
	pursuit.apply_body_shapes({"ShoulderWidth": -0.5, "TorsoMass": 0.8})
	var pursuit_body: MeshInstance3D = pursuit.rig_scene.find_child("Rider", true, false)
	check(is_equal_approx(pursuit_body.get_blend_shape_value(pursuit_body.find_blend_shape_by_name("TorsoMass")), 0.8), "Live body shape update applies to the pursuit rider")
	for rider in [pursuit, sprinter]:
		var rb: MeshInstance3D = rider.rig_scene.find_child("Rider", true, false)
		for style in Visual.HAIR_STYLES:
			var hm: MeshInstance3D = rider.rig_scene.find_child("Hair_" + style, true, false)
			var ok: bool = hm != null and hm.mesh.get_blend_shape_count() == Visual.SHAPE_KEYS.size()
			if ok:
				for i in hm.mesh.get_blend_shape_count():
					var bi := rb.find_blend_shape_by_name(hm.mesh.get_blend_shape_name(i))
					ok = ok and bi >= 0 and is_equal_approx(hm.get_blend_shape_value(i), rb.get_blend_shape_value(bi))
			check(ok, "Hair_%s follows the body shape keys (%s)" % [style, rider.rig_scene.scene_file_path.get_file()])
	var cfg := ConfigFile.new()
	cfg.set_value("rider_01", "name", "Test Renster")
	cfg.set_value("rider_01", "category", "women")
	cfg.set_value("rider_01", "hair_style", "low_bun")
	cfg.set_value("rider_01", "hair_color", "rood")
	var entry: Dictionary = Catalog.entry(cfg, 1, 1)
	check(entry.jersey.get("category") == "women" and entry.jersey.get("hair_style") == "low_bun" and entry.jersey.get("hair_color") == "rood", "Catalog passes appearance keys: " + str(entry.jersey))
	for n in [male, woman, sprinter, custom, pursuit, _pursuit_male]:
		n.free()
	print("FEMALE_RIDER_OK" if failures == 0 else "FEMALE_RIDER_FAILED")
	quit(0 if failures == 0 else 1)
