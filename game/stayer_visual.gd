extends Node3D
## Stayer pacer: heavy motorbike with roller and a standing pacer (source:
## assets/source_blender/build_stayer_motor.py). Same gesture API as derny_visual.gd.
## The pacer's jersey uses the national kit UV layout (make_national_kits.py), so every
## res://assets/riders/national_kits/<id>/skinsuit.png fits: set_country_kit("netherlands").
const MODEL := preload("res://assets/stayer/stayer_pilot.glb")
const CLIPS := {"ride":"SP_StayerRide", "look_back":"SP_StayerLookBack", "speed_up":"SP_StayerSpeedUp", "slow_down":"SP_StayerSlowDown"}
const RiderVisual := preload("res://rider_visual.gd")
const COVERAGE: Shader = preload("res://skinsuit_coverage.gdshader")
const BIB_PATH := "res://assets/stayer/stayer_bib_%d.png"
## Red/black motorbike jacket (assets/source_blender/make_stayer_jacket.py), same UV layout as the kits.
const JACKET_PATH := "res://assets/stayer/stayer_jacket.png"
## Roller (rol) centre behind the origin and its radius; the rider's front tyre meets it here.
const ROLLER_BEHIND_M := 1.46
const ROLLER_RADIUS_M := 0.042
## Plain kit under short national sleeves: the pacer's black undershirt.
const UNDERSHIRT := Color(0.11, 0.11, 0.12)
var animator: AnimationPlayer
var last_gesture := "ride"
var gesture_count := {"look_back":0, "speed_up":0, "slow_down":0}
var country_kit := ""
## The pacer's own motorbike jacket; worn over (instead of) a national kit while set.
var jacket := false
var bib_number := 5
## With a national kit the bib is hidden unless this is set; without a kit it is always shown.
var bib_over_kit := false
var jersey: MeshInstance3D
var bib: MeshInstance3D
var piping: MeshInstance3D
var skeleton: Skeleton3D
var roller_bone := -1
var roller_angle := 0.0
## Surface speed of the roller in m/s (e.g. while a front tyre touches it); 0 = still.
var roller_speed_mps := 0.0

func _ready() -> void:
	var model := MODEL.instantiate()
	# Blender forward -Y becomes glTF +Z, matching the game rider rigs and the derny.
	add_child(model)
	jersey = model.find_child("SP_Jersey", true, false) as MeshInstance3D
	bib = model.find_child("SP_Bib", true, false) as MeshInstance3D
	piping = model.find_child("SP_Piping", true, false) as MeshInstance3D
	skeleton = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skeleton != null: roller_bone = skeleton.find_bone("roller")
	animator = model.find_child("AnimationPlayer", true, false)
	_apply_outfit()
	if animator == null:
		push_error("Stayer model has no AnimationPlayer")
		return
	for key in CLIPS:
		var clip: Animation = animator.get_animation(CLIPS[key])
		clip.loop_mode = Animation.LOOP_LINEAR if key == "ride" else Animation.LOOP_NONE
	animator.animation_finished.connect(_finished)
	animator.play(CLIPS.ride)

func _process(delta: float) -> void:
	if roller_bone < 0 or is_zero_approx(roller_speed_mps): return
	roller_angle = fposmod(roller_angle + roller_speed_mps / ROLLER_RADIUS_M * delta, TAU)
	# Bone Y runs along the roller axle (world X).
	skeleton.set_bone_pose_rotation(roller_bone, skeleton.get_bone_rest(roller_bone).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -roller_angle))

func gesture(action: String) -> void:
	if animator == null or not CLIPS.has(action): return
	# A speed signal has priority over a look over the shoulder.
	if action == "look_back" and last_gesture in ["speed_up","slow_down"] and animator.is_playing(): return
	last_gesture = action
	gesture_count[action] += 1
	animator.play(CLIPS[action], .18)

func _finished(_clip: StringName) -> void:
	last_gesture = "ride"
	animator.play(CLIPS.ride, .18)

