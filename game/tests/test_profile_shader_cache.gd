extends SceneTree

# Run in an isolated project/user directory. Use OpenGL (without --headless)
# as well to exercise real shader compilation after changing profiles.
const Storage := preload("res://player_storage.gd")
const FIRST := "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"
const SECOND := "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb"
var failed := false

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func run() -> void:
	var original := Storage.original_root
	if DirAccess.dir_exists_absolute(original.path_join("players")):
		push_error("Use isolated test data")
		quit(1)
		return
	var initialized := original.path_join("shader_cache/SceneShaderGLES3/regression-version")
	check(DirAccess.make_dir_recursive_absolute(initialized) == OK, "Create initialized renderer layout")
	var binary := FileAccess.open(initialized.path_join("existing.cache"), FileAccess.WRITE)
	binary.store_string("synthetic shader cache")
	binary.close()
	var local := Storage.create_local("Shader cache regression")
	check(not local.is_empty(), "Create local profile")
	for profile in [{"kind":"atproto", "id":FIRST}, {"kind":"atproto", "id":SECOND}, {"kind":"local", "id":local}]:
		var source := ProjectSettings.globalize_path("user://shader_cache")
		check(Storage.activate(profile.kind, profile.id), "Activate profile")
		var target := ProjectSettings.globalize_path("user://shader_cache")
		check(target != source, "Profile selection changes user data location")
		check(DirAccess.dir_exists_absolute(target.path_join("SceneShaderGLES3/regression-version")),
			"Preserve initialized renderer directories across profile changes")
		check(not FileAccess.file_exists(target.path_join("SceneShaderGLES3/regression-version/existing.cache")),
			"Do not copy shader binaries between profiles")
		var probe := FileAccess.open(target.path_join("SceneShaderGLES3/regression-version/probe.cache"), FileAccess.WRITE)
		check(probe != null, "Shader cache files can be created after profile selection")
		if probe != null: probe.close()
		if DisplayServer.get_name() != "headless":
			var rectangle := ColorRect.new()
			rectangle.size = Vector2(100, 100)
			var shader := Shader.new()
			shader.code = "shader_type canvas_item; void fragment() { COLOR = vec4(0.13, 0.27, 0.41, 1.0); }"
			var material := ShaderMaterial.new()
			material.shader = shader
			rectangle.material = material
			root.add_child(rectangle)
			for frame in 8: await process_frame
			rectangle.free()
	Storage.clear_selection()
	check(ProjectSettings.globalize_path("user://shader_cache") == original.path_join("shader_cache"),
		"Restore original cache location on sign-out")
	if not failed: print("PASS shader cache across profile switches")
	quit(1 if failed else 0)
