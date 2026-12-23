extends Node3D
# Integrated Blender rig + skinned meshes. Contains both bicycle and cyclist.
const RIDER_SCENE: PackedScene = preload("res://assets/riders/velodrome_rider.glb")
const RIDER_FEMALE_SCENE: PackedScene = preload("res://assets/riders/velodrome_rider_female.glb")
const HAIR_STYLES: Array[String] = ["low_bun", "ponytail", "short"]
const HAIR_COLORS := {"blond": Color("d9b56a"), "lichtbruin": Color("9c7a4e"), "kastanjebruin": Color("6e4026"), "donkerbruin": Color("3b2a22"), "zwart": Color("1e1a18"), "rood": Color("b5502e"), "grijs": Color("a7a49d")}
const FEMALE_PROFILE_SCALE := {"ShoulderWidth": 0.7, "ArmMass": 0.7}
const PURSUIT_SCENE: PackedScene = preload("res://assets/riders/velodrome_pursuit.glb")
# Female pursuit rider: same skeleton, bike and clips as velodrome_pursuit.glb, plus three hair meshes.
const PURSUIT_FEMALE_SCENE: PackedScene = preload("res://assets/riders/velodrome_pursuit_female.glb")
const ShoulderPush := preload("res://contact/shoulder_push_layer.gd")
const LookBack := preload("res://contact/look_back_layer.gd")

## Visual cues for the authored contact and the return to the riding pose.
signal shoulder_contact(side: String)
signal shoulder_push_finished(role: String, side: String)
const SKINSUIT_COVERAGE: Shader = preload("res://skinsuit_coverage.gdshader")
const BASE_CADENCE: float = 60.0
const BLEND_SECONDS: float = 0.25
const POSES: Array[String] = ["cruise", "sprint_seated", "sprint_standing", "victory"]
const VICTORY_POSE := 3
const VICTORY_SECONDS := 6.0
# beta.16.16: printable areas on the skinsuit. Any PNG works; transparent pixels = no print.
const DECAL_SLOTS: Array[String] = ["back", "chest", "thigh_L", "thigh_R"]
const DECAL_DIR := "res://assets/riders/decals/"
# Opt-in per instance, independent of profile or rider index.
@export var country_kit: String = ""
@export_file("*.png") var skinsuit_png: String = ""
@export_file("*.png") var helmet_png: String = ""
@export var visor: String = ""
@export var category: String = "men"
@export var hair_style: String = ""
@export var hair_color: String = ""
@export var skin_color: String = ""
var female: bool = false
const KIT_DIR := "res://assets/riders/national_kits/"
const BIKE_COLOR_SURFACES := {
	"frame": "bike_frame_color",
	"frame2": "bike_accent_color",
	"accent": "bike_disc_color",
}
var bike_mesh: MeshInstance3D
var _bike_default_materials: Dictionary = {}
var _bike_colors: Dictionary = {}
var _default_materials: Array[Material] = []
# Index order: player, drafter, sprinter, attacker.
const SHAPE_KEYS: Array[String] = ["ShoulderWidth", "TorsoMass", "HipWidth", "ThighMass", "CalfMass", "ArmMass"]
const RIDER_SHAPES: Array = [
	[0.00, 0.00, 0.00, 0.00, 0.00, 0.00],
	[-0.24, -0.18, -0.15, -0.20, -0.18, -0.12],
	[0.75, 0.60, 0.23, 0.90, 0.75, 0.57],
	[-0.52, -0.48, -0.38, -0.48, -0.45, -0.38],
]


var rig_scene: Node3D
var animator: AnimationPlayer
var resolved_poses: Array[StringName] = []
var current_pose: int = -1
var standing_active: bool = false
var standing_amount: float = 0.0
var cadence_phase: float = 0.0
var stopped: bool = false
var victory_started: bool = false
var victory_left: float = 0.0
var exchange_overlay: Node
var shoulder_push_layer: ShoulderPush
var look_back_layer: LookBack
var body_mesh: MeshInstance3D