## National kit id (as for riders) or "" for the plain black kit. Unknown ids do nothing.
func set_country_kit(country: String) -> bool:
	var key := country.strip_edges().to_lower()
	if not key.is_empty():
		var path := RiderVisual.national_kit_path(key, "skinsuit")
		if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
			push_warning("Velodrome stayer: onbekende outfit: " + country)
			return false
	country_kit = key
	_apply_outfit()
	return true

func set_jacket(on: bool) -> void:
	jacket = on
	_apply_outfit()

func set_bib_number(number: int) -> bool:
	if not ResourceLoader.exists(BIB_PATH % number, "Texture2D"): return false
	bib_number = number
	_apply_outfit()
	return true

func _apply_outfit() -> void:
	if jersey == null: return
	jersey.set_surface_override_material(0, null)
	var texture: Texture2D = null
	if jacket: texture = load(JACKET_PATH) as Texture2D
	elif not country_kit.is_empty(): texture = _turned_kit(country_kit)
	if texture != null: jersey.set_surface_override_material(0, _kit_material(texture, .42 if jacket else -1.0))
	var plain := country_kit.is_empty() and not jacket
	if piping != null: piping.visible = plain
	if bib != null:
		bib.visible = plain or bib_over_kit
		bib.set_surface_override_material(0, null)
		if bib_number != 5 and ResourceLoader.exists(BIB_PATH % bib_number, "Texture2D"):
			var source := bib.mesh.surface_get_material(0) as StandardMaterial3D
			if source != null:
				var numbered := source.duplicate() as StandardMaterial3D
				numbered.albedo_texture = load(BIB_PATH % bib_number)
				bib.set_surface_override_material(0, numbered)

## Around the pacer's torso and left sleeve the texture runs the other way than on the riders,
## for whom the kits are drawn: turn those parts over, or the lettering is mirrored.
static var _turned := {}
static func _turned_kit(country: String) -> Texture2D:
	if _turned.has(country): return _turned[country]
	var source := load(RiderVisual.national_kit_path(country, "skinsuit")) as Texture2D
	if source == null: return null
	var image := source.get_image()
	if image.is_compressed(): image.decompress()
	image.clear_mipmaps()
	var old := image.duplicate() as Image
	var size := float(image.get_width())
	var tall := roundi(size * 0.48)
	# [left edge, one turn] in pixels, then [from, to, new place] in turns.
	for part in [[0.02, 0.58 / 1.5, [[0.0, 1.0, 0.0], [0.5, 1.0, 1.0]]], [0.62, 0.16 / 1.5, [[0.0, 0.5, 0.0], [0.5, 1.0, 0.5], [0.0, 0.5, 1.0]]]]:
		for span in part[2]:
			var from := roundi((part[0] + part[1] * span[0]) * size)
			var piece := old.get_region(Rect2i(from, 0, roundi((part[0] + part[1] * span[1]) * size) - from, tall))
			piece.flip_x()
			image.blit_rect(piece, Rect2i(Vector2i.ZERO, piece.get_size()), Vector2i(roundi((part[0] + part[1] * span[2]) * size), 0))
	image.generate_mipmaps()
	_turned[country] = ImageTexture.create_from_image(image)
	_turned[country].resource_name = source.resource_path
	return _turned[country]

func _kit_material(texture: Texture2D, roughness_override := -1.0) -> Material:
	var source := jersey.mesh.surface_get_material(0) as StandardMaterial3D
	var roughness := source.roughness if source != null else .55
	if roughness_override >= 0.0: roughness = roughness_override
	var image := texture.get_image()
	if image != null and image.is_compressed(): image.decompress()
	if image != null and image.detect_alpha() != Image.ALPHA_NONE:
		# Atlas alpha is fabric coverage: short sleeves show the black undershirt.
		var covered := ShaderMaterial.new()
		covered.shader = COVERAGE
		covered.set_shader_parameter("skinsuit_atlas", texture)
		covered.set_shader_parameter("skin_color", UNDERSHIRT)
		covered.set_shader_parameter("fabric_roughness", roughness)
		return covered
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.roughness = roughness
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return material
