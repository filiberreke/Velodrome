extends SceneTree
## Render all national menu thumbnails with a graphics-capable Godot session.
## Pass an absolute output directory after --.

const Preview := preload("res://player_appearance_preview.gd")
const RiderBox := preload("res://rennersboxen/rider_box.gd")
const Podium := preload("res://results_podium.gd")
const Gate := preload("res://assets/start_gate/pursuit_start_gate_with_helpers.glb")
const ShirtShader := preload("res://helper_team_shirt.gdshader")
const Visual := preload("res://rider_visual.gd")
const KITS := ["belgium", "netherlands", "france"]

func _initialize() -> void:
	render.call_deferred()

func render() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.size() != 1 or not arguments[0].is_absolute_path():
		printerr("Pass one absolute output directory after --.")
		quit(2)
		return
	if DisplayServer.get_name() == "headless":
		printerr("A graphics display is required to render the tile.")
		quit(2)
		return

	var output := arguments[0]
	var directory_error := DirAccess.make_dir_recursive_absolute(output)
	if directory_error != OK:
		printerr(error_string(directory_error))
		quit(1)
		return

	var preview := Preview.new()
	preview.size = Vector2(560, 400)
	root.add_child(preview)
	preview.viewport.transparent_bg = true
	preview.viewport.msaa_3d = Viewport.MSAA_4X
	preview.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	preview.show_configuration({"country_kit": "belgium"})
	preview.rider.position = Vector3(1.94, 0, 1.12)
	preview.rider.rotation_degrees.y = -7.0
	Podium.standing_pose(preview.rider, false)

	preview.camera.size = 3.75
	preview.camera.position = Vector3(-1.96, 2.48, 8.0)
	preview.camera.look_at(Vector3(0.0, 1.06, 0.55))
	for country in RiderBox.COUNTRIES:
		var box := RiderBox.new()
		box.country = country
		box.include_barriers = false
		box.include_equipment = false
		preview.stage.add_child(box)
		box._bike(Vector3(-1.88, 0.0, 1.31))
		add_jerseys(box)
		preview.show_configuration({"country_kit": country})
		await process_frame
		RenderingServer.force_draw(false)
		await process_frame
		RenderingServer.force_draw(false)
		var capture := preview.viewport.get_texture().get_image()
		if capture == null or capture.is_empty() or capture.get_used_rect().size.x < 260:
			push_error("Configuration tile render is empty for " + country)
			quit(1)
			return
		var path := output.path_join(country + ".webp")
		var error := capture.save_webp(path)
		if error != OK:
			printerr("Could not save %s (%s)" % [path, error_string(error)])
			quit(1)
			return
		print("Rendered " + country)
		box.free()
	quit()


func add_jerseys(box: Node3D) -> void:
	var source := Gate.instantiate()
	var top := 1.86
	var depth := 0.64
	var rail := box._mat("acb7c1", 0.75) as StandardMaterial3D
	var wood := box._mat("aa7849") as StandardMaterial3D
	box._rod(Vector3(-1.24, top + .09, depth), Vector3(1.24, top + .09, depth), .016, rail)
	# Reuse the helper's shirt and sleeves. Their UVs match the race kit atlas.
	var shirt := source.find_child("Helper_Left_shirt", true, false) as MeshInstance3D
	var bounds := shirt.get_aabb()
	var origin := Vector3(bounds.get_center().x, bounds.end.y, bounds.get_center().z)
	var parts: Array[Node] = [shirt]
	parts.append_array(source.find_children("Helper_Left_sleeve*", "MeshInstance3D", true, false))
	for i in KITS.size():
		var nation: String = KITS[i]
		var material := ShaderMaterial.new()
		material.shader = ShirtShader
		material.set_shader_parameter("team_color", Color("e7e5df"))
		material.set_shader_parameter("team_atlas", load(Visual.national_kit_path(nation, "skinsuit")))
		material.set_shader_parameter("use_atlas", true)
		var x := (i - 1) * .64 + .04
		var anchor := Node3D.new()
		anchor.position = Vector3(x, top - .095, depth)
		box.add_child(anchor)
		for part: MeshInstance3D in parts:
			var piece := MeshInstance3D.new()
			piece.mesh = part.mesh
			piece.transform = part.transform
			piece.position -= origin
			piece.material_override = material
			anchor.add_child(piece)
		var shoulder := Vector3(x, top - .005, depth)
		var left := Vector3(x - .20, top - .14, depth)
		var right := Vector3(x + .20, top - .14, depth)
		box._rod(left, shoulder, .012, wood)
		box._rod(shoulder, right, .012, wood)
		box._rod(left, right, .009, wood)
		box._rod(shoulder, Vector3(x, top + .10, depth), .009, rail)
	source.free()