func _ready() -> void:
	var appearance: Dictionary = get_meta("jersey_config", {})
	var requested_category := String(get_meta("category", appearance.get("category", category))).strip_edges().to_lower()
	female = requested_category == "women"
	var pursuit := bool(get_meta("pursuit_mode", false))
	var scene: PackedScene = (PURSUIT_FEMALE_SCENE if female else PURSUIT_SCENE) if pursuit else (RIDER_FEMALE_SCENE if female else RIDER_SCENE)
	rig_scene = scene.instantiate()
	rig_scene.name = "BlenderRiderAndBike"
	add_child(rig_scene)
	animator = _find_animation_player(rig_scene)
	if animator == null:
		push_error("Velodrome rider: geen AnimationPlayer gevonden in GLB")
		return
	# Godot may namespace glTF animation names as 'Library/clip'.
	# Resolve the actual imported names, rather than assuming bare clip names.
	var imported: PackedStringArray = animator.get_animation_list()
	print("Velodrome rider - geimporteerde animaties: ", imported)
	for pose_name in POSES:
		var found: StringName = _resolve_animation(pose_name, imported)
		if found == &"":
			push_error("Velodrome rider: clip ontbreekt: " + pose_name + "; beschikbaar: " + str(imported))
			return
		resolved_poses.append(found)
		var clip: Animation = animator.get_animation(found)
		if clip != null:
			clip.loop_mode = Animation.LOOP_LINEAR
	# Drive the imported clip explicitly from cadence phase.
	# This avoids pause/play state races and ensures the bones update each frame.
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_play_pose(0)
	# A MANUAL AnimationPlayer must be advanced explicitly: seek() alone
	# may move the playhead without evaluating all animated skeleton tracks.
	animator.advance(0.0)
	var rider_index: int = int(get_meta("rider_index", 0))
	_apply_rider_profile(rider_index)
	_apply_default_decals(int(get_meta("appearance_profile",rider_index)))
	bike_mesh = rig_scene.find_child("Bike", true, false) as MeshInstance3D
	body_mesh = rig_scene.find_child("Rider", true, false) as MeshInstance3D
	if body_mesh != null:
		for surface in range(body_mesh.mesh.get_surface_count()):
			_default_materials.append(body_mesh.get_surface_override_material(surface))
	var config := appearance.duplicate()
	for key in ["country_kit", "skinsuit_png", "helmet_png", "visor", "skin_color"]:
		config[key] = get_meta(key, config.get(key, get(key)))
	apply_outfit(config)
	if female:
		set_hair_style(String(get_meta("hair_style", config.get("hair_style", hair_style))))
		set_hair_color(String(get_meta("hair_color", config.get("hair_color", hair_color))))

func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found: AnimationPlayer = _find_animation_player(child)
		if found != null:
			return found
	return null

func _resolve_animation(requested: String, imported: PackedStringArray) -> StringName:
	# Support Blender exports both with and without the _loop suffix,
	# including names prefixed by an AnimationLibrary in Godot.
	var candidates: Array[String] = [requested + "_loop", requested]
	for candidate in candidates:
		for label in imported:
			if label == candidate:
				return StringName(label)
		for label in imported:
			if label.ends_with("/" + candidate) or label.ends_with("|" + candidate) or label.ends_with(":" + candidate):
				return StringName(label)
	return &""

