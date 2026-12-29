extends Node3D
## Trackside coach with lap board (source: assets/source_blender/build_coach_model.py).
## Purely visual: she reads times that the race or training already measured.
const MODEL := preload("res://assets/coach/coach_lapboard.glb")
const FONT_PATH := "res://assets/fonts/Saira-BlackItalic.ttf"
## She stands at the riders' boxes, on the straight opposite the finish: in the staff passage
## between two boxes, just past the middle where the pursuit opponent's start gate stands.
const PAST_MIDDLE_M := 9.55
## On the safety strip between the box fence and the inner riding edge (0).
const OFFSET_M := -1.0
## Turned from the track towards the oncoming rider.
const FACE_RIDER := deg_to_rad(60.0)
## Front of LapBoard_Screen in the model, in metres.
const SCREEN_CENTER := Vector3(-0.31, 0.80, 0.59)
const SCREEN_SIZE := Vector2(0.46, 0.26)
const TEXT_SIZE := 150
const CHEERS := ["COACH_CHEER_ALLEZ", "COACH_CHEER_COME_ON", "COACH_CHEER_STRONG", "COACH_CHEER_KEEP_GOING", "COACH_CHEER_LOOKING_GOOD"]
var main_label: Label3D
var small_label: Label3D
# Lap clock for training sessions; races pass their own official lap times.
var lap_length := 250.0
var next_line := INF
var laps := 0
var last_crossing_s := 0.0
var last_lap_s := -1.0
var _seen_distance := 0.0
var _seen_seconds := 0.0

func _init() -> void:
	name = "Coach"
	set_meta("role", "coach")
	# She stands still: never glide between two places after a restart.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func _ready() -> void:
	add_child(MODEL.instantiate())
	main_label = _label(0.036, TEXT_SIZE, Color.WHITE)
	small_label = _label(-0.088, 56, Color("ffd23c"))

func _label(height: float, size: int, colour: Color) -> Label3D:
	var label := Label3D.new()
	label.font = load(FONT_PATH)
	label.font_size = size
	label.outline_size = 0
	label.pixel_size = 0.00135
	label.modulate = colour
	label.double_sided = false
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.position = SCREEN_CENTER + Vector3(0, height, 0.003)
	add_child(label)
	return label

static func spot(game: Node3D) -> float:
	return game.OPPOSITE_STRAIGHT_GATE_M + PAST_MIDDLE_M

func place(game: Node3D) -> void:
	var at := spot(game)
	var forward: Vector3 = game._direction(at, 0.0)
	forward.y = 0.0
	forward = forward.normalized()
	var outward: Vector3 = game._at(at, 1.0) - game._at(at, 0.0)
	outward.y = 0.0
	outward = outward.normalized()
	var facing := outward * cos(FACE_RIDER) - forward * sin(FACE_RIDER)
	var ground: Vector3 = game._at(at, OFFSET_M)
	ground.y = 0.0
	transform = Transform3D(Basis(Vector3.UP.cross(facing), Vector3.UP, facing), ground)

static func lap_text(seconds: float) -> String:
	if seconds < 99.95: return "%.1f" % seconds
	return clock_text(seconds)

static func clock_text(seconds: float) -> String:
	var tenths := roundi(seconds * 10.0)
	return "%d:%02d.%d" % [tenths / 600, (tenths / 10) % 60, tenths % 10]

func _write(main: String, small: String) -> void:
	if main_label.text != main:
		main_label.text = main
		# Shrink long words and minute-long laps to the board width.
		var width: float = main_label.font.get_string_size(main, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x * main_label.pixel_size
		main_label.font_size = floori(TEXT_SIZE * minf(1.0, (SCREEN_SIZE.x - 0.04) / maxf(width, 0.01)))
	if small_label.text != small: small_label.text = small

func clear_board() -> void:
	_write("", "")

func show_race_lap(lap_s: float, total_s: float) -> void:
	_write(lap_text(lap_s), clock_text(total_s))

# --- training: own lap clock, plus encouragement ---
func begin_training(line: float, lap: float) -> void:
	lap_length = lap
	next_line = line + lap
	laps = 0
	last_crossing_s = 0.0
	last_lap_s = -1.0
	_seen_distance = line
	_seen_seconds = 0.0
	_write(cheer(0), "")

static func cheer(index: int) -> String:
	return String(TranslationServer.translate(CHEERS[index % CHEERS.size()]))

func observe_training(distance: float, seconds: float) -> void:
	while distance >= next_line and distance > _seen_distance:
		var crossing := lerpf(_seen_seconds, seconds, clampf((next_line - _seen_distance) / (distance - _seen_distance), 0.0, 1.0))
		last_lap_s = crossing - last_crossing_s
		last_crossing_s = crossing
		laps += 1
		next_line += lap_length
		_write(lap_text(last_lap_s), cheer(laps))
	_seen_distance = distance
	_seen_seconds = seconds
