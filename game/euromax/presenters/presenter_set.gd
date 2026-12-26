extends Node
## Virtuele EuroMax-studio: enkel de presentatoren zijn 3D, de cabine is een vooraf gebakken afbeelding per camerastand.
## De reporter (spreker REPORTER) staat op dezelfde manier voor de vooraf gebakken mixed-zonetent.
## De set heeft een eigen wereld. De piste wordt dus niet mee getekend zolang dit beeld op antenne is.
##   direct(zin, seconden, spreker)   regisseert totaalshot en close-up en laat de spreker de zin zeggen
##   advance(delta)                   beweegt en tekent een beeld (op het ritme van de uitzending)
##   texture()                        het beeld voor een TextureRect
const Presenter := preload("res://euromax/presenters/presenter.gd")
const FOLDER := "res://euromax/presenters/"
const NAMES := ["links", "rechts", "reporter"]
const REPORTER := 2
## Stoelen in de cabine; gelijk aan build_commentary_box.py en bake_set.py.
## De reporter staat ver opzij, zodat cabine en tent elkaar nooit zien.
const SEATS := [Vector3(-0.90, 0.0, 0.0), Vector3(0.90, 0.0, 0.0), Vector3(9.78, 0.0, 0.0)]
## Camerastanden: positie, kijkpunt, verticale hoek. Gelijk aan SHOTS in bake_set.py en CAMERA in bake_mixed_zone.py; na een wijziging opnieuw bakken.
const SHOTS := {
	"links": [Vector3(-1.45, 1.62, 2.60), Vector3(-0.63, 1.70, 0.0), 26.0],
	"rechts": [Vector3(1.45, 1.62, 2.60), Vector3(0.63, 1.70, 0.0), 26.0],
	"duo": [Vector3(0.0, 1.90, 3.10), Vector3(0.0, 1.62, -0.10), 30.6],
	"reporter": [Vector3(10.0, 1.34, 2.55), Vector3(10.0, 1.22, 0.0), 30.0],
}
const WIDE_SECONDS := 1.5
## Tekent de achtergrond op schermpositie; ook voor de onzichtbare hulpblokken van bureau en schermen.
const PLATE_SHADER := """
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform sampler2D plate : source_color, filter_linear;
void fragment() { ALBEDO = texture(plate, SCREEN_UV).rgb; }
"""

var viewport: SubViewport
var plates := {}
var camera: Camera3D
var plate: ShaderMaterial
var actors: Array = []
var lamps: Array[Node3D] = []
var props: Node3D
var shot := ""
var cuts: Array = []         # [tijd, camerastand]
var time := 0.0
var running := false

func _init() -> void:
	name = "EuroMaxPresenterSet"

static func files() -> Array[String]:
	var list: Array[String] = []
	for label: String in NAMES: list.append(FOLDER + "presenter_%s.glb" % label)
	for label: String in SHOTS: list.append(FOLDER + "set_%s.png" % label)
	return list

## Laadt modellen en achtergronden alvast op een aparte thread, zodat de eerste studiozin niet hapert.
static func request() -> void:
	for path in files():
		if not ResourceLoader.has_cached(path): ResourceLoader.load_threaded_request(path)

static func _fetch(path: String) -> Resource:
	if ResourceLoader.load_threaded_get_status(path) in [ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_LOADED]:
		return ResourceLoader.load_threaded_get(path)
	return load(path)

## Bouwt de set; `size` in pixels.
func build(size: Vector2i, msaa: Viewport.MSAA) -> void:
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = size
	viewport.msaa_3d = msaa
	viewport.positional_shadow_atlas_size = 2048
	# Elke schaduw krijgt een kwart van de atlas: rustige randen.
	for quadrant in range(4): viewport.set_positional_shadow_atlas_quadrant_subdiv(quadrant, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("b7c4dc")
	environment.ambient_light_energy = 0.38
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	camera = Camera3D.new()
	camera.near = 0.3
	camera.far = 12.0
	viewport.add_child(camera)
	camera.make_current()
	var shader := Shader.new()
	shader.code = PLATE_SHADER
	plate = ShaderMaterial.new()
	plate.shader = shader
	var back := QuadMesh.new()
	back.size = Vector2(30, 20)
	_block(back, Transform3D(Basis.IDENTITY, Vector3(0, 0, -10)), camera)
	_props()
	for i in range(NAMES.size()):
		var actor := Presenter.new()
		viewport.add_child(actor)
		actor.position = SEATS[i]
		var model: Node3D = (_fetch(FOLDER + "presenter_%s.glb" % NAMES[i]) as PackedScene).instantiate()
		actor.setup(model, 3 + i)
		actors.append(actor)
		lamps.append(_lights(SEATS[i] + Vector3(0.0, 1.70, 0.0)))
	for label: String in SHOTS: plates[label] = _fetch(FOLDER + "set_%s.png" % label)
	cut_to("duo")

func _lights(seat: Vector3) -> Node3D:
	var rig := Node3D.new()
	viewport.add_child(rig)
	# Hoofdlicht links van de camera met schaduw, zacht invullicht en een randlicht van achteren.
	_spot(rig, seat + Vector3(-1.15, 1.05, 2.3), seat, 0.90, Color("fff1e0"), true)
	_spot(rig, seat + Vector3(1.7, 0.25, 1.9), seat, 0.26, Color("d3e2ff"), false)
	_spot(rig, seat + Vector3(1.0, 1.1, -1.15), seat, 0.45, Color("cfe0ff"), false)
	return rig

func _spot(rig: Node3D, from: Vector3, target: Vector3, energy: float, tint: Color, shadow: bool) -> void:
	var light := SpotLight3D.new()
	rig.add_child(light)
	light.position = from
	light.look_at(target)
	light.light_energy = energy
	light.light_color = tint
	light.spot_range = 6.0
	light.spot_attenuation = 0.5
	# De bundel blijft bij één presentator, anders krijgt de andere dubbel licht.
	light.spot_angle = 17.0
	light.spot_angle_attenuation = 0.35
	light.shadow_enabled = shadow
	light.shadow_bias = 0.02
	light.shadow_normal_bias = 1.6
	light.shadow_blur = 2.4

func _block(mesh: Mesh, pose: Transform3D, parent: Node3D) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = plate
	node.transform = pose
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)