func _apply_rider_profile(index: int) -> void:
	index = clampi(index, 0, 3)
	var body: MeshInstance3D = rig_scene.find_child("Rider", true, false) as MeshInstance3D
	if body == null or body.mesh == null:
		push_warning("Velodrome rider: Rider mesh niet gevonden; geen profiel")
		return
	_update_body_shapes(body, index, get_meta("body_shapes", {}))
	# Independent material overrides on every instance. Neither mutate shared
	# GLB materials nor tint skin, chain, tires, visor or other bike parts.
	var palettes: Array[Dictionary] = [
		{"suit": Color("eac736"), "accent": Color("fff2a9"), "helmet": Color("eac736"), "helmet2": Color("fff3bd"), "panel": Color("252934"), "glove": Color("292c36"), "shoe": Color("eeeeee")},
		{"suit": Color("35ad77"), "accent": Color("ccf4dc"), "helmet": Color("219b68"), "helmet2": Color("b0eacd"), "panel": Color("26392d"), "glove": Color("23312a"), "shoe": Color("f1f1eb")},
		{"suit": Color("268cd3"), "accent": Color("8cd5ff"), "helmet": Color("187ec2"), "helmet2": Color("adddff"), "panel": Color("172a4b"), "glove": Color("18263e"), "shoe": Color("f3f4f6")},
		{"suit": Color("df504b"), "accent": Color("ffc9a1"), "helmet": Color("d7433d"), "helmet2": Color("ffac8a"), "panel": Color("382629"), "glove": Color("30252a"), "shoe": Color("eeeeee")},
	]
	_apply_palette_to_mesh(body, palettes[clampi(int(get_meta("appearance_profile",index)),0,3)])
	print("Velodrome rider: profiel ", index, " morphs ", RIDER_SHAPES[index])

func apply_body_shapes(shapes: Dictionary) -> void:
	if body_mesh != null: _update_body_shapes(body_mesh, int(get_meta("rider_index", 0)), shapes)

func _update_body_shapes(body: MeshInstance3D, index: int, shapes: Dictionary) -> void:
	# Keep the rig, pedals and hands aligned while adjusting the body mesh.
	for shape_index in range(body.mesh.get_blend_shape_count()):
		var shape_name := String(body.mesh.get_blend_shape_name(shape_index))
		var profile_key := SHAPE_KEYS.find(shape_name)
		if profile_key >= 0:
			body.set_blend_shape_value(shape_index, clampf(float(shapes.get(shape_name, profile_shape(index, profile_key, female))), -1.0, 1.0))
	_sync_hair_shapes(body)

func _apply_palette_to_mesh(mesh_node: MeshInstance3D, palette: Dictionary) -> void:
	if mesh_node.mesh == null:
		return
	for surface_index in range(mesh_node.mesh.get_surface_count()):
		var material: Material = mesh_node.mesh.surface_get_material(surface_index)
		if not material is StandardMaterial3D:
			continue
		var src: StandardMaterial3D = material as StandardMaterial3D
		var material_name: String = src.resource_name.to_lower()
		# Some glTF importers append suffixes; require a material name prefix.
		var category: String = ""
		for k in palette.keys():
			if material_name == String(k) or material_name.begins_with(String(k) + ".") or material_name.begins_with(String(k) + "_"):
				category = String(k)
				break
		if category.is_empty():
			continue
		var colored: StandardMaterial3D = src.duplicate() as StandardMaterial3D
		colored.albedo_color = palette[category]
		mesh_node.set_surface_override_material(surface_index, colored)

static func national_kit_path(kit: String, piece: String) -> String:
	var id := kit.strip_edges().to_lower()
	return KIT_DIR.path_join(id).path_join(piece + ".png") if id.is_valid_identifier() else ""

## Applies the same outfit precedence on spawn and during live appearance changes.
func apply_outfit(config: Dictionary) -> void:
	var requested_skin: Variant = config.get("skin_color", "")
	skin_color = normalized_hex_color(requested_skin) if requested_skin is String else ""
	var kit := str(config.get("country_kit", "")).strip_edges()
	var suit := str(config.get("skinsuit_png", "")).strip_edges()
	if suit.is_empty() or not set_skinsuit_png(suit):
		if not set_country_kit(kit):
			set_country_kit("")
	var helmet := str(config.get("helmet_png", "")).strip_edges()
	if bool(config.get("helmet_default", false)):
		set_helmet_png("")
	elif helmet.is_empty() or not set_helmet_png(helmet):
		var automatic := national_kit_path(kit if not kit.is_empty() else str(config.get("legacy_helmet_kit", "")), "helmet")
		set_helmet_png(automatic if not automatic.is_empty() and ResourceLoader.exists(automatic, "Texture2D") else "")
	set_visor(str(config.get("visor", "")))
	_apply_skin_color()
	_apply_bike_colors(config)

