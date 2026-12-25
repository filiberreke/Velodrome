extends Node3D
## The level crossing between the forest of Arenberg and Roubaix. Sometimes the lights turn
## red just before the race arrives: everybody stops, the train passes, and on you go.
## The time you stand still does not count.
const Kit := preload("res://venues/roubaix/tour/tour_kit.gd")
const FOLDER := "res://assets/roubaix_tour/"
enum {OPEN, WARNING, CLOSING, SHUT, OPENING}
const SEEN_FROM := 112.0 ## Metres before the rails: the lights start to flash.
const ARM_AT := 4.3 ## Barrier to the middle of the rails.
const STOP_AT := 6.0 ## Where the first rider waits.
const BRAKES := 2.4
const TRAIN_MPS := 34.0
const COACHES := 8
const COACH_M := 18.8
const COLOURS := [Color("d8dcdc"), Color("d62828")]
var chance := -1.0 ## Below zero: always the first time, then every other ride. For tests: 0 or 1.
var state := OPEN
var clock := 0.0
var shut := 0.0 ## 0 = barriers up, 1 = down.
var middle := 0.0 ## Progress on the long loop where the rails cross.
var asked := false
var left_m := 0.0 ## Length of the line on the side the train comes from ...
var right_m := 0.0 ## ... and on the side where it disappears.
var train_at := 0.0
var rolling := false
var arms: Array[Node3D] = []
var lamps: Array[MeshInstance3D] = []
var train: Node3D

## `pose`: middle of the road at the rails, z along the road, x to the left.
func build(kit: Kit, pose: Transform3D, half: float, from_left: float, to_right: float) -> void:
	name = "LevelCrossing"
	transform = pose
	left_m = from_left
	right_m = to_right
	var white: Color = COLOURS[0]
	var red: Color = COLOURS[1]
	for end: float in [-1.0, 1.0]: # Before and after the rails.
		for side: float in [-1.0, 1.0]:
			var foot := Vector3(side * (half + 0.95), 0, end * ARM_AT)
			var out := Kit.Batch.new()
			out.block(Transform3D(Basis.IDENTITY, foot), Vector3(0.42, 1.05, 0.42), Color("e9e6da"))
			# Mast with the cross of Saint Andrew, a round red lamp and the number of the crossing.
			var mast := foot + Vector3(side * 0.75, 0, end * 0.7)
			out.bar(mast, mast + Vector3.UP * 3.3, 0.10, Color("aeb4b4"))
			for tilt: float in [-1.0, 1.0]:
				var arm := Vector3(0.62, 0.30 * tilt, 0)
				var centre := mast + Vector3(0, 3.0, end * 0.08)
				for item in [[1.0, 0.20, red, 0.0], [0.92, 0.12, white, 0.015]]:
					var across := Vector3(-arm.y, arm.x, 0).normalized() * float(item[1]) * 0.5
					var lift := Vector3(0, 0, end * (0.02 + float(item[3])))
					out.quad(centre - arm * item[0] - across + lift, centre + arm * item[0] - across + lift, centre + arm * item[0] + across + lift, centre - arm * item[0] + across + lift, Vector3(0, 0, end), item[2])
			out.block(Transform3D(Basis.IDENTITY, mast + Vector3(0, 1.75, end * 0.06)), Vector3(0.62, 0.72, 0.08), Color("1a1c1e"))
			_add(out.mesh(), kit.paint("plain"), "Mast")
			var lamp := MeshInstance3D.new()
			var disc := CylinderMesh.new()
			disc.top_radius = 0.17
			disc.bottom_radius = 0.17
			disc.height = 0.05
			disc.radial_segments = 16
			disc.rings = 0
			lamp.mesh = disc
			lamp.rotation.x = PI * 0.5
			lamp.position = mast + Vector3(0, 2.11, end * 0.12)
			var glow := StandardMaterial3D.new()
			glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			glow.albedo_color = Color("3a0d0d")
			lamp.material_override = glow
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lamp.visibility_range_end = 260.0
			add_child(lamp)
			lamps.append(lamp)
			# The arm itself, red and white, turning on its post.
			var hinge := Node3D.new()
			hinge.position = foot + Vector3(0, 0.98, 0)
			add_child(hinge)
			arms.append(hinge)
			out = Kit.Batch.new()
			var length := half + 0.85
			for i in 7:
				out.block(Transform3D(Basis.IDENTITY, Vector3(-side * (i + 0.5) * length / 7.0, 0, 0)), Vector3(length / 7.0, 0.13, 0.07), red if i % 2 == 0 else Color("f6f6f2"))
			for i in 9: out.bar(Vector3(-side * (0.4 + i * (length - 0.6) / 8.0), 0, 0), Vector3(-side * (0.4 + i * (length - 0.6) / 8.0), -0.62, 0), 0.025, Color("f6f6f2"))
			out.block(Transform3D(Basis.IDENTITY, Vector3(side * 0.45, -0.08, 0)), Vector3(0.5, 0.3, 0.22), Color("4a4e50"))
			var bar := MeshInstance3D.new()
			bar.name = "Arm"
			bar.mesh = out.mesh()
			bar.material_override = kit.paint("plain")
			bar.visibility_range_end = 260.0
			hinge.add_child(bar)
	_build_train(kit)
	_show()