## Hulpvormen op de plaats van bureau, schermen en flessen: ze tonen de achtergrond en dekken de presentatoren juist af.
func _props() -> void:
	props = Node3D.new()
	viewport.add_child(props)
	var desk := BoxMesh.new()
	desk.size = Vector3(5.12, 0.90, 1.18)
	_block(desk, Transform3D(Basis.IDENTITY, Vector3(0, 0.5925, 0.70)), props)
	for x in [-1.13, 1.13]:
		var screen := BoxMesh.new()
		screen.size = Vector3(0.90, 0.38, 0.095)
		_block(screen, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(12.0)), Vector3(x, 1.23, 0.95)), props)
		var bottle := CylinderMesh.new()
		bottle.top_radius = 0.030
		bottle.bottom_radius = 0.045
		bottle.height = 0.29
		_block(bottle, Transform3D(Basis.IDENTITY, Vector3(x - 0.58, 1.195, 0.72)), props)
		var cup := CylinderMesh.new()
		cup.top_radius = 0.043
		cup.bottom_radius = 0.043
		cup.height = 0.11
		_block(cup, Transform3D(Basis.IDENTITY, Vector3(x + 0.65, 1.105, 0.65)), props)

func texture() -> ViewportTexture:
	return viewport.get_texture()

func resize(size: Vector2i) -> void:
	if viewport.size != size: viewport.size = size

func cut_to(label: String) -> void:
	if shot == label: return
	shot = label
	var view: Array = SHOTS[label]
	camera.position = view[0]
	camera.look_at(view[1])
	camera.fov = view[2]
	plate.set_shader_parameter("plate", plates[label])
	props.visible = label == "duo"
	for i in range(actors.size()):
		actors[i].visible = label == "duo" or label == NAMES[i]
		lamps[i].visible = actors[i].visible
		actors[i].look_at_point = actors[i].transform.affine_inverse() * camera.position

## Regie van een zin: kort totaalshot, dan de spreker in close-up; bij een lange zin nog eens terug naar het totaal.
func direct(line: String, seconds: float, speaker := 0, wide_first := true) -> void:
	time = 0.0
	running = true
	var close: String = NAMES[speaker]
	# De stand-up is één vast beeld; het totaalshot bestaat enkel in de cabine.
	var wide := wide_first and speaker != REPORTER
	cuts = [[0.0, "duo"], [WIDE_SECONDS, close]] if wide and seconds > WIDE_SECONDS + 1.0 else [[0.0, close]]
	if wide and seconds > 9.0:
		cuts.append([seconds * 0.62, "duo"])
		cuts.append([seconds * 0.62 + 2.0, close])
	for i in range(actors.size()):
		if i == speaker: actors[i].speak(line, seconds)
		else: actors[i].be_quiet()
	advance(0.0)

func silence() -> void:
	for actor in actors: actor.be_quiet()

func stop() -> void:
	running = false
	silence()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func advance(delta: float) -> void:
	if not running: return
	time += delta
	var current: String = shot
	for cut: Array in cuts:
		if time >= float(cut[0]): current = cut[1]
	cut_to(current)
	for i in range(actors.size()):
		# De stille presentator kijkt in het totaalshot naar zijn collega.
		if shot == "duo" and not actors[i].speaking:
			var other: Vector3 = SEATS[1 - i] + Vector3(0, 1.72, 1.2)
			actors[i].look_at_point = actors[i].transform.affine_inverse() * other
		if actors[i].visible or actors[i].speaking: actors[i].advance(delta)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