static func normalized_bike_color(value: String) -> String:
	return normalized_hex_color(value)

static func normalized_hex_color(value: String) -> String:
	var hex := value.strip_edges().trim_prefix("#").to_lower()
	return "#" + hex if hex.length() == 6 and hex.is_valid_html_color() else ""

## An empty or invalid colour restores the original model skin.
## Only instance overrides are changed, including exposed skin in short-sleeve kits.
func set_skin_color(value: String) -> bool:
	skin_color = normalized_hex_color(value)
	_apply_skin_color()
	return value.strip_edges().is_empty() or not skin_color.is_empty()

func _skin_tint() -> Color:
	if not skin_color.is_empty():
		return Color.html(skin_color)
	if body_mesh != null and body_mesh.mesh != null:
		for surface in body_mesh.mesh.get_surface_count():
			var source := body_mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if source != null and source.resource_name == "skin":
				return source.albedo_color
	return Color(0.96, 0.72, 0.56)

func _apply_skin_color() -> void:
	if body_mesh == null or body_mesh.mesh == null or _default_materials.size() != body_mesh.mesh.get_surface_count():
		return
	var tint := _skin_tint()
	for surface in body_mesh.mesh.get_surface_count():
		var source := body_mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if source == null: continue
		var active := body_mesh.get_active_material(surface)
		if active is ShaderMaterial and active.shader == SKINSUIT_COVERAGE:
			# Created per rider by _apply_skinsuit_texture.
			active.set_shader_parameter("skin_color", tint)
		elif source.resource_name == "skin" or (source.resource_name == "skin_kit" and active is StandardMaterial3D and active.albedo_texture == null):
			if skin_color.is_empty():
				body_mesh.set_surface_override_material(surface, _default_materials[surface])
			else:
				var colored := source.duplicate() as StandardMaterial3D
				colored.albedo_color = tint
				body_mesh.set_surface_override_material(surface, colored)

func _apply_bike_colors(config: Dictionary) -> void:
	if bike_mesh == null or bike_mesh.mesh == null: return
	for surface in bike_mesh.mesh.get_surface_count():
		var source := bike_mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if source == null: continue
		var field: String = BIKE_COLOR_SURFACES.get(source.resource_name.get_slice(".", 0), "")
		if field.is_empty(): continue
		var paint := normalized_bike_color(str(config.get(field, "")))
		if paint == _bike_colors.get(surface, ""): continue
		if not _bike_default_materials.has(surface):
			_bike_default_materials[surface] = bike_mesh.get_surface_override_material(surface)
		var original: Material = _bike_default_materials[surface]
		if paint.is_empty():
			bike_mesh.set_surface_override_material(surface, original)
		else:
			var base: StandardMaterial3D = original if original is StandardMaterial3D else source
			var colored := base.duplicate() as StandardMaterial3D
			colored.albedo_color = Color.html(paint)
			bike_mesh.set_surface_override_material(surface, colored)
		_bike_colors[surface] = paint

## Empty restores this rider's original palette and decals. Unknown IDs do nothing.
## Call before ready or at runtime; the same atlas fits both exported rigs.
func set_country_kit(country: String) -> bool:
	var key := country.strip_edges().to_lower()
	var path := national_kit_path(key, "skinsuit")
	if not key.is_empty() and (path.is_empty() or not ResourceLoader.exists(path, "Texture2D")):
		push_warning("Velodrome rider: onbekende outfit: " + country)
		return false
	if body_mesh == null:
		country_kit = key
		return true
	if _default_materials.size() != body_mesh.mesh.get_surface_count():
		return false
	# Load and validate before changing any instance overrides.
	var texture: Texture2D = null
	if not key.is_empty():
		texture = load(path) as Texture2D
		if texture == null:
			return false
	_apply_skinsuit_texture(texture)
	country_kit = key
	skinsuit_png = ""
	return true

