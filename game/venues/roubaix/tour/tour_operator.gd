extends Node3D
## The cameraman on the first motorbike. Ahead of the race he films backwards, with the camera
## under his arm; when the motorbike drops back beside you he brings it to his shoulder and
## keeps you in the picture. Only head, arms and camera move: his back stays straight.
## Parts from build_convoy.py, operator(). Axes of the motorbike: +z ahead, -x its right side.
const PARTS := preload("res://assets/roubaix_tour/tv_operator.glb")
const NECK := Vector3(0, 1.565, -0.84)
const SHOULDER := Vector3(0.165, 1.395, -0.83)
const BONE := 0.27
const LOW := Vector3(-0.30, 1.17, -0.88) ## Camera under the arm ...
const SIDE_ONLY := Vector2(deg_to_rad(-158.0), deg_to_rad(-52.0)) ## ... and how far it swings when on the shoulder.
var raised := 0.0 ## 0 under the arm, 1 on the shoulder.
var swing := -PI ## Where the lens looks: 0 ahead, -PI / 2 to the right.
var tilt := 0.0
var head: Node3D
var camera: Node3D
var arms: Array[Dictionary] = []

func _ready() -> void:
	name = "Operator"
	var parts := PARTS.instantiate()
	add_child(parts)
	head = parts.get_node("Head")
	camera = parts.get_node("Camera")
	for side in [-1.0, 1.0]:
		var arm := {"side": side}
		for part in ["Upper", "Fore", "Hand"]:
			var node := parts.get_node(part) as Node3D
			if side > 0.0:
				node = node.duplicate()
				node.name = part + "Left"
				parts.add_child(node)
			arm[part] = node
		arms.append(arm)
	pose()

## `target`: what to film, in the world; only counts while he is beside it.
func follow(dt: float, beside: bool, target: Vector3) -> void:
	raised = move_toward(raised, 1.0 if beside else 0.0, dt * 0.9)
	var to := to_local(target) - Vector3(-0.35, 1.6, -0.83)
	var aim := clampf(atan2(to.x, to.z), SIDE_ONLY.x, SIDE_ONLY.y) if to.x < 0.0 else SIDE_ONLY.y
	var blend := smoothstep(0.15, 1.0, raised)
	swing = lerpf(swing, lerpf(-PI, aim, blend), 1.0 - exp(-dt * 7.0))
	tilt = lerpf(tilt, clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -0.3, 0.45) * blend, 1.0 - exp(-dt * 7.0))
	pose()

func pose() -> void:
	var up := smoothstep(0.0, 1.0, raised)
	# The finder sits before his right eye: neck, then a hand's breadth along the lens.
	var look := Basis(Vector3.UP, swing) * Basis(Vector3.RIGHT, tilt)
	var eye := NECK + Vector3(-0.03, 0.122, 0.0) + look.z * 0.425
	var at := LOW.lerp(eye, up)
	at.x -= sin(up * PI) * 0.12 # Around his elbow, not through it.
	camera.transform = Transform3D(look, at)
	head.transform = Transform3D(Basis(Vector3.UP, lerpf(deg_to_rad(-38.0), clampf(swing, deg_to_rad(-88.0), 0.0), up)) * Basis(Vector3.RIGHT, lerpf(deg_to_rad(9.0), tilt * 0.6, up)), NECK)
	for arm in arms:
		var right: bool = arm.side < 0.0
		var low := Vector3(-0.02, 0.0, -0.262) if right else Vector3(-0.28, -0.05, -0.27) # Rear grip; the weight before him.
		var high := Vector3(0.0, -0.095, 0.17) if right else Vector3(0.0, -0.10, -0.13)
		var hand: Vector3 = camera.transform * low.lerp(high, up)
		_reach(arm, SHOULDER * Vector3(arm.side, 1, 1), hand, Vector3(arm.side * 0.8, lerpf(-0.35, -1.0, up), -0.2 if right else 0.25))

## Two bones and an elbow that points along `pole`.
func _reach(arm: Dictionary, from: Vector3, hand: Vector3, pole: Vector3) -> void:
	var span := hand - from
	var far := minf(span.length(), BONE * 1.985)
	var along := span.normalized()
	hand = from + along * far
	var out := (pole - along * pole.dot(along)).normalized()
	var elbow := from + along * far * 0.5 + out * sqrt(maxf(0.0, BONE * BONE - far * far * 0.25))
	(arm.Upper as Node3D).transform = _bone(from, elbow)
	(arm.Fore as Node3D).transform = _bone(elbow, hand)
	(arm.Hand as Node3D).transform = Transform3D(Basis.IDENTITY, hand)

func _bone(a: Vector3, b: Vector3) -> Transform3D:
	var z := (b - a).normalized()
	var x := (Vector3.UP if absf(z.y) < 0.9 else Vector3.RIGHT).cross(z).normalized()
	return Transform3D(Basis(x, z.cross(x), z), a)
