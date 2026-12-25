extends Node3D
## Outside the stadium is another world, and there you wear another shirt: a woollen
## Vélodrome shirt with leather helmet for you, three famous colours for the others.
## Drawn by source_blender/roubaix_tour/build_kits.py.
const FOLDER := "res://assets/roubaix_tour/kits/"
const DUST := preload("res://assets/roubaix_tour/dust.png")
const SWITCH_AT := 0.10 ## Seconds: the flash is at its brightest.
const FLASH_S := 0.55
var rider: Node3D ## The visual that was prepared.
var worn := false
var clock := INF
var _tour_look := {}
var _own_look := {}
var sparks: CPUParticles3D
var flash: MeshInstance3D

## Settings of a rival, in the form of any other rider's appearance.
static func rival(kit: String, frame: String, accent: String, disc: String) -> Dictionary:
	return {"skinsuit_png": FOLDER + kit + "_suit.png", "helmet_png": FOLDER + kit + "_helmet.png", "visor": "donker",
		"bike_frame_color": frame, "bike_accent_color": accent, "bike_disc_color": disc}

func build() -> void:
	name = "Wardrobe"
	sparks = CPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.emitting = false
	sparks.one_shot = true
	sparks.amount = 110
	sparks.lifetime = 1.1
	sparks.explosiveness = 0.92
	sparks.local_coords = true
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.45
	sparks.direction = Vector3(0, 0.6, -0.4)
	sparks.spread = 180.0
	sparks.initial_velocity_min = 0.7
	sparks.initial_velocity_max = 2.6
	sparks.damping_min = 1.2
	sparks.damping_max = 2.4
	sparks.gravity = Vector3(0, -1.1, -1.4)
	sparks.angle_max = 180.0
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.5
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	sparks.scale_amount_curve = shrink
	var colours := Gradient.new()
	colours.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	colours.offsets = PackedFloat32Array([0.0, 0.4, 0.75])
	colours.colors = PackedColorArray([Color("f2a12c"), Color("fff3d6"), Color("3f9bff")])
	sparks.color_initial_ramp = colours
	var flake := QuadMesh.new()
	flake.size = Vector2(0.055, 0.055)
	flake.material = _glow(BaseMaterial3D.BILLBOARD_PARTICLES)
	sparks.mesh = flake
	add_child(sparks)
	flash = MeshInstance3D.new()
	flash.name = "Flash"
	var quad := QuadMesh.new()
	quad.size = Vector2(3.4, 3.4)
	var light := _glow(BaseMaterial3D.BILLBOARD_ENABLED)
	light.albedo_texture = DUST
	light.no_depth_test = true
	quad.material = light
	flash.mesh = quad
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.hide()
	add_child(flash)

func _glow(mode: int) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.vertex_color_use_as_albedo = true
	paint.billboard_mode = mode
	paint.billboard_keep_scale = true
	paint.disable_fog = true
	return paint

## While loading: reading the cloth back from the graphics card takes too long for a moving picture.
func prepare(visual: Node3D) -> void:
	rider = visual
	worn = false
	clock = INF
	_own_look = _look()
	rider.set_skinsuit_png(FOLDER + "retro_suit.png")
	rider.set_helmet_png(FOLDER + "retro_helmet.png")
	rider.set_visor("doorzichtig")
	_tour_look = _look()
	_wear(_own_look)

## Everything a change of clothes touches: materials of this one rider, and what they are called.
func _look() -> Dictionary:
	var cloth: Array[Material] = []
	for surface in rider.body_mesh.mesh.get_surface_count(): cloth.append(rider.body_mesh.get_surface_override_material(surface))
	return {"cloth": cloth, "country_kit": rider.country_kit, "skinsuit_png": rider.skinsuit_png, "helmet_png": rider.helmet_png, "visor": rider.visor}

func _wear(look: Dictionary) -> void:
	for surface in look.cloth.size(): rider.body_mesh.set_surface_override_material(surface, look.cloth[surface])
	for key in ["country_kit", "skinsuit_png", "helmet_png", "visor"]: rider.set(key, look[key])

func _in_tour_look() -> bool: return rider.skinsuit_png == _tour_look.skinsuit_png

func _switch(on: bool) -> void:
	worn = on
	if on:
		_own_look = _look() # He may have picked another shirt since.
		_wear(_tour_look)
	elif _in_tour_look(): _wear(_own_look)

## The right clothes on the right rider. `show`: with a flash and a cloud of glitter.
func follow(bike: Node3D, on: bool, dt: float, show := true) -> void:
	var visual: Node3D = bike.get_child(0)
	if not is_instance_valid(rider) or visual != rider: # Another stadium, another set of bikes.
		prepare(visual)
		if on: _switch(true)
		return
	if on != worn and clock > FLASH_S:
		if not show:
			_switch(on)
			return
		clock = 0.0
		sparks.restart()
		sparks.emitting = true
	if clock > FLASH_S:
		flash.hide()
	else:
		clock += dt
		if clock >= SWITCH_AT and on != worn: _switch(on)
		var t := clock / FLASH_S
		flash.visible = bike.visible and t < 1.0
		flash.scale = Vector3.ONE * lerpf(0.45, 1.15, sqrt(minf(t, 1.0)))
		flash.transparency = clampf(1.0 - 1.1 * smoothstep(0.0, SWITCH_AT / FLASH_S, t) * (1.0 - smoothstep(0.25, 1.0, t)), 0.0, 1.0)
	sparks.visible = bike.visible
	global_transform = bike.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(0, 1.05, -0.1))

## Straight back into your own clothes, without a show.
func undress() -> void:
	clock = INF
	if sparks != null: sparks.emitting = false
	if flash != null: flash.hide()
	if worn and is_instance_valid(rider): _switch(false)
	worn = false