## Plain per-instance training kit; leaves skin and bicycle materials untouched.
func set_training_colour(colour: Color) -> void:
	if body_mesh == null: return
	set_country_kit("")
	_apply_palette_to_mesh(body_mesh,{"suit":colour,"accent":colour.lightened(.3),"helmet":colour,"helmet2":colour.lightened(.3)})
	for slot in DECAL_SLOTS: set_decal(slot,null)

## Optional atlas path per rider. Empty or invalid paths restore original colors.
## Relative paths are relative to res://; user:// and absolute PNG paths also work.
func set_skinsuit_png(png_path: String) -> bool:
	var file := png_path.strip_edges().replace("\\", "/")
	if body_mesh == null:
		skinsuit_png = file
		return true
	var texture: Texture2D = load_outfit_png(file)
	_apply_skinsuit_texture(texture)
	country_kit = ""
	skinsuit_png = file if texture != null else ""
	if texture == null and not file.is_empty():
		push_warning("Velodrome rider: skinsuit_png niet geladen; standaardkleuren: " + file)
		return false
	return true

func _apply_skinsuit_texture(texture: Texture2D) -> void:
	if body_mesh == null or _default_materials.size() != body_mesh.mesh.get_surface_count():
		return
	for surface in range(body_mesh.mesh.get_surface_count()):
		var src := body_mesh.mesh.surface_get_material(surface)
		if src != null and (src.resource_name.ends_with("_kit") or src.resource_name.begins_with("decal_")):
			body_mesh.set_surface_override_material(surface, _default_materials[surface])
	if texture == null:
		_apply_skin_color()
		return
	var image := texture.get_image()
	if image != null and image.is_compressed():
		image.decompress()
	var has_coverage := image != null and image.detect_alpha() != Image.ALPHA_NONE
	var skin := _skin_tint()
	for surface in range(body_mesh.mesh.get_surface_count()):
		var src := body_mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if src == null or not src.resource_name.to_lower().ends_with("_kit"):
			continue
		if has_coverage:
			var covered := ShaderMaterial.new()
			covered.shader = SKINSUIT_COVERAGE
			covered.resource_name = src.resource_name
			covered.set_shader_parameter("skinsuit_atlas", texture)
			covered.set_shader_parameter("skin_color", skin)
			covered.set_shader_parameter("fabric_roughness", src.roughness)
			body_mesh.set_surface_override_material(surface, covered)
			continue
		var material := src.duplicate() as StandardMaterial3D
		material.albedo_color = Color.WHITE
		material.albedo_texture = texture
		material.texture_repeat = false
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		body_mesh.set_surface_override_material(surface, material)
	for slot in DECAL_SLOTS:
		set_decal(slot, null)

static func load_outfit_png(png_path: String) -> Texture2D:
	var file := png_path.strip_edges().replace("\\", "/")
	if file.is_empty() or file.get_extension().to_lower() != "png":
		return null
	if not file.is_absolute_path():
		file = "res://" + file.trim_prefix("./")
	if file.begins_with("res://") and ResourceLoader.exists(file):
		return load(file) as Texture2D
	if FileAccess.file_exists(file):
		var image := Image.new()
		if image.load(file) == OK and not image.is_empty():
			image.generate_mipmaps()
			return ImageTexture.create_from_image(image)
	return null

## Independent PNG for the opaque helmet shell and center stripe only.
func set_helmet_png(png_path: String) -> bool:
	var file := png_path.strip_edges()
	if body_mesh == null:
		helmet_png = file
		return true
	var texture := load_outfit_png(file)
	for surface in range(body_mesh.mesh.get_surface_count()):
		var src := body_mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if src == null or src.resource_name not in ["helmet", "helmet2"]:
			continue
		body_mesh.set_surface_override_material(surface, _default_materials[surface])
		if texture != null:
			var material := src.duplicate() as StandardMaterial3D
			material.albedo_color = Color.WHITE
			material.albedo_texture = texture
			material.texture_repeat = false
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			body_mesh.set_surface_override_material(surface, material)
	helmet_png = file if texture != null else ""
	if texture == null and not file.is_empty():
		push_warning("Velodrome rider: helmet_png niet geladen; standaardkleuren: " + file)
		return false
	return true