func _add(mesh: Mesh, paint: Material, label: String) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 260.0
	add_child(node)

func _build_train(kit: Kit) -> void:
	train = Node3D.new()
	train.name = "Train"
	add_child(train)
	# It rides from the left (+x) to the right; the noses point outwards.
	var at := 0.0
	for i in COACHES + 2:
		var end := i == 0 or i == COACHES + 1
		var car := (load(FOLDER + ("train_power.glb" if end else "train_coach.glb")) as PackedScene).instantiate() as Node3D
		car.position = Vector3(at, 0, 0)
		car.rotation.y = PI * 0.5 if i == COACHES + 1 else -PI * 0.5
		if i == 0: at += 11.2 + COACH_M * 0.5
		elif i < COACHES: at += COACH_M
		else: at += 11.2 + COACH_M * 0.5
		kit.dress_model(car, 420.0)
		train.add_child(car)
		if end:
			for side: float in [-1.0, 1.0]:
				var label := Label3D.new()
				label.text = "VÉLODROME"
				label.font = load("res://assets/fonts/Saira-BlackItalic.ttf")
				label.font_size = 96
				label.pixel_size = 0.0065
				label.outline_size = 0
				label.modulate = Color("e4611c")
				label.double_sided = false
				label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
				label.position = Vector3(side * 1.49, 2.02, 3.1)
				label.rotation.y = side * PI * 0.5
				label.visibility_range_end = 90.0
				car.add_child(label)
	train.hide()

func length() -> float: return COACHES * COACH_M + 44.0

func reset() -> void:
	state = OPEN
	asked = false
	clock = 0.0
	shut = 0.0
	rolling = false
	if train != null: train.hide()
	_show()

## Nobody may pass now.
func holds() -> bool: return state in [WARNING, CLOSING, SHUT] or (state == OPENING and shut > 0.35)

## Fastest speed at which you can still stop in time.
func safe_speed(progress: float, extra := 0.0) -> float:
	if not holds() or progress > middle - STOP_AT + 1.0: return INF
	return sqrt(maxf(0.0, middle - STOP_AT - extra - progress - 0.02) * 2.0 * BRAKES)

func waiting(progress: float, speed: float) -> bool: return holds() and speed < 0.4 and progress > middle - 30.0 and progress < middle

func stop_line() -> float: return middle - STOP_AT

func advance(dt: float, ride: Node) -> void:
	clock += dt
	var ends: Vector2 = ride.convoy.bunch(ride.progress)
	match state:
		OPEN:
			if asked or ends.y < middle - SEEN_FROM or ends.y > middle - 60.0: return
			asked = true
			var trains: int = int(ride.records.data.get("trains", 0))
			if chance >= 0.0 and randf() >= chance or chance < 0.0 and trains > 0 and randf() < 0.5: return
			ride.records.data["trains"] = trains + 1
			_go(WARNING)
			ride.sound.crossing(true)
			ride.commentary.say("CROSSING", {}, true)
			ride.hud.message(tr("TOUR_CROSSING"), 4.0)
		WARNING:
			# The car and the first camera slip through, everybody else brakes.
			var clear := true
			for mover in [ride.convoy.car, ride.convoy.lead]:
				if not mover.away and mover.node.visible and mover.progress < middle + 7.0 and mover.progress > middle - 60.0: clear = false
			if clock > 2.5 and (clear or clock > 12.0): _go(CLOSING)
		CLOSING:
			shut = minf(1.0, shut + dt / 3.6)
			if shut >= 1.0: _go(SHUT)
		SHUT:
			if rolling and train_at < 25.0: ride.commentary.say("TRAIN")
			if rolling and train_at + length() < -14.0:
				_go(OPENING)
				ride.sound.crossing(false)
				ride.commentary.say("REOPEN", {}, true)
		OPENING:
			shut = maxf(0.0, shut - dt / 2.6)
			if shut <= 0.0: _go(OPEN)
	# It leaves the forest while you are braking: ten seconds later it is here.
	if not rolling and (state == SHUT or state == CLOSING and shut > 0.35) and (ride.progress > stop_line() - 45.0 or clock > 30.0):
		rolling = true
		train_at = left_m
		train.show()
		ride.sound.train(left_m / TRAIN_MPS)
	if rolling:
		train_at -= TRAIN_MPS * dt
		if train_at + length() < -right_m:
			rolling = false
			train.hide()
	if waiting(ride.progress, ride.speed): ride.hud.hint(tr("TOUR_WAITING"))
	_show()

func _go(next: int) -> void:
	state = next
	clock = 0.0

func _show() -> void:
	for i in arms.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		arms[i].rotation.z = -side * lerpf(deg_to_rad(84.0), 0.0, smoothstep(0.0, 1.0, shut))
	var flash := holds()
	for i in lamps.size():
		var on := flash and fposmod(clock * 1.3 + (i % 2) * 0.5, 1.0) < 0.5
		(lamps[i].material_override as StandardMaterial3D).albedo_color = Color("ff2a1c") if on else Color("3a0d0d")
	if train != null: train.position.x = train_at
