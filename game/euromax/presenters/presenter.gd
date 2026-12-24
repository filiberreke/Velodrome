extends Node3D
## Cartoonpresentator van EuroMax voor de studioshots. Zelfde figuur als in de cabine, maar met een los hoofd dat
## knippert, kijkt en de ondertitel meespreekt. Zonder audio volgt de mond de letters van de zin.
##   speak(zin, seconden)   laat de mond de zin volgen
##   advance(delta)         werkt alles bij, één keer per getekend beeld

var pivot: Node3D
var neck := Vector3.ZERO
var parts: Array[MeshInstance3D] = []
var weights := {"open": 0.0, "round": 0.0, "blink": 0.0, "brow": 0.0, "look_l": 0.0, "look_r": 0.0}
## Waar de presentator naar kijkt, in modelruimte (normaal de camera).
var look_at_point := Vector3(0.0, 1.7, 4.0)
var clock := 0.0
var speaking := false
var speech: Array = []       # [tijd, open, rond]
var speech_time := 0.0
var speech_length := 0.0
var next_blink := 1.2
var blink_time := -1.0
var glance := 0.0
var next_glance := 0.6
var head_angles := Vector3.ZERO
var head_target := Vector3.ZERO
var next_turn := 0.0
var nod := 0.0
var random := RandomNumberGenerator.new()

func setup(model: Node3D, seed_value: int) -> void:
	add_child(model)
	random.seed = seed_value
	clock = random.randf() * 10.0
	pivot = model.find_child("HeadPivot", true, false)
	neck = pivot.position
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.8
	for node in model.find_children("*", "MeshInstance3D", true, false):
		node.material_override = material
		if node.mesh.get_blend_shape_count() > 0: parts.append(node)
	advance(0.0)

# ---------- spraak ----------
## Laat de mond de zin volgen, verdeeld over `seconds`.
func speak(line: String, seconds: float) -> void:
	speech = timeline(line, maxf(seconds, 0.5))
	speech_time = 0.0
	speech_length = maxf(seconds, 0.5)
	speaking = true
	next_turn = 0.0

func be_quiet() -> void:
	speaking = false
	speech = []

## Zet letters om in mondstanden: klinkers openen, o en u tuiten, m/b/p sluiten, leestekens geven een pauze.
static func timeline(line: String, seconds: float) -> Array:
	var steps: Array = []
	var total := 0.0
	var text := line.to_lower()
	var i := 0
	while i < text.length():
		var letter := text[i]
		var pose: Array = []      # [duur, open, rond]
		match letter:
			"a", "à", "á", "ä": pose = [1.35, 0.95, 0.0]
			"e", "é", "è", "ë", "ê": pose = [1.05, 0.55, 0.0]
			"i", "y", "ï", "í": pose = [1.0, 0.34, 0.0]
			"o", "ö", "ó": pose = [1.25, 0.62, 0.75]
			"u", "ü": pose = [1.1, 0.34, 1.0]
			"m", "b", "p": pose = [0.85, 0.0, 0.10]
			"f", "v", "w": pose = [0.75, 0.13, 0.15]
			"l", "n", "t", "d", "s", "z", "r": pose = [0.6, 0.24, 0.0]
			"k", "g", "h", "j", "c", "x", "q": pose = [0.6, 0.32, 0.0]
			" ": pose = [0.45, 0.14, 0.0]
			",", ";", ":", "-": pose = [2.6, 0.04, 0.0]
			".", "!", "?": pose = [4.2, 0.0, 0.0]
			"0", "1", "2", "3", "4", "5", "6", "7", "8", "9": pose = [2.2, 0.55, 0.2]
		if not pose.is_empty():
			# Dubbele klinkers vloeien in elkaar over.
			if not steps.is_empty() and i > 0 and text[i - 1] == letter: pose[0] = float(pose[0]) * 0.5
			steps.append([total, pose[1], pose[2]])
			total += float(pose[0])
		i += 1
	if total <= 0.0: return []
	var scale_time := seconds * 0.96 / total
	for step: Array in steps: step[0] = float(step[0]) * scale_time
	steps.append([seconds * 0.96, 0.0, 0.0])
	return steps