## Two explicit options; omitted/empty keeps the original imported visor.
func set_visor(style: String) -> bool:
	var key := style.strip_edges().to_lower()
	var valid := key in ["", "donker", "doorzichtig"]
	if body_mesh == null:
		visor = key if valid else ""
		return valid
	for surface in range(body_mesh.mesh.get_surface_count()):
		var src := body_mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if src == null or src.resource_name != "visor":
			continue
		body_mesh.set_surface_override_material(surface, _default_materials[surface])
		if valid and not key.is_empty():
			var material := src.duplicate() as StandardMaterial3D
			material.albedo_color = Color(0.035, 0.045, 0.065, 0.88) if key == "donker" else Color(0.92, 0.97, 1.0, 0.16)
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			body_mesh.set_surface_override_material(surface, material)
	visor = key if valid else ""
	if not valid:
		push_warning("Velodrome rider: visor moet donker of doorzichtig zijn: " + style)
	return valid

# ---------------------------------------------------------------- decals (logo / number)
func _apply_default_decals(index: int) -> void:
	# Defaults: race number on the back (1..4), logo on chest and thighs.
	# Replace the PNGs in assets/riders/decals/ or call set_decal() at runtime.
	var number_path := DECAL_DIR + "decal_back_%d.png" % (clampi(index, 0, 3) + 1)
	if ResourceLoader.exists(number_path):
		set_decal("back", load(number_path))
	if ResourceLoader.exists(DECAL_DIR + "decal_chest.png"):
		set_decal("chest", load(DECAL_DIR + "decal_chest.png"))
	if ResourceLoader.exists(DECAL_DIR + "decal_thigh.png"):
		set_decal("thighs", load(DECAL_DIR + "decal_thigh.png"))

## slot: "back", "chest", "thigh_L", "thigh_R" or "thighs" (both). texture = null removes the print.
## The image is stretched over the print area (back 25x25 cm, chest 24x12 cm, thighs 22x8.5 cm).
func set_decal(slot: String, texture: Texture2D) -> void:
	if slot == "thighs":
		set_decal("thigh_L", texture)
		set_decal("thigh_R", texture)
		return
	if body_mesh == null:
		body_mesh = rig_scene.find_child("Rider", true, false) as MeshInstance3D
	if body_mesh == null or body_mesh.mesh == null:
		return
	for surface_index in range(body_mesh.mesh.get_surface_count()):
		var src: Material = body_mesh.mesh.surface_get_material(surface_index)
		if src == null or not src.resource_name.to_lower().begins_with("decal_" + slot.to_lower()):
			continue
		var m := StandardMaterial3D.new()
		m.resource_name = src.resource_name
		m.roughness = 0.6
		m.texture_repeat = false
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		if texture == null:
			m.albedo_color = Color(1, 1, 1, 0)
		else:
			m.albedo_texture = texture
		body_mesh.set_surface_override_material(surface_index, m)

## Winner's salute: both arms up for VICTORY_SECONDS after crossing the line (keeps pedalling).
func set_victory(active: bool) -> void:
	if active and not victory_started:
		cancel_look_back()
		cancel_shoulder_push()
		victory_started = true
		victory_left = VICTORY_SECONDS
	elif not active:
		victory_started = false
		victory_left = 0.0

func _play_pose(index: int) -> void:
	if animator == null or resolved_poses.size() != POSES.size():
		return
	if index == current_pose:
		return
	var clip_name: StringName = resolved_poses[index]
	# Use instant, phase-accurate clip switching; manual crossfades need
	# additional evaluation and could leave the old pose in place.
	animator.play(clip_name, 0.0, 1.0)
	current_pose = index
	_apply_phase()
	animator.advance(0.0)
	print("Velodrome rider: actieve animatie ", clip_name)

