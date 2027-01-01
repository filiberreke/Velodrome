extends "res://venues/gent/gent_build.gd"
## Construction helpers for Berlin. Everything with the same finish goes into one mesh,
## so the whole hall costs a few dozen draw calls instead of thousands.
const Batch := preload("res://venues/roubaix/tour/tour_kit.gd").Batch
const Crowd := preload("res://crowd_kit.gd")
const LETTERS := preload("res://assets/fonts/Saira-BlackItalic.ttf")
const RAIL := -3.0 ## Offset of the glass rail; the safety strip beside the track is 3 m wide.

var _batches := {}

func batch(finish := "plain") -> Batch:
	if not _batches.has(finish): _batches[finish] = Batch.new()
	return _batches[finish]

## Turns the batches filled so far into nodes.
func commit(label: String, parent: Node3D = self, view := 0.0) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	for finish: String in _batches:
		var data: Batch = _batches[finish]
		if data.vertices.is_empty(): continue
		var node := MeshInstance3D.new()
		node.name = label + finish.capitalize().replace(" ", "")
		node.mesh = data.mesh()
		node.material_override = _finish(finish)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = view
		parent.add_child(node)
		nodes.append(node)
	_batches.clear()
	return nodes

func _finish(key: String) -> Material:
	if materials.has(key): return materials[key]
	var result := StandardMaterial3D.new()
	result.vertex_color_use_as_albedo = true
	result.vertex_color_is_srgb = true
	result.roughness = 0.88
	match key:
		"steel":
			result.metallic = 0.45
			result.roughness = 0.42
		"polished": # The floor of the hall mirrors the lamps a little.
			result.roughness = 0.34
			result.metallic_specular = 0.6
		"lamps":
			result.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"glass":
			result.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			result.roughness = 0.05
			result.metallic_specular = 0.8
			result.cull_mode = BaseMaterial3D.CULL_DISABLED
	materials[key] = result
	return result

## A point beside the track at a height of its own, not that of the banking.
func edge(s: float, offset: float, y := 0.0) -> Vector3:
	var p: Vector3 = track.at(s, offset)
	p.y = y
	return p

## Flat strip along the track between two offsets.
func strip(out: Batch, from: float, to: float, inner: float, outer: float, y: float, color: Color, step := 0.7) -> void:
	var count := maxi(1, ceili((to - from) / step))
	for i in count:
		var a := lerpf(from, to, float(i) / count)
		var b := lerpf(from, to, float(i + 1) / count)
		out.quad(edge(a, inner, y), edge(b, inner, y), edge(b, outer, y), edge(a, outer, y), Vector3.UP, color)

## Upright wall along the track at one offset; `side` 1 faces outwards, -1 the infield.
func wall(out: Batch, from: float, to: float, offset: float, low: float, high: float, side: float, color: Color, step := 0.7) -> void:
	var count := maxi(1, ceili((to - from) / step))
	for i in count:
		var a := lerpf(from, to, float(i) / count)
		var b := lerpf(from, to, float(i + 1) / count)
		out.quad(edge(a, offset, low), edge(b, offset, low), edge(b, offset, high), edge(a, offset, high), track.outward((a + b) * 0.5) * side, color)

## Flat picture. The front faces +z of `pose`; the back stays open.
func picture(label: String, texture: Texture2D, pose: Transform3D, size: Vector2, glow := 0.0, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	node.name = label
	node.mesh = quad
	node.transform = pose
	node.material_override = _print(texture, glow)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func _print(texture: Texture2D, glow: float) -> StandardMaterial3D:
	var key := "%s %.2f" % [texture.resource_path, glow]
	if materials.has(key): return materials[key]
	var result := StandardMaterial3D.new()
	result.albedo_texture = texture
	result.roughness = 0.9
	result.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if glow > 0.0: # Screens and cloth that lets light through.
		result.emission_enabled = true
		result.emission_texture = texture
		result.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		result.emission = Color.WHITE
		result.emission_energy_multiplier = glow
	materials[key] = result
	return result

## Lettering in the language of the city: never translated.
func lettering(text: String, pose: Transform3D, height: float, colour: Color, parent: Node3D = self) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = LETTERS
	label.font_size = 96
	label.pixel_size = height / 70.0 # Height of a capital at this size.
	label.outline_size = 0
	label.modulate = colour
	label.double_sided = false
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.transform = pose
	parent.add_child(label)
	return label

static func facing(direction: Vector3) -> Basis:
	return Basis(Vector3.UP.cross(direction).normalized(), Vector3.UP, direction)