func _mouth_pose() -> Vector2:
	if not speaking or speech.is_empty(): return Vector2.ZERO
	if speech_time >= speech_length: return Vector2.ZERO
	var low := 0
	var high := speech.size() - 1
	while low < high:
		var middle := (low + high + 1) / 2
		if float(speech[middle][0]) <= speech_time: low = middle
		else: high = middle - 1
	return Vector2(speech[low][1], speech[low][2])

# ---------- beweging ----------
func advance(delta: float) -> void:
	clock += delta
	if speaking: speech_time += delta
	var talking := speaking and speech_time < speech_length
	var pose := _mouth_pose()
	var ease_mouth := 1.0 - exp(-delta * 20.0) if delta > 0.0 else 1.0
	weights["open"] = lerpf(weights["open"], pose.x, ease_mouth)
	weights["round"] = lerpf(weights["round"], pose.y, ease_mouth)
	var brow := maxf(sin(clock * 1.7) * sin(clock * 0.61 + 1.0), 0.0) * 0.8 if talking else 0.0
	weights["brow"] = lerpf(weights["brow"], brow, 1.0 - exp(-delta * 7.0))
	_blink(delta)
	_look(delta, talking)
	for part in parts:
		for shape: String in weights:
			var index := part.find_blend_shape_by_name(shape)
			if index >= 0: part.set_blend_shape_value(index, weights[shape])

func _blink(delta: float) -> void:
	next_blink -= delta
	if next_blink <= 0.0 and blink_time < 0.0:
		blink_time = 0.0
		next_blink = random.randf_range(1.8, 5.2) if random.randf() > 0.15 else 0.35
	var closed := 0.0
	if blink_time >= 0.0:
		blink_time += delta
		# Dicht in 70 ms, open in 150 ms.
		closed = smoothstep(0.0, 0.07, blink_time) * (1.0 - smoothstep(0.09, 0.24, blink_time))
		if blink_time > 0.24: blink_time = -1.0
	weights["blink"] = closed

func _look(delta: float, talking: bool) -> void:
	next_glance -= delta
	if next_glance <= 0.0:
		next_glance = random.randf_range(0.8, 2.6)
		glance = random.randf_range(-0.5, 0.5) if random.randf() < 0.45 else 0.0
	next_turn -= delta
	if next_turn <= 0.0:
		next_turn = random.randf_range(0.7, 1.9) if talking else random.randf_range(2.0, 4.5)
		var amount := 1.0 if talking else 0.5
		head_target = Vector3(random.randf_range(-0.03, 0.04), random.randf_range(-0.10, 0.10), random.randf_range(-0.05, 0.05)) * amount
	head_angles = head_angles.lerp(head_target, 1.0 - exp(-delta * 3.2))
	nod = lerpf(nod, float(weights["open"]) * 0.030 if talking else 0.0, 1.0 - exp(-delta * 9.0))
	var toward := look_at_point - neck - Vector3(0.0, 0.3, 0.0)
	var yaw := atan2(toward.x, toward.z)
	var turn := clampf(yaw * 0.8, -0.5, 0.5)
	pivot.rotation = Vector3(clampf(-toward.y / maxf(toward.length(), 0.1), -0.15, 0.15) * 0.5 + nod, turn, 0.0) + head_angles
	# De ogen doen de rest van de draaiing, plus af en toe een korte blik opzij.
	var eyes := clampf((yaw - pivot.rotation.y) * 2.2 + glance, -1.0, 1.0)
	var shown := lerpf(float(weights["look_r"]) - float(weights["look_l"]), eyes, 1.0 - exp(-delta * 25.0) if delta > 0.0 else 1.0)
	weights["look_r"] = maxf(shown, 0.0)
	weights["look_l"] = maxf(-shown, 0.0)