func _apply_phase() -> void:
	if animator == null or resolved_poses.size() != POSES.size() or current_pose < 0:
		return
	var clip: Animation = animator.get_animation(resolved_poses[current_pose])
	if clip == null:
		return
	var time_pos: float = (cadence_phase / TAU) * clip.length
	animator.seek(time_pos, true)
	# Refresh Skeleton3D/skin transforms at the requested crank phase.
	animator.advance(0.0)

func pedal(delta: float, cadence_rpm: float, power_w: float = 0.0) -> void:
	if animator == null or resolved_poses.size() != POSES.size():
		return
	stopped = false
	# Above 800 W stand up; remain standing down to 700 W.
	if standing_active:
		if power_w < 700.0:
			standing_active = false
	elif power_w > 800.0:
		standing_active = true
	var target: int = 2 if standing_active else (1 if power_w > 300.0 else 0)
	if bool(get_meta("pursuit_mode", false)):
		standing_active = false
		target = 0
	if victory_left > 0.0 and not bool(get_meta("pursuit_mode", false)):
		victory_left = maxf(0.0, victory_left - delta)
		standing_active = false
		target = VICTORY_POSE
	if target != current_pose:
		_play_pose(target)
	var cadence_value: float = maxf(0.0, cadence_rpm)
	cadence_phase = fposmod(cadence_phase + cadence_value * TAU / 60.0 * delta, TAU)
	if exchange_overlay != null and is_instance_valid(exchange_overlay):
		exchange_overlay.call("drive",cadence_phase,resolved_poses[current_pose])
		standing_amount = move_toward(standing_amount,1.0 if standing_active else 0.0,delta*4.0)
		return
	# Evaluate animated bones each physics frame in MANUAL mode.
	animator.advance(delta * cadence_value / BASE_CADENCE)
	# Keep crank angle phase continuous across animation switches.
	_apply_phase()
	standing_amount = move_toward(standing_amount, 1.0 if standing_active else 0.0, delta * 4.0)

func get_pov_sway() -> float:
	return sin(cadence_phase) * standing_amount if not stopped else 0.0

func finish_pose(_winner: bool) -> void:
	if stopped:
		return
	cancel_shoulder_push()
	cancel_look_back()
	stopped = true
	standing_active = false
	standing_amount = 0.0
	_apply_phase()

func resume_riding() -> void:
	stopped = false
	_apply_phase()

static func profile_shape(index: int, key: int, female: bool) -> float:
	var value: float = RIDER_SHAPES[index][key]
	if female and value > 0.0:
		value *= float(FEMALE_PROFILE_SCALE.get(SHAPE_KEYS[key], 1.0))
	return value

func _hair_mesh(style: String) -> MeshInstance3D:
	if rig_scene == null:
		return null
	return rig_scene.find_child("Hair_" + style, true, false) as MeshInstance3D

func set_hair_style(style: String) -> bool:
	var key := style.strip_edges().to_lower()
	if key.is_empty(): key = "low_bun"
	if not HAIR_STYLES.has(key):
		push_warning("Velodrome rider: onbekend kapsel: " + style)
		return false
	var found := false
	for name in HAIR_STYLES:
		var node := _hair_mesh(name)
		if node != null:
			node.visible = name == key
			found = true
	if found: hair_style = key
	return found

func set_hair_color(value: String) -> bool:
	var key := value.strip_edges().to_lower()
	var colour: Color
	if key.is_empty(): colour = Color.WHITE
	elif HAIR_COLORS.has(key):
		colour = HAIR_COLORS[key]
	elif key.is_valid_html_color():
		colour = Color.html(key)
	else:
		push_warning("Velodrome rider: onbekende haarkleur: " + value)
		return false
	var found := false
	for name in HAIR_STYLES:
		var node := _hair_mesh(name)
		if node == null or node.mesh == null: continue
		for surface in range(node.mesh.get_surface_count()):
			var src := node.mesh.surface_get_material(surface) as StandardMaterial3D
			if src != null and src.resource_name.to_lower().begins_with("hair"):
				var tinted: StandardMaterial3D = null
				if not key.is_empty():
					tinted = src.duplicate() as StandardMaterial3D
					tinted.albedo_color = colour
				node.set_surface_override_material(surface, tinted)
				found = true
	if found: hair_color = key
	return found

func get_visible_hair_style() -> String:
	for name in HAIR_STYLES:
		var node := _hair_mesh(name)
		if node != null and node.visible: return name
	return ""

## Hair meshes carry the same shape keys as the body (built from the back surface beneath them), so a
## broader or slimmer back moves the ponytail / bun with it. Copy the body's values onto every hair mesh.
func _sync_hair_shapes(body: MeshInstance3D) -> void:
	for style_name in HAIR_STYLES:
		var hair := _hair_mesh(style_name)
		if hair == null or hair.mesh == null:
			continue
		for i in range(hair.mesh.get_blend_shape_count()):
			var shape_index := body.find_blend_shape_by_name(hair.mesh.get_blend_shape_name(i))
			if shape_index >= 0:
				hair.set_blend_shape_value(i, body.get_blend_shape_value(shape_index))

## Give a shoulder push to the rider on `side` ("L" = this rider's left, "R" = right). The furthest point is
## held so the whole move lasts `duration` seconds (default 2.0, minimum 1.25); pushing out and returning keep
## their authored speed. Only the upper body moves; the bike and the actual sideways movement stay in Godot.
## Returns false when not possible (pursuit bike, victory salute, finished, Madison exchange in progress).
func shoulder_push(side: String, duration: float = 2.0) -> bool:
	return _start_shoulder_push("give", side, duration)

## Play the companion reaction on the same timeline as the giver's clip.
func receive_shoulder_push(from_side: String, duration: float = 2.0) -> bool:
	return _start_shoulder_push("take", from_side, duration)

func is_shoulder_push_active() -> bool:
	return shoulder_push_layer != null and is_instance_valid(shoulder_push_layer) and not shoulder_push_layer.done

func set_shoulder_push_paused(paused: bool) -> void:
	if is_shoulder_push_active():
		shoulder_push_layer.paused = paused

func cancel_shoulder_push() -> void:
	if is_shoulder_push_active():
		shoulder_push_layer.done = true
		shoulder_push_layer.queue_free()
	shoulder_push_layer = null

func set_look_back(amount: float, side: float = -1.0) -> void:
	if amount <= 0.0 or rig_scene == null or stopped or victory_left > 0.0 or is_shoulder_push_active() or (exchange_overlay != null and is_instance_valid(exchange_overlay)):
		cancel_look_back()
		return
	if not is_instance_valid(look_back_layer):
		var skeleton := rig_scene.find_child("Skeleton3D", true, false) as Skeleton3D
		if skeleton == null: return
		look_back_layer = LookBack.new()
		look_back_layer.name = "LookBack"
		skeleton.add_child(look_back_layer)
	look_back_layer.weight = clampf(amount, 0.0, 1.0)
	look_back_layer.side = side

func cancel_look_back() -> void:
	if is_instance_valid(look_back_layer):
		look_back_layer.weight = 0.0
		look_back_layer.queue_free()
	look_back_layer = null

func _start_shoulder_push(role: String, side: String, duration: float) -> bool:
	if rig_scene == null or bool(get_meta("pursuit_mode", false)) or stopped or victory_left > 0.0:
		return false
	if exchange_overlay != null and is_instance_valid(exchange_overlay):
		return false
	var skeleton := rig_scene.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton == null:
		return false
	if role == "take" and is_shoulder_push_active() and shoulder_push_layer.role == "give":
		return false
	var layer := ShoulderPush.new()
	layer.name = "ShoulderPush"
	if not layer.setup(role, side, duration):
		layer.free()
		return false
	cancel_look_back()
	cancel_shoulder_push()
	layer.contact.connect(func(s: String) -> void: shoulder_contact.emit(s))
	layer.finished.connect(func(r: String, s: String) -> void: shoulder_push_finished.emit(r, s))
	skeleton.add_child(layer)
	shoulder_push_layer = layer
	return true
